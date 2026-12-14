# Mirror cycle 570 (macOS): unified PBR materials (Android PR #527)

Origin: Android PR #527 "Unify static and GPU-skinned PBR
materials with lit blending", merge
`acda9de93097c6bdfa33de9b461ee0e2daea445f` (head
`84feca0b`, base `4d6b86a5`, 49f +840/-2124; Android main
`16c066df`). Canonical core materials `prim_lit`,
`prim_lit_mask`, `prim_lit_blend`, `prim`, `prim_blend`
serve static and GPU-skinned faces (Filament compiles
skinning variants into vertexDomain:object materials);
the four `*_skinned` materials/caches retire (catalog
22 → 18); shared GLSL in `materials/include/` (8 files)
expanded via `//!include` by matc and the runtime
fallback; `prim_lit_mask` gains `uGlow` so glowing MASK
stays MASKED_LIT; non-fullbright BLEND routes BLEND_LIT
with allowLitBlend (Battery Saver/CONSERVE) fallback;
`cutoffOrGlow` splits into cutoff + glow; unlit key gains
doubleSided; refog broadcasts to opaque+masked+blended;
AVATAR_SKIN_PBR metallic=0 fallback preserved;
diagnostics check prim_lit_blend for untextured-white
without the unlit-alpha-blend label.

Landed: `Linkpoint/MacPbrUnify570.swift` +
`Linkpoint/MacPbrUnify570TestVectors.swift` (pbxproj
304/305). Credited: LitMaterial c51 (glowing-mask rule
superseded), MacLitBlend519, MacLitShaderContract554,
MacFullbrightPbr558 — none rewritten.

macOS translation only (Kaleaon/linkpoint-mac): Swift +
SwiftUI, Filament on Metal, macosArm64/macosX64; catalog
and caches per-session shared by every world window;
allowLitBlend gate global via Low Power Mode + CONSERVE;
includes are bundled sandbox resources, never user files;
Graphics/View-menu copy "core prim materials". No
.mat/.filamat binaries mirrored, no byte sizes invented.

Origin defects not copied: single-pass include expansion
(nested includes left literal — now recursive); no cycle/
depth/traversal guard on include names (now typed nil,
depth cap 8, `..`/absolute rejected); PR body said 7
includes, tree adds 8 (all 8 listed); unsanitised NaN/-0.0
glow/cutoff in cache keys (now sanitised before keying).

Verification: swift_balance via fixed Apple vectors.py
import; Python replica of vector logic. No Xcode here.

UNVERIFIED-ON-APPLE. Catch-ups: G-570-mac-1 live wiring
(canonical material build with skinning variants, cache
retirement, refog broadcast, settings copy); G-570-mac-2
Xcode/Appetize + Metal .filamat measurement. Still owed:
#540 transactions/offline/routes remainder (not folded
in), #573 test infrastructure.
