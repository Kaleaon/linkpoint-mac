# World HUD accessibility + input focus — macOS parity spec (mirror cycle 78)

## Target

Linkpoint-Android remote main `8c719052`
(full `8c719052f149677711630e220100df564eb7bd59`,
2026-12-02T22:05:34Z = 16:05:34 CST; parents `3b4b525a` +
`06b3d3e9`, tree `7fb6c65f9733f61c5c3a12bb5ad592c03d9c6102` —
"fix(a11y,input): add accessible WorldSurfaceView,
single-pointer HUD/world controls, and viewport-scoped key
handling", Merge PR #17). Branch commit
`06b3d3e9032bb99af829a000a48a6d91159e1581`.

All seven merge blobs re-fetched from the committed remote
and SHA-verified by recomputation (see R2 in the vectors):
`WorldInput.kt` `1d19549a7ec5ef554c65e7877b96d4a39728cbba`
(30,508 bytes), `ControlsSettingsScreen.kt`
`94ebc2f4ec3e46bbee3996590eaf4f6ee4d9d186` (30,515),
`WorldScreen.kt` `e1eb176c1928fe1116aa53013aeb97b0eb7dd3f6`
(52,364), `HudRenderer.kt`
`447d8905a3d5ed03d70762fbe972ca5dd087fd9d` (18,266),
`WorldRenderer.kt`
`a1ccf7cdae361120202948fb9d0204e2cb7bcc67` (107,770),
`WorldSurfaceView.kt`
`b5bdfc4dc6c3a5fd70594f0fcc607ffe40c5fa47` (16,653, NEW),
`WorldInputTest.kt`
`60db5de9d324038c4b34941d3a4f50468ff1a05e` (9,823).
Nothing was read at remote head `2a87598e` (PR #10
duplicate-names breakage — see F78.2).

Remote heads at leg start (~16:30 CST Dec 2, 2026):
base `f251ca87` (U-67 still in flight, NOT landed),
Android `8c719052` (the target; live head has since moved
to `2a87598e` — see F78.2), pc `cfbe72b3`,
Apple `0e5a297a`, mac `3f27c4e3` (cycle-77 follow-up —
LANDED, local HEAD `60af9d6`, tree `95d4b6fc` == remote
tree), linux `e8d25eaf`.

Lock: shared Apple STATE.md session 472 carries a
completion line (~16:20 CST) — the lock did not apply.
Per the brief, this leg does NOT edit the shared STATE.md
(the iOS subagent owns it this cycle); the cycle record
lives in `docs/MIRROR-CYCLE-78.md` in mac-seed. Disk: 53 GB
free at leg start (BELOW the 55 GB floor; source-only, no
downloads; already reported once — do not re-report).

## Scope guard (enforced)

PR #17's diff is 7 files (the brief's 4-file list was
incomplete — see F78.1). Mirrored ONLY the
accessibility + input-focus surface, in macOS parameters:

- The accessible world surface (model + `NSView` +
  virtual-node builders), the viewport-scoped key router
  + focus controller + pointer split, and the Controls
  settings pane — the four brief items.
- The portable numbers (500 ms / 24 pt tap, 350 ms nudge,
  0.28 rad turn step, 1.4 m zoom step, HUD scale [0.4, 1.9])
  as pinned constants, not as live behaviour — the
  world view that would consume them does not exist yet.

NOT mirrored this cycle (inventoried, with the reason):
- `WorldScreen.kt`'s on-screen controls (D-pad, zoom ±,
  fly Up/Down, HUD scale ±/reset buttons), the 360° scrim,
  and the capture-status live region — world-view UI, no
  world view exists on macOS to host them. They are
  specified as requirements for the world-view chunk
  (O78.1), not landed as code.
- `nudgeHudOffset()` (WorldRenderer.kt:321) — dead code in
  PR #17, no caller (spec trap T10). Not mirrored as a
  feature; the drag path + reset button are the pan.
