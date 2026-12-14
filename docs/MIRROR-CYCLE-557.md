# Mirror cycle 557 (macOS) — Android PR #549 Filament lifecycles + FOV

Target: first substantive unmirrored Stitch-queue item
#549 (merged 0a17ce48, head 82901461; Filament handle
lifecycles + camera FOV reset on surface resize).
#554/#542/#541/#520/#519/#517 remain queued behind it.

Credited prior mac coverage: MacReflectionsManager
(single skybox owner, install-then-destroy, retired
texture), MacRefractionPass (target-before-View
teardown, water unbind before resize),
MacWaterPrimRenderer, MacStudioBackdropMode. Delta
filled only, in macOS parameters (per-window
Scene/View/Camera, backing-size live resize, View-menu
FOV, window-close teardown; never iOS/Android copy):

- `Linkpoint/MacFilamentLifecycle557.swift` — activeSkybox
  single-source contract, attach gating while Studio
  backdrop overrides world sky (env ticks cannot
  clobber backdrop), backdrop-exit restore-before-
  destroy, teardown clear-before-destroy,
  view.renderTarget detach before target/colour/depth
  destruction (resize + destroy, idempotent), water
  allocate→bind→swap→destroy-old with bind/alloc/no-
  instance failure cleanup keeping old binding, custom
  FOV preserved across resize with lastAppliedFov sync.
- `Linkpoint/MacFilamentLifecycle557TestVectors.swift`
  — 19 goldens.
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...2EC/2ED), additions only.

Origin defects not copied: zero-instance syncWall
swapping/destroying old while new unbound (here: destroy
new, keep old, deferred); unvalidated NaN/inf FOV
(here: fallback last-applied/60, clamp 10...170);
stale scene skybox on backdrop exit (explicit restore);
implicit partial-allocation cleanup (named per path).

Verification: swift_balance ([], 0) both Swift files,
python replica PASS, pbxproj diff vs remote 82da3d62
additions only. No Xcode — UNVERIFIED-ON-APPLE.

Catch-up: G-557-mac-1 live wiring (backend step
execution in MacReflectionsManager/MacRefractionPass/
MacWaterPrimRenderer + resize projection), G-557-mac-2
Xcode proof. mac-seed checkout untouched (API landing);
shared Apple STATE not edited (iOS leg in flight).

Landed: 00f57f0f01e0c58e777cd9b94792e5b81043536e
(parent 82da3d62252f216f79a04ed7cd4065dbf2abbb7d
fresh-asserted and re-read before PATCH, tree
4f6f62e506ee23c3eb8a68a34152db38c10741c6).
