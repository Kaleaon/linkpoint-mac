import Foundation
import Observation
import SwiftUI

// MARK: - Teleport session adapter (mirror cycle 17)
//
// The session-adapter wiring of the cycle-15 teleport store
// (`Linkpoint/TeleportSession.swift`): the per-session adapter
// the teleport progress panel, the session window, and the menu
// bar read. It owns the cycle-15 `MacTeleportSessionStore`,
// publishes a snapshot of its current state on demand, gates
// the retry / cancel / dismiss actions, and carries the seams
// the session cycle fills in once a live `ViewerSession`
// exists. It invents no live value: until the core
// `teleportSession` flow observation is pinned, the snapshot
// is exactly what the store holds, and unrecognised/missing
// maps to unknown (nil snapshot), never to a fabricated phase.
//
// macOS parameters: keyboard-first, menu-bar / window surface,
// resizable multi-window desktop UI — the adapter is
// per-SESSION, not per-window (one teleport session shared by
// every world-view window of that session, the same rule as
// the LOD adapter). No iOS code, no touch assumptions.
//
// CORRECTION (cycle 17, from the Android spec): the phase
// display mirrors the TRUNK enum (`model/Models.kt:105-113`:
// INITIATING, CONTACTING, PREPARING, ARRIVING, COMPLETED,
// FAILED, CANCELLED). There is NO LOOKING_UP phase (the
// map-name lookup runs inside `teleport()` while the phase is
// INITIATING), NO REQUESTED phase (`sendTeleportRequest` is
// instant; the nearest observable is CONTACTING), and NO
// IN_PROGRESS phase (PREPARING then ARRIVING). An earlier
// brief listed those three display names; they do not exist
// in the trunk and are not shown here.
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): the framework module name
// and the session-cycle feed points below (`refreshFromCore`,
// `attachReissueHandler`, the named-region / landmark launch).
// The store itself is Foundation-only and vector-verified
// (cycle 15, 63/63).

/// What a named-region / landmark retry launch did. The trunk
/// has NO session-level landmark teleport verb (the wire
/// message exists, no `ViewerSession.teleportToLandmark`), and
/// the named-region export is likewise unconfirmed — so every
/// launch today reports pending, and the panel never offers a
/// call it cannot make.
enum MacNamedLaunchResult: Equatable {
    /// The core export is not confirmed — no session was
    /// started, no call was faked.
    case pendingCoreExport
}

/// A connected retry's re-issue, waiting on the session cycle:
/// the attempt id the wiring's catch must fail under if the
/// re-issue throws before starting (Android
/// `ViewerSession.kt:398-418`).
struct MacPendingTeleportReissue: Equatable {
    var attemptId: Int64
    var destination: String
    var isHome: Bool
    /// The parsed SLurl destination, when the re-issue comes
    /// from a confirmed external SLurl (mirror cycle 74) —
    /// nil for retries, which carry a destination string only.
    /// The session cycle re-issues from this instead of
    /// re-parsing the coordinate path, so the exact region +
    /// coordinates survive. The coordinate path in
    /// `destination` stays the display / fallback form.
    var slurl: MacSlurlDestination? = nil
}

/// The per-session teleport adapter: the cycle-15 store plus
/// the UI-facing gates and seams. Mirrors the Android trunk's
/// `ViewerSession` teleport-session surface
/// (`ViewerSession.kt:298-418, 1017-1035`).
@Observable
final class MacTeleportSessionAdapter {

    /// The trunk's COMPLETED auto-clear: `completeTeleportSession`
    /// clears the state 500 ms later (`ViewerSession.kt:371-376`,
    /// an unnamed literal `delay(500)`). DECIDED trunk behaviour —
    /// not an open item, not changed here. The adapter schedules
    /// it when a COMPLETED snapshot is first observed; the
    /// store's clear is guarded to COMPLETED only, so a stale
    /// timer can never clear a racing retry's fresh session.
    static let completedAutoClearDelaySeconds: TimeInterval = 0.5

    /// OPEN — the auto-clear decision that is actually open:
    /// whether FAILED / CANCELLED states should also auto-clear,
    /// and at what value. `nil` means undecided: terminal
    /// failure states stay until the user dismisses them
    /// (Escape / Dismiss button). No timed auto-clear of a
    /// failed or cancelled session is invented anywhere.
    static let pendingTerminalAutoClearTimeout: TimeInterval? = nil

