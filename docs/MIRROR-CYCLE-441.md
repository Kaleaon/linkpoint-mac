# Mirror cycle 441 (macOS) — Filament renderer crash safety

Target: Android PR70 merge
`3e699e623f843035ee60ad4f77f5d713dfa8388f` (parents
3409846b+9fc84b79, 4 files +555/-88, read exactly via PAT
gh.py GH_LIMIT=1000000, STATUS 200). Disk 67 GB. Base
untouched. The cycle-427 e258-B delta (refused-destroy
retry, camera-inside-alpha, VRAM budget) is NOT re-mirrored.

## Contract (PR70, exact bounded chunk)

- `safeMaterialNativeObject` / `safeTextureNativeObject`:
  native handle or 0 when null/destroyed. Active-set
  membership compares native handles, never wrapper
  identity (getMaterialInstanceAt mints fresh wrappers).
- `MaterialRetirementLogic.reclaimUnused`: zero-handle
  retired entries purge without double-destroy, unbound
  entries batch-destroy (batch callback fires even for
  stale-only, empty batch), still-bound entries stay
  retired; purged set drops texture-binding tracking
  before destroy; destroy guarded by handle != 0.
- Active collection in WorldRenderer + HudRenderer walks
  `getPrimitiveCount(ri)` primitives (not face indices),
  skips zero handles, and now includes the beacon
  renderable plus beacon material (unless custom filamat).
- `TextureRebindLogic.rebindSlots`: live slots rebind
  before destroyTexture, replacement tracked, stale cache
  key retired; dead instances skipped. Invalid replacement
  = no replacement (white placeholder, use-flags clear,
  projector use-flag clears, lastAppliedProjector clears);
  white/white-cubemap replacements are not tracked.
- Dead textures filtered at every creation site (face,
  lit, lit-masked, lit-skinned base/normal/MR/emissive,
  reproject): cache keys embed the safe handle (0 when
  dead), use-flags follow validity, destroy-all guarded.
- WorldRenderer re-resolves all four resident PBR textures
  (peekResident) after fetching, before instance creation.
- syncSunShadows clamps cascades to 1..4 before use and
  passes the clamped count to selectCascadeSplitPositions
  (always a 3-element strictly increasing split array);
  splits set only when clamped cascades > 1.

## Landed (macOS translation)

No live Filament Metal world view exists in the mac shell
yet, so this lands the exact policy as a pure Swift
contract, honestly dormant, translated to macOS
parameters, never copied:

- `MacFilamentRendererSafety.swift`:
  MacFilamentRendererSafety441 — safe handles, valid-
  texture/slot resolution, reproject gate, destroy guard,
  collectActiveNativeObjects (world union over all open
  windows + HUD + beacon, primitive-count handles),
  batch reclaimUnused, rebindSlots,
  beforeDestroyTexturePlan, resident re-resolution
  (exact peek-miss fallback), clampedCascades,
  selectCascadeSplitPositions (exact defaults/clamps/
  pads), sunShadowSyncPlan. No menu-bar/Settings surface;
  mouse + keyboard input untouched.
- `MacFilamentRendererSafetyTestVectors.swift`:
  pinnedVectors441 mirroring FilamentRendererSafetyTest —
  index-7/index-0 retirement survival, zero-handle purge
  with empty batch, eviction rebind + flag clear,
  promotion re-track then eviction, dead-instance skip,
  cascade inputs x cascades -1...5, exact split defaults,
  collection/projector/resident/shadow plans.
- pbxproj: both files registered (fresh IDs …176/…177;
  only pre-existing duplicate fileRef …12E remains).

## Verification

- swift_balance ([], 0) x2 via vectors.py import.
- Python mirror of cascade selector: pass (6 candidate
  inputs x cascades -1...5, length-3 strictly increasing).
- No Xcode — Apple proof pending, UNVERIFIED-ON-APPLE.

## Catch-up (world-view landing)

- Wire into the Filament Metal renderer: primitive-count
  active scan across windows/HUD/beacon, batch retirement
  under the cycle-427 refused-destroy retry, texture
  rebind on eviction/promotion, dead-texture filtering at
  instance creation, resident re-resolution, clamped
  shadow-cascade sync; Xcode compile + on-device run.

Landed: remote `5877686b1530697f3ae63375fce62ef872488ac8`
(parent `117b253fc0275203a60426d5540f76b44451ffdc`, tree
`227319719e17f66ef6a0b283a422794bff52dea8` == local tree),
verified by commit readback (4 files).
