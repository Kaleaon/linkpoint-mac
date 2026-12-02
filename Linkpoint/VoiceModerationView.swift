import SwiftUI

// MARK: - Voice moderation window (U-62, design §14) — macOS shell side
//
// The shell UI layer on top of MacVoiceModerationAdapter: the
// Nearby-voice participant list, the "Moderation options"
// context menu, the self-mute banner, and the status line.
// It translates the Windows session-172 moderation-menu spec
// (voice-moderation-menu-spec.md, read-only — D-VMM-1–D-VMM-8)
// into macOS parameters:
//
//   * Host: the Conversations floater's Nearby-voice list
//     (CHAT · 2010 LOCAL mode) becomes a resizable desktop
//     window + a section of the session window — a List beside
//     the local transcript's place, not a phone-style sheet.
//   * Menu: right-click (or Ctrl-click) on a participant row
//     opens a SwiftUI context menu, built fresh on every open
//     (D-VMM-6); a per-row "Moderation…" Menu button is the
//     keyboard path — Tab to it, Space to open, arrows to
//     choose — the shell must offer a keyboard path, not
//     mouse-only (Windows spec §2.2).
//   * Hidden, never disabled (D-VMM-3): the submenu is absent
//     when the local user is not a moderator right now.
//   * All four actions, always offered, no toggle (D-VMM-4).
//   * Personal mute is a separate row toggle ("Mute for me
//     only"), never inside the submenu (D-VMM-5).
//   * Every action reports a status line (D-VMM-7).
//   * Same-region only, by construction (D-VMM-8): rows exist
//     only for current-region participants.
//
// The trust-rank badge appears in the menu header only
// (`<display name> — <rank>`, Windows spec §7) — the
// nameplate badge is a separate follow-up. The badge is
// display-only: no menu item is gated or labelled by it, and
// it is never presented as moderation authority.
//
// The trust-rank badge appears on the conversation-list row
// as well as in the menu header (mirror cycle 58, O-VMM-6
// conversation-list half): a small display-only rank label
// beside the level. The in-world 3D nameplate badge is still
// a follow-up — no nameplate view exists in the macOS tree
// yet, so there is nothing to attach it to.
//
// FIRST XCODE BUILD items (no Xcode on this VM, Apple proof
// pending): the `List` / `contextMenu` / `Menu` shapes, the
// per-row Menu button focus order, and the WindowGroup
// wiring in LinkpointApp. The adapter and the model are
// framework-free and vector-verified.

/// The moderation window / session-window section: the
/// Nearby-voice participant list with its moderation menu.
struct VoiceModerationView: View {
    @ObservedObject var adapter: MacVoiceModerationAdapter
    /// The account the list belongs to (full name) — nil until
    /// logged in, and the view says so rather than showing a
    /// participant list against nothing.
    var account: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // The self-mute banner (Windows spec §6): a
            // moderator muted the LOCAL user. The notification
            // wording here is Linkpoint's own — the viewer's
            // exact `NearbyVoiceMutedByModerator` string comes from
            // its `notifications.xml` at implementation time
            // (G2 — do not invent the viewer string), and the
            // notification carries NO moderator name until
            // O-B8.12-7 is answered (the core event carries only
            // the bool). The banner never names a moderator.
            if adapter.selfMutedByModerator {
                VStack(alignment: .leading, spacing: 4) {
                    Text("A moderator muted your voice.")
                        .font(.headline)
                    Text("Your microphone is muted. Press push-to-talk again to speak — the microphone is not re-enabled automatically.")
                        .foregroundStyle(.secondary)
                }
                .padding(8)
                .background(Color.yellow.opacity(0.15))
                .cornerRadius(8)
            }

            // The microphone's push-to-talk state as the adapter
            // shows it. An unmute never re-enables it — this line
            // is the visible half of that rule.
            Text(adapter.microphoneEnabled
                ? "Microphone: live."
                : "Microphone: muted — press push-to-talk to speak.")
                .foregroundStyle(.secondary)

            if account == nil {
                Text("Voice moderation needs a login — no session connected.")
                    .foregroundStyle(.secondary)
            } else if adapter.participants.isEmpty {
                Text("No one is in voice range.")
                    .foregroundStyle(.secondary)
            } else {
                List(adapter.participants) { participant in
                    VoiceModerationRow(
                        participant: participant,
                        rank: adapter.trustRank(for: participant.agentId),
                        isPersonalMuted: adapter.personalMutedIds.contains(participant.agentId),
                        menuItems: adapter.menuItems(for: participant),
                        onModerate: { action in adapter.perform(action, for: participant) },
                        onTogglePersonalMute: { adapter.togglePersonalMute(for: participant) },
                        suggestedLocalMute: adapter.suggestedLocalMute(for: participant.agentId))
                }
                .frame(minHeight: 160)
            }

