# E-5 glow / bloom — macOS shell side

**Date:** 2026-12-01 (mirror cycle 45)
**Target:** E-5 glow/bloom (design §6)
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pure-Swift glow model + resolvers + session
adapter (applied-options-gated) + Settings-window Glow pane
(keyboard-first) + pbxproj + README. No world view yet, so
nothing blooms on screen — the Filament Metal bloom application
is the renderer remainder, specified below, not faked.
**Files:** `Linkpoint/Glow.swift` (new),
`Linkpoint/GlowSessionAdapter.swift` (new),
`Linkpoint/GlowSettings.swift` (new),
`Linkpoint/LinkpointApp.swift` (glow store + Glow tab),
`Linkpoint.xcodeproj/project.pbxproj` (3 new files),
`README.md` (status), this spec, `docs/MIRROR-CYCLE-45.md`
(cycle record).
**Verification:** `cycle45-macos-glow-vectors.py` — see §8.

## 1. What E-5 is (design §6)

The viewer renders glow as a post-process on the tonemapped
final image, not as a material term. `renderFinalize`
(`pipeline.cpp:8027`, 11,561 lines at cf58687) runs
`generateGlow(&mPostPingMap)` (`:8076`) and `combineGlow`
(`:8081`) unconditionally every frame; the gate is inside
`generateGlow` (`:7370`, `if (sRenderGlow)` — else it just
clears `mGlow[1]`, so the combine adds black, a no-op).
`sRenderGlow` is set in `LLViewerShaderMgr::setShaders()`
(`llviewershadermgr.cpp:579`) from the `RenderGlow` setting,
and forced false if the glow shaders fail to load.

`generateGlow` (`:7367–7475`): the extract reads the TONEMAPPED
final image (`mPostPingMap`, bound as `DIFFUSE_MAP`,
`:7405–7408`) — NOT the deferred emissive buffer directly — and
writes `mGlow[2]`; the blur ping-pongs `mGlow[0]`/`mGlow[1]`
with `gGlowProgram`, first pass reading `mGlow[2]`, horizontal
delta on even passes, vertical on odd, ending in `mGlow[1]`;
`combineGlow` (`:7812–7831`) binds `DEFERRED_DIFFUSE` = the
tonemapped image and `DEFERRED_EMISSIVE` = `mGlow[1]` and draws
a screen triangle through `gGlowCombineProgram`. The combine
shader is `class1/interface/glowcombineF.glsl` (38 lines, all
lowercase — the `class1/effects/glowCombineF.glsl` path 404s at
cf58687) and is a pure per-pixel addition: `frag_color =
texture(diffuseRect, tc) + texture(emissiveRect, tc)` — no
strength, clamping or tonemapping.

Extract (`class1/effects/glowExtractF.glsl`, 63 lines): `lum =
smoothstep(minLuminance, minLuminance + 1, dot(col.rgb,
lumWeights))`, `warmth` the same shape over the max weighted
channel; `frag_color.a = max(col.a, mix(lum, warmth,
warmthAmount) * maxExtractAlpha)`. The `minLuminance` uniform is
HARDCODED to 9999 (`pipeline.cpp:7381`) — the
`RenderGlowMinLuminance` setting (default 9999,
`settings.xml:9018`) is never read and is effectively inert — so
at the defaults lum and warmth are 0 and the extract alpha is
just the image alpha. The brightness auto-glow path never
triggers at the defaults; the glow that reaches the blur is the
image alpha, which the separate PASS_GLOW pass sets from the
per-face TE glow.

