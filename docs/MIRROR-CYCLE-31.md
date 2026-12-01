# Mirror cycle 31 — macOS: E-3 material pass (postLighting term + spot-entity suppression)

**Date:** 2026-12-01 ~08:31–09:00 CST
**Target:** E-3 material pass (design §6), LANDED in
Linkpoint-Android remote main `1840ac32` (local `6175a1d`,
tree `6fe3c806`; session 246 COMPLETE ~07:12 CST),
TRANSLATED to macOS parameters (never iOS code, never the
Android form).
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Shared-core result

NO base work — the material pass lives in the Android trunk
(renderer/materials), not base commonMain; no base-side
export needed. base-seed NOT touched (U-66 claim `d865c2c2`
in flight there; a main-agent U-66 core build is actively
running; Windows-loop Session 2 flag blocks base-seed ops).
NO WORK-QUEUE claim.

## Lock

Apple session 371 COMPLETE 07:22 CST; mirror cycle 30 iOS
COMPLETE 07:41 CST; mirror cycle 30 macOS LANDED (remote
`d08023d8`) — clear, no newer session marker at cycle
start. Shared Apple STATE.md NOT edited (the iOS subagent
owns it this cycle); this note +
`docs/PROJECTOR-MATERIAL-MACOS.md` are the macOS cycle
record. mac-seed tree was clean at start (HEAD `8491aed`,
tree `3f9cc666`).

## What landed

- `Linkpoint/ProjectorMaterial.swift` (new,
  framework-free) — `MacProjectorMaterialParams` (the 18
  projector uniforms as one value; `useProjector` is a
  built-value flag, always 1.0 when bound; `shadow`
  always 1.0; `texture` the bound projection texture's
  asset id), `macProjectorMaterialParams(projector:texture:)`
  (nil in → nil out; colour = linear colour × alpha),
  `macProjectorPostLighting(params:worldPos:normal:baseColor:diffuseSample:ambianceSample:)`
  (the per-fragment term — reads the params exactly as
  the shader reads its uniforms; reuses cycle-29
  `macFocusLodFor` / `macDiffuseEdgeFade` /
  `macAmbientRadialFalloff`; returns `.zero` outside the
  influence; takes DECODED samples — the decode is a
  `.mat`-text pin, not a Swift one),
  `MacProjectorMaterialBackend` (the world view's seam —
  one call covers the lit + lit-masked instances),
  `MacLitProjectorMaterials` (per-session binding holder;
  `reproject` builds the params so the call site cannot
  bind a projector to a different texture; nil unbinds;
  `reset()` clears without touching the backend's
  instances).
- `Linkpoint/FilamentLights.swift` —
  `MacFilamentLightSync.sync` gains `suppressedLocalId:
  Int64? = nil` (defaulted — existing callers
  unchanged): a suppressed spec is skipped BEFORE
  `keep.insert`, so the stale sweep destroys any entity
  it had (the Android `syncLights` `continue`).
- `Linkpoint/PunctualLightSessionAdapter.swift` —
  `filamentLightSpecsShadowWinnersAndProjector(...)`
  (new combined per-frame call): ONE fader tick, then
  candidates → prefetch → select → winners from the
  specs MINUS the bound id; returns (specs,
  shadowWinners, projector, projectorTexture). The old
  two-call shape is kept for inspection but must not be
  used on the live path (two calls = 2× fade advance).
