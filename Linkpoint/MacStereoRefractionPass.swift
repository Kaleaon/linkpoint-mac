import Foundation

// MARK: - Killer Frost water prims, per-eye refraction pass (cycle 119)
//
// The macOS shape of the trunk's per-eye refraction pass
// (landed remote main `e5839404`, "feat(water):
// per-eye refraction pass for the stereoscopic preview",
// parent `11b5e5d2`, tree `f368666b`, committed
// 2026-12-04T01:48:08Z = 19:48:08 CST Dec 3; 3 files
// +88/−18), read in full from the GitHub API by the
// macOS leg itself — never briefed from a summary alone;
// refs in `hidden_files/c119-ref-android/` (commit JSON,
// `RefractionPass-e5839404.kt` blob `887c04e0`
// (5,157 B), `WorldRenderer-e5839404.kt` blob
// `5baee35d` (148,701 B), `water-e5839404.mat` blob
// `7c2c0a51` (27,342 B) — all three blob SHAs recomputed
// and matching the API-reported file list; the parent
// blobs proving the per-eye hunks are new are in the
// same dir (`parent-RefractionPass.kt` `09b1d311`
// (5,052 B), `parent-WorldRenderer.kt` `69e63ee2`
// (144,562 B), `water-11b5e5d2.mat` `5570e66d`
// (27,281 B) — also SHA-verified; none carries a
// `refractionPassLeft` / `refractionPassRight` /
// `bindWaterRefractionMap` reference, and the parent
// water.mat still carries the stale stereo comment
// the trunk corrects here).
//
// The stereo preview no longer samples the last
// mono-pass texture: each eye renders its own
// behind-water scene and the matching texture is bound
// before that eye's main render. The trunk's
// `WorldRenderer` owns two more `RefractionPass`
// instances (left/right) sharing the mono pass's scene
// and camera, each resized in `surfaceChanged` to its
// eye viewport (`width / 2` and `width - width / 2`,
// so the half-res targets keep the stereo aspect the
// camera is projected with); in `doFrame`'s stereo
// branch each eye's pass renders from the pose the
// camera holds, then `bindWaterRefractionMap` puts that
// eye's texture on the region water and every
// prim-water instance before the eye's main render; the
// binds land after `update()` and before each main
// render, so they win over the ~1/s mono bind
// `syncEnvironment` applies for that frame. A null eye
// texture (pass not yet resized) leaves the current bind
// alone instead of switching refraction off. Leaving
// stereo restores the mono texture in the mono branch
// instead of waiting up to a second for the next
// `syncEnvironment`. The cubemap capture still samples
// the mono texture (no per-eye pass there). No new unit
// test on the trunk (frame-loop wiring, compile-verified
// only). No `.mat` change (water.mat already samples
// `uRefractionMap`); its stale stereo comment is
// corrected, as are the stale 'unconsumed' notes on the
// mono pass.
//
// This CLOSES O118.3 (cycle 118's "stereo samples the
// last mono-pass texture") and the per-eye half of
// O117.2; the other two known-unverified points
// (O118.1 possible double tone-mapping, O118.2 the
// transparent-blend ghost at low opacity) stay open —
// the trunk's water.mat comment keeps them, and so
// does this file.
//
// The macOS shape (translation, never a copy of the
// Android surface shape):
// - The trunk owns the two passes as fields on
//   `WorldRenderer`; macOS has no world view yet
//   (O87-1), so the owner is this dedicated class —
//   one owner per world-view window (one per surface),
//   like the mono pass (D117-4): each window has its
//   own viewport + camera, so its own pair of targets;
//   the session shares the R/D/P plans
//   (`macWaterPrimRefractionPlan`, per prim per sync),
//   not the targets.
// - The eye split is a HORIZONTAL split of ONE
//   window's viewport (two halves of one window), not
//   two windows — macOS multi-window is separate
//   windows; the stereo split lives inside one window.
// - Resize has no `surfaceChanged` on macOS: the owner
//   is resized on the world-view window's size change
//   (the NSView frame / window resize in the world
//   view's layout pass), at the same cadence the
//   driving camera's projection is recomputed.
// - Keyboard-first: the passes take no input — the
//   stereo toggle itself is a menu-bar /
//   keyboard-shortcut decision for the world view, not
//   this chunk; window focus, not a tap, decides which
//   window's owner renders.
// - The backend factory vends one
//   `MacRefractionPassBackend` per eye; each eye
//   backend creates its own second View on the SAME
//   Scene and the SAME Camera as the mono pass (the
//   world view passes the same scene/camera into the
//   factory), water layer deselected — the trunk's
//   "same scene and camera as the mono pass" rule.
// - No live stereo preview exists in the macOS shell
//   yet — this piece is the contract + bind wiring +
//   doc, not a runnable stereo leg. Nothing on screen
//   changes until the world view lands (O87-1).
//
// No Xcode compile exists on this VM — Apple proof pending.