    @ObservationIgnored private let store = MacTeleportSessionStore()

    /// The current session state, as last read from the store.
    /// Nil when there is no session — unknown, never fabricated.
    private(set) var snapshot: MacTeleportSessionState?

    /// A connected retry's re-issue, pending a handler. Set when
    /// `retry()` restarts a session while no re-issue handler is
    /// attached; cleared when the handler is attached and the
    /// re-issue is delivered, or when the session is cancelled /
    /// the adapter is reset on disconnect.
    private(set) var pendingReissue: MacPendingTeleportReissue?

    /// Cycle 612 (Android PR #851): the last failure's
    /// classification — canonical reason code, expected-
    /// user-error flag, localization key. The panel shows
    /// the localized text for `localizationKey`; the raw
    /// simulator token (e.g. invalid_tport) never surfaces,
    /// and an expected rejection never auto-reports.
    private(set) var lastFailure:
        MacTeleportClassifiedFailure612?

    /// The core `teleportSession` flow observation is NOT pinned
    /// yet (cycle 15 honest gap): false until the first Xcode
    /// build / session cycle confirms the base export spelling.
    /// While false, `refreshFromCore()` is a no-op and the
    /// snapshot is exactly what the store holds.
    var coreTeleportSessionAvailable: Bool = false

    /// The named-region / landmark retry launch is NOT available:
    /// the core export is unconfirmed (and the trunk has no
    /// session-level landmark verb at all). The panel offers the
    /// launch only where this is true — today it never is.
    var namedRegionLaunchAvailable: Bool = false

    /// Set by the session cycle from the live connection state.
    /// Defaults to false (the store's own default): a store
    /// nobody wired up reports disconnected, and a retry fails
    /// synchronously instead of launching work into the void.
    var isConnected: Bool {
        get { store.isConnected }
        set {
            store.isConnected = newValue
            refreshSnapshot()
        }
    }

    /// True while a COMPLETED auto-clear is scheduled but not
    /// yet fired — one timer at most, so repeated observations
    /// of the same COMPLETED state never stack timers.
    @ObservationIgnored private var completedClearPending = false

    /// The re-issue handler, set by the session cycle once a
    /// live `ViewerSession` exists to re-issue through (home
    /// branch, last-request resend, or `teleport(dest)`). Nil
    /// until then: a connected retry still starts its session
    /// (INITIATING, shown in the panel) and parks the re-issue
    /// in `pendingReissue` — it is never silently dropped and
    /// never faked as sent.
    @ObservationIgnored private var reissueHandler: ((MacPendingTeleportReissue) -> Void)?

    // MARK: - Gates (the panel's enablement rules)

    /// Retry is enabled ONLY when the session is FAILED —
    /// including the home branch. The trunk's retry renders
    /// always, even mid-flight (Android hardening gap, cycle 17);
    /// this panel gates it the same way for every destination:
    /// a mid-flight session offers Cancel, never Retry.
    var canRetry: Bool { snapshot?.phase == .failed }

    /// Cancel is enabled only while an attempt is in flight.
    var canCancel: Bool {
        guard let phase = snapshot?.phase else { return false }
        return phase == .initiating || phase == .contacting
            || phase == .preparing || phase == .arriving
    }

    /// Dismiss / Clear is enabled only on a terminal state.
    var canDismiss: Bool {
        guard let phase = snapshot?.phase else { return false }
        return phase == .completed || phase == .failed || phase == .cancelled
    }

    // MARK: - Display (pure, vector-verified)

    /// The phase display name: the trunk enum name, uppercased
    /// (`INITIATING / CONTACTING / PREPARING / ARRIVING /
    /// COMPLETED / FAILED / CANCELLED`). See the file header for
    /// the LOOKING_UP / REQUESTED / IN_PROGRESS correction.
    static func phaseDisplayName(for phase: MacTeleportPhase) -> String {
        phase.wireName.uppercased()
    }

    /// The destination display: "Home" for a home teleport
    /// (destination "home", case-insensitive); a coordinate
    /// path or `uri:` start shows the parsed SLurl label
    /// ("Region (x, y, z)", mirror cycle 74) so the teleport
    /// window names the destination instead of echoing the raw
    /// string; otherwise the destination as given — a region
    /// name or a landmark name. A plain region name is NOT
    /// dressed up with default coordinates: the label would
    /// imply a coordinate teleport the user never asked for.
    static func destinationDisplay(for state: MacTeleportSessionState) -> String {
        if state.destination.lowercased() == "home" { return "Home" }
        if state.destination.contains("/")
            || state.destination.lowercased().hasPrefix("uri:"),
           let dest = MacSlurlParser.parse(state.destination) {
            return dest.toDisplayLabel()
        }
        return state.destination
    }

