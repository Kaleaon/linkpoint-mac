import Foundation

// MARK: - Teleport session state, epoch-guarded (mirror cycle 15)
//
// Pure-Swift mirror of the retry-teleport race hardening landed in
// Kaleaon/Linkpoint-Android remote main `37e6d3af` (local `98bcf30`,
// tree `ef99f971`; Android sessions 236/237, COMPLETE ~00:15 CST
// Dec 1, 2026): `ViewerSession.kt` (teleport-attempt epoch,
// guarded `failTeleportSession`, synchronous disconnected
// `retryTeleport`, attempt-id threading on the `teleport()`
// lookup-failure paths) + `TeleportSessionState.attemptId`
// (`model/Models.kt:135`) + `TeleportSessionLifecycleTest.kt`
// (5/5, two new tests pin the fix).
//
// The macOS shell has no live teleport session yet (login +
// session adapter only — no `ViewerSession.connect` in the
// shell), so this file lands the parity piece as a pure model
// (Foundation only): the state, the epoch guard, the synchronous
// disconnected retry, and the lookup-failure attempt-id
// threading. It invents no teleport UI and no live session —
// the wiring chunk drives this store from the session adapter
// once the base session export lands, and the 3D-view / menu
// surface is that chunk's work, not this file's.
//
// macOS parameters: keyboard-first, menu-bar / Settings-window
// home if a home exists, resizable multi-window desktop UI —
// no iOS code, no touch assumptions. Nothing here is copied
// from the iOS shell: the iOS shell has no teleport session
// model to copy, and the two platforms' parameters differ
// (see the DIFFERENT PARAMETERS RULE).
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): none beyond the shared
// module-name / framework-link pins; this file has no framework
// imports and no platform API surface. The `isConnected` flag
// and the re-issue of a restarted retry (teleport-home / resend
// last request / `teleport(dest)`) are the wiring's job — the
// store never touches the network and never launches a task.

/// The teleport phases, mirroring Android `TeleportPhase`
/// (`model/Models.kt:105-113`): INITIATING, CONTACTING,
/// PREPARING, ARRIVING, COMPLETED, FAILED, CANCELLED.
/// `wireName` is the lowercase wire form.
enum MacTeleportPhase: String, Equatable {
    case initiating
    case contacting
    case preparing
    case arriving
    case completed
    case failed
    case cancelled

    var wireName: String { rawValue }
}

/// One teleport attempt's session state, mirroring Android
/// `TeleportSessionState` (`model/Models.kt:118-136`).
struct MacTeleportSessionState: Equatable {
    var active: Bool = true
    var destination: String
    var regionName: String?
    var phase: MacTeleportPhase = .initiating
    /// 10 in the Android default; a started session reports 15.
    var stepPercent: Int = 10
    var statusText: String = ""
    var error: String?
    var startedAt: Date = Date()
    var completedAt: Date?
    /// Monotonic id of the teleport attempt this state belongs
    /// to, stamped by `startTeleportSession` (Android session
    /// 236). Async failures carry the attempt id they belong to
    /// and only mark the session FAILED while it still matches
    /// — a stale attempt's failure can no longer clobber a newer
    /// retry's session. 0 = unstamped (legacy).
    var attemptId: Int64 = 0
}

/// What `retryTeleport()` did. The store never launches async
/// work and never touches the network: on the connected path it
/// starts the new session and hands the wiring the attempt id
/// so the wiring can re-issue the teleport and, if that re-issue
/// throws before starting, fail under that id.
enum MacTeleportRetryResult: Equatable {
    /// No session exists — nothing to retry (Android returns
    /// early when there is no destination).
    case noSession
    /// A session exists but is not FAILED — retry is not valid
    /// now (cycle 17: the panel gates retry to FAILED, home
    /// branch included, closing the trunk's always-rendered
    /// retry gap). The store was not touched.
    case notRetryable
    /// Disconnected: the session was failed synchronously, in
    /// this call, with "Not connected to Second Life" — no
    /// coroutine/task was launched, so the state is
    /// deterministic the moment the call returns.
    case failedDisconnected(MacTeleportSessionState)
    /// Connected: a fresh INITIATING session was started for
    /// the same destination. `attemptId` is the new attempt's
    /// epoch — the wiring's catch passes it to
    /// `failTeleportSession` if the re-issue throws before
    /// starting (e.g. a logout raced the retry). `isHome` is
    /// true when the destination is "home" (case-insensitive),
    /// so the wiring takes the teleport-home branch instead of
    /// re-issuing a region teleport.
    case restarted(attemptId: Int64, destination: String, isHome: Bool)
}

