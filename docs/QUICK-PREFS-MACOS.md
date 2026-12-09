# Quick Prefs — macOS (mirror cycle 344)

The QuickPrefsDrawer third of Android `a60b1d1c`
("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106), translated to macOS
parameters. Not a copy of the Android drawer and not
a copy of any iOS surface: mouse + keyboard input, a
resizable desktop panel window, menu-bar entry,
keyboard-first Tab order, Return/Escape.

## Android source (verified this cycle, not trusted from the brief)

- `ui/QuickPrefsDrawer.kt`, blob
  `ace465e8c94a054bada1262de3102aaa1a1e738a`
  (16,047 B, 396 lines, read in full) — the drawer.
- `data/Prefs.kt`, blob
  `10a46f9e9f8f4fd48556c54624927d67a1461fd9`
  (keys + clamps).
- `ViewerHost.kt`, blob
  `a545103611e0f825089b4340a1482bfd01ddaf7e`
  (1,891 lines — the `set*` verbs + StateFlows).
- Trunk `core/ViewerSession.kt`, blob
  `f43ea556c8de61372c75d2bcd7fb547f9c09f111`
  (6,023 lines — the session verbs).
- Trunk `core/scene/CameraRig.kt`, blob
  `31f529d42f2216c4e47ae8b30db077cb69d5a7ec`
  (227 lines — rig defaults, reset, mouselook).
- Trunk `core/scene/AvatarComplexity.kt`, blob
  `05bdf731c4611d7df037d141208caab36297a094`
  (`DEFAULT_MAX_COMPLEXITY = 120_000`).
- Trunk `core/scene/Glow.kt`, blob
  `7c0d2c02c84c05bb4d5cb6f7ed84fed8a7d9691b`
  (`GLOW_DEFAULT = true`).
- Trunk `viewer/world/WorldRenderOptimization.kt`,
  blob `4b2f03d21ea675273ce29983c30d0591addfbd35`
  (draw distance 32..512, default 128).
- Mount: `ui/WorldScreen.kt`, blob
  `005e11213901af53a959f0ea54829bea25f1cc4b`
  (2,180 lines) — the drawer is one
  `ActiveWorldTool.QUICK_PREFS` panel inside the world
  view, toggled by the cockpit-bar "Quick" chip
  (`world_quick_prefs_chip`); `onClose` returns the
  tool to `NONE`.

## Section map (drawer → macOS)

| Drawer section | macOS home | Notes |
|---|---|---|
| Presence chips | `MacPresenceSessionAdapter` (cycle 343) | Reused, no new presence code. Chips call `setPresenceStatus`. |
| Movement style + joystick axis chips | `MacMovementControlStore` (cycle 338) | Reused, no new keys. Axis row only for joystick style. |
| Always Run toggle | `MacQuickPrefsSessionAdapter.alwaysRun` | Session-only, no key (Android has none either). Staged send (B344-1). |
| Flight Mode toggle | Disabled row in the window | No live target until the 3D view lands (D344-6). Not faked. |
| Hover Height slider + Reset | `MacQuickPrefsStore` + adapter | Per-account key `avatar_hover_z_<account>` (D344-7). Staged grid sync (B344-2). |
| Camera Presets + Reset | `MacQuickCameraRig` in the adapter | Verbatim numbers (D344-8). Live drive waits on M3. |
| Sky presets | `MacQuickSkyPreset` values in the adapter | Verbatim numbers (D344-9). Apply stages until base verbs land (B344-3). |
| Draw Distance slider | `MacGraphicsQualitySettingsStore` | Drawer range 64..256; pref clamp 32..512, default 128. |
| Max Avatar Complexity slider | Same store (new stored field) | 20,000..350,000, 5,000 step, default 120,000. |
| Glow / Bloom toggle | Same store (new stored field) | Default on. |
| Battery Saver (30 FPS) toggle | Same store (already persisted) | Default off. |

## Numbers (verbatim from the Android source)

- Hover: coerce ±0.50, slider snap <0.015→0, Reset
  enabled while |h| > 0.004, label "%+.2f m",
  persisted per avatar `avatar_hover_z_<UUID>`
  (trunk) → per account on macOS (D344-7).
- Draw distance: drawer slider 64..256 m; pref clamp
  32..512 m, default 128 m. (The `Prefs.kt` KDoc
  says "64..256, default 160" — the constants the
  getters actually use are 32..512/128; this port
  follows the constants, the F116.1 trap.)
- Max complexity: 20,000..350,000, 5,000 step,
  default 120,000 (`Prefs.kt:224-227` coerce);
  format "(n/1000)k ARC".
- Glow: default on (`GLOW_DEFAULT = true`,
  viewer `RenderGlow` default).
- Battery saver: 50–72% render scale + 30 FPS cap,
  default off.
- Camera rig defaults: yaw 0, pitch 0.32, distance
  7.5, fov 60. Reset: ORBIT + 7.5 + 0.32 (yaw
  untouched without an avatar yaw). Toggle
  mouselook: →ORBIT clamps distance ≥4.5, pitch
  −0.45..1.42; →MOUSELOOK clamps pitch −1.2..1.2.
- Camera presets: Rear ORBIT 0.28/6.5; Front ORBIT
  yaw+π 0.14/3.8; Side ORBIT yaw+π/2 0.18/4.6;
  Overhead ORBIT 1.15/12.0; Mouselook = toggle.
  Yaw deltas accumulate (Front twice turns twice).
- Sky presets (base `Env.DEFAULT_SKY` + `Env.DEFAULT_WATER`):
  Midday az 20° el 76° sun (0.95,0.96,1.0) amb
  (0.32,0.34,0.38) horizon (0.45,0.56,0.78)
  density (0.22,0.48,0.84) haze 0.14 stars 0;
  Portrait (CalWL) az 42° el 52° sun
  (0.92,0.91,0.90) amb (0.56,0.56,0.58) horizon
  (0.62,0.72,0.86) density (0.28,0.46,0.72) haze
  0.12 stars 0; Sunset az 265° el 6° sun
  (0.98,0.44,0.24) amb (0.22,0.16,0.22) horizon
  (0.84,0.34,0.28) density (0.22,0.24,0.48) haze
  0.46 stars 120; Midnight az 180° el −28° sun
  (0.08,0.10,0.16) amb (0.08,0.10,0.16) horizon
  (0.06,0.09,0.18) density (0.04,0.07,0.16) haze
  0.20 stars 500; Region = clear (no values).

## Decisions (D344-*)

- D344-1 Mount: panel window `quick-prefs`
  (560×680) + Window-menu entry (no shortcut — the
  343 precedent; ⌃⌘Q is the system Lock Screen
  chord) + "Quick Prefs" button in SessionView's
  panel row (the cockpit "Quick" chip,
  translated). NOT disabled without a session (the
  Upload Asset precedent): the persisted prefs work
  signed out and the live rows show their
  no-session state. The future world view embeds
  `MacQuickPrefsView` (M3) — the view is
  standalone for that.
- D344-2 Movement: driven through
  `MacMovementControlStore` — no new keys.
- D344-3 Graphics: driven through
  `MacGraphicsQualitySettingsStore` — one source of
  truth with the Graphics pane. Glow +
  maxAvatarComplexity became stored fields on
  `MacGraphicsQualitySettings` this cycle (keys
  `glow_on` / `max_avatar_complexity` under the
  store's `linkpoint.graphics.<account>.` prefix,
  trunk names verbatim): the snapshot's preset
  matching used to compare the codec defaults for
  those two fields, never the user's setting.
  Applying a built-in or saved preset now sets
  them too (the D116-3 scope extends to them).
- D344-4 Presence: driven through the cycle-343
  adapter — no new presence code.
- D344-5 Always Run: no persisted key on either
  platform; the adapter holds it per login.
- D344-6 Flight Mode: disabled row with its
  reason. A toggle that pretended to fly would be
  faked behaviour (the CameraFloater Mouselook
  precedent).
- D344-7 Hover key: `avatar_hover_z_<account>`
  (movement D-JOY-7 pattern).
- D344-8 Camera: `MacQuickCameraRig` mirrors
  `CameraRig`'s orbit fields; `MacCameraState` is
  absolute position/rotation, not orbit
  yaw/pitch/distance, so no honest mapping exists
  until the world view supplies an avatar position
  (M3 follow-up).
- D344-9 Sky: the values ARE the preset; no
  `buildPhototoolsSky` port is needed. The adapter
  maps them onto base `Sky`/`Water` when the verbs
  land.
- D344-10 Base gaps B344-1..B344-3 (below): all
  staged honestly; nothing is sent.
- D344-11 Active sky / camera selections are
  in-memory only, like Android's `remember`.
- D344-12 Keyboard: native controls, Tab order
  automatic; Return activates; Escape closes via
  `.onExitCommand` → dismiss.

## Base gaps (base follow-up, not faked)

Base `ViewerSession.kt` (6,147 lines, local
base-seed `c7a163f2`, remote `f251ca87`) has ZERO
hits for any of these; the trunk session has all of
them (`f43ea556…`):

- B344-1 SetAlwaysRun verb: `setAlwaysRun` +
  `Messages.setAlwaysRun` (Low 88, sent when
  connected). Base has no `alwaysRun`, no verb, no
  message builder.
- B344-2 Hover verb: `setLocalHoverHeight(zMeters,
  syncToGrid)` + scene hover + `VisualParams
  .IDX_HOVER` sync. Base has no hover verb and no
  scene hover setter.
- B344-3 Fixed-environment verbs:
  `setFixedEnvironment(sky, water, sourceAssetId)`
  / `clearFixedEnvironment()` (`RegionEnvironment
  .fixed` + `EnvironmentSelection.LOCAL` /
  `.REGION`). Base HAS `Env.DEFAULT_SKY` +
  `Env.DEFAULT_WATER` but no verb to receive them.

## Verification

- Android source re-fetched via `gh.py` (STATUS
  200): tree `ac97d8af` recursive, 761 entries, NOT
  truncated; QuickPrefsDrawer blob `ace465e8…`
  re-verified fresh (16,047 B, 396 lines — matches
  the recorded sha); Prefs / ViewerHost / trunk
  ViewerSession / CameraRig / AvatarComplexity /
  Glow / WorldRenderOptimization blobs fetched by
  full 40-char sha and read or grepped by line.
- Independent Python re-implementation
  (`/tmp/c344-mac-quickprefs-vectors.py`, from the
  Android source) — **76/76 PASS**: hover clamp /
  snap / format, ARC snap / format, draw-distance
  clamp, rig defaults / reset / mouselook clamps,
  all five camera presets (+ Front-twice yaw
  accumulation), all four sky value sets, defaults,
  keys (no `always_run` key invented).
- Brace/paren/bracket balance 0/0/0 on all six
  touched Swift files (independent scanner,
  strings/comments stripped — `vectors.py`
  `swift_balance` was NOT run; it hung on the
  cycle-343 leg and the brief directs the counter
  instead).
- pbxproj referential validation: parens/braces/
  brackets balanced (0/0/0); new IDs `...159` /
  `...15A` / `...15B` present in all four places
  (4 hits each); buildfile defs 250→253, fileRef
  defs 252→255 (+3 each — the pre-existing `...12E`
  collision still accounts for the fileRef defs
  exceeding unique ids by one, as in cycle 343;
  left untouched per the brief).
- Base read-only check: local base-seed at `c7a163f`
  (its `ViewerSession.kt` ≠ remote); remote base
  main was `f251ca87` at the last heads read — the
  base gaps above (B344-1..B344-3) are stated
  against the local read, same as cycle 343.
- No Xcode compile — Apple proof pending (no Xcode
  on this VM). No Swift test file (no test target
  exists — established precedent).

## Pending / not claimed

- First Xcode build: `ViewerSession.state` export
  + `ConnectionState.connected` spelling (the
  presence adapter's checklist — reused here only
  as a stored session, no new export shape is
  guessed); the new WindowGroup id `quick-prefs`;
  the SessionView button (no new param — it uses
  the existing `openWindow` environment).
- Live Always Run / hover-grid-sync / sky apply:
  staged until B344-1..B344-3 land in base.
- Live camera drive: the rig request is stored and
  shown; `rig → MacCameraState` waits on the 3D
  world view (M3) + an avatar position.
- Flight Mode toggle: disabled until M3.
- The session-cycle attach call site (`attach
  (session:)`) is specified, not faked — no live
  session exists in this shell yet, for ANY adapter.
- The pre-existing `...12E` pbxproj id collision —
  coordinator's call, not fixed here.
