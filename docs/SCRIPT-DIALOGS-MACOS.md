# Script dialogs (llDialog / llTextBox) — macOS

**Date:** 2026-12-01 (mirror cycle 37)
**Target:** script dialogs, LANDED in Kaleaon/Linkpoint-Android
remote main `da6e1b062` (Dec 1, 2026): ScriptDialog decode +
ScriptDialogReply builder, ViewerSession dialogs queue cap 25
drop-oldest, text-box via the `!!llTextBox!!` marker with a
254-byte reply cap, Compose ScriptDialogCard.
**Core:** none this cycle — the base ALREADY owns the dialog
wire path (U-24, correct numbers; see §1). base-seed NOT
touched (U-67 in flight). NO WORK-QUEUE claim.
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — Swift model + session adapter + sheet UI
+ this spec (see `docs/MIRROR-CYCLE-37.md` for the push).
No Xcode here — label Apple proof pending.

## §1 The wire numbers are 190 / 191 — the trunk is wrong (F37.1)

The trunk's `Wire.kt` (`da6e1b062`) says:

```
ScriptDialog: Low 430, Trusted, Zerocoded (message_template.msg)
ScriptDialogReply: Low 431, NotTrusted, Zerocoded (message_template.msg)
```

That is WRONG. The authoritative master template
(`secondlife/master-message-template`, version 2.0, fetched
Dec 1, 2026 — header: "Low: 431" is the highest Low number)
says:

```
ScriptDialog Low 190 Trusted Zerocoded
ScriptDialogReply Low 191 NotTrusted Zerocoded
LargeGenericMessage Low 430 NotTrusted Unencoded UDPDeprecated
ObjectBypassModUpdate Low 431 NotTrusted Zerocoded
```

The template bodies confirm the shapes the trunk ported
(Data block: ObjectID, FirstName, LastName, ObjectName,
Message Variable 2, ChatChannel S32, ImageID; Buttons
Variable: ButtonLabel Variable 1; OwnerData Variable:
OwnerID; reply: AgentData + Data with ObjectID, ChatChannel,
ButtonIndex, ButtonLabel Variable 1) — the trunk's block
layout is right, only the numbers are wrong. Consequence:
the trunk's decode would never fire on a real dialog packet
(430 is LargeGenericMessage), and its reply would go out as
an ObjectBypassModUpdate. Its `ScriptDialogTest` passes
only because the FakeSim encodes with the same wrong
numbers — the tests are self-consistent, not grid-true.

