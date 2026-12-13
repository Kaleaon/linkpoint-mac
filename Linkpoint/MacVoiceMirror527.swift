// Linkpoint for macOS — VoiceController mirror-job lifecycle
// (mirror cycle 527; Android PR #346 ba3b8bc1 +39/-9, shipped
// v2.0.0.433; 9th channel audioFocusSuspended is Android #387,
// translated here as audio-route suspension).
//
// Android launched eight mirror collectors UNDISPATCHED, each
// emission guarded by session identity, and detach cancelled +
// joined all mirror jobs (NonCancellable, caller exempt) before
// resetting controller state. This is the macOS policy the
// SwiftUI/AppKit wiring binds to: one MirrorController per
// voice window, collectors are Swift Tasks / Combine sinks on
// the main actor, PTT is a key-window keyboard binding (no
// global grab; menu-bar item never arms PTT), mic capture is
// AVFoundation device presence, audio-route suspension is
// default-device loss / system sleep. UNVERIFIED-ON-APPLE.

import Foundation

/// The nine mirrored session channels, in replay order. The
/// first eight are Android #346; `audioRouteSuspended` is the
/// macOS translation of Android #387's audioFocusSuspended
/// (macOS has no audio focus: route loss / sleep suspends).
enum MacVoiceMirrorChannel527: Int, CaseIterable {
    case state, failure, participants, hasMicrophoneCapture
    case listenOnly, moderatorMuted, parcelVoice, events
    case audioRouteSuspended
    var name: String {
        switch self {
        case .state: return "state"
        case .failure: return "failure"
        case .participants: return "participants"
        case .hasMicrophoneCapture: return "hasMicrophoneCapture"
        case .listenOnly: return "listenOnly"
        case .moderatorMuted: return "moderatorMuted"
        case .parcelVoice: return "parcelVoice"
        case .events: return "events"
        case .audioRouteSuspended: return "audioRouteSuspended"
        }
    }
}

enum MacVoiceMirrorState527: String {
    case idle, connecting, connected, leaving
}

/// ABA-safe session identity: a reused sessionId with an older
/// generation is stale and every emission from it is dropped.
struct MacVoiceMirrorToken527: Equatable {
    let sessionId: String
    let generation: UInt64
}

struct MacVoiceMirrorSnapshot527 {
    var state: MacVoiceMirrorState527 = .idle
    var failure: String? = nil
    var participantIds: [String] = []
    var hasMicrophoneCapture: Bool = false
    var listenOnly: Bool = false
    var moderatorMuted: Bool = false
    var parcelChannelUri: String? = nil // nil = no parcel voice
    var audioRouteSuspended: Bool = false
}

enum MacVoiceMirrorEvent527 {
    case state(MacVoiceMirrorState527)
    case failure(String?)
    case participants([String])
    case hasMicrophoneCapture(Bool)
    case listenOnly(Bool)
    case moderatorMuted(Bool)
    case parcelVoice(String?) // nil clears (defect not copied)
    case selfModeratorMuted(Bool)
    case audioRouteSuspended(Bool)
    var channel: MacVoiceMirrorChannel527 {
        switch self {
        case .state: return .state
        case .failure: return .failure
        case .participants: return .participants
        case .hasMicrophoneCapture: return .hasMicrophoneCapture
        case .listenOnly: return .listenOnly
        case .moderatorMuted: return .moderatorMuted
        case .parcelVoice: return .parcelVoice
        case .selfModeratorMuted: return .events
        case .audioRouteSuspended: return .audioRouteSuspended
        }
    }
}

/// Side effects are queued, never run inline during replay or
/// delivery (Android's UNDISPATCHED inline re-entrancy is a
/// defect not copied); the wiring drains them outside the lock
/// only while the token is still current.
enum MacVoiceMirrorSideEffect527: Equatable {
    case peerVolumeReapply([String]) // newly joined participants
    case microphoneDisable
    case forwardSelfModeratorMuted(Bool)
}

enum MacVoiceMirrorAttach527: Equatable {
    case attached(MacVoiceMirrorToken527)
    case refusedLiveSession // never clobber a live session
}

enum MacVoiceMirrorDeliver527: Equatable {
    case applied, droppedStale, droppedDetached
}

struct MacVoiceMirrorJob527 {
    let channel: MacVoiceMirrorChannel527
    /// Wiring-layer fact: the collector Task finished within
    /// the join budget after cancellation.
    var finishesWithinBudget: Bool
}

struct MacVoiceMirrorDetach527: Equatable {
    var hadSession = false
    var jobsCancelled = 0
    var jobsJoined = 0
    var jobsQuarantined = 0
    var retryCancelled = false
    var trace: [String] = []
}