// MARK: - Eye

/// One eye of the stereoscopic preview: the left half
/// of the split screen (viewport x 0 ..< halfW) or the
/// right half (viewport x halfW ..< width). Trunk
/// `WorldRenderer.doFrame` stereo branch — `leftEye` /
/// `rightEye` from `cameraRig.resolveStereoEyes`.
enum MacStereoEye {
    /// The left eye (first half of the split screen).
    case left
    /// The right eye (second half of the split screen).
    case right
}

// MARK: - Backend factory

/// Vends one `MacRefractionPassBackend` per eye for a
/// `MacStereoRefractionPasses` owner. Each eye backend
/// creates its own second View on the SAME Scene and
/// the SAME Camera as the mono pass (the world view
/// passes the same scene/camera into the factory),
/// water layer deselected (`setLayerEnabled(
/// WATER_LAYER, false)` — the trunk's `RefractionPass`
/// init hunk, once per eye). The backend owns that
/// eye's View, colour + depth textures, and
/// RenderTarget; the pass state only decides WHEN the
/// backend must (re)create or destroy them.
protocol MacStereoRefractionPassBackendFactory: AnyObject {
    /// Create the backend for `eye` — its own second
    /// View on the mono pass's Scene + Camera, water
    /// layer deselected.
    func makeEyeBackend(eye: MacStereoEye) -> MacRefractionPassBackend
}

// MARK: - Passes

/// The per-eye refraction passes for one world-view
/// window's stereoscopic preview: one
/// `MacRefractionPass` per eye, each rendering the
/// behind-water scene from its eye's pose into its own
/// target at half the eye viewport — so the water in
/// each half of the split screen samples the scene
/// from its own eye instead of the last mono-pass
/// texture. Same scene and camera as the mono pass
/// (each pass reads whatever pose the shared camera
/// holds when it renders); resized on the window's
/// size change, rendered + bound per eye in the frame
/// loop, destroyed with the world view. The cubemap
/// capture has no per-eye pass and keeps sampling the
/// mono texture. Extra memory is two quarter-res
/// targets (each eye target is half its eye viewport,
/// which is half the full viewport — the same half-res
/// rule as the mono pass, at the stereo aspect
/// (halfW / height) the camera is projected with); the
/// pass render itself is unavoidable — each eye needs
/// its own behind-water scene.
///
/// The world view's stereo branch, per eye, in this
/// order (the trunk's `doFrame` stereo branch,
/// translated — the mono pass's `render()` doc carries
/// the mono branch):
/// 1. Set the main View viewport to the eye half.
/// 2. Set the camera pose from that eye
///    (`cameraRig.resolveStereoEyes` — the eye's
///    `lookAt`).
/// 3. Render this eye's pass ([render(eye:)]).
/// 4. Bind this eye's texture
///    (`MacWaterPrimSessionAdapter.
///    bindStereoEyeRefractionMap` — a null eye texture
///    leaves the current bind alone).
/// 5. Render the main view.
/// The binds land after `update()` and before each
/// main render, so they win over the ~1/s mono bind
/// `syncEnvironment` applies for that frame. Leaving
/// stereo, the mono branch restores the mono texture
/// (`MacWaterPrimSessionAdapter.
/// restoreMonoRefractionMap`) before the mono pass
/// render, instead of waiting up to a second for the
/// next environment sync.
final class MacStereoRefractionPasses {
    private let left: MacRefractionPass
    private let right: MacRefractionPass

