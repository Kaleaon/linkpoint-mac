# Mirror cycle 435 (macOS) — offload/index PredictiveTexturePreloader

Target: Android PR77 merge `74c8420eb8b5c0303100fd5f3fb90d590f748a28`
(parents c3eb5403+ff4bd2cf, 11 files +930/-163, read exactly via
PAT gh.py GH_LIMIT=1000000, STATUS 200). Disk 67 GB. Base untouched
(U-67 in flight; core is base-candidate).

## Contract (PR77, exact bounded chunk)

- Preloader off UI thread: stateLock-guarded motion/throttle
  (240 ms, halved when speed >=1.5 m/s or turn dot <0.992),
  spatially indexed candidates (avatars bucket, body
  attachments, octree near-halo/outer/look-ahead union deduped),
  top-K cutoff dropping distant MIN_PRELOAD_MIP_DIM (32)
  candidates scoring worse than K-th best.
- FrustumCuller flat planeData + xyz sphere test; SceneStore
  BFS lazy next-frontier; SpatialOctree maxReach =
  maxDistance + radius (no per-entry sqrt).
- Shell: BackgroundFramePrepWorker.schedulePredictivePreload
  drops overlaps, pumpAsyncStreams, queued ids FIFO cap 128,
  drain/clear, invalidate/shutdown clear; renderers schedule
  at most every 100 ms when budget allows, drain warm queue,
  clear on disable; GpuTextures/Gles residentFull concurrent
  set, thread-safe isResidentFull, preview mips excluded,
  evict/clear removes.

## Landed (macOS translation)

- `MacPredictiveTexturePreloader.swift`: NSLock state,
  indexed-candidate protocol defaults (snapshot fallback),
  top-K cutoff, flat planeData + xyz intersectsSphere.
- `MacSceneIndex.swift`: MacPredictiveScene conformance via
  avatars/bodyAttachmentsOf/octree query; lazy BFS frontier.
- `MacSpatialOctree.swift`: maxReach without sqrt.
- `MacBackgroundFramePrepWorker.swift`: schedulePredictivePreload
  (drop-overlap, pump, FIFO 128, drain/clear, await-idle,
  pinnedVectors435), invalidate/shutdown clear.
- `MacAdaptiveOptimizationSettings.swift`: adapter owns
  preloader, schedulePredictivePreloadIfDue (budget +
  100 ms gate, Low Power Mode battery saver, drain),
  setPredictivePreloadingEnabled clears queue. macOS
  parameters: menu-bar Settings/multi-window shell, mouse+
  keyboard; no iOS/Android shell copied.
- `TextureEviction.swift`: GpuTextureCache resident-full
  NSLock set, nonisolated isResidentFull/markResidentFull,
  admit(isPreviewMip:), remove/evict/reset clear.

No Metal world view exists yet, so adapter/worker is the
live seam; frame loop calls schedulePredictivePreloadIfDue
when it lands. Honestly labelled, not faked parity.

## Verification

- swift_balance ([],0) x6 via vectors.py import.
- Python mirror vectors pass (FIFO 128: first 2, last 129).
- No Xcode — Apple proof pending, UNVERIFIED-ON-APPLE.
  Android benchmark (<1 ms median at 5,292/15,000 objects)
  not reproduced on macOS.

## Catch-up (base-candidate, U-67)

- Base adoption of preloader/index; Metal world-view frame
  loop wiring (pose/aspect/fetcher/resident check/warm
  queue), Xcode compile + on-device frame-cost measure.

Landed: remote `18e00a94fefec25911e0e3e54a2fb2d092d141b7`
(parent `2fb596a0efa30f18e274ace68d54be8646b656ab`, tree
`015f2acced6c4de1ee07186e83935f3cbe01d002` == local tree),
verified by commit readback (7 files).
