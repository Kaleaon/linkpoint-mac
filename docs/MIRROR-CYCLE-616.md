# Mirror cycle 616 (macOS): @Observable follow-through, batch 2

Target: G-615-mac-1 — migrate the next bounded batch of
remaining ObservableObject stores (UI-read stores first).
NOT single-pass completion.

## Batch (6 stores)

HudSettingsStore, MacGlowSettingsStore,
MacAuroraSettingsStore, DiagnosticsSettingsStore,
AnimationOverrideSettingsStore, PoserSettingsStore —
each `@Observable`, `@Published` removed, `import
Observation` added, moved together with all wrapper
sites: LinkpointApp `@StateObject` -> `@State` for the
four app-owned stores (glow, aurora, AO, poser);
Settings panes `@ObservedObject` -> plain `var store`,
except Aurora `@Bindable` (its pane binds
`$store.forcePreview` directly). Diagnostics' owner is
MacDiagnosticsCenter's plain `let settings` (unchanged);
Hud has no app owner (pane only). Neighbouring
unmigrated stores in the same views (diagnostics center,
bug reporter, AO/poser adapters) keep `@ObservedObject`.

## Ignored-but-UI-read audit

Only `defaults` (UserDefaults handle) is
`@ObservationIgnored` in each store — never read by a
view. Tracked: `settings` everywhere, Aurora
`forcePreview`, AO/Poser `account` (kept tracked
deliberately; setAccount reloads settings alongside).
Hud `account` is an immutable `let`. No ignored
property is UI-read, so no stale-pane risk introduced.

## Equality suppression

All six settings types are Equatable; `update()` now
guards `newValue != settings` (Aurora compares the
normalized, force-preview-stripped stored value). An
equal value is already loaded/persisted or is the
default a fresh load produces, so skipping the write
loses no persistence — it only skips spurious
invalidation. Binding-site onChange callbacks unchanged.

## Count (honest method)

c615 audit basis ~96 ObservableObject stores; c615
migrated 1, this batch 6, leaving ~89 remaining. This
is arithmetic on the c615 audit, not a fresh remote
recount (code search rate-limited this cycle; wrapper
sites for the batch verified in the fetched remote
files + local seed grep + code search for 4 of 6 store
names before the limit).

## Verification

swift_balance via vectors.py import on all touched
Swift files; python replica of the policy vectors.
No Xcode in this sandbox — UNVERIFIED-ON-APPLE.
Catch-up: G-616-mac-1 remaining ~89 stores (next
batch), G-616-mac-2 Xcode/Appetize compile.
