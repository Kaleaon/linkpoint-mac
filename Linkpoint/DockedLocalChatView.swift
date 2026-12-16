// MARK: - Local-chat view (mirror cycle 126, O-O2-4)
//
// The Chat panel's LOCAL mode, sitting in the bottom chat dock:
// the live nearby-chat transcript + a Say composer. The transcript
// reads the core's `chat` flow (`ViewerSession.chat.value`,
// `StateFlow<List<ChatEntry>>`, base ViewerSession.kt:110) filtered
// to the local kinds (D126-O2-7); the composer reuses the
// established pipeline — `MacChatComposer.classify` (trim + `/lua`
// prefix) then the core (D126-O2-8): chat lines go through
// `ViewerSession.sendChatLine` (CmdLine word match + Say on
// channel 0), macro lines through `ViewerSession.runMacroCommand`
// with source `.chatLine` (the call the macro adapter's header
// reserves for the chat bar).
//
// The filter is display-only over the core's own kinds — no
// protocol behaviour invented: LOCAL is nearby avatar chat
// (`ChatFromSimulator`, ViewerSession.kt:1310, sessionId null),
// OBJECT_IM is object chat from the same message (sourceType 2 —
// the official viewer shows object chat in nearby chat),
// SYSTEM is the core's own `system()` lines (ViewerSession.kt:
// 6057 — the official viewer shows system lines in local chat).
// IM entries (sessionId set) never appear here; they belong to
// the Messages / Groups modes. Cross-check (F126-2): every
// sessionId-nil entry the core constructs is one of these three
// kinds — the kind filter and the sessionId-nil filter agree on
// every construction site in ViewerSession.kt.
//
// The adapter follows the group-chat adapter's shape exactly
// (`MacGroupChatSessionAdapter`: attach/detach, 1 s poll while
// attached, synchronous `.value` snapshots, merge by id capped at
// the core's `takeLast(1000)` bound). The session cycle calls
// `attach(session:)` once a `ViewerSession` exists — no call site
// for ANY adapter's attach exists in this tree yet, the same
// standing state as group chat (D126-O2-10). Until then the view
// shows the honest no-session state; it never claims chat the
// grid has not sent.
//
// macOS parameters (DIFFERENT PARAMETERS RULE): keyboard-first
// tab order, Return submits, Escape dismisses — the composer is a
// TextField with onSubmit (the group-chat composer's shape) plus
// a whisper/say/shout picker (the core's chatType 0/1/2, default
// Say) and a Send button disabled on a blank draft.
//
// Apple proof pending: no Xcode compile on this VM. Verified by
// the Part AO vectors (Python mirrors of the kind filter + merge
// + classify dispatch, Swift surface pins, balance + pbxproj 128
// claim) and the local OpenSim leg.
//
// TODO(first-Xcode-build): confirm the `ChatKind` case spellings
// against the generated header (`LinkpointBase.framework/Headers/
// LinkpointBase-Swift.h`) — the Kotlin UPPER_SNAKE names
// lower-camel-case on export (the CmdLine adapter's header
// precedent: `CmdLine.Command` cases spell `.teleportPosition`),
// so `.local` / `.objectIm` / `.system` are the expected forms;
// confirm `ChatEntry.chatType` exports as `Int32` and `id` /
// `timestampMs` as `Int64` (the group adapter's `Int64(entry.id)`
// precedent).

import AppKit
import Foundation
import Observation
import SwiftUI

// MARK: - One local-chat line

/// One line of the local transcript: the core's `ChatEntry`,
/// LOCAL / OBJECT_IM / SYSTEM kinds only (D126-O2-7). `isSystem`
/// and `isObject` carry the kind for rendering; the raw kind is
/// not kept — the filter already ran.
public struct MacDockedLocalChatLine: Equatable, Identifiable {
    public var id: Int64
    public var fromName: String
    public var text: String
    /// 0 whisper, 1 say, 2 shout (the core's `ChatEntry.chatType`).
    public var chatType: Int32
    public var outgoing: Bool
    public var timestampMs: Int64
    /// The core's `system()` line (kind SYSTEM).
    public var isSystem: Bool
    /// Object chat (kind OBJECT_IM, `ChatFromSimulator` sourceType 2).
    public var isObject: Bool

