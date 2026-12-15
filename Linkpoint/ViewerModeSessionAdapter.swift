import Foundation
import Observation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides MacViewerSession.swift,
// which constructs the session) that touches the generated
// framework for U-56. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols named
// in docs/U56-MACOS.md — it has NOT been compiled against a
// built framework (no Xcode on this VM; base Apple targets
// UNVERIFIED), and no live `ViewerSession` exists in the shell
// yet (cycle 1), so no live session exists to construct this
// adapter with. The adapter takes the session via `attach(_:)`
// on purpose (the AO adapter's pattern): it cannot be used
// before a session exists, and it never opens a UDP circuit or
// a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the
// module name itself is the first thing to confirm) and correct,
// in this file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `LinkpointBase.ViewerMode.simplified` / `.extended` —
//     Kotlin enum `ViewerMode` (ViewerMode.kt:34, package
//     app.linkpoint.core.mode); the Obj-C export spells enum
//     entries as lower-cased class properties on the enum type.
//     If the header names them differently (`ViewerModeSimplified`,
//     a `shared` accessor, or another shape), correct ONLY the
//     `coreMode(_:)` helper below — every verb call goes through
//     it;
//   * `LinkpointBase.ViewerModeState` — Kotlin data class
//     (ViewerMode.kt:126): `mode` (`ViewerMode`), `firstRun`
//     (Bool); confirm the property names and that the class is
//     visible (not hidden behind a `shared` accessor);
//   * `session.viewerMode.value` — `StateFlow<ViewerModeState>`
//     read (ViewerSession.kt:479); the `.value` read follows the
//     voice adapter's `session.voice.availability.value` pattern;
//   * `session.loginFirstLogin.value` — `StateFlow<Bool?>` read
//     (ViewerSession.kt:489); Kotlin nullable Boolean crosses as
//     `NSNumber?` — confirm the bridging and that an absent flag
//     reads as nil, never false;
//   * `session.setViewerMode(mode:)` (ViewerSession.kt:5206),
//     `session.loadViewerMode(text:)` (:5218) and
//     `session.viewerModeText()` (:5223) — confirm the argument
//     labels (`mode:` / `text:`); Kotlin `String?` crosses as
//     `String?`, so `loadViewerMode(text: nil)` is the fresh
//     default call;
//   * `requireConnected()` — every verb throws when the session
//     is not connected (a Kotlin throw from a non-suspend
//     function crosses as an NSException, which Swift cannot
//     catch). The view model therefore gates every verb button
//     on `isConnected` and the adapter is never called without
//     a live session; if the header shows a safer shape, prefer
//     it.
// Do NOT work around a mismatch by re-implementing the mode
// parse, the defaults bundle, the first-run transition, or the
// AgentUpdate far value in Swift: shared behaviour travels via
// linkpoint-base, always. The shell hands the core a mode and
// reads back the RESULT.

// MARK: - The adapter

/// The U-56 half of the base session, behind a class the
/// Settings pane, the onboarding sheet, and the session screen
/// drive once a session is connected. Constructed with no
/// session; the session cycle calls `attach(session:)` once a
/// `ViewerSession` exists, then `loadStored(_:)` with the
/// store's file text (or nil for a fresh install), and
/// `refreshAfterLogin()` once the login completes so the
/// first-run clearing the core performed in `connect()` is
/// persisted back to the file.
///
/// Threading: the core sends the AgentUpdate on the session's
/// own circuit (`applyViewerMode`, ViewerSession.kt:5948-5952 —
/// an immediate `sendAgentUpdate()` when the mode changes while
/// connected); this adapter adds no thread of its own. The
/// `firstRun` flag the core clears in `connect()` is the only
/// state that changes without a shell call, and the adapter
/// re-reads it (never caches it) through `refreshAfterLogin()`.
///
/// The mode and first-run flag survive disconnect/relog
/// (per-account preference, D56.6); `loginFirstLogin` is
/// per-login and resets on disconnect (ViewerSession.kt:5109) —
/// the adapter mirrors that: `detach()` clears the login flag
/// read-out and leaves the mode alone.
@MainActor
@Observable
final class MacViewerModeSessionAdapter {

