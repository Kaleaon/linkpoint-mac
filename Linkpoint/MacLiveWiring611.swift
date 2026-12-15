import SwiftUI

// Mirror cycle 611 (macOS): live-wiring slice for the
// cycle-609 world-tools contract (Apple PR #167) and the
// cycle-608 daily-driver localization contract (Apple
// PR #187). Until now both were policy only, referenced
// by no SwiftUI entry point (gaps G-609-mac-1 /
// G-608-mac-1). This file is the entry point: an
// app-level adapter, an auxiliary World Tools window,
// and the state the app-global menu bar reads.
//
// macOS translation, never an iOS copy: mouse+keyboard,
// menu bar, multi-window resizable desktop, macOS
// sandbox. The tools live in an auxiliary window beside
// the world window; only while that window is key does
// its capability snapshot drive the menu bar
// (MacWorldTools609.menuItemEnabled), and absent
// capabilities stay present-but-disabled in the menu,
// never hidden and never enabled into a fake success.
// Every user-facing string in the window and menu goes
// through macLocalizedString with a dotted catalog key
// (en/fr/ja in Localizable.xcstrings), and the window's
// effective locale is resolved through
// MacDailyDriverLocalization608.effectiveLocale:
// auxiliary windows keep their own locale context, the
// menu bar follows the key window, login (pre-auth)
// would use the system locale.
//
// Honest state: no base capability probe is attached
// yet (the macosArm64/macosX64 framework seam is the
// session cycle's), so the adapter starts with no
// capabilities and probeFinished == false. The window
// therefore reads pending / not-connected and every
// menu verb stays disabled. Nothing here invents a
// capability, a probe result, or a protocol verb; the
// session cycle attaches the real probe through
// applyProbe(caps:generation:finished:) and stale
// generations are ignored by the 609 contract.
// UNVERIFIED-ON-APPLE (no Xcode here).

/// App-level world-tools state shared by the auxiliary
/// window and the menu bar. One adapter for the whole
/// multi-window app (the voice/moderation precedent);
/// the account follows the login, and a new login
/// starts a new session generation so a probe from a
/// previous login can never enable a verb.
final class MacWorldTools611Adapter: ObservableObject {
    @Published private(set) var account: String?
    @Published private(set) var caps =
        MacWorldTools609.Capabilities.none
    @Published private(set) var probeFinished = false
    @Published private(set) var sessionGeneration = 0
    /// True only while the World Tools window is the key
    /// window; the menu bar follows the key window only.
    @Published var toolsWindowIsKey = false

    /// The login changed: drop every capability from the
    /// previous login and advance the generation (logout
    /// returns to generation 0, where no probe is ever
    /// accepted — 609 probeAccepted requires > 0).
    func setAccount(_ newAccount: String?) {
        guard newAccount != account else { return }
        account = newAccount
        caps = .none
        probeFinished = false
        toolsWindowIsKey = false
        sessionGeneration = newAccount == nil
            ? 0 : sessionGeneration + 1
    }

    /// The session cycle's probe seam. A probe tagged
    /// with a stale generation (window reopened after
    /// relogin) is ignored, not applied.
    func applyProbe(caps newCaps: MacWorldTools609.Capabilities,
                    generation: Int, finished: Bool) {
        guard MacWorldTools609.probeAccepted(
            probeGeneration: generation,
            sessionGeneration: sessionGeneration)
        else { return }
        caps = newCaps
        probeFinished = finished
    }

    func panelState(
        _ capability: MacWorldTools609.Capability
    ) -> MacWorldTools609.PanelState {
        MacWorldTools609.panelState(
            capability: capability, caps: caps,
            probeFinished: probeFinished)
    }

    /// Menu-bar gate: present-but-disabled unless the
    /// tools window is key and its snapshot holds the
    /// capability.
    func menuEnabled(
        _ capability: MacWorldTools609.Capability
    ) -> Bool {
        MacWorldTools609.menuItemEnabled(
            capability: capability,
            keyWindowCaps: account == nil ? nil : caps,
            isKeyWindow: toolsWindowIsKey)
    }

    /// Destructive verbs additionally need the
    /// window-attached sheet confirmation (609 policy:
    /// destructive button never default, Escape cancels).
    func destructiveAllowed(
        _ capability: MacWorldTools609.Capability,
        confirmedInSheet: Bool
    ) -> Bool {
        MacWorldTools609.destructiveAllowed(
            capability: capability, caps: caps,
            confirmedInSheet: confirmedInSheet)
    }
}