- `ControlsSettingsScreen.kt`'s rebind capture dialog
  (Bind-Esc / Bind-Tab buttons, conflict Overwrite/Cancel)
  — the rebind UI lives in the Accessibility pane's remap
  editor (`AccessibilityRemap.swift`), not in the Controls
  pane. The Bind-Esc affordance + Tab-refusal are open
  items for that editor (O78.2, O78.5).
- `WorldInputTest.kt`'s four tests as Swift tests —
  mac-seed has no Swift test target; the contract is
  pinned by the Python mirrors in the vectors file (R1),
  in the established pattern.
- `strings.xml` additions (macOS strings live in
  `Localizable.xcstrings`); PR #5, PR #7 — later cycles'
  targets, per the pick rule.

## Android surface table (file:line pins at merge `8c719052`)

| Piece | Android source | What it does |
|---|---|---|
| Accessible view | `WorldSurfaceView.kt:46-140` (NEW, 378 lines) | Focusable `SurfaceView`, contentDescription "3D World Viewport", `ExploreByTouchHelper`-equivalent delegate, `performClick` tap routing, focus callbacks |
| Virtual node | `WorldSurfaceView.kt:22-44` | `VirtualWorldNode`: virtualId, bounds, label, roleDescription, isHudPrim, localId, centre, hitPriority |
| Virtual ids | `WorldSurfaceView.kt:372-376` | HUD `0x10000000 \| (localId & 0x0FFFFFFF)`; scene `0x20000000 \| (localId & 0x0FFFFFFF)` |
| Node cache | `WorldSurfaceView.kt:370` (`NODE_CACHE_TTL_MS = 750`), `193-208` | Rebuild at most ~1.3 Hz; `invalidateVirtualNodes()` clears + fires content-changed |
| Hit priority | `WorldSurfaceView.kt:227-237` | HUD prim first, then hitPriority, then smaller rect |
| Hover | `WorldSurfaceView.kt:214-225` | Hover enter/exit tracks the top-priority node, TalkBack only |
| Focus | `WorldSurfaceView.kt:116-123` | `onFocusChanged` → host-focus clear + `onViewportFocusChanged` |
| Key gates | `WorldInput.kt:491-586` (`handleKeyEvent`) | Capture → worldActive/textInput/overlay → viewportFocused (keyboard only) → enabled |
| `viewportFocused` | `WorldInput.kt:369-382` | Default true; losing it clears held axes |
| `overlayOpen` | `WorldInput.kt:384-395` | Default false; opening it clears held axes |
| Capture exemptions | `WorldInput.kt:503-532`, `667-672` | Esc/Back cancel (listener required), Tab passes, Return/Space activate a focused dialog button |
| Shift+Tab | `WorldInput.kt:555-556` | Always passes through, even when bare Tab is bound |
| Quick menu default | `WorldInput.kt:237` | `OPEN_QUICK_MENU`: Tab → Ctrl+F |
| Gamepad motion gate | `WorldInput.kt:449` | Blocked by `!worldActive`, overlay open, gamepad disabled — NOT by viewport focus |
| Input defaults | `WorldInput.kt:135-141` | Deadzone 0.15, sensitivity 1.0×, turn speed 2.1 rad/s, invert off/off, keyboard/gamepad on |
| Input serialize | `WorldInput.kt:185-200` | key=value: deadzone/sensitivity/turnSpeed/invertY/invertX/kb/pad |
| HUD nodes | `HudRenderer.kt:154-258` (`virtualNodes`) | 8-corner projection, label rule, 36 px min target, row sort |
| HUD activation | `HudRenderer.kt:260-308` (`activateVirtualPrim`) | Ray-pick at centre, fallback face 0 / UV (0.5, 0.5) — never a silent no-op |
| HUD tap | `HudRenderer.kt:131-148` (`onTap`) | Returns Boolean; false when no prim hit |
| Scene selection | `WorldRenderer.kt:805-863` (`selectInteractiveTargets`) | ≤20 nodes, ≤64 m, ≤1 Hz, avatars + scripted/named/hover-text first, fallback fill |
| Scene projection | `WorldRenderer.kt:865-964` (`buildVirtualAccessibilityNodes`) | Camera-basis projection, 48 px min target, centre within ±1.15 NDC |
| Scene activation | `WorldRenderer.kt:966-…` (`handleVirtualNodeClick`) | Ray-pick at centre, fallback synthetic `PickHit` — the sheet always opens |
| HUD geometry | `WorldRenderer.kt:2035-2038`, `315-332` | Scale [0.4, 1.9], pan ±1.5, step 0.15, reset 1/0/0; `adjustHudScale` / `resetHudLayout` |
| Tap rule | `WorldRenderer.kt:1924-1974` (`Touch`) | Down records; drag past 24 px slop orbits/pans; up within 500 ms taps (TalkBack waives duration) |
| Camera near | `WorldRenderer.kt:2042` | `CAMERA_NEAR = 0.1` |
| Focus wiring | `WorldScreen.kt:197-211` | `anyOverlayOpen` → `overlayOpen`; `viewportHoldsFocus = !composeHudFocused && surfaceHasViewFocus` |
| Focus entry | `WorldScreen.kt:509-520` | Surface tap clears Compose focus; window-focus-to-nothing counts as viewport focus |
| Step constants | `WorldScreen.kt` (file end) | `STEP_NUDGE_MS = 350`, `STEP_TURN_RAD = 0.28`, `CAMERA_ZOOM_STEP_METERS = 1.4`, `HUD_SCALE_STEP = 0.15` |
| Live region | `WorldScreen.kt:604` | Capture-status banner `liveRegion = Polite`; 360° scrim (WCAG 2.3.1) |
| Settings toggles | `ControlsSettingsScreen.kt:171-221` | Row-level `toggleable(role = Switch)` + spoken On/Off; inner Switch inert |
| Settings sliders | `ControlsSettingsScreen.kt:250-306` | Label hidden; slider carries name + value |
| Binding rows | `ControlsSettingsScreen.kt` (`BindingRow`) | "Action, Slot: binding" + "Rebind …" action labels |
| Capture dialog | `ControlsSettingsScreen.kt:412-447` | Bind-Esc / Bind-Tab buttons; conflict Overwrite/Cancel only |
| Key-scope tests | `WorldInputTest.kt:89-204` | Focus/overlay passthrough; focus-loss clears axes; capture exemptions; id distinctness |