Object side: a face registers into PASS_GLOW (or PASS_GLTF_GLOW)
when `!is_alpha && sRenderGlow && te->getGlow() > 0.f`
(`llvovolume.cpp:6940–6950`, in `genDrawInfo`;
`PASS_GLTF_GLOW` `:6944` when `gltf_mat`, `PASS_GLOW` `:6948`
otherwise) — glow does NOT need fullbright. The normal pass is
registered FIRST in the same loop iteration, so a glowing opaque
face renders in BOTH passes and lit shading is preserved;
`is_alpha` faces get no glow pass. The TE glow becomes the
alpha of the per-vertex emissive attribute
(`LLColor4U(0, 0, 0, glow)`, `llface.cpp:2133–2171`, glow scaled
0–255), and `rebuildGeom` (`llvovolume.cpp:5917–5920`) only
sets an `emissive` flag — the `MAP_EMISSIVE` OR-ing into all
eight vertex masks happens at `:6127–6137`, to preserve
batching. The PBR opaque path does NOT consume TE glow:
`pbropaqueV.glsl` has no emissive vertex input and
`pbropaqueF.glsl:103–104/:119–120` emissive is material
`emissiveColor * emissiveMap` only (alpha 0) — TE glow's
rendering path is the separate glow pass, not the PBR emissive
output. The `TYPE_EMISSIVE`-alpha → image-alpha formula is
PINNED (session 258 spec-capture, browser-task:a4cc2a35):
legacy — `gDeferredEmissiveProgram` (`emissiveF.glsl:36`) `a =
diffuse texture alpha × vertex alpha`, additive alpha-only
blend (`lldrawpoolsimple.cpp:45–71`); PBR — `gPBRGlowProgram`
(`pbrglowF.glsl:57–61`, `:65–66`) `frag alpha = max-channel of
emissiveColor × srgb(emissiveMap) × vertex alpha`, drawn only
for the non-alpha-masked PBR pool
(`lldrawpoolpbropaque.cpp:76–92`); alpha faces second-drawn
into the alpha channel by the alpha pool
(`lldrawpoolalpha.cpp:832–846`). Tonemap passes alpha through
(`postDeferredTonemap.glsl:56`, `:76`). NOT verified at
cf58687 (stated, not guessed): whether a registered glTF MASK
`PASS_GLTF_GLOW` is ever drawn — see §11 (O-GLOW-7).

The trunk mapping (Filament route DECIDED): Filament 1.81's
built-in bloom (`View.setBloomOptions`, `Options.h:271–383` at
v1.81.0), NOT a custom extract/blur/combine chain. The
`threshold` = true at 1.0 is the mechanism that selects glowing
faces, because the trunk's unlit materials already add `uGlow`
to the fragment colour (`prim.mat:54`), pushing glowing faces
over 1.0 — the analogue of the viewer's alpha-driven extract,
which has no Filament counterpart.

## 2. The twelve viewer defaults (settings.xml L8970–9109, cf58687)

| Setting | Default | Swift name |
|---|---|---|
| `RenderGlow` | true (Boolean) | `enabled` |
| `RenderGlowIterations` | 2 (S32) | `iterations` |
| `RenderGlowLumWeights` | (1.0, 0.0, 0.0) | `lumWeights` |
| `RenderGlowMaxExtractAlpha` | 0.25 (F32) | `maxExtractAlpha` |
| `RenderGlowMinLuminance` | 9999 (F32) — INERT | `minLuminance` |
| `RenderGlowResolutionPow` | 9 (S32) | `resolutionPow` |
| `RenderGlowHDR` | false (Boolean) | `hdr` |
| `RenderGlowStrength` | 0.325 (F32) | `strength` |
| `RenderGlowWarmthAmount` | 0.0 (F32) | `warmthAmount` |
| `RenderGlowWarmthWeights` | (1.0, 0.5, 0.7) | `warmthWeights` |
| `RenderGlowWidth` | 1.3 (F32) | `width` |
| `RenderGlowNoise` | true (Boolean) | `noise` |

All twelve are carried in `MacGlowSettings` at exactly these
defaults (a field-for-field mirror of Android `GlowSettings`),
verified against design §6 and against `Glow.kt` as read — the
Android working tree is dirty with the loop's unverified
session-256 work, so no Android file was touched and no Android
test result is cited. Authority is design §6; no divergence was
found.

## 3. Decided pins (D-GLOW-1 … D-GLOW-12)

- **D-GLOW-1 — Filament built-in bloom, never a custom chain.**
  `View.setBloomOptions` (`Options.h:271–383`, v1.81.0). No
  custom extract/blur/combine in Swift — the viewer's
  `glowExtractF` / `glowF` / `glowcombineF` chain has no shell
  analogue.
- **D-GLOW-2 — `RenderGlow` → `enabled` + the post-processing
  gate.** Bloom only runs with post-processing on, so the view
  is post-processed iff glow is on — exactly the viewer's
  `sRenderGlow` gate inside `generateGlow` (`:7370`). Off
  restores the post-processing-off view.
- **D-GLOW-3 — Strength 0.325, Filament range 0–1.**
  `resolveGlowBloom` clamps the strength into 0…1; the
  viewer's combine adds the blurred glow with no strength of
  its own (the strength lives in the blur, `glowF.glsl:29`).
