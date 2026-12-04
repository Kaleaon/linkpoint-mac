import Foundation

// MARK: - Killer Frost water prims, render-target pass scaffold (cycle 117)
//
// The macOS shape of the trunk's `RefractionPass` (landed
// remote main `9ec76b87`, "feat(water): render-target pass
// scaffold — water layer + second View + offscreen target",
// parent `738b1860`, tree `a36a4d0c`, committed
// 2026-12-03T22:59:31Z = 16:59:31 CST; 6 files +288/−3),
// read in full from the GitHub API by the macOS leg itself
// — never briefed from a summary alone; refs in
// `hidden_files/c117-ref-android/` (commit JSON,
// `RefractionPass.kt` blob `09b1d311` (5,052 B),
// `WorldRenderer.kt` blob `80a62181` (143,756 B) — both
// blob SHAs recomputed and matching the API-reported file
// list).
//
// The refraction screen-sample pass (studio-plan water
// prims, Phase 5 track, step (c)+(d)): a second Filament
// View rendering the same Scene from the same Camera into
// an offscreen colour target, with the water layer
// deselected — so the target holds the scene behind the
// water, which water.mat will sample with the resolved
// R/D/P offset (see `MacWaterRefractionContract` +
// `macWaterPrimRefractionPlan`, cycle 112).
//
// The target is half the viewport size (same aspect, so
// the main Camera's projection stays valid) with its own
// depth texture — the pass renders a full 3D scene, so it
// needs depth testing, not just a colour attachment.
// water.mat samples the texture with the resolved R/D/P
// offset (see `MacWaterRefractionContract` +
// `macWaterPrimRefractionPlan`, cycle 112); the caller
// binds it (see `MacWaterPrimSessionAdapter.
// syncRefractionMaps`, cycle 118). (Cycle 119, trunk
// `e5839404` — this corrects the stale 'unconsumed'
// note the scaffold carried: the texture HAS been
// consumed since cycle 118, trunk `11b5e5d2`.)
//
// The trunk's frame-loop hook, translated to the macOS
// world view (which does not exist yet — O87-1): the pass
// is created with the world view, resized on the world
// view's size change, rendered in the frame loop BEFORE
// the main view, and destroyed with the world view. The
// trunk owns three instances of this class (one mono
// pass, and one per eye for the stereoscopic preview,
// cycle 119); macOS mirrors that with one mono pass per
// window plus one `MacStereoRefractionPasses` owner
// holding the two per-eye passes. The 360° cubemap
// capture has no pass and samples the mono texture.
// macOS has no stereo preview or 360° capture yet
// either, so the per-eye half is the contract + bind
// wiring + doc until the world view lands (O87-1).
//
// macOS parameters (translation, never a copy of the
// Android surface shape):
// - Resize has no `surfaceChanged` on macOS: the pass is
//   resized on the world-view window's size change (the
//   NSView frame / window resize in the world view's
//   layout pass), at the same cadence the driving camera's
//   projection is recomputed.
// - One pass per world-view window (one per surface):
//   each window has its own viewport + camera, so its own
//   half-res target; the session shares the R/D/P plans
//   (`macWaterPrimRefractionPlan`, per prim per sync),
//   not the target (D117-4).
// - Keyboard-first: the pass takes no input — the driving
//   camera is the active/focused world view's (the same
//   one-driving-camera rule as `MacWaterPrimRenderer`);
//   window focus, not a tap, decides which pass renders.
// - The View-layer contract lives here, not in the
//   renderer: the main View shows layer 0 + water
//   (`MacWaterRenderLayers.mainViewLayers`, 0x03 — the
//   world view must call `setLayerEnabled(WATER_LAYER,
//   true)` on its main View, the trunk's
//   `WorldRenderer` init hunk, or the water would vanish
//   from the main render) and the refraction View shows
//   layer 0 only (`refractionViewLayers`, 0x01 — the
//   backend calls `setLayerEnabled(WATER_LAYER, false)`
//   when it creates the refraction View, the trunk's
//   `RefractionPass` init hunk).
//
// No Xcode compile exists on this VM — Apple proof pending.

// MARK: - Target size

/// The offscreen target size for the refraction pass: half
/// the viewport size, same aspect, each dimension at
/// least 1. Trunk `RefractionPass.resize` (`(w / 2)
/// .coerceAtLeast(1)` — integer division, so an odd
/// viewport loses the half pixel on both sides, and a
/// 1 px viewport still yields a 1×1 target).
enum MacRefractionTargetSize {

