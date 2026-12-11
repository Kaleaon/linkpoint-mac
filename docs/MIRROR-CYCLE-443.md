# Mirror cycle 443 (macOS) — PR66 SceneStore dirty scans / motion split

Target: Android PR66 merge `43b637ee46a85ad5c50da21acb7c89cdeb6f6890`
(parents e46dd861 + 0f909b94, 15 files +835/-57). Extracted via PAT
(gh_commit + full patch read). PR77 delta (cycle 435) not re-mirrored.
Base untouched (U-67).

## Landed (live-wired into existing macOS surfaces)
- `MacSceneIndex`: `structuralVersion` (topology/appearance/media/
  override/texture-bearing only; texture-free motion bumps `version`
  alone), dirty media/water sets with drain/requeue/`markAllMediaDirty`,
  killed-fullId set (remove + fullId replacement), bounded motion
  queues per consumer (cap 2,048, overflow → full sync, independent
  drains), `applyMotion(texturesChanged:)` queueing root+descendants
  depth < 8, attachment-link water-dirty descendant walk depth < 8.
  Consumers translated to macOS parameters: Filament-Metal frame loop
  + background prep (Android GLES arm has no macOS counterpart).
- `MacSceneObject`: additive `mediaVersion` / `text` (defaulted).
- `MacPredictiveScene.structuralVersion` (default = `version`);
  `MacBackgroundFramePrepWorker` freshness and
  `MacBackgroundAssetCache` prefetch poll now key on structural.
- `MacWaterPrimTracker.removeAll` + adapter `removeAll(killed:)`,
  `MacObjectMediaSessionAdapter.pruneKilled` — O(k) killed prunes,
  no scene scan.
- `MacSceneDirtyScans.swift` policy pin for renderer arms with no
  live macOS drawn registry yet: frame action (overflow/structural/
  force/stale → full sync, else motion patch O(k), else idle),
  LOD factor floor 0.25, retained-cache cadence 200 ms, transparent
  alpha < 0.98 / mask cutoff 0.5, min mesh radius 0.5, bounded-batch
  requeue-never-drop. Test vectors alongside; pbxproj IDs …180/…181
  (unique; known duplicate …12E untouched).

## Verification
- swift_balance via vectors.py import on all touched Swift files.
- Python mirror vectors (queue cap/overflow, structural split,
  dirty recording, batch requeue, frame action).
- Apple proof pending — no Xcode compile on this VM. No live
  Filament-Metal drawn registry patches transforms yet; session
  ingestion does not call applyMotion/drains yet.

## Catch-up
- G-443-1: wire drainMotionDirty + patchMovedDrawnTransforms into
  the real Filament-Metal frame loop when a drawn registry lands;
  posesAlreadyUpdated guard with it.
- G-443-2: session ingestion calls applyMotion + dirty/killed
  drains (media cap arrival → markAllMediaDirty; BoM self-attachment
  view keys on structuralVersion).
- G-443-3: Xcode/device proof.
- G-443-4: base untouched (U-67).

Remote: e2c168372f9fda09bbd7b5a54e720f5a714f0563, tree 09743bd24a0bcc48bfcc5db6e2acd4d60b59850d (verified equal local/remote, parent dba0c8ab; pbxproj blob readback 8 MacSceneDirtyScans lines).
