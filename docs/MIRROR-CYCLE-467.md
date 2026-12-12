# Mirror cycle 467 (macOS) — PR #121 glTF PBR + Sun/Moon PCF shadows

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. Builds on remote 7aed3452 (466 record).

## Target

Android PR #121 feature
738da60bec156a6c8f8e36a5c28d9eff4d0ab29c "Add glTF 2.0 PBR
shaders and Sun/Moon PCF shadows to OpenGL ES renderer"
(8 files +1100/-77, merge 08aa6ce9, read exactly via PAT):
ES 3.0 glTF PBR in the lit/rigged fragment shaders (normal/
metallic-roughness/emissive slots, KHR_texture_transform per
slot, derivative cotangent frame, back-face normal flip,
GGX/Schlick, MR map R=occlusion G=roughness B=metallic),
per-face resolution via materialFetcher wired through
RenderBackendProbe + predictive preload, AlphaMode queue
routing, doubleSided culling, diagnostics pbrAlphaMode,
single-map directional Sun/Moon PCF shadow pass (48 m
half-extent, 4-tap PCF, slope bias 0.0025, strength 0.68),
and backend-gated Lighting-tab shadow options (ES2 loses
Sun/Moon, GLES loses projectors).

## macOS translation

GLES/GLSL never copies; no ES tiering, no mobile .filamat.
PBR renders through the Filament prim_lit family compiled
desktop/Metal under the cycle-466 MacMaterialPrecompile
contract; Sun/Moon shadows are Filament 4-cascade CSM from
SunShadow.swift (splits/blurHappySize/detail gate credited).
This cycle pins the shared behaviour around those engines:

- `MacGltfPbrShadowPolicy.swift` (new): draw-item PBR
  defaults (metallic 0, roughness 0.85, emissive black,
  single-sided, 4 slots + KHR transforms), resolution/
  pending-fetch rule, diagnostics alpha-mode names, alpha
  routing (OPAQUE effective alpha 1 / MASK cutoff / BLEND
  transparent, base-colour alpha multiply), colour multiply
  + jelly override, slot load gate (PBR + not jelly; no ES
  tier on Metal) + white-fallback flag, factor clamps
  (metallic 0...1, roughness 0.04...1), MR map combine,
  sRGB-linear emissive combine, normal decode + back-face
  flip, KHR UV (scale→rotate→offset), prim_lit material
  names, scene/shadow/terrain culling, desktop shadow
  capability (Filament leg: CSM + projectors, no badges or
  status pill, detail clamped 0...2, slider gate), shadow
  pass gate (detail ≥1, saver off, light length ≥1e-4,
  normalised z > 0.03), desktop tiers, uncapped Retina
  blurHappy map size, Filament bias start (0.001/1.0), and
  the GLES single-map PCF numbers as divergence record only
  (bias/kernel/2.2 direct scale not applied on Metal).
- `MacGltfPbrShadowPolicyTestVectors.swift` (new):
  pinnedVectors467(), 45 checks.
- pbxproj IDs …220/…221 (fresh beyond …219; definition
  audit clean, no duplicate definitions).

## Gaps

- G-467-1: no Filament-Metal world-view wiring yet — PBR
  face params and shadow options are policy-pinned; the
  renderable/material-instance application lands with the
  world view (G-466-2 stands).
- G-467-2: shadow bias/PCF look is Filament-default until
  on-device tuning; GLES numbers recorded, not applied.
- G-467-3: first Xcode run must execute pinnedVectors467();
  Apple proof pending.

Verification: swift_balance ([],0) x2 via fixed vectors.py
import form; python mirrors of blurHappy sizes, KHR UV,
sRGB threshold and PCF bias PASS; vectors pinned not
executed, no Xcode. Disk 66 GB.

Remote: fab814ceb163b8e2c9310bf501c71e95641ee518, tree
7637317d4dafc94c13e1429b8e31d1038a00cfc3 (verified equal
local/remote, parent 7aed3452, 4 files).