    public init(
        id: Int64, fromName: String, text: String, chatType: Int32,
        outgoing: Bool, timestampMs: Int64, isSystem: Bool = false, isObject: Bool = false
    ) {
        self.id = id
        self.fromName = fromName
        self.text = text
        self.chatType = chatType
        self.outgoing = outgoing
        self.timestampMs = timestampMs
        self.isSystem = isSystem
        self.isObject = isObject
    }
}

/// Merge new lines into the transcript (D126-O2-9): the
/// `macGroupChatMerge` shape — dedup by id, id order, cap at the
/// core's `takeLast(1000)` bound on `_chat` (ViewerSession.kt
/// `addChat`). `existing` is already merged; `new` is one poll's
/// snapshot.
public func macDockedLocalChatMerge(
    existing: [MacDockedLocalChatLine],
    new: [MacDockedLocalChatLine],
    cap: Int = 1000
) -> [MacDockedLocalChatLine] {
    var seen = Set(existing.map { $0.id })
    var merged = existing
    for entry in new where !seen.contains(entry.id) {
        seen.insert(entry.id)
        merged.append(entry)
    }
    if merged.count > cap {
        merged = Array(merged.suffix(cap))
    }
    return merged
}

// MARK: - The adapter

/// What one composer send did (the group-chat `sent` / `refused` /
/// `noSession` shape, plus the CmdLine-consumed case: a line the
/// core's word table ate reports as a local system line, not as
/// chat sent).
public enum MacDockedLocalChatSendResult: Equatable {
    /// Sent as chat (Say on channel 0, or the picked chat type).
    case sent
    /// Consumed by the core's CmdLine word table (or run as a
    /// macro) — the result reports as a local system line.
    case consumedAsCommand
    /// Not sent, with the honest reason (no session, or the core
    /// call threw).
    case refused(String)
}

/// The local-chat half of the base session, behind a class the
/// docked Chat panel drives once a session is connected.
/// Constructed with no session; the session cycle attaches the
/// live `ViewerSession` (D126-O2-10).
@MainActor
@Observable
public final class MacDockedLocalChatAdapter {

    /// The local transcript, oldest first: merged poll snapshots.
    public private(set) var lines: [MacDockedLocalChatLine] = []
    /// The one-line status: no-session until attached, then the
    /// live count — never a claim the grid has not made.
    public private(set) var statusLine: String = "No session — local chat is unavailable until login."
    /// The last send failure, if any — cleared on the next send.
    /// The view shows it under the composer; a sent line clears
    /// it by replacing it with nothing (nil), never with a
    /// success claim.
    public private(set) var sendError: String?
    public private(set) var isSessionAttached: Bool = false

    /// The macro prefix the composer classifies on (D126-O2-8):
    /// the core's default `/lua` (the `MacMacroSettings`
    /// default) until the session cycle wires the macro store's
    /// configured prefix in. The core strips the configured
    /// prefix itself in `runMacroCommand`; the shell only
    /// classifies on this value.
    public var macroPrefix: String = "/lua"

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?
    @ObservationIgnored private var cmdLineAdapter: LinkpointBaseCmdLineAdapter?
    @ObservationIgnored private var macroAdapter: LinkpointBaseMacroAdapter?
    @ObservationIgnored private var pollTimer: Timer?

    public init() {}

    // MARK: Attach / detach

