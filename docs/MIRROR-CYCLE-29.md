# Mirror cycle 29 — macOS: projection-texture projector pass (E-3 remainder)

**Date:** 2026-12-01 ~06:55–07:20 CST
**Target:** projection-texture projector pass (design §6, E-3
remainder), LANDED in Linkpoint-Android remote main `5831c426`
(local `d4b2c77`, tree `99e6ffba`; sessions 244/245, COMPLETE
~06:45 CST; capture note
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/spot-projector-s244.md`),
TRANSLATED to macOS parameters (never iOS code, never the
Android shapes).
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Shared-core result

NO base work — the projector resolver is shell-side (the trunk
kept it in the Android core, but the macOS shell mirrors trunk
core pieces in Swift; the shared-core half of this target is
nil). base-seed NOT touched (U-65 in flight; Windows-loop
Session 2 flag blocks base-seed ops). NO WORK-QUEUE claim.

## Lock

Apple session 369 COMPLETE 06:22 CST; mirror cycle 28 macOS
COMPLETE ~06:40 CST — clear. Shared Apple STATE.md NOT edited
(the iOS subagent owns it this cycle); this note +
`docs/SPOT-PROJECTOR-MACOS.md` are the macOS cycle record.

## What landed

- `Linkpoint/SpotProjector.swift` (new, pure resolver) —
  `MacSpotProjector` (basis form: origin + orthonormal basis
  right/up/axis + tan(fov/2) + aspect + near/far/range +
  focus/ambiance/projLod + linear colour × alpha + falloff +
  size; `SIMD3<Float>` / `simd_quatf`), `MacProjectedTc`,
  `macProjectorOrigin` / `macProjectorRange` / `macProjectToTc`
  / `macInsideCone` / `macFocusLodFor` / `macDiffuseEdgeFade` /
  `macAmbientRadialFalloff` / `macProjectorLod` /
  `macResolveSpotProjector` / `MacProjectorCandidate` /
  `macSelectBoundProjector`, with the guards: fov/2 coerced into
  the Filament cone range, half-angle capped just below π/2,
  scale components coerced to ≥1e-6, range clamped to ≥1e-3,
  `diffuseEdgeFade` with projLod ≤ 0 / edge ≤ 0 returns 1.0.
  `l_dist` is center-based (`dot(pos − center, axis)`); the
  half-vector direction uses the ORIGIN; distance attenuation
  uses center-based dist.
- Prefetch seam in the same file — `MacProjectionTextureSource`
  protocol (`projectionTextureWidth(for:)` nil while
  downloading/decoding/failed, `noteProjectorTextureUsed` with a
  no-op default) + `macPrefetchProjectorTextures(specs:source:)`
  (residency only, marks used this frame, retries next sync).
  The width-remembering half is an OPEN FLAG: the world-view
  implementation must remember the width alongside the uploaded
  Filament texture — until then the source answers nil and no
  projector binds; the resolver never invents a width.
- `Linkpoint/FilamentLights.swift` — `MacFilamentLightSpec`
  gains `colorA` (= `p.intensity` at resolve) and `lightFalloff`
  (= `p.falloff * macDeferredLightFalloff` at resolve), both
  covered by `==` (matching Android's data-class equality).
- `Linkpoint/PunctualLightSessionAdapter.swift` —
  `spotProjectorCandidates(specs:scales:)` (call AFTER
  `filamentLightSpecsAndShadowWinners` in the same frame — no
  extra fader tick; skips specs with no faded entry, no image,
  or no scale entry, never defaulting a scale).
- `Linkpoint.xcodeproj/project.pbxproj` — `SpotProjector.swift`
  in Sources (build file `...0000003C`, file ref `...0000003D`).
- `docs/SPOT-PROJECTOR-MACOS.md` (new parity doc) + this note.
- FLAG carried over from the s244 capture note: the s238/s241
  `pipeline.cpp` / `llvovolume.cpp` line pins are STRUCK pending
  a re-pinning pass — do NOT cite them; shader pins
  (`spotLightF`, `pointLightF`, `deferredUtil`) and
  `llprimitive.cpp` pins are raw-verified session 244.

## NOT built this cycle

- The material-side `postLighting` term — Android session 246
  is IN FLIGHT on it. Do NOT build it from the s244 capture
  note alone; the material chunk owns the term AND the
  Filament spot-entity suppression together (either half alone
  mis-renders textured spots). Texture V orientation
  unconfirmed on screen; on-screen look unverified; live
  OpenSim proof unattempted.

## Verification

- Test vectors: `hidden_files/test-vectors/cycle29-macos-spot-projector-vectors.py`
  — the 19 Android `SpotProjectorTest` vectors transliterated
  (same hand-computed numbers, same deltas) + macOS
  colorA/lightFalloff, prefetch, bound-selection, and
  adapter-skip checks + source pins + OpenSim liveness:
  **51/51 PASS** (first run 49/51 — two harness-string fixes,
  the Swift was right in both cases).
- Balance + pbxproj: `hidden_files/test-vectors/cycle29-macos-check.py`
  (copy of the cycle-28 check, re-run) — proper mode-stack
  scanner over all 47 Swift files, **0 errors**; pbxproj
  **116 definitions / 116 unique ids, 0 duplicated, 0
  dangling references**; 94 Sources entries, every file on
  disk has a Sources entry and vice versa.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP
  404 = grid listening) — liveness check only. No live login
  leg (Joe-gated). No live projector leg claimed.
- No Xcode compile here — Apple proof pending.

## Push

- Code commit: "Mirror cycle 29: spot projector pass (macOS)" — local `6c7feed`, tree `1492c390`.
- Remote head re-read into a variable immediately before pushing: `766d9dc4` (main), tree `d47e9067` == local parent tree — no clobber.
- Pushed via PAT + Git Database API (`~/workspace/linkpoint-repos-work/push/api_push_linkpoint_mac.py`): 6 blobs, remote tree `1492c390` == local tree, remote commit `e37c79b170a65d8c27d290148ab68085fa5342b4`; ref PATCHed (422 on create first, as expected for an existing branch).
- Remote main re-verified after: head `e37c79b1`, tree `1492c390` == local, parent `766d9dc4` correct.
- Record commit (this note + the Verification/Push fill-in in `docs/SPOT-PROJECTOR-MACOS.md`): local `7703400`, tree `58f0f0da`; remote head re-read before pushing (`e37c79b1`, tree `1492c390` == local parent tree — no clobber); pushed the same way (2 blobs, remote tree `58f0f0da` == local tree), remote commit `7f7fdb204d70eced8dff6dc79dfee766a124306b`; ref PATCHed (422 on create first, as expected). Remote main re-verified after: head `7f7fdb20`, tree `58f0f0da` == local, parent `e37c79b1` correct.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the projector, the spec fields, and
  the adapter seam are structurally valid by the checks above,
  but Xcode itself has not loaded them. First Xcode build must
  confirm: the `LinkpointBase` module name, the `simd_act` /
  `simd_quatf` spellings as used here, the width-remembering
  store against the real Filament texture type, and that
  `SpotProjector.swift` builds in the target. Apple-side status
  UNVERIFIED-ON-APPLE.
- No live session attach, no live projector-texture fetch
  observation, no live bound-projector observation (needs the
  base claim + a live login, Joe-gated).
- The prefetch has never prefetched (no world view yet — the
  per-frame call site is the seam, not a live tick).

## Notes

- Base-seed untouched (U-65 in flight, flag-blocked) — read-only
  reference only. No WORK-QUEUE edit. No §12 open item decided.
- Disk: 54 GB free at start and end (BELOW the 55 GB floor;
  no downloads — source-only work).
- No drift found in the macOS tree this cycle.
- Catch-up: none for macOS this cycle — the projector piece is
  landed. Next mirror target: whatever cycle 30 picks (the
  material-side `postLighting` term, once Android session 246
  lands it).
