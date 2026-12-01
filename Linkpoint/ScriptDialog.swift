import Foundation

// MARK: - Script dialogs (llDialog / llTextBox; design §6, mirror cycle 37)
//
// A framework-free Swift mirror of the dialog model the Android
// trunk landed in remote main `da6e1b062` (session: script dialogs
// + text boxes ported from React-Linkpoint) — translated into
// macOS parameters, and corrected in one place where the trunk
// is wrong (see F37.1 in docs/SCRIPT-DIALOGS-MACOS.md).
//
// THE WIRE NUMBERS ARE 190 / 191, NOT 430 / 431. The trunk's
// `Wire.kt` says ScriptDialog Low 430 / ScriptDialogReply Low
// 431 "per message_template.msg" — that is wrong. The
// authoritative master template
// (secondlife/master-message-template, version 2.0, fetched
// Dec 1, 2026) says:
//   ScriptDialog Low 190 Trusted Zerocoded
//   ScriptDialogReply Low 191 NotTrusted Zerocoded
// and Low 430 is LargeGenericMessage, Low 431 is
// ObjectBypassModUpdate. The trunk's decode would never fire
// on a real dialog packet, and its reply would go out as an
// ObjectBypassModUpdate — its ScriptDialogTest passes only
// because the FakeSim encodes with the same wrong numbers.
// linkpoint-base already has the RIGHT numbers
// (`Wire.kt:126-127`, `Messages.kt:1546` decode,
// `Messages.kt:665-676` reply builder), so the macOS shell
// rides the base and never re-states the numbers here. Do NOT
// "fix" this file to 430/431; the trunk landing needs a fix
// commit instead (O-SCR-3).
//
// Where the model lives: the base owns the wire decode
// (`Incoming.ScriptDialog`, Low 190: Data block — object id,
// owner first/last name, object name, message Variable 2,
// chat channel, image id — then the variable Buttons block,
// then the optional OwnerData block newer simulators append)
// and the session queue (`ViewerSession.offers`, U-24
// `PendingOffer.ScriptDialog`; mute gate + Omnifilter
// auto-answer happen in base `onScriptDialog`,
// `ViewerSession.kt:1783-1794`, before the shell ever sees a
// dialog). This file is only the shell-side shape: the marker,
// the 254-byte cap, and the queue rule the shell presents by.
//
// macOS parameters (translation, never an iOS copy):
// - One dialog at a time as a SHEET attached to the session
//   window (the trunk's AlertDialog beside OffersBanner, in
//   Android parameters) — a desktop sheet, not a phone alert.
// - Keyboard-first: Return submits a text-box answer, Escape
//   dismisses (Ignore, sends nothing) — mouse clicks are the
//   fallback, not the primary path.
// - The dialog queue is per-SESSION, not per-window: one
//   queue shared by every window of that session; the sheet
//   shows the oldest first.
// - Button answers go through base
//   `ViewerSession.respondToScriptDialog` (`:4879`); dismiss
//   through `declineOffer` (`:4856`, which sends nothing for a
//   dialog — the viewer's ignore path). Text-box answers are
//   BLOCKED on a base entry point that does not exist yet
//   (O-SCR-1): `respondToScriptDialog` takes only an index and
//   re-uses the button list's label, so it cannot send typed
//   text — the adapter validates and reports the block, and
//   the view shows the field with the reason instead of a
//   dead Submit. No ChatFromViewer substitution: the trunk's
//   explicit rule is that the reply is ScriptDialogReply, not
//   chat, so the script hears exactly one answer.
//
// FIRST XCODE BUILD pins (adapter file, not this one):
// - The `PendingOfferScriptDialog` subclass name and the
//   `offers.value` NSArray bridging are spelled in
//   ScriptDialogSessionAdapter.swift against the Kotlin/Native
//   export shapes — confirm them against the generated header
//   the way the Omnifilter adapter's banner requires.

