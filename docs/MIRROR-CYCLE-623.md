# Mirror cycle 623 (macOS) — commerce + task gateways

Origin check: Apple (iOS) 58538e2a..9984e75e is one
commit, "Fix Appetize runtime layers: ChatLog export,
l10n count, HUD preset" — an iOS runtime/test fix (a
Transferable `DataRepresentation` for the iOS chat log
plus two test-expectation corrections). No substantive
contract to translate, so this leg takes the queued
mac parity chunk from cycle 622: the object-commerce
and task-inventory gateways from iOS PR #194's
`CapabilityGateways.swift`, following the
object-properties gateway landed in cycle 622
(`MacObjectGateway622`, remote 9fa96517).

Genuine macOS gap: mac had the buy sheet
(`MacObjectBuySheet`, cycle 463) and `MacBuyObjectResult`
but no gateway layer, so a Buy / Contents command would
embed an inline stub or invent a purchase result /
contents rows while linkpoint-base `buyObjectAsync` /
task-inventory verbs are unlanded. Landed:

- `MacObjectCommerceGateway` +
  `MacPendingBaseObjectCommerceGateway`: pending buy
  returns `.invalidSale` with the pending notice, never
  `.sent`; no session returns `.disconnected` (iOS
  semantics over the existing mac result type).
- `MacTaskInventoryGateway` +
  `MacPendingBaseTaskInventoryGateway` +
  `MacTaskInventoryActionResult`: cached contents `[]`,
  request pending/unavailable by session, mutations
  pending with per-action notices, `noSession` without
  a session. Rows reuse `MacBuySheetContentsItem`, the
  type the mac buy sheet already reads — not iOS
  `ShoppingTaskItem`.
- `MacCommerceTaskPolicy623`: per-window Buy/Contents
  presentation for context menu / menu bar / keyboard.
  Buy order: selection, then sale type (1...3 =
  Original/Copy/Contents; not-for-sale never shows a
  pending-purchase notice), then session, then gateway
  availability. `mayDisplayContents` pins that a
  pending gateway's `[]` never renders as proven-empty.

macOS parameters, not an iOS copy: right-click + menu
bar + keyboard command, per-window selection/session
passed into shared stateless gateways, resizable
multi-window; no touch/safe-area/single-window hub
routing. Sandbox/entitlements unchanged.

Queued, not landed here: the ~69 remaining
ObservableObject stores (G-621-1), and wiring a Buy /
Contents surface to these gateways when base verbs
land.

Verification: swift_balance ([],0) on new Swift via
vectors.py import; replica checks of the presentation
and gateway tables. No Xcode — UNVERIFIED-ON-APPLE;
Buy/Contents-window run owed when a surface consumes
the gateways.
