# Mirror cycle 611 — macOS leg

Target: live-wiring slice — wire the cycle-609
world-tools contract (Apple PR #167) and cycle-608
daily-driver localization contract (Apple PR #187)
into real SwiftUI entry points. Both were policy only,
referenced by no entry point (gaps G-609-mac-1 /
G-608-mac-1). Remote head at start `7146c8a1`
(cycle 610).

## Landed (macOS parameters)

- `Linkpoint/MacLiveWiring611.swift` —
  `MacWorldTools611Adapter` (app-level ObservableObject:
  account follows login, new login = new session
  generation with caps dropped, logout = generation 0
  where no probe is accepted; `applyProbe` seam ignores
  stale generations via 609 `probeAccepted`;
  `panelState` / `menuEnabled` / `destructiveAllowed`
  delegate to the 609 contract), `MacLocalization611`
  (menu surface = 608 `appShellAndMenuBar`, auxiliary
  window-kind locale routing via 608 `effectiveLocale`,
  21 referenced catalog keys), and
  `MacWorldTools611View` (auxiliary window, one row per
  capability with honest pending/read-only/ready state,
  key-window tracking via `controlActiveState`).
- `Linkpoint/MacLiveWiring611TestVectors.swift` —
  golden checks: signed-out/gen-0 probe refusal, login
  generation, stale probe ignored, key-window-only menu
  gate, destructive confirm gate, relogin/logout,
  locale routing, key registry.
- `Linkpoint/LinkpointApp.swift` — adapter as
  `@StateObject`, account follows login in the existing
  `onChange`, `WindowGroup(id: "world-tools")`
  auxiliary resizable window (account locale resolved
  via `MacLanguageResolver`, nil pre-auth), and a
  menu-bar `CommandMenu("macos.world_tools.menu")`
  (dotted catalog key) with Open + present-but-disabled
  destructive verbs gated by `menuEnabled`.
- `Linkpoint/Localizable.xcstrings` — 21
  `macos.world_tools.*` keys with en/fr/ja values,
  placeholder parity (`{capability}`, `{locale}`).
- pbxproj registration (ids 386/387), additions only.

macOS parameters, distinct from iOS — translation,
never a copy: mouse + keyboard, menu bar, multi-window
resizable desktop, macOS sandbox. Tools live in an
auxiliary window beside the world window; only while
it is key does its snapshot drive the app-global menu
bar, whose absent-capability items are
present-but-disabled. All copy goes through
`macLocalizedString` dotted keys; the auxiliary window
keeps its own locale context, the menu bar follows the
key window, pre-auth uses the system locale.

Honest state: no base capability probe is attached
yet, so the adapter holds no capabilities, the window
reads pending / not-connected, and every menu verb
stays disabled. No capability, probe result, or
protocol verb is invented; the session cycle attaches
the real probe through `applyProbe`.

## Verification

UNVERIFIED-ON-APPLE: no Xcode on this VM. Swift
balance via fixed Apple `vectors.py` import
(`swift_balance` ([],0) wiring + vectors + app),
Python replica of the adapter logic, catalog parity
check (21 keys en/fr/ja, placeholder parity), pusher
asserts every anchor against the remote head text
before patching and the patched catalog parses as
JSON. Disk 42 GB, below the 55 GB floor —
source-only, no downloads.

## Gaps / catch-up

- G-611-mac-1: attach the real base capability probe
  (macosArm64/macosX64 frameworks) through
  `applyProbe` and the destructive-verb sheet flow.
- G-611-mac-2: Xcode compile + vector run.
- G-608-mac-1 narrowed: this entry point is localized;
  the remaining 13-surface call-site rewiring + CI
  guardrail still owed.