- `Linkpoint/TextureEviction.swift` —
  `GpuTextureCache` remembers each held texture's
  decoded width at admit time (`widthsById`,
  `admit(id:bytes:width:)` — width defaults to nil so
  existing callers are unchanged;
  `projectionTextureWidth(for:)` is the half the world
  view's `MacProjectionTextureSource` reads). A re-admit
  without a width DROPS the remembered one (fail
  closed); every removal path drops the width with the
  texture (`remove` / private `evict` / `reset`). This
  closes the cycle-29 open flag (width-remembering half).
- `Linkpoint/SpotProjector.swift` — header comment
  updated: the "NOT this chunk" block (material term +
  width memory) is now landed; the file's own resolver /
  prefetch seam are unchanged.
- `Linkpoint/Linkpoint.xcodeproj/project.pbxproj` —
  `ProjectorMaterial.swift` added (build file
  `A1B2C3D40001000100000048`, file ref
  `A1B2C3D40003000300000049`; fresh ids, verified
  unused before minting).
- `docs/PROJECTOR-MATERIAL-MACOS.md` (new parity spec:
  §2 mapping table, §3 the pinned GLSL term VERBATIM
  from Android `prim_lit.mat` — verified byte-identical
  by extraction + diff, 83 lines, zero differences — the
  masked sibling carries the identical term, §4
  params/binding model, §5 hand-computed goldens with
  the arithmetic, §6 suppression + shadow slots, §7
  cache width memory, §8 decisions D-PM-1–8, §9 test
  vectors T1–T20, §10 open items) + this note
  (`docs/MIRROR-CYCLE-31.md`).
- README status paragraph (cycle-31 material pass).

## Deliberately NOT done

- No `.mat` files in this repo this cycle (D-PM-2): the
  shell has no Filament engine and no world view; copying
  the full `prim_lit.mat` / `prim_lit_mask.mat` would
  claim the whole lit-PBR parity (KHR transforms, sRGB,
  ORM channels) that macOS has not mirrored. The term
  lands as the Swift model + the pinned GLSL in §3; the
  `.mat` sources land with the world-view chunk.
- No specular lobe (the viewer's pbrPunctual specular has
  no forward analogue here yet); no shadow map for the
  bound projector (`uProjShadow` always 1.0); single
  projector only; texture V orientation unconfirmed.
- `GpuTextureCache` does NOT itself conform to
  `MacProjectionTextureSource` (it is `@MainActor` and the
  protocol is non-isolated): the world view's source
  implementation reads `cache.projectionTextureWidth(for:)`
  from the main actor. The memory half is what landed
  here; the one-line adapter is the world view's.

## Verification

- Test vectors:
  `hidden_files/test-vectors/cycle31-macos-projector-material-vectors.py`
  — **68/68 checks pass**: Part A, the 6
  `ProjectorSelectTest` cases transliterated (one fix
  during the run: A6 needed a 1e-5 tolerance — float64
  `tan(π/4)` is 0.9999999999999999, so the resolved
  origin z is −0.9999999999999996, not exactly −1.0;
  the Android test uses the same tolerance); Part B,
  the hand-computed term goldens B1–B6 (§5 arithmetic:
  `distAtten` = (16/33)² × 2 = 512/1089 ≈ 0.470156;
  B1 Nl=1 diffuse (0.194552, 0.048638, 0.012159),
  ambiance capped to 0; B2 Nl=0 ambiance (0.072957,
  0.018239, 0.004560); B3–B5 outside-influence zeroes;
  B6 off-axis both terms (0.195199, 0.048800,
  0.012200)); B7 focus-ramp lod 8/3; B8 edge fade 1
  on-axis; B9 shadow scales the diffuse only
  (spotLightF:319 vs :330); B10 decode is a `.mat`-text
  pin; Part C params-builder pins (18 uniforms, nil
  rules, shadow 1.0, colour × alpha, unbind, backend
  covers lit + lit-masked); Part D suppression pins
  (sync skip + stale sweep + adapter filter + frame
  model + one-fader-tick); Part E cache width lifecycle
  (admit / re-admit-drops / remove / evict model);
  Part F local OpenSim answering (HTTP 404 = grid
  listening). One fix during the run: the D pin string
  spanned a line break in the Swift comment — the
  check now matches the unbroken substring.
- Balance + pbxproj:
  `hidden_files/test-vectors/cycle31-macos-check.py` —
  53 Swift files, 0 errors; 128/128 unique ids, 0
  duplicated, 0 dangling, 0 unreferenced; 106 Sources
  entries == files on disk.
- GLSL pin: the §3 term extracted from the doc and from
  Android `prim_lit.mat` (committed HEAD `6175a1d`,
  read via `git show` — the working tree is dirty with
  session 248's underwater/fog work, so nothing was
  read from the dirty tree) differ in ZERO lines.
- Android source was read at committed HEAD only
  (`6175a1d`); no Android tree writes, no base-seed
  touches. Disk 54 GB free at start and end (BELOW the
  55 GB floor; no downloads by this cycle — source-only,
  ~40 KB).

## Push

- Code commit: local `c0d14b0`, tree `46dcfe63`, remote
  `b45b9ff150d06e3aab46598ff46f959f90e3dd8e` (tree `46dcfe63`
  == local tree, parent `d08023d8` — remote head re-read into
  a variable immediately before pushing, remote tree verified
  == local parent tree `3f9cc666` before pushing; 422 on ref
  create, PATCHed, status 200; head + tree + parent
  re-verified after).
- Record commit (this note): local `5272b10`, tree
  `8dab5628`, remote
  `bc5c96b71c46e90e2c608c3c1871bc6ee8fc430e` (tree
  `8dab5628` == local tree, parent `b45b9ff1` — remote head
  re-read immediately before pushing, still `b45b9ff1`,
  tree == local parent tree `46dcfe63`; 422 on ref create,
  PATCHed, status 200; head re-verified after).
- Fill-in commit (record-commit shas): local (sha
  below), remote (sha below).
- Remote head re-read into a variable immediately before
  pushing + remote tree verified == local parent tree
  before each push; ref PATCHed (422 on create first, as
  expected for an existing branch); head + tree re-read
  and matched after each push.

## PENDING (honest, not faked)

First Xcode build (backend `setParameter` spellings,
the `.mat` parameter block against §3, the upload path
passing the decoded width into `admit`, framework module
name + interop pins, XCFramework link); the `.mat`
sources with the world view; live projector leg vs local
OpenSim (Joe-gated — a textured spot in-world, the bound
projector's term on a lit face, no double-count);
texture V orientation unconfirmed on screen; the
specular lobe; multi-window multi-camera selection; the
base E-3 port is still the precondition for any live
light leg (the adapter still takes plain-Swift
snapshots). Apple-side status UNVERIFIED-ON-APPLE.
