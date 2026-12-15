# Mirror cycle 622 (macOS) — object-properties gateway

Origin: Apple (iOS) 9f61b26b..75c04208 (62 commits) lands
Stitch PR #194 (More Hub routing with capability-gated
docked tool hosts), PR #213 (settings hub / Cycle 545
panels / social consolidation), PR #209 (localization
linter + top-15 view migration), and the s1311
AccessibleHeading/AccessibleTextField audit fix. The
newest substantive bounded semantic is PR #194's
capability-gateway layer (`CapabilityGateways.swift`):
protocol-typed gateways report honest availability
(`.unavailable` / `.pendingBase` / `.available`) and never
fabricate grid state while linkpoint-base verbs are
unlanded.

Genuine macOS gap: mac had no gateway layer at all (code
search `ObjectPropertiesGateway` = 0 hits), so an Inspect
surface would embed an inline stub or invent object
names/sale prices. This leg translates the
object-properties gateway — the read side Inspect needs
first — to macOS parameters:

- `MacCapabilityAvailability`, `MacObjectPropertiesSnapshot`
  (field set identical to iOS so a live gateway swaps in
  with no UI rewrite), `MacObjectPropertiesGateway`,
  stateless `MacPendingBaseObjectPropertiesGateway`
  (cached = nil always; request = pendingBase with a
  session, unavailable without).
- `MacObjectGatewayPolicy622`: per-window Inspect
  presentation for context menu / menu bar / keyboard —
  selection checked before session (no target = disabled
  regardless of login), multi-selection inspects the
  primary, pending/unavailable-with-session shows the
  honest notice, snapshots display only from a live
  gateway (never-fabricate rule).

macOS parameters, not an iOS copy: right-click + menu bar
+ keyboard command, per-window selection passed into a
shared stateless gateway, resizable multi-window; no
touch/safe-area/single-window hub routing.
Sandbox/entitlements unchanged.

Queued, not landed here: object-commerce and
task-inventory gateways from the same PR (need
BuyObjectResult / task-item shapes per window), and the
~69 remaining ObservableObject stores (G-621-1).

Verification: swift_balance ([],0) on new Swift via
vectors.py import; replica checks of the presentation
table. No Xcode — UNVERIFIED-ON-APPLE; Inspect-window run
owed when a surface consumes the gateway.
