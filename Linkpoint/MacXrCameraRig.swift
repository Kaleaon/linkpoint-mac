// Linkpoint for macOS — the XR camera rig (Phase 6 spike step 1, mirror cycle 71).
//
// The pure-Swift mirror of the Android trunk's XR seam (`core/.../xr/`,
// design §9, session 274, Dec 2, 2026) — written from the design §9
// semantics directly, in macOS parameters. The trunk seam code is still
// in flight/uncommitted at this leg's start; cycle 72 re-verifies this
// file against the landed trunk and closes any drift.
//
// A head pose is a position ([Double] 3, SL world metres, z-up) plus an
// orientation quaternion ([Double] [x, y, z, w], the same convention as
// `Environment.directionFrom`, which rotates +X). Identity orientation
// looks along +X with up +Z — the trunk orbit camera's convention
// (`WorldRenderer` yaw 0 = +X, `lookAt` up (0, 0, 1)). Per eye:
//   forward = q·(1,0,0), up = q·(0,0,1), right = q·(0,1,0);
//   eye position = head position ± (IPD/2)·right (left eye −, right eye +);
//   eye target = eye position + forward — the exact triple Filament's
//   `Camera.lookAt(eye, target, up)` takes.
//
// Default IPD 0.064 m is the trunk fallback ONLY: the live path uses the
// per-eye poses from `xrLocateViews` verbatim (the runtime already applies
// the wearer's IPD); the IPD-derived split exists for the flat fallback
// and for procedural poses. Flat mode (no session): both eyes take the
// orbit camera's eye/target/up, so XR is a second presentation of the
// one world, never a second world pipeline.
//
// `fovToProjection` builds the asymmetric-frustum 4×4 (row-major
// [Double] 16, OpenGL clip convention: near → NDC z −1, far → +1) from
// the runtime's per-eye `XrFovf` (angleLeft/Right/Up/Down, radians) plus
// near/far. The symmetric helper from vertical FOV + aspect matches the
// flat world's 60° vertical (`WorldRenderer` `setProjection(60.0,
// aspect, …)`); the rig never re-derives the flat projection — the flat
// world keeps its own camera.
//
// NO NATIVE CODE HERE. No OpenXR session, swapchain, controller profile
// or in-headset UI is built in this step (bridge step 2, device-gated);
// no XR runtime is decided for macOS (there is no macOS XR runtime
// decision in this file — the probe in `MacXrRuntimeProbe` is
// runtime-agnostic). No Cardboard/GVR anywhere. On macOS the eye
// triples feed Filament on Metal once the bridge exists; until then
// this file is pure math, verified by the vectors in
// `cycle71-macos-xr-seam-vectors.py`.
//
// macOS PARAMETERS: mouse + keyboard input, multi-window resizable
// desktop UI, menu bar, macOS entitlements/sandbox and file-access
// conventions. None of those change this math — the rig is input- and
// window-agnostic by design — but the session that will own it on
// macOS is a desktop session, not a phone session: the flat fallback
// eye is the desktop orbit camera, and any future in-headset UI maps
// from the Pass-2 HUD/cockpit model, not from a phone layout.

/// A head pose: position in SL world metres (z-up) and an orientation
/// quaternion `[x, y, z, w]` that rotates +X.
public struct MacXrHeadPose {
    /// Head position, SL world metres, z-up. Exactly 3 elements.
    public var position: [Double]
    /// Orientation quaternion `[x, y, z, w]`. Exactly 4 elements.
    /// Identity `[0, 0, 0, 1]` looks along +X with up +Z.
    public var orientation: [Double]

    public init(position: [Double], orientation: [Double]) {
        precondition(position.count == 3, "MacXrHeadPose position must have 3 elements")
        precondition(orientation.count == 4, "MacXrHeadPose orientation must have 4 elements [x, y, z, w]")
        self.position = position
        self.orientation = orientation
    }

    /// Identity pose at the origin, looking along +X with up +Z.
    public static let identity = MacXrHeadPose(position: [0, 0, 0], orientation: [0, 0, 0, 1])
}

/// One eye's view: the exact triple Filament's
/// `Camera.lookAt(eye, target, up)` takes.
public struct MacXrEyeView: Equatable {
    /// Eye position, SL world metres, z-up.
    public var eye: [Double]
    /// Look target: eye + forward.
    public var target: [Double]
    /// Up direction.
    public var up: [Double]

    public init(eye: [Double], target: [Double], up: [Double]) {
        precondition(eye.count == 3 && target.count == 3 && up.count == 3,
                     "MacXrEyeView vectors must have 3 elements")
        self.eye = eye
        self.target = target
        self.up = up
    }
}

/// The per-eye view/projection math of the XR seam (design §9).
public enum MacXrCameraRig {

    /// Trunk fallback IPD, metres. The live path uses the per-eye poses
    /// from `xrLocateViews` verbatim (the runtime already applies the
    /// wearer's IPD); this value exists only for the flat fallback and
    /// for procedural poses.
    public static let defaultIPD: Double = 0.064

    /// The flat world's vertical field of view, degrees. The symmetric
    /// helper matches it; the rig never re-derives the flat projection.
    public static let flatVerticalFovDegrees: Double = 60.0