- **D-GLOW-4 — Resolution 512.** `macGlowBufferResolution(pow)`
  = `max(1, min(512, 1 << pow))` — the `createGLBuffers`
  clamp; `generateGlow`'s own 1024 clamp (`:7421–7422`) feeds
  only the blur delta (D-GLOW-6). Filament silently clamps the
  resolution to `[2^levels, min(original, 4096)]`.
- **D-GLOW-5 — Levels 4.** `macGlowBlurPassCount(iterations)`
  = `iterations * 2` (kernel passes, `pipeline.cpp:7424`),
  clamped into Filament's 3–12 (`Options.h:219–225`). At the
  default iterations 2 → 4 levels.
- **D-GLOW-6 — Blur delta kept for the record.**
  `macGlowBlurDelta(width, pow)` = `width / glow_res`, halved
  when `pow < 9` (`:7425–7431`), with `glow_res` on the 1024
  clamp. At the default pow 9 the delta is `1.3 / 512`. The
  delta has no Filament consumer — Filament's spread comes
  from resolution + levels — and there is NO width knob in the
  Settings pane.
- **D-GLOW-7 — Threshold always true.** Filament applies "a
  threshold at 1.0 on the source image" (`Options.h:251–253`).
  The 1.0 threshold is the mechanism that selects glowing
  faces (see §5).
- **D-GLOW-8 — Blend ADD always.** The viewer's combine is a
  pure addition, and Filament's ADD is "modulated by the
  strength parameter and added to the scene".
- **D-GLOW-9 — Tone mapping LINEAR while post-processing is
  on.** The materials already output display-ready colour, so
  the post chain must not tone-map twice. Off restores the
  view's default tone mapping.
- **D-GLOW-10 — `minLuminance` carried, never "fixed".**
  The setting is inert in the viewer (hardcoded 9999,
  `:7381`); it is carried as the default only, shown read-only
  in the Settings pane, never as an editable field — so a
  future settings UI cannot "fix" it into doing something the
  viewer does not do.
- **D-GLOW-11 — Noise dropped, HDR a no-op.** The noise/dither
  path binds the procedural `mTrueNoiseMap` (128×128,
  `ll_frand()*2-1`, `GL_RGB16F`, `TFO_POINT`, `:7389–7395`)
  when `RenderGlowNoise`; it has no Filament analogue (no
  noise input on `BloomOptions`) and is dropped. `RenderGlowHDR`
  0 → the viewer glow buffers are `GL_RGBA`; Filament blooms
  on its own HDR buffer — no shell action.
- **D-GLOW-12 — TE glow is NOT a PBR emissive term.** Glow
  reaches the image through the separate PASS_GLOW pass and
  the extract alpha, not through `pbropaqueF` emissive. The
  shell never wires TE glow into a material emissive term.
  REFINED by the cycle-51 remainder (§11, D-GLOW-13/14): the
  statement holds for the VIEWER's deferred PBR path, but the
  Filament forward route expresses the same both-passes shape
  as a `uGlow` emissive additive on the LIT material — the
  additive is the forward analogue of the glow pass, not a
  PBR emissive term, and it applies to glowing OPAQUE faces
  only.

## 4. Pure resolvers (Glow.swift)

- `macGlowBufferResolution(resolutionPow:)` — §2 / D-GLOW-4.
  9 → 512; 7 → 128; 10 → 512 (buffer clamp); 0 → 1.
- `macGlowBlurPassCount(iterations:)` — D-GLOW-5. 2 → 4.
- `macGlowBlurDelta(width:resolutionPow:)` — D-GLOW-6.
  (1.3, 9) → 1.3/512; (1.3, 8) → (1.3/256)/2; (1.3, 10) →
  1.3/1024.
- `macGlowExtractLuminance(colour:lumWeights:minLuminance:)` —
  `glowExtractF.glsl:48`. 0 at the default minLuminance 9999
  for any real colour.
- `macGlowExtractWarmth(colour:warmthWeights:minLuminance:)` —
  `glowExtractF.glsl:49`. Also 0 at the defaults.
- `macGlowExtractAlpha(imageAlpha:luminance:warmth:maxExtractAlpha:warmthAmount:)`
  — `glowExtractF.glsl:61`. At the defaults this is just the
  image alpha — the glow that reaches the blur is the PASS_GLOW
  alpha.
