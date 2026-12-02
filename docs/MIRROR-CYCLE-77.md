# Mirror cycle 77 — macOS leg: Linden L$ payment modal

## Target

Linkpoint-Android remote main `a5a82c21`
(full `a5a82c2150575342247e265413d649f09116b5a3`,
2026-12-02T20:56:51Z = 14:56:51 CST; parents `c5522739` +
`68f1c3a2`, tree `52308d221510afa154e41ab07cc7c036429bf1d3` —
"feat(payments): add confirmed L$ payment modal, PayPriceReply
support, and tappable balance notices", Merge PR #3). All
three focal blobs re-fetched from the committed remote and
SHA-verified by recomputation (see R2).

Remote heads at leg start (~15:25 CST Dec 2, 2026):
base `f251ca87` (U-67 still in flight, NOT landed),
Android `a5a82c21` (the target; live head has since moved to
`c665434c` — see F77.3), pc `656e1f23`,
Apple `0e5a297a`, mac `4875c60d` (cycle-76 follow-up —
LANDED, local HEAD `b8ed49f`, tree
`b0d251eed95bce3e24876a7437f099cedff12865` == remote
tree), linux `c752cd97`.

Lock: shared Apple STATE.md session 469 carries a
completion line (~15:18 CST) — the lock did not apply.
Apple session 459 complete 11:40 CST. The mac-seed tree
holds no in-flight leg work (only the six pre-existing
untracked cycle docs). Per the brief, this leg DOES append
its entry to the shared Apple STATE.md (the cycle-76 macOS
leg did not, for append-race reasons; the cycle-77 brief
directs the append — done last, after the pushes, with a
fresh read of the file top). Disk: 54 GB free at leg start
(BELOW the 55 GB floor; source-only, no downloads; already
reported once — do not re-report).

## Scope guard (enforced)

`a5a82c21`'s diff is PR #3 (16 files, 3 commits). Mirrored
ONLY the payment-modal surface: the payment model
(ObjectPayPrice / PaymentValidator / validation results /
notices / submission results), the two-step modal + balance
& notices window, the session adapter (balance read,
confirmed send via base `transferMoney`), and the app
wiring (session-screen balance pill, Area Search Pay L$,
notice tap). NOT mirrored: the MockGrid pay-price /
money-transfer fixtures (test double, no macOS form), the
trunk ViewerSession.kt name-cache / group-owner plumbing
beyond base `nameOf` (the trunk head `c665434c` does not
compile — see F77.3), `strings.xml` additions (macOS
strings live in `Localizable.xcstrings`), PR #8 (URL→URI),
PR #10 (compose-fetchers), PR #7, PR #5 — later cycles'
targets, per the brief. Base `core/model` payment types:
none exist, and U-67 is still in flight (base-seed is read-only this cycle);
the missing base half is follow-up
F77-B1, not this leg.

## What landed

### 1. Model — `Linkpoint/MacPaymentModel.swift` (new, 386 lines)

Trunk `Models.kt` (+145 in PR #3, blob `9f8312b0`) +
`LindenPaymentModal.kt` (`PaymentTarget`,
`PaymentModalStep`, `LindenPaymentModalDefaults`, blob
`0c47ef92`): `MacPaymentTarget` (resident vs in-world
object, plus a display-only `ownerName` hint — F77.4),
`MacObjectPayPrice` (PAY_HIDE -1, PAY_DEFAULT -2, MAX 4,
DEFAULT_BUTTONS [1,5,10,20], visible-preset mapping),
`MacPaymentValidationResult` / `MacPaymentValidator`
(TRANS_GIFT 5001, TRANS_PAY_OBJECT 5008, MAX_DESCRIPTION
254, parse/validate/sanitise in the trunk's order),
`MacPaymentDirection` / `MacPaymentStatus` /
`MacPaymentNotice` / `MacPaymentSubmissionResult` /
`MacPaymentStep` / `MacPaymentDefaults` (visible presets,
custom visibility, initial input, digits-only sanitise max
9, evaluateDraft, validation messages, the two gate
predicates).

### 2. View — `Linkpoint/MacPaymentView.swift` (new, 384 lines)

Trunk `LindenPaymentModal.kt` (`LindenPaymentModal` +
`BalanceAndPaymentsDialog` + `PaymentNoticeRow`), in
macOS parameters: mouse + keyboard, keyboard-first tab
order, Return submits, Escape dismisses, resizable desktop
window sizing. `MacPaymentModalView` (ENTRY → CONFIRM,
recipient / owner / balance card, loading / load-failed /
not-payable branches, preset buttons, digits-only custom
field, optional resident note, validation text, Review →
Confirm summary with exact amount + balance after),
`MacBalanceAndPaymentsView` (balance card + Refresh +
notices list), `MacPaymentNoticeRow` (signed amount,
status, owner, balance after, time; tapping re-opens the
payment modal for that notice's target).

### 3. Adapter — `Linkpoint/MacPaymentSessionAdapter.swift` (new, 523 lines)

`@MainActor ObservableObject`, attach/detach/
resetOnDisconnected/setAccount like the other adapters.
Owns the draft, the balance, the notices, and the modal
presentation state; calls base `refreshBalance()` /
`transferMoney(...)` / `balance.value` / `nameOf(id:)` /
`selfId` directly. `submitConfirmedPayment` re-validates
the draft, refuses unless the step is CONFIRM and the
draft is valid, refuses while disconnected, and only then
calls base `transferMoney` once — never retried, never
sent on a single click. Object pay-price load takes the
trunk's load-failed branch until the base half lands
(F77-B1) — no pay price is ever invented.

### 4. Wiring

`LinkpointApp.swift` (+28/−2): `@StateObject
paymentAdapter`, passed to `SessionView` + `AreaSearchView`,
account follows the login, `.sheet(item:
$paymentAdapter.paymentTarget)` presents the modal and
`.sheet(isPresented: $paymentAdapter.showBalanceSheet)`
the balance window on the main window.
`SessionView.swift` (+12): `paymentAdapter` param; the L$
balance pill button ("L$ X" / "L$ —") opens the balance
window; `resetOnDisconnected()` on Log Out.
`AreaSearchView.swift` (+28): `paymentAdapter` param;
per-row "Pay L$" opens the modal for that object
(disabled while the hit has no full id).
`project.pbxproj` (+12): ids `...ED` (MacPaymentModel),
`...EE` (MacPaymentView), `...EF`
(MacPaymentSessionAdapter) — build files, file refs, group
children, Sources phase. Live max before the leg: build
file + file ref `...EC`, plist ref `...E4`.
Tree: 145 → 148 Swift files.

## Shas

- Code commit: `c13dbc4ce4e66e99a278d5823d45497d4a4e5de9`
  (remote), local
  `b07e9d31ca289fad2f605336e996fdd33dfbee79`, tree
  `70557b82e13c557661723a7df82a357e2c727415`, parent =
  remote head `4875c60db9f7a0845b3b10066a73768a68d689f9`
  re-read fresh immediately before pushing; remote head
  tree `b0d251eed95bce3e24876a7437f099cedff12865` == local
  parent tree. Ref PATCHed after the expected 422.
- Record commit: this commit, on main directly after
  `c13dbc4ce4e66e99a278d5823d45497d4a4e5de9`.
- Follow-up commit (fill landed counts): this commit, on main
  directly after `5fcce0b8f0af453f5ae69871d21a5a0b5fe9bc87`.

## Trunk blobs (all sixteen, from committed remote `a5a82c21`)

- `0c47ef92bc796b4278e3504adf290aa6788b2b1f` LindenPaymentModal.kt
- `6ce57e76f70c2da6ab2bfdbf8d229b929af83bdf` LindenPaymentModalTest.kt
- `bd1892289e0987044f0b3595778e2135eee08774` LindenPaymentTest.kt
- `5d3d157117f626810e842831d7205ec838239c86` ViewerSession.kt (at target)
- `9f8312b0b616de3491e619422c6509353a4ce3f7` Models.kt
- `f5b22335028e2fb6b23c98f0650585ef06921b4f` Messages.kt
- `9f3f8096e92b88c7cbd01cbc6624fb45035411dc` Wire.kt
- `2fa196f65501232ef94de8327e15f33390ca4e9d` SceneStore.kt
- `a01a35fc4790f6e621acf9442d81a37f510ff590` ViewerHost.kt
- `318d93336aa8afadb01c95501592b835d4705b16` AreaSearchPanel.kt
- `f8d33ecfd4aa7ca8cdf4fa06191a540e55cce940` InfoScreens.kt
- `70417e00359927ad89c99c9f3e3f3a2617b5660b` PeopleScreens.kt
- `ca74065b5c05fa8adaab9e442ff08c4c590b6b48` Root.kt
- `b80af454c4b808419aab19e3bd62424fd39c3e59` WorldActionSheet.kt
- `2a9437d90467d050795d31bf20c2bc95e71cc296` strings.xml
- (Not mirrored: `3bbe9c294277badeb4dd123bda1e840fa353d87d` MockGrid.kt — test double, inventoried.)

## Verification

- Vectors `hidden_files/cycle74-macos-vectors.py`
  (contents rewritten for cycle 77 — the file name is
  reused, no new script file: the fixed `vectors.py`
  currently holds iOS cycle-76 content and the parallel
  iOS leg may use it; clobbering it would race. Flagged
  for the coordinator to resolve the shared-vectors.py
  question): plain **102 passed, 0 failed, 5 pending**
  (the 5 pends are the R2.9 code-push pend + the --landed
  checks); `--landed`: **105 passed, 0 failed, 1 pending**
  (the 1 pend is R2.9, head moved by this leg's pushes).
- R1: Python mirrors of the Swift payment semantics
  (preset mapping incl. PAY_HIDE/PAY_DEFAULT goldens,
  validator goldens, confirm-gate goldens, description
  truncation golden 252 bytes) + pins on the Swift logic.
- R2: all sixteen trunk blob SHAs from committed remote
  `a5a82c21` (3 new + 13 modified, payment hunks pinned);
  live-head ancestry check (F77.3).
- R3: balance scanner over all 148 Swift files.
- R4: pbxproj/tree/git status.
- R5: OpenSim HTTP 404.
- R6: remote tree holds the landed files.
- No Xcode compile — Apple proof pending.
- No live transfer leg — vectors only.

## Findings (full detail: `docs/LINDEN-PAYMENT-MACOS.md`)

- F77.1 blobs verified (all three focal SHAs recomputed).
- F77.2 brief correction: the payment model types ARE new
  in PR #3 (Models.kt +145) — the brief's "pre-existing"
  premise is wrong; the translation follows the PR #3 text.
- F77.3 trunk head `c665434c` does not compile (PR #10
  duplicate `names`/`requestedNames`, ViewerSession.kt:
  596-599) — all trunk reads at `a5a82c21` only.
- F77.4 owner-name hint: the trunk resolves owners via
  ObjectPropertiesFamily; base has neither the message pair
  nor the lookup, so the macOS target carries the
  already-resolved owner name as a display-only hint.
- F77.5 notice confirmation is a seam: SENT notices upgrade
  to CONFIRMED via MoneyBalanceReply — first-Xcode-build
  wiring (O77.2).
- F77.6 People/profile entry point unwired — macOS has no
  People, Friends, Radar, or profile view yet.
- F77.7 no live transfer leg — Joe-gated (O77.4).
- F77.8 disk 54 GB, below the 55 GB floor (already reported
  once — do not re-report).

## Base follow-up F77-B1 (recorded, NOT claimed)

Base commonMain already HAS the wire numbers, Money
transaction types, TransactionHistory, balance /
refreshBalance / transferMoney / moneyTransactions,
nameOf / resolveNames, selfId. Base does NOT have
ObjectPayPrice + PaymentValidator + validation / notice /
submission types, requestPayPrice + PayPriceReply parse,
RequestObjectPropertiesFamily / ObjectPropertiesFamily
(Medium 5/9), requestObjectPayPrice /
submitConfirmedPayment / paymentNotices / knownNames /
objectOwners / knownObjectOwnerName /
ensureNamesRequested / the payObject guard, or
SceneStore.applyObjectOwner. When that half lands, the
adapter's `loadPayPrice()` sends the real RequestPayPrice
and the object modal stops taking the load-failed branch.

## Still open

- First Xcode build, Simulator/device login, renderer
  remainder (Filament world view replacing
  ConnectedView); O-SD-1/O-SD-2; O-MS-1/O-MS-2; Vercel
  ingest function deploy (bug-reporting delivery);
  base-seed refresh (voice-gate `5569886f`) owed to the
  main session.
- O77.1 base pay-price half (F77-B1); O77.2 notice
  CONFIRMED wiring (F77.5); O77.3 People/profile entry
  point (F77.6); O77.4 first live transfer, Joe-gated
  (F77.7).
- U-67 IN PROGRESS; U-68 claim once U-67 lands; F383.2
  base half; iOS U-51 + cycle-51–64 + cycle-67 + cycle-69
  staged pieces landing in order; cycle-77 close
  (coordinator's).
- Disk: 54 GB free at close (BELOW the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).
- The shared `vectors.py` question: the fixed Apple
  script currently holds iOS cycle-76 content while both
  legs are told to use it — the two parallel legs cannot
  share one vectors file with different contents. This
  leg reused its existing `cycle74-macos-vectors.py`
  invocation (contents rewritten for cycle 77) — no new
  file, no new approval card, no race. Coordinator to rule.

## Gate note for the 20-min loop

Remote mac head is now
`c13dbc4ce4e66e99a278d5823d45497d4a4e5de9` (cycle-77 code);
the record (this commit) follows directly after it.
Remote Android head `c665434c` (the cycle-77 target
`a5a82c21` is its ancestor — trunk moved past it, and the
head does not compile, see F77.3); remote base head
`f251ca87` (U-67 still IN PROGRESS, NOT landed). Re-read
remote heads before any push, per the push-race rule. The
working mac tree is
`~/workspace/linkpoint-repos-work/mac-seed` (148 Swift
files, pbxproj live max `...EF`, next claim block from
`...F0`).
