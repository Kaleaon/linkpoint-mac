# Mirror cycle 617 (macOS)

Origin: Linkpoint-Apple `0dd62dbd..646982e5` is one commit, the
s1305 Social test-compile fix (MinimapMarker argument order,
`RadarActionKind` qualification, `ResidentProfile.groupNames`).
Trivial/test-only: no app behaviour for other shells to mirror.
The macOS social/profile surface already landed in cycle 613;
its blacklist snapshot is a single `@Published` adapter property
(`AreaSearchSessionAdapter.blacklistedAssetIds`), so the c616
duplicate-store defect does not exist here.

Fallback chunk (per brief): migrate the next bounded batch of
remaining `ObservableObject` stores (~89) to `@Observable`,
UI-read first. This batch: `LodSettingsStore`, `TextModeSettingsStore`,
`AnimeshSettingsStore`, `MacCacheSettingsStore` (HUD, glow,
diagnostics, animation-override and poser stores were already
migrated in earlier batches) — single-`@Published` settings stores
read by Settings-window panes (menu bar, Cmd-comma; mouse +
keyboard parameters, not iOS touch/safe-area), no
`objectWillChange`, no Combine publishers. Views now hold the
store as a plain property (Observation tracks `store.settings`
reads, including through the existing `Binding` getters);
`LinkpointApp` owns three of them with `@State` instead of
`@StateObject` (animesh store is constructed per account by
its caller and is not app-owned); the cache store's second
reader in `AssetStreamingSessionAdapter.swift` is likewise a
plain property now. Deployment target macOS 14, so
`@Observable` is available.

Defect fixed in passing (c616 class): `TextModeSettingsStore`
`account` was read by `TextModeSettingsView` but was not
`@Published`, so an account switch alone never invalidated the
pane. It is now tracked; the non-UI `directory`/`settingsURL`
are `@ObservationIgnored`. `update(_:)` in all four stores now
equality-suppresses (all four settings types are `Equatable`):
an unchanged value no longer persists or invalidates.

Catch-up: G-617-1 remaining ~85 `ObservableObject` stores
(adapters with `objectWillChange`/Combine use need individual
audits); G-617-2 Xcode build + Settings-pane run on a Mac
(UNVERIFIED-ON-APPLE, no Xcode here).
