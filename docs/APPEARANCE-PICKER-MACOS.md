# Appearance Picker — live preview + featured combos (macOS)

Mirror cycle 350 (R2 of the §1c remainder). The Android half is
Linkpoint-Android remote main `d7557524`, feature commit
`a60b1d1c` ("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106): the `AppearancePicker.kt` hunks
(+279/−5), blob `5e08c1e3db9d14006bd766f0f0c3ff9b43d85c47`
(955 lines, 42,958 bytes — SHA-verified this cycle: the blob
was fetched via the git-blobs API, base64-decoded to bytes,
and the recomputed `blob <len>\0` SHA-1 matches the tree
entry; `gh.py`'s print path corrupts blob bytes, so it was
not used for the content). Compare `cea65f1a...a60b1d1c`
(46 files) read fresh this cycle; the patch is
`hidden_files/c350/AppearancePicker.kt.patch`.

## §1 — What Android added (line pins at `d7557524`)

- `LiveDesignPreviewCard` (`AppearancePicker.kt:272–353`):
  a `Surface` (medium shape, `surfaceContainer`, border =
  `activeLayout.borderWidth` coerced to ≥ 1dp in primary at
  0.65 alpha, testTag `appearance_live_preview_card`) holding
  a 72×48 `LayoutWireframePreview` (selected) + a column:
  title = `formatTitle("[ layout · palette ]")` under
  Pip-Boy else `formatTitle("layout · palette")`, labelLarge
  bold, primary, 1 line ellipsis; subtitle =
  `activeLayout.subtitle`, labelSmall, onSurfaceVariant,
  2 lines ellipsis; badge row (6dp spacing): the palette
  family's label badge (accent secondary), then under
  Pip-Boy "CRT ON" (accent `lp.ok`) / "CRT OFF" (accent
  onSurfaceVariant), else "Daylight" (light palettes) /
  "Dark" (accent `lp.info`). When Pip-Boy is active and CRT
  effects are on, `CrtScanlineOverlay(enabled = true)` covers
  the card (`matchParentSize`).
- `FeaturedDesignCombosStrip` (`:355–423`): "Featured Design
  Combos" title + a horizontally scrolling row over
  `LayoutPacks.FEATURED_COMBOS`. Each chip: the combo
  palette's bg / pri / sec swatches (10dp, extraSmall shape,
  0.5dp outline border) + the `formatTitle`d label; shape =
  `SettingsThemeStyle.buttonShape(layout)`; selected (both
  keys match) = `primaryContainer` at 0.65 alpha, 1.5dp
  primary border, bold label, `onPrimaryContainer` text;
  unselected = `surfaceContainerLow`, 1dp outline border,
  medium label, `onSurface` text; min height 48dp; haptic
  chip-tap on select; testTag `featured_combo_<id>`. A tap
  applies both keys at once.
- `AppearanceLayoutPackSection` (`:425–…`): the title is now
  `"Layout Pack (${LayoutPacks.ALL.size})"` (12); the
  subtitle reads "…pairs independently with any of the
  `${Palettes.ALL.size}` colour presets." (51); a CRT switch
  appears (AnimatedVisibility) only while Pip-Boy is active
  and the toggle callback exists: "CRT scanlines & phosphor
  vignette" / "Subtle retro CRT texture over Pip-Boy chrome",
  testTag `appearance_crt_scanlines_switch`, haptic on
  toggle; tile taps gain the haptic.
- `LayoutWireframePreview` (`:798–955`): the corner-radius
  table (`:806–817`) — BOTTOM_DOCK 6; ORBITAL_HUD +
  LIQUID_GLASS 10; M3_EXPRESSIVE 9; LCARS_SPLIT_FRAME 8;
  COMPACT_DOCK + STARGATE_COMMAND 3; TOP_PIVOT +
  BOTTOM_EDITORIAL 0; else 2 — and the four new branches
  (`:864–899`, quoted verbatim in §2).