    // MARK: - Quaternion math (same convention as Environment.directionFrom)

    /// Rotates vector `v` by quaternion `q` ([x, y, z, w]).
    /// v' = v + 2 · cross(q.xyz, cross(q.xyz, v) + w · v).
    /// `q` is normalised first, so a non-unit quaternion still rotates
    /// correctly, and a zero-norm quaternion is the identity — the
    /// trunk `XrCameraRig.rotateVector` rule (cycle 72: this file
    /// previously rotated with the raw quaternion, which is wrong for
    /// non-unit quaternions with a non-zero xyz part).
    public static func rotate(_ v: [Double], by q: [Double]) -> [Double] {
        precondition(v.count == 3 && q.count == 4, "rotate needs a 3-vector and a 4-quaternion")
        let norm = (q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]).squareRoot()
        guard norm >= 1e-9 else { return v }
        let qx = q[0] / norm, qy = q[1] / norm, qz = q[2] / norm, qw = q[3] / norm
        // t = cross(q.xyz, v) + w * v
        let tx = qy * v[2] - qz * v[1] + qw * v[0]
        let ty = qz * v[0] - qx * v[2] + qw * v[1]
        let tz = qx * v[1] - qy * v[0] + qw * v[2]
        // v' = v + 2 * cross(q.xyz, t)
        return [
            v[0] + 2 * (qy * tz - qz * ty),
            v[1] + 2 * (qz * tx - qx * tz),
            v[2] + 2 * (qx * ty - qy * tx),
        ]
    }

    // MARK: - Per-eye views

    /// Per-eye views for a head pose. `ipd` is the interpupillary
    /// distance in metres (default: the trunk fallback 0.064 m).
    /// Left eye = head − (IPD/2)·right, right eye = head + (IPD/2)·right.
    public static func eyeViews(for headPose: MacXrHeadPose, ipd: Double = defaultIPD) -> (left: MacXrEyeView, right: MacXrEyeView) {
        let q = headPose.orientation
        let forward = rotate([1, 0, 0], by: q)
        let up = rotate([0, 0, 1], by: q)
        let right = rotate([0, 1, 0], by: q)
        let half = ipd / 2
        let head = headPose.position
        let leftEye = [head[0] - half * right[0], head[1] - half * right[1], head[2] - half * right[2]]
        let rightEye = [head[0] + half * right[0], head[1] + half * right[1], head[2] + half * right[2]]
        return (
            left: MacXrEyeView(
                eye: leftEye,
                target: [leftEye[0] + forward[0], leftEye[1] + forward[1], leftEye[2] + forward[2]],
                up: up),
            right: MacXrEyeView(
                eye: rightEye,
                target: [rightEye[0] + forward[0], rightEye[1] + forward[1], rightEye[2] + forward[2]],
                up: up)
        )
    }

    /// Flat mode (no session): both eyes take the orbit camera's
    /// eye/target/up, so XR is a second presentation of the one world,
    /// never a second world pipeline.
    public static func flatEyeViews(eye: [Double], target: [Double], up: [Double]) -> (left: MacXrEyeView, right: MacXrEyeView) {
        let view = MacXrEyeView(eye: eye, target: target, up: up)
        return (left: view, right: view)
    }

    // MARK: - Per-eye projection

    /// Asymmetric-frustum 4×4 (row-major [Double] 16, OpenGL clip
    /// convention: near → NDC z −1, far → +1) from the runtime's
    /// per-eye `XrFovf` angles (radians) plus near/far.
    public static func fovToProjection(angleLeft: Double, angleRight: Double,
                                       angleUp: Double, angleDown: Double,
                                       near: Double, far: Double) -> [Double] {
        precondition(near > 0 && far > near, "fovToProjection needs 0 < near < far")
        let left = tan(angleLeft) * near
        let right = tan(angleRight) * near
        let top = tan(angleUp) * near
        let bottom = tan(angleDown) * near
        let width = right - left
        let height = top - bottom
        let m00 = 2 * near / width
        let m11 = 2 * near / height
        let m02 = (right + left) / width
        let m12 = (top + bottom) / height
        let m22 = -(far + near) / (far - near)
        let m23 = -2 * far * near / (far - near)
        return [
            m00, 0, m02, 0,
            0, m11, m12, 0,
            0, 0, m22, m23,
            0, 0, -1, 0,
        ]
    }

    /// Symmetric projection from vertical FOV (degrees) + aspect.
    /// Matches the flat world's 60° vertical; the rig never re-derives
    /// the flat projection — this is the XR eye's own symmetric form.
    public static func symmetricProjection(verticalFovDegrees: Double, aspect: Double,
                                           near: Double, far: Double) -> [Double] {
        let half = (verticalFovDegrees * Double.pi / 180) / 2
        let tanHalf = tan(half)
        return fovToProjection(
            angleLeft: -atan(tanHalf * aspect),
            angleRight: atan(tanHalf * aspect),
            angleUp: atan(tanHalf),
            angleDown: -atan(tanHalf),
            near: near, far: far)
    }
}
