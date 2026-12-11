import SwiftUI

// MARK: - Presence & alt-switcher windows (mirror cycle 343)
//
// The `PresenceStatusChip` / `PresenceSettingsDialog`
// / `AltAccountSwitcherDialog` third of Android
// `PresenceAndLogsUi.kt` (blob `71e93412…`, 765
// lines), translated to macOS parameters: mouse +
// keyboard input, resizable desktop windows, a
// menu-bar entry, keyboard-first navigation — never
// an iOS copy, never an Android copy. The chip is a
// Button, not a 48dp touch target; the dialogs are
// windows, not bottom sheets; the alt switcher is a
// window, not an AlertDialog.
//
// Mounts (see LinkpointApp.swift): the Presence
// window (`WindowGroup(id: "presence")`) and the
// Switch Alt window (`WindowGroup(id:
// "alt-switcher")`), both opened from the Window
// menu (the chat-log precedent); the presence
// button in the session scaffold's window-button
// row opens the Presence window (the trunk's
// ChatScreen chip, translated). The docked-root
// header chip is a follow-up — the docked header
// lives in DockedSessionWindow, out of this chunk's
// scope.
//
// Accessibility identifiers mirror the trunk's
// testTags (`presence_status_chip`,
// `presence_settings_dialog`,
// `presence_away_message_input`,
// `presence_busy_message_input`,
// `presence_busy_decline_tp_switch`,
// `presence_settings_save`,
// `alt_account_switcher_dialog`,
// `alt_dialog_presence_<status>`,
// `alt_dialog_edit_autoreply`,
// `alt_switch_<grid>_<name>`,
// `alt_remove_<grid>_<name>`) so the same UI
// checks read on both platforms.

// MARK: - Status chip

/// The presence pill (Online / Away / Busy) — the
/// trunk's `PresenceStatusChip`. A Button, not a
/// touch target: click opens the Presence window.
/// The dot colours are the trunk's three-way rule
/// re-expressed in macOS semantic colours (Online
/// green, Away orange, Busy red — the trunk's
/// primary / tertiary / error). The label is the
/// trunk's long label ("Busy (Do Not Disturb)"),
/// shortened to the short label when space is
/// tight (the chip's `short` flag).
public struct MacPresenceStatusChip: View {
    @ObservedObject var adapter: MacPresenceSessionAdapter
    var short: Bool = false
    @Environment(\.openWindow) private var openWindow

    public init(adapter: MacPresenceSessionAdapter, short: Bool = false) {
        self.adapter = adapter
        self.short = short
    }

    public var body: some View {
        Button {
            openWindow(id: "presence")
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 8, height: 8)
                Text(short ? adapter.config.status.shortLabel : adapter.config.status.label)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.secondary.opacity(0.15))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("presence_status_chip")
        .accessibilityLabel("Presence status \(adapter.config.status.label). Open Presence settings.")
        .help("Presence status \(adapter.config.status.label) — open Presence settings.")
    }

    private var dotColor: Color {
        switch adapter.config.status {
        case .online: return .green
        case .away: return .orange
        case .busy: return .red
        }
    }
}

// MARK: - Presence settings window

/// The Presence & Auto-Response window — the
/// trunk's `PresenceSettingsDialog`, as a desktop
/// window. Status picker, Away + Busy auto-reply
/// fields, the Busy teleport auto-decline toggle,
/// Save / Cancel. Drafts edit locally until Save
/// (the trunk's dialog drafts); Cancel discards
/// them. The footnote says plainly what the live
/// arm still waits on: auto-replies and the Busy
/// decline need the base presence surface
/// (B343-2 / B343-3) — the messages are saved now
/// and send once it lands. Nothing here claims a
/// reply was sent.
public struct MacPresenceSettingsView: View {
    @ObservedObject var adapter: MacPresenceSessionAdapter

    @State private var selectedStatus: MacPresenceStatus
    @State private var awayDraft: String
    @State private var busyDraft: String
    @State private var autoDeclineTp: Bool
    @Environment(\.dismiss) private var dismiss

