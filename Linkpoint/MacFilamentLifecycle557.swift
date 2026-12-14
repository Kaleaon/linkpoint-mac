import Foundation

// Mirror cycle 557 (macOS) — Android PR #549 Filament
// handle lifecycles + camera FOV reset on resize
// (merge 0a17ce48, head 82901461, 7f; on Android main
// 1f95026f, shipped state not asserted here).
//
// Credited prior mac coverage, untouched:
// MacReflectionsManager already owns the world skybox
// (install-new-then-destroy-old, retired texture after
// consumers rebind, destroy clears scene slot first);
// MacRefractionPass already orders target teardown
// before View teardown and requires water unbind before
// resize; MacWaterPrimRenderer / MacStudioBackdropMode
// carry the water and backdrop surfaces. This file fills
// ONLY the PR #549 delta those lack: an activeSkybox
// single-source-of-truth accessor contract, attach
// gating while a Studio backdrop overrides the world
// sky, explicit view.renderTarget detach before target
// destruction, swap-geometry-before-destroy-old buffer
// ordering with failure cleanup, and custom-FOV
// preservation across resize.
//
// macOS translation, never an iOS/Android copy: each
// window owns its Scene/View/Camera (multi-window), so
// lifecycle state is per-window and one window closing
// or live-resizing never detaches another window's
// handles; resize comes from the window's backing size
// (mouse drag / keyboard window tiling / full screen),
// FOV is a View-menu + keyboard-shortcut setting, and
// window close runs the same detach-then-destroy order
// as an explicit teardown. No new entitlements, no
// file-access change. Pure contract only; live Filament
// Metal wiring remains catch-up. UNVERIFIED-ON-APPLE.
//
// Defects in the origin deliberately NOT copied:
// (1) syncWall with a zero renderable instance still
// swapped references and destroyed the old face while
// the new face was never bound — here a missing
// instance destroys the NEW buffers and keeps the old
// binding, reporting deferred; (2) unvalidated FOV
// (NaN/inf/out-of-range would reach setProjection) —
// here non-finite falls back to last-applied (else 60)
// and finite values clamp to 10...170; (3) attach
// gating alone can leave a stale scene skybox if the
// backdrop exits without a restore — here backdrop exit
// is an explicit restore-active step; (4) partial
// allocation cleanup order was implicit — here every
// failure path names exactly which handles die and
// which stay bound.

/// Ordered native-handle steps. The backend executes
/// these verbatim; ordering IS the contract.
public enum MacHandleStep557: String, Equatable {
    case installNewSkyboxInScene
    case destroyOldSkybox
    case restoreActiveSkyboxInScene
    case clearSceneSkybox
    case destroyStudioSkybox
    case detachViewRenderTarget
    case destroyRenderTarget
    case destroyColorTexture
    case destroyDepthTexture
    case allocateNewBuffers
    case bindNewGeometry
    case swapBufferReferences
    case destroyOldBuffers
    case destroyNewBuffers
    case keepOldBinding
}

/// Skybox ownership: ReflectionsManager is the single
/// owner; the world view keeps NO second skybox field
/// and reads `activeSkybox` for flat-colour updates.
public enum MacSkyboxLifecycle557 {
    /// Environment sync / install / uninstall while a
    /// Studio backdrop may override the world sky.
    /// attach == !backdropOverridesWorldSky. When gated
    /// off, the owned skybox still swaps and the old one
    /// is destroyed, but the scene slot (holding the
    /// backdrop) is never overwritten — a 1 Hz env tick
    /// or dynamic-sky toggle cannot clobber the backdrop.
    public static func installSteps(
        backdropOverridesWorldSky: Bool
    ) -> [MacHandleStep557] {
        if backdropOverridesWorldSky {
            return [.destroyOldSkybox]
        }
        return [.installNewSkyboxInScene, .destroyOldSkybox]
    }