Cross-check source: the Android leg's parity spec
(`mirror78-android-spec.md`, S1–S18 / V1–V18 / T1–T13)
in the new-version goal's `hidden_files/` — this spec
uses its rule numbers throughout.

## What landed

### 1. Model + surface — `Linkpoint/MacWorldAccessibility.swift` (new)

Trunk `WorldSurfaceView.kt` + `HudRenderer.kt`
virtual-nodes + `WorldRenderer.kt` scene projection, in
macOS parameters (decisions D-WA-*):

- `MacVirtualWorldNode` (virtualId, AppKit-coordinate
  frame, label, roleDescription, isHudPrim, localId,
  centre, hitPriority) — the trunk's `VirtualWorldNode`
  with the coordinate flip pinned (D-WA-2).
- `MacWorldVirtualId` — collision-free mapping (D-WA-6,
  trap T2): HUD `2^60 | localId`, scene `2^61 | localId`,
  full id kept, both positive. The trunk's 28-bit mask is
  NOT copied.
- `macCompareWorldNodeHitPriority` — the trunk's rule
  (D-WA-7): HUD first, higher priority, smaller rect.
- `MacWorldNodeCache` — 750 ms TTL (D-WA-4).
- `macHudNodeLabel` + `macFirstHoverLine` — the trunk's
  label rule (S3): `name: hover` / whichever / "<root>
  Button", suffix `(HUD, Link N)` / `(Link 1)` / `(HUD)`;
  hover text = first non-empty line, ≤64 chars.
