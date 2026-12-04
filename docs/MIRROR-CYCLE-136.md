# Mirror cycle 136 — macOS verification record (memory / texture perf)

Target: "perf: optimize memory management and texture
sampling", LANDED on Kaleaon/Linkpoint-Android remote main
`a3349b9a` (committed 2026-12-04T16:11:19Z = 10:11:19 CST,
parent `8b9d7f38`; coordinator's heads.sh readback
~10:22 CST; re-verified by this leg via the `gh.py` API
route — message, parent, tree, and all 21 files match
the brief). Spec: `docs/MEMORY-PRESSURE-TEXTURE-PERF-MACOS.md`.

## Remote verification (fresh reads, 2026-12-04 ~10:30–10:45 CST)

- macOS remote head at cycle start: `4847c19b` (cycle-133
  record), tree `b3a557959f548a6da217eab6092ce26852e73343`
  == local HEAD `cf91aab` tree — exact match, no drift.
  Re-read fresh immediately before pushing (see below).
- Android `a3349b9a` file list (21 files): manifest
  `largeHeap`, `LinkpointApp` onTrimMemory,
  `ViewerHost.trimMemory` + avatar `requestMip(128)`,
  `EnvironmentRenderer` / `Materials.clampLinearSampler`
  / `WaterPrimRenderer` / `WorldRenderer` surfaceChanged,
  `WaterRefractionMaterialTest` +44, `ViewerSession`
  prefetch + `forEachObject`, `TextureData` +129,
  `CapabilityAssetCache` +65, `AssetFetcher` +72,
  `TextureTest` +46, `SoundFetcher` / `SoundScene`,
  `BackgroundAssetCache`, `DynamicCubemap`, `SceneStore`,
  gradle config-cache, + Joe's bug-report file
  `public/assets/aistudio/linkpoint-bug-6d6e08bb48b02b7682022019_f394fe64.md`
  (NOT mirrored — Joe's report; its OOM is tracked in
  the parity doc, F136.6 / O-136-3).
- Lock: Apple session 585 COMPLETE ~04:57 CST — clear;
  no loop session in flight in the mac-seed tree
  (working tree clean except the 8 pre-existing
  untracked old `docs/MIRROR-CYCLE-*.md` files,
  including the cycle-134 record the cycle-134 leg
  left untracked — left exactly as they are, not this
  cycle's to push). Base-seed untouched (U-67 in
  flight, Windows-loop Session 2 flag blocks
  base-seed ops). Disk 66 GB free — above the 55 GB
  floor. OpenSim up (HTTP 404 probe).

## What landed (macOS parameters throughout)

Code push sha: `67af5e93ede7c328ebef3a45f786a7880aa2a74e`
Local commit: `d969bf4d02c3fa6116ba7b019a48f1cc42723a5e`
Parent: `4847c19b` (re-read fresh before pushing)
Tree: `e01d577202431f4b0f96753e0139bd341ad7764b` (remote tree ==
local tree — verified after the PATCH)

Files:

- `Linkpoint/MacMemoryPressure.swift` (new) —
  DispatchSource memory-pressure source (`.warning` /
  `.critical`), graded trim policy (warning =
  textures + preview mips + raw ring; critical adds
  meshes / materials / sounds), event counting by
  level. NOT the Android lifecycle call, NOT the iOS
  memory-warning path — one source for the whole
  multi-window desktop app.
- `Linkpoint/LinkpointApp.swift` — `@StateObject
  memoryPressure`, started in the launch `.task`
  beside `backgroundAssetCacheEngine.start()`;
  handler purges uploaded textures not used this
  frame.
- `Linkpoint/MacPredictiveTexturePreloader.swift` —
  `MacProgressiveTextureStore.trimMemory()` (preview
  mips + raw-J2K ring, counts returned; `hasFull`
  never touched) + `MacPredictiveScene.forEachObject`
  default implementation (snapshot-backed, so
  existing conformances compile unchanged).
- `Linkpoint/MacBackgroundAssetCache.swift` —
  `MacAvatarPrefetchHooks.requestTextureMip`
  (optional, nil default); `warmTexture` prefers it
  at 128 px, else full `requestTexture`;
  `prefetchAvatarAssets` walks the live scene with
  `forEachObject` instead of `snapshot()`.