- `macResolveGlowBloom(enabled:settings:)` — the app-side
  resolver: viewer settings → `MacGlowBloomOptions` (enabled,
  strength clamped 0…1, resolution, levels clamped 3–12,
  threshold true, blendAdditive true). At the viewer defaults:
  enabled, 0.325, 512, 4, true, ADD.

`SIMD3<Float>` is the Swift shape for the two weight vectors
(the base `Vec3` analogue); the struct is `Codable` as
`[x, y, z]` arrays so the store can persist it as JSON.

## 5. The honest mismatch (M-GLOW-1)

Filament blooms ANY pixel over 1.0, not only glow faces, while
the viewer blooms only the glow alpha (auto-glow inert at the
defaults). The trunk's materials tone-map in-shader
(`toneMapSky`) and stay ≤ 1.0 without the `uGlow` additive, so
in practice the threshold fires on glowing faces; on-device
tuning is owed, not faked. The macOS shell has no Filament
materials yet — the same `uGlow` additive is the world view's
job when its materials land, and the mismatch carries over
unchanged. The Settings pane's footer states it in plain
language.

## 6. Session adapter (GlowSessionAdapter.swift)

`MacGlowSessionAdapter` is the per-session glow half (one
scene's glow state shared by every world-view window of that
session — macOS parameters, the DIFFERENT PARAMETERS RULE):
`glowOn` (the `RenderGlow` equivalent, fed by the session
cycle from the live `ViewerSession`'s settings — Android
`ViewerHost.glowOn`), `settings` (from the Settings store via
the session cycle, the LOD `lodFactor` pattern), and
`appliedOptions` (the last options handed to the world view).

`syncGlow()` — the Android `WorldRenderer.syncGlow` shape
(`appliedGlowBloom`): resolve the current options and return
them ONLY when they differ from the last applied set — nil
means "nothing to apply this cadence". The world view calls
it on the ~1/s environment cadence (not per frame — the
options only move when the flag or the settings move) and
applies the returned options together with
`postProcessingEnabled` (on iff glow is on) and the LINEAR
tone mapping in one step. The first call always returns the
options (nothing applied yet). `reset()` forgets the applied
state on logout / teardown so a fresh session re-applies from
scratch; it does not touch `settings` (per-machine preferences
survive a logout) or `glowOn` (the next session feeds its own
flag).

FIRST XCODE BUILD banner (in the file header): the world view's
Filament Metal application — the module name (`LinkpointBase`
vs `linkpoint_base`), the macosArm64 / macosX64 frameworks in
`Frameworks/`, and the `View` / `BloomOptions` / tone-mapping
enum spellings read from the generated
`LinkpointBase-Swift.h` — never guessed from the Android JNI
spellings. The `uGlow` additive in the world view's materials
is the same open item: a glowing face must exceed 1.0 or the
1.0 threshold never fires on it.

## 7. Settings pane (GlowSettings.swift)

`MacGlowSettingsStore` — per-machine UserDefaults (the LOD
precedent; per-machine vs per-account scope UNDECIDED, the
LOD O-LOD-UI-4 open item), key `linkpoint.glowSettings`,
whole-settings JSON, fail-safe decode to the viewer defaults.
`update(_:)` persists immediately; `resetToViewerDefaults()`
restores the twelve viewer defaults.

`GlowSettingsView` — the fourteenth tab of the menu-bar
Settings window ("Glow", `LinkpointApp.swift`), keyboard-first
(the animesh pane is the pattern): Tab moves through the
controls in order, the slider and steppers take arrow keys,
Return commits a typed number, Escape closes the Settings
window (standard macOS behaviour). Editable: enabled toggle,
strength slider (0–1, step 0.05), blur-iterations stepper
(1–6; the label shows the resolved Filament levels), glow
resolution stepper (2^7–2^10; the label shows the resolved
buffer size). Read-only, disabled rows with honest captions:
minimum luminance 9999 (inert), blur width 1.3 (no Filament
analogue, no knob), noise on (dropped), HDR off, the extract
weights (inert at the defaults). Reset to viewer defaults
button. The `onChange` closure is the session cycle's push seam
(the LOD pattern); its body is intentionally empty until the
cycle wires the adapter — until then the settings persist only.

## 8. Verification

