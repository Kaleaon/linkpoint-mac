import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Group chat sessions, group notices, and pending offers (PR #5)
//
// The macOS shell surface for Android PR #5 (merged as
// 0637ec86, mirror cycle 82): group chat sessions as a desktop
// source-list / detail window, group notices as list / detail /
// compose in the same resizable window, and interactive pending
// offer cards. macOS parameters (DIFFERENT PARAMETERS RULE):
// mouse + keyboard input, multi-window resizable desktop UI —
// keyboard-first (Tab order, Return to send, Escape to close
// the session), sessions as a sidebar list, never phone tabs.
// The view reads the `MacGroupChatSessionAdapter` only; it never
// touches the base session directly.
//
// FIRST XCODE BUILD: no Xcode here — the `NSSavePanel` /
// `NSWorkspace` calls are plain AppKit (the `NSWorkspace.open`
// precedent is AccountCreation.swift:110). The adapter carries
// the framework pins.

// MARK: - Groups window

/// The Groups window: a source list of our groups on the left,
/// the selected session's transcript + composer on the right,
/// with the notices panel and the pending-offers cards above the
/// transcript. Honest while no session is attached: the
/// adapter's status line, never a live-looking empty list.
public struct MacGroupChatView: View {
    @ObservedObject var adapter: MacGroupChatSessionAdapter
    /// The per-group snooze store (mirror cycle 139, pc be19cf5b
    /// slice 2): the app injects the chat-modernisation
    /// adapter's store, so the list and the detail header share
    /// one snooze map with the Conversations menu. Nil only
    /// before the app wires it — the snooze controls then hide
    /// rather than act on a store that does not exist.
    @ObservedObject var snoozeStore: MacGroupSnoozeStore? = nil
    @State private var showNotices = false
    @State private var showCompose = false
    @State private var noticeFilter: String? = nil
    @State private var exportError: String?
    // Mirror cycle 90, PR #12: the chat announcement
    // coalescer (1500 ms throttle, scrollback suppressed on
    // mount, outgoing + muted filtered) and the latest polite
    // announcement it emitted, shown as the status line under
    // the transcript and announced by VoiceOver. The coalescer
    // is a class so the delayed flush task mutates the shared
    // instance rather than a struct copy. Muted ids are empty
    // until the grid mute list is wired to chat (O-R90-1).
    @State private var chatCoalescer = MacChatAnnouncementCoalescer()
    @State private var liveChatAnnouncement = ""
    @State private var chatAnnouncementTask: Task<Void, Never>?

    public init(adapter: MacGroupChatSessionAdapter, snoozeStore: MacGroupSnoozeStore? = nil) {
        self.adapter = adapter
        self.snoozeStore = snoozeStore
    }

    public var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detail
        }
        .navigationTitle("Groups")
        .sheet(isPresented: $showCompose) {
            MacComposeNoticeView(adapter: adapter) {
                showCompose = false
            }
        }
        .alert("Could not export the calendar file", isPresented: Binding(
            get: { exportError != nil },
            set: { showing in if !showing { exportError = nil } }
        )) {
            Button("OK", role: .cancel) { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        Group {
            if !adapter.isSessionAttached {
                Text(adapter.statusLine)
                    .foregroundStyle(.secondary)
                    .padding()
            } else if adapter.sessions.isEmpty {
                Text(adapter.statusLine)
                    .foregroundStyle(.secondary)
                    .padding()
            } else {
                List(adapter.sessions) { session in
                    Button {
                        adapter.selectGroup(session.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                // Cycle 444 (PR68 GroupsChat): headline
                                // truncates tail; badges keep intrinsic
                                // width and exist only when present.
                                Text(session.name.isEmpty ? "—" : session.name)
                                    .font(.headline)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Spacer()
                                if session.hasInvite {
                                    Text("Invite")
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.accentColor.opacity(0.2))
                                        .clipShape(Capsule())
                                        .accessibilityLabel("Chat session invitation waiting")
                                }
                                if session.joined {
                                    Text("Live")
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.green.opacity(0.2))
                                        .clipShape(Capsule())
                                }
                                if session.noticeCount > 0 {
                                    Text("\(session.noticeCount) notice\(session.noticeCount == 1 ? "" : "s")")
                                        .font(.caption)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.secondary.opacity(0.2))
                                        .clipShape(Capsule())
                                }
                                // Mirror cycle 139 (pc be19cf5b
                                // slice 2): the trunk's snoozed tag
                                // (Main.kt:1987 " [snoozed]") — the
                                // group still shows its chat, it
                                // just raises no unread surface.
                                if let store = snoozeStore, store.isSnoozed(groupId: session.id) {
                                    Text("Snoozed")
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.orange.opacity(0.2))
                                        .clipShape(Capsule())
                                        .accessibilityLabel(store.snoozeLabel(groupId: session.id) ?? "Snoozed")
                                }
                            }
                            Text(session.preview)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(adapter.selectedGroupId == session.id ? Color.accentColor.opacity(0.15) : Color.clear)
                    .accessibilityLabel("\(session.name.isEmpty ? "Unnamed group" : session.name), \(session.preview)\((snoozeStore?.isSnoozed(groupId: session.id) == true) ? ", snoozed" : "")")
                    .contextMenu {
                        if let store = snoozeStore {
                            snoozeMenuItems(groupId: session.id, store: store)
                        }
                    }
                }
            }
        }
        .navigationTitle("Groups")
    }

    // MARK: Detail

    private var detail: some View {
        Group {
            if let selectedId = adapter.selectedGroupId {
                VStack(alignment: .leading, spacing: 0) {
                    detailHeader(groupId: selectedId)
                    Divider()
                    if !adapter.invites.isEmpty {
                        invitesRow
                        Divider()
                    }
                    if !adapter.offers.isEmpty {
                        offersSection
                        Divider()
                    }
                    if showNotices {
                        noticesPanel
                        Divider()
                    }
                    transcript
                    composer(groupId: selectedId)
                }
            } else {
                Text(adapter.isSessionAttached
                    ? "Select a group to join its chat on demand."
                    : adapter.statusLine)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func detailHeader(groupId: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(adapter.selectedGroupName.isEmpty ? "—" : adapter.selectedGroupName)
                    .font(.title3)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Text(adapter.sessions.first { $0.id == groupId }?.joined == true
                    ? "Group session active"
                    : "Starting group session…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Notices (\(adapter.selectedGroupNotices.count))") {
                showNotices.toggle()
            }
            .help("Show or hide this group's received notices.")
            // Mirror cycle 139 (pc be19cf5b slice 2): the Snooze
            // menu — the same durations as the list's context
            // menu (1 hour, 8 hours, until turned back on).
            if let store = snoozeStore {
                Menu("Snooze") {
                    snoozeMenuItems(groupId: groupId, store: store)
                }
                .help("Snooze this group's notifications — chat still shows, it just raises no unread surface (Catznip pattern).")
            }
            Button("New Notice…") {
                showCompose = true
            }
            .help("Post a notice to this group.")
            .disabled(!adapter.isSessionAttached)
            Button("Leave") {
                _ = adapter.closeSelectedGroup()
            }
            .help("Leave this group chat session (Escape does the same).")
            .disabled(adapter.sessions.first { $0.id == groupId }?.joined != true)
            Button("Close") {
                _ = adapter.closeSelectedGroup()
            }
            .keyboardShortcut(.cancelAction)
            .help("Close this session (Escape).")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    /// The snooze menu items shared by the list's context menu
    /// and the detail header's Snooze menu (mirror cycle 139):
    /// the trunk's three durations, or Turn back on when the
    /// group is already snoozed.
    @ViewBuilder
    private func snoozeMenuItems(groupId: String, store: MacGroupSnoozeStore) -> some View {
        if store.isSnoozed(groupId: groupId) {
            Button("Turn snooze back on") {
                store.unsnooze(groupId: groupId)
            }
        } else {
            ForEach(MacGroupSnooze.menuDurations, id: \.label) { duration in
                Button(duration.label == "Until I turn it back on"
                    ? "Snooze until I turn it back on"
                    : "Snooze for \(duration.label.lowercased())") {
                    store.snooze(groupId: groupId, durationMs: duration.ms)
                }
            }
        }
    }

    private var invitesRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(adapter.invites) { invite in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Chat invitation from \(invite.fromName.isEmpty ? "—" : invite.fromName)")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                        if !invite.text.isEmpty {
                            Text(invite.text)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    Spacer()
                    Button("Join") {
                        _ = adapter.acceptInvite(invite)
                    }
                    .keyboardShortcut(.defaultAction)
                    Button("Dismiss") {
                        adapter.dismissInvite(invite)
                    }
                    .keyboardShortcut(.cancelAction)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var offersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Pending Offers (\(adapter.offers.count))")
                .font(.headline)
            ForEach(adapter.offers) { offer in
                MacPendingOfferCardView(offer: offer, adapter: adapter)
            }
            Text("Script dialogs and script permissions arrive in their own sheet, not here.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var noticesPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Notices")
                    .font(.headline)
                Spacer()
                Picker("Group", selection: $noticeFilter) {
                    Text("All").tag(nil as String?)
                    ForEach(adapter.sessions) { session in
                        Text(session.name.isEmpty ? "—" : session.name).tag(session.id as String?)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 220)
            }
            let shown = filteredNotices
            if shown.isEmpty {
                Text("No notices received in this group during this session.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(shown) { notice in
                    MacGroupNoticeCardView(notice: notice, adapter: adapter, exportError: $exportError)
                }
            }
            if !adapter.selectedGroupSummaries.isEmpty {
                DisclosureGroup("Archived notices (\(adapter.selectedGroupSummaries.count))") {
                    ForEach(adapter.selectedGroupSummaries) { summary in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(summary.subject.isEmpty ? "Group Notice" : summary.subject)
                                    .font(.subheadline)
                                Text("From \(summary.fromName.isEmpty ? "—" : summary.fromName) · \(macGroupNoticeDate(summary.timestampSec * 1000))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if summary.hasAttachment {
                                Text(macAssetTypeLabelFor(summary.assetType))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Button("Fetch") {
                                _ = adapter.requestNotice(summary.id)
                            }
                            .help("Fetch this notice's full text from the grid.")
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var filteredNotices: [MacGroupNotice] {
        if let filter = noticeFilter {
            return adapter.notices.filter { $0.groupId == filter }
        }
        return adapter.selectedGroupNotices
    }

    private var transcript: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        if adapter.lines.isEmpty {
                            Text("Group session joined. Messages sent while you are connected appear here.")
                                .foregroundStyle(.secondary)
                                .padding()
                        } else {
                            ForEach(adapter.lines) { line in
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 8) {
                                        // Mirror cycle 90, PR #12:
                                        // the sender is "You" for
                                        // outgoing lines — identity
                                        // is never conveyed by
                                        // color alone (WCAG 1.4.1;
                                        // the ChatHistoryView
                                        // precedent).
                                        Text(line.outgoing ? "You" : (line.fromName.isEmpty ? "—" : line.fromName))
                                            .fontWeight(.bold)
                                            .foregroundStyle(line.outgoing ? Color.accentColor : Color.primary)
                                        Text(macGroupNoticeDate(line.timestampMs))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        if line.offline {
                                            Text("saved message")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Text(line.text)
                                }
                                .id(line.id)
                                .padding(.horizontal, 12)
                                // Mirror cycle 90, PR #12: one
                                // merged VoiceOver stop per row —
                                // "Incoming · Sam Builder, 12:30
                                // PM: (shouts) Welcome!" — the
                                // trunk's `formatChatRowAnnouncement`.
                                .accessibilityElement(children: .combine)
                                .accessibilityLabel(MacAccessibleControls.formatChatRowAnnouncement(
                                    line: line,
                                    formattedTime: macGroupNoticeDate(line.timestampMs)))
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
                .onChange(of: adapter.lines.count) { _ in
                    if let last = adapter.lines.last {
                        withAnimation {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: adapter.lines) { _, newLines in
                    ingestChatLines(newLines)
                }
            }
            // Mirror cycle 90, PR #12: the coalescer's latest
            // polite announcement, as a status line VoiceOver
            // announces when it changes. Empty until the first
            // incoming message after mount — scrollback is never
            // announced.
            if !liveChatAnnouncement.isEmpty {
                Text(liveChatAnnouncement)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .macPoliteStatus()
            }
        }
    }

    /// Feeds the transcript snapshot through the coalescer and
    /// publishes the announcement: immediately when the throttle
    /// window has elapsed, or after the remaining delay when a
    /// burst is still inside it.
    private func ingestChatLines(_ lines: [MacGroupChatEntry]) {
        guard chatCoalescer.ingest(lines, mutedIds: []) else { return }
        let now = MacChatAnnouncementCoalescer.nowMs()
        if let text = chatCoalescer.flush(nowMs: now) {
            liveChatAnnouncement = text
            return
        }
        let delayMs = chatCoalescer.remainingDelayMs(nowMs: now)
        guard delayMs > 0 else { return }
        chatAnnouncementTask?.cancel()
        chatAnnouncementTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
            guard !Task.isCancelled else { return }
            if let text = chatCoalescer.flush(nowMs: MacChatAnnouncementCoalescer.nowMs()) {
                await MainActor.run { liveChatAnnouncement = text }
            }
        }
    }

    private func composer(groupId: String) -> some View {
        HStack {
            TextField(
                "Message \(adapter.selectedGroupName.isEmpty ? "group" : adapter.selectedGroupName)",
                text: Binding(
                    get: { adapter.draft(for: groupId) },
                    set: { adapter.setDraft($0, for: groupId) }
                )
            )
            .textFieldStyle(.roundedBorder)
            .onSubmit {
                _ = adapter.sendGroupChat(text: adapter.draft(for: groupId))
            }
            .accessibilityLabel("Message \(adapter.selectedGroupName.isEmpty ? "group" : adapter.selectedGroupName)")
            Button("Send") {
                _ = adapter.sendGroupChat(text: adapter.draft(for: groupId))
            }
            .keyboardShortcut(.defaultAction)
            .disabled(adapter.draft(for: groupId).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - Group notice card

/// One received group notice (the trunk's `GroupNoticeCard`,
/// InfoScreens.kt, merge 0637ec86): title, sender, body,
/// one-tap inventory attachment accept/decline, and `.ics`
/// calendar export for event-like notices.
public struct MacGroupNoticeCardView: View {
    let notice: MacGroupNotice
    @ObservedObject var adapter: MacGroupChatSessionAdapter
    @Binding var exportError: String?

    public init(notice: MacGroupNotice, adapter: MacGroupChatSessionAdapter, exportError: Binding<String?>) {
        self.notice = notice
        self.adapter = adapter
        self._exportError = exportError
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(notice.displaySubject)
                    .font(.headline)
                Spacer()
                Text(macGroupNoticeDate(notice.timestampMs))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(notice.metaLine)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if !notice.body.isEmpty {
                Text(notice.body)
                    .font(.body)
                    .textSelection(.enabled)
            }
            if notice.hasAttachment {
                HStack(spacing: 8) {
                    Text("\(notice.attachmentName ?? notice.attachmentTypeLabel ?? "Attachment") (\(notice.attachmentTypeLabel ?? "Item"))")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                    Spacer()
                    switch notice.attachmentState {
                    case .accepted:
                        Text("Saved to Inventory")
                            .font(.caption)
                            .fontWeight(.bold)
                            .foregroundStyle(Color.accentColor)
                    case .declined:
                        Text("Declined")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    case .available:
                        Button("Save Attachment") {
                            _ = adapter.respondToNoticeAttachment(notice, accept: true)
                        }
                        Button("Decline") {
                            _ = adapter.respondToNoticeAttachment(notice, accept: false)
                        }
                    }
                }
                .padding(8)
                .background(Color.secondary.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                if notice.attachmentState != .available {
                    Text("The accept / decline answer is tracked for this session only — the base notice model carries no attachment state (see the cycle-82 doc, F82-B1).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if macGroupNoticeLooksLikeEvent(subject: notice.subject, body: notice.body) {
                Button("Add to Calendar (.ics)") {
                    exportNoticeToIcs(notice)
                }
                .help("Save this notice as a calendar (.ics) file — the date and SLurl are read from the notice text.")
            }
        }
        .padding(12)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.25)))
    }

    private func exportNoticeToIcs(_ notice: MacGroupNotice) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = macIcsFileNameForNotice(notice)
        if let icsType = UTType(filenameExtension: "ics") {
            panel.allowedContentTypes = [icsType]
        }
        panel.canCreateDirectories = true
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try macIcsTextForNotice(notice).write(to: url, atomically: true, encoding: .utf8)
            } catch {
                exportError = error.localizedDescription
            }
        }
    }
}

// MARK: - Pending offer card

/// One interactive pending offer (the trunk's
/// `PendingOffersBanner`, InfoScreens.kt, merge 0637ec86):
/// teleport lures, friend requests, inventory offers (dialog
/// 4 / 9), and group invitations (dialog 3) with the upfront
/// L$ fee — each with Accept / Decline. Script dialogs and
/// script permissions never appear here; the dialog sheet
/// (cycle 37) owns them.
public struct MacPendingOfferCardView: View {
    let offer: MacPendingOffer
    @ObservedObject var adapter: MacGroupChatSessionAdapter

    public init(offer: MacPendingOffer, adapter: MacGroupChatSessionAdapter) {
        self.offer = offer
        self.adapter = adapter
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(offer.title)
                    .font(.headline)
                Spacer()
                Text(offer.senderLabel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if !offer.text.isEmpty {
                Text(offer.text)
                    .font(.body)
                    .lineLimit(3)
            }
            if let feeLine = offer.feeLine {
                Text(feeLine)
                    .font(.subheadline)
                    .fontWeight(.semibold)
            }
            if let assetLabel = offer.assetTypeLabel {
                Text(assetLabel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                if offer.kind == .loadUrl, let urlString = offer.url, let url = URL(string: urlString) {
                    Button("Open Link") {
                        _ = adapter.acceptOffer(offer)
                        NSWorkspace.shared.open(url)
                    }
                    .keyboardShortcut(.defaultAction)
                    .help("Open the offered web page. Accepting has no wire reply — the shell opens the URL.")
                } else {
                    Button("Accept") {
                        _ = adapter.acceptOffer(offer)
                    }
                    .keyboardShortcut(.defaultAction)
                }
                Button("Decline") {
                    _ = adapter.declineOffer(offer)
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(12)
        .background(Color.accentColor.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor.opacity(0.25)))
    }
}

// MARK: - Compose notice

/// Post a notice to the selected group (base
/// `sendGroupNotice`, ViewerSession.kt:3810): subject + body,
/// sent as `subject + "|" + body` with dialog 32. No
/// attachment in v1 — the attachment picker is a follow-up
/// (F82-O-2); the base takes an optional inventory item id.
public struct MacComposeNoticeView: View {
    @ObservedObject var adapter: MacGroupChatSessionAdapter
    var onDone: () -> Void
    @State private var subject = ""
    @State private var body = ""
    @State private var error: String?

    public init(adapter: MacGroupChatSessionAdapter, onDone: @escaping () -> Void) {
        self.adapter = adapter
        self.onDone = onDone
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Notice — \(adapter.selectedGroupName.isEmpty ? "—" : adapter.selectedGroupName)")
                .font(.title3)
                .fontWeight(.semibold)
            TextField("Subject", text: $subject)
                .textFieldStyle(.roundedBorder)
            TextEditor(text: $body)
                .frame(minHeight: 120)
                .border(Color.secondary.opacity(0.25), width: 1)
            if let error = error {
                Text(error)
                    .foregroundStyle(.red)
                    .font(.callout)
            }
            HStack {
                Spacer()
                Button("Cancel") {
                    onDone()
                }
                .keyboardShortcut(.cancelAction)
                Button("Send Notice") {
                    switch adapter.sendNotice(subject: subject, body: body) {
                    case .sent:
                        onDone()
                    case .refused(let reason):
                        error = reason
                    case .noSession:
                        error = "No session — sign in before posting."
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(minWidth: 420, minHeight: 280)
    }
}

/// The short date + time for a notice / chat line (the trunk
/// card's `DateFormat.SHORT, SHORT`).
public func macGroupNoticeDate(_ timestampMs: Int64) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .short
    return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(timestampMs) / 1000))
}
