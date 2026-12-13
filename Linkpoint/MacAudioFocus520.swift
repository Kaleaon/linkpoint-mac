import Foundation

// MARK: - Audio focus coordination (mirror cycle 520)
//
// Android PR #387 "Centralize app audio focus
// coordination and voice recovery" (merge aaf71c41,
// 12 files): a new AppAudioFocusCoordinator arbitrates
// Android AudioFocus between WebRTC voice
// (AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE) and parcel
// music/media (one shared AUDIOFOCUS_GAIN grant).
// While voice holds focus, parcel streams never
// request gain; they duck to 0.2 and restore on normal
// voice release. External transient loss pauses parcel
// audio, transient-can-duck ducks it, permanent loss
// pauses it and latches: no steal-back until explicit
// recovery (user toggles play, reconnects, or sets a
// custom URL). Voice focus loss suspends microphone
// capture (PTT cleared, mic muted) and recovery
// reconciles mute from listen-only / moderator /
// capture / PTT / open-mic intent. ExoPlayer's
// automatic focus handling is switched off so the
// coordinator is the only arbiter; headphone-unplug
// pause (setHandleAudioBecomingNoisy) is retained.
//
// Prior mac credit, untouched: MacVoiceEngine /
// MacVoiceController / MacWebRtcVoiceEngine (voice
// session + APM), MediaPlayback (parcel streams),
// MacVoiceCallNotificationPolicy (TCC denial degrades
// to listen-only), and the audio-input sandbox
// entitlement (cycle 482). No app-level arbiter
// between voice and parcel media existed — that was
// the gap. This file is that delta as pure policy;
// CoreAudio listener wiring is catch-up, not faked.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).
//
// macOS translation (never an iOS/Android copy):
// - macOS has NO system audio-focus arbitration and
//   no AVAudioSession: other apps mix freely, and
//   Linkpoint must never pause or duck another app.
//   Arbitration here is INTERNAL only — voice over
//   Linkpoint's own parcel media — exactly the part
//   of #387 that is platform-neutral.
// - The native interruption sources are CoreAudio
//   device/route changes: default output/input device
//   change, device disconnect (headphones unplugged:
//   pause rather than blast the speakers — the
//   becoming-noisy rule), sample-rate change, input
//   permission (TCC) revocation, and system sleep.
// - Multi-window: the coordinator is app-level. A
//   window resigning key, or the app deactivating
//   while another app is frontmost, changes NOTHING
//   (background listening is normal on a Mac); only
//   the menu-bar / voice-window controls and device
//   events move audio state. Voice ownership is a
//   token so a stale window/session cannot tear down
//   the current voice session.
// - Sandbox: no new entitlement. Capture already
//   rides com.apple.security.device.audio-input;
//   device enumeration/property listeners need none.
//
// Defects in #387 recorded, NOT copied (each pinned
// in MacAudioFocus520TestVectors):
// 1. Failed voice-focus request: media was already
//    abandoned + ducked before the request, and the
//    failure path never restores it — parcel audio
//    stays ducked with no owner able to unduck it.
//    Here failure restores media immediately.
// 2. Non-owner abandon: abandonVoiceFocus from a
//    stale owner still abandons the CURRENT owner's
//    focus and restores media (only the owner fields
//    are spared). Here a non-owner abandon is a no-op.
// 3. Owner replacement leaks: a second voice request
//    overwrites the bridge request; the first is
//    never abandoned. Here replacement emits an
//    abandon-previous effect.
// 4. Permanent voice loss keeps owner/listener and
//    generation, so a later stale GAIN revives state.
//    Here permanent loss ends ownership; stale-
//    generation events are ignored.
// 5. Mute intent during suspension is lost: unmute
//    toggles are swallowed and recovery restores the
//    pre-suspension open-mic state. Here intent is
//    recorded while suspended and applied on recovery.
// 6. Media-wanted is one boolean computed by the
//    caller; here music/media are separate sources
//    and stopping one never abandons the other's
//    playback.

enum MacAudioFocus520 {
    /// Parcel volume multiplier while ducked for voice
    /// (Android DUCK_VOLUME_MULTIPLIER, verbatim).
    static let duckVolumeMultiplier: Float = 0.2

    enum MediaState: Equatable {
        case gained   // full volume
        case ducked   // playing at duckVolumeMultiplier
        case paused   // must not output
    }

    /// The two parcel sources sharing one media grant.
    enum MediaSource: Equatable {
        case music
        case media
    }

    /// Why capture/output was interrupted natively.
    enum Interruption: Equatable {
        /// Headphones/output device vanished: pause,
        /// never fall through to loudspeakers.
        case outputDeviceDisconnected
        /// Default output/input device switched by the
        /// user or system: re-route, keep playing.
        case defaultDeviceChanged
        /// Input device gone or TCC revoked: suspend mic.
        case inputUnavailable
        /// System sleep: suspend mic, pause media.
        case systemSleep
        /// Another app took exclusive device access
        /// (hog mode): transient until released.
        case deviceHogged
    }