- Plumbing: `AppearanceBottomSheet` reads
  `host.crtEffectsEnabled`; `AppearanceSettingsPanel` and
  `appearanceSettingsItems` gain `crtEffectsEnabled` (panel
  default `LocalCrtEffectsEnabled.current`, list default
  `true`) + `onToggleCrtEffects` (nullable); the list gains a
  `"live_design_preview"` item holding the card + the strip.
- `Prefs.crt_effects_enabled` (`Prefs.kt`, also a60b1d1c):
  `getBoolean("crt_effects_enabled", true)` — **default
  true**.

## §2 — The four wireframe branches, verbatim

All coordinates are the Android `Canvas` draws (w/h = the
preview size; the macOS pane draws the same numbers in
points). `accent` = primary when selected else secondary
(macOS uses primary unconditionally — the cycle-35
translation choice, unchanged here); `muted` =
outlineVariant; `surface` = surfaceVariant.

### PIP_BOY (`:864–877`)

Notched top CRT tab bar + phosphor scanline screen +
segmented bottom telemetry footer:

| # | draw |
|---|------|
| 1 | line accent (2, 7) → (w−2, 7), 1.5pt |
| 2 | rect accent (4, 3), size (w×0.28, 4) |
| 3 | rect surface (2, 9), size (w−4, h−16) |
| 4 | line accent α0.25 (3, h×0.42) → (w−3, h×0.42), 1pt |
| 5 | line accent α0.25 (3, h×0.58) → (w−3, h×0.58), 1pt |
| 6 | 3 segments: segW = (w−8)/3; rect (2 + i×(segW+2), h−5), size (segW, 3); i==0 accent, else muted |

### STARGATE_COMMAND (`:878–887`)

7-chevron strip at top + angular viewport + tactical
bottom dock:

| # | draw |
|---|------|
| 1 | 7 rects: segW = (w−10)/7; rect (2 + i×(segW+1), 2), size (segW, 3); i==2 accent, else muted |
| 2 | rect surface (2, 7), size (w−4, h−14) |
| 3 | rect accent (2, h−5), size (w−4, 3) |

### LIQUID_GLASS (`:888–893`)

Floating translucent capsule canopy + floating capsule
dock island:

| # | draw |
|---|------|
| 1 | roundRect accent α0.45 (5, 2), size (w−10, 5), r 6 |
| 2 | roundRect surface (3, 9), size (w−6, h−17), r 6 |
| 3 | roundRect accent (6, h−7), size (w−12, 5), r 8 |

### M3_EXPRESSIVE (`:894–899`)

Sculpted rounded viewport + bold oversized pill indicator
inside the bottom NavigationBar:

| # | draw |
|---|------|
| 1 | roundRect surface (2, 3), size (w−4, h−11), r 6 |
| 2 | rect muted α0.5 (2, h−7), size (w−4, 5) |
| 3 | roundRect accent (w×0.16, h−6), size (w×0.28, 3.5), r 4 |

## §3 — What macOS had, and what changed

The macOS wireframe (`MacLayoutWireframeView`, since cycle
35, corrected to 12 chromes in cycle 337) already drew all
four new chromes — but from pre-Android-geometry
approximations, the same class as the iOS V-907.2 drift:

| chrome | old macOS drawing | Android-verified (now) |
|---|---|---|
| PIP_BOY | 3 top tabs (accent/muted/muted) + surface + solid accent footer | top rule + one tab block + surface + 2 scanlines α0.25 + 3 segmented footer blocks (first accent) |
| STARGATE_COMMAND | 7 segments, accent on index **3**, surface at y 8, accent **line** at h−6 | 7 segments, accent on index **2**, surface at y 7, accent **rect** (2, h−5, w−4 × 3) |
| LIQUID_GLASS | surface capsule + accent dock only | + translucent accent canopy α0.45 at top |
| M3_EXPRESSIVE | 3 top pills + surface | surface viewport + muted bar + accent pill at **bottom** (w×0.16, h−6) |

Corner radii also drifted (V-907.3 class): orbitalHud 9→10,
liquidGlass 11→10, m3Expressive 8→9, pipBoy 1→2. The eight
pre-existing arms are byte-identical to the cycle-35
drawing, which already matches Android arm-for-arm.