/// The teleport-session epoch guard as pure state. Mirrors the
/// `ViewerSession` teleport-session functions (`ViewerSession.kt`):
/// `startTeleportSession` (:298), `updateTeleportProgress`
/// (:309), `failTeleportSession` (:340), `completeTeleportSession`
/// (:366), `cancelTeleportSession` (:378), `retryTeleport`
/// (:385), `teleport`'s lookup-failure threading (:1017-1035).
/// Every method is synchronous; the store holds no task, no
/// timer, and no network handle.
final class MacTeleportSessionStore {

    /// Set by the session wiring from the live connection
    /// state. Defaults to false: a store nobody wired up
    /// reports disconnected, and a retry fails synchronously
    /// instead of launching work into the void.
    var isConnected: Bool = false

    /// The current session state, if any.
    private(set) var current: MacTeleportSessionState?

    private var attemptCounter: Int64 = 0
    private let attemptLock = NSLock()

    /// Monotonic teleport-attempt epoch (Android
    /// `ViewerSession.kt:85-86`: `teleportAttemptIds`
    /// `AtomicLong` + `nextTeleportAttemptId()`).
    private func nextTeleportAttemptId() -> Int64 {
        attemptLock.lock()
        defer { attemptLock.unlock() }
        attemptCounter += 1
        return attemptCounter
    }

    /// Start a session for `destination` (Android
    /// `startTeleportSession`, `ViewerSession.kt:298-307`):
    /// INITIATING, 15%, "Resolving <destination>...", stamped
    /// with a fresh attempt id. Replaces any session in flight
    /// — that is the retry's whole point.
    @discardableResult
    func startTeleportSession(destination: String) -> MacTeleportSessionState {
        let state = MacTeleportSessionState(
            destination: destination,
            phase: .initiating,
            stepPercent: 15,
            statusText: "Resolving \(destination)...",
            attemptId: nextTeleportAttemptId()
        )
        current = state
        return state
    }

    /// Advance the current session (Android
    /// `updateTeleportProgress`, `ViewerSession.kt:309-331`).
    /// With no session in flight a fresh one is created for
    /// the region (or "Destination") with a fresh attempt id,
    /// exactly as the trunk does. The percent is clamped to
    /// 0...100; a blank status keeps the previous text.
    func updateTeleportProgress(
        phase: MacTeleportPhase,
        stepPercent: Int,
        statusText: String,
        regionName: String? = nil
    ) {
        let validPercent = min(max(stepPercent, 0), 100)
        guard var cur = current else {
            current = MacTeleportSessionState(
                destination: regionName ?? "Destination",
                regionName: regionName,
                phase: phase,
                stepPercent: validPercent,
                statusText: statusText,
                attemptId: nextTeleportAttemptId()
            )
            return
        }
        cur.phase = phase
        cur.stepPercent = validPercent
        if !statusText.isEmpty { cur.statusText = statusText }
        if let regionName { cur.regionName = regionName }
        current = cur
    }

    /// Mark the teleport session FAILED (Android
    /// `failTeleportSession`, `ViewerSession.kt:334-364`).
    /// When `attemptId` is given, the failure belongs to that
    /// attempt and applies only while it is still the current
    /// one: a stale attempt's async failure must not clobber a
    /// newer retry's session, and it must not resurrect a
    /// session `cancelTeleportSession` already cleared (a nil
    /// session + a guarded id is a no-op). Callers without an
    /// attempt id (message handlers, timeouts) keep the legacy
    /// unguarded behaviour — including fabricating a FAILED
    /// state when there is no session at all.
    func failTeleportSession(reason: String, attemptId: Int64? = nil) {
        if let attemptId, current?.attemptId != attemptId { return }
        guard var cur = current else {
            current = MacTeleportSessionState(
                destination: "Destination",
                phase: .failed,
                stepPercent: 0,
                statusText: "Teleport failed: \(reason)",
                error: reason,
                attemptId: nextTeleportAttemptId()
            )
            return
        }
        cur.phase = .failed
        cur.statusText = "Teleport failed: \(reason)"
        cur.error = reason
        current = cur
    }

