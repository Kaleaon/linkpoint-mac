import Foundation

// MARK: - Projector shadow-map motion invalidation, macOS
// (mirror cycle 603)
//
// Origin: Android 7f491180 (in bb0fb41b..361d97d5, the range
// whose primary was PR #683 minSdk 29) added one line in
// WorldRenderer.patchMovedDrawnTransforms: when a motion update
// lands on an object with no Drawn entry and
// staticInstancePool.updateMemberTransform reports an actual
// transform change, projectorShadowSceneMotionDirty is set.
// Without it a moving prim held only as a static-instance-pool
// member never invalidated the cached 512x512 projector depth
// map; its projected shadow froze until the 30-frame stale
// refresh. iOS landed the gated form in cycle 602
// (e0aa532b, ProjectorShadowMotionPolicy); macOS took the owed
// #776 ratchet that cycle, so this is the macOS leg of the
// same behaviour, translated — never copied from iOS.
//
// macOS state before this cycle: MacProjectorShadow576 covers
// the guarded uniform bind and MacSpotProjector the cone
// maths, but no scene-motion dirty tracking or redraw cadence
// contract existed. This policy is that pure contract: which
// motion marks the cached depth map dirty, and when the
// offscreen pass redraws (Android FilamentRenderPolicy
// shouldRedrawProjectorShadowPass /
// hasProjectorShadowPoseChanged constants and thresholds).
//
// Defect in the origin not copied: the 7f491180 call-site line
// marks dirty unconditionally on any changed static-pool
// member, even when no projector is bound or the member is
// nowhere near the projector cone — yet updateMemberTransform
// itself already marks dirty frustum-gated (previous OR new
// bound sphere intersecting the active projector frustum), as
// does applyTransformAndMarkProjectorShadow for Drawn objects.
// The unconditional line only adds redraws the gated logic
// deliberately skipped (and Android clears dirty state on the
// projector-inactive branch). Here marking stays
// frustum-gated (previous-or-new sphere) and dirty state is
// retained across inactive/occluded frames: an unchanged
// transform, a missing frustum, or a member outside the cone
// at both poses marks nothing.
//
// macOS parameters, distinct from iOS: multi-window desktop —
// one Tracker per window/scene view, each with its own bound
// projector (nearest textured spot for that window's camera)
// and its own cached depth map; marking or redrawing in one
// window never clears another window's dirty state. Rendering
// is not key-window gated (cycle 576): a visible non-key
// window still redraws on cadence, while an occluded or
// minimised window defers the decision whole and retains
// dirty state — it must not lose an invalidation it never
// rendered. Window resize never invalidates: the projector
// aspect is the prim's scale ratio, not the window's, and
// resize never rebinds the shadow map (576). Moderate load is
// Low Power Mode (where the hardware offers it) / serious-or-
// worse thermal state / GPU overload — a plugged-in desktop
// has no Battery Saver — and stretches the motion cadence
// from 3 to 6 frames. Filament on Metal over the base
// macosArm64/macosX64 frameworks. No mouse/keyboard/menu-bar
// surface: render-internal, diagnostics belong in the
// Graphics settings pane, no menu item. UNVERIFIED-ON-APPLE.

enum MacProjectorShadowMotion603 {
    /// Minimum projector origin translation (metres) that
    /// forces a redraw (Android
    /// PROJECTOR_SHADOW_POS_EPSILON_METERS).
    static let posePositionEpsilon = 0.01
    /// Minimum axis/up direction delta (1 - dot) that forces
    /// a redraw (Android PROJECTOR_SHADOW_DIR_EPSILON).
    static let poseDirectionEpsilon = 0.0001
    /// Minimum tanHalfFov/aspect/near/far delta that forces a
    /// redraw (Android PROJECTOR_SHADOW_FRUSTUM_EPSILON).
    static let poseFrustumEpsilon = 0.0001
    /// Redraw cadence during in-cone motion, in frames.
    static let motionCadenceFrames = 3
    /// Redraw cadence during motion under moderate load.
    static let moderateLoadCadenceFrames = 6
    /// Longest a cached depth map may be reused, in frames.
    static let maxStaleFrames = 30

