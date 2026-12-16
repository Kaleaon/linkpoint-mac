import Foundation
#if canImport(AppKit)
import AppKit
#endif

// Mirror cycle 669 (macOS) — UI cue call sites,
// the queued c668 follow-up. Origin Apple
// ffed02da..d03a3008 is the s1387 Apple-internal
// CI fix in Linkpoint-Apple (snooze ungate,
// capture gate, SwiftFormat wrap), nothing to
// mirror; this lands the panel-close /
// Window-menu / master-mute call sites and the
// ui-sound preference-key binding c667/c668
// explicitly left queued.
//
// Contract (M669):
//  - M669-1 preference binding: absent keys mean
//    the c667 defaults (UI sounds on, interaction
//    cues on, master unmuted, volume 0.7); a
//    stored non-finite volume is a corrupt pref
//    and falls back to the default, a finite one
//    clamps to 0...1. Keys are app-global
//    UserDefaults (sandbox container).
//  - M669-2 panel-close coalescing: one user
//    close can surface twice on macOS (Close
//    button / Esc, then the window disappearing;
//    Window menu, then Cmd-W) — the same panel
//    closing again inside the coalesce window
//    is silent, so exactly one panel-close cue
//    sounds (c667), never stacked. A different
//    panel, or the same panel after the window,
//    cues again. Programmatic and
//    background-window closes stay silent (c667)
//    and do not arm the coalescer.
//  - M669-3 Window-menu commands map through
//    the c667 policy: close panel = panel-close,
//    master mute inverted (muting falls), Zen
//    rise/fall, open panel = button tap.
//  - M669-4 the facade performs through the
//    c668 player with settings read from the
//    bound keys (or an explicit override from a
//    settings view that just wrote them). The
//    key-window fact is AppKit's: the app is
//    active and has a key window.
//
// macOS parameters, translation not copy:
// mouse/keyboard/menu triggers funnel into one
// dispatcher, multi-window closes coalesce per
// panel id, no iOS audio-session or shell code.
// UNVERIFIED-ON-APPLE: no Xcode/audio hardware
// on this VM.

enum MacUiCueCallSites669 {
    static let masterMutedKey = "uiCues.masterMuted"
    static let uiSoundsOnKey = "uiCues.uiSoundsOn"
    static let uiInteractionSoundsOnKey =
        "uiCues.uiInteractionSoundsOn"
    static let uiSoundsVolumeKey = "uiCues.volume"

    /// M669-1 stored-or-default settings.
    static func settings(
        masterMuted: Bool?,
        uiSoundsOn: Bool?,
        uiInteractionSoundsOn: Bool?,
        uiSoundsVolume: Double?
    ) -> MacUiCuePolicy667.Settings {
        let defaults = MacUiCuePolicy667.Settings()
        var settings = defaults
        settings.masterMuted =
            masterMuted ?? defaults.masterMuted
        settings.uiSoundsOn =
            uiSoundsOn ?? defaults.uiSoundsOn
        settings.uiInteractionSoundsOn =
            uiInteractionSoundsOn
                ?? defaults.uiInteractionSoundsOn
        if let volume = uiSoundsVolume,
           volume.isFinite {
            settings.uiSoundsVolume =
                min(max(volume, 0), 1)
        }
        return settings
    }

    /// M669-2 coalescing panel-close dispatcher.
    struct Dispatcher {
        static let coalesceWindow = 0.35

        private var lastPanelId: String?
        private var lastAt: Double?

        mutating func panelCloseCues(
            panelId: String,
            trigger: MacUiCuePolicy667
                .PanelCloseTrigger,
            isKeyWindow: Bool,
            at: Double,
            settings: MacUiCuePolicy667.Settings
        ) -> [MacUiCuePolicy667.Cue] {
            let cues = MacUiCuePolicy667
                .panelCloseCues(
                    trigger: trigger,
                    isKeyWindow: isKeyWindow,
                    settings: settings)
            guard !cues.isEmpty else { return [] }
            if panelId == lastPanelId,
               let lastAt {
                let delta = at - lastAt
                if delta < Self.coalesceWindow {
                    return []
                }
            }
            lastPanelId = panelId
            lastAt = at
            return cues
        }
    }