/// Push-to-talk re-arm gate, macOS parameters: PTT arms only on
/// a fresh (non-repeat) key-down while the voice window is key,
/// the app is active, and no sheet/menu tracking owns the
/// keyboard. Focus loss, sleep, detach, or route suspension
/// disarms; a held key never resumes transmission — re-arm
/// always needs a new key-down after key-up.
struct MacPttRearmGate527 {
    private(set) var armed = false
    private var keyHeld = false
    mutating func keyDown(isRepeat: Bool, windowIsKey: Bool,
                          appActive: Bool, keyboardOwnedBySheetOrMenu: Bool,
                          generationCurrent: Bool) -> Bool {
        if keyHeld { return armed } // repeat/stray re-down: no change
        keyHeld = true
        armed = !isRepeat && windowIsKey && appActive
            && !keyboardOwnedBySheetOrMenu && generationCurrent
        return armed
    }
    mutating func keyUp() { keyHeld = false; armed = false }
    mutating func disarm() { armed = false } // held key stays held
}

final class MacVoiceMirrorController527 {
    static let joinBudgetMs = 250 // per job, bounded (not NonCancellable-forever)
    private let lock = NSLock()
    private var token: MacVoiceMirrorToken527? = nil
    private var nextGeneration: UInt64 = 0
    private var jobs: [MacVoiceMirrorJob527] = []
    private var quarantined: [MacVoiceMirrorChannel527] = []
    private var sideEffects: [MacVoiceMirrorSideEffect527] = []
    private var knownParticipants: Set<String> = []
    private var retryArmed = false

    private(set) var state: MacVoiceMirrorState527 = .idle
    private(set) var failure: String? = nil
    private(set) var participantIds: [String] = []
    private(set) var hasMicrophoneCapture = false
    private(set) var listenOnly = false
    private(set) var moderatorMuted = false
    private(set) var activeChannelUri: String? = nil
    private(set) var audioRouteSuspended = false
    private(set) var muted = true
    private(set) var spatial = false
    private(set) var spatialJoinDesired = false
    private(set) var activeCallLabel: String? = nil
    private(set) var droppedStaleCount = 0
    private(set) var replayOrder: [MacVoiceMirrorChannel527] = []
    var pttEnabled = false
    var openMicMuted = false
    var pttGate = MacPttRearmGate527()

    var currentToken: MacVoiceMirrorToken527? {
        lock.lock(); defer { lock.unlock() }; return token
    }
    var quarantinedChannels: [MacVoiceMirrorChannel527] {
        lock.lock(); defer { lock.unlock() }; return quarantined
    }

    func noteRetryJob() { lock.lock(); retryArmed = true; lock.unlock() }
    func setSpatial(_ v: Bool, joinDesired: Bool) {
        lock.lock(); spatial = v; spatialJoinDesired = joinDesired; lock.unlock()
    }
    func setActiveCallLabel(_ v: String?) {
        lock.lock(); activeCallLabel = v; lock.unlock()
    }

    /// Attach + synchronous snapshot replay of all nine channels
    /// in order before returning (the UNDISPATCHED translation).
    /// Token mint, job registration and replay commit atomically
    /// under the lock; side effects queue for later drain.
    func attach(sessionId: String,
                snapshot: MacVoiceMirrorSnapshot527) -> MacVoiceMirrorAttach527 {
        lock.lock(); defer { lock.unlock() }
        guard token == nil else { return .refusedLiveSession }
        nextGeneration += 1
        let minted = MacVoiceMirrorToken527(sessionId: sessionId,
                                            generation: nextGeneration)
        token = minted
        jobs = MacVoiceMirrorChannel527.allCases.map {
            MacVoiceMirrorJob527(channel: $0, finishesWithinBudget: true)
        }
        knownParticipants = []
        replayOrder = []
        replay(snapshot)
        return .attached(minted)
    }

    /// Wiring reports each collector's join outcome before detach.
    func noteJobOutcome(_ channel: MacVoiceMirrorChannel527,
                        finishesWithinBudget: Bool) {
        lock.lock(); defer { lock.unlock() }
        if let i = jobs.firstIndex(where: { $0.channel == channel }) {
            jobs[i].finishesWithinBudget = finishesWithinBudget
        }
    }

    /// Atomic check-then-commit: identity is verified and the
    /// emission applied under the same lock acquisition, so a
    /// detach/reattach cannot interleave (the unsynchronized
    /// check-then-act defect is not copied).
    @discardableResult
    func deliver(_ event: MacVoiceMirrorEvent527,
                 from presented: MacVoiceMirrorToken527) -> MacVoiceMirrorDeliver527 {
        lock.lock(); defer { lock.unlock() }
        guard let current = token else {
            droppedStaleCount += 1; return .droppedDetached
        }
        guard presented == current else {
            droppedStaleCount += 1; return .droppedStale
        }
        apply(event)
        return .applied
    }