            // The status line (D-VMM-7): every action reports
            // here, success or failure reason — never silently.
            VStack(alignment: .leading, spacing: 2) {
                Text(adapter.statusLine)
                Text(adapter.statusDetail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// One participant row: display name, speaking indicator,
/// level, the unattributed "muted" tag, the personal-mute
/// affordance, and the moderation menu (context menu +
/// keyboard Menu button). The row shows the current muted
/// state WITHOUT attributing its source — `muted` conflates
/// moderator mute with the personal-mute echo (Windows spec
/// §2.3 / K3), so the tag is "muted", never "muted by a
/// moderator" or "muted by you".
private struct VoiceModerationRow: View {
    var participant: MacVoiceParticipant
    var rank: MacTrustRank
    var isPersonalMuted: Bool
    /// Nil when the local user is not a moderator — the
    /// submenu is then absent, never disabled (D-VMM-3).
    var menuItems: [MacModerationMenuItem]?
    var onModerate: (MacModerationAction) -> Void
    var onTogglePersonalMute: () -> Void
    /// The local-mute default for this participant (Nuisance
    /// always; brand-new stranger only in a crowded parcel).
    /// Shown as a hint, never applied silently — the shell
    /// applies it only through the personal-mute affordance.
    var suggestedLocalMute: Bool

    var body: some View {
        HStack(spacing: 8) {
            // Speaking indicator + level (read-only — the
            // shell never recomputes a level).
            Circle()
                .fill(participant.speaking ? Color.green : Color.gray.opacity(0.4))
                .frame(width: 8, height: 8)
                .help(participant.speaking ? "Speaking" : "Not speaking")
            VStack(alignment: .leading, spacing: 2) {
                Text(participant.displayName)
                HStack(spacing: 6) {
                    // The trust-rank badge, conversation-list
                    // half of O-VMM-6 (mirror cycle 58):
                    // display-only, always shown, never gating
                    // anything — the same label the menu header
                    // shows, so the row and the menu agree.
                    Text(rank.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .help("Trust rank — display only. It gates nothing server-side and confers no moderation power.")
                    Text("Level \(Int(participant.level * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if participant.muted {
                        // Unattributed by design (see the file
                        // header / MacVoiceParticipant).
                        Text("muted")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if suggestedLocalMute && !isPersonalMuted {
                        Text("suggested mute")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help("Trust rank suggests muting this participant for you only (a local default, not a moderator action). Use \"Mute for me only\" to apply it.")
                    }
                }
            }
            Spacer()
            // Personal mute — its own affordance, separate from
            // the moderation submenu (D-VMM-5). Labelled as
            // personal in its tooltip and status text, never
            // just "Mute".
            Toggle("Mute for me only", isOn: Binding(
                get: { isPersonalMuted },
                set: { _ in onTogglePersonalMute() }
            ))
            .toggleStyle(.checkbox)
            .help("Mute this participant for you only (a personal mute — other residents still hear them). It is not a moderator action.")
            // The keyboard path to the moderation menu: Tab to
            // this button, Space to open, arrows to choose.
            // Shown only when the menu exists (not a moderator
            // → no button, not a disabled one).
            if let items = menuItems {
                Menu {
                    ForEach(items, id: \.menuItemId) { item in
                        switch item {
                        case .header(let name, let rank):
                            // The trust-rank badge (Windows spec
                            // §7): display-only, not clickable.
                            Text("\(name) — \(rank.label)")
                        case .action(let action):
                            Button(action.label) { onModerate(action) }
                        }
                    }
                } label: {
                    Text("Moderation…")
                }
                .help("Moderation options for \(participant.displayName) — mute / unmute one voice, or mute / unmute all voices on this parcel.")
            }
        }
        // The right-click / Ctrl-click path: the same menu,
        // built fresh on every open (D-VMM-6). No menu at all
        // when not a moderator (D-VMM-3).
        .contextMenu {
            if let items = menuItems {
                // The submenu name is pinned by the
                // session-334 survey.
                Menu("Moderation options") {
                    ForEach(items, id: \.menuItemId) { item in
                        switch item {
                        case .header(let name, let rank):
                            Text("\(name) — \(rank.label)")
                        case .action(let action):
                            Button(action.label) { onModerate(action) }
                        }
                    }
                }
            }
        }
    }
}

private extension MacModerationMenuItem {
    /// A stable identity for ForEach (the header is unique
    /// per row; the four actions are unique per menu).
    var menuItemId: String {
        switch self {
        case .header(let name, let rank):
            return "header:\(name):\(rank.label)"
        case .action(let action):
            return "action:\(action.operand.rawValue)"
        }
    }
}
