# Mirror cycle 619 (macOS)

Origin: Linkpoint-Apple `6b82ead2..4c632414` is one commit,
`4c632414` "Session 1307 (iOS): fix SwiftPM test-compile
layer (WorldTools unpack)" — test-only (closure arity +
`.done` destructure aligned to canonical signatures). No
app behaviour for other shells to mirror; the contract
primary source is the iOS store/wiring tests, already
canonical on iOS.

Fallback chunk (per brief): migrate the next bounded batch
of remaining `ObservableObject` stores (~81 at c618) to
`@Observable`, UI-read first. This batch:
`MacAdaptiveOptimizationSettingsStore`,
`MacWorldInputSettingsStore`, `MacPhotoSettingsStore`,
`MacRecordingConsentStore` — Settings-window pane stores
(menu bar, Cmd-comma; mouse + keyboard, resizable
multi-window parameters, not iOS touch/safe-area), no
`objectWillChange`, no Combine publishers. Code search
confirms each store's only wrapper sites are its own file
+ `LinkpointApp` (docs aside); panes now hold the store as
a plain property, `LinkpointApp` owns all four with
`@State` instead of `@StateObject`. Session adapters in
the same files stay `@ObservedObject` (separate stores).
Deployment target macOS 14, so `@Observable` is available.
Sandbox/entitlements unchanged.

Defect fixed in passing (c616/c618 class): `account` was
not `@Published` in world-input/photo/recording, so an
account switch alone never invalidated a pane reading it.
It is now tracked; non-UI
`defaults`/`directory`/`settingsURL`/`consentURL` are
`@ObservationIgnored`. `update(_:)` now
equality-suppresses (all value types `Equatable`; adaptive
compares after `normalized()`): an unchanged value no
longer persists or invalidates, and an equal recording-
consent update no longer creates the consent file early
(absence already means the default, D-U67-6).

Catch-up: G-619-1 remaining ~77 `ObservableObject` stores
(adapters with `objectWillChange`/Combine/per-tick state
need individual audits; MacroSettingsStore has extra
wrapper sites in MacroConsoleView/Omnifilter/
MacroSessionAdapter/CmdLine); G-619-2 Xcode build +
Settings-pane run on a Mac (UNVERIFIED-ON-APPLE, no Xcode
here).