    /// Half the viewport size, each dimension clamped to
    /// a minimum of 1.
    static func targetSize(viewportWidth: Int, viewportHeight: Int) -> (width: Int, height: Int) {
        (max(viewportWidth / 2, 1), max(viewportHeight / 2, 1))
    }
}

// MARK: - Lifecycle state

/// The render-target lifecycle state for one refraction
/// pass: the target's size, and whether a target exists.
/// Pure data — the backend owns the View, the textures,
/// and the RenderTarget; this state only decides WHEN
/// the backend must (re)create or destroy them. Trunk
/// `RefractionPass` (`targetWidth` / `targetHeight` /
/// `renderTarget != null`).
struct MacRefractionPassState: Equatable {
    /// The target's width in pixels, 0 before the first
    /// resize.
    var targetWidth = 0
    /// The target's height in pixels, 0 before the first
    /// resize.
    var targetHeight = 0

    /// True once a target exists (i.e. after the first
    /// resize that created one). Trunk
    /// `RefractionPass.isReady`.
    var isReady: Bool { targetWidth > 0 && targetHeight > 0 }

    /// (Re)size the target for `viewportWidth` ×
    /// `viewportHeight`. Returns true when the backend
    /// must (re)create the target, false when the size is
    /// unchanged and a target already exists (the trunk's
    /// no-op rule — a resize to the same size writes
    /// nothing). Safe to call before the first frame (the
    /// pass simply renders nothing until then).
    mutating func resize(viewportWidth: Int, viewportHeight: Int) -> Bool {
        let size = MacRefractionTargetSize.targetSize(
            viewportWidth: viewportWidth, viewportHeight: viewportHeight)
        if size.width == targetWidth && size.height == targetHeight && isReady {
            return false
        }
        targetWidth = size.width
        targetHeight = size.height
        return true
    }

    /// Forget the target (teardown — the backend destroys
    /// the RenderTarget + both textures first). Trunk
    /// `RefractionPass.destroyTarget` (state half).
    mutating func destroyTarget() {
        targetWidth = 0
        targetHeight = 0
    }
}

// MARK: - Backend

/// The Filament Metal side of the refraction pass, owned
/// by the future world view. The pass class below calls
/// these on the world view's size / frame / teardown
/// cadence; the backend owns the second View, the colour
/// + depth textures, and the RenderTarget.
///
/// The backend rules, pinned from the trunk's
/// `RefractionPass` + `WorldRenderer` hunks:
/// - `createRefractionView` creates the second View on
///   the SAME Scene and the SAME Camera as the main View
///   and calls `setLayerEnabled(WATER_LAYER, false)` on
///   it — the refraction view sees every layer EXCEPT
///   water, so the target holds the scene behind the
///   water. The default visible set is layer 0 only, so
///   this is also the explicit form of the default — it
///   survives any later main-View layer changes.
/// - `recreateRefractionTarget` destroys the old target
///   first (RenderTarget, then both textures), then builds
///   the colour texture (SAMPLER_2D, RGBA8, levels 1,
///   COLOR_ATTACHMENT + SAMPLEABLE — the shader will
///   sample it) + the depth texture (SAMPLER_2D, DEPTH24,
///   levels 1, DEPTH_ATTACHMENT) at `width` × `height`,
///   the RenderTarget (COLOR0 + DEPTH), and sets the
///   view's renderTarget + viewport (0, 0, w, h).
/// - `renderRefractionView` renders the refraction View
///   between `Renderer.beginFrame` and `endFrame`, BEFORE
///   the main view — the caller owns the camera pose; the
///   pass shares the main Camera, so it renders whatever
///   the main view is about to render. No-op before the
///   first resize (the class guards on `isReady`).
/// - `destroyRefractionPass` destroys the target first
///   (RenderTarget, then both textures) and then the View
///   — the trunk's `destroy` order, never the reverse:
///   no native resource is destroyed while still
///   referenced.
protocol MacRefractionPassBackend: AnyObject {
    /// Create the second View on the world view's Scene
    /// + Camera, with the water layer deselected
    /// (`setLayerEnabled(WATER_LAYER, false)`).
    func createRefractionView()
    /// Destroy the old target (if any) and (re)create the
    /// colour + depth textures + RenderTarget at `width` ×
    /// `height`, and set the refraction View's renderTarget
    /// + viewport (0, 0, w, h).
    func recreateRefractionTarget(width: Int, height: Int)
    /// Render the refraction View into its target (called
    /// between beginFrame/endFrame, before the main view).
    func renderRefractionView()
    /// The pass's colour texture — the scene behind the
    /// water, water entities excluded — for the caller to
    /// bind (cycle 119, trunk `e5839404` — the trunk's
    /// `RefractionPass.texture`). Nil until the first
    /// resize; the per-eye bind driver leaves the current
    /// bind alone on nil instead of switching refraction
    /// off (`MacStereoRefractionPasses.eyeTexture` /
    /// `MacWaterPrimSessionAdapter.
    /// bindStereoEyeRefractionMap`).
    func refractionTexture() -> AnyObject?
    /// Destroy the target (RenderTarget, then both
    /// textures) and then the refraction View.
    func destroyRefractionPass()
}