## §4 — macOS surface (files)

- `Linkpoint/MacAppearancePicker.swift` (new):
  `MacFeaturedDesignCombo` + `MacFeaturedDesignCombos.all`
  (the 6 rows verbatim — ids, labels, layout keys, palette
  keys); `MacPanelShapeShape` (renders a `MacPanelShape` as
  a SwiftUI `Shape`; 999 → capsule); `MacAccentBadge`
  (Android `SettingsAccentBadge` — badgeShape, blend 0.24,
  WCAG AA foreground, 1pt accent border at 0.55, none for
  TOP_PIVOT, 9×4 padding, 0.9/0.2 tracking);
  `MacCrtScanlineOverlay` (D-C350-5); `MacLiveDesignPreviewCard`
  (72×48 wireframe, bold title, subtitle, badge row, CRT
  overlay when Pip-Boy + CRT on); `MacFeaturedDesignCombosStrip`
  (horizontal ScrollView of Buttons, min height 48);
  `MacLayoutWireframeView` (moved here from
  `AppearanceSettings.swift`, D-C350-9, with the corrected
  arms + radii).
- `Linkpoint/AppearanceSettings.swift`: the Layout Pack
  section opens with the live card + the strip; the Picker
  label is "Layout Pack (12)"; the footer names the 51
  colour presets; a conditional CRT Toggle section appears
  only while Pip-Boy is active; `selectCombo(_:)` applies
  both keys; `crtBinding` persists through the store. The
  reset footer's "8 Android landed" is corrected to 12
  (D-C350-8 — the pane has offered 12 since cycle 337).