Vectors `cycle45-macos-glow-vectors.py` (script at
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/`):
counts reported in `docs/MIRROR-CYCLE-45.md`. Coverage: the
twelve defaults against design §6 + `Glow.kt`; the resolver
numerics (buffer resolution, pass count, blur delta, extract
luminance/warmth/alpha at and off the defaults, the resolved
bloom options at the defaults and at the clamp edges);
the adapter gate (first sync applies, unchanged sync returns
nil, flag/settings change re-applies, reset forgets);
the store/pane surface (key, defaults, read-only rows,
no width knob, no `minLuminance` edit path); the traps
(no custom extract/blur/combine chain, no `threshold=false`,
no `blendMode` other than ADD, no TE-glow-as-emissive term);
the pbxproj (ids resolve, disk == project, 3 new files in
Sources + group); the Swift balance with the proper scanner
(strings / interpolation / comments + `#if`/`#endif`
handled); OpenSim liveness probe (HTTP 404 = grid listening).

## 9. Open items (O-GLOW-1 …)

- **O-GLOW-1 — First Xcode build.** The adapter's banner
  items: module name, macosArm64/macosX64 frameworks into
  `Frameworks/`, `View`/`BloomOptions`/tone-mapping export
  spellings vs `LinkpointBase-Swift.h`. No Xcode compile on
  this VM — Apple proof pending.
- **O-GLOW-2 — World-view application.** The Filament Metal
  view's `setBloomOptions` equivalent + LINEAR tone mapping +
  post-processing gate, driven from `syncGlow()` on the ~1/s
  environment cadence. No world view exists yet.
- **O-GLOW-3 — `uGlow` in the world view's materials.** A
  glowing face must exceed 1.0 or the threshold never fires
  (M-GLOW-1). The materials land with the world view.
- **O-GLOW-4 — On-device tuning.** Filament blooms any pixel
  over 1.0; the threshold's real-world behaviour (which
  non-glow pixels cross 1.0 in the macOS materials) is
  unverified until a device run.
- **O-GLOW-5 — Session-cycle wiring.** The pane's `onChange`
  and the adapter's `glowOn`/`settings` feeds attach when the
  session cycle lands the live `ViewerSession` (the LOD
  pattern). Until then the pane persists only and the adapter
  holds the viewer defaults.
- **O-GLOW-6 — Graphics-pane consolidation.** The Glow pane
  is its own Settings tab for now (the Shadows precedent); it
  moves into the Graphics pane with the M3 renderer prefs,
  alongside the Shadows row.

## 10. Standing base follow-up (carried, NOT landed)

The public core clock accessor — `animationNow()` is private
(`ViewerSession.kt:2861`) — renderer chunks only. Nothing in
this leg reads the session clock, and no base file was touched
(U-67 in flight in base-seed; flag-blocked).

## 11. E-5 remainder — emissive alpha + PASS_GLOW (cycle 51)

