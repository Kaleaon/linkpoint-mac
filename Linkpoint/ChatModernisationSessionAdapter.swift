import Foundation
import Observation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides the chat views) that touches
// the generated framework for chat modernisation. It is written
// against the standard Kotlin/Native Obj-C export shapes for the
// base symbols named in docs/CHAT-MODERNISATION-MACOS.md — it has
// NOT been compiled against a built framework (no Xcode on this VM;
// base Apple targets UNVERIFIED), and no live `ViewerSession`
// exists in the shell yet, so no live session exists to construct
// this adapter with. The adapter takes the session as an attach
// parameter on purpose: it cannot be used before a session exists,
// and it never opens a UDP circuit or a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the
// module name itself is the first thing to confirm) and
// correct, in this file only:
//   * the `import` below and every `LinkpointBase.`
//     qualification;
//   * `ViewerSession.chat` — a public `val` of type
//     `StateFlow<List<ChatEntry>>` (`ViewerSession.kt:110`, base
//     remote `f251ca87`); confirm the property is exported (a
//     `val` on the class, not a getter-only shape the header
//     drops) and that reading `.value` from the main actor is
//     safe (the group-chat adapter does the same);
//   * `ChatEntry` (`Models.kt:9-38`) — `id` (`Long`),
//     `fromId` (`Uuid?`), `fromName` (`String`), `text`
//     (`String`), `timestampMs` (`Long`), `history` (`Bool`),
//     `outgoing` (`Bool`), `sessionId` (`Uuid?` — the group id
//     for group chat, the MacGroupChatSessionAdapter precedent);
//     confirm `fromId` / `sessionId` are optional `Uuid`s
//     (`.description` for the String direction) and that
//     `history` is a plain `Bool`, not a getter-only property;
//   * `Uuid.fromString(_:)` — the Area Search precedent
//     (`LinkpointBase.Uuid.fromString(...)`); the Animation
//     Override adapter spells it
//     `LinkpointBase.Uuid.companion.fromString(string:)` — if
//     one form is missing from the header, use the other, in
//     this file only.
// Do NOT work around a mismatch by re-implementing the fetch,
// the mention check, or the snooze gate against the wire: the
// core owns the chat flow, this file only reads it.

import LinkpointBase

// MARK: - The chat-modernisation half of the base session
//
// Owns the three modernisation behaviours against one live
// session: @mention detection over the core's `chat` flow,
// the per-group snooze gate over the snooze store, and the
// torn-off IM windows over the window manager. The pure logic
// lives in `ChatModernisation.swift`; this class only maps the
// core's types onto it and owns the per-account state.
//
// The session cycle calls `attach(session:fullName:)` once a
// `ViewerSession` exists — no call site for ANY adapter's attach
// exists in this tree yet (D126-O2-10). Until then the adapter
// holds no session and every verb refuses honestly; the snooze
// store and the torn-off manager still work per account (they
// need no session), so the Groups list and the Conversations
// menu are live before login.

/// The chat-modernisation half of the base session, behind a
/// class the session cycle attaches the live `ViewerSession` to
/// once a session exists.
@MainActor
@Observable
public final class MacChatModernisationSessionAdapter {
    /// The signed-in resident's full name ("Kaleaon Resident"),
    /// set at attach from the login result — mention detection
    /// matches against this. Nil until a session is attached.
    public private(set) var fullName: String?

    /// True once a live session is attached.
    public private(set) var isSessionAttached = false

    /// The per-group snooze store for the current account. The
    /// Groups window reads this object directly; the adapter
    /// only forwards the account.
    public let snoozeStore: MacGroupSnoozeStore

    /// The torn-off IM window manager for the current account.
    /// The Conversations menu reads this object directly.
    public let tornOffManager: MacTornOffIMWindowManager

    public init(defaults: UserDefaults = .standard) {
        self.snoozeStore = MacGroupSnoozeStore(defaults: defaults)
        self.tornOffManager = MacTornOffIMWindowManager(defaults: defaults)
    }

    // MARK: - Account