- `MacWorldHudNodeBuilder.hudNodes` — projects HUD prims
  through the shell's own `HudPlacement.fit` +
  `toScreen` (D-WA-8), 48 pt single floor (D-WA-5, trap
  T1 — the trunk's 36 px HUD floor is NOT copied),
  off-screen prims dropped, VoiceOver row sort.
- `MacWorldSceneNodeBuilder.selectInteractiveTargets` +
  `sceneNodes` — ≤20 / ≤64 m / avatar half-extents /
  48 pt floor / centre ±1.15 NDC / near plane 0.1 (S4,
  S5); `MacWorldCameraPose` (eye/center/up/fov).
- `MacHudLayoutLimits` — scale [0.4, 1.9], step 0.15,
  pan ±1.5 (S18). `nudgeHudOffset` deliberately absent
  (trap T10 — dead code in PR #17).
- `MacWorldSurfaceView: NSView` — ONE accessible element
  (role `.group`, label "3D World Viewport") with
  `NSAccessibilityElement` button children (D-WA-1,
  spec T12's macOS form); first-responder gain/loss →
  `onViewportFocusChanged`; window key/resign →
  `onWindowFocusStateChanged`; mouse-down →
  `onViewportMouseDown`; tap = mouse-up within 500 ms
  and 24 pt Manhattan travel (S10 — no TalkBack duration
  waiver on macOS, trap T6); drag past the slop reports
  deltas via `onWorldDragDelta`; VoiceOver activation of
  the host taps the viewport centre (the trunk's
  `performClick` centre tap); `invalidateVirtualNodes()`
  clears the cache + posts layout-changed — on ANY HUD
  transform change including drag-pan (trap T11).

### 2. Focus + pointer split — `Linkpoint/MacWorldInputFocus.swift` (new)

Trunk `WorldInput.kt` `handleKeyEvent` + `WorldScreen.kt`
focus wiring + `WorldRenderer.kt` `Touch`, in macOS
parameters (decisions D-WF-*):

- `macWorldKeyDecision` — the pure decision tree (S12):
  capture first (modifier-only passes; Escape cancels
  only with a cancel listener; Tab passes; Return/Space
  activate a focused dialog button); then Command chords
  pass (menu-bar shortcuts stay global, D-WF-2); then
  Tab passes ALWAYS (D-WF-3, trap T13 — the trunk lets a
  user bind bare Tab; macOS never consumes it); then the
  gates (world active, no text field, no overlay, viewport
  focused, keyboard enabled — spec V17).
- `MacWorldInputFocusController` — the four gates +
  `keyboardEnabled` as `@Published`-adjacent state;
  setters clear held keys on the losing edge (D-WF-4);
  `viewportFocused` defaults FALSE (trap T7 — the trunk
  defaults true); capture listener / cancel listener /
  dialog-button-focused flag; `handleKeyDown` /
  `handleKeyUp` via `MacKeyName`; `handleEscape`
  (cancel capture → release pointer capture → pass
  through); `pointerCapture` record.
- `MacPointerSplit` + `MacPointerCapture` — decided once
  at mouse-down (D-WF-6): HUD rect owns, else world owns
  and captures; released on mouse-up / Escape / window
  resigning key. Click-through never happens.
- `MacWorldStepInput` — the portable step numbers
  (S11): nudge 350 ms, turn step 0.28 rad, zoom step
  1.4 m.
- Gamepad is NOT viewport-gated (D-WF-7, trap T8): the
  router is keyboard-only by design; the gamepad path
  lives in `MacGameControlSessionAdapter`.

### 3. Controls settings — `Linkpoint/MacWorldInputSettings.swift` (new)

Trunk `InputConfig` + `ControlsSettingsScreen.kt`, in
macOS parameters (decisions D-WC-*):

- `MacWorldInputSettings` — the trunk's fields with the
  trunk's defaults/ranges (D-WC-1): deadzone 0.15
  (0.04–0.40), sensitivity 1.0× (0.25–2.5), turn speed
  2.1 rad/s (0.8–4.0), invert X/Y off, keyboard/gamepad
  on; plus `pointerCaptureOnWorldDrag` /
  `escapeReleasesPointerCapture` (D-WC-3, both on).
  `serialize()` / `parse()` — shell-owned key=value
  text, tolerant (D-WC-4), trunk key mapping pinned.
- `MacWorldInputSettingsStore` — per-account file
  `WorldInput/<account>/world-input-settings.txt`
  (D56.5 pattern), account follows the login.
- `MacWorldInputSettingsView` — the Settings CONTROLS
  pane (S16): row-level switches with spoken On/Off,
  sliders with name + value and hidden decorative labels,
  every control ≥48 pt (trap T1's single floor), Reset to
  viewer defaults, honest footer (remap lives in the
  Accessibility pane; strafe is keyboard/controller only
  — trap T3; Tab is never a world key — trap T13).

### 4. Wiring

`LinkpointApp.swift`: `@StateObject worldInputStore`,
account follows the login, Settings CONTROLS tab after
Game Controller (the pane's `onChange` is the session
cycle's push seam — intentionally empty until the world
view lands, the LOD pattern).
`project.pbxproj`: ids `...F0` (MacWorldAccessibility),
`...F1` (MacWorldInputFocus), `...F2`
(MacWorldInputSettings) — build files, file refs, group
children, Sources phase. Live max before the leg: `...EF`.
Tree: 148 → 151 Swift files.

## Findings

- F78.1 brief correction: PR #17 touches SEVEN files,
  not four. The brief's list omits `WorldRenderer.kt`
  (+279/−10 — touch routing, scene-node projection,
  `buildVirtualAccessibilityNodes`,
  `handleVirtualNodeClick`), `WorldSurfaceView.kt` (NEW
  +378 — the accessible view itself), and
  `WorldInputTest.kt` (+118 — the key-scope contract).
  The Android leg's spec confirms the same correction
  independently (its §1). All seven blobs were fetched
  at the merge and SHA-verified; the three extra files
  are load-bearing for this mirror.
- F78.2 trunk head `2a87598e` does not compile (PR #10
  duplicate `names`/`requestedNames`,
  ViewerSession.kt:596-599) — all trunk reads at
  `8c719052` only, never at remote head.
- F78.3 T1 divergence (deliberate): one 48 pt floor for
  HUD and scene nodes, not the trunk's 36 px HUD / 48 px
  scene split. macOS uses points throughout, so the
  floor is a real accessibility floor on every display.
- F78.4 T2 divergence (deliberate): collision-free
  virtual ids (full localId, `2^60`/`2^61` spaces), not
  the trunk's 28-bit mask.
- F78.5 T7 divergence (deliberate): `viewportFocused`
  defaults FALSE on macOS — unfocused until the viewport
  affirmatively gains first responder. The trunk
  defaults true.
- F78.6 T13 divergence (deliberate): bare Tab is never
  consumed as a world key on macOS, in any mode. The
  trunk lets a user bind Tab (only the default moved to
  Ctrl+F) and relies on Shift+Tab as the escape hatch.
- F78.7 T3 gap (recorded, not hidden): the trunk's D-pad
  offers turn where the old pad offered strafe, and
  `strafe = hwStrafe` only — touch-only users cannot
  strafe. On macOS strafe is keyboard/gamepad-only
  (WASD + QE in the remap table); no on-screen strafe
  control exists. The Controls pane footer names the
  gap; the D-pad is never presented as a full
  replacement (O78.3).
- F78.8 T4 requirement: while a HUD is displayed, surface
  gestures address the HUD and the world is unreachable
  (S9) — the world-view chunk MUST keep a visible
  HUD-hide affordance (HUD chip / "None" menu item).
  This view never hides the HUD itself (O78.7).
- F78.9 T5: `performClick()` always returns true on
  Android — the tap-handled signal is `onSurfaceTap`'s
  Boolean, not the press's. The macOS surface returns
  the handler's Bool from `accessibilityPerformPress`
  and reports nothing itself.
- F78.10 T6: macOS has no touch-exploration mode, so the
  TalkBack 500 ms duration waiver has no macOS form.
  The tap rule is travel ≤24 pt AND duration <500 ms,
  always; the slop test is never waived.
- F78.11 T10: `nudgeHudOffset()` is dead code in PR #17
  (no caller) — NOT mirrored as a feature. HUD pan is
  drag-only (+ reset button) on both platforms.
- F78.12 T11: the trunk invalidates virtual nodes on
  HUD select/scale/reset only, leaving TalkBack bounds
  stale across a drag-pan. macOS invalidates on ANY HUD
  transform change, including drag-pan.
- F78.13 S15: the quick-menu default is Ctrl+F on
  Android; the macOS remap table has no quick-menu
  action yet (O-A11Y-11 — remaining defaults unpinned),
  so there is no macOS quick-menu binding to default.
  Escape is the in-world camera reset by default and
  must remain rebindable — the Bind-Esc affordance
  belongs to the remap editor (O78.2).
- F78.14 S17: the capture-status live region + 360°
  scrim are world-view UI. Specified here as a
  requirement (polite announcement; opaque scrim over
  the 6 rapid camera flips, WCAG 2.3.1); not landed —
  no world view exists to host them (O78.1).
- F78.15 disk 53 GB, below the 55 GB floor (already
  reported once — do not re-report).
- F78.16 the gamepad capture path has no Esc/Back cancel
  on Android (trap T9) — only the dialog Cancel button.
  The macOS remap editor's capture prompt must offer an
  explicit on-screen Cancel for controller-only users
  (O78.6).

## Base follow-up F78-B1 (recorded, NOT claimed)

No base work for this target. The trunk's
`WorldInputController` is app-side (Android), not
linkpoint-base — there is no `WorldInput` core half to
claim, and U-67 is still in flight (base-seed is
read-only this cycle). When the renderer chunk lands,
it consumes base surfaces that already exist:
`session.scene` + `session.knownName` (HUD/scene node
labels) and `session.touchObject` (HUD prim activation)
— no new base API is needed for the a11y half. If the
renderer chunk finds a missing base seam (e.g. no
per-face pick entry point for the synthetic-pick
fallback, S6), that is its follow-up, not this leg's.

## Still open

- O78.1 world view (Filament) + wire
  `MacWorldSurfaceView` + the focus controller + the
  D-pad / zoom / fly / HUD-scale buttons + the 360°
  scrim + the polite live region (S8, S11, S17).
- O78.2 remap editor: Bind-Esc affordance + quick-menu
  action with Ctrl+F default (S15, F78.13).
- O78.3 strafe control or confirmed gap (T3, F78.7).
- O78.4 first Xcode build: T-WA-1 (VoiceOver exposes
  the `.group` host + `.button` children; `.press`
  reaches `accessibilityPerformPress`) and T-WA-2
  (layout-changed re-reads the children).
- O78.5 remap editor: refuse Tab as a binding (T13 —
  the router already guarantees it at runtime).
- O78.6 remap editor: explicit on-screen Cancel in the
  capture prompt for controller-only users (T9, F78.16).
- O78.7 HUD-hide affordance in the world view (T4,
  F78.8).
- O78.8 first live leg: VoiceOver walkthrough on a real
  Mac with a HUD worn in-world, Joe-gated.
- First Xcode build, Simulator/device login, renderer
  remainder (Filament world view replacing
  ConnectedView); O-SD-1/O-SD-2; O-MS-1/O-MS-2; Vercel
  ingest function deploy (bug-reporting delivery);
  base-seed refresh (voice-gate `5569886f`) owed to the
  main session.
- U-67 IN PROGRESS; U-68 claim once U-67 lands; F383.2
  base half; iOS U-51 + cycle-51–64 + cycle-67 + cycle-69
  staged pieces landing in order; cycle-77 close
  (coordinator's — iOS leg interrupted/unpushed).
- Disk: 53 GB free at close (BELOW the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Gate note for the 20-min loop

Remote mac head is now (see `docs/MIRROR-CYCLE-78.md`
for the landed shas — this spec rides in the code
commit). Remote Android head `2a87598e` (the cycle-78
target `8c719052` is its ancestor — trunk moved past it,
and the head does not compile, see F78.2); remote base
head `f251ca87` (U-67 still IN PROGRESS, NOT landed).
Re-read remote heads before any push, per the push-race
rule. The working mac tree is
`~/workspace/linkpoint-repos-work/mac-seed` (151 Swift
files, pbxproj live max `...F2`, next claim block from
`...F3`).
