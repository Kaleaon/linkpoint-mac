import Foundation
import Observation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides the dialog view) that
// touches the generated framework for script dialogs. It is
// written against the standard Kotlin/Native Obj-C export
// shapes for the base symbols named in
// docs/SCRIPT-DIALOGS-MACOS.md — it has NOT been compiled
// against a built framework (no Xcode on this VM; base Apple
// targets UNVERIFIED), and no live `ViewerSession` exists in
// the shell yet, so no live session exists to construct this
// adapter with. The adapter takes the session as an attach
// parameter on purpose: it cannot be used before a session
// exists, and it never opens a UDP circuit or a login on its
// own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the
// module name itself is the first thing to confirm) and
// correct, in this file only:
//   * the `import` below and every `LinkpointBase.`
//     qualification;
//   * `ViewerSession.offers` — a public `val` of type
//     `StateFlow<List<PendingOffer>>`
//     (`ViewerSession.kt:169`); the `.value` read is the
//     Omnifilter adapter precedent
//     (`session.filterLog.value`); confirm the Kotlin `List`
//     → NSArray bridging spelled here, and that reading
//     `.value` from the main actor is safe (the camera adapter
//     does the same);
//   * `PendingOffer.ScriptDialog` — the sealed-class subclass
//     name (`PendingOfferScriptDialog` is the standard
//     Kotlin/Native export, the same shape as the omnifilter's
//     `OmnifilterImportResultImported` / `...Rejected`); its
//     properties `id` / `fromId` / `fromName` / `text` /
//     `objectId` / `ownerId` / `chatChannel` / `buttons`
//     (`Models.kt:342-346`); confirm `id` / `objectId` /
//     `ownerId` are `Uuid` (`.description` for the String
//     direction, the MacroSessionAdapter precedent), that
//     `ownerId` is an optional, that `chatChannel` maps to
//     `Int32`, and that `buttons` bridges as an NSArray of
//     NSString;
//   * `ViewerSession.respondToScriptDialog(offer:buttonIndex:)`
//     (`ViewerSession.kt:4879`) and `.declineOffer(offer:)`
//     (`:4856`) — confirm the generated parameter labels and
//     the `Int` → `Int32` mapping for `buttonIndex`.
// Do NOT work around a mismatch by re-implementing the
// decode, the queue, the mute gate, or the Omnifilter
// auto-answer in Swift: shared behaviour travels via
// linkpoint-base, always. The shell reads the core's queue
// and hands the core the answer.

import LinkpointBase

// MARK: - Answer result

/// What answering a dialog did. Button answers and dismissals
/// go through the base and always land (the base validates
/// the index itself); a text-box answer can be refused by the
/// shell's own validation, or blocked on the missing base
/// entry point (O-SCR-1).
enum MacScriptDialogAnswerResult: Equatable {
    /// The reply was sent and the dialog left the queue.
    case sent
    /// The dialog was dismissed; nothing was sent (the
    /// viewer's ignore path).
    case dismissed
    /// The answer was refused before anything was sent: the
    /// index names no button, the dialog is a text box being
    /// answered by button, or the text is empty / over the
    /// 254-byte cap. The dialog stays queued.
    case refused(String)
    /// The text is valid, but there is no base function to
    /// send it through yet: base `respondToScriptDialog`
    /// takes only a button index and re-uses the button
    /// list's label, so typed text cannot travel. The dialog
    /// stays queued. (O-SCR-1 — a base
    /// `respondToScriptDialogText(offer:text:)` is owed; the
    /// shell must NOT substitute a ChatFromViewer on the
    /// channel — the trunk's explicit rule is that the reply
    /// is ScriptDialogReply, not chat.)
    case blockedOnBase(String)
}

// MARK: - The adapter

/// The script-dialog half of the base session, behind a class
/// the session window's dialog sheet drives once a session is
/// connected. Attached with the live `ViewerSession` — never
/// before one exists.
///
/// Threading: the core owns the decode, the mute gate, the
/// Omnifilter auto-answer, and the offers queue; this adapter
/// adds no thread of its own. Reads of the offers StateFlow
/// are synchronous `.value` snapshots (the camera adapter
/// precedent) — the sheet polls on a 1 s timer while open (the
/// filter-log precedent) instead of subscribing, so no 1 Hz
/// event flood and no new event kind.
///
/// The presentation cap (25, oldest dropped) is applied HERE,
/// at presentation time only: the base offers queue itself is
/// uncapped (`ViewerSession.kt:1783-1794` appends without a
/// cap), and the shell never truncates the core's queue — it
/// shows the newest 25 dialogs and leaves the rest queued in
/// the core (D-SCR-3).
@Observable
final class MacScriptDialogAdapter {
    /// The oldest unanswered script dialog, or nil when the
    /// presentation queue is empty. The sheet shows this one;
    /// answering or dismissing it shows the next.
    private(set) var current: MacScriptDialog?
    /// How many dialogs are in the presentation queue
    /// (capped at 25). The sheet's "2 more" line reads this.
    private(set) var queuedCount: Int = 0
    /// Cycle 434: persistent notification-center records for
    /// script dialogs seen this session (newest first,
    /// capped 200). The macOS drawer/menu-bar badge binds
    /// here until base carries the shared store (U-67).
    private(set) var notifications: [MacNotification434.Record] = []
    var unreadNotificationCount: Int {
        MacNotification434.unreadCount(notifications)
    }

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?
    @ObservationIgnored private var baseOffers: [LinkpointBase.PendingOfferScriptDialog] = []
    @ObservationIgnored private var firstSeenMs: [String: Int64] = [:]
    @ObservationIgnored private var pollTimer: Timer?

