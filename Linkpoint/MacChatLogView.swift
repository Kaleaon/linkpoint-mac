import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Chat-log window (mirror cycle 340)
//
// The per-account chat transcript — local chat, IMs,
// and group messages as they arrived live this login,
// plus everything the transcript file already held —
// in its own resizable desktop window, opened from
// the Chat menu or the session screen (see
// LinkpointApp.swift `WindowGroup(id: "chat-log")`).
// macOS parameters, not an iOS copy: mouse +
// keyboard input, a multi-window resizable desktop
// UI, a menu-bar entry, and keyboard-first
// navigation (Tab order through picker → search →
// buttons, Return submits the search, ⌘F focuses
// search, Escape closes the window).
//
// The window never invents a transcript: with no
// session it says so; with logging off it says the
// file is not growing (what is already stored still
// shows). Export writes the trunk's plain-text format
// through a Save panel (the trunk's Share / SAF
// `CreateDocument`); Reveal in Finder selects the
// account's `transcript.log` in the Finder. Clear
// deletes the file — the live feed is untouched, so
// new arrivals log again at once.

// MARK: - The view

/// The chat-log window for the signed-in account. The
/// account comes from the login — nil until logged in,
/// and the window says so rather than showing a log
/// against nothing.
public struct MacChatLogView: View {
    @ObservedObject var adapter: MacChatLogSessionAdapter
    var account: String?

    @State private var searchText: String = ""
    @State private var selectedLineIndex: Int?
    @State private var showClearConfirm = false
    @State private var exportError: String?
    @FocusState private var searchFocused: Bool
    @Environment(\.dismiss) private var dismiss

    public init(adapter: MacChatLogSessionAdapter, account: String?) {
        self.adapter = adapter
        self.account = account
    }

