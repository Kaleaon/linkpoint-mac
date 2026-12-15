import Foundation

// MARK: - Unpack deadline wiring + per-grid web stores (624)
//
// Origin: Apple (iOS) d8a038ab..2883ba3e, one commit,
// "Fix Appetize layers: unpack verify deadline wiring,
// GridWeb orphan reconcile". Two substantive contracts:
//
// 1. Unpack verification must honour the configured
//    verify deadline, not a hardcoded 8000 ms. On iOS the
//    tracker hardcoded SafeUnpackPolicy.verifyDeadlineMs
//    and ignored UnpackTimingConfig.verifyDeadlineMs, so
//    a shorter configured deadline never fired and the
//    unpack stayed .working past the wait. Mac had
//    MacSafeUnpackPolicy.verifyTimeoutMs (8000, cycle
//    463) and verifyTick, but no tracker and no timing
//    config at all — the same hardcoded-deadline trap
//    was waiting for whoever wired the loop. Landed
//    here: MacUnpackTimingConfig624 (deadline defaults
//    to the existing 8000) and
//    MacUnpackVerificationTracker624, whose deadline
//    comes from the config at construction; the default
//    construction keeps 8000 so existing callers are
//    unchanged. A configured 500 ms deadline stops at
//    500; a configured 20000 ms deadline is still
//    waiting at 8000 (pinned in the test vectors).
//
// 2. GridWeb orphan reconcile: a known, non-live grid
//    whose store is actually present must be planned
//    for deletion. On iOS reconcileOrphans gated on
//    pendingDelete, which is near-dead state (pending
//    is only set while views are live, detach completes
//    the deletion, attach cancels it), so it returned
//    [] and contradicted its documented contract; the
//    fix drops the gate. Mac had no per-grid web-store
//    registry at all. Landed here:
//    MacGridWebStoreRegistry624 with the corrected
//    contract from the start — reconcile plans deletion
//    for known + non-live + present, defers live grids,
//    and never touches foreign stores.
//
// macOS parameters, not an iOS copy: several resizable
// windows may show web content for the same or
// different grids at once, so live views are keyed by
// window id and a store deletion defers until the
// LAST window on that grid closes; "Clear Website
// Data" is a menu-bar command whose enablement is
// planned here; account-creation / legal windows are
// always ephemeral; app termination flushes cookies
// for live grids (no scene-background/memory-warning
// lifecycle). The wiring layer maps a profile name
// ("grid_<key>") to WKWebsiteDataStore(identifier:) on
// macOS 14+ (set on the configuration before the
// WKWebView exists — it cannot be rebound) or to
// nonPersistent() below that / on failure — never the
// shared default store. Grid keys arrive already
// sanitized by linkpoint-base GridCacheKey; this file
// only normalizes case/blank/mock. Sandbox/entitlements
// unchanged. UNVERIFIED-ON-APPLE (no Xcode here).

/// Timing for one unpack verification loop. The deadline
/// is configuration, not a constant: callers that tuned
/// it (tests, slow grids) must see it honoured.
public struct MacUnpackTimingConfig624: Equatable, Sendable {
    public var verifyDeadlineMs: Int
    public var verifyPollMs: Int
    public var stableTicksRequired: Int

    public init(
        verifyDeadlineMs: Int = MacSafeUnpackPolicy.verifyTimeoutMs,
        verifyPollMs: Int = MacSafeUnpackPolicy.verifyPollMs,
        stableTicksRequired: Int =
            MacSafeUnpackPolicy.stableTicksRequired
    ) {
        self.verifyDeadlineMs = verifyDeadlineMs
        self.verifyPollMs = verifyPollMs
        self.stableTicksRequired = stableTicksRequired
    }

    public static let `default` = MacUnpackTimingConfig624()
}

/// One window's unpack verification state. Stateless
/// across windows: each window owns its tracker and its
/// config, so two windows unpacking on different grids
/// cannot share a deadline or a stable-tick count.
public struct MacUnpackVerificationTracker624: Equatable, Sendable {
    public let expectedCount: Int
    /// From the timing config at construction — never
    /// re-read from the 8000 ms constant in `tick`.
    public let deadlineMs: Int
    public let stableTicksRequired: Int
    public private(set) var lastArrivalCount = 0
    public private(set) var stableTicks = 0

    public init(
        expectedCount: Int,
        timing: MacUnpackTimingConfig624 = .default
    ) {
        self.expectedCount = expectedCount
        self.deadlineMs = timing.verifyDeadlineMs
        self.stableTicksRequired = timing.stableTicksRequired
    }