    /// Mark the session COMPLETED (Android
    /// `completeTeleportSession`, `ViewerSession.kt:366-377`):
    /// COMPLETED, 100%, "Arrived at destination". The trunk
    /// clears the state 500 ms later from its coroutine scope;
    /// this store has no scope, so the wiring owns that delay
    /// and calls `clearCompletedSession()` — see there.
    func completeTeleportSession(regionName: String? = nil) {
        guard var cur = current else { return }
        cur.phase = .completed
        cur.stepPercent = 100
        cur.statusText = "Arrived at destination"
        if let regionName { cur.regionName = regionName }
        cur.completedAt = Date()
        current = cur
    }

    /// Clear a completed session. Called by the wiring 500 ms
    /// after `completeTeleportSession`, mirroring the trunk's
    /// delayed clear (`ViewerSession.kt:374-376`); a no-op
    /// unless the session is actually COMPLETED, so a racing
    /// retry's fresh INITIATING session is never cleared by a
    /// stale completion timer.
    func clearCompletedSession() {
        if current?.phase == .completed { current = nil }
    }

    /// Drop the session entirely (Android
    /// `cancelTeleportSession`, `ViewerSession.kt:378-383`).
    /// The retry bookkeeping (`teleportAskedAt`,
    /// `lastTeleportRequest`, `awaitingRetryStart`) lives in
    /// the session, not in this store — there is no live
    /// session here to reset it in.
    func cancelTeleportSession() {
        current = nil
    }

    /// Retry the current teleport (Android `retryTeleport`,
    /// `ViewerSession.kt:385-418`).
    ///
    /// Disconnected: fails SYNCHRONOUSLY with "Not connected
    /// to Second Life" instead of launching an async attempt
    /// that throws at `requireConnected()` before doing any
    /// work and fails the freshly-started INITIATING session
    /// before the caller can observe it (the session-203
    /// flake, once under ~94% CPU contention). No task is
    /// launched on that path, so the post-call state is
    /// deterministic. This also keeps the `home` branch from
    /// throwing `teleportHome()`'s own `requireConnected()`
    /// out into the UI caller.
    ///
    /// Connected: starts a fresh session for the same
    /// destination and returns `.restarted` — the wiring
    /// re-issues the teleport (home branch, last request, or
    /// `teleport(dest)`) and, if that throws before starting,
    /// fails under the returned attempt id. Note the trunk's
    /// re-issue itself starts a newer session with a newer id,
    /// so the catch only fires when the re-issue throws before
    /// starting (e.g. a logout raced the retry) — the guard
    /// makes it a no-op once a newer attempt exists.
    func retryTeleport() -> MacTeleportRetryResult {
        guard let cur = current else { return .noSession }
        let dest = cur.destination
        if !isConnected {
            failTeleportSession("Not connected to Second Life")
            guard let failed = current else { return .noSession }
            return .failedDisconnected(failed)
        }
        let attempt = startTeleportSession(destination: dest).attemptId
        return .restarted(
            attemptId: attempt,
            destination: dest,
            isHome: dest.lowercased() == "home"
        )
    }

    /// Begin a region-name teleport's grid lookup (Android
    /// `teleport`, `ViewerSession.kt:1017-1019`): starts the
    /// session for the trimmed region name and returns this
    /// attempt's epoch. The wiring keeps the returned id and
    /// passes it to `failRegionLookup` if the lookup fails.
    func beginRegionLookup(regionName: String) -> Int64 {
        startTeleportSession(destination: regionName.trimmingCharacters(in: .whitespaces)).attemptId
    }

    /// Fail a region lookup under its own attempt id (Android
    /// `teleport`, `ViewerSession.kt:1020-1035`): both
    /// lookup-failure paths (grid did not answer; no region by
    /// that name) fail through here, so a lookup failure cannot
    /// clobber a newer retry's session if one started while
    /// the lookup was in flight. Thin wrapper over the guarded
    /// `failTeleportSession` — the threading contract is the
    /// point, not the wrapper.
    func failRegionLookup(reason: String, attemptId: Int64) {
        failTeleportSession(reason: reason, attemptId: attemptId)
    }
}