    /// Elapsed time of the current session, in seconds — from
    /// `startedAt` to `completedAt` once completed (frozen), else
    /// to `now`. Nil when there is no session (nothing to time).
    func elapsedSeconds(now: Date = Date()) -> TimeInterval? {
        guard let state = snapshot else { return nil }
        let end = state.completedAt ?? now
        return max(0, end.timeIntervalSince(state.startedAt))
    }

    /// "12.4 s" while a session exists, "—" while there is none.
    func elapsedDisplay(now: Date = Date()) -> String {
        guard let elapsed = elapsedSeconds(now: now) else { return "—" }
        return String(format: "%.1f s", elapsed)
    }

    /// One honest line for the menu bar: the phase and
    /// destination while a session exists, the idle line while
    /// there is none. Never claims a live session.
    var statusLine: String {
        guard let state = snapshot else { return "Teleport: no teleport in progress" }
        return "Teleport: \(Self.phaseDisplayName(for: state.phase)) — \(Self.destinationDisplay(for: state))"
    }

    /// The honest explanation behind `statusLine`, for the menu
    /// bar and the panel: what is wired and what is not.
    var statusDetail: String {
        if !coreTeleportSessionAvailable {
            return "No live session attached — the store is vector-verified only; the core teleportSession flow observation and the re-issue land with the session cycle."
        }
        if pendingReissue != nil {
            return "A retry was restarted; its re-issue is waiting on the session cycle."
        }
        return "Live teleport session attached."
    }

    // MARK: - Session-cycle feed points

    /// Read the live store / session on demand. The panel's
    /// timer calls this so the elapsed time ticks and any
    /// session-cycle feed lands in the UI. Also the single place
    /// a COMPLETED auto-clear is scheduled (see there).
    func refreshSnapshot() {
        // Cycle 631: the panel timer polls this; an
        // equal snapshot must not invalidate readers.
        if snapshot != store.current {
            snapshot = store.current
        }
        scheduleCompletedClearIfNeeded()
    }

    /// The core `teleportSession` flow observation — the seam
    /// the session cycle fills in once the base export is
    /// pinned. While `coreTeleportSessionAvailable` is false
    /// this is a deliberate no-op: the adapter never invents a
    /// live value, and an unrecognised / missing flow maps to
    /// unknown (the snapshot stays exactly what the store
    /// holds). TODO(first-Xcode-build): read the flow here.
    func refreshFromCore() {
        guard coreTeleportSessionAvailable else { return }
        // No core object exists yet to read from; the session
        // cycle replaces this body with the pinned flow read.
        refreshSnapshot()
    }

    /// Start a session for `destination` (store
    /// `startTeleportSession`): INITIATING, 15%, fresh attempt
    /// id. The session cycle's entry point for a teleport the
    /// user (or a retry re-issue) starts.
    @discardableResult
    func start(destination: String) -> MacTeleportSessionState {
        let state = store.startTeleportSession(destination: destination)
        refreshSnapshot()
        return state
    }

    /// Advance the current session (store
    /// `updateTeleportProgress`): percent clamped 0...100, blank
    /// status keeps the previous text, nil session creates one.
    func noteProgress(phase: MacTeleportPhase, stepPercent: Int, statusText: String, regionName: String? = nil) {
        store.updateTeleportProgress(phase: phase, stepPercent: stepPercent, statusText: statusText, regionName: regionName)
        refreshSnapshot()
    }

    /// Mark the session FAILED (store `failTeleportSession`):
    /// with an attempt id the failure applies only while it is
    /// still the current attempt — a stale attempt's failure
    /// never clobbers a newer session. Without an id, the legacy
    /// unguarded behaviour (message handlers, timeouts).
    func noteFailure(reason: String, attemptId: Int64? = nil) {
        // Cycle 612: classify first — the store and panel
        // carry the friendly message, never the raw token;
        // a stale attempt's failure classifies nothing.
        if let attemptId, store.current?.attemptId != attemptId {
            store.failTeleportSession(
                reason: reason, attemptId: attemptId)
            refreshSnapshot()
            return
        }
        let classified = MacTeleportFailure612.classify(reason)
        if lastFailure != classified { lastFailure = classified }
        store.failTeleportSession(
            reason: classified.message, attemptId: attemptId)
        refreshSnapshot()
    }