    enum Effect: Equatable {
        case duckMedia
        case restoreMedia
        case pauseMedia
        case resumeMedia
        case muteMicrophone
        case restoreMicrophone(muted: Bool)
        case abandonPreviousVoice(owner: Int)
        case rerouteAudio
    }

    struct State: Equatable {
        var voiceOwner: Int? = nil
        var voiceActive = false
        var voiceSuspended = false
        var voiceGeneration = 0
        var musicWanted = false
        var mediaWanted = false
        var mediaState: MediaState = .gained
        /// Permanent-loss / disconnect latch: media
        /// stays paused until explicit user recovery.
        var mediaLatchedPaused = false
        /// User mute intent, recorded even while
        /// capture is suspended (defect 5).
        var userMuted = false
        var listenOnly = false
        var moderatorMuted = false
        var pttEnabled = false
        var pttActive = false

        var anyMediaWanted: Bool { musicWanted || mediaWanted }
        /// Effective mic mute right now.
        var microphoneMuted: Bool {
            if voiceSuspended || listenOnly || moderatorMuted {
                return true
            }
            if pttEnabled { return !pttActive }
            return userMuted
        }
        var mediaVolumeScale: Float {
            switch mediaState {
            case .gained: return 1.0
            case .ducked: return MacAudioFocus520.duckVolumeMultiplier
            case .paused: return 0.0
            }
        }
    }

    struct Outcome: Equatable {
        var state: State
        var effects: [Effect] = []
    }

    // MARK: Voice ownership

    /// Voice session requests priority. `granted` is
    /// the native result (device available + TCC ok).
    /// On failure media is restored, never left ducked
    /// (defect 1); replacing a live owner abandons the
    /// previous session explicitly (defect 3).
    static func requestVoice(
        _ s: State, owner: Int, granted: Bool
    ) -> Outcome {
        var s = s
        var effects: [Effect] = []
        if let prev = s.voiceOwner, prev != owner, s.voiceActive {
            effects.append(.abandonPreviousVoice(owner: prev))
        }
        s.voiceGeneration += 1
        guard granted else {
            s.voiceOwner = nil
            s.voiceActive = false
            s.voiceSuspended = false
            if s.anyMediaWanted && !s.mediaLatchedPaused
                && s.mediaState != .gained {
                s.mediaState = .gained
                effects.append(.restoreMedia)
            }
            return Outcome(state: s, effects: effects)
        }
        s.voiceOwner = owner
        s.voiceActive = true
        s.voiceSuspended = false
        if s.anyMediaWanted && !s.mediaLatchedPaused
            && s.mediaState == .gained {
            s.mediaState = .ducked
            effects.append(.duckMedia)
        }
        return Outcome(state: s, effects: effects)
    }

    /// Normal voice end (call hangup / leave channel).
    /// A non-owner abandon is ignored (defect 2).
    /// `externalLoss` = permanent interruption: media
    /// latches paused, no steal-back (Android parity).
    static func abandonVoice(
        _ s: State, owner: Int, externalLoss: Bool = false
    ) -> Outcome {
        guard s.voiceOwner == owner else {
            return Outcome(state: s)
        }
        var s = s
        var effects: [Effect] = []
        s.voiceOwner = nil
        s.voiceActive = false
        s.voiceSuspended = false
        s.voiceGeneration += 1
        if externalLoss {
            if s.anyMediaWanted {
                s.mediaLatchedPaused = true
                if s.mediaState != .paused {
                    s.mediaState = .paused
                    effects.append(.pauseMedia)
                }
            }
        } else if s.anyMediaWanted && !s.mediaLatchedPaused
            && s.mediaState == .ducked {
            s.mediaState = .gained
            effects.append(.restoreMedia)
        }
        return Outcome(state: s, effects: effects)
    }

    // MARK: Media sources

    /// One parcel source starts/stops wanting playback.
    /// Sources are independent (defect 6); while voice
    /// is active new media starts ducked, never full.
    static func setMediaWanted(
        _ s: State, source: MediaSource, wanted: Bool
    ) -> Outcome {
        var s = s
        var effects: [Effect] = []
        switch source {
        case .music: s.musicWanted = wanted
        case .media: s.mediaWanted = wanted
        }
        if !s.anyMediaWanted {
            // Nothing wants playback: clear the latch so
            // the next explicit start is a fresh grant.
            s.mediaLatchedPaused = false
            s.mediaState = .gained
        } else if s.mediaLatchedPaused {
            s.mediaState = .paused
        } else if s.voiceActive && !s.voiceSuspended {
            if s.mediaState == .gained {
                s.mediaState = .ducked
                effects.append(.duckMedia)
            }
        } else if s.voiceSuspended {
            if s.mediaState != .paused {
                s.mediaState = .paused
                effects.append(.pauseMedia)
            }
        } else if s.mediaState != .gained {
            s.mediaState = .gained
            effects.append(.restoreMedia)
        }
        return Outcome(state: s, effects: effects)
    }

