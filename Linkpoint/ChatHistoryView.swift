import SwiftUI

// MARK: - U-54 cross-device chat history: the macOS history window
//
// The stitched conversation for one resident — service rows the
// live flow does not already cover, interleaved with this login's
// live 1:1 messages by timestamp, oldest-first — in its own
// resizable desktop window, opened from the Chat menu or the
// session screen (see LinkpointApp.swift `WindowGroup(id:
// "chat-history")`). macOS parameters, not an iOS copy: mouse +
// keyboard input, a multi-window resizable desktop UI, a menu-bar
// entry, and keyboard-first navigation (↑/↓ move the selection,
// ⌘F focuses search, Escape closes the window).
//
// History lines (service rows, or archive rows from the shell's
// CSV) carry the "History" tag and a dimmed timestamp — the
// viewer's history styling: they do not count as unread and never
// notify. Live lines are plain. The window never invents a
// conversation: with no session it says so; with consent off or a
// deletion in flight it says why; on a grid without the caps (the
// local OpenSim) it says nothing was fetched, rather than showing
// an empty list as if the resident had never written.

// MARK: - The view

/// The history window for the selected resident. The account
/// comes from the login — nil until logged in, and the window
/// says so rather than showing history against nothing.
public struct ChatHistoryView: View {
    @ObservedObject var adapter: MacChatHistorySessionAdapter
    var account: String?

    @State private var searchText: String = ""
    @State private var selectedLineId: String?
    @FocusState private var searchFocused: Bool
    @Environment(\.dismiss) private var dismiss

