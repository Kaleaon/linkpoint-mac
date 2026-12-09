# Mirror cycle 349 (macOS) — SettingsThemeStyle 4-new-pack branches

Target: R1 = the `SettingsThemeStyle.kt` 4-new-pack branches from
Android `a60b1d1c` ("feat(viewer): add new UI layout packs and
movement preferences", v2.0.0.106), remote Android head `d7557524`.
The first bounded piece of the §1c remainder (cycle-348 finding
F911.4: `DesignPackShells.kt`, `MoreScreens.kt`,
`PeopleScreens.kt`, `AppearancePicker.kt`, `SettingsThemeStyle.kt`
— none covered by cycles 337–347). R1 depends ONLY on
LayoutPack/NavChrome (mirrored cycle 337) — no DesignPackShells
dependency, no renderer, pure style tables.

Remote macOS sha: `681dc098b2b0b8215f002be83e5c489594271937` (local
twin `a9dbd88eb5faa1891a7709edfe66fb74051f3b90`; remote head
verified fresh after the PATCH — tree `c3cfbcc57a70a8d9098ffceae3a3243a5d7a47c7`
== local target tree, parent `fe977d46a842ad9bc3ca847d86299a68be475b0c`).

## Android source (verified this cycle, not trusted from the brief)

- Compare `cea65f1a...a60b1d1c` read fresh (STATUS 200, 46
  files): `SettingsThemeStyle.kt` +30/−11. Patch in
  `/tmp/c349-SettingsThemeStyle.kt.patch`.
- Blobs at `d7557524`, SHA-verified locally (recomputed
  `blob <len>\0` SHA-1 == tree entry; strip the one trailing
  newline `gh.py`'s print adds): `SettingsThemeStyle.kt`
  `28b87d21bab361ff6e01efa1bed129aa6962ecb1` (419 lines),
  `SettingsThemeStyleTest.kt`
  `e2a1a10a00883fa0959ff12e0da9e76ae27a2c18` (79 lines).
  Tree at `d7557524`: 761 entries, NOT truncated.
- The test file was NOT touched by `a60b1d1c` — it asserts
  `listSpacing >= 8` for every pack (satisfied: 10/12/14).
  The brief's "+41 lines" is not the compare's number
  (+30/−11, net +19); the compare governs.
- A grep of the full blob confirms the two diff hunks hold the
  ONLY 4-pack mentions in the file — no other 4-pack branch
  exists to mirror.

## Files

- `Linkpoint/MacSettingsThemeStyle.swift` (new): pure style
  tables — `MacSettingsThemeStyle.listSpacing` /
  `buttonShape` / `badgeShape` / `presetGroupHeaderMarker` +
  `MacPresetGroupHeaderMarker` (pill / text / chevron /
  verticalBar / badgeBox) + carried `formatTitle`. All four
  functions exhaustive over the 12 `MacNavChrome` cases.
- `Linkpoint.xcodeproj/project.pbxproj`: one new file (IDs
  `...160`, next after the `...15F` max), all four places each.
- `docs/SETTINGSTHEME-STYLE-MACOS.md` (new): parity spec.
- `docs/MIRROR-CYCLE-349.md` (this file).

## Decisions (D-C349-*) — full text in SETTINGSTHEME-STYLE-MACOS.md

- D-C349-1 Old-chrome values carried verbatim solely for
  exhaustiveness; not re-mirrored work.
- D-C349-2 `formatTitle` carried verbatim (pre-existing,
  unchanged by the diff); `presetGroupTagline` /
  `presetGroupAccent` / `sectionAccent` NOT ported (macOS
  already carries equivalents).
- D-C349-3 Shapes as data (`MacPanelShape`); `.uniform(999)`
  renders as a capsule at the view boundary.
- D-C349-4 Stargate chevron keeps literal 14/6/2 values —
  the `MacNavChromeGeometry` 14/6/2 constants belong to a
  different Android call site.
- D-C349-5 Distinct marker cases per Android branch, so the
  vectors assert branch identity, not just geometry.
- D-C349-6 Scope negatives: no `setMovement`, no forward/back
  path, no `TODO`/`FIXME`, no hardcoded palette hex, no iOS
  code — asserted by vectors Part D.

## Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only turning.
This leg changes NO forward/back behaviour on macOS: it adds
pure style-table values; there is no live forward/back path on
macOS today (no viewport, no dispatch loop, no prior
`setMovement` call site), and none is added. When the world
view lands, forward/back will MOVE via the cycle-346 dispatch
adapter.

## Stale stick

This leg adds no joystick state, so there is nothing to reset
here. The cycle-347 pad model (`MacWorldMovementPadModel`)
already observes the cycle-338 store and resets joystick state
to NEUTRAL on EVERY movement-style change from any path; a
layout-pack change does not alter the stick's meaning, and the
style values here are pure — they cannot hold a stale stick.

## V-910.1 — not regressed

The LCARS chat-bar inputShape 20/10/20/10 and feed shape
16/8/8/8 live in `MacNavChromeGeometry.swift`, untouched by
this leg; vectors Part D re-asserts both values still hold.

## Verification

- Android source re-verified from SHA-matched d7557524
  blobs (line pins in the spec §1–2).
- Independent Python re-implementation
  (`/tmp/c349-vectors.py`) — **76/76 PASS** (Part A structural
  extraction 50: every row of every table regex-matched against
  the Swift file, plus `formatTitle` + the marker enum cases;
  Part B the Android test's `listSpacing >= 8` floor 13; Part C
  exhaustiveness 4 — all 12 chromes in each switch; Part D scope
  negatives + V-910.1 re-assertion 9).
- `vectors.py` `swift_balance` on the new Swift file:
  `([], 0)` — balanced.
- pbxproj referential validation: new IDs `...160`
  present in all four places (5 occurrences across 4 lines —
  the buildFile def line carries both IDs); 254 buildfiles,
  0 missing fileRef; 255 Sources entries, 0 missing buildfile
  (the one duplicate Sources entry is the pre-existing `...12E`
  collision, also at HEAD); the `...12E` collision untouched
  (10 occurrences).
- Base-seed untouched (U-67 in flight). No WORK-QUEUE
  claim. No iOS code. Shared Apple STATE.md NOT edited
  (per brief — the iOS leg owns STATE.md writes).
- No Xcode compile — Apple proof pending. No Swift test
  file (no test target exists — established precedent).
- Disk 55 GB free at start — AT the floor (source-only, no
  downloads). Disk at end: 55 GB — unchanged.
- Lock: Apple loop session 911 COMPLETE ~03:55 CST; no
  session-912 start marker (the one "Session 912" hit is the
  next-chunk note inside 911's entry) — lock CLEAR.
- Push: remote head re-read fresh immediately before pushing
  (`fe977d46a842ad9bc3ca847d86299a68be475b0c`); its tree
  `037600ed8da80bdbd379b3cc6ffe21c01e5cfa1a` == local HEAD
  tree — sync gate holds. Pushed via
  `push/api_push_linkpoint_mac.py` + `patch_ref_linkpoint_mac.py`
  (literal shas, no substitution, no chaining). Remote commit
  `681dc098b2b0b8215f002be83e5c489594271937` (tree verified ==
  local target tree; the ref POST 422'd "Reference already
  exists" as expected for main, then the PATCH moved main).
  Record-fill commit below is the second push of this leg.
