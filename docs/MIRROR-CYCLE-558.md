# Mirror cycle 558 (macOS) — Android PR #554 fullbright PBR/emissive

Target: first substantive unmirrored Stitch-queue item
#554 (merged 32e5b083, head 5e7b65d0; 8 files +806/-117 —
GLES FBO precision, EGL context loss, multi-view camera,
PBR fullbright, sky discs, GL state hygiene). No prior
cycle mirrored #554 (MIRROR-STATE grep: queue mentions
only; MacLitShaderContract554 is cycle 554's PR #546
file, not this PR). #542/#541/#520/#519/#517 remain
queued behind it. One bounded slice mirrored here: the
fullbright PBR/emissive routing + post-mix emissive
composition. The FBO-format, EGL-recovery, per-view
camera, sky single-tonemap/horizon-mask and GL-hygiene
parts are catch-up for later cycles/shells.

Origin semantics: requiresLitFullbright = isPbr OR
emissive map OR any emissive factor channel > 0 OR base
KHR transform OR emissive KHR transform; resolveProgramId
precedence rigged-with-bones, then plain fullbright to
unlit, else lit (uFullbright = 1.0); lit shader emissive
added after the fullbright mix, exactly once, no longer
inside the shaded accumulation.

macOS translation (Filament/Metal, multi-window desktop;
never iOS/Android copy): one pure stateless decision
shared by every window's View so windows cannot disagree
on a face's material variant; no per-window cache, no
sandbox/entitlement change.

- `Linkpoint/MacFullbrightPbr558.swift` — descriptor,
  program enum, requiresLitFullbright, resolveProgram,
  fullbrightUniform, composeLit contract.
- `Linkpoint/MacFullbrightPbr558TestVectors.swift` —
  13 routing goldens + 2 composition checks.
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...2EE/2EF), additions only.

Origin defects not copied: NaN/inf emissive channels
sanitised to 0 (origin: NaN failed the >0 test yet still
reached the shader uniform); negative emissive clamped
(origin added it raw post-mix); rigged fullbright faces
keep the fullbright uniform + post-mix emissive contract
(origin precedence silently dropped fullbright there).

Verification: python replica PASS (13 routing + 2
compose), brace/paren balance 0 both Swift files,
pbxproj diff vs remote head additions only. No Xcode —
UNVERIFIED-ON-APPLE.

Catch-up: G-558-mac-1 live wiring (draw-list/material
instance selection + lit/rigged shader emissive order),
G-558-mac-2 Xcode proof, remaining PR #554 slices
(offscreen HDR/depth format policy, device/context-loss
recovery, per-view camera, sky single-tonemap +
horizon mask, state hygiene) in macOS parameters.
Shared Apple STATE not edited (iOS leg in flight);
base untouched (U-67).

Landed: code commit 6a974553fbd92f009dc2f97b14c7d033bd175438
(parent 4a9d9085bceaf6ee085bcb597c3fc9378c1090d7, tree
57b4ea2ea1721993998c04c0b2adb41fbe51cc30, verified via
API commit readback: 4 files, additions only).
