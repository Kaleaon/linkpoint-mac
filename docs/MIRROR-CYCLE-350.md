# Mirror cycle 350 (macOS) — AppearancePicker live preview + featured combos

Target: R2 = the `AppearancePicker.kt` hunks (+279/−5) from
Android `a60b1d1c` ("feat(viewer): add new UI layout packs and
movement preferences", v2.0.0.106), remote Android head
`d7557524`. The wireframe preview 4-pack branches + live
preview card, for the 4 new packs (PIP_BOY /
STARGATE_COMMAND / LIQUID_GLASS / M3_EXPRESSIVE). Depends on
R1 (PresetGroupHeaderStrip markers — `MacSettingsThemeStyle.swift`
landed cycle 349 as remote `9d1bd1d0`). Second bounded piece
of the §1c remainder (R1 done; R2 this cycle; R3
PeopleScreens; R4 MoreScreens; R5 DesignPackShells + Root
dispatch + CRT riders).

Remote macOS sha: `0adfa0420a4602a43a5db0d423992bf577539519` (local
twin `126738e60f5de73abbf9ec220cf7e11b4616e5ab`; remote head
verified fresh after the PATCH — tree
`e03a8ff40990af7d7c3cae846f1601b0b25d1a12` == local target tree,
parent `9d1bd1d0efc6198c7be02148e11130462d5dec5d`).

## Android source (verified this cycle, not trusted from the brief)

- Compare `cea65f1a...a60b1d1c` read fresh (STATUS 200, 46
  files): `AppearancePicker.kt` +279/−5. Patch in
  `hidden_files/c350/AppearancePicker.kt.patch`.
- Blob at `d7557524`, SHA-verified locally (git-blobs API +
  base64-to-bytes, recomputed `blob <len>\0` SHA-1 == tree
  entry): `AppearancePicker.kt`
  `5e08c1e3db9d14006bd766f0f0c3ff9b43d85c47` (955 lines,
  42,958 B). Tree at `d7557524`: 761 entries, NOT truncated.
- `Prefs.kt` patch read from the same compare:
  `crt_effects_enabled` default **true**. `LayoutPacks.kt`
  patch read for the `FEATURED_COMBOS` table (6 rows).
- `SettingsThemeStyle.kt` blob re-fetched + SHA-verified
  (`28b87d21…`, 419 lines) for the `SettingsAccentBadge`
  definition (`:186–216`); `CrtScanlineOverlay` numbers
  taken from the `DesignPackShells.kt` compare hunk (step
  3dp, stroke 1dp, dark black α0.14 / light primary α0.045,
  glow α0.03/0.045, vignette α0.06/0.22, stops 0.0/0.68/1.0,
  centre (0.5w, 0.45h), radius 0.78×max) — its owning file
  is R5, not ported here.
- The brief's target description holds: the wireframe
  4-pack branches + live preview card are the R2 surface.
  The strip + CRT switch ride in the same file's hunks and
  are in scope; the `LayoutPacks.kt` `family()` set
  additions are already in macOS's `macPaletteFamily(of:)`
  — nothing to port there.

## Files

- `Linkpoint/MacAppearancePicker.swift` (new): `MacFeaturedDesignCombo`
  + `MacFeaturedDesignCombos.all` (6 rows verbatim);
  `MacPanelShapeShape` (renders `MacPanelShape` as a SwiftUI
  Shape; 999 → capsule) + `MacAsymmetricRoundedRect`;
  `MacAccentBadge` (badgeShape, blend 0.24, WCAG AA
  foreground, 1pt accent border at 0.55, none for TOP_PIVOT);
  `MacCrtScanlineOverlay` (R2-local equivalent, D-C350-5);
  `MacLiveDesignPreviewCard` (72×48 wireframe, bold title,
  subtitle, badge row, CRT overlay when Pip-Boy + CRT on);
  `MacFeaturedDesignCombosStrip` (horizontal ScrollView of
  Buttons, min height 48); `MacLayoutWireframeView`
  (moved here from `AppearanceSettings.swift`, D-C350-9,
  with the corrected 4 arms + radii).
- `Linkpoint/AppearanceSettings.swift`: Layout Pack section
  opens with the live card + the strip; Picker label
  "Layout Pack (12)"; footer names the 51 colour presets;
  conditional CRT Toggle section (Pip-Boy only);
  `selectCombo(_:)` + `crtBinding`; wireframe view removed
  (moved); reset footer 8→12 (D-C350-8).
- `Linkpoint/MacTheme.swift`: `MacAppearanceSettings.crtEffectsEnabled`
  (default true) + `MacAppearanceStore.setCrtEffectsEnabled(_:)`.
- `Linkpoint.xcodeproj/project.pbxproj`: new file, IDs
  `…161` (next after cycle 349's `…160`), all four places.
- `docs/APPEARANCE-PICKER-MACOS.md` (new): parity spec.
- `docs/MIRROR-CYCLE-350.md` (this file).

## Decisions (D-C350-*) — full text in APPEARANCE-PICKER-MACOS.md

- D-C350-1 Wireframe arms replaced, not patched (old arms
  were pre-Android-geometry approximations, V-907.2 class).
- D-C350-2 Corner radii follow Android's `r` table exactly
  (orbitalHud 9→10, liquidGlass 11→10, m3Expressive 8→9,
  pipBoy 1→2).
- D-C350-3 `FEATURED_COMBOS` travels with its consumer
  (the strip), not in `MacLayoutPacks.swift`.
- D-C350-4 CRT default true (Android `Prefs` default).
- D-C350-5 Scanline overlay is the R2-local equivalent of
  `DesignPackShells.kt`'s overlay; R5 reconciles.
- D-C350-6 Surface mapping: surfaceContainer → surface;
  surfaceContainerLow → surface2; badge
  surfaceContainerHigh → surfaceHigh.
- D-C350-7 No haptics, no testTags (accessibility labels).
- D-C350-8 Reset-footer drive-by: 8→12 landed packs.
- D-C350-9 `MacLayoutWireframeView` moves to the new file.
- D-C350-10 Scope negatives: no `setMovement`, no
  forward/back, no joystick state, no `DesignPackShells`
  port, no Root dispatch, no iOS code, no base-seed touch.

## Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only turning.
This leg changes NO forward/back behaviour on macOS: it
adds a preview card, a combo strip, a CRT toggle, and
wireframe drawings; there is no live forward/back path on
macOS today (no viewport, no dispatch loop, no prior
`setMovement` call site), and none is added. When the world
view lands, forward/back will MOVE via the cycle-346
dispatch adapter.

## Stale stick

This leg adds no joystick state, so there is nothing to
reset here. The cycle-347 pad model (`MacWorldMovementPadModel`)
already observes the cycle-338 store and resets joystick
state to NEUTRAL on EVERY movement-style change from any
path; a layout-pack or featured-combo change is not a
movement-style change and does not alter the stick's
meaning, so no new reset call site is needed.

## V-910.1 — not regressed

The LCARS chat-bar inputShape 20/10/20/10 and feed shape
16/8/8/8 live in `MacNavChromeGeometry.swift` (:503, :529),
untouched by this leg; vectors Part D re-asserts both values
still hold.

## Verification

- Android source re-verified from SHA-matched `d7557524`
  blobs (line pins in the spec §1–2).
- Independent Python re-implementation
  (`/tmp/c350-vectors.py`, log
  `hidden_files/c350/c350-vectors.log`) — **139/139 PASS**
  (Part A wireframe geometry + radii 50: every draw of the
  4 new arms + the 8 old-arm anchors regex-matched against
  the Swift file, cross-checked against the Android blob;
  Part B combos 20: all 6 rows + palette/layout-key
  existence; Part C live-card/strip/CRT/store structure 40;
  Part D scope negatives + V-910.1 re-assertion 29).
- `vectors.py` `swift_balance` on the new/edited Swift
  files (module import — no CLI mode): `([], 0)` on all
  three.
- pbxproj referential validation: new IDs `…161` present
  in all four places (5 occurrences across 4 lines — the
  buildFile def line carries both IDs); 256 buildfiles,
  0 missing fileRef; 256 unique Sources entries (the one
  duplicate Sources entry is the pre-existing `…12E`
  collision, also at HEAD); the `…12E` collision untouched
  (10 occurrences).
- Base-seed untouched (U-67 in flight). No WORK-QUEUE
  claim. No iOS code. Shared Apple STATE.md NOT edited
  (per brief — the iOS leg owns STATE.md writes).
- No Xcode compile — Apple proof pending. No Swift test
  file (no test target exists — established precedent).
- Disk 55 GB free at start — AT the floor (source-only, no
  downloads). Disk at end: 55 GB — unchanged.
- Lock: Apple loop session 914 COMPLETE ~04:19 CST; no
  session-915 start marker — lock CLEAR.
- Push: remote head re-read fresh immediately before
  pushing (`9d1bd1d0efc6198c7be02148e11130462d5dec5d`);
  its tree `19395f42be6229d546d22646da36467c789a84b5` ==
  local HEAD tree — sync gate holds. Pushed via
  `push/api_push_linkpoint_mac.py` +
  `patch_ref_linkpoint_mac.py` (literal shas, no
  substitution, no chaining). Remote commit
  `0adfa0420a4602a43a5db0d423992bf577539519` (tree verified ==
  local target tree; the ref POST 422'd "Reference already
  exists" as expected for main, then the PATCH moved main).
  Record-fill commit below is the second push of this leg.
