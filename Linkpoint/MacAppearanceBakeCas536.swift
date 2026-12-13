import Foundation

// MARK: - Appearance-bake / wearables CAS (mirror cycle 536)
//
// Android PR #382 (merge fea8865c) bundled three appearance
// slices beside the background-notification work mirrored in
// cycle 512; the bake/wearables slice was split out unmirrored
// and is mirrored here:
//  1. AppearanceBakeCoordinator.requestSync(immediate, non-SSA)
//     cancels the pending debounced bake job, merges
//     pendingRebake || isRebake and the union of pending +
//     forced rebake indices, clears the pending state, and
//     dispatches exactly once — a superseded debounced bake
//     can never fire later and clobber the forced indices
//     (pinned by Android's
//     immediateLegacySyncCancelsPendingDebouncedLegacyBake).
//  2. ViewerSession serializes performLegacyBake under a
//     mutex; a new bake job cancels the previous one, and a
//     cancelled job that was queued on the mutex re-checks
//     cancellation after acquiring it, so it neither bakes
//     nor publishes Baking/Succeeded/Failed state.
//  3. The two outfit entry points (wear outfit, replace
//     outfit) gate on wearablesSyncedFromServer and dedupe
//     AgentWearablesRequest through an AtomicBoolean CAS:
//     only the caller that flips false -> true sends; both
//     paths fail with "Syncing current wearables from
//     server; try again in a moment" while unsynced.
//
// Credited prior macOS work, not duplicated: cycle 488
// MacAppearanceWirePolicy488 (once-per-login wearables latch,
// legacy bake handshake, empty-wearables rebake shortcut),
// cycle 479 MacShapeSaveBakePolicy (AppearanceSyncState),
// cycles 422/423 wearables/COF sync. The genuine gap was the
// coordinator debounce/immediate merge, the bake serializer,
// and the outfit-path CAS gate with recovery.
//
// Defects in the Android delta, recorded not copied:
//  * The outfit CAS flips before `circuit?.send(...)`: with
//    no circuit the latch is consumed and no request ever
//    goes out. Here the latch flips only when a request
//    will actually be sent (circuit up).
//  * A lost AgentWearablesUpdate while connected strands
//    the latch until relogin — every outfit attempt fails
//    forever. Here a host-supplied timeout re-arms the
//    latch so the next attempt re-requests; disconnect /
//    new session also reset it (Android resets there too).
//  * A running legacy bake cancelled by a newer job can
//    still publish Succeeded/Failed when it unwinds. Here
//    only the latest, uncancelled token may publish.
//  * Forced indices are unvalidated on Android; here they
//    are clamped to EBakedTextureIndex 0...10 (cycle 488).
//
// macOS translation (not an iOS copy): one shared gate and
// coordinator for every window — a second Appearance or
// Inventory window, the Avatar menu, and Cmd-R all observe
// the same pending/running state, so no window can double-
// request wearables or double-dispatch a bake. Escape in
// the Appearance window / cancelling from the menu bar
// drops a pending debounced bake without touching a
// running one. Status surfaces in the resizable Appearance
// window and the menu-bar item. No file IO, no entitlement
// or sandbox change; the host owns the circuit, the timer,
// and the actual bake (base U-67 verbs).
//
// UNVERIFIED-ON-APPLE: no Xcode on this VM; swift_balance +
// python replica only. Policy only, live wiring is catch-up.

enum MacAppearanceBakeCas536 {

    /// EBakedTextureIndex range (cycle 488 slot table).
    static let bakedIndexRange = 0...10
    static let syncingWearablesNotice =
        "Syncing current wearables from server; try again in a moment"

    static func validIndices(_ indices: Set<Int>) -> Set<Int> {
        indices.filter { bakedIndexRange.contains($0) }
    }

    // MARK: - Coordinator: debounced vs immediate legacy sync

    struct Dispatch: Equatable {
        let isRebake: Bool
        /// Sorted, validated forced rebake indices.
        let indices: [Int]
        let generation: Int
    }

