# Mirror cycle 439 (macOS) — Filament upload isolation + ToneMapper

Target: Android PR58 merge
`e66ea60000914d798d0eaf7a6cbc04d10acc0f68` (parents
fad5c26a+a5d63988, 7 files +176/-21, read exactly via PAT
gh.py, STATUS 200). Disk 67 GB. Base untouched (U-67;
shell-only delta).

## Contract (PR58, exact bounded chunk)

- New `FilamentTextureUploads.kt` (74 lines): sole
  `Texture.PixelBufferDescriptor` reference + single
  deprecation suppression (Filament 1.81.0 deprecates the type,
  Texture.java L870-L1154, yet all three `setImage` overloads
  require it). Three `uploadImage` overloads: full 2D
  (engine, level, buffer, format, type); sub-rectangle
  (+x/yOffset, width, height); 3D/cubemap face (+zOffset,
  depth; face = zOffset, depth 1).
- 7 call sites rerouted: GpuTextures x3 (media dirty-rect,
  placeholder, decoded level 0; RGBA/UBYTE), Materials x2
  (1x1 white full + white cubemap faces 0..<6; RGBA/UBYTE),
  ReflectionsManager (level/face size x size x 1;
  RGB/UINT_10F_11F_11F_REV), Terrain (full; R/UBYTE).
- WorldRenderer `syncGlow`: deprecated
  `ColorGrading.ToneMapping` -> `ToneMapper.Linear/ACES/Filmic`
  (NEUTRAL->Linear) via `Builder.toneMapper(...)`,
  `view.colorGrading =` property; replace assigns new before
  destroying old, disable clears before destroying, and
  `destroy()` now clears `view.colorGrading` before
  `destroyColorGrading` (before `destroyView`).
- `FilamentDeprecationGuardTest` (+83): static guard — sole
  descriptor file, exactly one suppression, non-deprecated
  tone-mapper spellings, destroy ordering.

## Landed (macOS translation)

No live Filament Metal view / WorldRenderer exists in the mac
shell yet, so this lands the contract + guard, translated to
macOS parameters, never copied:

- `MacFilamentTextureUploads.swift`: the seam contract (3
  overloads with exact parameter order, format/type spellings,
  7-site inventory), `MacFilamentToneMapper` live-wired to the
  existing `MacToneMapperCurve` (NEUTRAL->Linear),
  `MacColorGradingLifecycle` replace/disable/destroy plans,
  and `MacFilamentDeprecationGuard.validate` (pure source
  validator mirroring the Android guard test). macOS-specific:
  Engine/Textures are session-level (uploads once, not per
  window) while ColorGrading is per-View, so plans take a view
  count and assign/clear every window's view before destroying
  the old grading (Android = viewCount 1); format/type are
  Filament API-level for the Metal backend
  (macosArm64/macosX64); no menu-bar/Settings toggle and no
  input surface (tone mapper follows the existing
  cinematic-look setting); in-memory buffers only, no
  entitlement change. This file is verified the sole
  `Texture.PixelBufferDescriptor` reference in the shell, with
  exactly one suppression literal.
- `MacFilamentTextureUploadsTestVectors.swift`:
  pinnedVectors439 — 23 checks (overloads, inventory, mapping,
  single/multi-window plans, guard clean/leak/double-suppress/
  deprecated-spellings). Fake sources built from seam
  constants so the vectors file never references the isolated
  type itself.
- pbxproj: both files registered (fresh IDs …172/…173; only
  pre-existing duplicate fileRef …12E remains).

## Verification

- swift_balance ([], 0) x2 via vectors.py import.
- Python mirror of guard/plans: conformant clean; leak,
  double-suppression each 1 violation; deprecated renderer 5.
- Grep: sole descriptor file; suppression count exactly 1.
- No Xcode — Apple proof pending, UNVERIFIED-ON-APPLE.

## Catch-up (world-view landing)

- Implement the seam over Filament-on-Metal `Texture::setImage`
  and wire the 7 upload sites + per-window grading lifecycle
  in the real renderer; run the guard over real sources;
  Xcode compile + on-device run.

Landed: remote `46a91ca7a9fcb1a1bd8f7d65e9fdb165450909a2`
(parent `d807b27a9ba634c86422022dc27897aa11f9dbd6`, tree
`ee8e9e2239c2827a41e52a94b39e354fe33441c5` == local tree),
verified by commit readback (4 files).