    /// Drain queued side effects only for the still-current
    /// generation; a stale drain drops them.
    func drainSideEffects(for presented: MacVoiceMirrorToken527)
        -> [MacVoiceMirrorSideEffect527] {
        lock.lock(); defer { lock.unlock() }
        guard token == presented else { sideEffects = []; return [] }
        let drained = sideEffects; sideEffects = []; return drained
    }

    /// Detach order pinned by trace: clear spatial intent (if
    /// asked), cancel retry (unless caller), invalidate token,
    /// snapshot+clear jobs, cancel all, bounded-join all except
    /// the caller channel (cancelled + quarantined, never left
    /// running unlisted), quarantine over-budget jobs, then reset
    /// spatial/label/capture/PTT/mute/listen/moderator/route,
    /// clear known participants, and only if a session existed
    /// set idle + empty participants. Failure is not reset
    /// (Android exact). Generation invalidation already makes
    /// any late quarantined write stale.
    @discardableResult
    func detach(clearSpatialIntent: Bool,
                callerChannel: MacVoiceMirrorChannel527? = nil,
                callerIsRetry: Bool = false) -> MacVoiceMirrorDetach527 {
        lock.lock(); defer { lock.unlock() }
        var report = MacVoiceMirrorDetach527()
        report.hadSession = token != nil
        if clearSpatialIntent {
            spatialJoinDesired = false; report.trace.append("clearSpatialIntent")
        }
        if retryArmed && !callerIsRetry {
            retryArmed = false; report.retryCancelled = true
            report.trace.append("cancelRetry")
        }
        token = nil; activeChannelUri = nil
        report.trace.append("invalidateToken")
        let snapshotJobs = jobs; jobs = []
        report.trace.append("snapshotJobs")
        report.jobsCancelled = snapshotJobs.count
        report.trace.append("cancelJobs")
        for job in snapshotJobs {
            if job.channel == callerChannel || !job.finishesWithinBudget {
                quarantined.append(job.channel)
                report.jobsQuarantined += 1
            } else {
                report.jobsJoined += 1
            }
        }
        report.trace.append("boundedJoin")
        spatial = false
        if clearSpatialIntent { activeCallLabel = nil }
        hasMicrophoneCapture = false
        pttGate.disarm()
        muted = pttEnabled ? true : openMicMuted
        listenOnly = false
        moderatorMuted = false
        audioRouteSuspended = false
        knownParticipants = []
        sideEffects = []
        report.trace.append("resetState")
        if report.hadSession {
            state = .idle; participantIds = []
            report.trace.append("idle")
        }
        return report
    }

    // MARK: - Locked internals

    private func replay(_ s: MacVoiceMirrorSnapshot527) {
        for channel in MacVoiceMirrorChannel527.allCases {
            replayOrder.append(channel)
            switch channel {
            case .state: apply(.state(s.state))
            case .failure: apply(.failure(s.failure))
            case .participants: apply(.participants(s.participantIds))
            case .hasMicrophoneCapture: apply(.hasMicrophoneCapture(s.hasMicrophoneCapture))
            case .listenOnly: apply(.listenOnly(s.listenOnly))
            case .moderatorMuted: apply(.moderatorMuted(s.moderatorMuted))
            case .parcelVoice: apply(.parcelVoice(s.parcelChannelUri))
            case .events: break // no initial event
            case .audioRouteSuspended: apply(.audioRouteSuspended(s.audioRouteSuspended))
            }
        }
    }

    private func apply(_ event: MacVoiceMirrorEvent527) {
        switch event {
        case .state(let v): state = v
        case .failure(let v): failure = v
        case .participants(let ids):
            participantIds = ids
            let newly = ids.filter { !knownParticipants.contains($0) }
            knownParticipants.formUnion(ids)
            if !newly.isEmpty { sideEffects.append(.peerVolumeReapply(newly)) }
        case .hasMicrophoneCapture(let v):
            hasMicrophoneCapture = v
            if !v && state == .connected {
                muted = true; sideEffects.append(.microphoneDisable)
            }
        case .listenOnly(let v):
            listenOnly = v
            if v { muted = true }
        case .moderatorMuted(let v): moderatorMuted = v
        case .parcelVoice(let uri):
            // nil clears the active channel (Android ignored
            // null and left a stale URI — defect not copied);
            // empty URI also means no active channel.
            activeChannelUri = (uri?.isEmpty == false) ? uri : nil
        case .selfModeratorMuted(let v):
            moderatorMuted = v
            if v { muted = true }
            sideEffects.append(.forwardSelfModeratorMuted(v))
        case .audioRouteSuspended(let v):
            audioRouteSuspended = v
            if v { muted = true; pttGate.disarm() }
        }
    }
}