/// A script dialog an object is showing us (llDialog), or a
/// text box (llTextBox) when one of the button labels is
/// [textBoxMarker] — the behaviour follows the official
/// viewer's dialog handling, as in React-Linkpoint's
/// interactions layer (`interactions.ts`, `ScriptDialogRequest`)
/// and the trunk's `Models.kt`: the typed text is sent back
/// as the label of the marker button. Nothing here is
/// invented: an instance exists only because the simulator
/// sent the ScriptDialog message (Low 190).
struct MacScriptDialog: Equatable, Identifiable {
    /// The base offer's id (the `PendingOffer.ScriptDialog`
    /// id — a fresh UUID per dialog, NOT the object id), as a
    /// string. The adapter uses it to find the base offer to
    /// answer or dismiss.
    var id: String
    /// The object showing the dialog.
    var objectId: String
    var objectName: String
    /// The object owner's name, first and last joined as the
    /// simulator sent them — when the source carries it. The
    /// base-offer mapping leaves this empty (the base drops
    /// the split names when it builds the offer; see
    /// ScriptDialogSessionAdapter) and keys the owner line
    /// off `ownerId` instead.
    var ownerName: String
    var message: String
    /// The chat channel the script listens on; the reply is
    /// addressed to it.
    var channel: Int
    var imageId: String
    /// Button labels in wire order, including the text-box
    /// marker when present.
    var buttons: [String]
    /// The owner's agent id when the simulator sent the
    /// OwnerData block, else nil.
    var ownerId: String?
    /// Milliseconds since the epoch when the adapter first saw
    /// this dialog (the base offer carries no timestamp).
    var receivedAtMs: Int64

    /// Index of the text-box marker button, or -1 for an
    /// ordinary button dialog.
    var textBoxIndex: Int { buttons.firstIndex(of: Self.textBoxMarker) ?? -1 }
    var isTextBox: Bool { textBoxIndex >= 0 }
    /// Labels offered as buttons; the text-box marker is a
    /// prompt for typed text, not a choice.
    var visibleButtons: [String] {
        isTextBox ? buttons.enumerated().filter { $0.offset != textBoxIndex }.map { $0.element } : buttons
    }

    /// The button label a script uses (llTextBox) to ask for
    /// typed text instead of a choice.
    static let textBoxMarker = "!!llTextBox!!"
    /// Longest reply label in UTF-8 bytes: a ScriptDialogReply
    /// label is a Variable 1 field, and the wire writer adds a
    /// NUL terminator inside the same 255-byte budget.
    static let maxReplyBytes = 254
    /// Unanswered script dialogs kept in the presentation
    /// queue; the oldest are dropped past this
    /// (React-Linkpoint's `MAX_INTERACTIONS`, the trunk's
    /// `MAX_PENDING_DIALOGS`). The base offers queue itself is
    /// uncapped — the cap is applied by the shell at
    /// presentation time only (D-SCR-3).
    static let maxPendingDialogs = 25
}

/// The UTF-8 byte length of [text] — the unit the 254-byte
/// reply cap is measured in (a label is a Variable 1 field;
/// multi-byte characters count as their UTF-8 bytes, not as
/// characters).
func macScriptDialogReplyByteCount(_ text: String) -> Int {
    text.utf8.count
}

/// Whether [text] may travel as a ScriptDialogReply label:
/// non-empty (React-Linkpoint's rule, matching the official
/// viewer — empty text is not an answer) and at most
/// [MacScriptDialog.maxReplyBytes] UTF-8 bytes. The trunk's
/// `answerDialog` / `answerDialogText` refuse the same two
/// cases and leave the dialog queued.
func macScriptDialogReplyIsSendable(_ text: String) -> Bool {
    !text.isEmpty && macScriptDialogReplyByteCount(text) <= MacScriptDialog.maxReplyBytes
}

/// Whether the button at [buttonIndex] names a real button of
/// [dialog] (the trunk's `answerDialog` returns false — and
/// leaves the dialog queued — when it does not, and when the
/// dialog is a text box, which must be answered with typed
/// text instead).
func macScriptDialogButtonIsAnswerable(_ dialog: MacScriptDialog, buttonIndex: Int) -> Bool {
    !dialog.isTextBox && buttonIndex >= 0 && buttonIndex < dialog.buttons.count
}
