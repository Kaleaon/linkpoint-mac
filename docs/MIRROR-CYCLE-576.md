# Mirror cycle 576 (macOS)

Origin: Android PR #582, merge
`8a021e53231eff6ce0b7622a961e3ddef1d476ed` (under Android head
`a68d13fb`; 5 files, +219/-17, read via PAT API): fix for #580.
`forEachLitAndMaskedInstance` also writes the shared terrain
instance, but `terrain.mat` never declared the dedicated
projector depth shadow-map uniforms (`uUseProjShadowMap` float,
`uProjLightSpaceMatrix` mat4, `uProjShadowMap` sampler2d) that
prim_lit* gained earlier, so the first unconditional
`setParameter("uUseProjShadowMap", ...)` on the terrain instance
hit Filament's native precondition and crashed doFrame. The fix
declares the trio in terrain.mat, adds 2x2 PCF reversed-Z
sampling (512 map, bias `max(0.005*(1-NdotL), 0.001)*ndcZ`,
`step(sampled, refDepth)` averaged) to the terrain projector
diffuse term with the analytic `uProjShadow` as fallback,
recompiles terrain.filamat, and guards every shadow-uniform
write behind `Material.hasParameter`
(ProjectorShadowBindingLogic), routing terrain registration,
lit-params init, texture-destroy unbind and reproject through
one helper so the terrain sampler starts bound to white.

macOS disposition: mac has no terrain material of its own yet
(`ProjectorMaterial.swift` still pins `uProjShadow` = 1.0, no
shadow map for the bound term) and no `uUseProjShadowMap`
anywhere — the contract was entirely absent, so this chunk
lands it as policy for the Metal host, in desktop parameters:
per-window material instances (binding plans computed per
instance in every window; rendering is not key-window gated),
once-per-session catalog validation over the bundled materials
(prim_lit / prim_lit_mask / prim_lit_blend / terrain must all
declare all four uniforms), Metal-variant .filamat for
macosArm64/macosX64 from the read-only app bundle (never the
Android Vulkan bundle, no file IO, no entitlement change), Low
Power Mode as the desktop analogue of Battery Saver disabling
the shadow-map term, stale-material diagnostic in the Graphics
settings pane (no menu item — render-internal), window resize
never rebinds. Mouse/keyboard/multi-window/menu-bar parameters
are recorded in the policy where they apply; there is no UI
surface to invent for a uniform-binding contract.

Landed (Kaleaon/linkpoint-mac only):

- `MacProjectorShadow576.swift` — uniform/material catalog
  contract, stale-material detection, the one guarded binding
  plan all four sites use (partial trio writes none of the trio;
  enabled only with depth texture + valid matrix + Low Power
  off at the reproject site; otherwise gate 0 + white fallback
  sampler; analytic `uProjShadow` = 1 whenever declared), and a
  CPU replica of the PCF sampling term.
- `MacProjectorShadow576TestVectors.swift` — self-check vectors
  including the #580 stale-terrain regression.
- `project.pbxproj` — build refs 316/317.

Defects not copied: silent skipping of missing uniforms (mac
surfaces `skippedMissing` + a diagnostic key), `size >= 16`
matrix acceptance with NaN/infinite elements reaching the
shader (mac requires exactly 16 finite), GLSL `step()` on NaN
sampled depths (mac falls back), unclamped NdotL in the bias
term, and copying the Android Vulkan terrain.filamat binary
(mac needs its own Metal bundle at wiring time).

Verification: swift_balance `([], 0)` x2 via vectors.py import;
python replica of the binding plan + PCF PASS. No Xcode:
UNVERIFIED-ON-APPLE.

Catch-up: G-576-mac-1 live wiring (Metal terrain/prim filamat
bundles declaring the trio, hasParameter-guarded host writes at
the four sites, depth-map render + sampler, Graphics diagnostic
row), G-576-mac-2 Xcode/Appetize verdict. Still owed, not
folded in: #540 transactions/offline/routes/LocalGrid remainder.
