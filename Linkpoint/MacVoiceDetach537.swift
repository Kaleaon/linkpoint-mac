// Linkpoint for macOS — VoiceController detachActiveSession
// (mirror cycle 537; Android PR #381, merge 3bb6ed93, bundled
// VoiceController.kt slice +27/-7, split out unmirrored at
// cycle 532). Distinct from cycle 527 (PR #346 mirror-job
// lifecycle: nine channels, ABA token, bounded join, PTT
// re-arm gate — credited, not duplicated): this slice is the
// synchronous detach split. Android extracted
// detachActiveSession(clearSpatialIntent, currentJob) out of
// the suspending leaveInternal so onDisconnected detaches
// synchronously and only the detached session's leave() runs
// async; leaveInternal detaches with its own job identity,
// leaves, then re-asserts idle only if no new session has
// attached meanwhile.
//
// macOS parameters: one app-wide voice controller shared by
// every window and the menu bar (closing one window never
// detaches while another remains; the Voice menu Leave item
// disables the moment detach commits, even while the detached
// leave is still in flight, so it cannot be double-fired);
// PTT is the cycle-527 key-window gate, disarmed by detach,
// a held key never resumes. No iOS shell code or settings.
// Policy only. UNVERIFIED-ON-APPLE.

import Foundation

enum MacVoiceSpec537: Equatable {
    case local(parcelUri: String)
    case multiagent(callId: String)
}

enum MacVoiceState537: String {
    case idle, connecting, connected, failed
}

enum MacVoiceAvailability537: String {
    case unknown, webRtc, unavailable
}

/// ABA-safe handle: a reattached session may reuse the id;
/// the generation distinguishes the detached obligation.
struct MacVoiceSessionHandle537: Equatable, Hashable {
    let sessionId: String
    let generation: UInt64
}

/// What the wiring must do after a synchronous detach: run
/// leave() on exactly this detached session (async, off the
/// main actor), then report completion back. `.none` means
/// no session was active and no leave is owed — Android
/// launches nothing in that case.
enum MacVoiceLeavePlan537: Equatable {
    case none
    case leaveDetached(MacVoiceSessionHandle537)
}

struct MacVoiceDetachReport537: Equatable {
    var detached: MacVoiceSessionHandle537? = nil
    var retryCancelled = false
    var mirrorJobsCancelled = 0
    var trace: [String] = []
    var plan: MacVoiceLeavePlan537 {
        if let detached { return .leaveDetached(detached) }
        return .none
    }
}

enum MacVoiceLeaveOutcome537: Equatable {
    /// Detached leave finished; idle re-asserted (no session
    /// attached meanwhile), Android leaveInternal exact.
    case reassertedIdle
    /// A new session attached during the detached leave;
    /// its state/participants/label were not touched.
    case supersededByNewSession
    /// Completion for a handle that is not the outstanding
    /// detached obligation (stale/duplicate): dropped.
    case droppedStale
    /// Detached leave failed. On the disconnect path Android
    /// swallows this; here it is recorded, never rethrown
    /// into a disconnect, and never silently lost.
    case failedRecorded(String)
}

final class MacVoiceDetachController537 {
    private let lock = NSLock()
    private var nextGeneration: UInt64 = 0
    // Every detached session is an outstanding leave
    // obligation, keyed by handle: a second detach before
    // the first leave finishes must not lose the first
    // (Android launches each detached leave independently).
    private var outstandingLeaves: [MacVoiceSessionHandle537: Bool] = [:]

    private(set) var active: MacVoiceSessionHandle537? = nil
    private(set) var activeSpec: MacVoiceSpec537? = nil
    private(set) var activeChannelUri: String? = nil
    private(set) var isSpatialChannel = false
    private(set) var state: MacVoiceState537 = .idle
    private(set) var participantIds: [String] = []
    private(set) var knownParticipantIds: Set<String> = []
    private(set) var activeCallLabel: String? = nil
    private(set) var hasMicrophoneCapture = false
    private(set) var pttActive = false
    private(set) var pttDisarmedByDetach = false
    private(set) var muted = true
    private(set) var listenOnly = false
    private(set) var moderatorMuted = false
    private(set) var spatialJoinDesired = false
    private(set) var pendingParcelForRejoin: String? = nil
    private(set) var pendingMultiagentForRejoin: MacVoiceSpec537? = nil
    private(set) var availability: MacVoiceAvailability537 = .unknown
    private(set) var parcelVoiceUri: String? = nil
    private(set) var peerVolumes: [String: Double] = [:]
    private(set) var incomingCallId: String? = nil
    private(set) var cachedIceServerCount = 0
    private(set) var regionGeneration: UInt64 = 0
    private(set) var retryJobId: String? = nil
    private(set) var mirrorJobCount = 0
    private(set) var lastLeaveFailure: String? = nil
    private(set) var voiceWindowCount = 0

