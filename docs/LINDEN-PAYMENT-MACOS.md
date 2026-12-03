# Linden L$ payment modal — macOS

Mirror cycle 77. Swift translation of Linkpoint-Android remote
main `a5a82c21` (full `a5a82c2150575342247e265413d649f09116b5a3`,
Merge PR #3, 2026-12-02T20:56:51Z — "feat(payments): add
confirmed L$ payment modal, PayPriceReply support, and tappable
balance notices"). All three focal blobs re-fetched from the
committed remote and SHA-verified by recomputation (F77.1).
The trunk core at remote head `c665434c` does NOT compile (PR
#10 left duplicate `names`/`requestedNames` declarations in
`ViewerSession.kt:596-599`), so every trunk file was read at
`a5a82c21` only, never at head.

## What landed

### 1. Model — `Linkpoint/MacPaymentModel.swift` (new)

Trunk `core/model/Models.kt` (+145 in PR #3) and
`LindenPaymentModal.kt` (`PaymentTarget`, `PaymentModalStep`,
`LindenPaymentModalDefaults`):

- `MacPaymentTarget`: resident (id + name) vs in-world object
  (id + name, localId, ownerId) — plus a display-only
  `ownerName` hint, which the trunk does not carry: Area
  Search already resolved the owner's name, and the trunk
  resolves it via ObjectPropertiesFamily instead (F77.4). The
  hint is never a protocol fact — the owner id is.
- `MacObjectPayPrice`: PAY_HIDE = -1, PAY_DEFAULT = -2,
  MAX_PAY_BUTTONS = 4, DEFAULT_BUTTONS = [1, 5, 10, 20];
  `allowCustomAmount` (default != PAY_HIDE),
  `suggestedCustomAmount` (default > 0), `visiblePresetButtons`
  (PAY_HIDE omitted, PAY_DEFAULT → DEFAULT_BUTTONS[index],
  > 0 kept), `isPayable`.
- `MacPaymentValidationResult` / `MacPaymentValidator`:
  TRANS_GIFT = 5001, TRANS_PAY_OBJECT = 5008,
  MAX_DESCRIPTION_BYTES = 254; `parsePositiveAmount`
  (digits only, >= 1, overflow rejected); `validate` in the
  trunk's order (self-transfer → object not payable → custom
  hidden → amount shape → balance presence → balance
  sufficiency); `sanitizeDescription` (UTF-8-safe truncation,
  never splits a multi-byte character).
- `MacPaymentDirection` / `MacPaymentStatus` /
  `MacPaymentNotice` / `MacPaymentSubmissionResult` /
  `MacPaymentStep` / `MacPaymentDefaults` (visible presets,
  custom-input visibility, initial custom input, digits-only
  sanitise max 9, `evaluateDraft`, `validationMessage`,
  `canAdvanceToConfirmation`, `canTransmitMoneyTransfer`).

### 2. View — `Linkpoint/MacPaymentView.swift` (new)

Trunk `LindenPaymentModal.kt` (`LindenPaymentModal` +
`BalanceAndPaymentsDialog` + `PaymentNoticeRow`), in macOS
parameters: mouse + keyboard, keyboard-first tab order,
Return submits (`.keyboardShortcut(.defaultAction)`), Escape
dismisses (`.keyboardShortcut(.cancelAction)`), resizable
desktop window sizing, no touch assumptions, no bottom-sheet
chrome. `MacPaymentModalView` (ENTRY → CONFIRM, recipient /
owner / balance card, loading / load-failed / not-payable
branches, preset buttons, digits-only custom field, optional
resident note, validation text, Review → Confirm summary with
exact amount + balance after), `MacBalanceAndPaymentsView`
(balance card + Refresh + notices list), `MacPaymentNoticeRow`
(signed amount, status, owner, balance after, time; tapping
re-opens the payment modal for that notice's target).

### 3. Adapter — `Linkpoint/MacPaymentSessionAdapter.swift` (new)

`@MainActor ObservableObject`, attach/detach/
resetOnDisconnected/setAccount like the other adapters.
Owns the draft, the balance, the notices, and the modal
presentation state; calls base `refreshBalance()` /
`transferMoney(...)` / `balance.value` / `nameOf(id:)` /
`selfId` directly. `submitConfirmedPayment` re-validates the
draft, refuses unless the step is CONFIRM and the draft is
valid, refuses while disconnected, and only then calls base
`transferMoney` once (TRANS_GIFT 5001 / TRANS_PAY_OBJECT
5008) — never retried, never sent on a single click.

### 4. Wiring

- `LinkpointApp.swift`: `@StateObject paymentAdapter`,
  passed to `SessionView` + `AreaSearchView`, account follows
  the login, `.sheet(item: $paymentAdapter.paymentTarget)`
  presents the modal and `.sheet(isPresented:
  $paymentAdapter.showBalanceSheet)` the balance window on
  the main window.
- `SessionView.swift`: `paymentAdapter` param; the L$ balance
  pill button ("L$ X" / "L$ —") opens the balance window;
  `resetOnDisconnected()` on Log Out.
- `AreaSearchView.swift`: `paymentAdapter` param; per-row
  "Pay L$" opens the modal for that object (disabled while
  the hit has no full id — the same guard as Teleport /
  Derender).

### 5. Entry points (trunk → macOS)

| Trunk entry | macOS form |
|---|---|
| Top-bar L$ pill (`topbar_balance_pill`, Root.kt) | Session screen balance pill button → balance window |
| Balance notices tap (BalanceAndPaymentsDialog) | Notice row tap → `openPaymentFromNotice` |
| People / profile Pay L$ (PeopleScreens, InfoScreens) | NOT WIRED — no People/Friends/Radar/profile view exists on macOS yet (F77.6) |
| Object context action (WorldActionSheet) | Area Search per-row "Pay L$" (no world view / context sheet exists yet) |
| Area Search Pay L$ (AreaSearchPanel.kt) | Area Search per-row "Pay L$" |

## Findings

- **F77.1 — blobs verified.** `LindenPaymentModal.kt`
  `0c47ef92bc796b4278e3504adf290aa6788b2b1f` (42,483 B),
  `LindenPaymentModalTest.kt`
  `6ce57e76f70c2da6ab2bfdbf8d229b929af83bdf` (8,744 B),
  `LindenPaymentTest.kt`
  `bd1892289e0987044f0b3595778e2135eee08774` (20,846 B) —
  all three SHA-verified by recomputation from the
  committed remote. Full PR #3 file list resolved from the
  recursive tree of `a5a82c21` (580 entries, not truncated)
  + the compare `c5522739...68f1c3a2` (3 commits, 16 files).
- **F77.2 — brief correction: the model types ARE new in PR
  #3.** The brief says `ObjectPayPrice`, `PaymentDirection`,
  `PaymentNotice`, `PaymentStatus`, `PaymentSubmissionResult`,
  `PaymentValidationResult`, `PaymentValidator` are
  "pre-existing in trunk core, NOT new in PR #3". The compare
  shows `Models.kt` +145 adding every one of them. The
  translation follows the PR #3 text.
- **F77.3 — trunk head is broken; target read only.**
  Remote head `c665434c` (PR #10 merge) leaves duplicate
  `names`/`requestedNames` in `ViewerSession.kt:596-599` —
  the trunk core does not compile at head. All trunk reads
  were at `a5a82c21` as briefed.
- **F77.4 — owner name hint.** The trunk resolves an object's
  owner via ObjectPropertiesFamily (Medium 5/9, new in PR #3)
  and `knownObjectOwnerName`. Base has neither the message
  pair nor the lookup, and AreaSearch hits carry no owner id
  — so the macOS target carries the already-resolved owner
  *name* as a display-only hint. The owner id remains the
  protocol fact; the hint is replaced by the real lookup
  when F77-B1 lands.
- **F77.5 — notice confirmation is a seam.** A locally sent
  payment lands in `notices` at SENT. Its CONFIRMED upgrade
  arrives with the grid's MoneyBalanceReply — base exposes
  `moneyTransactions` (SharedFlow) and `transactionHistory`
  (TransactionHistoryStore), but no macOS adapter observes a
  SharedFlow yet, so the observation wiring is a
  first-Xcode-build item, not faked here.
- **F77.6 — People/profile entry point unwired.** macOS has
  no People, Friends, Radar, or profile view yet, so the
  trunk's resident entry points from PeopleScreens /
  InfoScreens have no macOS surface to attach to. The
  resident modal itself is complete (presets, custom input,
  note, self-transfer guard); the entry point lands with the
  People view.
- **F77.7 — no live transfer leg.** The adapter's submit
  calls base `transferMoney` only once a live session is
  attached; the shell has no live session until the session
  cycle wires `attach`. Sending real L$ is Joe-gated.
  Vectors verify the gate, never a live send.
- **F77.8 — disk.** 54 GB free (BELOW the 55 GB floor;
  source-only, no downloads; already reported once — do not
  re-report).

## Base follow-up F77-B1 (recorded, NOT claimed — U-67 in flight)

Base commonMain already HAS: wire numbers (RequestPayPrice
Low 161, PayPriceReply Low 162, MoneyTransferRequest Low
311, MoneyBalanceRequest Low 313, MoneyBalanceReply Low
314), `MoneyTransactionType` (GIFT 5001, PAY_OBJECT 5008),
`TransactionFlags`, `MoneyTransaction`,
`TransactionHistory`, `ViewerSession.balance` /
`refreshBalance()` / `transferMoney(...)` /
`moneyTransactions`, `nameOf(id:)` / `resolveNames(ids:)`,
`selfId`. Base does NOT have:

1. `ObjectPayPrice` + `PaymentValidator` +
   `PaymentValidationResult` + `PaymentNotice` /
   `PaymentDirection` / `PaymentStatus` +
   `PaymentSubmissionResult` (trunk `Models.kt` +145).
2. `Messages.requestPayPrice` + `Incoming.PayPriceReply`
   parse + `requestObjectPropertiesFamily` +
   `Incoming.ObjectPropertiesFamily` parse + MoneyBalance
   TransactionInfo decode (trunk `Messages.kt`).
3. `Msg.RequestObjectPropertiesFamily` (Medium 5) +
   `Msg.ObjectPropertiesFamily` (Medium 9) (trunk `Wire.kt`).
4. `ViewerSession.requestObjectPayPrice` /
   `submitConfirmedPayment` / `paymentNotices` /
   `knownNames` / `objectOwners` / `knownObjectOwnerName` /
   `ensureNamesRequested` / the `payObject` single-tap guard
   (trunk `ViewerSession.kt` +300/−8).
5. `SceneStore.applyObjectOwner` (trunk `SceneStore.kt` +8).

When (1)–(4) land in base, the macOS adapter's
`loadPayPrice()` sends the real RequestPayPrice and the
object modal stops taking the load-failed branch; the
`ownerName` hint (F77.4) is replaced by the real owner
lookup.

## Cycle 86 — PR #18 group-owned owner resolution

Mirror cycle 86 (2026-12-02): Android merge `15ea10ce`
("fix(payments): resolve PR #3 post-merge regressions
cleanly against latest main", diff `6f17fea9...15ea10ce`,
3 files). The shell-side delta landed in pure Swift:

- `MacGroupOwnerResolution` (`MacPaymentModel.swift`) —
  the trunk's `knownObjectOwnerName` group branch +
  `resolveGroupNameOrNull` + the WorldActionSheet
  zero-UUID fallback, verbatim semantics.
- `MacPaymentTarget.payTarget` factory — pay targets are
  built through it; a zero owner id falls back to the
  fetched group id, which stands in the owner slot exactly
  as the trunk's ObjectProperties arm stores it.
- `MacPaymentSessionAdapter` — group-owned object set +
  learned/membership group-name maps, `noteGroupOwnedObject`
  / `noteGroupName` seams, membership names seeded from
  `session.groups` at attach, `ownerDisplayName` resolving
  `"<Group> (Group)"` / `"Group-owned"` first.
- `MacAreaHit.ownerId` / `.groupId` + `isGroupOwned`
  (`AreaSearch.swift`), populated by `fetchProperties`
  from base `ObjectProperties` (ownerId + groupId), and
  the Area Search "Pay L$" button builds through the
  factory and reports group-owned hits first.

CORRECTIONS recorded this cycle (both are brief/doc
premises, not code):

- **The cycle-86 brief's premise is wrong.** It says base
  "already has UUIDGroupNameRequest Low 237/238 per cycle
  82 B82-4". It does not: the cycle-82 record pins TRUNK
  blobs, and the base-seed checkout has no group-name
  surface at all — no `Msg.UUIDGroupNameRequest` /
  `Msg.UUIDGroupNameReply`, no `uuidGroupNameRequest`
  builder, no `Incoming.UuidGroupNames` parse, no
  `requestGroupNames`, no `resolveGroupNameOrNull`, no
  `_groupOwnedObjects`, no `knownObjectOwnerName`. The
  whole PR #18 core half is a base follow-up (F86-B1
  below), not a spelling check.
- **F77-B1 items 2–3 are stale.** Base-seed now HAS
  `Msg.ObjectPropertiesFamily` (Medium 10 — base
  `Wire.kt:60`, agreeing with the trunk's Medium 10 and
  with PR #18's doc correction of Medium 9 → Medium 10),
  the `Incoming.ObjectPropertiesFamily` parse storing
  ownerId + groupId in the properties store (base
  `ViewerSession.kt:1368`), `requestObjectProperties`
  (`:2085`), and `Messages.requestObjectPropertiesFamily`
  (Medium 5). What base still lacks from item 2 is only
  the pay-price half: `Messages.requestPayPrice` +
  `Incoming.PayPriceReply` parse (the wire numbers Low
  161/162 exist in base `Wire.kt:111-112`). Items 1, 4,
  5 stand as written.

### Base follow-up F86-B1 (recorded, NOT claimed — U-67 in flight)

Land the PR #18 core half in base commonMain, in trunk
order (trunk `ViewerSession.kt` at merge `15ea10ce`,
blob `70819b6b305b5adb93a691b3861a1226d0b8de28`):

1. `Msg.UUIDGroupNameRequest = low(237)` /
   `Msg.UUIDGroupNameReply = low(238)` (trunk
   `Wire.kt:151-152`) + `Messages.uuidGroupNameRequest`
   (1..255 ids, `u8` count + UUIDs, reliable) +
   `Incoming.UuidGroupNames` parse (trunk
   `Messages.kt:1763`).
2. `requestGroupNames` (fresh = non-zero, unlearned,
   unrequested; chunked 50) + `resolveGroupNameOrNull`
   (learned map, then `_groups`, rejecting blank / "—")
   + `_groupOwnedObjects` / `groupOwnedObjects` +
   `knownObjectOwnerName` with the group branch
   (`"<Name> (Group)"` / `"Group-owned"`, keyed on the
   OBJECT id being in the group-owned set — PR #18 fixes
   the pre-merge `ownerId in` check to `objectId in`).
3. ObjectProperties arm: track `missingGroups`, remove
   the object from `_groupOwnedObjects` when a valid
   owner appears, `requestGroupNames(missingGroups)` after
   the update. ObjectUpdate arm: `requestGroupNames` on
   the group-owned path.
4. `requestObjectPayPrice` doc: ObjectPropertiesFamily is
   Medium 5 -> Medium 10 (already true in base
   `Wire.kt:60`; the doc line is the only change).
5. The `LindenPaymentTest` group test contract
   (`groupOwnedObjectResolvesGroupOwnerNameForPaymentConfirmation`):
   ObjectPropertiesFamily OwnerID nil + GroupID set ->
   `"Group-owned"`, then UUIDGroupNameReply ->
   `"Creators Guild (Group)"`.

When F86-B1 lands, the shell seams close: `noteGroupName`
is fed from the `UuidGroupNames` parse, `noteGroupOwnedObject`
from the ObjectProperties/ObjectUpdate arms, and the
adapter's membership seeding becomes the fallback the
trunk already treats it as — nothing in the shell changes
shape.

## Not mirrored (inventoried)

- `MockGrid` pay-price / money-transfer fixtures (trunk
  `MockGrid.kt` +62) — the mock grid is a test double, no
  macOS form; the vectors mirror its cases as pure-model
  checks instead.
- `ViewerSession.kt` name-cache / group-owner plumbing
  beyond `nameOf` (the duplicate-declaration breakage at
  head means the trunk's own session half is mid-repair;
  the macOS adapter uses only the base surface that exists).
- `strings.xml` additions — macOS strings live in
  `Localizable.xcstrings`; the three payment strings are
  inline in the views this cycle (a localisation pass
  moves them when the xcstrings workflow lands).
- PR #8 (URL→URI), PR #10 (compose-fetchers), PR #7, PR #5
  — later cycles' targets.

## Open items

- **O77.1 — base pay-price half (F77-B1).** Land
  `requestPayPrice` + `PayPriceReply` parse +
  `requestObjectPayPrice` in base commonMain; the adapter's
  `loadPayPrice()` then sends the real request and the object
  modal stops taking the load-failed branch.
- **O77.2 — notice CONFIRMED wiring (F77.5).** Observe base
  `moneyTransactions` / `transactionHistory` so SENT notices
  upgrade to CONFIRMED on the grid's MoneyBalanceReply.
- **O77.3 — People/profile entry point (F77.6).** Wire the
  resident modal from the People view when it lands.
- **O77.4 — first live transfer (F77.7).** Joe-gated: attach
  the adapter in the session cycle, then the first real L$
  send is Joe's call.
- **O86.1 — base PR #18 core half (F86-B1).** Land
  `UUIDGroupNameRequest`/`Reply` (Low 237/238),
  `requestGroupNames`, `resolveGroupNameOrNull`,
  `_groupOwnedObjects`, and the `knownObjectOwnerName`
  group branch in base commonMain; the shell's
  `noteGroupOwnedObject` / `noteGroupName` seams then close
  and the membership seeding becomes the fallback. Until
  then the shell resolves group owners only for objects
  whose properties Area Search fetched.

## First-Xcode-build items

- Confirm the generated-header spellings listed in
  `MacPaymentSessionAdapter.swift` (`balance.value` as
  NSNumber?, `refreshBalance()`, `transferMoney`
  labels + Int32 mapping, `selfId.description`,
  `nameOf(id:)`, `Uuid.companion.fromString`).
- Wire `moneyTransactions` / `transactionHistory`
  observation so SENT notices upgrade to CONFIRMED on the
  grid's MoneyBalanceReply (F77.5).
- Attach the adapter in the session cycle
  (`attach(session:)`), then Joe-gated first live transfer.
- People/profile entry point when the People view lands
  (F77.6).
