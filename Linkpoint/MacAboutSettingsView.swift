import SwiftUI

// MARK: - About pane (mirror cycle 110, TPV)
//
// The Settings window's About pane — the Android fix's
// Settings/About header (`MoreScreens.kt:290`), translated to
// macOS parameters: a Settings tab (the last one, after Updates),
// keyboard-first like every other pane, no store of its own —
// it reads the build version and the disclosure straight from
// their sources. It shows:
//   * the running build's real version (the same
//     `MacLoginParameters.viewerVersion` the login path will send
//     once base lands the field — see CoreLoginService.swift),
//     with the build number beside it;
//   * the not-Linden-Lab disclosure, verbatim (the exact in-app
//     string, `MacLindenDisclosure.text` — never the README's
//     shorter paraphrase);
//   * where Terms of Service acceptance lives: per grid, on the
//     login screen — accepting on one grid never accepts another —
//     with the per-grid acceptance state as it stands now, so a
//     user can see at a glance which grids they have accepted.
// Un-accepting happens on the login screen (the checkbox there
//     is the only writer), never from this pane — this pane is a
//     read-out, not a second gate.

struct MacAboutSettingsView: View {
    /// The ToS acceptance store (the login screen's writer). Read
    /// live on every appearance, so an acceptance made on the
    /// login screen shows here without a relaunch.
    var tosAcceptance = MacTosAcceptanceStore()

    /// The version line: the marketing version the build was
    /// stamped with, and the build number. Both come from the
    /// bundle, never a hardcoded string.
    private var versionLine: String {
        "Version \(MacLoginParameters.viewerVersion) (build \(MacLoginParameters.buildNumber))"
    }

    /// One row per built-in grid: label + accepted state. Custom
    /// grids are listed only when one has been accepted (their
    /// storage keys carry the login URL — see
    /// `MacTosAcceptanceStore.storageKey` — so a bare key list
    /// would print URLs; the accepted-custom count is the honest
    /// summary instead).
    private var tosRows: [(label: String, accepted: Bool)] {
        let accepted = tosAcceptance.allAccepted()
        var rows = LinkpointGrid.builtIn.map { grid in
            (label: grid.label,
             accepted: accepted[MacTosAcceptanceStore.storageKey(for: grid)] != nil)
        }
        let customCount = accepted.keys.filter { $0.hasPrefix("custom") }.count
        if customCount > 0 {
            rows.append((label: "\(customCount) custom grid\(customCount == 1 ? "" : "s")",
                         accepted: true))
        }
        return rows
    }

    var body: some View {
        Form {
            Section("Linkpoint") {
                Text(versionLine)
                Text(MacLindenDisclosure.text)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Terms of Service") {
                Text("Each grid's Terms of Service are accepted on the login screen, per grid — accepting on one grid never accepts another. Un-check the box on the login screen to withdraw an acceptance.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                ForEach(tosRows, id: \.label) { row in
                    HStack {
                        Text(row.label)
                        Spacer()
                        Text(row.accepted ? "Accepted" : "Not accepted")
                            .foregroundStyle(row.accepted ? .secondary : .primary)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