    /// Attach the live session. The session cycle calls this once
    /// a `ViewerSession` exists; until then the adapter holds no
    /// lines and the view shows the no-session state.
    public func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        self.cmdLineAdapter = LinkpointBaseCmdLineAdapter(session: session)
        self.macroAdapter = LinkpointBaseMacroAdapter(session: session)
        isSessionAttached = true
        startPolling()
        refreshFromCore()
    }

    /// Detach on logout / teardown. The lines clear with the
    /// session — the core clears its own `_chat` on connect, and
    /// the shell holds no chat state past the session that
    /// produced it.
    public func detach() {
        stopPolling()
        session = nil
        cmdLineAdapter = nil
        macroAdapter = nil
        isSessionAttached = false
        lines = []
        sendError = nil
        statusLine = "No session — local chat is unavailable until login."
    }

    /// Alias the session window's Log Out path uses, matching the
    /// other adapters' `resetOnDisconnected` spelling.
    public func resetOnDisconnected() {
        detach()
    }

    // MARK: Polling

    /// Poll the core once a second while attached (the
    /// filter-log precedent). The timer fires on the main run
    /// loop; each fire is one synchronous snapshot.
    public func startPolling() {
        guard pollTimer == nil, session != nil else { return }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshFromCore()
        }
    }

    public func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: Reading the core

    /// Re-read the core's chat flow and rebuild the published
    /// transcript (D126-O2-7): entries with kind LOCAL,
    /// OBJECT_IM, or SYSTEM. IM entries (sessionId set) are
    /// never local chat — they belong to the Messages / Groups
    /// modes. The snapshot is merged by id (D126-O2-9), never
    /// replaced wholesale, so a poll that re-reads the same
    /// lines does not flicker the transcript.
    public func refreshFromCore() {
        guard let session = session else {
            if !lines.isEmpty { lines = [] }
            let idle = "No session — local chat is unavailable until login."
            if statusLine != idle { statusLine = idle }
            return
        }
        let rawChat = (session.chat.value as? NSArray) ?? []
        var fresh: [MacDockedLocalChatLine] = []
        for item in rawChat {
            guard let entry = item as? LinkpointBase.ChatEntry else { continue }
            let kind = entry.kind
            let isSystem = kind == .system
            let isObject = kind == .objectIm
            guard kind == .local || isObject || isSystem else { continue }
            fresh.append(MacDockedLocalChatLine(
                id: Int64(entry.id),
                fromName: entry.fromName,
                text: entry.text,
                chatType: entry.chatType,
                outgoing: entry.outgoing,
                timestampMs: Int64(entry.timestampMs),
                isSystem: isSystem,
                isObject: isObject
            ))
        }
        let merged = macDockedLocalChatMerge(existing: lines, new: fresh)
        if merged != lines { lines = merged }
        let status = lines.isEmpty
            ? "No nearby chat yet — say something."
            : "\(lines.count) nearby line\(lines.count == 1 ? "" : "s")."
        if statusLine != status { statusLine = status }
    }

    // MARK: Sending

    /// Send one composer line (D126-O2-8): the shell's half is
    /// `MacChatComposer.classify` (trim + `/lua` prefix); the
    /// core does the rest. A chat line goes through
    /// `sendChatLine` (CmdLine word match, then Say on channel 0
    /// at the picked chat type); a macro line goes through
    /// `runMacroCommand` with source `.chatLine`. Empty after
    /// trim sends nothing. Never claims a send the core did not
    /// make: a throw returns `.refused` with the core's reason.
    public func send(text: String, chatType: Int32 = 1) async -> MacDockedLocalChatSendResult {
        guard session != nil else {
            return .refused("No session — local chat is unavailable until login.")
        }
        switch MacChatComposer.classify(text, macroPrefix: macroPrefix) {
        case .empty:
            return .sent
        case .macro(let line):
            guard let macroAdapter = macroAdapter else {
                return .refused("No session — local chat is unavailable until login.")
            }
            do {
                _ = try await macroAdapter.runCommand(line, source: .chatLine)
                sendError = nil
                return .consumedAsCommand
            } catch {
                let message = "The macro did not run: \(error.localizedDescription)"
                sendError = message
                return .refused(message)
            }
        case .chat(let line):
            guard let cmdLineAdapter = cmdLineAdapter else {
                return .refused("No session — local chat is unavailable until login.")
            }
            do {
                _ = try await cmdLineAdapter.sendChatLine(line, chatType: chatType, channel: 0)
                sendError = nil
                return .sent
            } catch {
                let message = "The line was not sent: \(error.localizedDescription)"
                sendError = message
                return .refused(message)
            }
        }
    }
}

// MARK: - The view