    enum ImmediateResult: Equatable {
        /// Non-SSA: dispatch now, exactly once. Carries the
        /// cancelled debounced generation, if any.
        case dispatchNow(Dispatch, cancelledPendingGeneration: Int?)
        /// SSA grid: merged into a zero-debounce schedule;
        /// the SSA coordinator path owns the bake.
        case scheduledSsa(generation: Int)
        /// Android requestSync returns early when
        /// disconnected; pending state is preserved.
        case ignoredDisconnected
    }

    struct Coordinator: Equatable {
        private(set) var pendingRebake = false
        private(set) var pendingIndices: Set<Int> = []
        private(set) var pendingGeneration: Int? = nil
        private(set) var debounceDeadlineMs: Int64? = nil
        private var nextGeneration = 1

        var hasPending: Bool { pendingGeneration != nil }

        /// Coalescing debounce (wearItem path): rebake flag
        /// ORs in, indices union, timer restarts under a
        /// fresh generation so the old timer can never fire.
        mutating func scheduleDebounced(isRebake: Bool,
                                        indices: Set<Int>,
                                        nowMs: Int64,
                                        debounceMs: Int64) -> Int {
            pendingRebake = pendingRebake || isRebake
            pendingIndices.formUnion(validIndices(indices))
            let generation = nextGeneration
            nextGeneration += 1
            pendingGeneration = generation
            debounceDeadlineMs = nowMs + max(debounceMs, 0)
            return generation
        }

        /// Debounce timer fired. Stale generations and early
        /// fires dispatch nothing; a live fire clears the
        /// pending state and dispatches the merged request.
        mutating func fireDebounced(generation: Int,
                                    nowMs: Int64) -> Dispatch? {
            guard pendingGeneration == generation,
                  let deadline = debounceDeadlineMs,
                  nowMs >= deadline else { return nil }
            let dispatch = Dispatch(
                isRebake: pendingRebake,
                indices: pendingIndices.sorted(),
                generation: generation)
            clearPending()
            return dispatch
        }

        /// PR #382 immediate path. Non-SSA: cancel the
        /// pending debounced bake, merge its rebake flag and
        /// indices into this dispatch, clear pending — the
        /// superseded bake cannot clobber forced indices.
        mutating func requestImmediate(isRebake: Bool,
                                       indices: Set<Int>,
                                       connected: Bool,
                                       ssaEnabled: Bool,
                                       nowMs: Int64) -> ImmediateResult {
            guard connected else { return .ignoredDisconnected }
            if ssaEnabled {
                let generation = scheduleDebounced(
                    isRebake: isRebake, indices: indices,
                    nowMs: nowMs, debounceMs: 0)
                return .scheduledSsa(generation: generation)
            }
            let cancelled = pendingGeneration
            let dispatch = Dispatch(
                isRebake: pendingRebake || isRebake,
                indices: pendingIndices
                    .union(validIndices(indices)).sorted(),
                generation: nextGeneration)
            nextGeneration += 1
            clearPending()
            return .dispatchNow(
                dispatch, cancelledPendingGeneration: cancelled)
        }

        /// Escape / menu-bar cancel: drop the pending
        /// debounced bake only; a running bake is untouched.
        @discardableResult
        mutating func cancelPending() -> Int? {
            let cancelled = pendingGeneration
            clearPending()
            return cancelled
        }

        private mutating func clearPending() {
            pendingRebake = false
            pendingIndices = []
            pendingGeneration = nil
            debounceDeadlineMs = nil
        }
    }

    // MARK: - Legacy bake serializer (mutex + cancel-previous)

    enum BeginDecision: Equatable {
        case run
        case waitForRunning
        /// Superseded/cancelled while queued: must neither
        /// bake nor publish state (ensureActive analogue).
        case cancelledStale
    }

    struct FinishDecision: Equatable {
        /// Only the latest uncancelled token publishes
        /// Succeeded/Failed to the Appearance window/menu.
        let publishResult: Bool
        /// Queued latest token the host should begin next.
        let nextToken: Int?
    }

    struct LegacyBakeSerializer: Equatable {
        private(set) var latestToken = 0
        private(set) var runningToken: Int? = nil
        private(set) var queuedToken: Int? = nil
        private var cancelledTokens: Set<Int> = []

        var isRunning: Bool { runningToken != nil }