    /// Create the two per-eye passes: the factory
    /// vends one backend per eye, each creating its
    /// own second View on the mono pass's Scene +
    /// Camera (water layer deselected). The targets do
    /// not exist until the first [resize].
    init(factory: MacStereoRefractionPassBackendFactory) {
        left = MacRefractionPass(backend: factory.makeEyeBackend(eye: .left))
        right = MacRefractionPass(backend: factory.makeEyeBackend(eye: .right))
    }

    /// The eye viewports for `viewportWidth`: the left
    /// eye takes `width / 2` (integer division) and
    /// the right eye the remainder (`width - width /
    /// 2`) — the trunk's `surfaceChanged` hunk, so an
    /// odd viewport loses the half pixel on the left
    /// and the right eye takes the extra column; the
    /// split never drops or double-counts a column
    /// (left + right == width exactly). Pure, so the
    /// vectors pin it without a backend.
    static func eyeViewportWidths(viewportWidth: Int) -> (left: Int, right: Int) {
        (viewportWidth / 2, viewportWidth - viewportWidth / 2)
    }

    /// (Re)create the per-eye targets at half each eye
    /// viewport: the left pass at `width / 2`, the
    /// right pass at `width - width / 2` (see
    /// [eyeViewportWidths]); each pass halves
    /// internally, so each eye target is half its eye
    /// viewport. No-op per eye once sized; the passes
    /// are ready whenever the mono pass is, so the
    /// stereo branch never binds a null eye texture
    /// once the window has been sized. Called by the
    /// world view on its size change — the macOS shape
    /// of the trunk's `surfaceChanged` call. ORDERING
    /// (cycle 136, trunk `a3349b9a`): resize only
    /// through `MacWaterPrimSessionAdapter.
    /// resizeRefractionPasses` — it unbinds the water
    /// refraction map, resizes the mono pass and then
    /// both eye passes, and rebinds the new mono
    /// texture — so no water material instance retains
    /// a reference to a texture destroyed inside the
    /// resize.
    func resize(viewportWidth: Int, viewportHeight: Int) {
        let widths = Self.eyeViewportWidths(viewportWidth: viewportWidth)
        left.resize(viewportWidth: widths.left, viewportHeight: viewportHeight)
        right.resize(viewportWidth: widths.right, viewportHeight: viewportHeight)
    }

    /// Render one eye's behind-water scene into its
    /// target. Must be called between
    /// `Renderer.beginFrame` and `endFrame`, AFTER the
    /// camera pose is set from that eye and BEFORE
    /// that eye's main render; no-op before the first
    /// [resize]. The caller owns the camera pose —
    /// each pass shares the main Camera, so it renders
    /// whatever the main view is about to render from
    /// that eye.
    func render(eye: MacStereoEye) {
        switch eye {
        case .left:
            left.render()
        case .right:
            right.render()
        }
    }

    /// One eye's refraction texture — the colour
    /// texture that eye's pass rendered into, for the
    /// frame loop to bind before that eye's main
    /// render. Nil until that eye's pass is resized
    /// (the trunk's `refractionPassLeft.texture` /
    /// `refractionPassRight.texture`); the bind driver
    /// leaves the current bind alone on nil instead
    /// of switching refraction off.
    func eyeTexture(_ eye: MacStereoEye) -> AnyObject? {
        switch eye {
        case .left:
            return left.texture
        case .right:
            return right.texture
        }
    }

    /// Destroy both per-eye passes — each destroys its
    /// target (RenderTarget, then both textures) and
    /// then its View, left then right. Called with the
    /// world view's teardown — the trunk's
    /// `WorldRenderer.destroy` hunk.
    func destroy() {
        left.destroy()
        right.destroy()
    }
}