    /// Explicit user recovery (Play Media, reconnect,
    /// menu-bar resume): clears the latch, still
    /// respecting live voice priority.
    static func requestMediaRecovery(_ s: State) -> Outcome {
        var s = s
        var effects: [Effect] = []
        s.mediaLatchedPaused = false
        guard s.anyMediaWanted else {
            return Outcome(state: s, effects: effects)
        }
        if s.voiceActive && !s.voiceSuspended {
            if s.mediaState != .ducked {
                s.mediaState = .ducked
                effects.append(.duckMedia)
            }
        } else if s.voiceSuspended {
            if s.mediaState != .paused {
                s.mediaState = .paused
                effects.append(.pauseMedia)
            }
        } else if s.mediaState != .gained {
            s.mediaState = .gained
            effects.append(.restoreMedia)
            effects.append(.resumeMedia)
        }
        return Outcome(state: s, effects: effects)
    }

    // MARK: Native interruptions (CoreAudio translation)

    /// A device/route interruption. Stale-generation
    /// events (from a replaced/ended voice session)
    /// are ignored (defect 4).
    static func interruption(
        _ s: State, _ kind: Interruption, generation: Int
    ) -> Outcome {
        guard generation == s.voiceGeneration else {
            return Outcome(state: s)
        }
        var s = s
        var effects: [Effect] = []
        switch kind {
        case .defaultDeviceChanged:
            // User/system re-route: follow the device,
            // change no playback or mute state.
            effects.append(.rerouteAudio)
        case .outputDeviceDisconnected:
            // Becoming-noisy: pause + latch; reconnect
            // alone never auto-resumes onto speakers.
            if s.anyMediaWanted {
                s.mediaLatchedPaused = true
                if s.mediaState != .paused {
                    s.mediaState = .paused
                    effects.append(.pauseMedia)
                }
            }
        case .inputUnavailable, .systemSleep, .deviceHogged:
            if s.voiceActive && !s.voiceSuspended {
                s.voiceSuspended = true
                s.pttActive = false
                effects.append(.muteMicrophone)
            }
            if kind == .systemSleep && s.anyMediaWanted
                && s.mediaState != .paused {
                s.mediaState = .paused
                effects.append(.pauseMedia)
            }
        }
        return Outcome(state: s, effects: effects)
    }

    /// Interruption ended (device back, wake, hog
    /// released): mic reconciles from recorded intent
    /// (defect 5); media returns to ducked under live
    /// voice, or gained — unless latched paused.
    static func interruptionEnded(
        _ s: State, generation: Int
    ) -> Outcome {
        guard generation == s.voiceGeneration else {
            return Outcome(state: s)
        }
        var s = s
        var effects: [Effect] = []
        if s.voiceSuspended {
            s.voiceSuspended = false
            effects.append(
                .restoreMicrophone(muted: s.microphoneMuted))
        }
        if s.anyMediaWanted && !s.mediaLatchedPaused {
            let target: MediaState =
                s.voiceActive ? .ducked : .gained
            if s.mediaState != target {
                s.mediaState = target
                effects.append(
                    target == .ducked ? .duckMedia : .restoreMedia)
                if target == .gained {
                    effects.append(.resumeMedia)
                }
            }
        }
        return Outcome(state: s, effects: effects)
    }

    // MARK: User controls (menu bar / voice window)

    /// Mute toggle: intent is recorded even while
    /// suspended and applied on recovery (defect 5);
    /// it never unmutes a suspended/listen-only/
    /// moderator-muted mic right now.
    static func setUserMuted(_ s: State, muted: Bool) -> Outcome {
        var s = s
        s.userMuted = muted
        if !muted { s.pttActive = s.pttActive && !s.voiceSuspended }
        return Outcome(state: s)
    }

    /// PTT press/release: press while suspended is
    /// refused (Android parity), release always lands.
    static func setPtt(_ s: State, active: Bool) -> Outcome {
        var s = s
        s.pttActive = active && !s.voiceSuspended
            && !s.listenOnly && !s.moderatorMuted
        return Outcome(state: s)
    }

    /// Window resign-key / app deactivation: macOS
    /// multi-window background listening — no change.
    static func windowResignedKey(_ s: State) -> Outcome {
        Outcome(state: s)
    }

    /// Full teardown (logout/quit): idempotent reset.
    static func release(_ s: State) -> Outcome {
        var fresh = State()
        fresh.voiceGeneration = s.voiceGeneration + 1
        return Outcome(state: fresh)
    }
}
