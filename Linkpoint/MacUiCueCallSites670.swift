import Foundation

// Mirror cycle 670 (macOS) — bell / selection /
// tab cue call sites, the queued c669 follow-up
// (c669 landed settings/coalescing panel-close/
// menu; bell/selection/tab stayed queued).
//
// Contract (M670):
//  - M670-1 bell: macOS has no notification-bell
//    button; its translation is the Messages
//    raise (Panels launcher / menu-bar Panels
//    menu funnel, `togglePanelFromLauncher`
//    opening `chat.im`). A user bell press in
//    the key window emits exactly the c667
//    button-tap; a programmatic raise (restore,
//    deep link, badge refresh) and a press in a
//    background window are silent. Closing
//    Messages is not a bell press — it already
//    emits the single c669 panel-close cue.
//  - M670-2 selection: a user selection change
//    in the key window emits the c667
//    selection-tick only when the value
//    actually changes (layout-pack picker:
//    compared before/after the switch, so a
//    rejected pack stays silent). Programmatic
//    selection (layout restore, search jump)
//    and background-window changes are silent.
//  - M670-3 tab: a user tab change in the key
//    window emits the c667 tab-switch only on
//    an actual change (legacy-strip TabView,
//    LOCAL/IM/GROUP chat-mode segmented
//    picker). Programmatic tab selection
//    (`raisePanel` legacy selection, restore)
//    and re-selecting the current tab are
//    silent — never stacked with button-tap.
//
// macOS parameters, translation not copy:
// mouse/keyboard/menu triggers, key-window
// gating via AppKit (c669 facade), settings
// from the c669 bound preference keys, performer
// is the c668 player. No iOS shell code, no
// audio-session categories.
// UNVERIFIED-ON-APPLE: no Xcode/audio hardware
// on this VM.

enum MacUiCueCallSites670 {
    /// Who caused the change. Only a user
    /// gesture in the key window cues.
    enum Origin: Equatable {
        case user
        case programmatic
    }

    private static func userInKeyWindow(
        _ origin: Origin, _ isKeyWindow: Bool
    ) -> Bool {
        origin == .user && isKeyWindow
    }

    /// M670-1 bell press = button-tap.
    static func bellCues(
        origin: Origin,
        isKeyWindow: Bool,
        settings: MacUiCuePolicy667.Settings
    ) -> [MacUiCuePolicy667.Cue] {
        guard userInKeyWindow(origin, isKeyWindow)
        else { return [] }
        return MacUiCuePolicy667.buttonCues(settings)
    }

    /// M670-2 selection tick on actual change.
    static func selectionCues<T: Equatable>(
        from: T,
        to: T,
        origin: Origin,
        isKeyWindow: Bool,
        settings: MacUiCuePolicy667.Settings
    ) -> [MacUiCuePolicy667.Cue] {
        guard userInKeyWindow(origin, isKeyWindow)
        else { return [] }
        return MacUiCuePolicy667.selectionCues(
            from: from, to: to, settings: settings)
    }

    /// M670-3 tab-switch on actual change.
    static func tabCues<T: Equatable>(
        from: T,
        to: T,
        origin: Origin,
        isKeyWindow: Bool,
        settings: MacUiCuePolicy667.Settings
    ) -> [MacUiCuePolicy667.Cue] {
        guard userInKeyWindow(origin, isKeyWindow)
        else { return [] }
        return MacUiCuePolicy667.tabCues(
            from: from, to: to, settings: settings)
    }
}

/// M670 facade: bell/selection/tab entry points.
/// Settings and the key-window fact come from
/// the c669 facade; performance is the c668
/// player, exactly as c669.
@MainActor
final class MacUiCueCallSitePlayer670 {
    static let shared = MacUiCueCallSitePlayer670()

    private init() {}

    func bellPressed() {
        let base = MacUiCueCallSitePlayer669.shared
        let settings = base.storedSettings()
        perform(
            cues: MacUiCueCallSites670.bellCues(
                origin: .user,
                isKeyWindow: base.isKeyWindow,
                settings: settings),
            settings: settings)
    }

    func selectionChanged<T: Equatable>(
        from: T, to: T
    ) {
        let base = MacUiCueCallSitePlayer669.shared
        let settings = base.storedSettings()
        perform(
            cues: MacUiCueCallSites670.selectionCues(
                from: from,
                to: to,
                origin: .user,
                isKeyWindow: base.isKeyWindow,
                settings: settings),
            settings: settings)
    }

    func tabChanged<T: Equatable>(from: T, to: T) {
        let base = MacUiCueCallSitePlayer669.shared
        let settings = base.storedSettings()
        perform(
            cues: MacUiCueCallSites670.tabCues(
                from: from,
                to: to,
                origin: .user,
                isKeyWindow: base.isKeyWindow,
                settings: settings),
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
