# Mirror cycle 618 (macOS)

Origin: Linkpoint-Apple `66a36b7e..5d7076b1` is one commit,
`5d7076b1` "Fix VoiceParityWiringTests ShellSurface member
(reconnectEnabled)" — test-only (member rename in assertions
plus the initial `announceOncePerEpisode` expectation).
No app behaviour for other shells to mirror.

Fallback chunk (per brief): migrate the next bounded batch
of remaining `ObservableObject` stores (~85 at c617) to
`@Observable`, UI-read first. This batch:
`MacMediaPlaybackSettingsStore`, `MacMovementControlStore`,
`MacGameControlSettingsStore`,
`MacVoiceProcessingSettingsStore` — Settings-window pane
stores (menu bar, Cmd-comma; mouse + keyboard parameters,
not iOS touch/safe-area), no `objectWillChange`, no Combine
publishers. Panes/quick-prefs now hold the store as a plain
property; `LinkpointApp` owns all four with `@State` instead
of `@StateObject`. The game-control session adapter stays
`@ObservedObject` (separate store, not this batch).
Deployment target macOS 14, so `@Observable` is available.

Defect fixed in passing (c616 class):
`GameControlSettingsView` reads `store.account` but
`account` was not `@Published`, so an account switch alone
never invalidated the pane header. It is now tracked (as are
movement/voice `account`); non-UI
`defaults`/`directory`/`settingsURL` are
`@ObservationIgnored`. `update(_:)`/`updateStyle`/
`updateMode` now equality-suppress (all value types are
`Equatable`): an unchanged value no longer persists or
invalidates.

Catch-up: G-618-1 remaining ~81 `ObservableObject` stores
(adapters with `objectWillChange`/Combine/per-tick state
need individual audits); G-618-2 Xcode build + Settings-pane
run on a Mac (UNVERIFIED-ON-APPLE, no Xcode here).