    /// M669-3 Window-menu command mapping.
    enum WindowMenuCommand: Equatable {
        case openPanel
        case closePanel
        case toggleMasterMute(nextMuted: Bool)
        case toggleZen(enteringZen: Bool)
    }

    static func windowMenuCues(
        _ command: WindowMenuCommand,
        isKeyWindow: Bool,
        settings: MacUiCuePolicy667.Settings
    ) -> [MacUiCuePolicy667.Cue] {
        switch command {
        case .openPanel:
            return MacUiCuePolicy667.buttonCues(
                settings)
        case .closePanel:
            return MacUiCuePolicy667
                .panelCloseCues(
                    trigger: .menu,
                    isKeyWindow: isKeyWindow,
                    settings: settings)
        case .toggleMasterMute(let nextMuted):
            return MacUiCuePolicy667
                .masterMuteCues(
                    nextMuted: nextMuted,
                    settings: settings)
        case .toggleZen(let enteringZen):
            return MacUiCuePolicy667.zenCues(
                enteringZen: enteringZen,
                settings: settings)
        }
    }
}

/// M669-4 facade: the one call-site entry point.
/// Settings come from the bound preference keys
/// unless a settings view passes the values it
/// just wrote.
@MainActor
final class MacUiCueCallSitePlayer669 {
    static let shared = MacUiCueCallSitePlayer669()

    private var dispatcher =
        MacUiCueCallSites669.Dispatcher()

    private init() {}

    func storedSettings()
        -> MacUiCuePolicy667.Settings {
        let defaults = UserDefaults.standard
        return MacUiCueCallSites669.settings(
            masterMuted: defaults.object(
                forKey: MacUiCueCallSites669
                    .masterMutedKey) as? Bool,
            uiSoundsOn: defaults.object(
                forKey: MacUiCueCallSites669
                    .uiSoundsOnKey) as? Bool,
            uiInteractionSoundsOn: defaults.object(
                forKey: MacUiCueCallSites669
                    .uiInteractionSoundsOnKey) as? Bool,
            uiSoundsVolume: defaults.object(
                forKey: MacUiCueCallSites669
                    .uiSoundsVolumeKey) as? Double)
    }

    /// AppKit key-window fact (M669-4); without
    /// AppKit there is no window to be key.
    var isKeyWindow: Bool {
        #if canImport(AppKit)
        return NSApp.isActive && NSApp.keyWindow != nil
        #else
        return false
        #endif
    }

    func panelClosed(
        panelId: String,
        trigger: MacUiCuePolicy667.PanelCloseTrigger,
        at: Double = Date().timeIntervalSince1970
    ) {
        let settings = storedSettings()
        perform(
            cues: dispatcher.panelCloseCues(
                panelId: panelId,
                trigger: trigger,
                isKeyWindow: isKeyWindow,
                at: at,
                settings: settings),
            settings: settings)
    }

    func masterMuteChanged(
        nextMuted: Bool,
        settings: MacUiCuePolicy667.Settings? = nil
    ) {
        let settings = settings ?? storedSettings()
        perform(
            cues: MacUiCuePolicy667.masterMuteCues(
                nextMuted: nextMuted,
                settings: settings),
            settings: settings)
    }

    func zenChanged(enteringZen: Bool) {
        let settings = storedSettings()
        perform(
            cues: MacUiCuePolicy667.zenCues(
                enteringZen: enteringZen,
                settings: settings),
            settings: settings)
    }

    func toggleChanged(
        nextOn: Bool,
        settings: MacUiCuePolicy667.Settings? = nil
    ) {
        let settings = settings ?? storedSettings()
        perform(
            cues: MacUiCuePolicy667.toggleCues(
                nextOn: nextOn, settings: settings),
            settings: settings)
    }

    private func perform(
        cues: [MacUiCuePolicy667.Cue],
        settings: MacUiCuePolicy667.Settings
    ) {
        #if canImport(AVFoundation)
        MacUiCuePlayer668.shared.perform(
            cues: cues, settings: settings)
        #endif
    }
}
