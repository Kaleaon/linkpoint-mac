import SwiftUI

// MARK: - Unified Account Hub (mirror cycle 345, Android a60b1d1c)
//
// The macOS translation of the Android trunk's unified Account
// Hub (`ui/Root.kt`, blob
// `18fa1635f1171abffbc2b5e452f6180025ac969a` — fetched fresh
// from the `a60b1d1c` tree this cycle): `HeaderActionIcons`
// (:598) replaced the standalone top-bar Log Out + My Profile
// buttons with one avatar + presence-dot button opening a
// sheet (:640-906) — Resident header (name, grid, presence,
// L$ balance), Presence quick-switch strip + Auto-Reply,
// Teleport History back/forward, Switch Alt Account, and a
// separated safe Log Out footer. The standalone logout button
// is GONE on Android; it is gone here too (D-C345-1).
//
// macOS parameters throughout (translation, never a copy):
// the sheet is a popover anchored to the account button in
// the scaffold's window-button row (a SwiftUI Menu cannot
// host the rich header + presence strip + separated footer);
// Escape dismisses it natively; the Log Out footer keeps the
// default-action shortcut the old standalone button owned.
// The docked-root header does NOT mount the hub yet —
// follow-up, same as the cycle-343 docked-header chip note.
//
// What the hub does NOT carry this cycle (D-C345-6, honest
// omissions, not silent drops):
// - My Profile row: no profile window exists on macOS yet.
// - Teleport History section: the history lives in
//   `MacRadarSessionAdapter`, whose first instance the
//   root dispatcher owns since mirror cycle 357 — it is
//   still not instantiated at app level and is not a
//   SessionView param, so the hub cannot read it yet;
//   hoisting the adapter to the App level is the
//   follow-up that wires this section. `navigateBack` /
//   `navigateForward` return a target entry with no
//   teleport-execution verb behind it yet. The
//   History menu (⌘[ / ⌘]) stays the Back/Forward surface.
// - The hub never claims a live value it has not read:
//   balance is "L$ —" until the first MoneyBalanceReply
//   (cycle-77 rule), presence is the adapter's live status,
//   the saved-account count is the login view model's list.
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending): none new — the
// view uses only in-tree types (`MacPresenceSessionAdapter`,
// `MacPresenceStatus`) plus SwiftUI.

/// The trunk's Account Hub, as a popover view. The caller
/// supplies the resident facts; the view never reads the
/// session or the grid itself, so it cannot show a value the
/// caller did not hand it.
struct MacAccountHubView: View {
    /// Resident display name — the live session's full name.
    var residentName: String
    /// Human grid label — `LoginViewModel.grid.label`.
    var gridLabel: String
    /// Balance text — "L$ 1,234" or "L$ —" (cycle-77 rule).
    var balanceText: String
    /// Saved-account count — `LoginViewModel.savedAccounts.count`.
    var savedAccountCount: Int
    /// Presence surface (cycle 343): live status + setter.
    @ObservedObject var presenceAdapter: MacPresenceSessionAdapter
    /// Close the popover (the caller owns the presentation).
    var onClose: () -> Void
    /// The session's Log Out cascade (the old standalone
    /// button's action, moved here verbatim — D-C345-5).
    var onLogOut: () -> Void

    @Environment(\.openWindow) private var openWindow
    // Mirror cycle 490 (Android PR #177(a)): Log Out
    // confirms first and is never the default action,
    // so Return cannot log the user out.
    @State private var confirmLogOut = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Resident header — Root.kt :730-760: avatar +
            // presence dot, name, "grid · status · balance".
            HStack(spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(.tint)
                    Circle()
                        .fill(dotColor)
                        .frame(width: 11, height: 11)
                        .overlay(Circle().stroke(Color(nsColor: .controlBackgroundColor), lineWidth: 1.5))
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(residentName)
                        .font(.headline)
                        .lineLimit(1)
                    Text("\(gridLabel) · \(presenceAdapter.config.status.label) · \(balanceText)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Account: \(residentName), \(gridLabel), \(presenceAdapter.config.status.label), \(balanceText)")

            Divider()

            // Presence quick-switch strip — Root.kt :765-796:
            // one chip per status, active = current status.
            HStack {
                Text("Presence")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Spacer()
                Button("Auto-Reply") {
                    onClose()
                    openWindow(id: "presence")
                }
                .accessibilityIdentifier("mac_account_hub_autoreply_button")
                .help("Open the Presence window — Away / Busy auto-reply text and the Busy teleport auto-decline.")
            }
            HStack(spacing: 6) {
                ForEach(MacPresenceStatus.allCases) { status in
                    Button {
                        presenceAdapter.setPresenceStatus(status)
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(dotColor(for: status))
                                .frame(width: 8, height: 8)
                            Text(status.shortLabel)
                                .font(.subheadline)
                                .fontWeight(.semibold)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                    }
                    .buttonStyle(.bordered)
                    .tint(presenceAdapter.config.status == status ? .accentColor : .secondary)
                    .accessibilityIdentifier("mac_account_hub_presence_\(status.rawValue.lowercased())")
                    .help("Set presence to \(status.label).")
                }
            }

            Divider()

            // Switch Alt Account — Root.kt :836-868: the row
            // opens the alt switcher; the supporting line is
            // the trunk's wording verbatim (D-C345-4).
            Button {
                onClose()
                openWindow(id: "alt-switcher")
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "person.2.arrow.trianglehead.counterclockwise")
                        .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Switch Alt Account")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                        Text(altSupportingText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("mac_account_hub_alt_switcher_button")
            .help("Open the Switch Alt window — switch to a saved account or remove one.")

            Divider()

            // Separated safe Log Out footer — Root.kt :874-893:
            // never accidentally tapped next to anything else;
            // the trunk's error-outline styling, translated to
            // a bordered destructive button. Closes the hub
            // first, then runs the session's Log Out cascade.
            Button(role: .destructive) {
                confirmLogOut = true
            } label: {
                HStack {
                    Spacer()
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                    Text("Log Out")
                        .fontWeight(.semibold)
                    Spacer()
                }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("mac_account_hub_logout_button")
            .alert(MacConfirmUndoPolicy490.logOutTitle,
                   isPresented: $confirmLogOut) {
                Button(MacConfirmUndoPolicy490.logOutConfirmLabel,
                       role: .destructive) {
                    onClose()
                    onLogOut()
                }
                Button(MacConfirmUndoPolicy490.cancelLabel, role: .cancel) {}
            } message: {
                Text(MacConfirmUndoPolicy490.logOutMessage)
            }
            .help("Log out — tears down local session state and returns to the login screen.")
        }
        .padding(16)
        .frame(width: 340)
    }

    /// The trunk's alt-row supporting line verbatim
    /// (Root.kt :845-851): count when more than one
    /// account is saved, the manage line otherwise.
    var altSupportingText: String {
        if savedAccountCount > 1 {
            return "\(savedAccountCount) saved accounts ready"
        }
        return "Manage saved accounts & instant switching"
    }

    /// The presence dot colour — verbatim from
    /// `MacPresenceStatusChip.dotColor` (cycle 343):
    /// online green, away orange, busy red.
    var dotColor: Color { dotColor(for: presenceAdapter.config.status) }

    func dotColor(for status: MacPresenceStatus) -> Color {
        switch status {
        case .online: return .green
        case .away: return .orange
        case .busy: return .red
        }
    }
}
