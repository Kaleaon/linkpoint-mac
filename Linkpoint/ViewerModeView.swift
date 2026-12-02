import SwiftUI

// MARK: - First-run onboarding (U-56, design §14) — macOS shell side
//
// The welcome sheet the first-run flag presents: shown once per
// install, after the first login attaches and the session cycle
// loads a stored state with firstRun still set
// (`MacViewerModeSessionAdapter.loadStored` sets
// `showOnboarding`). Dismissing the sheet never clears the flag
// — only the successful login the core already performed does
// (D56.3) — so a dismissed sheet presents again on the next
// attach while firstRun is still set, and never again once the
// core has cleared it.
//
// macOS parameters: a sheet attached to the session window
// (keyboard-first — Tab moves through the two choices, Return
// takes the default "Continue in Simplified", Escape dismisses
// with Simplified kept), not a full-screen takeover and not a
// phone-style card stack. The sheet offers the mode choice
// itself: Simplified is the default the core already holds, so
// continuing keeps it; switching flips the mode through the
// adapter (the core re-sends an AgentUpdate at once, D56.6)
// and persists through the store.
//
// The grid's `first_login` flag is NOT this sheet: it is the
// grid's "first login ever for this account", surfaced
// separately in the SessionView grid and the Settings pane
// (D56.3) — this sheet is the install's first run, and the two
// are never conflated. The U-74 first-run offer (text size,
// colourblind preset, reduce motion) is referenced here as the
// next onboarding step, not built here — the accessibility pane
// owns it.

/// The first-run welcome sheet: what Simplified mode is, what
/// it trims, and the one-tap choice. The sheet never invents a
/// mode: the store's state is the source of truth, the adapter
/// is the apply path, and the sheet only offers the two modes
/// the core knows.
struct ViewerModeOnboardingView: View {
    @ObservedObject var store: MacViewerModeStore
    @ObservedObject var adapter: MacViewerModeSessionAdapter

    /// The grid's `first_login` flag for this login, or nil when
    /// the grid did not send it. Shown as one honest line — the
    /// grid's flag, not the install's — and only when present.
    var loginFirstLogin: Bool? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Welcome to Linkpoint")
                .font(.title2)
            Text("You're starting in Simplified mode — fewer menus, a shorter draw distance (64 m, so the world loads faster), and the full viewer one preference away. Nothing is locked: switch to Extended any time in Settings → Viewer Mode.")
            if let loginFirstLogin, loginFirstLogin {
                Text("The grid reports this as the account's first login ever.")
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Simplified hides:")
                    .font(.headline)
                Text("• The Live Material Editor and Chat History entries in the Window menu (the Build and Communicate menus, dropped whole — Scenegate's measured trim).")
                Text("• Nothing else: the full menu bar, the camera floater, and every window stay where they are.")
            }
            .foregroundStyle(.secondary)
            Text("The accessibility first-run offer (text size, colourblind preset, reduce motion) lives in Settings → Accessibility — it is the next onboarding step, not this sheet.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Button("Continue in Simplified") {
                    adapter.dismissOnboarding()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                Spacer()
                Button("Switch to Extended") {
                    var next = store.state
                    next.mode = .extended
                    store.update(next)
                    adapter.setMode(.extended)
                    adapter.dismissOnboarding()
                }
                .help("Switch to the full viewer now — the draw distance goes to 128 m at once and the hidden Window-menu entries return.")
            }
        }
        .padding(24)
        .frame(width: 480)
        // Escape dismisses keeping Simplified (the default the
        // core already holds) — it never switches the mode.
        .onExitCommand { adapter.dismissOnboarding() }
    }
}
