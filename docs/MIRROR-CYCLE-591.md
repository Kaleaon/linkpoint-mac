# Mirror cycle 591 (macOS) — RLVa run + sit locks

Target: Android PR #796 (merge `1eac544c`, Android head
`082c782e` at brief time), 21 files — `@alwaysrun`,
`@temprun`, `@sitground`, `@sittp` enforced end to end:
`RlvaEngine` gates + `maxSitDistanceMeters()` (bare
`@sittp` = 1.5 m, minimum across numeric limits),
`ViewerSession` run clearing / Always Run rejection /
movement + autopilot masking / `sitOn` distance gate
(1 mm epsilon) / `sitOnGround` gate, Compose toggle +
chip + action-sheet gating, audit-sheet labels, 5 new
strings × 11 locales. `@sit:<uuid>=force` still
bypasses `@sit`/`@sittp`; emergency clear and disable
RLVa stay enabled.

## Audit

At mac main `a1eaa7a8` (998 paths), `MacRlvaPolicy.swift`
(cycle 456) already owns the engine, `canSit`/`canUnsit`,
`maxTouchDistanceMeters` and the audit/emergency
surface — credited, not duplicated. It has no
alwaysrun/temprun/sitground/sittp gate. Mirrored to
Kaleaon/linkpoint-mac only; no iOS shell code/settings
copied.

## Landed

`MacRlvaRunSitLocks591` + test vectors (pbxproj ids
346/347), contract-level over the flattened active
restriction keys:

- Gates `canAlwaysRun`/`canTempRun`/`canSitGround`
  (disabled RLVa = all open), `maxSitDistanceMeters`
  bare 1.5 m / numeric minimum.
- Run masking per source: `@alwaysrun=n` still allows
  a sprint, `@temprun=n` still allows Always Run;
  movement + autopilot (>8 m) decisions; reconcile on
  restriction change strips FAST_AT/FAST_LEFT/FAST_UP
  and re-syncs SetAlwaysRun only on a real change
  while connected.
- One sit decision for menu, context menu and session
  request on the same 3D distance: ground sits ignore
  `@sittp`, force-sit bypasses `@sit`/`@sittp` only,
  `@unsit` still gates leaving a seat.
- Audit labels in deterministic order; emergency
  clear / disable always enabled; the 5 Android
  localization keys pinned.

## Defects not copied

- Android `sitOn` fails open when target/avatar
  position is unknown — here unknown/invalid distance
  under an active `@sittp` limit blocks.
- Android ignores negative `@sittp:<dist>` (a lone
  `@sittp:-2=n` is unrestricted) and accepts infinity
  — here malformed/negative/non-finite limits fail
  closed to 0 m.
- Android owner-say clears the Always Run preference
  permanently — here it is preserved but inert while
  locked, so lifting the restriction restores it.
- Android's toggle is disabled outright while locked
  (cannot switch off) — here switching off is always
  allowed, only switching on is rejected.
- Android's action sheet gates on hit distance while
  the core gates on 3D distance — here one distance
  feeds both decisions.

## macOS parameters

Mouse + keyboard, resizable multi-window, menu bar:
restrictions are session-global, every window shows
the same gate state; Movement > Always Run
(checkmark = effective state) and Sit on Ground are
present-but-disabled when locked, never hidden;
object context-menu Sit disabled with the RLVa
reason; rejection notice once in the key window
only, sibling windows update silently; 28 pt pointer
target, keyboard-focusable. Sandbox/entitlements
unchanged — no new entitlement, existing
network.client covers the base circuit.

## Verification / catch-up

swift_balance ([], 0) on both new files via the fixed
vectors.py import; python replica of the vector logic
PASS. No Xcode here — **UNVERIFIED-ON-APPLE**.

- G-591-mac-1: live wiring — base session bridge
  feeds restriction keys into the contract and
  consumes reconcile/sit decisions; Movement menu +
  context menu + audit sheet consume the presentation
  decisions.
- G-591-mac-2: Xcode build + macOS run.
- #540 remainder: still owed — not claimed by this
  cycle.
