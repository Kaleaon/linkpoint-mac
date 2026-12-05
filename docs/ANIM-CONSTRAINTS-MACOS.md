# .anim joint constraints — macOS parity spec (mirror cycle 175)

Trunk: `feat(core): .anim joint constraints — POINT/PLANE solver, player
collection, rig FK apply (Phase 1)`, remote Linkpoint-Android main
`e62cc9fb` (parent exactly `d8dc1da7`, +729/−26, 5 files), read in full
from the GitHub API by the macOS leg. macOS leg: `Linkpoint/
AnimConstraints.swift` (new) + this spec + `docs/MIRROR-CYCLE-175.md`.

## What landed on macOS this cycle

`MacAnimConstraints` — the trunk's `AnimConstraints.kt` in Swift, pure
functions over `MacVec3` / `MacQuat`:

- `MacAnimConstraint` — the trunk's `KeyframeAnim.AnimConstraint`
  (`AnimDecoder.kt:48-60`), field for field: `chainLength`,
  `constraintType` (0 = POINT, 1 = PLANE), `sourceVolume`,
  `sourceOffset`, `targetVolume`, `targetOffset`, `targetDir`
  (parsed, unused — same as the viewer in this source version),
  `easeInStart` / `easeInStop` / `easeOutStart` / `easeOutStop`.
