# Radar scope 4-pack branches — macOS parity spec (mirror cycle 351)

Target: R3 = the `PeopleScreens.kt` hunks (+208/−13) from
Android `a60b1d1ce7477f1946cd67cc0c63a1fc678f0500`
("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106), remote Android head
`d7557524`. The `RadarScreen` 4-pack style branches ONLY —
scope frame, canvas frame + crosshairs, per-pack reticles,
say/shout rings, heading cone, sweep rim/ray — for the 4
new packs (PIP_BOY / STARGATE_COMMAND / LIQUID_GLASS /
M3_EXPRESSIVE). Third bounded piece of the §1c remainder
(R1 done cycle 349; R2 done cycle 350; R3 this cycle; R4
MoreScreens; R5 DesignPackShells + Root dispatch + CRT
riders). Depends on R1 (`MacSettingsThemeStyle.swift`,
cycle 349) and R2 (`MacAppearancePicker.swift` + CRT store
default, cycle 350).

Remote macOS sha: filled by the record commit (see
`docs/MIRROR-CYCLE-351.md`).

## §1 Android source (verified this cycle, not trusted from the brief)

- Compare `cea65f1a...a60b1d1c` read fresh (STATUS 200, 46
  files): `PeopleScreens.kt` +208/−13. Patch in
  `hidden_files/c351/PeopleScreens.kt.patch`.
- Blob at `a60b1d1c`, SHA-verified locally (git-blobs API +
  base64-to-bytes, recomputed `blob <len>\0` SHA-1 == tree
  entry): `PeopleScreens.kt`
  `4f540701fcd24eb4fc0d0ec661bd0d05b0dad377` (61,276 B,
  1,182 lines). Parent blob `324d91b7285338b8335e693861b36737de0ddcb1`
  (49,114 B, 987 lines). Tree at `a60b1d1c`: `ac97d8af`,
  761 entries, NOT truncated.
- All six hunks live inside `RadarScreen` (:462): imports
  (:55), state reads (:466), frame (:536), backdrop veil
  (:574), canvas frame + reticles (:613), rings + cone
  (:762). No other function in the file is touched.
- `DesignPackShells.kt` blob re-fetched + SHA-verified
  (`81229d7d…`, 46,558 B) — its `CrtScanlineOverlay` is
  NOT ported here (R5 file); R3 reads only the CRT
  *preference* (`LocalCrtEffectsEnabled.current`), which
  macOS already carries as `MacAppearanceSettings
  .crtEffectsEnabled` (default `true`, cycle 350).

## §2 The tables (Android line pins → macOS function)

All numbers verbatim from `PeopleScreens.kt`; macOS
colour mapping: `cs.onSurface` → `theme.ink`,
`cs.outline` (= `outlineVariant`) → `theme.outlineVariant`,
`cs.surfaceContainer` → `theme.surface`,
`cs.surfaceContainerLow` → `theme.surface2` (D-C350-6).

- Scope geometry: centre = canvas centre; `scopeRadius =
  min(w, h) * 0.46` (:615–616); say radius = 20/256 × w,
  shout radius = 96/256 × w (:760–761; SAY 20 m, SHOUT
  96 m, REGION 256 m — `RadarAccessibility` :75–77).
- Frame (:617–625): PIP_BOY primary α0.72, STARGATE
  primary α0.52, LIQUID_GLASS ink α0.24, M3 primary
  α0.42, else outlineVariant opaque; stroke 2.5 iff M3
  else 2.0.
- Crosshairs (:627–633): PIP_BOY primary α0.42 (CRT on) /
  α0.30 (CRT off), STARGATE primary α0.34, LIQUID ink
  α0.20, else outlineVariant α0.35; 1 pt, full canvas.
- Frame shape/surface/border (:536–553): shape medium
  iff LIQUID_GLASS / M3_EXPRESSIVE else small; surface
  PIP_BOY/BOTTOM_TERMINAL → background, LIQUID →
  surface2 α0.78, M3 → surface, else surface2; border
  PIP_BOY 1.5 primary α0.78, STARGATE 1.5 primary α0.58,
  LIQUID 1.0 ink α0.22, M3 1.25 primary α0.45, else 1.0
  outlineVariant.
- Backdrop veil (:574–577): black α0.54 iff PIP_BOY else
  α0.42 (D-C351-3).
- PIP_BOY reticle (:642–688): ring primary α0.32 (CRT
  on) / α0.22 (CRT off), stroke 1.4; 16 ticks at 22.5°,
  cardinal (every 4th) 9 pt / 2 pt / α0.72, minor 4.5 pt
  / 1.2 pt / α0.38; grid ticks steps 1...7 skipping 4 at
  `size * step / 8`, ±4 pt, α0.45, 1.2 pt.
- STARGATE reticle (:691–728): ring primary α0.36,
  stroke 1.75; 7 chevrons from −90° at 360/7° steps,
  outer `scopeRadius + 4`, inner `scopeRadius − 8`,
  index 0 primary 3.2 pt, rest secondary α0.85, 2.2 pt;
  corner brackets 14 pt legs, primary α0.85, 2.5 pt.
- LIQUID reticle (:730–745): halo primary α0.14 stroke
  5; ring ink α0.24 stroke 1.2. LIQUID say halo (:775–
  782): primary α0.16 stroke 6.
- M3 reticle (:747–761): filled primaryContainer α0.14;
  ring primary α0.34 stroke 2. M3 say fill (:783–789):
  primaryContainer α0.18 filled.
- Shout ring (:764–773): tertiary α0.52 iff PIP_BOY
  else α0.42; stroke 2.0 iff M3 else 1.5; dash [8, 6].
- Say ring (:790–796): primary α0.85 iff PIP_BOY else
  α0.65; stroke 2.4 iff M3 else 1.75.
- Cone (:798–808): radius `max(sayRadius * 1.45, 24)`;
  yawDeg = −degrees(bodyYawRadians); 50° wedge,
  `startAngle = yawDeg − 25`; alpha PIP_BOY α0.34 (CRT
  on) / α0.26 (CRT off), STARGATE α0.30, LIQUID α0.22,
  M3 α0.32, else α0.26.
- Sweep rim + ray (:809–835): PIP_BOY / STARGATE only;
  rim primary α0.82 stroke 1.75; ray primary α0.90
  stroke 1.75, from centre along the yaw direction.

The `else` arms preserve the parent file exactly
(parent `drawRect(outline, Stroke 2)`, crosshair outline
α0.35, shout tertiary α0.42 / 1.5 / dash 8/6, say primary
α0.65 / 1.75, cone α0.26).

## §3 Decisions (D-C351-*)

- D-C351-1 Reticle tables authored whole, not patched:
  the 4-pack branches are the delta, but each `when`
  carries its `else` arm (the parent behaviour) so the
  switches are exhaustive over all 12 chromes — same
  pattern as R1's whole-table switches (D349-1).
- D-C351-2 Frame shape: Android `MaterialTheme.shapes
  .medium/.small` are theme-level tokens with no macOS
  counterpart, so the pack's own radii carry them:
  medium → `layout.cornerMedium`, small →
  `layout.cornerSmall`. Recorded as a translation, not
  an Android value.
- D-C351-3 Backdrop veil: the table is ported verbatim
  (`backgroundOverlayAlpha`), but `MacRadarScopeView`
  does NOT paint the veil — it belongs to the
  map-backdrop layer, which does not exist on macOS yet
  (no tile fetch). The mount site applies it over its
  backdrop when one lands.
- D-C351-4 UNMOUNTED: no `RadarScreen` host exists on
  macOS (`MacMapRadarLogoAccessibility.swift`: the nearby
  feed is the minimap marker list). The view is the scope
  dressing, ready to mount when the People/Radar surface
  lands; the R5 Root dispatch work owns the mount. It is
  NOT grafted onto `MinimapView` (different surface, own
  cycle-141 rings).
- D-C351-5 Scope negatives: no avatar dots, no self dot
  (pre-existing draws, and marker drawing already lives
  in `MinimapView`), no tap handling (geometry already in
  `MacRadarMap`, cycle 184), no dialogs, no FilterChips.
- D-C351-6 CRT: the view reads the existing store
  preference (`crtEffectsEnabled`, default `true`,
  cycle 350); the `CrtScanlineOverlay` itself is R5
  (D-C350-5 stands — R5 reconciles the R2-local overlay
  with the DesignPackShells port).
- D-C351-7 No haptics, no testTags (accessibility
  label). No `setMovement`, no forward/back, no joystick
  state (D-C351-10).
- D-C351-8 Arc convention: Android `drawArc` startAngle
  is degrees clockwise from 3 o'clock with y down;
  SwiftUI `Path.addArc` in a y-down Canvas measures the
  same way, so `startAngle = yawDeg − 25`, `endAngle =
  yawDeg + 25`, `clockwise: true`. First-Xcode-build
  checklist item: verify the cone points along the
  heading, not mirrored.
- D-C351-9 Yaw nil-handling: Android always has
  `bodyYawRadians` from the session; macOS has no 3D
  view yet, so `yawDegrees == nil` draws the rings
  without the cone — the honest nil, never a guessed
  heading (same rule as the minimap's `cameraBearing`).
- D-C351-10 Scope negatives (asserted by vectors):
  no `setMovement`, no forward/back, no pad, no joystick
  state, no `DesignPackShells` port, no Root dispatch,
  no iOS code, no base-seed touch.

## §4 Files

- `Linkpoint/MacRadarScopeStyle.swift` (new):
  `MacRadarScopeStyle` (pure tables + geometry) +
  `MacRadarScopeView` (SwiftUI Canvas: frame, crosshairs,
  per-pack reticle, say/shout rings, heading cone, sweep
  rim/ray).
- `Linkpoint.xcodeproj/project.pbxproj`: new file, IDs
  `…162` (next after cycle 350's `…161`), all four places.
- `docs/RADAR-SCOPE-MACOS.md` (this file): parity spec.
- `docs/MIRROR-CYCLE-351.md`: cycle record.

## §5 Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only
turning. This leg changes NO forward/back behaviour on
macOS: it adds scope dressing tables + a Canvas view;
there is no live forward/back path on macOS today (no
viewport, no dispatch loop, no prior `setMovement` call
site), and none is added. When the world view lands,
forward/back will MOVE via the cycle-346 dispatch
adapter.

## §6 Stale stick

This leg adds no joystick state, so there is nothing to
reset here. The cycle-347 pad model
(`MacWorldMovementPadModel`, `MacWorldCockpit.swift:702`)
already observes the cycle-338 store and resets joystick
state to NEUTRAL on EVERY movement-style change from any
path; a layout-pack change is not a movement-style change
and does not alter the stick's meaning, so no new reset
call site is needed. `MacRadarScopeView` takes no style
input and mounts no pad.

## §7 V-910.1 — not regressed

The LCARS chat-bar inputShape 20/10/20/10 and feed shape
16/8/8/8 live in `MacNavChromeGeometry.swift` (:503,
:529), untouched by this leg; vectors Part D re-asserts
both values still hold.

## §8 Verification

- Android source re-verified from SHA-matched `a60b1d1c`
  blobs (line pins in §1–2).
- Independent Python re-implementation
  (`/tmp/c351-vectors.py`, log
  `hidden_files/c351/c351-vectors.log`) — **PASS counts
  in `docs/MIRROR-CYCLE-351.md`**.
- `vectors.py` `swift_balance` on the new Swift file
  (module import — no CLI mode).
- pbxproj referential validation: new IDs `…162`
  present in all four places; 0 missing fileRef; the
  `…12E` collision untouched.
- Base-seed untouched (U-67 in flight). No WORK-QUEUE
  claim. No iOS code. Shared Apple STATE.md NOT edited
  (per brief — session 917 owns STATE.md writes).
- No Xcode compile — Apple proof pending. No Swift test
  file (no test target exists — established precedent).
- Disk 55 GB free at start — AT the floor (source-only,
  no downloads).

## §9 New gaps (D-C351-*)

Recorded in `docs/MIRROR-CYCLE-351.md` (numbered
D-C351-x there).