**linkpoint-base already has the right numbers**
(`Wire.kt:126-127`, `Messages.kt:1546` decode,
`Messages.kt:665-676` reply builder), so the macOS shell
rides the base and never re-states the numbers anywhere in
Swift. Do NOT "fix" the macOS files to 430/431. The trunk
landing needs a fix commit (O-SCR-3, coordinator's) — and
any platform that copied 430/431 from the trunk needs the
same fix. This is the cycle's main finding, not a footnote.

## §2 What the base already owns (read-only pins)

- Decode: `Messages.parse`, `Msg.ScriptDialog` (Low 190):
  Data block, variable Buttons block, optional OwnerData
  block (`Messages.kt:1546-1560`). Reply builder
  `Messages.scriptDialogReply` (`:665-676`): AgentData +
  object id + channel + button index + label (Variable 1).
- Session: `ViewerSession.onScriptDialog` (`:1783-1794`):
  mute gate (object or owner muted → dropped silently, the
  official viewer's rule), then `PendingOffer.ScriptDialog`
  into the `offers` StateFlow (`:169`), UNLESS Omnifilter
  auto-answers it first (`maybeAutoAnswerScriptDialog`,
  `:5598-5620`). The offers queue is UNCAPPED — the shell
  applies the 25-cap at presentation time only (D-SCR-3).
- Model: `PendingOffer.ScriptDialog` (`Models.kt:342-346`):
  id (fresh per dialog), fromId (owner or object), fromName
  (object name), text (message), objectId, ownerId (null
  when the grid sent no OwnerData), chatChannel, buttons
  (wire order). The offer drops the owner's split
  first/last names and the image id — the shell does not
  invent them (see §3).
- Answers: `respondToScriptDialog(offer, buttonIndex)`
  (`:4879`) — sends ScriptDialogReply with the button's
  index and label, removes the offer; out-of-range index
  answers nothing. `declineOffer` (`:4856`) — sends nothing
  for a dialog (the viewer's ignore path). `acceptOffer`
  (`:4823`) answers a dialog with button 0 — the shell does
  NOT use it (a dialog answer is a choice, not an accept).
- The base has NO text-box marker and NO 254-byte cap
  anywhere (grep: no `TEXT_BOX_MARKER`, no
  `MAX_REPLY_BYTES` in base) — those live in the trunk
  model and React only, and in the Swift model here.

## §3 The Swift surface

- `Linkpoint/ScriptDialog.swift` (framework-free): the
  shell model `MacScriptDialog` (id, objectId, objectName,
  ownerName, message, channel, imageId, buttons, ownerId,
  receivedAtMs), `textBoxMarker = "!!llTextBox!!"`,
  `maxReplyBytes = 254`, `maxPendingDialogs = 25`,
  `textBoxIndex` / `isTextBox` / `visibleButtons`
  (the marker is a prompt for typed text, not a choice),
  `macScriptDialogReplyByteCount` (UTF-8 bytes — the unit
  the cap is measured in), `macScriptDialogReplyIsSendable`
  (non-empty and ≤ 254 bytes), and
  `macScriptDialogButtonIsAnswerable` (not a text box, index
  in range).
- `Linkpoint/ScriptDialogSessionAdapter.swift` (imports
  `LinkpointBase`): `MacScriptDialogAdapter`
  (ObservableObject, app-level `@StateObject` in
  `LinkpointApp`, attached with the live `ViewerSession` —
  never before one exists). Polls `session.offers.value`
  once a second while attached (the filter-log precedent),
  filters to `PendingOffer.ScriptDialog`, applies the 25-cap
  (`suffix(25)`, oldest dropped), oldest first. `current`
  is the sheet's dialog; `queuedCount` feeds the "N more"
  line. `answerDialog` → base `respondToScriptDialog`;
  `dismissDialog` / `dismissCurrent` → base
  `declineOffer`; `answerDialogText` validates (non-empty,
  ≤ 254 UTF-8 bytes) and returns `.blockedOnBase` until the
  base gains a text-reply entry point (O-SCR-1). The
  `receivedAtMs` stamp is the adapter's first sighting —
  the base offer carries no timestamp.
- `Linkpoint/ScriptDialogView.swift`:
  `ScriptDialogSheetView` — a sheet attached to the session
  window (`.sheet` in `SessionView`, driven by
  `adapter.current`). Object name title, owner id line when
  present, message, wire-order button grid (wrapping,
  Tab-able), text field + byte count + Submit for text
  boxes, Ignore dismisses silently. Keyboard-first: Return
  submits a text-box answer (`.defaultAction` on Submit),
  Escape dismisses (`.cancelAction` on Ignore). Sheet
  dismissal (swipe / Escape) ignores the dialog, exactly
  like Ignore. One dialog at a time; answering or ignoring
  shows the next.
- Wiring: `LinkpointApp` holds the adapter as
  `@StateObject` and passes it to `SessionView`; Log Out
  calls `dialogAdapter.resetOnDisconnected()`. The sheet
  never opens on its own — the adapter holds no dialogs
  until the session cycle attaches the live session.

## §4 Decisions

- **D-SCR-1 (wire numbers):** 190/191 per the master
  template. The trunk's 430/431 are not mirrored, not
  copied, not "fixed" on the macOS side — they are a trunk
  bug (F37.1) reported to the coordinator.
- **D-SCR-2 (base owns the wire):** dialogs ride the base
  offers queue (U-24), not a separate dialogs flow. The
  base owns decode, mute gate, Omnifilter auto-answer, and
  the queue; the shell only presents and answers. No Swift
  re-implementation of any of it.
- **D-SCR-3 (cap at presentation):** the 25-cap is applied
  by the shell (`suffix(25)`) because the base offers queue
  is uncapped. The shell never truncates the core's queue.
- **D-SCR-4 (text-box replies blocked, honestly):** the
  base `respondToScriptDialog` takes only an index and
  re-uses the button list's label, so typed text cannot
  travel through it. The adapter validates and returns
  `.blockedOnBase`; the view shows the field + byte count +
  the reason, Submit disabled. NO ChatFromViewer
  substitution — the trunk's explicit rule is that the
  reply is ScriptDialogReply, so the script hears exactly
  one answer. A chat on the channel would also be heard by
  every other listener on that channel.
- **D-SCR-5 (owner name gap):** the base offer drops the
  owner's split first/last names and the image id, so the
  shell shows the owner id when present and no image. The
  full "First Last" form is a base-model follow-up, not
  invented from the id.

## §5 Open items

- **O-SCR-1:** base `respondToScriptDialogText(offer:text:)`
  owed (U-68 candidate, once U-67 lands): a text-reply
  entry point that sends ScriptDialogReply with the marker
  index and the typed label, with the same empty/overlong
  refusals. Until then text-box answers are validated but
  unsent on macOS (and the trunk's `answerDialogText` is
  the only working one — on the wrong message numbers).
- **O-SCR-2:** first Xcode build pins — the
  `PendingOfferScriptDialog` subclass name, the
  `offers.value` NSArray bridging, the
  `respondToScriptDialog(offer:buttonIndex:)` /
  `declineOffer(offer:)` label spellings, the `Int` →
  `Int32` mapping (see the adapter file's banner).
- **O-SCR-3:** trunk fix for 430/431 → 190/191
  (coordinator's; affects Android first, and any platform
  that copied the trunk's numbers). The trunk's
  ScriptDialogTest should also assert against the template
  numbers, not only against its own `Msg` constants.
- **O-SCR-4:** live leg — a real llDialog / llTextBox
  against the local OpenSim, Joe-gated like every live leg.

## §6 Verification

Vectors `cycle37-macos-scriptdialogs-glint-vectors.py`
(in the Apple goal's `hidden_files/test-vectors/`):
template numbers 190/191 read from the fetched master
template (430 = LargeGenericMessage, 431 =
ObjectBypassModUpdate); trunk numbers asserted wrong;
base pins at their exact lines; Swift marker / 254-byte
cap / 25-cap / text-box index / visible-buttons rules
transliterated in Python against the Android trunk's
`ScriptDialogTest` vectors (marker-only dialog, plain
dialog, byte counts incl. multi-byte); pbxproj Sources ==
Swift files on disk; local OpenSim answering on
`http://127.0.0.1:9000/` (HTTP 404 = grid listening).
No Xcode compile here; no live leg — Joe-gated.
