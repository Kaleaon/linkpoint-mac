# Mirror cycle 119 — macOS — Per-eye refraction pass for the stereoscopic preview

Cycle 119, 2026-12-03 ~20:40 CST. Target: Android `e5839404`
— "feat(water): per-eye refraction pass for the
stereoscopic preview" (parent `11b5e5d2`, tree
`f368666b`, committed 2026-12-04T01:48:08Z =
19:48:08 CST Dec 3; 3 files +88/−18), read in full
from the GitHub API by the macOS leg itself — never
briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c119-ref-android/`
(commit JSON `commit-e5839404.json`,
`RefractionPass-e5839404.kt` blob `887c04e0`
(5,157 B), `WorldRenderer-e5839404.kt` blob
`5baee35d` (148,701 B), `water-e5839404.mat` blob
`7c2c0a51` (27,342 B) — all three blob SHAs
recomputed and matching the API-reported file list;
the parent blobs proving the per-eye hunks are new
are in the same dir (`parent-RefractionPass.kt`
`09b1d311` (5,052 B), `parent-WorldRenderer.kt`
`69e63ee2` (144,562 B), `water-11b5e5d2.mat`
`5570e66d` (27,281 B) — also SHA-verified; none
carries a `refractionPassLeft` /
`refractionPassRight` / `bindWaterRefractionMap`
reference, and the parent water.mat still carries
the stale stereo comment the trunk corrects here).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the PER-EYE
REFRACTION PORT: two per-eye passes (left/right)
sharing the mono pass's scene and camera, resized to
the eye viewports, rendered + bound per eye in the
stereo branch; a null eye texture leaves the bind
alone; leaving stereo restores the mono texture; the
cubemap capture still samples the mono texture. This
chunk CLOSES O118.3 and the per-eye half of O117.2.
It does NOT touch base-seed (U-67 in flight there;
Session 2 flag stands) and makes NO WORK-QUEUE
claim — no base work (trunk `world/`, not base
commonMain).

Starting head: local mac-seed HEAD `e824f17` (tree
`d248e4df` == remote head `828ff6a7`'s tree — the
local chain recreates the remote chain's content;
remote head re-read fresh immediately before the
push, still `828ff6a7`).

## What landed

- `Linkpoint/MacStereoRefractionPass.swift` (new) —
  `MacStereoEye` + `MacStereoRefractionPassBackendFactory`
  + `MacStereoRefractionPasses` (two per-eye
  `MacRefractionPass` instances; eye viewports
  `width / 2` / `width - width / 2`; `render(eye:)`;
  `eyeTexture(_:)`; `destroy()`).
- `Linkpoint/MacRefractionPass.swift` — `texture`
  (new, via backend `refractionTexture()`) + the
  stale-note corrections (the 'unconsumed' paragraph,
  the mono-only frame-loop paragraph, the `render()`
  doc).
- `Linkpoint/MacWaterPrimSessionAdapter.swift` —
  `bindStereoEyeRefractionMap` (nil eye texture
  leaves the bind alone) + `restoreMonoRefractionMap`
  (mono texture restore on leaving stereo) + the
  `syncRefractionMaps` doc correction.
- `Linkpoint/MacEnvironmentRenderer.swift` — the
  header correction (O118.1–O118.3 → O118.1–O118.2).
- `Linkpoint/MacWaterPrimRenderer.swift` — the
  `bindRefractionMap` doc gains the stereo-caller
  sentence.
- `Linkpoint.xcodeproj/project.pbxproj` — the new
  file registered (`...11A` build + ref).
- `docs/PER-EYE-REFRACTION-MACOS.md` (new) — the
  parity spec (decisions D119-1–D119-10,
  divergences D-119-1–D-119-6, findings
  F119.1–F119.12, base follow-up BF-119-1, open
  items O119.1–O119.4).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-119 section.
- `docs/RENDER-TARGET-PASS-MACOS.md` — O117.2 closed
  (per-eye half).
- README — the cycle-119 sentence.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py`
  extended in place with Part AJ (cycle 119) — no
  per-cycle vectors file created. Run standalone (the
  exact Part AJ code, through a throwaway harness
  supplying the file's own shared helpers — the full
  file still cannot run end-to-end, F112-8): **117
  passed, 0 failed**.
- Balance: the 5 touched Swift files are
  brace/paren/bracket-balanced by the
  strip-comments-and-strings scanner (AJ4).
- pbxproj referentially validated: 190 file refs,
  185 build files, no dangling refs; the new
  `...11A` ids appear exactly 5 times; `...11B`
  unclaimed.
- No Xcode compile — Apple proof pending.
- OpenSim probe: grid answering HTTP 404 on
  127.0.0.1:9000 (AJ6).
- CI on the trunk target `e5839404`: CI #58 +
  Publish #79 success, v2.0.0.79 live 19:58 CST
  (per the coordinator's brief; not re-read here).
- Disk: 53 GB free at cycle start and end — BELOW the
  55 GB floor (source-only, no downloads; already
  reported once — do not re-report).

## Push

- Code commit sha: a638ff5c098ef3a3f89e78b06e39949ec2136e6f (local 7190cb8)
- Record commit sha: 3f4b04eef1bb9ab80ef790144a3ad08fef3909c3 (local b24dac3)

## Open items

- O119.1: live stereo preview — the world view must
  implement the stereo branch (O87-1).
- O119.2: O118.1 — possible double tone-mapping of
  the sample (trunk `.mat` comment — carried, not
  fixed).
- O119.3: O118.2 — the transparent-blend ghost at low
  opacity (trunk `.mat` comment — carried, not
  fixed).
- O119.4: RENDER-TARGET-PASS-MACOS.md O117.1 still
  reads as open though it landed in cycle 118 —
  recorded as a known stale line.
- O117.2: 360° capture half stays open by design
  (the capture samples the mono texture).
- O87-1: Filament world-view wiring (first Xcode
  build, Simulator/device login, renderer remainder).
- macOS cycle-88 record `c40ef47` still stranded
  locally, recovery conditional on Joe's go-ahead.