    /// Bound-sphere radius floors from Android
    /// drawnBoundRadius: avatars/animesh get a generous sphere
    /// so a rigged mesh swinging limbs still invalidates;
    /// prims a small one.
    static let avatarBoundRadiusFloor = 2.5
    static let primBoundRadiusFloor = 0.5

    enum MotionKind: Equatable {
        case scene
        case avatar
    }

    /// The projector fields that alter light-space depth.
    /// Photometric fields (colour, focus, ambiance, falloff)
    /// are deliberately absent: they never force a depth
    /// redraw. No window fields either: window size, key
    /// status and occlusion never alter the depth map.
    struct Pose: Equatable {
        var localId: Int64
        var origin: [Double]
        var axis: [Double]
        var up: [Double]
        var tanHalfFov: Double
        var aspect: Double
        var near: Double
        var far: Double

        init(
            localId: Int64,
            origin: [Double],
            axis: [Double],
            up: [Double],
            tanHalfFov: Double,
            aspect: Double,
            near: Double,
            far: Double
        ) {
            self.localId = localId
            self.origin = origin
            self.axis = axis
            self.up = up
            self.tanHalfFov = tanHalfFov
            self.aspect = aspect
            self.near = near
            self.far = far
        }

        init(projector: MacSpotProjector) {
            self.init(
                localId: projector.localId,
                origin: [Double(projector.origin.x),
                         Double(projector.origin.y),
                         Double(projector.origin.z)],
                axis: [Double(projector.axis.x),
                       Double(projector.axis.y),
                       Double(projector.axis.z)],
                up: [Double(projector.up.x),
                     Double(projector.up.y),
                     Double(projector.up.z)],
                tanHalfFov: Double(projector.tanHalfFov),
                aspect: Double(projector.aspect),
                near: Double(projector.near),
                far: Double(projector.far)
            )
        }

        var isFinite: Bool {
            origin.count == 3 && axis.count == 3 && up.count == 3
                && (origin + axis + up).allSatisfy { $0.isFinite }
                && tanHalfFov.isFinite && aspect.isFinite
                && near.isFinite && far.isFinite
        }
    }

    /// Bound radius for a drawn/static-pool member from its
    /// world half extents. Non-finite or negative extents
    /// collapse to the floor rather than poisoning the
    /// frustum test.
    static func boundRadius(
        halfExtents: [Double],
        isAvatarOrAnimesh: Bool
    ) -> Double {
        let floor = isAvatarOrAnimesh
            ? avatarBoundRadiusFloor : primBoundRadiusFloor
        guard halfExtents.count == 3,
              halfExtents.allSatisfy({ $0.isFinite && $0 >= 0 })
        else { return floor }
        let r = sqrt(
            halfExtents[0] * halfExtents[0]
                + halfExtents[1] * halfExtents[1]
                + halfExtents[2] * halfExtents[2]
        )
        return max(r, floor)
    }

    private static func normalized(_ v: [Double]) -> [Double]? {
        guard v.count == 3, v.allSatisfy({ $0.isFinite }) else {
            return nil
        }
        let len = sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
        guard len > 0, len.isFinite else { return nil }
        return [v[0] / len, v[1] / len, v[2] / len]
    }

    private static func directionChanged(
        _ previous: [Double],
        _ current: [Double]
    ) -> Bool {
        guard let p = normalized(previous),
              let c = normalized(current)
        else { return true }
        let dot = min(max(p[0] * c[0] + p[1] * c[1] + p[2] * c[2], -1), 1)
        return 1 - dot >= poseDirectionEpsilon
    }

    /// True when any depth-relevant projector field moved past
    /// its epsilon. A non-finite pose on either side counts as
    /// changed: redraw rather than reuse a map whose frustum
    /// cannot be compared.
    static func poseChanged(previous: Pose, current: Pose) -> Bool {
        if previous.localId != current.localId { return true }
        guard previous.isFinite, current.isFinite else { return true }
        let dx = current.origin[0] - previous.origin[0]
        let dy = current.origin[1] - previous.origin[1]
        let dz = current.origin[2] - previous.origin[2]
        if dx * dx + dy * dy + dz * dz
            >= posePositionEpsilon * posePositionEpsilon {
            return true
        }
        if directionChanged(previous.axis, current.axis) { return true }
        if directionChanged(previous.up, current.up) { return true }
        return abs(previous.tanHalfFov - current.tanHalfFov)
                >= poseFrustumEpsilon
            || abs(previous.aspect - current.aspect)
                >= poseFrustumEpsilon
            || abs(previous.near - current.near) >= poseFrustumEpsilon
            || abs(previous.far - current.far) >= poseFrustumEpsilon
    }