    public var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            content
            Divider()
            statusBar
        }
        .frame(minWidth: 560, minHeight: 420)
        .navigationTitle("Chat Log")
        .onAppear {
            adapter.loadLogs()
        }
        .onMoveCommand { direction in
            moveSelection(direction)
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .help("Close the chat-log window (Escape).")
            }
        }
        .alert("Export failed", isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button("OK", role: .cancel) { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
        .alert("Clear the chat log?", isPresented: $showClearConfirm) {
            Button("Clear log", role: .destructive) { adapter.clearLogs() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes the stored transcript for this account. New messages will be logged again at once.")
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 12) {
            Picker("Channel", selection: $adapter.selectedChannelKey) {
                ForEach(adapter.channels, id: \.key) { channel in
                    Text(channel.label).tag(channel.key)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: 220)
            .disabled(adapter.channels.count <= 1)
            .help("The channel this window shows. Channels come from the transcript file — local chat, one IM per resident, one group per group.")
            TextField("Search log", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)
                .frame(maxWidth: 240)
                .onSubmit { searchFocused = false }
                .help("Filter the lines shown, by sender, channel, or text (⌘F). Return applies the search and moves on.")
            Button("Find") { searchFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .help("Focus the search field (⌘F).")
            Spacer()
            Button("Export…") { exportLog() }
                .disabled(filteredRecords.isEmpty)
                .help("Save the lines shown as a plain-text transcript (the trunk's export format) through a Save panel.")
            Button("Reveal in Finder") { revealLog() }
                .disabled(adapter.transcriptFileURL() == nil)
                .help("Show this account's transcript.log in the Finder.")
            Button("Clear") { showClearConfirm = true }
                .disabled(adapter.records.isEmpty)
                .help("Delete this account's stored transcript. New messages will be logged again at once.")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: Content

    private var content: some View {
        Group {
            if account == nil {
                emptyState(
                    title: "Not logged in",
                    detail: "The chat log follows the login — sign in to see the transcript this account has stored.")
            } else if filteredRecords.isEmpty {
                emptyState(
                    title: searchText.isEmpty && adapter.selectedChannelKey == MacChatLogStore.channelAll ? "No chat logged yet" : "No match",
                    detail: searchText.isEmpty && adapter.selectedChannelKey == MacChatLogStore.channelAll
                        ? "Nothing has been logged for this account yet — local chat, IMs, and group messages join the transcript as they arrive."
                        : "No logged line in this channel matches \"\(searchText)\".")
            } else {
                messageList
            }
        }
    }

    /// The records the window shows: the adapter's
    /// selected channel, then the live search over
    /// sender, channel, and text (the trunk's
    /// `filter()`).
    private var filteredRecords: [MacChatLogRecord] {
        MacChatLogStore.filter(
            records: adapter.records,
            query: searchText,
            channelKey: adapter.selectedChannelKey)
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(indexedDaySections, id: \.day) { section in
                        daySeparator(section.day)
                        ForEach(section.lines, id: \.index) { indexed in
                            messageRow(indexed.line, index: indexed.index)
                                .id(indexed.index)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .onChange(of: adapter.records.count) { _, _ in
                if let lastIndex = filteredRecords.indices.last {
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo(lastIndex, anchor: .bottom)
                    }
                }
            }
            .onAppear {
                if let lastIndex = filteredRecords.indices.last {
                    proxy.scrollTo(lastIndex, anchor: .bottom)
                }
            }
        }
    }

    /// The lines grouped by calendar day, oldest-first,
    /// for the day separators (the ChatHistoryView
    /// precedent) — each line carrying its index in the
    /// filtered list, which is the row's stable id
    /// (records carry no id of their own, and two
    /// identical lines must not share one).
    private var indexedDaySections: [(day: String, lines: [(index: Int, line: MacChatLogRecord)])] {
        var sections = [(day: String, lines: [(index: Int, line: MacChatLogRecord)])]()
        var currentDay: String?
        var currentLines = [(index: Int, line: MacChatLogRecord)]()
        for (index, line) in filteredRecords.enumerated() {
            let day = macChatLogDayString(timestampMs: line.timestampMs)
            if day != currentDay {
                if let day = currentDay, !currentLines.isEmpty {
                    sections.append((day: day, lines: currentLines))
                }
                currentDay = day
                currentLines = []
            }
            currentLines.append((index: index, line: line))
        }
        if let day = currentDay, !currentLines.isEmpty {
            sections.append((day: day, lines: currentLines))
        }
        return sections
    }

    private func daySeparator(_ day: String) -> some View {
        HStack {
            Divider()
            Text(day)
                .font(.caption)
                .foregroundStyle(.secondary)
            Divider()
        }
        .padding(.vertical, 6)
    }

    private func messageRow(_ line: MacChatLogRecord, index: Int) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(macChatLogTimeString(timestampMs: line.timestampMs))
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 62, alignment: .trailing)
            Text(line.channelLabel)
                .font(.caption2)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color.secondary.opacity(0.15))
                .clipShape(Capsule())
                .frame(width: 110, alignment: .leading)
                .lineLimit(1)
                .truncationMode(.tail)
            VStack(alignment: .leading, spacing: 2) {
                // Cycle 444 (PR68 Chat): sender truncates tail;
                // message body keeps wrapping (log, not preview).
                Text(line.outgoing ? "You" : line.senderName)
                    .font(.subheadline)
                    .fontWeight(line.outgoing ? .semibold : .regular)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(line.message)
                    .font(.body)
                    .textSelection(.enabled)
            }
            Spacer()
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(selectedLineIndex == index ? Color.accentColor.opacity(0.12) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture { selectedLineIndex = index }
        .help("[\(line.channelLabel)] \(line.outgoing ? "You" : line.senderName): \(line.message)")
    }

    // MARK: Status bar

    private var statusBar: some View {
        HStack(spacing: 8) {
            Text(adapter.statusLine)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let lastError = adapter.lastError {
                Text(lastError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            Spacer()
            Toggle("Keep chat logs", isOn: Binding(
                get: { adapter.chatLogsEnabled },
                set: { adapter.setChatLogsEnabled($0) }
            ))
            .font(.caption)
            .help("Whether live chat is written to this account's transcript file. Off means capture stops; the file already on disk is not deleted.")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    // MARK: Actions

    /// Save the lines shown as a plain-text transcript
    /// through a Save panel (the trunk's Share / SAF
    /// `CreateDocument`, the asset-upload view's
    /// `NSSavePanel` precedent).
    private func exportLog() {
        let panel = NSSavePanel()
        let channelLabel: String
        if adapter.selectedChannelKey == MacChatLogStore.channelAll {
            channelLabel = "All Channels"
        } else {
            channelLabel = adapter.channels.first(where: { $0.key == adapter.selectedChannelKey })?.label ?? adapter.selectedChannelKey
        }
        panel.nameFieldStringValue = "Linkpoint Chat Log — \(account ?? "Resident") (\(channelLabel)).txt"
        panel.allowedContentTypes = [UTType.plainText].compactMap { $0 }
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try adapter.exportText().write(to: url, atomically: true, encoding: .utf8)
            } catch {
                exportError = "Could not save the export (\(error.localizedDescription))."
            }
        }
    }

    /// Select the account's `transcript.log` in the
    /// Finder (no-op when no file exists yet).
    private func revealLog() {
        guard let url = adapter.transcriptFileURL() else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: Empty state + keyboard

    private func emptyState(title: String, detail: String) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Text(title)
                .font(.headline)
            Text(detail)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// ↑/↓ move the selection through the visible
    /// lines; the list scrolls to the selection (the
    /// ChatHistoryView precedent). No selection yet
    /// means the first (↓) or last (↑) line.
    private func moveSelection(_ direction: MoveCommandDirection) {
        let lines = filteredRecords
        guard !lines.isEmpty else { return }
        switch direction {
        case .up:
            if let selected = selectedLineIndex, selected > 0 {
                selectedLineIndex = selected - 1
            } else {
                selectedLineIndex = lines.count - 1
            }
        case .down:
            if let selected = selectedLineIndex, selected + 1 < lines.count {
                selectedLineIndex = selected + 1
            } else {
                selectedLineIndex = 0
            }
        default:
            break
        }
    }
}

// MARK: - Formatting helpers

/// The day string for a separator: "Today",
/// "Yesterday", or the short date (the ChatHistoryView
/// precedent).
private func macChatLogDayString(timestampMs: Int64) -> String {
    let date = Date(timeIntervalSince1970: TimeInterval(timestampMs) / 1000)
    let calendar = Calendar.current
    if calendar.isDateInToday(date) { return "Today" }
    if calendar.isDateInYesterday(date) { return "Yesterday" }
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .none
    return formatter.string(from: date)
}

/// The time string for a line: HH:mm:ss in the user's
/// locale (seconds shown — a log, not a chat bubble).
private func macChatLogTimeString(timestampMs: Int64) -> String {
    let date = Date(timeIntervalSince1970: TimeInterval(timestampMs) / 1000)
    let formatter = DateFormatter()
    formatter.dateStyle = .none
    formatter.timeStyle = .medium
    return formatter.string(from: date)
}
