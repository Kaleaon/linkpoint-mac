import Foundation

// Mirror cycle 667 (macOS) — control UI audio
// cues, mirroring Android 57b49fe2..228613a3
// (PR #1083 "Fix drawer close, mute, and control
// UI audio cues") in macOS parameters.
//
// Android semantics carried over:
// - Closing a drawer emits exactly the drawer-
//   close cue, never close + button-tap stacked
//   (playCloseSound=false on the embedded
//   drawers; the close control does not also
//   tap). Here: a user panel close is exactly
//   [.panelClose].
// - Master mute cue direction is inverted:
//   muting is the falling toggle-off cue,
//   unmuting the rising toggle-on cue
//   (invertAudioCue / performToggle(!nextMuted)).
// - Notification bell / settings buttons emit
//   button-tap; the do-not-disturb switch emits
//   the plain toggle cue; filter selection emits
//   selection-tick only when the filter actually
//   changes; post-disconnect tabs emit tab-switch
//   only when changing tab; the Zen toggle emits
//   toggle-on entering, toggle-off leaving.
// - Quick prefs expose the interaction-cues
//   switch (uiInteractionSoundsOn, default on),
//   enabled only while UI sounds are on
//   (effectiveUiOn). The interaction gate is
//   uiSoundsOn && uiInteractionSoundsOn and
//   deliberately ignores masterMuted — Android
//   effectiveUiOn does not consult masterMuted,
//   so the mute/unmute cue itself stays audible.
//
// macOS parameters, translation not copy: panels
// are docked/floating windows closed by mouse,
// Esc, Cmd-W, or the Window menu — every user
// trigger yields the same single panel-close
// cue, programmatic teardown (window closing,
// layout restore) is silent, and only the key
// window cues (a background window closing
// behind the key window never chirps). Settings
// are app-global preferences; no iOS shell code
// copied. Pure policy: the cue performer seam
// (AVAudioEngine output, c664) is not claimed
// wired here. UNVERIFIED-ON-APPLE.

enum MacUiCuePolicy667 {
    enum Cue: Equatable {
        case buttonTap
        case selectionTick
        case tabSwitch
        case toggleOn
        case toggleOff
        case panelClose
    }

    struct Settings: Equatable {
        var masterMuted = false
        var uiSoundsOn = true
        var uiInteractionSoundsOn = true
        var uiSoundsVolume = 0.7

        /// Android effectiveUiOn: UI sounds only,
        /// master mute does not silence UI cues.
        var effectiveUiOn: Bool { uiSoundsOn }

        /// Android effectiveUiInteractionOn.
        var effectiveInteractionOn: Bool {
            effectiveUiOn && uiInteractionSoundsOn
        }

        /// The interaction-cues switch is enabled
        /// only while UI sounds are on (Android
        /// QuickPrefs enabled = effectiveUiOn).
        var interactionSwitchEnabled: Bool {
            effectiveUiOn
        }

        var effectiveVolume: Double {
            guard effectiveInteractionOn,
                  uiSoundsVolume.isFinite
            else { return 0 }
            return min(max(uiSoundsVolume, 0), 1)
        }
    }

    private static func gated(
        _ cues: [Cue], _ settings: Settings
    ) -> [Cue] {
        settings.effectiveInteractionOn ? cues : []
    }

    /// Notification bell, drawer settings and
    /// other plain buttons.
    static func buttonCues(
        _ settings: Settings
    ) -> [Cue] {
        gated([.buttonTap], settings)
    }

    enum PanelCloseTrigger: Equatable {
        case mouse
        case keyboard
        case menu
        case programmatic
    }

    /// Exactly one panel-close cue for a user
    /// close in the key window — never stacked
    /// with button-tap, whatever the trigger.
    /// Programmatic closes and background-window
    /// closes are silent.
    static func panelCloseCues(
        trigger: PanelCloseTrigger,
        isKeyWindow: Bool,
        settings: Settings
    ) -> [Cue] {
        guard trigger != .programmatic, isKeyWindow
        else { return [] }
        return gated([.panelClose], settings)
    }

    /// Plain toggle (do-not-disturb, Zen, ...).
    /// invert flips the cue direction for
    /// switches whose "on" means silencing
    /// (master mute).
    static func toggleCues(
        nextOn: Bool,
        invert: Bool = false,
        settings: Settings
    ) -> [Cue] {
        let rising = invert ? !nextOn : nextOn
        return gated(
            [rising ? .toggleOn : .toggleOff],
            settings)
    }

    /// Muting falls, unmuting rises — and the
    /// cue stays audible while muted because
    /// the gate ignores masterMuted.
    static func masterMuteCues(
        nextMuted: Bool,
        settings: Settings
    ) -> [Cue] {
        toggleCues(
            nextOn: nextMuted, invert: true,
            settings: settings)
    }

    /// Selection tick only on an actual change
    /// (notification filter chips).
    static func selectionCues<T: Equatable>(
        from: T, to: T, settings: Settings
    ) -> [Cue] {
        guard from != to else { return [] }
        return gated([.selectionTick], settings)
    }

    /// Tab-switch only when changing tab
    /// (post-disconnect chat tabs).
    static func tabCues<T: Equatable>(
        from: T, to: T, settings: Settings
    ) -> [Cue] {
        guard from != to else { return [] }
        return gated([.tabSwitch], settings)
    }

    /// Entering Zen rises, leaving Zen falls.
    static func zenCues(
        enteringZen: Bool, settings: Settings
    ) -> [Cue] {
        toggleCues(
            nextOn: enteringZen, settings: settings)
    }
}