Target: the E-5 remainder landed on Linkpoint-Android remote
main `8a01681a` (session 258, ~22:25 CST Dec 1, 2026; the
local tree `b86dac8` is tree-identical to that remote commit,
verified by tree-hash comparison). Design §6 carries the
treatment ("Emissive-alpha + `PASS_GLOW` registration —
CLOSED (session 258)"). This section is the macOS shell-side
piece; it EXTENDS cycle 45 and does not redo it.

### 11.1 The three pure resolvers (`Glow.swift`)

- `macIsGlowFace(isAlpha:glowOn:glow:)` — the registration
  rule, `!isAlpha && glowOn && glow > 0`
  (`llvovolume.cpp:6940–6950`). A Swift mirror of Android
  `isGlowFace`. The `glowOn` leg is the adapter's `glowOn`
  (`MacGlowSessionAdapter`) at the world-view call site.
- `macGlowAlphaByte(glow:)` — the TE glow as the
  `TYPE_EMISSIVE` vertex-attribute alpha: `(U8)llclamp((S32)
  (glow * 255), 0, 255)` (`llface.cpp:2143`). The `(S32)` cast
  truncates toward zero, so 0.5 encodes as 127, not 128.
  A Swift mirror of Android `glowAlphaByte`.
- `macCanRenderAsMaskGlowLeg(glow:)` — the glow leg of
  `canRenderAsMask`: `glow == 0` (`llface.cpp:1192–1194`).
  The other two legs (face alpha `== 1.0`, texture is an
  alpha mask) are caller-side. A Swift mirror of Android
  `canRenderAsMask` (the glow leg only — the name says so).

### 11.2 Lit routing (`LitMaterial.swift`, new)

`MacLitVariant` (`.unlit` / `.opaque` / `.masked`) +
`macLitVariant(fullbright:glow:blend:faceAlpha:alphaMode:)`
— a Swift mirror of the trunk's `LitMaterial.litVariant`
(session 258). Fullbright is always UNLIT. MASK with glow
is UNLIT (the viewer routes it to the alpha list);
MASK without glow is MASKED. BLEND is always UNLIT.
OPAQUE is OPAQUE only when not blended and the face alpha
is at least 0.99 (`macLitOpaqueAlphaThreshold`), else UNLIT
— and a glowing opaque face STAYS opaque: the glow is an
emissive additive, not an exclusion (the both-passes shape).

- **D-GLOW-13 — Glowing opaque faces stay lit with a `uGlow`
  emissive additive.** The lit fragment adds `emissive +=
  c.rgb * uGlow` (`macGlowEmissiveAdditive(faceColor:glow:)`),
  the trunk's `prim_lit.mat` line moved into
  `material.emissive`, so the fragment exceeds 1.0 and the
  Filament bloom threshold fires. Zero glow adds nothing.
  The `.mat` text lands with the world-view chunk (the
  shader language is the same on Metal).
- **D-GLOW-14 — Glowing mask faces go UNLIT, never through
  the masked lit variant.** The masked sibling
  `prim_lit_mask.mat` declares NO `uGlow` (glowing masks
  never reach it); `prim_blend` already carries `uGlow`, so
  their glow survives via the alpha path — the trunk analogue
  of the alpha pool's second draw
  (`lldrawpoolalpha.cpp:832–846`). BLEND is unchanged
  (UNLIT, `uGlow` already there).

### 11.3 The lit-instance key (`LitMaterial.swift`)

`MacLitFaceParameters` + `macLitInstanceKey(_:)` — a Swift
mirror of the trunk's `Materials.faceLit` key, field for
field in the trunk's order, with the TE glow FIRST. The
`MAP_EMISSIVE` batching analogue
(`llvovolume.cpp:6127–6137`): a glowing face must never
share a lit instance with a non-glowing one, or the glow
would leak. The key's identity contract — same key, same
rendered face — is verified by the vectors (T5). Texture
identity in the key is the asset UUID (the shell carries
UUIDs); the trunk keys on the Filament native object handle,
which the world view resolves from the UUID when it creates
the instance. The cache itself lives in the world view (the
trunk's `Materials.litInstances`); the masked sibling has
its own key with no `uGlow` parameter.

- **D-GLOW-15 — The glow leg is part of the lit-instance
  key.** Any face parameter that differs must change the
  key; glow is first, so a glow change always re-keys.

### 11.4 The open corner (O-GLOW-7)

- **O-GLOW-7 — Whether a registered glTF MASK
  `PASS_GLTF_GLOW` is ever drawn.** Registered at
  `llvovolume.cpp:6944`, but the PBR pool draws glow only
  for the non-alpha-masked implementation
  (`lldrawpoolpbropaque.cpp:76–92`) and no other consumer
  was found at cf58687. The trunk does not guess it, and
  neither does this shell: a glowing mask is UNLIT on the
  `canRenderAsMask` failure alone, never on the
  registration rule. If the viewer ever gains a proven draw
  consumer, the routing follows it.

### 11.5 Verification (cycle 51)

Vectors `cycle51-macos-glow-remainder-vectors.py` (script at
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/`):
counts reported in `docs/MIRROR-CYCLE-51.md`. Coverage: the
three resolvers (formulas + numerics, incl. the 0.5 → 127
truncation); the lit-variant truth table (fullbright / mask
± glow / blend / opaque ± blend ± alpha); the `uGlow`
additive numerics; the instance key (glow re-keys, identical
params share a key, trunk field order); the traps (no glTF
MASK glow-draw guess, no TYPE_EMISSIVE-as-PBR-emissive
wiring, no Filament import, no base-seed touch); the pbxproj
(LitMaterial.swift in Sources + group, ids 8F/90, disk ==
project, 88 Swift files); the Swift balance with the proper
scanner; the spec + README entries; OpenSim liveness probe
(HTTP 404 = grid listening). No Xcode compile here — Apple
proof pending (O-GLOW-1, unchanged). No live session leg
(the shell has no live `ViewerSession` yet).
