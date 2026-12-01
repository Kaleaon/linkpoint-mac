# Mirror cycle 32 — macOS: E-4 water fog

**Date:** 2026-12-01 ~09:37–10:15 CST
**Target:** E-4 underwater/fog (design §6), LANDED in
Linkpoint-Android remote main `06997212` (local `d137723`,
tree `dec335ab`; parent `1840ac32`; Android sessions 247/248,
COMPLETE ~09:06 CST), TRANSLATED to macOS parameters (never
iOS code, never the Android form).
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Shared-core result

NO base work — the fog term lives in the Android trunk
(renderer/materials + core env resolver), not base commonMain;
no base-side export needed. base-seed NOT touched (U-66 in
flight there; a main-agent U-66 core build is actively
running; Windows-loop Session 2 flag blocks base-seed ops).
NO WORK-QUEUE claim.

## Lock

Apple session 377 COMPLETE 09:20 CST; session 378 (U-77
companion) completed during this window — read-only survey
work, no tree writes; mirror cycle 31 macOS LANDED (remote
`8ce8a343`) — clear, no newer Apple session marker at cycle
start. Shared Apple STATE.md NOT edited (the iOS subagent
owns it this cycle); this note +
`docs/WATER-FOG-MACOS.md` are the macOS cycle record.
mac-seed tree was clean at start (HEAD `2a1f058`, tree
`b9035133`).

## What landed

- `Linkpoint/WaterFog.swift` (new, framework-free) —
  `macSrgbToLinear` (the sRGB EOTF, `DynamicSH.srgbToLinear`
  / `srgbF.glsl:26-42`), `MacWaterFog` (the `WaterFog.kt`
  resolver in Double: constants F=0.98, clamp 0.3, height
  20.0, defaults from `Env.DEFAULT_WATER`;
  `cameraUnderWater`, `modifiedWaterFogDensity`,
  `waterFogKS`, `waterFogViewNoClip`, `applyWaterFog`),
  `MacWaterFogParams` (the five uniforms as one value,
  `.default` = `Env.DEFAULT_WATER` with the camera at the
  origin), `macWaterFogParams` (the
  `EnvironmentRenderer.update` half — underwater detection,
  modified density, KS), `macWaterFogUnlit` (the
  `prim_blend.mat` term: gamma pair pow 2.2 / 1/2.2) +
  `macWaterFogPostLighting` (the `prim_lit_mask.mat`
  `postLighting` hook on the linear colour) sharing the
  private `macWaterFogNoClip` core (the identical five
  lines in both `.mat` files), `MacWaterFogBackend`
  (the world view's seam — one call covers the blend +
  masked-lit instances), `MacWaterFogMaterials` (per-session
  holder; `refog` pushes the five uniforms + the live eye
  position; no unbind — the plane gate is the off switch;
  `reset()` drops only the stored copy).