    var pttEnabled = false
    var openMicMuted = false

    /// Voice menu Leave enablement: live session only. It
    /// goes false synchronously at detach, while the detached
    /// leave may still be in flight (no double-leave).
    var leaveMenuItemEnabled: Bool {
        lock.lock(); defer { lock.unlock() }; return active != nil
    }
    var leaveInFlight: Bool {
        lock.lock(); defer { lock.unlock() }; return !outstandingLeaves.isEmpty
    }

    // MARK: - Wiring inputs (locked setters)

    func noteVoiceWindowOpened() {
        lock.lock(); voiceWindowCount += 1; lock.unlock()
    }

    /// Closing a voice window detaches only when it was the
    /// last one: the session is app-wide, shared across
    /// windows and the menu bar, never per-window.
    @discardableResult
    func noteVoiceWindowClosed() -> MacVoiceDetachReport537? {
        lock.lock()
        voiceWindowCount = max(0, voiceWindowCount - 1)
        let last = voiceWindowCount == 0
        lock.unlock()
        guard last else { return nil }
        return detachActiveSession(clearSpatialIntent: true, currentJobId: nil)
    }

    func noteRetryJob(_ id: String?) {
        lock.lock(); retryJobId = id; lock.unlock()
    }
    func noteMirrorJobs(_ count: Int) {
        lock.lock(); mirrorJobCount = max(0, count); lock.unlock()
    }
    func noteAvailability(_ v: MacVoiceAvailability537, parcelUri: String?) {
        lock.lock(); availability = v; parcelVoiceUri = parcelUri; lock.unlock()
    }
    func noteIncomingCall(_ id: String?) {
        lock.lock(); incomingCallId = id; lock.unlock()
    }
    func noteCachedIceServers(_ count: Int) {
        lock.lock(); cachedIceServerCount = max(0, count); lock.unlock()
    }
    func notePeerVolume(_ id: String, _ volume: Double) {
        lock.lock(); peerVolumes[id] = volume; lock.unlock()
    }
    func setActiveCallLabel(_ v: String?) {
        lock.lock(); activeCallLabel = v; lock.unlock()
    }
    func setSpatialJoinDesired(_ v: Bool, pendingParcel: String?) {
        lock.lock()
        spatialJoinDesired = v; pendingParcelForRejoin = pendingParcel
        lock.unlock()
    }

    /// Attach a session (refuses to clobber a live one, the
    /// cycle-527 rule). A detached leave may still be in
    /// flight for the previous generation; that is exactly
    /// the reconnect race PR #381 fixes, and it is allowed.
    @discardableResult
    func attach(sessionId: String, spec: MacVoiceSpec537,
                channelUri: String?, participants: [String],
                hasCapture: Bool) -> MacVoiceSessionHandle537? {
        lock.lock(); defer { lock.unlock() }
        guard active == nil else { return nil }
        nextGeneration += 1
        let handle = MacVoiceSessionHandle537(
            sessionId: sessionId, generation: nextGeneration)
        active = handle
        activeSpec = spec
        activeChannelUri = (channelUri?.isEmpty == false) ? channelUri : nil
        isSpatialChannel = { if case .local = spec { return true }; return false }()
        state = .connected
        participantIds = participants
        knownParticipantIds = Set(participants)
        hasMicrophoneCapture = hasCapture
        pttDisarmedByDetach = false
        return handle
    }

    // MARK: - The PR #381 slice

