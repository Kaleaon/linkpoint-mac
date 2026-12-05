# Mirror cycle 178 — macOS leg: flexi normal recompute (Android PR #21)

- **Target:** Android PR #21, merge `81ff505b` ("Fix geometry and
  rendering parity gaps", Aurora Viewer comparison, v2.0.0.95,
  CI #76 + Publish #95 SUCCESS), commits `e278af37` +
  `7b8b9b7e` in Kaleaon/Linkpoint-Android. Read in full from
  `gh.py` (the local Android tree does not contain `81ff505b`).
- **Result: LANDED** (code + record; see push shas below).
- **Date:** 2026-12-05 ~13:07–13:40 CST.
- **STATE.md:** NOT edited — the shared Apple STATE.md's last
  marker is Session 665 COMPLETE ~13:02 CST (Appetize run 141
  GREEN, `init(truncating:)` fix landed as `b0968763`); the lock
  did not apply and no 20-min Apple loop session was in flight
  at cycle start. This file is the macOS leg's record. Base-seed
  untouched (no shared-core part — the geometry rules land in
  base, not here; no WORK-QUEUE claim). The stranded macOS
  cycle-88 record commit `c40ef47` was NOT pushed (needs Joe's
  go-ahead on the flagged fetch; not re-asked, not re-reported
  as new).

## Files landed

- `Linkpoint/MacFlexiblePrimNormals.swift` (new) — the flexi
  normal recompute as a pure Swift function
  (`MacFlexiblePrimNormals.recomputeNormals`, D178-1..3):
  area-weighted face normals from the deformed triangles,
  normalised, 1e-12 degenerate fallback to the old normal
  (missing entry defaults to (0, 0, 1)).
- `Linkpoint/MacWaterPrim.swift` — doc comment only:
  "0x30 circle2 (sphere-like)" → "0x30 alternating circle2"
  (D178-5, matching `Objects.kt`).
- `Linkpoint.xcodeproj/project.pbxproj` — new file ids
  `...134` (build-file twice, file-ref thrice; max before
  this leg was `...133`, MacRenderBackend; O144-1 `...12E`
  collision untouched; next claim stays `0x135`).
- `docs/FLEXIBLE-PRIM-NORMALS-MACOS.md` (new) — parity spec
  (decisions D178-1..8, vectors V178-1..8, findings F178-1..4,
  open items O178-1..3).
- `docs/MIRROR-CYCLE-178.md` (this file) — cycle record.
- `README.md` — cycle-178 status line.
- `~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/vectors.py`
  (outside the repo) — R60 tree + landed + dispatch +
  summary label. Shared file: the parallel cycle-178 iOS
  leg owns R60i in the same file (its functions intact, no
  name collided; F144.2 pattern).

## Trunk source (re-read from the committed remote commits, not briefed)

- `DynamicPrimEffects.kt` (+37/−1, `e278af37`): after the flexi
  bend, per-vertex normals are recomputed from the deformed
  triangles (cross-product face normals accumulated per vertex,
  normalised; degenerate vertices fall back to the old normal,
  normalised, missing entry (0, 0, 1)); `MeshFace` now carries
  `outNormals` instead of `face.normals`.
- `ViewerParityTest.kt` (+7): flex assertions — deformed normals
  differ from the input normals and every recomputed normal is
  unit length.
- `PrimVolume.kt` (+21/−10): circle2 path (alternating ±0.5
  offsets on even/odd steps), `radiusOffset` interpolation over
  the path, `skew` + `shearX`/`shearY` on circular paths,
  cut half-circle (sphere) profiles now get end caps, stricter
  `closedRing` (radiusOffset/skew/taper/twist ~0, circle2 needs
  `pathScaleX >= 0.99`).
- `Objects.kt` (+1/−1): doc only — 0x30 is "alternating
  circle2".
- `AvatarRig.kt` (+4/−4): unknown/custom joints fall back to
  the pelvis while retaining their inverse-bind transform
  (`mul4(inverseBind[j], bindShape)` then `mul4(pelvis, …)`),
  so vertices stay in the authored bind pose.