// MARK: - Pass

/// The refraction screen-sample pass for one world-view
/// window: the second View + half-res offscreen target
/// the future water.mat will sample with the resolved
/// R/D/P offset. The texture is NOT consumed by any
/// shader yet — this chunk is the scaffold only (layer
/// assignment + View + target + frame-loop hook), and
/// nothing on screen changes until the shader-consumption
/// chunk lands (O117.1). The trunk labels the whole chunk
/// unverified until a device/CI run proves it; the macOS
/// half is likewise unproven on screen (O87-1).
final class MacRefractionPass {
    private let backend: MacRefractionPassBackend
    private var state = MacRefractionPassState()

    /// True once a target exists (i.e. after the first
    /// [resize]). Trunk `RefractionPass.isReady`.
    var isReady: Bool { state.isReady }

    /// The target's size, once a target exists (0 × 0
    /// before the first resize).
    var targetSize: (width: Int, height: Int) {
        (state.targetWidth, state.targetHeight)
    }

    /// The pass's colour texture — the scene behind the
    /// water, water entities excluded — for the caller to
    /// bind. Nil until the first [resize]. Trunk
    /// `RefractionPass.texture` (cycle 119, trunk
    /// `e5839404` — the per-eye bind reads it per eye;
    /// the mono bind reads it every environment sync).
    var texture: AnyObject? { backend.refractionTexture() }

    /// Create the pass: the backend creates the second
    /// View on the world view's Scene + Camera (water
    /// layer deselected). The target does not exist until
    /// the first [resize].
    init(backend: MacRefractionPassBackend) {
        self.backend = backend
        backend.createRefractionView()
    }

    /// (Re)create the offscreen target at half the
    /// viewport size. No-op when the size is unchanged
    /// and a target already exists; safe to call before
    /// the first frame (the pass simply renders nothing
    /// until then). Called by the world view on its size
    /// change — the macOS shape of the trunk's
    /// `surfaceChanged` call. ORDERING (cycle 136, trunk
    /// `a3349b9a` — `WorldRenderer.surfaceChanged`):
    /// the caller MUST unbind the water refraction map
    /// first (`MacWaterPrimSessionAdapter.
    /// resizeRefractionPasses` does this — it binds nil,
    /// resizes the passes, then rebinds the new mono
    /// texture) — a resize destroys the target texture
    /// the water material instances still reference, so
    /// a resize without the unbind leaves them holding
    /// a destroyed texture; the rebind lands the new
    /// target immediately instead of waiting up to ~1 s
    /// for the next environment sync. This method alone
    /// cannot unbind — the pass does not own the water
    /// binds — so a direct call from anywhere else must
    /// keep the same order.
    func resize(viewportWidth: Int, viewportHeight: Int) {
        if state.resize(viewportWidth: viewportWidth, viewportHeight: viewportHeight) {
            backend.recreateRefractionTarget(width: state.targetWidth, height: state.targetHeight)
        }
    }

    /// Render the behind-water scene into the target.
    /// Must be called between `Renderer.beginFrame` and
    /// `endFrame`, BEFORE the main view; no-op before the
    /// first [resize]. The caller owns the camera pose —
    /// this pass shares the main Camera, so it renders
    /// whatever the main view is about to render. This
    /// method is the mono render; the stereoscopic
    /// preview renders its own per-eye passes
    /// (`MacStereoRefractionPasses`, cycle 119 — each eye
    /// renders from its eye's pose and binds that eye's
    /// texture before its main render). The 360° cubemap
    /// capture has no pass and samples the mono texture.
    func render() {
        if state.isReady {
            backend.renderRefractionView()
        }
    }

    /// Destroy the target (RenderTarget, then both
    /// textures) and then the refraction View. Called
    /// with the world view's teardown — the trunk's
    /// `WorldRenderer.destroy` hunk.
    func destroy() {
        backend.destroyRefractionPass()
        state.destroyTarget()
    }
}
