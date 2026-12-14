# Mirror cycle 554 (macOS) — lit-shader normal ordering + exposure-independent emissive

Android source: PR #546, merge
`7fc0b2a0f9e8a061bcbe2a160845a2e65a76fff3`, head
`ec0104f0cd5dbb212d136758d407b14de4cc7756`, base
`671827d3ae528b39da0315f4abba740feb7fc3d4` (14 files: 6 `.mat`,
6 recompiled `.filamat`, `GlowFaceMaterialTest` edit, new
`LitShaderContractTest`). First item in the cycle-554 Stitch
queue (#546/#549/#554/#542/#541/#520/#519/#517); no skips.
Landed: code `af37621d542c855322db4f4312e52c2787425893` (parent `8d9f104e`, tree `66fbc161258d7a984874c1ea7d11e1f4febaa423`, PATCH 200, compare ahead 1/0, 4f +599) + this record-fill.

## What Android changed

- All six lit PBR shaders (static + GPU-skinned × opaque /
  masked / blended) now assign the tangent-space normal
  **before** `prepareMaterial(material)` — Filament transforms
  `material.normal` into world-space `shading_normal` inside
  `prepareMaterial`, so the previous post-call assignment was
  ignored by directional and IBL lighting. Order: TE UV
  transform, gated normal sample
  (`uUseNormalMap > 0.5` static / `useNormalMap > 0.5`
  skinned, linear sample through
  `khrUv(uv, uKhrNormalXform, uKhrNormalRotation)`, decoded
  `normalize(rgb * 2.0 - 1.0)`), then `prepareMaterial`.
- `material.emissive = vec4(emissive, 0.0)` in all six:
  exposure weight 0.0 makes glTF emissive + TextureEntry glow
  independent of Sunny-16 camera exposure so they can reach
  Filament's 1.0 bloom threshold (1.0 rendered near black).
  Glow additive precedes the assignment (static opaque
  `c.rgb * uGlow`, static blend `c.rgb * c.a * uGlow`, static
  mask none, skinned `c.rgb * glowStrength`, skinned blend
  `c.rgb * c.a * glowStrength`).

## macOS translation

This repo has no `.mat` sources and no Filament engine yet
(cycle 51 `LitMaterial`), and Filament-on-Metal bundles are
built per-platform, so the Android `.filamat` binaries are
not mirrored. `MacLitShaderContract554` lands the enforceable
contract the macOS material build must satisfy: the
six-shader catalogue with exact gate/sampler/glow terms, a
comment-stripping source audit (exactly one normal
assignment before exactly one `prepareMaterial`, linear
normal sampling across line wraps, exactly one emissive
assignment at weight 0.0, glow before emissive, missing
source = violation), and the pure gate / normal-decode /
glow-additive / bloom-reach arithmetic. Desktop parameters:
audit once per session shared by all world windows, verdict
in the key window's material-inspector sidebar + a View-menu
status item (present but disabled until audited), bundled
`.mat` resources under macOS sandbox conventions when they
land. Credited, untouched: `LitMaterial` (c51), `Glow`,
`AmblitMaterial`, `ProjectorMaterial`,
`MacMaterialPrecompile`. iOS code not copied.

## Defects not copied

- Android's contract test matched substrings anywhere
  (comment-quoted lines could pass) and checked only the
  first `material.normal` match; the audit strips comments
  and requires exact counts.
- Its linear-sample check was per-line; the audit checks the
  whole statement.
- `normalize(rgb * 2.0 - 1.0)` is NaN for a flat mid-grey
  texel; decode falls back to (0, 0, 1).
- Non-finite gate/glow inputs are rejected, not propagated.

## Verification / catch-up

`swift_balance` `([], 0)` ×2 via `vectors.py` import; Python
replica PASS. Policy only, UNVERIFIED-ON-APPLE.
G-554-mac-1: live wiring when `.mat` sources + Filament
material build land (audit at load, inspector/menu surfaces).
G-554-mac-2: Xcode/Appetize execution of the vectors.
Base untouched (U-67).