    /// Cycle 612 auto-report gate for the bug reporter:
    /// expected teleport rejections never file a report.
    var lastFailureShouldAutoReport: Bool {
        guard let lastFailure else { return false }
        return MacTeleportFailure612.shouldAutoReport(
            connected: isConnected, failure: lastFailure)
    }

    /// Mark the session COMPLETED (store
    /// `completeTeleportSession`): COMPLETED, 100%, "Arrived at
    /// destination". The 500 ms auto-clear is scheduled from
    /// `refreshSnapshot()` — see there.
    func noteCompleted(regionName: String? = nil) {
        store.completeTeleportSession(regionName: regionName)
        refreshSnapshot()
    }

    /// Begin a region-name teleport's grid lookup (store
    /// `beginRegionLookup`): starts the session for the trimmed
    /// region name and returns this attempt's epoch. The caller
    /// keeps the returned id and passes it to
    /// `noteLookupFailure` if the lookup fails.
    @discardableResult
    func beginRegionLookup(regionName: String) -> Int64 {
        let attemptId = store.beginRegionLookup(regionName: regionName)
        refreshSnapshot()
        return attemptId
    }

    /// Fail a region lookup under its own attempt id (store
    /// `failRegionLookup`): both lookup-failure paths (grid did
    /// not answer; no region by that name) fail through here, so
    /// a lookup failure cannot clobber a newer retry's session
    /// if one started while the lookup was in flight — a stale
    /// lookup failure is a no-op. The panel surfaces the failure
    /// through the snapshot's error / status text.
    func noteLookupFailure(reason: String, attemptId: Int64) {
        noteFailure(reason: reason, attemptId: attemptId)
    }

    /// The wiring's catch after a retry re-issue throws before
    /// starting (e.g. a logout raced the retry): fail under the
    /// re-issue's attempt id, so the guard makes it a no-op once
    /// a newer attempt exists.
    func failReissue(reason: String, attemptId: Int64) {
        noteFailure(reason: reason, attemptId: attemptId)
    }

    // MARK: - User actions (the panel's buttons)

    /// Retry the current teleport — enabled only while FAILED
    /// (`canRetry`, home branch included). Disconnected: fails
    /// SYNCHRONOUSLY with "Not connected to Second Life", no
    /// task launched. Connected: starts a fresh session and
    /// hands the re-issue to the attached handler, or parks it
    /// in `pendingReissue` while no handler is attached.
    @discardableResult
    func retry() -> MacTeleportRetryResult {
        guard canRetry else { return .notRetryable }
        let result = store.retryTeleport()
        if case let .restarted(attemptId, destination, isHome) = result {
            let pending = MacPendingTeleportReissue(attemptId: attemptId, destination: destination, isHome: isHome)
            if let handler = reissueHandler {
                handler(pending)
            } else {
                pendingReissue = pending
            }
        }
        refreshSnapshot()
        return result
    }

    /// Cancel the in-flight attempt — enabled only while an
    /// attempt is in flight (`canCancel`). Drops the session
    /// and any parked re-issue, so a cancelled retry never
    /// fires later.
    func cancel() {
        guard canCancel else { return }
        store.cancelTeleportSession()
        if pendingReissue != nil { pendingReissue = nil }
        refreshSnapshot()
    }

    /// Explicit user dismiss of a terminal state (Escape /
    /// Dismiss button) — enabled only on a terminal state
    /// (`canDismiss`). A COMPLETED state clears through the
    /// guarded clear; FAILED / CANCELLED drop the session. A
    /// no-op while an attempt is in flight: terminal states
    /// stay until dismissed (FAILED / CANCELLED have no
    /// auto-clear — see `pendingTerminalAutoClearTimeout`).
    func dismissTerminal() {
        guard let phase = snapshot?.phase, canDismiss else { return }
        if phase == .completed {
            store.clearCompletedSession()
        } else {
            store.cancelTeleportSession()
        }
        refreshSnapshot()
    }

