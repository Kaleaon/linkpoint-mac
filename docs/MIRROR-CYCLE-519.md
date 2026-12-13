# Mirror cycle 519 (macOS) — Android PR #392 lit blend

Android PR #392 "feat(renderer): add lit transparent blend
PBR materials for AlphaMode.BLEND faces" (merge c4e8460f,
head ad872d78, base 4d6b9f65; 16 files +709/-53, read
exactly via PAT gh.py GH_LIMIT=1000000).

Mirrored slice, translated to macOS parameters (Swift +
SwiftUI, Filament on Metal, macosArm64/macosX64, per-
session material set shared by all world windows, Low
Power Mode as the Battery Saver analogue — not an
iOS/Android copy): MacLitBlend519 + 20 vector groups
(pbxproj 2A8/2A9). LitVariant BLEND arm over cycle 51's
macLitVariant, BLEND_LIT shader selection + material
names (plain/GPU-skinned), CPU-skinning fallback table,
allow gate (Low Power / CONSERVE / thermal-throttled),
catalog delta (core 13->14 prim_lit_blend, optional
7->8 prim_lit_skinned_blend, canonical 20->22, instance
cache caps 256/128), .mat contract for both materials
(lit/transparent/depthWrite false/transparency default/
premultiplied/uv0+tangents), strict transparency parse,
blend-path recognition for transparent priority,
camera-inside hide decision, gate-flip resync, effective
alpha (face x baseColorFactor), premultiply and glow
emissive terms.

Prior mac credit, untouched: LitMaterial.swift (cycle
51), MacMaterialPrecompilePolicy466 (20-material
catalog), MacStagedMaterialPreload471 (13/7 partition),
MacThermalHeadroom509, MacAntiAliasing515,
MacScreenSpaceReflections516. Cycle-511 staged queue
untouched.

Defects not copied: (1) Android mapTransparencyMode
silently defaults unknown values — strict parse returns
nil; (2) camera-inside BLEND_SHADER_PATHS omits
prim_lit_skinned_blend — included here; (3) NaN/inf
glow/alpha propagate unsanitised — sanitised/clamped.
Metal .filamat byte sizes for the two new materials are
not invented; matc measurement is catch-up.

Policy-only, UNVERIFIED-ON-APPLE. Catch-up: fold the two
materials into the cycle-466 catalog (measured Metal
sizes) and cycle-471 lists, .mat sources + Metal
compile, Filament-Metal instance caches/fog/refog/
trim/destroy wiring, Settings/View-menu surface, first
Xcode vectors run.

Landed: pending record-fill.