/// The local-chat view in the bottom chat dock: the transcript
/// above, the composer below (D126-O2-11). Whisper lines render
/// italic, shout lines semibold — the official viewer's nearby
/// convention; system lines render as the core's own "System"
/// sender, never relabelled.
public struct MacDockedLocalChatView: View {
    var adapter: MacDockedLocalChatAdapter
    /// The signed-in resident's full name, for mention
    /// highlighting in the transcript (mirror cycle 139): the
    /// session cycle supplies it once a session exists; nil
    /// until then, and the transcript renders unstyled.
    var mentionFullName: String? = nil
    /// Called when a message is sent (mirror cycle 347,
    /// W9) — the trunk's `WorldChatBar.onMessageSent`
    /// (WorldScreen.kt:2078–2086): on send the chat bar
    /// clears its own focus and calls this; the future
    /// world view wires it to
    /// `MacWorldViewportFocusRequester.requestViewportFocus(
    /// worldView:clearTextFocus: false, gates:)` (cycle
    /// 346, W3), so focus returns to the viewport. Nil
    /// until the world view lands — the focus clear still
    /// happens (the trunk's chat bar clears focus on send
    /// regardless of who listens).
    var onMessageSent: (() -> Void)? = nil
    @State private var draft = ""
    /// The composer chat type (the core's `ChatEntry.chatType`):
    /// 0 whisper, 1 say, 2 shout. Default Say.
    @State private var chatType: Int32 = 1
    @State private var sending = false
    /// @mention completion state (mirror cycle 139): the
    /// selected candidate, and whether Escape dismissed the list
    /// for the current token (cleared whenever the draft changes).
    @State private var mentionSelection = 0
    @State private var completionSuppressed = false

    public init(adapter: MacDockedLocalChatAdapter, mentionFullName: String? = nil, onMessageSent: (() -> Void)? = nil) {
        self.adapter = adapter
        self.mentionFullName = mentionFullName
        self.onMessageSent = onMessageSent
    }

    /// The @mention candidates for the token the caret is
    /// completing, from the transcript's senders (the nearby
    /// residents) — the caret is taken at the end of the draft,
    /// the typing case; editing mid-draft offers no completion.
    /// Empty when suppressed (Escape), when no token is being
    /// typed, or when no sender matches.
    private var mentionCandidates: [String] {
        guard !completionSuppressed,
              let match = MacMentionCompletion.tokenAtCaret(draft: draft, caret: draft.count) else {
            return []
        }
        let senders = Array(Set(adapter.lines.map { $0.fromName })).sorted()
        return MacMentionCompletion.candidates(token: match.token, names: senders)
    }

    public var body: some View {
        VStack(spacing: 0) {
            transcriptView
            Divider()
            composerView
        }
    }

