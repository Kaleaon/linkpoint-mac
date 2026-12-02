# Mirror cycle 45 — macOS leg: E-5 glow / bloom

## What landed

E-5 glow/bloom, translated to macOS parameters (spec in
`docs/GLOW-BLOOM-MACOS.md`, §§1–10):

- `Linkpoint/Glow.swift` (new) — pure model, Foundation +
  simd only: `MacGlowSettings` (the twelve `RenderGlow*`
  viewer defaults, field for field with Android
  `GlowSettings`), `MacGlowBloomOptions` (enabled / strength /
  resolution / levels / threshold / blendAdditive), and the
  pure resolvers — `macGlowBufferResolution` (512-clamped),
  `macGlowBlurPassCount` (iterations × 2), `macGlowBlurDelta`
  (halved when pow < 9), `macGlowExtractLuminance` /
  `macGlowExtractWarmth` / `macGlowExtractAlpha`
  (`glowExtractF.glsl:48-49/:61`), `macResolveGlowBloom`
  (→ strength 0.325, resolution 512, levels 4, threshold
  true, ADD). `SIMD3<Float>` is the Swift shape for the two
  weight vectors; the struct is `Codable` as `[x, y, z]`
  arrays for the store.
- `Linkpoint/GlowSessionAdapter.swift` (new) — the
  per-session adapter: `glowOn` (the `RenderGlow`
  equivalent, fed by the session cycle — Android
  `ViewerHost.glowOn`) + `settings` (from the Settings
  store via the session cycle, the LOD `lodFactor`
  pattern) + `appliedOptions`; `syncGlow()` returns the
  resolved options ONLY when they differ from the last
  applied set (nil = nothing to apply this cadence), the
  Android `WorldRenderer.syncGlow` shape; post-processing
  on iff glow is on, LINEAR tone mapping while it is on;
  `reset()` forgets the applied state on logout. FIRST
  XCODE BUILD banner in the header (module name,
  macosArm64/macosX64 frameworks into `Frameworks/`,
  `View`/`BloomOptions`/tone-mapping export spellings vs
  `LinkpointBase-Swift.h`, the `uGlow` additive).
- `Linkpoint/GlowSettings.swift` (new) — the store +
  Settings pane: `MacGlowSettingsStore` (per-machine
  UserDefaults, key `linkpoint.glowSettings`,
  whole-settings JSON, fail-safe decode to the viewer
  defaults — the LOD precedent); `GlowSettingsView` (the
  fourteenth Settings tab, "Glow": enabled toggle,
  strength slider 0–1, iterations stepper 1–6 with the
  resolved levels in the label, resolution stepper
  2^7–2^10 with the resolved buffer size; minimum
  luminance 9999 inert, width 1.3 with no knob, noise
  dropped, HDR off, extract weights — all disabled rows
  with honest captions; Reset to viewer defaults).
  Keyboard-first (Tab order, arrow keys, Return commits,
  Escape closes the Settings window — standard macOS
  behaviour); the animesh pane is the pattern.
- Wiring: `LinkpointApp.swift` (app-level
  `glowSettingsStore` + the Glow tab; the `onChange`
  body is intentionally empty until the session cycle
  wires the adapter — the shadowDetail precedent),
  pbxproj (3 new files in Sources + group, ids …86/87/88),
  README (cycle-45 status paragraph).
- `docs/GLOW-BLOOM-MACOS.md` (new) — the parity spec
  (§§1–10: the twelve defaults, D-GLOW-1–12, the
  resolvers, the honest mismatch M-GLOW-1, the adapter,
  the pane, O-GLOW-1–6).

## Verification (actually run)

- Vectors `cycle45-macos-glow-vectors.py` **109/109**
  (script at
  `~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/`):
  T1 the twelve defaults; T2 the resolver formulas;
  T3 the resolver numerics (buffer 512/128/512/1, passes
  4, delta 1.3/512 at pow 9 and pow 8, 1.3/1024 at pow 10,
  extract luminance/warmth 0 at the defaults, extract
  alpha = image alpha at the defaults, resolved options
  at the defaults and at the clamp edges); T4 the
  adapter gate (first sync applies, unchanged sync
  returns nil, flag/settings change re-applies, reset
  forgets); T5 the traps (no custom chain, no
  threshold=false, no width knob, no minLuminance edit
  path, no noise/HDR toggles); T6 the store + pane
  surface; T7 the app wiring; T8 the pbxproj (ids
  resolve, Sources == disk, 84 Swift files); T9 the
  Swift balance with the PROPER scanner (strings /
  interpolation / comments + `#if`/`#endif` handled —
  the first run's scanner miscounted nested parens
  inside `\()` interpolation, e.g. `\(f(1, 2))`, and the
  Sources-vs-disk check double-counted the build-file
  section; both were harness bugs, fixed in the script,
  re-run ALL PASS); T10 the README entry; T11 the
  OpenSim leg (grid answering HTTP 404).
- No Xcode compile here — Apple proof pending
  (O-GLOW-1). No live session leg (the shell has no live
  `ViewerSession` yet — the adapter feeds are seams).
- Authority check: design §6 is the authority; the
  Android reference (`Glow.kt`) was READ ONLY — the
  Android tree is dirty with the loop's unverified
  session-256 work, so no Android file was touched and no
  Android test result is cited. No divergence found
  between design §6 and `Glow.kt` on the twelve defaults
  or the resolver shapes.

## Lock / push notes

- Shared Apple STATE.md: session 404 COMPLETE ~19:50 CST
  was the latest entry at leg start; the brief's Apple
  loop session 406 (started 20:10 CST) is IN FLIGHT
  landing the staged cycle-44 iOS U-79 piece into the
  APPLE tree — it does not touch mac-seed. No macOS loop
  session in flight at start (mac-seed clean except the
  pre-existing untracked MIRROR-CYCLE-38/40/41 docs,
  left untouched). The shared STATE.md was NOT edited by
  this leg (per the brief — avoids an append race with
  the iOS leg); this record is the cycle's macOS account.
- Base-seed untouched (U-67 in flight there; flag-blocked
  — no WORK-QUEUE claim made). The standing base
  follow-up (public core clock accessor,
  `animationNow()` private, `ViewerSession.kt:2861`) is
  carried in the spec §10, NOT landed.
- Disk 52 GB at start and end (BELOW the 55 GB floor;
  source-only, no downloads). Apple-side
  UNVERIFIED-ON-APPLE (no Xcode here — O-GLOW-1/2/3 are
  first-Xcode-build pins). Timeline entry logged on
  goal_a00b6e7ea298; run note in `~/memory/2026-12-01.md`.

## Next macOS chunk

The session cycle's feed wiring (`glowOn` from the live
`ViewerSession`'s settings + the store push into the
adapter's `settings` once a session exists), then the
world view's Filament Metal bloom application
(O-GLOW-2/3) when the world view lands.
