# Mirror cycle 442 (macOS) — PR60 evict uploaded CPU copies / stage flips

Target: Android PR60 merge `0cb897023a3392d11f330dcbca6a900cabd64475`
(parents cd40b9cb + f3e0a05f, 12 files +807/-156). Extracted via PAT
(gh_commit/gh_file, diff vs first parent). Not re-mirroring e258-B (427),
PR77 (435), PR58 (439). Base untouched (U-67).

## Landed (live-wired into existing macOS surfaces)
- `MacPriorityTextureLoadQueue`: `remove(id:)`,
  `pollLowestPriority(excludeId:)` (highest tier, farthest distanceSq,
  oldest generation).
- `MacSharedRenderResourcePool`: refcounted backend-swap pin
  (`begin/endBackendSwapPin`, floors at 0), rigged geometry cap
  24 MiB (`defaultMaxRiggedGeometryPoolBytes`),
  `consumeAfterGpuUpload` / `evictUnpinnedTexture` /
  `consumeGeometryAfterGpuUpload(keepCpuFacesForSkinning:)` (packed
  slabs dropped, retained faces bounded to min(geometry, rigged) cap,
  oversize entry dropped whole), `readyForGpuBytes` in stats.
- `MacSharedTextureStreamer`: ready-for-GPU byte accounting
  (default cap 32 MiB), bounded enqueue evicting lowest-priority
  victims from queue + pool (cap floored at pool minimum 1024),
  pump gate (no dispatch at/over cap), `onTextureConsumed`,
  poll/requeue untrack/re-track bytes, clear resets accounting.
- `MacUploadedCpuEviction.swift` policy pin for rules with no live
  macOS upload call site yet: pool decoded copy only while pinned,
  consume full-res only, staging slab (4 KiB/4 MiB/12 MiB) released
  strictly in completion callback (never sync after setImage;
  release+rethrow on throw), static/rigged strides 32/64, uint
  indices iff ES3 && vertexCount > 65535, ushort/joint clamps,
  weight renormalisation (sum > 1e-5 else (1,0,0,0)), bounds padding.
- `MacUploadedCpuEvictionTestVectors.swift`; pbxproj IDs …178/…179
  (unique; known duplicate …12E untouched).

## Verification
- swift_balance ([],0) on all 5 touched Swift files (vectors.py import).
- Python mirror vectors 13/13 PASS (caps, strides, clamps, weights,
  ready-eviction order b→a, pin floor, rigged cap).
- Apple proof pending — no Xcode compile on this VM. No live
  Filament/Metal upload path consumes consume/staging yet.

## Catch-up
- G-442-1: delete cached filamentTopDownLevel0 + scheduleTopDown
  preparation (PR60 removal) once macOS callers move to borrowed
  staging slabs; kept this cycle to avoid breaking existing callers.
- G-442-2: wire consumeAfterGpuUpload / staging-callback release /
  geometry scratch path into the real Filament-Metal upload path.
- G-442-3: Xcode/device proof.
- G-442-4: base untouched (U-67).

Remote: f23e9b0e743817bea754f90920b5cd327080234f, tree 02ad272f5286651c97e5437db3a896bef6c88ee9 (verified equal local/remote, parent d250026a).