    public enum Decision: Equatable, Sendable {
        case keepWaiting
        /// Loop exits; caller branches on confirmed == 0
        /// (keep the box) vs > 0 (delete box, refetch).
        case stop(confirmed: Int)
    }

    public mutating func tick(elapsedMs: Int, arrived: Int) -> Decision {
        if arrived >= expectedCount {
            return .stop(confirmed: arrived)
        }
        if elapsedMs >= deadlineMs {
            return .stop(confirmed: arrived)
        }
        if arrived > 0 {
            if arrived == lastArrivalCount {
                stableTicks += 1
                if stableTicks >= stableTicksRequired {
                    return .stop(confirmed: arrived)
                }
            } else {
                lastArrivalCount = arrived
                stableTicks = 0
            }
        }
        return .keepWaiting
    }
}

/// Per-grid WKWebView data-store isolation for the
/// multi-window macOS shell. Pure state machine: every
/// method returns actions for the wiring layer (main
/// actor) and performs no I/O, so transitions are
/// testable without WebKit.
public struct MacGridWebStoreRegistry624: Equatable, Sendable {
    public enum Mode: Equatable, Sendable {
        /// macOS 14+: persistent per-grid identified store.
        case identifiedPersistent
        /// Older macOS or identified-store failure:
        /// ephemeral per window, never the shared default.
        case ephemeralFallback
    }

    public enum Purpose: Equatable, Sendable {
        case gridContent
        case accountCreation
        case legalDocument

        public var mayUseGridStore: Bool { self == .gridContent }
    }

    public enum Action: Equatable, Sendable {
        /// Bind the grid's identified store on the
        /// configuration before creating the WKWebView.
        case bindIdentifiedStore(windowId: String, gridKey: String)
        /// Bind nonPersistent() before creation.
        case bindNonPersistent(windowId: String, gridKey: String)
        /// Clear this grid's website data now.
        case clearData(gridKey: String)
        /// Remove the grid's identified store. Only ever
        /// planned when no window is live on the grid.
        case deleteStore(gridKey: String)
        /// Deletion waits for the last window to close.
        case deferDelete(gridKey: String)
        /// Flush cookies for a live grid (app termination).
        case flushCookies(gridKey: String)
        /// Attach refused (registry bound); the caller
        /// must not load the page in any other store.
        case rejectAttach(windowId: String, reason: String)
    }

    public static let defaultKey = "default"
    public static let profilePrefix = "grid_"
    /// Registry bounds: a runaway caller fails closed
    /// instead of growing unbounded state or falling
    /// back to the shared default store.
    public static let maxTrackedWindows = 32
    public static let maxKnownGrids = 64

    public private(set) var mode: Mode
    /// windowId -> normalized grid key it is bound to.
    public private(set) var liveWindows: [String: String] = [:]
    /// Grid keys whose deletion waits for the last close.
    public private(set) var pendingDelete: Set<String> = []
    /// Grid keys known to own an identified store
    /// (persisted by the wiring layer).
    public private(set) var knownGridKeys: Set<String>

    public init(mode: Mode, knownGridKeys: Set<String> = []) {
        self.mode = mode
        self.knownGridKeys = Set(knownGridKeys.map(Self.normalize))
    }

    /// Keys arrive sanitized from linkpoint-base; only
    /// case, blank, and the legacy mock alias normalize
    /// here so mac and base never disagree on a store.
    public static func normalize(_ raw: String) -> String {
        let key = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if key.isEmpty { return defaultKey }
        if key == "mock" { return "local" }
        return key
    }

    public static func profileName(forGridKey raw: String) -> String {
        profilePrefix + normalize(raw)
    }

    public func liveWindowCount(forGridKey raw: String) -> Int {
        let key = normalize(raw)
        return liveWindows.values.filter { $0 == key }.count
    }