    /// The mode the session currently holds, as the core reports
    /// it — or nil while no session is attached. The Settings
    /// pane reads this after attaching so its picker shows what
    /// the session actually has, not what the store last wrote
    /// — the two can disagree until the session cycle applies
    /// the stored value.
    private(set) var currentMode: MacViewerMode?

    /// True while the install first-run flag is still set in the
    /// core — the onboarding sheet's trigger. Set by
    /// `loadStored(_:)` when the loaded state has firstRun, and
    /// cleared by `refreshAfterLogin()` once the core has
    /// cleared it on login. Dismissing the sheet (below) never
    /// clears this: only a successful login does (D56.3).
    private(set) var firstRun: Bool = false

    /// True while the onboarding sheet is presented. Set when
    /// the loaded state has firstRun; cleared by dismissing the
    /// sheet. The sheet's dismissal is presentation only — the
    /// flag itself clears on login, never on dismiss.
    var showOnboarding: Bool = false

    /// The grid's `first_login` flag for this login, or nil when
    /// the grid did not send it (the local OpenSim does not) or
    /// no session is attached. Per-login: `detach()` clears it.
    /// Never conflated with `firstRun` — the two flags are
    /// different things (D56.3).
    private(set) var loginFirstLogin: Bool?

    /// True while a live session is attached. The pane reads
    /// "Not connected" until the session cycle attaches one.
    private(set) var isConnected: Bool = false

    /// The last load / apply failure, in plain words, or nil
    /// when the last action succeeded. The pane shows this; it
    /// never shows a stack trace.
    private(set) var lastError: String?

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?

    // MARK: - Session cycle