    /// Backdrop exit: restore the owned world skybox
    /// into the scene BEFORE destroying the backdrop
    /// skybox, so the scene never points at a destroyed
    /// handle for a frame.
    public static func backdropExitSteps()
        -> [MacHandleStep557] {
        [.restoreActiveSkyboxInScene, .destroyStudioSkybox]
    }

    /// Window close / renderer teardown: clear the
    /// scene slot before destroying whichever skybox
    /// (studio or world) it referenced.
    public static func teardownSteps(
        studioBackdropActive: Bool
    ) -> [MacHandleStep557] {
        studioBackdropActive
            ? [.clearSceneSkybox, .destroyStudioSkybox]
            : [.clearSceneSkybox, .destroyOldSkybox]
    }
}

/// Refraction target teardown, shared by resize and
/// destroy: detach the View's renderTarget FIRST, then
/// destroy target, colour, depth — never destroy a
/// handle the View still references. Idempotent: a
/// second call with nothing allocated is a no-op list
/// of just the (harmless) detach.
public enum MacRefractionLifecycle557 {
    public static func destroyTargetSteps(
        hasTarget: Bool
    ) -> [MacHandleStep557] {
        hasTarget
            ? [.detachViewRenderTarget, .destroyRenderTarget,
               .destroyColorTexture, .destroyDepthTexture]
            : [.detachViewRenderTarget]
    }
}

/// Water geometry buffer swap (wall + surface paths):
/// allocate/upload replacements and rebind via
/// setGeometry BEFORE swapping references or destroying
/// the previous GPU buffers, so the renderable never
/// references destroyed buffers.
public enum MacWaterBufferSwap557 {
    public enum Outcome: Equatable {
        case swapped
        case bindFailedKeptOld
        case noInstanceDeferred
        case allocationFailedKeptOld
    }

    public static func steps(
        allocationSucceeded: Bool,
        hasRenderableInstance: Bool,
        bindSucceeded: Bool
    ) -> (outcome: Outcome, steps: [MacHandleStep557]) {
        if !allocationSucceeded {
            // Partial allocation cleans up after itself;
            // the old buffers stay bound and valid.
            return (.allocationFailedKeptOld,
                    [.allocateNewBuffers, .destroyNewBuffers,
                     .keepOldBinding])
        }
        if !hasRenderableInstance {
            // Origin defect not copied: never swap/destroy
            // old when the new geometry cannot be bound.
            return (.noInstanceDeferred,
                    [.allocateNewBuffers, .destroyNewBuffers,
                     .keepOldBinding])
        }
        if !bindSucceeded {
            return (.bindFailedKeptOld,
                    [.allocateNewBuffers, .bindNewGeometry,
                     .destroyNewBuffers, .keepOldBinding])
        }
        return (.swapped,
                [.allocateNewBuffers, .bindNewGeometry,
                 .swapBufferReferences, .destroyOldBuffers])
    }
}

/// Camera projection on window resize: preserve the
/// user's custom vertical FOV (View menu / shortcut)
/// instead of resetting to a hardcoded 60, and record
/// lastAppliedFov = current so the frame loop's
/// change detection stays in sync (no redundant
/// re-apply, no missed apply).
public struct MacResizeProjection557: Equatable {
    public var fovDegrees: Double
    public var aspect: Double
    public var lastAppliedFov: Double

    public static let defaultFov = 60.0
    public static let minFov = 10.0
    public static let maxFov = 170.0

    public static func resolve(
        customFovDegrees: Double,
        lastAppliedFov: Double?,
        width: Int,
        height: Int
    ) -> MacResizeProjection557 {
        let fallback: Double
        if let last = lastAppliedFov, last.isFinite {
            fallback = min(max(last, minFov), maxFov)
        } else {
            fallback = defaultFov
        }
        let fov = customFovDegrees.isFinite
            ? min(max(customFovDegrees, minFov), maxFov)
            : fallback
        let aspect = Double(max(width, 0))
            / Double(max(height, 1))
        return MacResizeProjection557(
            fovDegrees: fov, aspect: aspect,
            lastAppliedFov: fov)
    }
}