        /// New bake job: cancels the previous queued job and
        /// cooperatively cancels a running one (Android
        /// appearanceBakeJob.getAndSet(next)?.cancel()).
        mutating func enqueue() -> Int {
            latestToken += 1
            if let queued = queuedToken {
                cancelledTokens.insert(queued)
            }
            if let running = runningToken {
                cancelledTokens.insert(running)
            }
            queuedToken = latestToken
            return latestToken
        }

        /// Mutex acquisition point. A token cancelled while
        /// waiting is refused here, after the wait.
        mutating func begin(_ token: Int) -> BeginDecision {
            guard token == latestToken,
                  !cancelledTokens.contains(token) else {
                return .cancelledStale
            }
            guard runningToken == nil else {
                return .waitForRunning
            }
            runningToken = token
            if queuedToken == token { queuedToken = nil }
            return .run
        }

        mutating func finish(_ token: Int) -> FinishDecision {
            guard runningToken == token else {
                return FinishDecision(
                    publishResult: false, nextToken: queuedToken)
            }
            runningToken = nil
            let publish = token == latestToken
                && !cancelledTokens.contains(token)
            return FinishDecision(
                publishResult: publish, nextToken: queuedToken)
        }
    }

    // MARK: - Wearables-request CAS gate (outfit paths)

    enum OutfitEntry: Equatable {
        case wearOutfit
        case replaceOutfit
    }

    enum OutfitDecision: Equatable {
        case proceed
        /// Blocked until AgentWearablesUpdate lands.
        /// `sendRequest` is true only for the one caller
        /// that flips the CAS latch with the circuit up.
        case blockedSyncing(sendRequest: Bool, notice: String)
    }

    struct WearablesGate: Equatable {
        private(set) var syncedFromServer = false
        private(set) var requestSent = false
        private(set) var sessionGeneration = 0
        private var sentAtMs: Int64? = nil

        /// Shared by every window/menu path: the first
        /// unsynced outfit attempt sends one
        /// AgentWearablesRequest; the rest only report.
        /// With the circuit down the latch is NOT consumed
        /// (Android defect, not copied).
        mutating func attemptOutfit(_ entry: OutfitEntry,
                                    circuitUp: Bool,
                                    nowMs: Int64) -> OutfitDecision {
            if syncedFromServer { return .proceed }
            var send = false
            if circuitUp && !requestSent {
                requestSent = true
                sentAtMs = nowMs
                send = true
            }
            return .blockedSyncing(
                sendRequest: send,
                notice: syncingWearablesNotice)
        }

        /// AgentWearablesUpdate for the current session.
        mutating func noteWearablesSynced(sessionGeneration: Int) {
            guard sessionGeneration == self.sessionGeneration
            else { return }
            syncedFromServer = true
        }

        /// Lost-response recovery: re-arm the latch once the
        /// host-supplied timeout elapses unsynced, so the
        /// next outfit attempt re-requests instead of
        /// failing until relogin. Returns true if re-armed.
        @discardableResult
        mutating func expireIfTimedOut(nowMs: Int64,
                                       timeoutMs: Int64) -> Bool {
            guard requestSent, !syncedFromServer,
                  let sentAt = sentAtMs,
                  nowMs - sentAt >= max(timeoutMs, 0) else {
                return false
            }
            requestSent = false
            sentAtMs = nil
            return true
        }

        /// Disconnect / new login: fresh session, latch and
        /// sync state reset (Android resets both there).
        mutating func resetForNewSession() {
            sessionGeneration += 1
            syncedFromServer = false
            requestSent = false
            sentAtMs = nil
        }
    }

    // MARK: - Menu / keyboard surface

    struct RebakeMenuItem: Equatable {
        let title: String
        let isEnabled: Bool
        /// Cmd-R in the Avatar menu and menu-bar item.
        let keyEquivalent: String
    }

    static func rebakeMenuItem(connected: Bool,
                               bakeRunning: Bool) -> RebakeMenuItem {
        RebakeMenuItem(
            title: bakeRunning
                ? "Rebaking Textures…" : "Rebake Textures",
            isEnabled: connected && !bakeRunning,
            keyEquivalent: "r")
    }
}
