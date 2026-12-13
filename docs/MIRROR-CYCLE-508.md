# Mirror cycle 508 (macOS): texture compression

Android PR #331 is CI/Dependabot tooling only —
nothing to mirror. First substantive unmirrored
target: PR #391 "feat: add ASTC 4x4 and ETC2
hardware texture compression pipeline" (merge
38a8ddb0, 15 files), read exactly via PAT
(GH_LIMIT=1000000).

Semantics (diff, not PR body): compression
profile probed once at startup (opaque + alpha
target pair); priority ASTC 4x4 both arms, then
ETC2_RGB8/ETC2_EAC_RGBA8, then RGBA8; exact
per-mip GPU byte accounting (4x4 blocks, 16 B
ASTC/ETC2-RGBA, 8 B ETC2-RGB); complete top-down
mip pyramid to 1x1 uploaded level by level with
generateMipmaps skipped for compressed formats;
compressor absent/failure falls back to RGBA8;
versioned "LPTC" v1 disk-cache codec (20-byte
little-endian header: magic, version, wire id,
flags hasAlpha/isFullyTransparent/isPreviewMip,
width, height, level count; length-prefixed
levels; decode validates magic/version/format,
dimension/level caps 16384/16, exact level
sizes, no trailing bytes); cache key carries
the profile suffix.

Prior mac credit, untouched: MacTextureData /
MacTextureOps (RGBA8 levels + mip chain),
MacFilamentTextureUploads (upload isolation),
TextureEviction / MacUploadedCpuEviction (byte
accounting). None carried a compressed-format
profile, selection, or codec — that was the gap.
No ASTC/ETC2 surface existed in the mac tree.

Landed: MacTextureCompression508 policy + 35
pinned vectors (pbxproj 292/293; 393 Swift = 393
buildFiles, 794 pbxproj defs unique), translated
to macOS parameters: Metal has no ETC2 pixel
formats, so selection is ASTC 4x4 (Apple Silicon
/ ASTC-capable GPU) or RGBA8 — the Android ETC2
arm is deliberately absent, and ETC2 wire ids
are recognised only so foreign cache entries are
rejected for re-decode, never uploaded. No
entitlement, sandbox, or ATS change. Policy-only:
no live Filament/Metal texture seam is wired yet,
so no fake wiring.

Defects recorded, not copied: Android's codec
encoder writes levels without validating their
sizes (a corrupt chain enters the cache; here
encode validates every level and the level
count against the pyramid); Android decode
ignores unknown flag bits (here rejected) and
accepts a level count short of the full pyramid
(here the count must equal the pyramid height).

Verification: swift_balance ([],0) x2 via
vectors.py import; python mirror PASS (mip
accounting + pyramid level sizes).
UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: live wiring when the mac Filament
texture path gains a compressed-upload seam
(probe ASTC support, native ASTC encoder,
disk-cache read/write in the app container);
first Xcode run executes pinnedVectors508().

Remote: fb0e1fab71717fd8b18cff546d48de5479782de2
(parent 2a538d27 fresh-read, tree 1baae35c
verified equal local/remote, PATCH 200,
readback 4 files +582/-0).