    /// Launch a teleport to a confirmed external SLurl
    /// destination (mirror cycle 74 — the trunk's
    /// `ViewerHost.confirmPendingTeleport`:
    /// `session.teleport(dest.region, dest.x, dest.y,
    /// dest.z)`). Mirrors `retry()` exactly: starts the
    /// session (INITIATING, destination = the coordinate
    /// path, fresh attempt id), then hands the re-issue to
    /// the attached handler or parks it in `pendingReissue`
    /// while no handler is attached — never silently dropped,
    /// never faked as sent. The re-issue carries the parsed
    /// `MacSlurlDestination`, so the session cycle re-issues
    /// from the exact region + coordinates.
    ///
    /// No live teleport leg: today no session cycle is
    /// attached, so the re-issue parks and the panel shows
    /// its "waiting on the session cycle — nothing has been
    /// sent yet" line. The wiring that delivers a parked
    /// SLurl re-issue through the live `ViewerSession` is the
    /// session cycle's job, not this call's.
    @discardableResult
    func launchSlurlTeleport(_ destination: MacSlurlDestination) -> MacTeleportSessionState {
        let state = store.startTeleportSession(destination: destination.toCoordinatePath())
        let pending = MacPendingTeleportReissue(
            attemptId: state.attemptId,
            destination: destination.toCoordinatePath(),
            isHome: false,
            slurl: destination)
        if let handler = reissueHandler {
            handler(pending)
        } else {
            pendingReissue = pending
        }
        refreshSnapshot()
        return state
    }

    /// Named-region retry launch: offered only where the core
    /// export is confirmed — today it never is, so this always
    /// reports pending and starts nothing. Never fake the call.
    func launchNamedRegionRetry(regionName: String) -> MacNamedLaunchResult {
        _ = regionName
        guard namedRegionLaunchAvailable else { return .pendingCoreExport }
        // Unreachable until the session cycle confirms the core
        // `teleport(regionName:)` export and sets the flag.
        return .pendingCoreExport
    }

    /// Landmark retry launch: there is NO session-level landmark
    /// teleport verb in the trunk (wire message exists, no
    /// `ViewerSession.teleportToLandmark`), so this always
    /// reports pending and starts nothing. Never fake the call.
    func launchLandmarkRetry(landmarkName: String) -> MacNamedLaunchResult {
        _ = landmarkName
        return .pendingCoreExport
    }

    /// Attach the retry re-issue handler (session cycle, once a
    /// live `ViewerSession` exists). A parked re-issue is
    /// delivered at once, so a retry restarted before the
    /// session attached is not lost.
    func attachReissueHandler(_ handler: @escaping (MacPendingTeleportReissue) -> Void) {
        reissueHandler = handler
        if let pending = pendingReissue {
            if pendingReissue != nil { pendingReissue = nil }
            handler(pending)
        }
    }

    /// Drop all teleport state — logout / session teardown. The
    /// store's `isConnected` flag resets with it, so a later
    /// login starts from disconnected until the session cycle
    /// re-attaches.
    func resetOnDisconnected() {
        store.cancelTeleportSession()
        store.isConnected = false
        if pendingReissue != nil { pendingReissue = nil }
        completedClearPending = false
        refreshSnapshot()
    }

    // MARK: - COMPLETED auto-clear (trunk behaviour)

    /// Schedule the trunk's 500 ms COMPLETED auto-clear the
    /// first time a COMPLETED snapshot is observed. The delayed
    /// clear calls the store's guarded
    /// `clearCompletedSession()`, so it is a no-op unless the
    /// session is still COMPLETED when it fires — a racing
    /// retry's fresh INITIATING session is never cleared.
    private func scheduleCompletedClearIfNeeded() {
        guard snapshot?.phase == .completed, !completedClearPending else { return }
        completedClearPending = true
        // Cycle 612 (Android PR #851): capture the completed
        // attempt id — the delayed clear fires only while
        // that attempt is still current, so a newer attempt
        // started inside the window is never cleared.
        let completedAttemptId = snapshot?.attemptId ?? 0
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.completedAutoClearDelaySeconds) { [weak self] in
            guard let self else { return }
            self.completedClearPending = false
            if MacAgentUpdateSnapshot612.shouldClearCompleted(
                currentAttemptId: self.snapshot?.attemptId,
                currentPhase: self.snapshot?.phase,
                completedAttemptId: completedAttemptId) {
                self.store.clearCompletedSession()
            }
            self.refreshSnapshot()
        }
    }
}