- `Linkpoint/MacWaterRefractionContract.swift` —
  `MacRefractionSampler` (`.clampLinear`: linear /
  linear / clamp-to-edge, 1 level) +
  `refractionSampler` pin.
- `Linkpoint/MacEnvironmentRenderer.swift` +
  `Linkpoint/MacWaterPrimRenderer.swift` — both
  backend protocols carry a defaulted `sampler:`
  param; both `uRefractionMap` bind call sites pass
  `.clampLinear` explicitly.
- `Linkpoint/MacRefractionPass.swift` +
  `Linkpoint/MacStereoRefractionPass.swift` —
  resize ordering notes.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` —
  `resizeRefractionPasses(...)`: unbind → mono
  resize → stereo resize → rebind new mono texture.
  The ONLY resize path the world view should call.
- `Linkpoint.xcodeproj/project.pbxproj` — new ids
  `...12B` (build `A1B2C3D4000100010000012B`, ref
  `A1B2C3D4000300030000012B`); next claim block from
  `...12C`.
- `docs/MEMORY-PRESSURE-TEXTURE-PERF-MACOS.md` (new)
  — findings F136.1–F136.6, decisions D-136-1–6,
  open items O-136-1–5, base follow-up.
- `README.md` — one Status paragraph (cycle 136).

NOT landed (recorded, not faked):

- `largeHeap` — no macOS equivalent (no fixed heap
  cap); the answer is releasing buffers.
- Trunk `core/` changes (TextureData /
  CapabilityAssetCache / AssetFetcher / ViewerSession /
  SoundFetcher / SoundScene / BackgroundAssetCache /
  DynamicCubemap / SceneStore) — trunk-vendored core,
  base follow-up for the base sessions (see parity
  doc). No WORK-QUEUE claim made.
- `requestTextureMip` binding to the progressive
  store + store-trim wiring into the pressure
  handler (O-136-1); aggressive-tier mesh / material
  / sound trim (O-136-2 — no decoded cache exists);
  the bug-report file itself (tracked, F136.6).
- The stranded macOS cycle-88 record commit
  `c40ef47` is still NOT pushed and NOT re-reported
  as new — same standing flag, Joe's go-ahead owed.

## Verification

Vectors (ad-hoc checks, no persisted script file —
D-136-6): 24/0/0 tree-mode (23 source / pbx checks
+ OpenSim probe), run before the code commit. Two
first-run failures were harness nits, not file bugs:
the pbx id-uniqueness regex counted list-reference
lines as definitions, and the Sources count matched
both the build-file definitions and the phase-list
lines (202 + 202 = 404); corrected checks re-run
ALL PASS (412 unique definitions: 410 at HEAD + 2
new; Sources defs 202 == disk 202; phase entries
202 == disk 202).

- C136-1..C136-18: see the parity doc's Verification
  section for the per-check list.
- OpenSim probe: HTTP 404 (grid listening).
- No Xcode compile — Apple proof pending (O-136-4).
- No live world view — no pixel changes on screen
  until it lands (O87-1, O-136-5).

## Push verification (fill after push)

- Remote head re-read immediately before pushing:
  `4847c19b8a5d5cef86005f4510ff25615d9d6b01`, tree
  `b3a557959f548a6da217eab6092ce26852e73343` == local
  parent tree — gate held, no race.
- Remote commit `67af5e93` created via the Git Database
  API (13 blobs, tree `e01d5772` == local tree, verified
  by the script before committing); ref-create 422
  expected (branch exists), then PATCH 200.
- Remote head after PATCH re-verified: `67af5e93`,
  tree `e01d5772`, parent exactly `4847c19b`.
- `--landed` re-run: all 13 code files' remote blob
  SHAs (from the recursive tree of `e01d5772`, 396
  entries, not truncated) match the local commit
  `d969bf4` exactly — zero mismatches.
- Record commit sha: `d92565d9a7151dca07862beac4cdf88880a24475`
  (filled in the fill commit below).
- Fill commit sha: TBD.