    /// Attach the live session. The session cycle calls this
    /// once a `ViewerSession` exists, then `loadStored(_:)` with
    /// the store's file text — attach loads nothing and applies
    /// nothing on its own, so the adapter holds no mode until
    /// the stored value is loaded into the core. Until then the
    /// adapter holds no read-out and the pane never applies.
    func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        if !isConnected { isConnected = true }
        refreshReadout()
    }

    /// Detach on logout / teardown. The mode read-out clears
    /// with the session and the per-login flag clears too; the
    /// mode file is untouched, and the core's mode is left
    /// as-is: the next login loads its own account's file over
    /// it. `showOnboarding` clears — a sheet for a torn-down
    /// session must never linger.
    func detach() {
        session = nil
        if isConnected { isConnected = false }
        if currentMode != nil { currentMode = nil }
        if loginFirstLogin != nil { loginFirstLogin = nil }
        if firstRun { firstRun = false }
        if showOnboarding { showOnboarding = false }
        if lastError != nil { lastError = nil }
    }

    /// Alias the session window's Log Out path uses, matching
    /// the other adapters' `resetOnDisconnected` spelling.
    func resetOnDisconnected() {
        detach()
    }

    // MARK: - Verbs (the session surface, ViewerSession.kt:5204-5223)

    /// Load the stored mode state into the core
    /// (`loadViewerMode`, ViewerSession.kt:5218-5220): nil means
    /// no stored preference (fresh install) — the core takes
    /// the fresh default, Simplified with first run pending.
    /// A stored text parses per `ViewerModeState.parse`
    /// (fail-open to Extended on a corrupt file). Safe to call
    /// while connected (the far update goes out, as in
    /// `setViewerMode`). When the loaded state has firstRun,
    /// the onboarding sheet presents — the sheet is the
    /// first-run presentation, and it shows once per install,
    /// not once per login.
    func loadStored(_ text: String?) {
        guard let session else {
            let line = "No session connected — the stored mode cannot be loaded yet."
            if lastError != line { lastError = line }
            return
        }
        session.loadViewerMode(text: text)
        if lastError != nil { lastError = nil }
        refreshReadout()
        if firstRun, !showOnboarding {
            showOnboarding = true
        }
    }

    /// Apply a mode change (`setViewerMode`,
    /// ViewerSession.kt:5206-5208): the mode stays until the
    /// user flips it again — changing mode never touches the
    /// first-run flag. When connected, an AgentUpdate goes out
    /// immediately so the simulator re-streams at the new
    /// mode's draw distance at once (D56.6); the caller
    /// persists the new state with `viewerModeText()` (the
    /// Settings pane writes the store, which is the persistence
    /// owner — this adapter never writes a file). A repeated
    /// call with the same mode is a no-op — the core's
    /// `applyViewerMode` already guards the AgentUpdate on the
    /// mode actually changing, and the mirror must not re-apply
    /// a value the core already holds.
    func setMode(_ mode: MacViewerMode) {
        guard let session else {
            let line = "No session connected — the mode change is stored locally and applies on the next login."
            if lastError != line { lastError = line }
            return
        }
        guard mode != currentMode else { return }
        session.setViewerMode(mode: Self.coreMode(mode))
        if lastError != nil { lastError = nil }
        refreshReadout()
    }

    /// The core's current mode state, serialized for the
    /// shell's per-account file (`viewerModeText`,
    /// ViewerSession.kt:5223) — the exact
    /// `linkpoint-viewer-mode v1` text. The session cycle
    /// reads this after login (when the core has cleared
    /// `firstRun`) and hands it to the store's `saveCoreText(_:)`.
    /// Nil while no session is attached — the store keeps its
    /// own text then.
    func viewerModeText() -> String? {
        guard let session else { return nil }
        return session.viewerModeText()
    }

    /// Re-read the core's mode state after login completes:
    /// the core cleared `firstRun` in `connect()` (D56.3), so
    /// the read-out and the onboarding flag follow it, and the
    /// returned text is what the store persists. Returns nil
    /// while no session is attached.
    @discardableResult
    func refreshAfterLogin() -> String? {
        guard session != nil else { return nil }
        refreshReadout()
        if firstRun { firstRun = false }
        if showOnboarding { showOnboarding = false }
        return viewerModeText()
    }

    /// Dismiss the onboarding sheet. Presentation only — the
    /// first-run flag itself is untouched (only a successful
    /// login clears it, D56.3), so dismissing the sheet never
    /// skips onboarding forever: the sheet presents again on
    /// the next attach while firstRun is still set.
    func dismissOnboarding() {
        if showOnboarding { showOnboarding = false }
    }

    // MARK: - Read-out

    /// Re-read the core's mode state, first-run flag, and the
    /// grid's `first_login` flag into the published read-outs.
    /// Called after attach, after every verb, and after login.
    /// The `firstRun` read here is the core's own value — the
    /// adapter never caches it across a login.
    func refreshReadout() {
        guard let session else {
            if currentMode != nil { currentMode = nil }
            if loginFirstLogin != nil { loginFirstLogin = nil }
            if firstRun { firstRun = false }
            return
        }
        let state = session.viewerMode.value
        let mode = macMode(from: state.mode)
        if currentMode != mode { currentMode = mode }
        if firstRun != state.firstRun {
            firstRun = state.firstRun
        }
        let flag = session.loginFirstLogin.value as? Bool
        if loginFirstLogin != flag { loginFirstLogin = flag }
    }

    // MARK: - Bridging helpers (FIRST XCODE BUILD pins — see the banner)

    /// The core's `ViewerMode` for a shell mode. Correct ONLY
    /// this helper if the generated header names the enum
    /// entries differently.
    private static func coreMode(_ mode: MacViewerMode) -> LinkpointBase.ViewerMode {
        switch mode {
        case .simplified: return LinkpointBase.ViewerMode.simplified
        case .extended: return LinkpointBase.ViewerMode.extended
        }
    }

    /// The shell mode for a core `ViewerMode`. The core has no
    /// third mode — the default arm is unreachable, and it
    /// fails OPEN to Extended, matching the core's own parse
    /// rule (D56.2): an unknown mode must never silently strip
    /// features.
    private func macMode(from core: LinkpointBase.ViewerMode) -> MacViewerMode {
        if core == LinkpointBase.ViewerMode.simplified {
            return .simplified
        }
        return .extended
    }
}