    /// Synchronous detach, Android order pinned by trace:
    /// clear spatial intent (if asked); cancel the ICE retry
    /// job unless the caller IS that job, then clear it
    /// either way; capture and null session/spec/channel;
    /// spatial flag off; label cleared if clearing intent;
    /// capture/PTT/mute reset (mute = PTT-enabled ? true :
    /// openMicMuted, exact); listen-only/moderator off;
    /// known participants cleared; mirror jobs cancelled;
    /// and only if a session existed, idle + empty
    /// participants (+ label if clearing intent). Returns
    /// the detached handle: the caller owes its leave().
    /// Idempotent: a second detach returns no handle and
    /// launches no leave, but still runs the field resets.
    @discardableResult
    func detachActiveSession(clearSpatialIntent: Bool,
                             currentJobId: String?)
        -> MacVoiceDetachReport537 {
        lock.lock(); defer { lock.unlock() }
        var report = MacVoiceDetachReport537()
        if clearSpatialIntent {
            spatialJoinDesired = false
            pendingParcelForRejoin = nil
            pendingMultiagentForRejoin = nil
            report.trace.append("clearSpatialIntent")
        }
        if let retry = retryJobId, retry != currentJobId {
            report.retryCancelled = true
            report.trace.append("cancelRetry")
        }
        retryJobId = nil
        let detached = active
        active = nil
        activeSpec = nil
        activeChannelUri = nil
        report.trace.append("captureAndNullSession")
        isSpatialChannel = false
        if clearSpatialIntent { activeCallLabel = nil }
        hasMicrophoneCapture = false
        pttActive = false
        pttDisarmedByDetach = true
        muted = pttEnabled ? true : openMicMuted
        listenOnly = false
        moderatorMuted = false
        knownParticipantIds = []
        report.mirrorJobsCancelled = mirrorJobCount
        mirrorJobCount = 0
        report.trace.append("cancelMirrorJobs")
        report.trace.append("resetState")
        if detached != nil {
            state = .idle
            participantIds = []
            if clearSpatialIntent { activeCallLabel = nil }
            report.trace.append("idle")
            outstandingLeaves[detached] = clearSpatialIntent
        }
        report.detached = detached
        return report
    }

    /// Session going away (logout / involuntary disconnect).
    /// Intent is preserved only when asked (auto-reconnect):
    /// a multiagent call is parked for rejoin, a local
    /// spatial channel re-arms spatial join; pending parcel
    /// is always dropped on this path. Detach commits
    /// synchronously BEFORE any async leave, so a reconnect
    /// attaching a new session can never be detached by the
    /// old session's teardown (the pre-#381 race). Returns
    /// the leave plan for the detached session only.
    @discardableResult
    func onDisconnected(preserveIntent: Bool) -> MacVoiceDetachReport537 {
        lock.lock()
        regionGeneration += 1
        if preserveIntent {
            switch activeSpec {
            case .multiagent:
                pendingMultiagentForRejoin = activeSpec
                spatialJoinDesired = false
            case .local:
                spatialJoinDesired = true
                pendingMultiagentForRejoin = nil
            case nil:
                break
            }
            pendingParcelForRejoin = nil
        } else {
            spatialJoinDesired = false
            pendingParcelForRejoin = nil
            pendingMultiagentForRejoin = nil
            activeCallLabel = nil
        }
        cachedIceServerCount = 0
        incomingCallId = nil
        peerVolumes = [:]
        pttActive = false
        muted = pttEnabled ? true : openMicMuted
        lock.unlock()
        let report = detachActiveSession(
            clearSpatialIntent: !preserveIntent, currentJobId: nil)
        lock.lock()
        availability = .unknown
        parcelVoiceUri = nil
        lock.unlock()
        return report
    }

    /// Explicit leave (Voice menu / last window): detach
    /// with the caller's job identity so a retry job leaving
    /// on its own behalf never cancels itself. The wiring
    /// then runs the detached leave and reports completion
    /// via `completeDetachedLeave`.
    @discardableResult
    func leave(currentJobId: String?) -> MacVoiceDetachReport537 {
        detachActiveSession(clearSpatialIntent: true,
                            currentJobId: currentJobId)
    }

    /// The detached session's leave() finished (or failed).
    /// Idle/empty/label are re-asserted only if no new
    /// session attached meanwhile — Android's
    /// `if (session == null)` guard, generation-checked so
    /// a stale or duplicate completion is dropped. Failure
    /// is recorded, not thrown (disconnect path) and not
    /// swallowed without trace (Android defect not copied);
    /// the detach already committed idle either way.
    @discardableResult
    func completeDetachedLeave(_ handle: MacVoiceSessionHandle537,
                               failure: String? = nil)
        -> MacVoiceLeaveOutcome537 {
        lock.lock(); defer { lock.unlock() }
        guard let clearsLabel = outstandingLeaves[handle]
        else { return .droppedStale }
        outstandingLeaves[handle] = nil
        if let failure {
            lastLeaveFailure = failure
            return .failedRecorded(failure)
        }
        guard active == nil else { return .supersededByNewSession }
        state = .idle
        participantIds = []
        if clearsLabel { activeCallLabel = nil }
        return .reassertedIdle
    }
}
