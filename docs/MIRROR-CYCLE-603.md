# Mirror cycle 603 — macOS leg

Target: projector-shadow motion invalidation. Android origin
`7f491180` (in `bb0fb41b..361d97d5`, whose primary was PR #683
minSdk 29) added one line in
`WorldRenderer.patchMovedDrawnTransforms`: when a motion update
lands on an object with no Drawn entry and
`staticInstancePool.updateMemberTransform` reports an actual
transform change, `projectorShadowSceneMotionDirty = true`.
Before it, a moving prim held only as a static-instance-pool
member never invalidated the cached 512×512 projector depth
map; its projected shadow froze until the 30-frame stale
refresh. iOS landed the gated form in cycle 602 (`e0aa532b`);
macOS took the owed #776 source-scraping ratchet that cycle
(`0714be52`, not redone here), so this leg lands the macOS
translation of the same behaviour. c511/c519 untouched.

## Landed (macOS parameters)

- `Linkpoint/MacProjectorShadowMotion603.swift` — pure
  invalidation/redraw contract: frustum-gated motion marking
  (previous OR new bound sphere in this window's active
  projector cone; scene vs avatar flags separate),
  unenumerated-motion marking (motion-batch overflow / terrain
  update), bound-radius floors (0.5 m prim, 2.5 m
  avatar/animesh), projector pose-change epsilons (0.01 m
  origin, 1e-4 direction, 1e-4 frustum scalars; photometric
  fields excluded), and the redraw decision
  (first-active/invalid-target/structural/pose-change
  immediate; motion cadence 3 frames, 6 under moderate load;
  30-frame stale ceiling). Constants and thresholds are
  Android `FilamentRenderPolicy`'s. `Pose` initialises from
  the existing `MacSpotProjector`; cycle 576's guarded uniform
  bind is credited, not duplicated.
- `Linkpoint/MacProjectorShadowMotion603TestVectors.swift` —
  golden checks (gated marking, floors, epsilons, cadence,
  stale ceiling, occlusion/key-window/window independence).
- pbxproj registration (ids 372/373).

macOS parameters, distinct from iOS: multi-window desktop —
one `Tracker` per window/scene view, each with its own bound
projector and cached depth map; marking/redrawing in one
window never clears another's dirty state. Rendering is not
key-window gated (cycle 576): a visible non-key window redraws
on cadence, an occluded/minimised window defers whole and
retains dirty state. Window resize never invalidates (projector
aspect is the prim's scale ratio; resize never rebinds, 576).
Moderate load is Low Power Mode / serious-or-worse thermal /
GPU overload — no Battery Saver on a plugged-in desktop.
Filament on Metal over the base macosArm64/macosX64 frameworks.
No mouse/keyboard/menu-bar surface — render-internal.

## Defect not copied

The `7f491180` call-site line marks dirty unconditionally on
any changed static-pool member — no bound projector required,
no cone test — while `updateMemberTransform` itself already
marks dirty frustum-gated (previous-or-new sphere vs
`activeProjectorFrustum`), as does
`applyTransformAndMarkProjectorShadow` for Drawn objects. The
unconditional line only adds redraws the gated logic
deliberately skipped (and Android clears dirty state on the
projector-inactive branch, which this leg retains instead).
This leg lands the frustum-gated form; unchanged transforms,
no-frustum, and out-of-cone-at-both-poses mark nothing, pinned
by vectors.

## Verification

UNVERIFIED-ON-APPLE: no Xcode on this VM; Swift balance via
`vectors.py` import (`swift_balance`) and a Python replica of
the tracker/cadence logic. Disk 45 GB, below the 55 GB floor —
source-only, no downloads.

## Gaps / catch-up

- G-603-mac-1: live wiring — the mac render host does not yet
  own a per-window `Tracker`, feed static-pool/Drawn motion
  spheres + frustum answers into `markMotion`, or drive the
  offscreen depth pass from `shouldRedraw` (depends on the
  projector shadow pass landing live on Metal; cycle 576
  wiring likewise owed).
- G-603-mac-2: Xcode compile + vector run on macosArm64/X64.
