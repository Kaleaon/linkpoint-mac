# Mirror cycle 522 (macOS): Buy Land covenant timeout + inline error

Android PR #366 "Add covenant timeout, reachable retry, and
inline purchase error banner in BuyLandModal" (merge
1b188f00, head 705bb7a5, base fea8865c, 3 files +128/-29:
BuyLandModal.kt, strings_commerce.xml,
BuyLandAndCommerceUiTest.kt), verified read-only via PAT
gh.py. Shipped: merge is ancestor of aaf71c41 (compare
ahead 63/behind 0); direct tag lookup v2.0.0.433
"Linkpoint 2.0.331" targets aaf71c41.

Semantics: covenant request in
LaunchedEffect(covenantId, retryNonce); exception ->
Failed(localized fallback), no reply in 8_000 ms ->
Failed(timeout string), reply cancels pending delay.
Retry full-width 48dp, testTag buy_land_covenant_retry_btn,
discarded runCatching removed. submissionError set on
Rejected/Disconnected (still forwarded to onStatus),
cleared on ownership/group/covenant-acceptance edits,
retry, success; inline polite-status banner above action
bar; 3 localized strings.

Prior mac credit, untouched: MacObjectBuySheet (463),
MacParcelAdminGate491. No Buy Land/covenant/parcel-purchase
surface existed on macOS. Cycle 519 record-fill flag-held
and c511 staged queue untouched, per brief.

Landed (cycle 526, with 523/524): MacBuyLand522 policy +
16 pinned vectors. macOS translation: per-sheet-instance
state in the session window (multi-window isolation), no
48pt touch floor (standard Tab-reachable button, Return
activates, Escape cancels), VoiceOver announcement instead
of polite status, menu bar unclaimed, no entitlement
change, no wire behaviour invented.

Defects recorded, not copied: (1) raw exception message
shown to user — typed failure reasons -> localized keys.
(2) disconnected conflated with timeout (full 8s wait) —
disconnected fails immediately. (3) no generation guard
beyond effect cancellation — stale reply/timeout ignored.
(4) error not cleared on parcel/price change — any input
edit clears.

Verification: swift_balance via vectors.py import clean
([], 0) both files; python replica PASS (7 checks).
UNVERIFIED-ON-APPLE (no Xcode).

Landed cycle 526 via PAT Git Database API tree built on
remote bc981405 (tree a66925fb) — no synced checkout,
no git inside flagged scratch trees; pbxproj suffixes
02AE/02AF. Local mac-seed remains stale ce947fe (cycle-511
staged queue untouched); cycle-519 record-fill still
flag-held. UNVERIFIED-ON-APPLE.

Catch-up: Buy Land sheet UI wiring this policy to base
covenant/purchase verbs when they exist; first Xcode run
executes pinnedVectors522().

Remote: 6dd5c237 (tree cd9b9f9d), parent bc981405,
readback verified (landed cycle 526 with 522+523+524).