/// The localization half of the wiring: the surfaces
/// this entry point actually serves, resolved through
/// the 608 contract instead of ad-hoc locale picks.
enum MacLocalization611 {
    /// The menu this entry point drives is the 608
    /// registry's appShellAndMenuBar surface. The tools
    /// window itself is an auxiliary window; the 608
    /// locale rule keys off window kind, so any
    /// auxiliary-kind surface expresses it exactly.
    static let menuSurface =
        MacDailyDriverLocalization608.Surface.appShellAndMenuBar
    static let auxiliaryKindSurface =
        MacDailyDriverLocalization608.Surface.minimap

    /// Effective locale for the tools window (auxiliary:
    /// keeps its own context) and for the menu bar
    /// (follows the key window). Pre-auth the account
    /// locale is nil and the system locale wins.
    static func toolsWindowLocale(
        windowLocale: String, keyWindowLocale: String,
        systemLocale: String, accountLocale: String?
    ) -> String {
        MacDailyDriverLocalization608.effectiveLocale(
            surface: auxiliaryKindSurface,
            windowLocale: windowLocale,
            keyWindowLocale: keyWindowLocale,
            systemLocale: systemLocale,
            accountLocale: accountLocale)
    }

    static func menuBarLocale(
        windowLocale: String, keyWindowLocale: String,
        systemLocale: String, accountLocale: String?
    ) -> String {
        MacDailyDriverLocalization608.effectiveLocale(
            surface: menuSurface, windowLocale: windowLocale,
            keyWindowLocale: keyWindowLocale,
            systemLocale: systemLocale,
            accountLocale: accountLocale)
    }

    /// Catalog keys this entry point references; every
    /// one must exist in Localizable.xcstrings with
    /// en/fr/ja (608 catalog parity). Capability keys
    /// are derived from the 609 capability raw values.
    static var referencedKeys: [String] {
        var keys = [
            "macos.world_tools.menu",
            "macos.world_tools.open",
            "macos.world_tools.title",
            "macos.world_tools.not_connected",
            "macos.world_tools.pending",
            "macos.world_tools.ready",
            "macos.world_tools.read_only",
            "macos.world_tools.destructive_note",
            "macos.world_tools.locale_line",
        ]
        for capability in MacWorldTools609.Capability.allCases {
            keys.append(
                "macos.world_tools.capability."
                    + capability.rawValue)
        }
        return keys
    }
}

/// The auxiliary World Tools window: one row per 609
/// capability with its honest panel state. Read-only
/// until the session cycle attaches the base probe;
/// rows never offer a verb the snapshot cannot back.
struct MacWorldTools611View: View {
    @ObservedObject var adapter: MacWorldTools611Adapter
    /// Resolved account/system locale code from the app
    /// (MacLanguageResolver), nil pre-auth.
    var accountLocale: String?
    @Environment(\.controlActiveState)
    private var controlActiveState

    private var effectiveLocale: String {
        MacLocalization611.toolsWindowLocale(
            windowLocale: accountLocale ?? "",
            keyWindowLocale: accountLocale ?? "",
            systemLocale: macSystemLanguage(),
            accountLocale: accountLocale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(macLocalizedString("macos.world_tools.title"))
                .font(.headline)
            if adapter.account == nil {
                Text(macLocalizedString(
                    "macos.world_tools.not_connected"))
                    .foregroundStyle(.secondary)
            }
            List(MacWorldTools609.Capability.allCases,
                 id: \.rawValue) { capability in
                HStack {
                    Text(macLocalizedString(
                        "macos.world_tools.capability."
                            + capability.rawValue))
                    Spacer()
                    Text(stateLabel(capability))
                        .foregroundStyle(.secondary)
                }
            }
            Text(macLocalizedString(
                "macos.world_tools.destructive_note"))
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(macLocalizedString(
                "macos.world_tools.locale_line",
                vars: ["locale": effectiveLocale]))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(minWidth: 460, minHeight: 420)
        .onAppear {
            adapter.toolsWindowIsKey =
                controlActiveState == .key
        }
        .onChange(of: controlActiveState) { _, newValue in
            adapter.toolsWindowIsKey = newValue == .key
        }
        .onDisappear {
            adapter.toolsWindowIsKey = false
        }
    }

    private func stateLabel(
        _ capability: MacWorldTools609.Capability
    ) -> String {
        switch adapter.panelState(capability) {
        case .ready:
            return macLocalizedString(
                "macos.world_tools.ready")
        case .pending:
            return macLocalizedString(
                "macos.world_tools.pending")
        case .readOnly:
            return macLocalizedString(
                "macos.world_tools.read_only",
                vars: ["capability": capability.rawValue])
        }
    }
}
