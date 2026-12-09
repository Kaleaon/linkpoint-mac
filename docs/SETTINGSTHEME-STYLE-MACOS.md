# Settings theme style — 4 new packs (mirror cycle 349)

Target: the `SettingsThemeStyle.kt` 4-new-pack branches from Android
`a60b1d1c` ("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106), remote Android head `d7557524`.

## 1. Android source (verified this cycle, not trusted from the brief)

- Compare `cea65f1a...a60b1d1c` read fresh (STATUS 200, 46 files):
  `SettingsThemeStyle.kt` +30/−11. Patch in
  `/tmp/c349-SettingsThemeStyle.kt.patch`.
- Blob at `d7557524`, SHA-verified locally (recomputed
  `blob <len>\0` SHA-1 == tree entry): `SettingsThemeStyle.kt`
  `28b87d21bab361ff6e01efa1bed129aa6962ecb1` (419 lines).
  (`gh.py`'s print adds one trailing newline; strip 1 byte before
  hashing — strip 0 mismatches, strip 1 matches, strip 2
  mismatches.) Tree at `d7557524`: 761 entries, NOT truncated.
- Test file `SettingsThemeStyleTest.kt` blob
  `e2a1a10a00883fa0959ff12e0da9e76ae27a2c18` (79 lines),
  SHA-verified the same way — it was NOT touched by `a60b1d1c`
  (no patch entry in the compare), so there is no new-pack test
  to port. It asserts `listSpacing >= 8` for every pack; the
  ported values (10/12/14) satisfy that floor (vectors Part B).
- A grep of the full blob for `PIP_BOY|STARGATE_COMMAND|
  LIQUID_GLASS|M3_EXPRESSIVE` finds hits ONLY inside the two
  diff hunks (lines 88–91, 98, 100, 104–105, 112–113, 118–119,
  335, 337, 342) — there is no other 4-pack branch in the file.
- The brief's "+41 lines" is not the compare's number (+30/−11,
  net +19); the compare governs.

## 2. Ported tables (verbatim values)

`MacSettingsThemeStyle` (`Linkpoint/MacSettingsThemeStyle.swift`):
`listSpacing` / `buttonShape` / `badgeShape` /
`presetGroupHeaderMarker`, each exhaustive over the 12
`MacNavChrome` cases. Dp → CGFloat points, same numbers.

### listSpacing (Android lines 87–94)

| chrome | Android | macOS |
|---|---|---|
| COMPACT_DOCK, BOTTOM_TERMINAL, **PIP_BOY** | 10 | 10 |
| LCARS_SPLIT_FRAME, **STARGATE_COMMAND** | 12 | 12 |
| BOTTOM_DOCK, BOTTOM_EDITORIAL, TOP_PIVOT, **LIQUID_GLASS, M3_EXPRESSIVE** | 14 | 14 |
| LEFT_RAIL, ORBITAL_HUD | 12 | 12 |

### buttonShape (Android lines 96–108)

| chrome | Android | macOS |
|---|---|---|
| TOP_PIVOT | RectangleShape | `.rectangle` |
| BOTTOM_TERMINAL, **PIP_BOY** | 2 | `.uniform(2)` |
| BOTTOM_EDITORIAL | 2 | `.uniform(2)` |
| LEFT_RAIL, **STARGATE_COMMAND** | 4 | `.uniform(4)` |
| COMPACT_DOCK | 8 | `.uniform(8)` |
| LCARS_SPLIT_FRAME, ORBITAL_HUD, **LIQUID_GLASS, M3_EXPRESSIVE** | 999 | `.uniform(999)` |
| BOTTOM_DOCK | `layout.cornerSmall` | `.uniform(layout.cornerSmall)` |

### badgeShape (Android lines 110–121)

| chrome | Android | macOS |
|---|---|---|
| TOP_PIVOT | RectangleShape | `.rectangle` |
| BOTTOM_TERMINAL, BOTTOM_EDITORIAL, **PIP_BOY** | 2 | `.uniform(2)` |
| LEFT_RAIL, **STARGATE_COMMAND** | 4 | `.uniform(4)` |
| COMPACT_DOCK | 6 | `.uniform(6)` |
| LCARS_SPLIT_FRAME, ORBITAL_HUD, BOTTOM_DOCK, **LIQUID_GLASS, M3_EXPRESSIVE** | 999 | `.uniform(999)` |

Note the two button/badge divergences Android itself carries:
BOTTOM_DOCK is `cornerSmall` for buttons but a 999 pill for
badges; COMPACT_DOCK is 8 for buttons, 6 for badges. Both are
ported as Android has them, not unified.

### presetGroupHeaderMarker (Android lines 331–360)

| chrome | Android | macOS |
|---|---|---|
| LCARS_SPLIT_FRAME | 22×10 box, radius 999, groupAccent | `.pill(22, 10, 999)` |
| BOTTOM_TERMINAL | Text `"::"`, groupAccent | `.text("::")` |
| **PIP_BOY** | Text `"[::]"`, groupAccent | `.text("[::]")` |
| **STARGATE_COMMAND** | 14×6 box, radius 2, groupAccent | `.chevron(14, 6, 2)` |
| LEFT_RAIL, BOTTOM_EDITORIAL | 3×16 box, groupAccent | `.verticalBar(3, 16)` |
| else (TOP_PIVOT, BOTTOM_DOCK, ORBITAL_HUD, COMPACT_DOCK, LIQUID_GLASS, M3_EXPRESSIVE) | 10×10 box clipped to `badgeShape`, groupAccent | `.badgeBox(10)` |

The marker colour is the preset-group accent in every branch;
the accent itself is NOT resolved here — the macOS header view
(`MacPresetGroupHeader`, `AppearanceSettings.swift`) already
resolves its own accent, and the view that consumes the marker
lands with the Settings/Appearance views. This leg is pure
style data (cycle-348 precedent).

## 3. Decisions (D-C349-*)

- D-C349-1 Carried verbatim, not re-mirrored: the 8
  pre-existing chrome values in each switch exist solely to
  make the Swift switches exhaustive. No earlier cycle ported
  this file's tables.
- D-C349-2 `formatTitle` is carried verbatim (pre-existing
  Android, unchanged by `a60b1d1c`) because the header strip
  calls it and macOS has no equivalent yet. `presetGroupTagline`,
  `presetGroupAccent`, and `sectionAccent` are NOT ported — the
  diff does not touch them and macOS already carries their
  equivalents.
- D-C349-3 Shapes as data: `buttonShape`/`badgeShape` return
  `MacPanelShape` (cycle 348); `.uniform(999)` renders as a
  capsule at the view boundary. No view code in this leg.
- D-C349-4 The Stargate 14×6 radius-2 chevron keeps LITERAL
  values in the marker case even though
  `MacNavChromeGeometry` already has 14/6/2 chevron constants
  for `ThemedToolChrome` — those belong to a different Android
  call site that happens to share the numbers. No cross-file
  constant reuse across distinct sites.
- D-C349-5 The marker enum keeps distinct cases per Android
  branch (`.pill` vs `.chevron` vs `.badgeBox`) instead of one
  generic rounded-rect case, so the vectors can assert branch
  identity, not just geometry.
- D-C349-6 Scope negatives: no `setMovement`, no forward/back
  path, no `TODO`/`FIXME`, no hardcoded palette hex, no iOS
  code — asserted by vectors Part D.

## 4. V-910.1 (cycle 348) — not regressed

The LCARS chat-bar inputShape is 20/10/20/10 and the feed shape
is 16/8/8/8. Both live in `MacNavChromeGeometry.swift`, not in
this file, and this leg does not touch them. Vectors Part D
re-asserts both values still hold after this change.

## 5. Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only turning.
This leg changes NO forward/back behaviour on macOS: it adds
pure style-table values; there is no live forward/back path on
macOS today (no viewport, no dispatch loop, no prior
`setMovement` call site), and none is added. When the world
view lands, forward/back will MOVE via the cycle-346 dispatch
adapter.

## 6. Stale stick

This leg adds no joystick state, so there is nothing to reset
here. The cycle-347 pad model (`MacWorldMovementPadModel`)
already observes the cycle-338 store and resets joystick state
to NEUTRAL on EVERY movement-style change from any path; a
layout-pack change does not alter the stick's meaning, and the
style values here are pure — they cannot hold a stale stick.

## 7. Verification

- Android source re-verified from SHA-matched `d7557524`
  blobs (line pins in §1–2).
- Independent Python re-implementation (`/tmp/c349-vectors.py`)
  — Part A structural extraction: every row of every table
  regex-matched against the Swift file; Part B the Android
  test's `listSpacing >= 8` floor for all 12 packs; Part C
  exhaustiveness (all 12 chromes in each switch); Part D scope
  negatives + V-910.1 re-assertion.
- `vectors.py` `swift_balance` on the new Swift file.
- pbxproj referential validation: new IDs `...160` present in
  all four places (buildFile def, fileRef def, group children,
  Sources phase); 0 missing fileRef/buildFile; the `...12E`
  collision untouched.
- Base-seed untouched (U-67 in flight). No WORK-QUEUE claim.
  No iOS code. Shared Apple STATE.md NOT edited (per brief —
  the iOS leg owns STATE.md writes).
- No Xcode compile — Apple proof pending. No Swift test file
  (no test target exists — established precedent).
