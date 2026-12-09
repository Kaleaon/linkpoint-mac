# Mirror cycle 351 (macOS) — RadarScreen 4-pack style branches

Target: R3 = the `PeopleScreens.kt` hunks (+208/−13) from
Android `a60b1d1c` ("feat(viewer): add new UI layout packs
and movement preferences", v2.0.0.106), remote Android head
`d7557524`. The RadarScreen 4-pack style branches ONLY —
scope frame, canvas frame + crosshairs, per-pack reticles,
say/shout rings, heading cone, sweep rim/ray — for the 4
new packs (PIP_BOY / STARGATE_COMMAND / LIQUID_GLASS /
M3_EXPRESSIVE). Third bounded piece of the §1c remainder
(R1 done cycle 349; R2 done cycle 350; R3 this cycle; R4
MoreScreens; R5 DesignPackShells + Root dispatch + CRT
riders). Depends on R1 (`MacSettingsThemeStyle.swift`,
cycle 349) and R2 (`MacAppearancePicker.swift` + CRT store
default, cycle 350).

Remote macOS sha: `d1a69a6cbd30d5108bd3c290143fd9e3898e7ba2` (local twin
`771716852c1c974d3d66be2c1f95836f5fd906d3`; remote head verified fresh after
the PATCH — tree `94649b0b7d58af0cb3ef8bbf77932ae8023f4d1e` == local target tree,
parent `0777d76bbd19fd93cbd17299eb9a2c7f2eaeefa8`).

## Android source (verified this cycle, not trusted from the brief)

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
- All six hunks live inside `RadarScreen` (:462); no other
  function in the file is touched.
- `DesignPackShells.kt` blob re-fetched + SHA-verified
  (`81229d7d…`, 46,558 B) — its `CrtScanlineOverlay` is
  NOT ported here (R5 file); R3 reads only the CRT
  preference, which macOS already carries.

## Files

- `Linkpoint/MacRadarScopeStyle.swift` (new):
  `MacRadarScopeStyle` (pure tables + geometry: scope
  radius 0.46×min, frame/crosshair/border/surface per
  pack, PIP_BOY 16-tick ring + grid ticks, STARGATE
  7-chevron dial + corner brackets, LIQUID halo + ring,
  M3 tonal fill + ring, say/shout ring alphas + widths,
  cone alpha per pack, sweep rim/ray) +
  `MacRadarScopeView` (SwiftUI Canvas drawing the scope;
  UNMOUNTED — D-C351-4).
- `Linkpoint.xcodeproj/project.pbxproj`: new file, IDs
  `…162` (next after cycle 350's `…161`), all four places.
- `docs/RADAR-SCOPE-MACOS.md` (new): parity spec
  (D-C351-1..D-C351-10, §2 line pins).
- `docs/MIRROR-CYCLE-351.md` (this file).

## Decisions (D-C351-*) — full text in RADAR-SCOPE-MACOS.md

- D-C351-1 Reticle tables authored whole (4-pack branches
  + `else` arms preserving the parent).
- D-C351-2 Frame shape: theme tokens → pack radii
  (medium → cornerMedium, small → cornerSmall).
- D-C351-3 Backdrop veil table ported verbatim; the view
  does NOT paint it (belongs to the map-backdrop layer,
  which does not exist on macOS yet).
- D-C351-4 UNMOUNTED: no RadarScreen host exists on
  macOS; R5 Root dispatch work owns the mount. NOT
  grafted onto MinimapView.
- D-C351-5 Scope negatives: no avatar/self dots, no tap
  handling, no dialogs, no FilterChips.
- D-C351-6 CRT: reads the existing store preference
  (default true); the overlay itself is R5 (D-C350-5
  stands).
- D-C351-7 No haptics, no testTags (accessibility label).
- D-C351-8 Arc convention: SwiftUI `addArc` measures
  like Android `drawArc` in y-down; first-build item to
  verify the cone direction.
- D-C351-9 Yaw nil-handling: `yawDegrees == nil` draws
  rings without the cone — honest nil, never guessed.
- D-C351-10 Scope negatives asserted by vectors: no
  `setMovement`, no forward/back, no pad, no joystick,
  no `DesignPackShells` port, no Root dispatch, no iOS
  code, no base-seed touch.

## New gaps (D-C351-x)

- D-C351-11 (MOUNT, R5): `MacRadarScopeView` is
  unmounted — no People/Radar surface exists on macOS.
  The mount needs the session feed (`nearby`, `region`,
  `bodyYawRadians`) plus the tap-to-teleport/walk-to
  wiring (`MacRadarMap.resolveTap` already exists,
  cycle 184) and the selected-avatar bar; R5 Root
  dispatch work owns it.
- D-C351-12 (TRANSLATION, open): frame shape uses the
  pack's own cornerMedium/cornerSmall for Android's
  theme-level `shapes.medium/.small` (D-C351-2). If a
  later leg pins MaterialTheme shape tokens (M3 defaults
  small 8 / medium 12), revisit.
- D-C351-13 (VERIFY, first Xcode build): `StrokeStyle`
  dash spelling for the shout ring + the wedge `addArc`
  direction convention (D-C351-8) are unchecked until
  Xcode — both are checklist items in the file banner.

## Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only
turning. This leg changes NO forward/back behaviour on
macOS: it adds scope dressing tables + a Canvas view;
there is no live forward/back path on macOS today (no
viewport, no dispatch loop, no prior `setMovement` call
site), and none is added. When the world view lands,
forward/back will MOVE via the cycle-346 dispatch
adapter.

## Stale stick

This leg adds no joystick state, so there is nothing to
reset here. The cycle-347 pad model (`MacWorldMovementPadModel`)
already observes the cycle-338 store and resets joystick
state to NEUTRAL on EVERY movement-style change from any
path; a layout-pack change is not a movement-style change
and does not alter the stick's meaning, so no new reset
call site is needed. `MacRadarScopeView` takes no style
input and mounts no pad.

## V-910.1 — not regressed

The LCARS chat-bar inputShape 20/10/20/10 and feed shape
16/8/8/8 live in `MacNavChromeGeometry.swift` (:503, :529),
untouched by this leg; vectors Part D re-asserts both values
still hold.

## Base gaps

None new (pure theme/UI dressing; base-seed untouched,
head `f251ca87`).

## Verification

- Android source re-verified from SHA-matched `a60b1d1c`
  blobs (line pins in the spec §1–2).
- Independent Python re-implementation
  (`/tmp/c351-vectors.py`, log
  `hidden_files/c351/c351-vectors.log`) — **151/151 PASS**
  (Part A Android numbers 115: every draw of the 4-pack
  branches re-parsed from the Kotlin blob + patch and
  matched against the Swift file; Part B structure 19:
  view/enum presence, exhaustive 4-pack + default arms,
  nil-gating, code-only scope negatives, proper-scanner
  balance; Part C pbxproj 9: IDs `…162` in all four
  places, 257 Sources entries / 256 unique IDs with the
  sole duplicate the pre-existing `…12E` collision;
  Part D scope negatives + V-910.1 + neighbours 8).
  Five script bugs caught by running it (comment-text
  false positives on the movement/MoreScreens checks,
  6-tuple scanner return, Sources-list regex counting
  def lines) — all fixed in the script; staged code
  unchanged by the script fixes.
- `vectors.py` `swift_balance` on the new Swift file
  (module import — no CLI mode): `(0, 0, 0, 0)`.
- pbxproj referential validation: new IDs `…162`
  present in all four places; 257 buildfiles, 0 missing
  fileRef; 257 Sources entries, 256 unique IDs (the one
  duplicate Sources entry is the pre-existing `…12E`
  collision, also at HEAD); the `…12E` collision
  untouched (10 occurrences).
- Base-seed untouched (U-67 in flight). No WORK-QUEUE
  claim. No iOS code. Shared Apple STATE.md NOT edited
  (per brief — session 917 owns STATE.md writes).
- No Xcode compile — Apple proof pending. No Swift test
  file (no test target exists — established precedent).
- Disk 55 GB free at start — AT the floor (source-only,
  no downloads). Disk at end: 55 GB — unchanged.
- Lock: Apple session 917 STARTED ~04:50 CST, IN FLIGHT
  (independent verification of s915's R2 iOS draft,
  iOS files only) — no conflict: this leg works in
  mac-seed, a separate repo/tree; STATE.md not edited.
- Push: remote head re-read fresh immediately before
  pushing (`0777d76bbd19fd93cbd17299eb9a2c7f2eaeefa8`);
  its tree `57f7a254b56f50625cd5466e37430dcbba2f4876` ==
  local HEAD tree — sync gate holds. Pushed via
  `push/api_push_linkpoint_mac.py` +
  `patch_ref_linkpoint_mac.py` (literal shas, no
  substitution, no chaining). Remote commit
  `d1a69a6cbd30d5108bd3c290143fd9e3898e7ba2` (tree verified == local target
  tree). Record-fill commit below is the second push of
  this leg.
