# Slerp .anim rotation interpolation — macOS

Mirror cycle 133 (Dec 4, 2026). Authority: the trunk commit
`8b9d7f38` ("fix(core): slerp .anim rotation interpolation instead
of nlerp", parent `9ef900e7`, tree `ee81b8c8`, committed
2026-12-04T13:54:23Z = 07:54:23 CST), read in full from the GitHub
API by the macOS leg itself. Blob SHAs verified at that commit:
`AnimDecoder.kt` `336fa52d…`, `AnimationPlayer.kt` `696f625e…`,
`AnimationSlerpTest.kt` `91818305…`. Trunk verification claimed:
`verify-plan.sh` scoped ALL RUNS OK (183 core incl. 7 new + 36
material + 26 app-water = 245) — a trunk claim, not re-run here
(no kotlinc run in this leg; the numbers below are checked by
transliteration, not by executing the trunk tests).

## 1. What changed on the trunk

`KeyframeAnim.sampleRotation` and `AnimationPlayer`'s blend
accumulation used normalized lerp, which is not
constant-angular-velocity like the official viewer's slerp
(`LLKeyframeMotion`). The fix adds `KeyframeAnim.slerpQuat`
(shortest arc, nlerp fallback when near-identical) and uses it at
all three call sites; `nlerpQuat` stays as the fallback only.

## 2. The macOS piece

`Linkpoint/MacSlerpQuat.swift` (new) — `MacSlerpQuat` enum over
`MacQuat` (`CameraPresets.swift`, the mirror of core `Quat`):

- `slerp(_:_:_:)` — trunk `slerpQuat` verbatim. Shortest arc
  (negate `b` when dot < 0); falls back to `nlerp` when dot >
  `1 − 1e-6` (D-SLERP-1: the threshold is pinned, do not retune
  it); theta = acos(dot clamped [−1, 1]); w0 =
  sin((1−t)·theta)/sin(theta); w1 = sin(t·theta)/sin(theta).
- `nlerp(_:_:_:)` — trunk `nlerpQuat` verbatim (antipodal-safe;
  degenerate `len <= 1e-6` → identity).
- `sampleRotation(keys:at:)` — trunk `sampleRotation` verbatim
  (empty → nil; one key / t <= first → first; t >= last → last;
  binary-search bracket; span <= 1e-6 → later key; alpha clamped
  [0, 1]; slerp).
- `blendRotations(_:)` — trunk `AnimationPlayer` accumulation
  verbatim (priority-desc stable sort; acc = identity, remaining
  = 1, totalApplied = 0; take = (weight * remaining) clamped to
  [0, remaining]; first application slerps from identity, later
  ones slerp from acc with ratio = take / (totalApplied + take);
  stop when remaining <= 1e-4; nil when totalApplied <= 1e-4).

SEAM STATUS: macOS has no local `.anim` player yet — the base
owns playback and this shell consumes poses through the base
`JointPose` (`AnimeshSessionAdapter.swift`:77). These are pure
functions the future local player calls; nothing here plays an
animation, drives a session, or touches a live avatar. No player
is faked.

## 3. Discriminator (the numbers that separate slerp from nlerp)

90° turn about Z (`rot90` = (0, 0, 0.70710677, 0.70710677)):

| check | slerp | nlerp (old) |
|---|---|---|
| t = 0.25 | 22.5°: z = 0.19509, w = 0.98079 | ~21.6°: z = 0.18735 |
| t = 0.5 | 45°: z = 0.38268, w = 0.92388 | — |
| t = 0 / 1 | inputs exactly | inputs exactly |
| antipodal (−rot90), t = 0.5 | 45° about +Z (z > 0.3) | long way round |
| near-identical (0.01°), t = 0.5 | finite, unit length, z in (0, 0.001) | — |
| sampleRotation, 2 s span, t = 0.5 s | 22.5° (alpha = 0.25) | — |
| player ease-in blend, weight 0.25 | 22.5° | — |

Tolerances are the trunk's: 1e-3 on z/w, 1e-4 on unit length,
1e-6 on exact zeros. All seven trunk tests
(`AnimationSlerpTest`) are translated in
`cycle133-macos-slerp-vectors.py` T1–T7, plus seam edges T8–T9.

## 4. Deliberately NOT done

- `MacDirectorSampler.nlerp` (`Director.swift`) is untouched:
  it is the Director's own path sampler (mirrors core
  `DirectorSampler.nlerp`), not the `.anim` rotation path.
- No other `nlerp` in the tree was "fixed" — the trunk fix
  touched only `KeyframeAnim` / `AnimationPlayer`.
- No local player, no session wiring, no UI: the seam is the
  whole piece until a player lands.

## 5. Base note (read-only)

Base-seed `KeyframeMotion.kt:163-205` already has both `nlerp`
(the viewer's hybrid: normalized lerp same-hemisphere, `slerp`
when more than 90 degrees apart) and `slerp` (shortest-path,
`nlerpPositive` fallback when dot > 0.9995) — but
`sampleRotation` still calls the hybrid `nlerp`, and base
`AnimationPlayer.kt:67` calls `sampleRotation`. Base therefore
does NOT carry the trunk's exact pre-fix defect (plain nlerp
everywhere); whether base switches `sampleRotation` to pure
slerp is the base loop's call. No base-seed file was touched.

## 6. Decisions

- D-SLERP-1: the `1 − 1e-6` near-identical fallback threshold
  is pinned from the trunk; do not retune it.
- D-SLERP-2: `blendRotations` sorts inside (stable, priority
  desc), mirroring the player's sort — the seam takes
  contributions in any order and reproduces the player's
  observable result, including the stable tie rule.
- D-SLERP-3: `MacQuat` is reused from `CameraPresets.swift` —
  no second quaternion type was introduced.
- D-SLERP-4: the cycle-132 pbxproj repair (F132.1) rides in
  this cycle's push: `MacRefractionToneMapping.swift` was on
  disk but missing from the project (199 Swift file references
  vs 200 Swift files on disk); its entries are added here with
  fresh ids `…129`, alongside the new file's `…12A`.

## 7. Open items

- O-SLERP-1: first Xcode build (Apple proof pending — no Xcode
  here; the `acos`/`sin`/`sqrt` Float overloads and the
  `MacQuat` reuse are first-build pins).
- O-SLERP-2: live `.anim` leg — a local player must land and
  call the seam against a live session; until then no rotation
  on screen changes.
- O-SLERP-3: base `sampleRotation` hybrid-vs-pure-slerp — the
  base loop's call (see §5).
- O-SLERP-4: the trunk's framing ("the official viewer's
  slerp") vs base's framing ("the viewer's `nlerp`" is the
  hybrid) — the two disagree on what the viewer does past 90°;
  reconciling them belongs to the base/trunk side, not this
  shell.

## 8. Verification

`cycle133-macos-slerp-vectors.py` (Apple goal hidden_files):
T1–T7 trunk-test translations, T8 sampleRotation edges, T9
blend edges, T10 source pins, T11 pbxproj (Sources == disk,
ids unique, no dangling), T12 Swift brace balance, T13 local
OpenSim HTTP 404 leg, T14 trunk blob pins. No Xcode compile —
Apple proof pending.
