# Mirror cycle 175 — macOS leg: .anim joint constraints (POINT/PLANE solver)

- **Target:** Android remote `e62cc9fb` — `feat(core): .anim joint constraints
  — POINT/PLANE solver, player collection, rig FK apply (Phase 1)`
  (parent exactly `d8dc1da7`, +729/−26, 5 files).
- **Result:** LANDED (code + record; see push shas below).
- **Date:** 2026-12-05 ~11:00–11:20 CST.
- **STATE.md:** NOT edited — the iOS leg owns the shared Apple STATE.md
  edit this cycle (avoids an append race). This file is the macOS
  leg's record.

## Files landed

- `Linkpoint/AnimConstraints.swift` (new) — `MacAnimConstraints`, the
  trunk's `AnimConstraints.kt` in Swift: `MacAnimConstraint` (field-for-
  field mirror of `KeyframeAnim.AnimConstraint`), `MacRigJoint`,
  `ConstraintApplication`, `SolvedConstraints`, `constraintWeight` /
  `clampRescale` / `shortestArc` / `apply` with the `forwardKinematics`
  closure. Pure functions; no window, view, input, or session touch.
- `Linkpoint.xcodeproj/project.pbxproj` — new `...132` build-file +
  file-ref + group child + Sources entry (all four consistent).
- `docs/ANIM-CONSTRAINTS-MACOS.md` (new) — parity spec: solver contract,
  the three adapter seams as exact specs (player collection, rig
  solve-after-FK, renderer non-null), the decoder-record seam, the
  T1–T9 / S1–S3 test table, macOS parameters, the math note.
- `docs/MIRROR-CYCLE-175.md` (this file) — cycle record.

## Trunk source (re-read from the remote commit, not briefed)

- `gh_commit.py Kaleaon/Linkpoint-Android e62cc9fb` → STATUS 200, message
  + 5 files as briefed; parent verified exactly `d8dc1da7` via the
  compare API.
- Contents API at `e62cc9fb`: `AnimConstraints.kt` (17,548 B, blob
  `f1e912a8192983b3c473906b90045badc09671cc`), `AnimConstraintsTest.kt`
  (14,664 B, blob `cbee768fb97e2574e06ad22181dfcbcaa800ec0b`),
  `AnimDecoder.kt` (16,610 B — `AnimConstraint` definition read;
  blob `336fa52da6ab9d5bfa3926b8ef1e0bffdbec950c`, same blob the
  cycle-133 leg pinned), plus the compare diff for `AvatarRig.kt`
  (+61/−25), `AnimationPlayer.kt` (+9), `AvatarRenderer.kt` (+3/−1).
- Base-seed NOT touched (U-67 in flight, Session 2 flag stands); no
  base WORK-QUEUE item claimed. The solver lives in the Android trunk
  core, not in linkpoint-base — there is no `AvatarRig`/`computePose`
  surface in base-seed.

## Verification (49/49 — vectors run from /tmp, no per-cycle script file)

Python transliteration of `AnimConstraints.swift` (f32-rounded) against
the trunk's `AnimConstraintsTest` numbers: T1 ease weights (5 asserts),
T2 `easeOutStop == 0` quirk (2), T3 shortest-arc quarter turn (3),
T4 parallel/opposite (2), T5 chain rotates root + end orientation
preserved (7), T6 chainLength-0 exact delta (2), T7 parent-space
conversion (3), T8 unreachable (1), T9 invalid skips (1) — 26 numeric
asserts, all pass. Plus 13 source pins, Swift brace/paren/bracket
balance, 6 pbxproj referential checks, OpenSim leg (grid answering
HTTP 404 at `http://127.0.0.1:9000/`). Disk 59 GB free — above the
55 GB floor. No localhost port opened (nothing to bind; 18777 not
needed this cycle).

## What could NOT be verified

- No Xcode here — no Swift compile, no Appetize run. Apple proof
  pending.
- The app target has a pre-existing duplicate-definition break (two
  top-level `MacVec3` / `MacQuat` definitions: `CameraPresets.swift`
  vs `Poser.swift`; same class as the F651.12 `chromePlacementFor`
  error, mac loop owns it). `AnimConstraints.swift` adds no new type
  and depends on neither definition alone (all ops are private static
  helpers on components); the vectors harness compiles the
  single-definition subset.
- 3 of the trunk's 12 tests are seams, not runnable on macOS yet:
  decoder record (no macOS `.anim` decoder), player collection (no
  macOS player), end-to-end rig hand-to-chest (no macOS rig). All
  three are specified by exact name in `docs/ANIM-CONSTRAINTS-MACOS.md`,
  not dropped.

## Push

- Remote mac head re-read fresh before pushing (heads.py): `f2b3d1da`
  (unchanged since session 658).
- Code commit: local `524bb69d7a2e1aa96c1a9ae79655b08c2da94e70` → remote `edcd79a33df4942f980d225d9ca61d763263f166` (tree `f170581cf728b9fac429f2837486906f0c4c71ef`).
- Record commit: local `935481404337c9a63bd7280bb10e64628d69ebfd` → remote `e98a1c5eabc73ca67941124e88d3f31a802c6ef2` (tree `69cc6f7a9c8b8ccc3a63a32d523fed9fadb649cf`).
- Fill commit: local `LOCAL_SHA3` → remote `REMOTE_SHA3` (this commit — fills the record push shas).
- Remote tree verified == local tree after each push (api_push output).

## Pending

- Apple proof (first Xcode build of this file; Appetize run on the
  next push).
- macOS `.anim` player / rig / renderer anim path (O-SL-2) — the three
  adapter seams + decoder record land when it does.
- Pre-existing: duplicate `MacQuat`/`MacVec3` definitions + F651.12
  `chromePlacementFor` (mac loop owns both); macOS cycle-88 record
  `c40ef47` still stranded locally (Joe's go-ahead needed).