- `Linkpoint/MacTheme.swift`: `MacAppearanceSettings.crtEffectsEnabled`
  (default **true**, Android's default) + `MacAppearanceStore.setCrtEffectsEnabled(_:)`.
  Note: the store's `try?` decode falls back to viewer
  defaults when an old `appearance.json` lacks the new
  key — the same precedent as `dockedLayoutEnabled`.
- `Linkpoint.xcodeproj/project.pbxproj`: the new file, IDs
  `…161` (next after cycle 349's `…160`), all four places.
- `docs/MIRROR-CYCLE-350.md`: cycle record.

## §5 — Decisions (D-C350-*)

- D-C350-1 Wireframe arms replaced, not patched: the
  cycle-337 macOS arms were drawn before Android's
  geometry existed to copy; R2 replaces all four with the
  a60b1d1c-verified draws (§2). The old arms are not kept
  as fallbacks.
- D-C350-2 Corner radii follow Android's `r` table exactly
  (orbitalHud 9→10, liquidGlass 11→10, m3Expressive 8→9,
  pipBoy 1→2, stargateCommand stays 3 — now shared with
  compactDock).
- D-C350-3 `FEATURED_COMBOS` travels with its consumer:
  the 6-row table is defined in Android's `LayoutPacks.kt`
  but its only consumer is the AppearancePicker strip, so
  the table lives in `MacAppearancePicker.swift`, not
  `MacLayoutPacks.swift` — R2 stays on the AppearancePicker
  surface. (Android's `PaletteDef.family()` set additions
  in the same `LayoutPacks.kt` patch — pipboy_green/blue/
  white, pipboy_amber, synthwave, cyber_ice, lcars_picard,
  stargate_destiny — are already in macOS's
  `macPaletteFamily(of:)`; nothing to port.)
- D-C350-4 CRT default true (Android `Prefs` default).
  The toggle is Pip-Boy-only on both platforms.
- D-C350-5 The scanline overlay is the R2-local equivalent
  of `DesignPackShells.kt`'s `CrtScanlineOverlay` (step 3,
  stroke 1, dark black α0.14 / light primary α0.045, glow
  α0.03/0.045, vignette α0.06/0.22, stops 0.0/0.68/1.0,
  centre (0.5w, 0.45h), radius 0.78×max). Its owning
  definition is `DesignPackShells.kt` (R5); R5 reconciles
  this view with the shell-wide overlay.
- D-C350-6 Surface mapping: `surfaceContainer` → resolved
  `surface`; `surfaceContainerLow` → resolved `surface2`;
  badge `surfaceContainerHigh` → resolved `surfaceHigh`.
- D-C350-7 No haptics (no macOS haptic API), no testTags
  (macOS precedent: accessibility labels instead —
  "Live preview: …", "Featured combo: …, selected").
- D-C350-8 Reset-footer drive-by: "8 Android landed" →
  "12 Android landed" (true since cycle 337).
- D-C350-9 `MacLayoutWireframeView` moves to
  `MacAppearancePicker.swift` (its home); the pane keeps
  using it — same module, internal visibility.
- D-C350-10 Scope negatives: no `setMovement`, no
  forward/back path, no joystick state, no `DesignPackShells`
  port, no Root dispatch, no PeopleScreens / MoreScreens,
  no iOS code, no base-seed touch, no `TODO`/`FIXME`.

## §6 — Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only turning.
This leg changes NO forward/back behaviour on macOS: it
adds a preview card, a combo strip, a CRT toggle, and
wireframe drawings; there is no live forward/back path on
macOS today (no viewport, no dispatch loop, no prior
`setMovement` call site), and none is added. When the world
view lands, forward/back will MOVE via the cycle-346
dispatch adapter.

## §7 — Stale stick

This leg adds no joystick state, so there is nothing to
reset here. The cycle-347 pad model (`MacWorldMovementPadModel`)
already observes the cycle-338 store and resets joystick
state to NEUTRAL on EVERY movement-style change from any
path; a layout-pack or featured-combo change is not a
movement-style change and does not alter the stick's
meaning, so no new reset call site is needed.

## §8 — V-910.1 — not regressed

The LCARS chat-bar inputShape 20/10/20/10 and feed shape
16/8/8/8 live in `MacNavChromeGeometry.swift` (:503, :529),
untouched by this leg; vectors Part D re-asserts both values
still hold.

## §9 — Verification

- Android source re-verified from SHA-matched `d7557524`
  blobs (line pins in §1–2; `AppearancePicker.kt`
  `5e08c1e3…` 42,958 B / 955 lines; `SettingsThemeStyle.kt`
  `28b87d21…` 419 lines, re-verified this cycle for the
  badge definition; `LayoutPacks.kt` patch read from the
  fresh compare for the combo table).
- Independent Python re-implementation
  (`/tmp/c350-vectors.py`, log in
  `hidden_files/c350/c350-vectors.log`) — **PASS** (Part A
  structural extraction: every wireframe draw + corner
  radius regex-matched against the Swift file; Part B the
  6 combo rows + palette-key existence; Part C the live-card
  + strip + CRT-toggle structure; Part D scope negatives +
  V-910.1 re-assertion).
- `vectors.py` `swift_balance` on the new/edited Swift
  files (module import — no CLI mode): balanced.
- pbxproj referential validation: new IDs `…161` present
  in all four places; 0 missing fileRef; 0 missing
  buildfile in Sources (the one duplicate Sources entry is
  the pre-existing `…12E` collision, also at HEAD); the
  `…12E` collision untouched.
- Base-seed untouched (U-67 in flight). No WORK-QUEUE
  claim. No iOS code. Shared Apple STATE.md NOT edited
  (per brief — the iOS leg owns STATE.md writes).
- No Xcode compile — Apple proof pending. No Swift test
  file (no test target exists — established precedent).
- Disk 55 GB free at start — AT the floor (source-only, no
  downloads). Disk at end: 55 GB — unchanged.
- Lock: Apple loop session 914 COMPLETE ~04:19 CST — lock
  CLEAR.
- Push: remote head re-read fresh immediately before
  pushing; sync gate holds (remote tree == local parent
  tree). Pushed via `push/api_push_linkpoint_mac.py` +
  `patch_ref_linkpoint_mac.py` (literal shas, no
  substitution, no chaining).