- `Linkpoint/PunctualLightSessionAdapter.swift` —
  `waterFogParams(...)` (new per-frame builder): the
  session/light-sync entry point the world view calls once
  per rendered frame — alongside
  `filamentLightSpecsShadowWinnersAndProjector`, from the
  same per-frame call — with the region water settings,
  the scene light direction's z, and the LIVE eye
  position (the focused world view's camera).
- `Linkpoint/Linkpoint.xcodeproj/project.pbxproj` —
  `WaterFog.swift` added (build file
  `A1B2C3D40001000100000050`, file ref
  `A1B2C3D40003000300000051`; fresh ids, verified
  unused before minting).
- `docs/WATER-FOG-MACOS.md` (new parity spec: §1 what E-4
  is, §2 surface table with file:line pins at `d137723`,
  §3 the pinned GLSL term VERBATIM from Android
  `prim_blend.mat` + `prim_lit_mask.mat` — verified
  byte-identical by extraction + diff, four blocks, zero
  differences — §4 params/binding model, §5 hand-computed
  goldens with the arithmetic, §6 macOS parameters, §7
  decisions D-WF-1–7, §8 test vectors A1–A14 / B1–B6 /
  C / D F1–F6 / E, §9 open items O-WF-1–9) + this note
  (`docs/MIRROR-CYCLE-32.md`).
- README status paragraph (cycle-32 water fog).

## Deliberately NOT done

- No `.mat` files in this repo this cycle (D-WF-2): the
  shell has no Filament engine and no world view; copying
  the full `prim_blend.mat` / `prim_lit_mask.mat` would
  claim the whole lit-PBR parity (KHR transforms, sRGB,
  ORM channels) that macOS has not mirrored. The term
  lands as the Swift model + the pinned GLSL in §3; the
  `.mat` sources land with the world-view chunk.
- No `gUnderWaterProgram` surface variant and no PBR glint
  (`blurMultiplier` → roughness, incl. the ×2 bind) — still
  open after E-4, NOT mirrored (pending, not landed).
- No `MIN_DIST_TO_WATER` 0.2 m camera clamp (NOT ported in
  the trunk either); no multi-window multi-camera
  selection (one driving camera per frame — the focused
  view); the environment sync itself does not exist in
  macOS yet (the adapter takes the water settings as plain
  values until it lands).

## Verification

- Test vectors:
  `hidden_files/test-vectors/cycle32-macos-water-fog-vectors.py`
  — **114/114 checks pass**: Part A, the 14
  `WaterFogTest` cases transliterated (goldens within the
  trunk test's 0.002 delta — the exact-EOTF outputs differ
  from the trunk comment's rounded linear values by
  ≤ 0.000021, O-WF-1); Part B, the §3 GLSL blocks
  extracted from the doc and from the trunk `.mat` files
  at `d137723`, diffed — zero differences — the NoClip
  five lines identical in both fogged materials, the
  opaque materials (`prim_lit.mat`, `prim.mat`) carrying
  no fog term; Part C, Swift source pins (constants,
  resolver, params, per-fragment functions, backend,
  holder, adapter method, opaque exclusion); Part D, the
  §5 Float goldens F1–F6 recomputed by an independent
  Python implementation (tolerance 1e-3); Part E, local
  OpenSim answering (HTTP 404 = grid listening). Two
  fixes during the run, both in the vectors script, not
  faked: the doc's §3.1/§3.3 param blocks were missing
  their closing `    ],` line (added to the doc), and the
  script's `mat_slice`/`doc_block` helpers dropped
  leading indent / truncated at the first closing brace
  (fixed in the script).
- Balance + pbxproj:
  `hidden_files/test-vectors/cycle32-macos-check.py` —
  54 Swift files, 0 errors; 130/130 unique ids, 0
  duplicated, 0 dangling, 0 unreferenced; 108 Sources
  entries == files on disk.
- Android source was read at committed HEAD only
  (`d137723`, via `git show` — the working tree is dirty
  with session 249's PBR-glint work, so nothing was read
  from the dirty tree); no Android tree writes, no
  base-seed touches. Disk 54 GB free at start and end
  (BELOW the 55 GB floor; no downloads by this cycle —
  source-only, ~60 KB).

## Push

- Code commit: local `bb198b0`, tree `e47a846d`, remote
  `6d69e72813459d22f2437211522a58496402c83f` (tree `e47a846d`
  == local tree, parent `8ce8a343` — remote head re-read into
  a variable immediately before pushing, remote tree verified
  == local parent tree `b9035133` before pushing; ref
  updated, head + tree + parent re-verified after).
- Record commit (this note + README): local `9753114`,
  tree `b4d8a2cf`, remote
  `273e7bdc63dc47306e388f3e62a6f50474754722`.
- Fill-in commit (record-commit shas): local (sha below),
  remote (sha below).

## PENDING (honest, not faked)

First Xcode build (backend `setParameter` spellings for
the five uniforms, the `.mat` parameter blocks against
§3, framework module name + interop pins, XCFramework
link); the `.mat` sources with the world view; the live
fog leg vs local OpenSim (Joe-gated — camera below the
water plane in a region, blend + masked-lit faces fogged,
opaque faces untouched); the `postLighting` hook order vs
`postLightingColor` (s246 projector term) inside Filament
1.53.4 unpinned; the `gUnderWaterProgram` surface variant
and the PBR glint (pending, not landed); multi-window
multi-camera selection; the environment sync itself
(the adapter takes plain values until it lands).
Apple-side status UNVERIFIED-ON-APPLE.