- `MacRigJoint` — name + parent (the trunk `AvatarRig.JointDef`
  minus `pos`, which the solver takes as the separate `localOffsets`
  array, exactly as the trunk's `apply` does).
- `MacAnimConstraints.ConstraintApplication` — constraint + sample time.
- `MacAnimConstraints.SolvedConstraints` — full rotations map + extra
  position offsets.
- `constraintWeight` / `clampRescale` / `shortestArc` / `apply` —
  the solver, translated line-for-line: ease-window weight incl. the
  `easeOutStop == 0` viewer quirk (0 for `time > 0`, 1 at `time == 0`);
  POINT pull / PLANE projection (normal from target joint to target
  point, fallback to the negated rotated source offset when degenerate);
  GROUND / unknown-type / chain > 3 / unreachable skipped; chain
  shear toward the goal, viewer verlet relaxation (`JOINT_LENGTH_K`
  0.7, max 20 iterations, early exit when every acceleration is below
  `0.0005^2`); shortest-arc fixups root-down; end joint keeps its
  pre-solve world orientation; `chainLength == 0` positional move in
  parent space; partial weight blends via `MacSlerpQuat.nlerp`
  (cycle 133, the trunk `KeyframeAnim.nlerpQuat` mirror).
- Stateless first cut, deviations carried verbatim from the trunk
  KDoc (see the file header): reachability weight applied immediately
  instead of the viewer's per-frame `mWeight` lerp; no `mPositions` /
  `mFixupDistanceRMS` smoothing; iteration count always ≤ 20 (viewer
  scales 1..20 by pixel area); velocities start at zero (viewer's are
  uninitialised stack memory on frame one); any rig joint may be a
  chain joint (viewer requires a joint-motion track); `chainLength ==
  0` moves the source joint itself (viewer moves the END joint with
  POS usage — the two agree on the source point's world delta).

## What is spec, not code (seams for the future macOS player)

macOS has no local `.anim` player, rig, or renderer anim path yet —
the base owns playback and this shell consumes poses through the base
`JointPose` (`AnimeshSessionAdapter.swift`). The trunk's other three
files therefore land here as exact seam specs, not as code. The future
macOS player / rig / renderer must adopt these names:

1. **Player collection** (`AnimationPlayer.kt` +9): the player's
   `evaluate` collects live animations' constraints into the blended
   pose — `MacBlendedPose.constraints: [MacAnimConstraints.
   ConstraintApplication]`, built as `live.flatMap { s ->
   s.anim.constraints.map { ConstraintApplication(it, s.sampleTime) }
   }`. Empty when no live animation carries one.
2. **Rig solve-after-FK** (`AvatarRig.kt` +61/−25): the rig's
   `computePose` computes per-joint local offsets once (rest + shape
   morph + `.anim` position tracks, scaled), runs FK, then — when the
   blended pose carries constraints — calls `MacAnimConstraints.apply`
   with a `forwardKinematics` closure that re-runs FK for new
   rotations / extra positions (called after each joint fixup so the
   next fixup sees live values, exactly as the viewer's live joints
   do), and re-runs FK once more with the solved rotations/positions.
3. **Renderer non-null** (`AvatarRenderer.kt` +3/−1): a
   constraints-only pose (no joint tracks) still counts — the
   renderer returns the pose when `rotations`, `positions`, or
   `constraints` is non-empty, instead of returning nil for an
   empty rotations + positions map.
4. **Decoder record** (trunk test `decoderReadsOneConstraintRecord`):
   the 86-byte constraint record (`count s32`, then per record:
   chain length u8, type u8, source volume 16 bytes, source offset
   3×f32, target volume 16 bytes, target offset 3×f32, target dir
   3×f32, ease windows 4×f32) has no macOS decoder half yet — it is
   a seam test for the future macOS `.anim` decoder, not silently
   dropped. The trunk pins: chain 2, PLANE, `L_HAND` → `R_HAND`,
   source offset (0.01, 0.05, 0), target offset (0.01, −0.05, 0),
   target dir (0, 0, 1), ease (0, 1, 9, 10).

## Test vectors (trunk `AnimConstraintsTest`, 12 tests)

9 solver tests verified numerically by the cycle-175 vectors (Python
transliteration of `AnimConstraints.swift`, f32-rounded, against the
trunk's numbers — see `docs/MIRROR-CYCLE-175.md` for the run):

| # | Trunk test | Pinned numbers |
|---|---|---|
| T1 | `constraintWeightFollowsEaseWindows` | ease (1,2,8,9): w(0.5)=0, w(1.5)=0.5, w(5)=1, w(8.5)=0.5, w(9.5)=0 |
| T2 | `constraintWeightEaseOutStopZeroMatchesViewerQuirk` | ease all 0: w(0.5)=0, w(0)=1 |
| T3 | `shortestArcQuarterTurnAboutZ` | q.z=q.w=0.70710677; q·(1,0,0)=(0,1,0) |
| T4 | `shortestArcParallelAndOpposite` | parallel → identity; opposite maps (1,0,0)→(−1,0,0) |
| T5 | `chainConstraintRotatesRootAndPreservesEndOrientation` | root R rot z=w=0.70710677; end A rot z=−0.70710677, w=0.70710677; A world rot stays identity; B ends √2 from target (0,2,0) |
| T6 | `chainLengthZeroMovesSourceJointByExactDelta` | positions["A"]=(1,0,0); rotations empty |
| T7 | `chainLengthZeroDeltaIsConvertedToParentSpace` | R +90° about Z: positions["A"]=(1,0,0); A lands at (0,2,0) |
| T8 | `unreachableTargetAppliesNothing` | target 10 m away, chain 3 m: rotations + positions empty |
| T9 | `invalidConstraintsAreSkipped` | unknown source/target, type 2, chain 4, GROUND, weight-0: all empty |

3 tests are seams, not runnable on macOS yet:

| # | Trunk test | Why a seam |
|---|---|---|
| S1 | `decoderReadsOneConstraintRecord` | No macOS `.anim` decoder yet (see §4 above). |
| S2 | `playerCollectsLiveConstraintsWithSampleTime` | No macOS player yet (see §1 above). |
| S3 | `computePoseMovesConstrainedHandTowardTarget` | No macOS rig yet (see §2 above); needs the real rig's STAND pose. Deterministic re-run pin stands for the future rig. |

## macOS parameters

This is shell-side pure Swift — no window, no view, no menu-bar
surface, no entitlements, no file access. The solver runs on the same
thread the future rig's FK runs on (main thread, per the D142.9
renderer rule); it opens no window and takes no input. The iOS shell
translates the same trunk commit into its own parameters; this file
does not copy it.

## Math note (pre-existing target break, not this cycle's)

mac-seed carries TWO top-level `MacVec3` / `MacQuat` definitions
(`CameraPresets.swift`: `dot` / `cross` / `length` / `normalized` /
`rotate`, no quat product/inverse; `Poser.swift`: Hamilton product /
`inversed()`, no `dot` / `cross` / `length` / `normalized` /
`rotate`). The app target therefore has a pre-existing
duplicate-definition break (mac loop owns it; same class as the
F651.12 `chromePlacementFor` error). `AnimConstraints.swift` adds no
new type and depends on neither definition alone: every op it needs
is a private static helper built only on component access, the
memberwise inits, `.zero` / `.identity`, and the `+` / `-` / `*
scalar` operators both definitions provide. The one external call is
`MacSlerpQuat.nlerp` (cycle 133).

## Verification status

- Trunk files re-read from remote commit `e62cc9fb` via the GitHub
  API (`gh_commit.py` + contents API): `AnimConstraints.kt` (332
  lines), `AnimConstraintsTest.kt` (324 lines), `AnimDecoder.kt`
  (`AnimConstraint` definition), and the compare diff for
  `AvatarRig.kt` / `AnimationPlayer.kt` / `AvatarRenderer.kt`.
- 9/9 solver vectors pass against the trunk's numbers (cycle-175
  vectors run, `/tmp` — no per-cycle script file, per the fixed-name
  rule; the run output is recorded in `docs/MIRROR-CYCLE-175.md`).
- Structural: brace/paren balance on `AnimConstraints.swift`;
  pbxproj referential validation (new `...132` build-file + file-ref
  + group child + Sources entry, all four consistent, no ID clash).
- NOT verified: no Xcode here — no Swift compile, no Appetize run.
  Apple proof pending. The app target's pre-existing
  duplicate-`MacQuat`/`MacVec3` break means a full-target compile
  would fail before reaching this file; the vectors harness compiles
  the single-definition subset (`AnimConstraints.swift` +
  `CameraPresets.swift` + `MacSlerpQuat.swift`).
- OpenSim leg: grid answering (see cycle record).