    /// Mutable invalidation state one window's render host
    /// owns across frames. Value type: each window stores its
    /// own and mutates it in place on its render queue; no
    /// state is shared between windows.
    struct Tracker: Equatable {
        private(set) var sceneMotionDirty = false
        private(set) var avatarMoved = false
        private(set) var framesSinceRedraw = 0
        private(set) var wasActivePreviousFrame = false
        private(set) var lastPose: Pose?

        init() {}

        /// A transform actually changed for one member. Marks
        /// dirty only when the previous OR new bound sphere
        /// intersects this window's active projector frustum;
        /// pass nil for both when no projector is bound. This
        /// is the frustum-gated form of the Android 7f491180
        /// static-pool line (see header: the unconditional
        /// form is not copied). Returns whether anything was
        /// marked.
        @discardableResult
        mutating func markMotion(
            kind: MotionKind,
            transformChanged: Bool,
            previousInFrustum: Bool?,
            currentInFrustum: Bool?
        ) -> Bool {
            guard transformChanged,
                  previousInFrustum == true || currentInFrustum == true
            else { return false }
            switch kind {
            case .scene: sceneMotionDirty = true
            case .avatar: avatarMoved = true
            }
            return true
        }

        /// Motion whose members cannot be enumerated:
        /// motion-batch overflow, or a terrain heightfield
        /// update. Android marks scene dirty unconditionally
        /// for both; there is no sphere to gate on.
        mutating func markUnenumeratedSceneMotion() {
            sceneMotionDirty = true
        }

        /// Whether this window's offscreen depth pass redraws
        /// this frame. An occluded/minimised window defers
        /// whole (dirty state retained); key-window status
        /// never gates — a visible non-key window redraws on
        /// the same cadence. First active frame, invalid
        /// target, structural change, or projector pose change
        /// redraw immediately; motion redraws on the 3-frame
        /// cadence (6 under moderate load); a still scene
        /// refreshes at the 30-frame stale ceiling.
        func shouldRedraw(
            windowVisible: Bool,
            isKeyWindow: Bool,
            hasValidTarget: Bool,
            structuralVersionChanged: Bool,
            currentPose: Pose,
            moderateLoad: Bool
        ) -> Bool {
            _ = isKeyWindow
            guard windowVisible else { return false }
            guard hasValidTarget, wasActivePreviousFrame,
                  let lastPose
            else { return true }
            if structuralVersionChanged
                || MacProjectorShadowMotion603.poseChanged(
                    previous: lastPose, current: currentPose
                ) {
                return true
            }
            if sceneMotionDirty || avatarMoved {
                let cadence = moderateLoad
                    ? MacProjectorShadowMotion603
                        .moderateLoadCadenceFrames
                    : MacProjectorShadowMotion603.motionCadenceFrames
                return framesSinceRedraw
                    >= min(
                        cadence,
                        MacProjectorShadowMotion603.maxStaleFrames
                    )
            }
            return framesSinceRedraw
                >= MacProjectorShadowMotion603.maxStaleFrames
        }

        /// Bookkeeping after the frame's decision. A redraw
        /// clears both dirty flags and the frame counter; a
        /// skipped visible frame ages the cached map; an
        /// inactive-projector frame resets activeness (so the
        /// next active frame redraws) but retains dirty flags
        /// — they describe scene state, not the projector, and
        /// the first active redraw clears them. Occluded
        /// windows simply do not call this: their counter and
        /// flags wait with them.
        mutating func recordFrame(
            projectorActive: Bool,
            redrew: Bool,
            currentPose: Pose?
        ) {
            guard projectorActive else {
                wasActivePreviousFrame = false
                lastPose = nil
                framesSinceRedraw = 0
                return
            }
            wasActivePreviousFrame = true
            if redrew {
                sceneMotionDirty = false
                avatarMoved = false
                framesSinceRedraw = 0
                lastPose = currentPose
            } else {
                framesSinceRedraw += 1
            }
        }
    }
}