    public init(adapter: MacChatHistorySessionAdapter, account: String?) {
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
        .frame(minWidth: 520, minHeight: 420)
        .navigationTitle("Chat History")
        .onAppear {
            adapter.refreshConversations()
            adapter.refreshFromCore()
        }
        .onChange(of: adapter.lines.count) { _, _ in
            // The durable half: newly arrived service rows go to
            // the CSV archive as soon as they are seen (the
            // append skips ids the file already holds).
            adapter.persistNewHistoryRows()
        }
        .onMoveCommand { direction in
            moveSelection(direction)
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .help("Close the history window (Escape).")
            }
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 12) {
            Picker("Conversation", selection: Binding(
                get: { adapter.selectedResidentId ?? "" },
                set: { adapter.selectResident(id: $0) }
            )) {
                ForEach(adapter.conversations) { conversation in
                    Text(conversation.name.isEmpty ? conversation.id : conversation.name)
                        .tag(conversation.id)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: 260)
            .disabled(adapter.conversations.isEmpty)
            .help("The resident whose history this window shows. Residents come from the service's conversation list and from the shell's per-resident archive files.")
            TextField("Search history", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)
                .frame(maxWidth: 240)
                .help("Filter the lines shown, by sender or by text (⌘F).")
            Button("Find") { searchFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .help("Focus the search field (⌘F).")
            Spacer()
            Button("Load older") {
                adapter.requestOlder()
            }
            .disabled(adapter.selectedResidentId == nil || adapter.isSyncing)
            .help("Ask the service for the next older page of this conversation (limit 100, UUIDv1 cursor). No-op when the grid does not offer the history caps.")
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
                    detail: "Chat history follows the login — sign in to see the conversations the service holds for this account.")
            } else if !adapter.historyAllowed {
                emptyState(
                    title: "History is off",
                    detail: adapter.statusLine)
            } else if adapter.conversations.isEmpty {
                emptyState(
                    title: adapter.capsAbsent ? "No history on this grid" : "No conversations yet",
                    detail: adapter.capsAbsent
                        ? "This grid does not offer cross-device chat history — nothing was fetched (0 PersistentChat requests)."
                        : "No conversation has been listed yet. The list refreshes hourly; opening a 1:1 conversation asks for its history at once.")
            } else if filteredLines.isEmpty {
                emptyState(
                    title: searchText.isEmpty ? "No history yet" : "No match",
                    detail: searchText.isEmpty
                        ? "Nothing is held for this conversation yet — service rows arrive over the history caps, live messages join as they arrive."
                        : "No line in this conversation matches \"\(searchText)\".")
            } else {
                messageList
            }
        }
    }

    private var filteredLines: [MacChatHistoryLine] {
        guard !searchText.isEmpty else { return adapter.lines }
        let needle = searchText.lowercased()
        return adapter.lines.filter {
            $0.fromName.lowercased().contains(needle) || $0.message.lowercased().contains(needle)
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(daySections, id: \.day) { section in
                        daySeparator(section.day)
                        ForEach(section.lines) { line in
                            messageRow(line)
                                .id(line.id)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .onChange(of: adapter.lines.count) { _, _ in
                if let last = filteredLines.last {
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
            .onAppear {
                if let last = filteredLines.last {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
        }
    }

    /// The lines grouped by calendar day, oldest-first, for the
    /// day separators. History and live lines interleave inside a
    /// day exactly as the stitched view orders them.
    private var daySections: [(day: String, lines: [MacChatHistoryLine])] {
        var sections = [(day: String, lines: [MacChatHistoryLine])]()
        var currentDay: String?
        var currentLines = [MacChatHistoryLine]()
        for line in filteredLines {
            let day = macChatHistoryDayString(timestampMs: line.timestampMs)
            if day != currentDay {
                if let day = currentDay, !currentLines.isEmpty {
                    sections.append((day: day, lines: currentLines))
                }
                currentDay = day
                currentLines = []
            }
            currentLines.append(line)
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

    private func messageRow(_ line: MacChatHistoryLine) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(macChatHistoryTimeString(timestampMs: line.timestampMs))
                .font(.caption)
                .foregroundStyle(line.isHistory ? .tertiary : .secondary)
                .frame(width: 52, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(line.isOutgoing ? "You" : line.fromName)
                        .font(.subheadline)
                        .fontWeight(line.isOutgoing ? .semibold : .regular)
                    if line.isHistory {
                        Text("History")
                            .font(.caption2)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.15))
                            .clipShape(Capsule())
                            .help("A row the chat service stored — it does not count as unread and never notified.")
                    }
                    if line.dialog != 0 {
                        Text(macChatHistoryDialogLabel(line.dialog))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .help("The service dialog this row was stored under (0 = message, 3 = group invite, 4 = inventory offer, 20 = busy auto-response, 22 = teleport request, 26 = lure, 38 = friendship offer).")
                    }
                }
                Text(line.message)
                    .font(.body)
                    .textSelection(.enabled)
            }
            Spacer()
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 6)
        .background(selectedLineId == line.id ? Color.accentColor.opacity(0.12) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture { selectedLineId = line.id }
        .help(line.isHistory
              ? "Stored history — from the service, or from this account's per-resident archive."
              : "A live message from this login.")
    }

    // MARK: Status bar

    private var statusBar: some View {
        HStack(spacing: 8) {
            Text(adapter.statusLine)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            if adapter.isSyncing {
                ProgressView()
                    .controlSize(.small)
                    .help("The service is sending this conversation's history (2.1 s between requests).")
            }
            Toggle("Keep transcripts", isOn: Binding(
                get: { MacChatHistoryConsent.transcriptConsent },
                set: { adapter.setTranscriptConsent($0) }
            ))
            .font(.caption)
            .help("Transcript consent — the viewer's KeepConversationLogTranscripts > 1 gate. Off means history is never presented (capture continues); the archive is not deleted.")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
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

    /// ↑/↓ move the selection through the visible lines; the list
    /// scrolls to the selection. No selection yet means the first
    /// (↓) or last (↑) line.
    private func moveSelection(_ direction: MoveCommandDirection) {
        let lines = filteredLines
        guard !lines.isEmpty else { return }
        switch direction {
        case .up:
            if let selected = selectedLineId,
               let index = lines.firstIndex(where: { $0.id == selected }), index > 0 {
                selectedLineId = lines[index - 1].id
            } else {
                selectedLineId = lines.last?.id
            }
        case .down:
            if let selected = selectedLineId,
               let index = lines.firstIndex(where: { $0.id == selected }), index + 1 < lines.count {
                selectedLineId = lines[index + 1].id
            } else {
                selectedLineId = lines.first?.id
            }
        default:
            break
        }
    }
}

// MARK: - Formatting helpers

/// The day string for a separator: "Today", "Yesterday", or the
/// short date. One formatter per call is fine at this volume
/// (a few hundred lines at most).
private func macChatHistoryDayString(timestampMs: Int64) -> String {
    let date = Date(timeIntervalSince1970: TimeInterval(timestampMs) / 1000)
    let calendar = Calendar.current
    if calendar.isDateInToday(date) { return "Today" }
    if calendar.isDateInYesterday(date) { return "Yesterday" }
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .none
    return formatter.string(from: date)
}

/// The time string for a line: HH:mm in the user's locale.
private func macChatHistoryTimeString(timestampMs: Int64) -> String {
    let date = Date(timeIntervalSince1970: TimeInterval(timestampMs) / 1000)
    let formatter = DateFormatter()
    formatter.dateStyle = .none
    formatter.timeStyle = .short
    return formatter.string(from: date)
}

/// The viewer's persisted-dialog label for a row's dialog value.
private func macChatHistoryDialogLabel(_ dialog: Int) -> String {
    switch dialog {
    case 0: return "Message"
    case 3: return "Group invite"
    case 4: return "Inventory offer"
    case 20: return "Busy auto-response"
    case 22: return "Teleport request"
    case 26: return "Lure"
    case 38: return "Friendship offer"
    default: return "Dialog \(dialog)"
    }
}