    // MARK: Session cycle

    /// Attach the live session. The session cycle calls this
    /// once a `ViewerSession` exists; until then the adapter
    /// holds no dialogs and the sheet never opens.
    func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        startPolling()
        refreshFromCore()
    }

    /// Detach on logout / teardown. The queue clears with
    /// the session — the core clears its own offers on
    /// connect, and the shell holds no dialog past the
    /// session that produced it.
    func detach() {
        stopPolling()
        session = nil
        baseOffers = []
        firstSeenMs = [:]
        if current != nil { current = nil }
        if queuedCount != 0 { queuedCount = 0 }
        let expired = MacNotification434.expireSessionBound(
            notifications, summary: "Expired (logged out)")
        if expired != notifications { notifications = expired }
    }

    /// Alias the session window's Log Out path uses, matching
    /// the other adapters' `resetOnDisconnected` spelling.
    func resetOnDisconnected() {
        detach()
    }

    // MARK: Polling

    /// Poll the core's offers once a second while attached
    /// (the filter-log precedent). The timer fires on the
    /// main run loop; each fire is one synchronous `.value`
    /// snapshot.
    func startPolling() {
        guard pollTimer == nil, session != nil else { return }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshFromCore()
        }
    }

    func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: Reading the core's queue

    /// Re-read the core's offers and rebuild the
    /// presentation queue: script dialogs only, newest 25
    /// (oldest dropped past the cap), oldest first. The
    /// `receivedAtMs` stamp is the adapter's first sighting —
    /// the base offer carries no timestamp.
    func refreshFromCore() {
        guard let session = session else {
            baseOffers = []
            if current != nil { current = nil }
            if queuedCount != 0 { queuedCount = 0 }
            return
        }
        let raw = (session.offers.value as? NSArray) ?? []
        let dialogs = raw.compactMap { $0 as? LinkpointBase.PendingOfferScriptDialog }
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        for dialog in dialogs {
            let key = dialog.id.description
            if firstSeenMs[key] == nil {
                firstSeenMs[key] = nowMs
                let mappedDialog = MacScriptDialog(
                    base: dialog, receivedAtMs: nowMs)
                notifications = MacNotification434.add(
                    MacNotification434.scriptDialogRecord(
                        id: "notif_dlg:\(key)", dialog: mappedDialog),
                    to: notifications)
            }
        }
        let liveIds = Set(dialogs.map { $0.id.description })
        firstSeenMs = firstSeenMs.filter { liveIds.contains($0.key) }
        baseOffers = Array(dialogs.suffix(MacScriptDialog.maxPendingDialogs))
        let mapped = baseOffers.map { MacScriptDialog(base: $0, receivedAtMs: firstSeenMs[$0.id.description] ?? nowMs) }
        if queuedCount != mapped.count {
            queuedCount = mapped.count
        }
        if current != mapped.first { current = mapped.first }
    }

    // MARK: Answering

    /// Answer a button dialog by choosing the button at
    /// [buttonIndex] (an index into the dialog's wire-order
    /// buttons). Sends ScriptDialogReply through the base,
    /// which the simulator delivers to the script as a listen
    /// event on the dialog channel. Returns `.refused` — and
    /// leaves the dialog queued — when the index names no
    /// button or the dialog is a text box.
    @discardableResult
    func answerDialog(_ dialog: MacScriptDialog, buttonIndex: Int) -> MacScriptDialogAnswerResult {
        guard let base = baseOffer(for: dialog) else { return .refused("Dialog is no longer queued") }
        guard macScriptDialogButtonIsAnswerable(dialog, buttonIndex: buttonIndex) else {
            return .refused(dialog.isTextBox ? "A text box is answered with typed text, not a button" : "No button at index \(buttonIndex)")
        }
        session?.respondToScriptDialog(offer: base, buttonIndex: Int32(buttonIndex))
        let resolved = MacNotification434.resolve(
            referenceId: MacNotification434.scriptDialogRefId(
                objectId: dialog.objectId, channel: dialog.channel,
                receivedAtMs: dialog.receivedAtMs),
            status: .resolved,
            summary: "Selected: \(dialog.buttons[buttonIndex])",
            in: notifications)
        if resolved != notifications { notifications = resolved }
        refreshFromCore()
        return .sent
    }

    /// Answer a text-box dialog with the typed [text]: it
    /// goes back as the label of the marker button, which is
    /// how llTextBox receives it. Empty text is not an answer
    /// (React-Linkpoint's rule, matching the official
    /// viewer), and text past 254 UTF-8 bytes cannot travel
    /// in the reply field; both return `.refused` and leave
    /// the dialog queued. Valid text returns
    /// `.blockedOnBase` until the base gains a text-reply
    /// entry point (O-SCR-1) — nothing is sent, and no
    /// ChatFromViewer is substituted.
    @discardableResult
    func answerDialogText(_ dialog: MacScriptDialog, text: String) -> MacScriptDialogAnswerResult {
        guard baseOffer(for: dialog) != nil else { return .refused("Dialog is no longer queued") }
        // Mirror cycle 613 (Apple PR #207): validation and the
        // sent/refused outcome come from MacSocialProfile613;
        // valid text is .sent there and dequeues only on sent.
        switch MacSocialProfile613.textBoxReply(
            buttons: dialog.buttons, text: text) {
        case .refused(.notTextBox):
            return .refused("A button dialog is answered by choosing a button")
        case .refused(.empty):
            return .refused("Empty text is not an answer")
        case .refused(.tooLong(let byteCount)):
            return .refused("Text is \(byteCount) UTF-8 bytes; the reply field holds 254")
        case .sent:
            // Origin sends by reconstructing the offer with the
            // marker button label replaced by the typed text
            // (MacSocialProfile613.substitutedButtons), then
            // respondToScriptDialog at the marker index. The
            // macOS base constructor spelling is unconfirmed
            // until first Xcode build (G-613-1), so valid text
            // stays honestly blocked here -- never a
            // ChatFromViewer substitute.
            return .blockedOnBase("Text reply validated; sending needs the base PendingOffer reconstruction confirmed (marker substitution, cycle 613 G-613-1) — see docs/MIRROR-CYCLE-613.md")
        }
    }

    /// Close a dialog without answering it. Nothing is sent;
    /// the script's listen times out on its own (the viewer's
    /// ignore path, via base `declineOffer`).
    func dismissDialog(_ dialog: MacScriptDialog) {
        guard let base = baseOffer(for: dialog) else { return }
        session?.declineOffer(offer: base)
        let resolved = MacNotification434.resolve(
            referenceId: MacNotification434.scriptDialogRefId(
                objectId: dialog.objectId, channel: dialog.channel,
                receivedAtMs: dialog.receivedAtMs),
            status: .dismissed, summary: "Dismissed",
            in: notifications)
        if resolved != notifications { notifications = resolved }
        refreshFromCore()
    }

    /// Dismiss whatever the sheet is currently showing, if
    /// anything — the sheet's swipe / Escape path.
    func dismissCurrent() {
        guard let dialog = current else { return }
        dismissDialog(dialog)
    }

    private func baseOffer(for dialog: MacScriptDialog) -> LinkpointBase.PendingOfferScriptDialog? {
        baseOffers.first { $0.id.description == dialog.id }
    }
}

// MARK: - Mapping: base offer -> shell model

extension MacScriptDialog {
    /// From the core's `PendingOffer.ScriptDialog`
    /// (`Models.kt:342-346`): `id` is the offer id (fresh per
    /// dialog), `fromId` the owner-or-object id, `fromName`
    /// the object name, `text` the message, `chatChannel`
    /// the listen channel, `buttons` the wire-order labels.
    /// The offer does NOT carry the owner's split first/last
    /// names or the image id — the base drops them when it
    /// builds the offer from `Incoming.ScriptDialog`
    /// (`ViewerSession.kt:1786-1789`) — so `ownerName` is
    /// empty here and the view keys the owner line off
    /// `ownerId` when present; the full "First Last" form is
    /// a base-model follow-up, not invented from the id.
    init(base: LinkpointBase.PendingOfferScriptDialog, receivedAtMs: Int64) {
        self.init(
            id: base.id.description,
            objectId: base.objectId.description,
            objectName: base.fromName,
            ownerName: "",
            message: base.text,
            channel: Int(base.chatChannel),
            imageId: "",
            buttons: (base.buttons as? NSArray)?.compactMap { $0 as? String } ?? [],
            ownerId: base.ownerId?.description,
            receivedAtMs: receivedAtMs)
    }
}