    /// Follow the login: both per-account stores switch accounts
    /// (or empty when signed out — nothing is written for a nil
    /// account). Called from `LinkpointApp`'s login onChange,
    /// beside the other per-account stores.
    public func setAccount(_ account: String?) {
        snoozeStore.setAccount(account)
        tornOffManager.setAccount(account)
    }

    // MARK: - Attach / detach

    /// Attach the live session and the resident's full name.
    /// Prunes expired snoozes on attach, so a group snoozed
    /// yesterday does not stay snoozed past its hour.
    public func attach(session: LinkpointBase.ViewerSession, fullName: String) {
        self.session = session
        if self.fullName != fullName { self.fullName = fullName }
        if self.isSessionAttached != true { self.isSessionAttached = true }
        snoozeStore.pruneExpired()
    }

    /// Detach on log out: drop the session, close every torn-off
    /// window (the detached set itself is kept per account — the
    /// menu offers the windows back after the next login), and
    /// forget the full name.
    public func detach() {
        session = nil
        if fullName != nil { fullName = nil }
        if isSessionAttached != false { isSessionAttached = false }
        tornOffManager.closeAllWindows()
    }

    // MARK: - @mentions

    /// True when [entry] should be surfaced as a mention of the
    /// signed-in resident: a live, incoming line (never our own
    /// words, never a history row, never a line from the resident
    /// themselves) whose text mentions them. False when no session
    /// is attached — there is no full name to match against.
    public func isMention(entry: LinkpointBase.ChatEntry) -> Bool {
        guard let fullName else { return false }
        return MacMentionDetector.isMentionFor(
            line: MacMentionableLine(
                fromName: entry.fromName,
                text: entry.text,
                outgoing: entry.outgoing,
                history: entry.history),
            fullName: fullName)
    }

    /// The mention spans of [text] as an attributed string
    /// (mention runs strongly emphasised in the accent colour).
    /// Transcript rows render through this; with no full name yet
    /// the text comes back unstyled.
    public func mentionAttributedText(_ text: String) -> AttributedString {
        guard let fullName else { return AttributedString(text) }
        return macMentionAttributedText(text, fullName: fullName)
    }

    // MARK: - Group snooze gate

    /// Whether a group-chat line from [groupId] should raise an
    /// unread / notification surface: never for history or our
    /// own lines, never while the group is snoozed. The transcript
    /// still renders the line — snooze silences the surface, not
    /// the chat (the Catznip rule, the trunk's Main.kt:4326
    /// mention gate beside it).
    public func shouldNotify(entry: LinkpointBase.ChatEntry, groupId: String) -> Bool {
        if entry.history || entry.outgoing { return false }
        return !snoozeStore.isSnoozed(groupId: groupId)
    }

    /// Snooze [groupId] for [durationMs] (one of
    /// `MacGroupSnooze.menuDurations`, or `oneHourMs` /
    /// `eightHoursMs` / `indefinite` directly).
    public func snoozeGroup(_ groupId: String, durationMs: Int64) {
        snoozeStore.snooze(groupId: groupId, durationMs: durationMs)
    }

    /// Turn [groupId]'s snooze back on (remove it).
    public func unsnoozeGroup(_ groupId: String) {
        snoozeStore.unsnooze(groupId: groupId)
    }

    // MARK: - Torn-off IM windows

    /// Detach a 1:1 conversation into its own window.
    public func detachConversation(partnerId: String, displayName: String) {
        tornOffManager.detach(partnerId: partnerId, displayName: displayName)
    }

    /// Reattach a torn-off conversation (closes its window).
    public func reattachConversation(partnerId: String) {
        tornOffManager.reattach(partnerId: partnerId)
    }

    /// Bring a detached conversation's window to front.
    public func bringDetachedToFront(partnerId: String) {
        tornOffManager.bringToFront(partnerId: partnerId)
    }

    /// Drop detached partners with no live conversation left.
    public func pruneDetached(livePartnerIds: Set<String>) {
        tornOffManager.prune(livePartnerIds: livePartnerIds)
    }

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?
}