- `GlesShaderLibrary.kt` (+18/−5, +4/−4 in `7b8b9b7e`):
  `transformNormal` (inverse-transpose via cross products,
  determinant sign) in the GLES 2/3 lit + rigged shaders.
- `PrimVolumeTest.kt` (+27, +3/−2 in `7b8b9b7e`): circle2
  alternation bounds, radiusOffset/skew/shear, cut-sphere end
  caps. `RiggedMeshTest.kt` (+26): unknown-joint fallback
  retains its inverse-bind transform. `GlesEngineTest.kt`
  (+12): lit shaders use inverse-transpose normals on both ES
  versions.
- s460 water-track audit (Android goal `hidden_files/
  s460-pr21-water-audit.md`, read-only): NO `Water*` file
  touched; the flexi recompute is compatible with the water
  surface normal-z > 0.5 rule.

## What did NOT land here (and why)

- **PrimVolume path rules — base-owned.** The shell has no
  `PrimVolume.build` (WATER-PRIMS-MACOS.md: the real mesh comes
  from the base); the circle2 / radiusOffset / skew / shear /
  cut-sphere-cap rules land in base, not here. The shell's only
  path-rule surface, `isUntorturedBox`, already requires exact
  defaults (line path, radiusOffset/skew/taper/twist zero), so
  PR #21 changes nothing there (D178-6, F178-4).
- **GLES inverse-transpose shaders — no macOS counterpart.**
  No shader source exists in the macOS shell (no `.metal`
  files, no `mat3` normal transform anywhere; the Filament
  world view has not landed). The rule already lives where the
  shell has normals: the water decision's "scaled normal"
  (inverse-transpose of the diagonal scale) — verified-already
  (D178-7, F178-2).
- **AvatarRig unknown-joint fallback — base-owned.** The shell
  has no `MeshSkinner.palette` runtime (diagnostics only
  inspects `inverseBind` determinants). The rule is recorded
  in the spec (D178-8, O178-3) for when a shell skinner lands.

## Verification

- R60 tree-mode run: **13/0/0** (targeted run of the new
  function in the fixed `vectors.py`; the full-suite run
  follows the fill push — see below).
- Swift balance clean on both touched Swift files (fixed
  scanner, depth 0) — via R60.
- Remote heads re-read fresh immediately before pushing
  (gh.py): mac `ddb58efd` (tree `ea5109e2` == local parent
  tree) at push-gate time; Android `81ff505b` confirmed as
  the target.
- Disk 59 GB free — above the 55 GB floor; no downloads,
  no localhost servers opened (nothing to bind; 18777 not
  needed this cycle). No live login; no OpenSim leg needed
  (no network leg in this chunk).

## What could NOT be verified

- No Xcode here — no Swift compile, no test run here.
  Apple proof pending (O178-1).
- No live Metal-device run: the recompute is pure math
  (pinned by Python-mirror goldens), not a device read
  (O178-2).
- The flexi deform consumer does not exist yet in the shell:
  `recomputeNormals` is the rule the deform will call, not a
  wired-in call site (O178-2).

## Push

- Remote mac head re-read fresh immediately before pushing:
  `ddb58efd` (tree `ea5109e2` == local parent tree
  `8a4e9f9`, unchanged).
- Code commit: local `7e46193a3fab5b42fe6199732ddf85f5e726a245` → remote `c46032fc5e62725eafe4931ac6d69159cec273db`
  (tree `ccecb2ae03dd27ad50b1111456ca883f51dfa5e5` == local tree, parent exactly `ddb58efd9e2f0ccea6b68cc0354a55167bddafbb`,
  patch_ref 200, readback confirms sha/tree/parent/message).
- Record commit: local `b6f0c040f8f67d62c802c98ad3f177160ea9ef3d` → remote `1e8084bba0990f8b061311c9d752ff7a847bf2a5`
  (tree `94281023ed98e4382a1b8bb7b0937cb609953e1e` == local tree, parent exactly `c46032fc5e62725eafe4931ac6d69159cec273db`,
  patch_ref 200, readback confirms sha/tree/parent/message).
- Fill commit: local TBD → remote TBD
  (tree TBD == local tree, parent exactly TBD,
  patch_ref 200, readback confirms sha/tree/parent/message).