    private var transcriptView: some View {
        Group {
            if !adapter.isSessionAttached {
                Text(adapter.statusLine)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .accessibilityLabel(adapter.statusLine)
            } else if adapter.lines.isEmpty {
                Text(adapter.statusLine)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .accessibilityLabel(adapter.statusLine)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(adapter.lines) { line in
                                localChatLineView(line)
                                    .id(line.id)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                    }
                    .onChange(of: adapter.lines) { _, newLines in
                        if let last = newLines.last {
                            withAnimation {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func localChatLineView(_ line: MacDockedLocalChatLine) -> some View {
        HStack(alignment: .top, spacing: 4) {
            Text(line.isSystem ? line.fromName : "\(line.fromName):")
                .font(.callout)
                .fontWeight(.semibold)
                .foregroundStyle(line.isSystem ? .secondary : .primary)
            if let mentionFullName {
                // Mirror cycle 139: mention runs in the line's
                // text are emphasised; history/system lines never
                // count as mentions, so they render unstyled here
                // (the detector's history/outgoing rules live in
                // the adapter — this view only styles the text).
                Text(macMentionAttributedText(line.text, fullName: mentionFullName))
                    .font(.callout)
                    .italic(line.chatType == 0)
                    .fontWeight(line.chatType == 2 ? .semibold : .regular)
                    .foregroundStyle(line.isSystem ? .secondary : .primary)
            } else {
                Text(line.text)
                    .font(.callout)
                    .italic(line.chatType == 0)
                    .fontWeight(line.chatType == 2 ? .semibold : .regular)
                    .foregroundStyle(line.isSystem ? .secondary : .primary)
            }
        }
        .accessibilityLabel("\(line.fromName): \(line.text)")
    }

    private var composerView: some View {
        VStack(spacing: 4) {
            // Mirror cycle 139: the @mention completion list
            // sits above the composer while a token is being
            // typed — arrow keys move, Return / Tab accept,
            // Escape dismisses (the handlers live on the field
            // below; the list never takes focus).
            if !mentionCandidates.isEmpty {
                MacMentionCompletionList(
                    candidates: mentionCandidates,
                    selection: $mentionSelection,
                    onSelect: { applyMentionCompletion($0) },
                    onDismiss: { completionSuppressed = true }
                )
                .padding(.horizontal, 8)
            }
            HStack(spacing: 8) {
                Picker("Chat type", selection: $chatType) {
                    Text("Whisper").tag(Int32(0))
                    Text("Say").tag(Int32(1))
                    Text("Shout").tag(Int32(2))
                }
                .pickerStyle(.segmented)
                .help("Whisper, say, or shout — the core's chat type for the line.")
                TextField("Say something…", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { sendDraft() }
                    .help("Type a nearby-chat line — Return sends it. Type @ plus a name to mention a nearby resident.")
                    .disabled(!adapter.isSessionAttached || sending)
                    .onChange(of: draft) { _, _ in
                        mentionSelection = 0
                        completionSuppressed = false
                    }
                    .onKeyPress(.upArrow) {
                        guard !mentionCandidates.isEmpty else { return .ignored }
                        mentionSelection = max(mentionSelection - 1, 0)
                        return .handled
                    }
                    .onKeyPress(.downArrow) {
                        guard !mentionCandidates.isEmpty else { return .ignored }
                        mentionSelection = min(mentionSelection + 1, mentionCandidates.count - 1)
                        return .handled
                    }
                    .onKeyPress(.return) {
                        guard !mentionCandidates.isEmpty else { return .ignored }
                        applyMentionCompletion(mentionCandidates[mentionSelection])
                        return .handled
                    }
                    .onKeyPress(.tab) {
                        guard !mentionCandidates.isEmpty else { return .ignored }
                        applyMentionCompletion(mentionCandidates[mentionSelection])
                        return .handled
                    }
                    .onKeyPress(.escape) {
                        guard !mentionCandidates.isEmpty else { return .ignored }
                        completionSuppressed = true
                        return .handled
                    }
                Button("Send") {
                    sendDraft()
                }
                .help("Send this line as nearby chat.")
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                          || !adapter.isSessionAttached || sending)
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)
            if let error = adapter.sendError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel(error)
            }
        }
        .padding(.bottom, 6)
    }

    /// Accept a completion candidate: replace the token being
    /// typed with "@Full Name " and keep typing after it.
    private func applyMentionCompletion(_ candidate: String) {
        guard let match = MacMentionCompletion.tokenAtCaret(draft: draft, caret: draft.count) else { return }
        let result = MacMentionCompletion.apply(draft: draft, tokenRange: match.range, candidate: candidate)
        draft = result.draft
        mentionSelection = 0
    }

    /// Send the draft (D126-O2-8): the adapter classifies and
    /// dispatches; the view only clears the draft on a send the
    /// adapter made (sent or consumed-as-command) — a refusal
    /// keeps the text so nothing typed is lost.
    private func sendDraft() {
        let text = draft
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              adapter.isSessionAttached, !sending else { return }
        sending = true
        Task { @MainActor in
            let result = await adapter.send(text: text, chatType: chatType)
            sending = false
            switch result {
            case .sent, .consumedAsCommand:
                draft = ""
                // W9 (mirror cycle 347): a send the adapter
                // made hands focus back to the viewport — clear
                // the composer's focus, then call onMessageSent
                // (the world view re-focuses the viewport with
                // `clearTextFocus: false`). A refusal keeps the
                // text AND the focus (`MacWorldChatBarSend`
                // decides), so nothing typed is lost.
                if MacWorldChatBarSend.handsOffFocus(for: result) {
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    onMessageSent?()
                }
            case .refused:
                break
            }
        }
    }
}
