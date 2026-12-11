# Mirror cycle 427 (macOS) — renderer crash-safety

Target: Android `e2584fd5bd8072965afb53e2838e0ac2734b96fa`
sub-chunk B only (#71 material-destroy re-queue, #51
camera-inside-alpha glass hide, #37/#44/#50 VRAM budget cap,
#50 breadcrumb dedupe + tests), read exactly from the pinned
commit JSON (18 files; B = Materials / WorldRenderer /
SharedRenderResourcePool / AutoBugReporter / ViewerHost
region-distinct + FilamentRendererSafetyTest /
SharedRenderResourcePoolTest). Sub-chunk A landed cycle 426;
C is cycle 428, out of scope. Disk 67 GB free.

## Contract (exact, Android B)

- #71: `MaterialRetirementLogic.reclaimUnused` takes a
  per-item `onDestroy -> Bool`. Handle 0 (already destroyed)
  purges tracking without double-destroy and is not counted;
  a still-active handle stays retired; a refused destroy
  (Filament throws when still bound to a renderable the
  active-set scan missed) keeps the instance retired with
  tracking intact and retries next pass — never crashes the
  frame. `onRemoveRetired` runs only for items actually
  leaving retirement. Refusal warning logs once.
- #51: `CameraInsideAlphaPolicy.shouldHide` — never for
  avatars/attachments; shader paths non-empty, all
  `prim_blend`/`hidden`, at least one `prim_blend`; eye
  transformed into oriented bounds (conjugate rotation),
  inside when |local| <= halfExtents + 0.05 m per axis.
  Hide/restore only on transition.
- VRAM: `effectiveVramBudgetMb` = requested clamped
  64..1024 MB, capped at 40% of heap
  (`heapBytes / 1048576 * 2 / 5`, integer math), floor 64 MB.
  Pool split unchanged (texture half clamp 32..256, geometry
  third clamp 32..192). Android pins: 256 MB on 256 MB heap
  -> 102; 256 on 1024 -> 256; 64 on 128 -> 64; 4096 on
  8192 -> 1024.
- #50: consecutive duplicate breadcrumbs (same category +
  sanitized message) suppressed in the reporter; region
  breadcrumbs distinct on (handle, name), blank names never
  recorded.

## Landed (macOS translation, not a copy)

All in files already in the Xcode project — no pbxproj
change (shared fileRef defect untouched):

- `Linkpoint/MacRenderBackend.swift` (+cycle-427 section):
  `MacRendererSafety427` — generic refused-destroy
  re-queue, log-once latch, camera-inside-alpha policy with
  nested Vec3/Quat (mac-seed already has duplicate top-level
  MacVec3 definitions; not added to), hide/restore
  transition, `effectiveVramBudgetMb`. 18 pinned vectors
  (`MacRendererSafety427TestVectors`), incl. Android's exact
  glass geometry and VRAM pins plus a rotated-bounds case.
  Per-window note: each session window evaluates its own
  camera eye (multi-window desktop parameter).
- `Linkpoint/MacSharedRenderResourcePool.swift`:
  `updateVramBudgetMb` now routes through the cap. macOS has
  no Java heap: basis defaults to physical memory (honest on
  Apple-silicon unified memory, where pools and GPU share
  RAM); discrete-GPU Intel callers pass the Metal device's
  `recommendedMaxWorkingSetSize` (already probed in
  MacRenderBackend) since physical RAM overstates VRAM
  there. The 1024 MB ceiling binds first on any modern Mac;
  the 40% cap bites only under a ~2.5 GB basis.
- `Linkpoint/MacAutoBugReporter.swift`: live
  consecutive-duplicate guard in `recordBreadcrumb`
  (sanitized, 240-char prefix compared, as Android) +
  `MacRegionBreadcrumbGate427` distinct-(handle,name) gate
  with 7 pinned vectors.

## Verification

- swift_balance (vectors.py import) `([], 0)` x3 files.
- Vector math cross-checked in a Python mirror (quat
  rotation, VRAM pins) — Swift vectors pinned, not executed.
- No Xcode/swiftc — Apple proof pending,
  UNVERIFIED-ON-APPLE.
- Live wiring honestly partial: VRAM cap and breadcrumb
  dedupe are live in their existing surfaces; material
  retirement and camera-inside-alpha have no Filament
  Engine/world view in this shell yet, so they land as
  contracts for the Metal renderer, not claimed live.

## Catch-up

- Wire retirement re-queue + alpha hide into the Metal
  world renderer when it lands (per-window drawn sets);
  pass `recommendedMaxWorkingSetSize` as VRAM basis on
  discrete-GPU Macs; feed region (handle, name) through
  the breadcrumb gate from the base session.

Landed: remote `aece30136bb8d7916b513e0a1febc404dae0d657`
(parent `2f8ef8e2`, tree
`fdce97391ce498cedc9145fe8d72946485b694f7` == local tree),
verified by fresh branch readback.