    public init(adapter: MacPresenceSessionAdapter) {
        self.adapter = adapter
        _selectedStatus = State(initialValue: adapter.config.status)
        _awayDraft = State(initialValue: adapter.config.awayMessage)
        _busyDraft = State(initialValue: adapter.config.busyMessage)
        _autoDeclineTp = State(initialValue: adapter.config.busyAutoDeclineTp)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Presence & Auto-Response")
                .font(.title2)
                .fontWeight(.semibold)
            Text(adapter.statusLine)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let lastError = adapter.lastError {
                Text(lastError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Text("Current Status")
                .font(.headline)
            Picker("Status", selection: $selectedStatus) {
                ForEach(MacPresenceStatus.allCases) { status in
                    Text(status.label).tag(status)
                        .accessibilityIdentifier("presence_select_\(status.rawValue.lowercased())")
                }
            }
            .pickerStyle(.segmented)
            .help("Your presence status — Online, Away, or Busy (Do Not Disturb).")
            Text("Away and Busy trigger simulator presence animations and auto-reply at most once every 10 minutes per resident.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("Away auto-reply")
                .font(.headline)
            TextField("Away auto-reply", text: $awayDraft, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(3)
                .accessibilityIdentifier("presence_away_message_input")
                .help("The message sent to IMs while you are Away (at most once per resident every 10 minutes).")
            Text("Busy auto-reply")
                .font(.headline)
            TextField("Busy auto-reply", text: $busyDraft, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(3)
                .accessibilityIdentifier("presence_busy_message_input")
                .help("The message sent to IMs while you are Busy (at most once per resident every 10 minutes).")
            Toggle("Auto-decline teleports when Busy", isOn: $autoDeclineTp)
                .accessibilityIdentifier("presence_busy_decline_tp_switch")
                .help("Automatically refuses incoming teleport offers while Busy.")

            // The honest limit, in the window, not just
            // the record: the messages save now, but the
            // live send waits on base (B343-2 / B343-3).
            // The animation half works today — Away /
            // Busy start their built-in animations while
            // connected.
            Text("Live auto-replies and Busy teleport auto-decline need the base presence surface and are not sending yet — your messages are saved and will send once it lands. The Away / Busy animations apply while connected.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    adapter.updatePresenceSettings(
                        awayMessage: awayDraft,
                        busyMessage: busyDraft,
                        busyAutoDeclineTp: autoDeclineTp)
                    adapter.setPresenceStatus(selectedStatus)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("presence_settings_save")
                .help("Save the auto-reply messages and status.")
            }
        }
        .padding(16)
        .frame(minWidth: 480, minHeight: 520)
        .navigationTitle("Presence")
        .accessibilityIdentifier("presence_settings_dialog")
        .onAppear {
            selectedStatus = adapter.config.status
            awayDraft = adapter.config.awayMessage
            busyDraft = adapter.config.busyMessage
            autoDeclineTp = adapter.config.busyAutoDeclineTp
        }
    }
}

// MARK: - Alt account switcher window

/// Multi-account alt switcher + quick presence
/// picker — the trunk's `AltAccountSwitcherDialog`,
/// as a desktop window. The presence row at the
/// top (the trunk's chips + the Auto-Reply button
/// that opens the Presence window), then the saved
/// accounts from `LoginViewModel` (cycle 341):
/// name, grid label, Active badge, key icon when a
/// Keychain hash exists, Switch (non-active only)
/// and Remove. Switch logs out first when a session
/// is live, then auto-logs-in when the Keychain hash
/// exists and the grid's ToS is accepted (the
/// cycle-341 gates — reused, not re-implemented).
/// The empty state is the trunk's line, in macOS
/// words ("Remember me" is the login's control).
public struct MacAltAccountSwitcherView: View {
    @ObservedObject var adapter: MacPresenceSessionAdapter
    @ObservedObject var loginViewModel: LoginViewModel

    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    public init(adapter: MacPresenceSessionAdapter, loginViewModel: LoginViewModel) {
        self.adapter = adapter
        self.loginViewModel = loginViewModel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Presence & Switch Alt")
                .font(.title2)
                .fontWeight(.semibold)

            HStack {
                Text("Presence Status")
                    .font(.headline)
                Spacer()
                Button("Auto-Reply…") {
                    openWindow(id: "presence")
                }
                .accessibilityIdentifier("alt_dialog_edit_autoreply")
                .help("Open Presence settings to edit the Away / Busy auto-reply messages.")
            }
            Picker("Presence", selection: Binding(
                get: { adapter.config.status },
                set: { adapter.setPresenceStatus($0) }
            )) {
                ForEach(MacPresenceStatus.allCases) { status in
                    Text(status.label).tag(status)
                        .accessibilityIdentifier("alt_dialog_presence_\(status.rawValue.lowercased())")
                }
            }
            .pickerStyle(.segmented)
            .help("Your presence status — Online, Away, or Busy (Do Not Disturb).")

            Divider()
            Text("Saved Accounts")
                .font(.headline)

            if loginViewModel.savedAccounts.isEmpty {
                Text("Sign in with Remember me checked to add accounts here for quick switching.")
                    .font(.body)
                    .foregroundStyle(.secondary)
            } else {
                List {
                    ForEach(loginViewModel.savedAccounts) { account in
                        MacAltAccountRow(
                            account: account,
                            gridLabel: loginViewModel.gridLabel(for: account),
                            isActive: isActive(account),
                            hasSavedPassword: MacKeychainStore.passwordHash(account: account.fullName)?.isEmpty == false,
                            onSwitch: {
                                dismiss()
                                loginViewModel.switchToSavedAccount(account)
                            },
                            onRemove: {
                                loginViewModel.removeSavedAccount(account)
                            })
                    }
                }
                .listStyle(.plain)
            }

            Spacer()
            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(minWidth: 520, minHeight: 460)
        .navigationTitle("Presence & Switch Alt")
        .accessibilityIdentifier("alt_account_switcher_dialog")
    }

    /// The trunk's active check, in macOS terms:
    /// the saved profile's name + grid match the
    /// live login (case-insensitive — the cycle-341
    /// identity rule). Signed out nothing is active.
    private func isActive(_ account: SavedAccount) -> Bool {
        guard let fullName = loginViewModel.session?.fullName else { return false }
        return account.fullName.caseInsensitiveCompare(fullName) == .orderedSame
            && account.gridKey.caseInsensitiveCompare(loginViewModel.grid.key) == .orderedSame
    }
}

/// One saved-account row: name, grid label (+
/// Active), key icon when a Keychain hash exists
/// (the trunk's `savedPassword` non-empty check),
/// Switch for non-active accounts, Remove always.
private struct MacAltAccountRow: View {
    var account: SavedAccount
    var gridLabel: String
    var isActive: Bool
    var hasSavedPassword: Bool
    var onSwitch: () -> Void
    var onRemove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                // Cycle 444 (PR68 People): name truncates tail so
                // Switch/Remove keep intrinsic width when narrow.
                Text(account.fullName)
                    .font(.body)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .truncationMode(.tail)
                HStack(spacing: 4) {
                    Text(isActive ? "\(gridLabel) · Active" : gridLabel)
                        .font(.caption)
                        .foregroundStyle(isActive ? Color.accentColor : .secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if hasSavedPassword {
                        Image(systemName: "key.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.accentColor)
                            .accessibilityLabel("Saved password")
                    }
                }
            }
            Spacer()
            if !isActive {
                Button("Switch", action: onSwitch)
                    .accessibilityIdentifier("alt_switch_\(account.gridKey)_\(account.fullName)")
                    .help("Switch to \(account.fullName) on \(gridLabel).")
            }
            Button(action: onRemove) {
                Image(systemName: "trash")
                    .accessibilityLabel("Remove \(account.fullName)")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("alt_remove_\(account.gridKey)_\(account.fullName)")
            .help("Remove \(account.fullName) from the saved accounts.")
        }
        .padding(.vertical, 4)
    }
}