    /// Plan binding a new window's web view. Re-binding
    /// a window to a different grid detaches it from the
    /// old grid first (a window is never live on two
    /// grids). A fresh attach cancels a deferred delete.
    public mutating func attach(
        windowId: String,
        gridKey raw: String,
        purpose: Purpose = .gridContent
    ) -> [Action] {
        var actions: [Action] = []
        let key = Self.normalize(raw)
        if let oldKey = liveWindows[windowId], oldKey != key {
            actions += detach(windowId: windowId)
        }
        if liveWindows[windowId] == nil {
            guard liveWindows.count < Self.maxTrackedWindows else {
                return actions + [.rejectAttach(
                    windowId: windowId,
                    reason: "window-registry-full")]
            }
            if purpose.mayUseGridStore,
               mode == .identifiedPersistent,
               !knownGridKeys.contains(key),
               knownGridKeys.count >= Self.maxKnownGrids {
                return actions + [.rejectAttach(
                    windowId: windowId,
                    reason: "grid-registry-full")]
            }
            liveWindows[windowId] = key
        }
        pendingDelete.remove(key)
        if purpose.mayUseGridStore, mode == .identifiedPersistent {
            knownGridKeys.insert(key)
            actions.append(.bindIdentifiedStore(
                windowId: windowId, gridKey: key))
        } else {
            actions.append(.bindNonPersistent(
                windowId: windowId, gridKey: key))
        }
        return actions
    }

    /// The identified store could not be created/bound:
    /// fail closed to ephemeral for this window and
    /// downgrade the mode — never the shared default.
    public mutating func bindFailed(windowId: String) -> [Action] {
        mode = .ephemeralFallback
        guard let key = liveWindows[windowId] else { return [] }
        return [.bindNonPersistent(windowId: windowId, gridKey: key)]
    }

    /// A window closed; completes a deferred deletion
    /// when it was the last live window for its grid.
    public mutating func detach(windowId: String) -> [Action] {
        guard let key = liveWindows.removeValue(forKey: windowId)
        else { return [] }
        guard liveWindowCount(forGridKey: key) == 0,
              pendingDelete.remove(key) != nil,
              mode == .identifiedPersistent else { return [] }
        knownGridKeys.remove(key)
        return [.deleteStore(gridKey: key)]
    }

    /// Menu-bar "Clear Website Data for Grid…" / grid
    /// removed from the user's list: clear now; delete
    /// the store when no window is live, else defer to
    /// the last close.
    public mutating func clearGrid(_ raw: String) -> [Action] {
        purgeOrDefer(Self.normalize(raw))
    }

    private mutating func purgeOrDefer(_ key: String) -> [Action] {
        guard mode == .identifiedPersistent else { return [] }
        var actions: [Action] = [.clearData(gridKey: key)]
        if liveWindowCount(forGridKey: key) == 0 {
            pendingDelete.remove(key)
            knownGridKeys.remove(key)
            actions.append(.deleteStore(gridKey: key))
        } else {
            pendingDelete.insert(key)
            actions.append(.deferDelete(gridKey: key))
        }
        return actions
    }

    /// Reconcile persisted known grids against profile
    /// names the system reports present: plan deletion
    /// for every known grid with no live window whose
    /// store is actually present. Corrected contract
    /// (Apple 2883ba3e): NOT gated on pendingDelete —
    /// pending is only set while windows are live, the
    /// last detach completes it, and attach cancels it,
    /// so gating on it made reconcile return [] for a
    /// known, non-live, present store. Live grids and
    /// foreign profiles are left alone; a known grid
    /// whose store is absent stays known (nothing to
    /// delete, and its next attach re-creates it).
    public mutating func reconcileOrphans(
        discoveredProfileNames: Set<String>
    ) -> [Action] {
        guard mode == .identifiedPersistent else { return [] }
        var actions: [Action] = []
        for key in knownGridKeys.sorted()
        where liveWindowCount(forGridKey: key) == 0 {
            if discoveredProfileNames.contains(
                Self.profileName(forGridKey: key)) {
                pendingDelete.remove(key)
                knownGridKeys.remove(key)
                actions.append(.deleteStore(gridKey: key))
            }
        }
        return actions
    }

    /// App termination: flush cookies for each live grid
    /// so quitting does not lose session state. Nothing
    /// is cleared or deleted on termination.
    public func applicationWillTerminate() -> [Action] {
        Set(liveWindows.values).sorted().map {
            .flushCookies(gridKey: $0)
        }
    }

    /// Menu-bar enablement: clearing is offered only in
    /// identified mode for a grid the registry knows or
    /// a window is live on — never for a grid with no
    /// store to clear.
    public func mayClearWebsiteData(forGridKey raw: String) -> Bool {
        guard mode == .identifiedPersistent else { return false }
        let key = Self.normalize(raw)
        return knownGridKeys.contains(key)
            || liveWindowCount(forGridKey: key) > 0
    }
}
