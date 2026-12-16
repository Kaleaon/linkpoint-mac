import Foundation

// Mirror cycle 663 (macOS) — sound-engine lifecycle
// core, the next bounded subset of G-553-mac-1 after
// the c662 Sound registry panel (3355b69f). The panel
// stored preferences and honestly reported the
// engine pending; this lands the pure core an
// AVAudioEngine/PHASE adapter will drive, without
// claiming that adapter exists.
//
// Contract (M663):
//  - M663-1 lifecycle is explicit: stopped ->
//    running -> suspended (output route lost) ->
//    running (route back) -> stopped. Starting
//    twice or resuming from stopped is a no-op
//    that reports false, never a second engine.
//  - M663-2 voices survive route hot-swap and
//    suspend/resume unchanged (c553 seamless
//    re-routing); only stop() clears them.
//  - M663-3 routing reuses MacSpatialRouting553
//    verbatim (8 spatial voices, stereo fallback,
//    inactive status = all stereo); a suspended
//    or stopped engine routes nothing.
//  - M663-4 voice gain is the pure pre-pan scalar,
//    clamped 0...1; non-finite gain/distance
//    candidates are dropped by the c553 router,
//    never propagated as NaN.
//  - M663-5 audio focus (MacAudioFocus520) ducks
//    media gain by a fixed factor while voice
//    holds focus and restores it exactly after;
//    ducking never mutates stored voice gain.
//
// macOS parameters, translation not copy: one
// app-global engine following the key window's
// listener, desktop output-route hot-swap
// (head-tracked headphones / 5.1 device / stereo),
// menu-bar + Settings surface from c553/c662.
// No iOS shell copied. UNVERIFIED-ON-APPLE: no
// AVAudioEngine/PHASE/CoreAudio attach yet; that
// adapter + route monitoring remain G-553-mac-1.

enum MacSoundEngine663 {
    enum State: Equatable {
        case stopped
        case running
        case suspended
    }

    /// Fixed media duck while voice holds focus.
    static let focusDuckFactor = 0.25

    struct Core: Equatable {
        private(set) var state: State = .stopped
        private(set) var route: MacSpatialRoute553 =
            .stereo
        private(set) var voices:
            [MacSpatialVoiceCandidate553] = []
        private(set) var voiceFocusHeld = false

        /// M663-1: only stopped -> running starts.
        mutating func start(
            route: MacSpatialRoute553
        ) -> Bool {
            guard state == .stopped else {
                return false
            }
            self.route = route
            state = .running
            return true
        }

        /// Route lost while running: suspend, keep
        /// every voice for the seamless resume.
        mutating func suspendForRouteLoss() -> Bool {
            guard state == .running else {
                return false
            }
            state = .suspended
            return true
        }

        /// Route back: resume on the new route with
        /// the same voice set (M663-2).
        mutating func resume(
            route: MacSpatialRoute553
        ) -> Bool {
            guard state == .suspended else {
                return false
            }
            self.route = route
            state = .running
            return true
        }

        /// Hot-swap while running: route changes,
        /// voices and state do not (M663-2).
        mutating func hotSwap(
            route: MacSpatialRoute553
        ) -> Bool {
            guard state == .running else {
                return false
            }
            self.route = route
            return true
        }

        /// Only stop clears voices and focus.
        mutating func stop() {
            state = .stopped
            voices = []
            voiceFocusHeld = false
        }

        /// Replace the playing set. Duplicate channel
        /// ids keep the first entry; the c553 router
        /// drops non-finite/silent candidates.
        mutating func setVoices(
            _ candidates: [MacSpatialVoiceCandidate553]
        ) {
            var seen = Set<Int>()
            voices = candidates.filter {
                seen.insert($0.channel).inserted
            }
        }

        mutating func setVoiceFocusHeld(_ held: Bool) {
            voiceFocusHeld = held
        }

        /// M663-3: routing only while running, via
        /// the c553 split unchanged.
        func routing(
            status: MacSpatialStatus553
        ) -> (spatial: [Int], stereo: [Int]) {
            guard state == .running else {
                return ([], [])
            }
            return MacSpatialRouting553.route(
                candidates: voices, status: status)
        }

        /// M663-4/5: effective media gain for one
        /// voice — clamped scalar, ducked while
        /// voice holds focus, stored gain untouched.
        func effectiveGain(
            _ voice: MacSpatialVoiceCandidate553
        ) -> Double {
            guard voice.attenuation.isFinite else {
                return 0
            }
            let clamped = min(
                1, max(0, voice.attenuation))
            return voiceFocusHeld
                ? clamped * MacSoundEngine663
                    .focusDuckFactor
                : clamped
        }
    }
}
