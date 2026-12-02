import Foundation

// MARK: - Photo studio: poser (U-53, design §14) — macOS shell side
//
// The shared core owns the poser engine and the pose record
// (linkpoint-base `scene/Poser.kt`, read at base remote main
// `f251ca87` — `Poser` / `PoserSession` / `JointOverride` /
// `MotionState`, `POSE_FORMAT` "linkpoint-pose", `POSE_VERSION` 1;
// core half LANDED Nov 30, remote main `64bf57bc`, suite 955→986).
// This file mirrors the pane-level half in pure Swift and owns
// only the macOS half: the bone table the picker shows, the
// quaternion math the rotation steppers need, the per-joint
// override the pane edits, and the per-account pose-file layout.
// It never talks to the framework — the engine calls live in
// `PoserSessionAdapter.swift`, and the pose record's serial form
// is the core's own LLSD-XML string (`ViewerSession.savePose()` /
// `loadPose(xml:)`), never a Swift LLSD writer (the one-format
// owner rule, the cycle-52 AO precedent).
//
// macOS parameters: the poser is a pane of the app's Settings
// window (opened from the menu bar, ⌘,) plus the bone picker +
// precise numeric steppers below — mouse + keyboard first, no
// touch targets, no safe areas, no sheets. The iOS app has no
// menu bar and no Settings window; its poser UI is a sheet
// instead, and this pane does not copy it — there is nothing to
// copy from, and the two shells translate the same core verbs
// into their own parameters.
//
// Firestorm is the reference (Apple loop session 293, full read
// of fsposeranimator.h / fsposingmotion.h / fsjointpose.h /
// fsposestate.h / fspose.h/.cpp @ 4c731f55, 2,094 lines, refs in
// the Apple goal's hidden_files/refs/): a pose is a delta on
// top of the live joint — target rotation = delta * base,
// target position = delta + base, target scale = delta +
// baseScale — driven toward the target exponentially with
// τ = 0.25 s and a 1e-6 snap (the core's `INTERPOLATION_TIME` /
// `CLOSE_ENOUGH`), with mirror / clone / swap, whole-map
// undo/redo bounded to 64, and T-pose clearing the undo queue.

// MARK: - Quaternion + vector math (the core's Math.kt, transliterated)
//
// `MacQuat` is the core `Quat` (x, y, z, w, Float) in Swift, so
// the pane can build the rotation delta the steppers describe
// without touching the framework. The product is the core's
// standard Hamilton product (`Quat.times`, Math.kt:21-27), and
// the Euler conversion is the core's `mayaQuatXyz`
// (SkinningBounds.kt:196): XYZ order is `qz * qy * qx` in the
// standard product (apply X first, then Y, then Z) — NOT
// `qx * qy * qz`. The audit vector is (90°, 90°, 0°) → (0.5,
// 0.5, -0.5, 0.5) (audit F285.1 in the core KDoc); the vectors
// script checks it.

/// A rotation quaternion: x, y, z, w — the core `Quat`, in Swift.
struct MacQuat: Codable, Equatable {
    var x: Float
    var y: Float
    var z: Float
    var w: Float

    static let identity = MacQuat(x: 0, y: 0, z: 0, w: 1)

    /// The core's standard Hamilton product (`Quat.times`).
    static func * (a: MacQuat, b: MacQuat) -> MacQuat {
        MacQuat(
            x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
            y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
            z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
            w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z)
    }

    /// The conjugate (-x, -y, -z, w) — the inverse of a unit quaternion.
    func conjugated() -> MacQuat {
        MacQuat(x: -x, y: -y, z: -z, w: w)
    }

    /// The inverse rotation: the conjugate divided by the squared
    /// length; a zero quaternion inverts to identity (`Quat.inversed`).
    func inversed() -> MacQuat {
        let n = x * x + y * y + z * z + w * w
        guard n > 1e-12 else { return .identity }
        return MacQuat(x: -x / n, y: -y / n, z: -z / n, w: w / n)
    }

    /// The viewer's maya XYZ Euler order, in degrees: apply X
    /// first, then Y, then Z — `qz * qy * qx` in the standard
    /// product (`mayaQuatXyz`, SkinningBounds.kt:196). This is the
    /// order the steppers describe a rotation delta in, and the
    /// order the core's rest rotations are stored in.
    static func fromEulerXYZDegrees(_ euler: MacVec3) -> MacQuat {
        func axis(_ angleDegrees: Float, _ x: Float, _ y: Float, _ z: Float) -> MacQuat {
            let half = (Double(angleDegrees) * (Double.pi / 180.0)) / 2.0
            let s = Float(sin(half))
            return MacQuat(x: x * s, y: y * s, z: z * s, w: Float(cos(half)))
        }
        let qx = axis(euler.x, 1, 0, 0)
        let qy = axis(euler.y, 0, 1, 0)
        let qz = axis(euler.z, 0, 0, 1)
        return qz * qy * qx
    }

    /// True when this is (within float noise) the identity rotation.
    var isIdentity: Bool {
        abs(x) < 1e-6 && abs(y) < 1e-6 && abs(z) < 1e-6 && abs(w - 1) < 1e-6
    }
}

/// A 3-vector: x, y, z — the core `Vec3`, in Swift.
struct MacVec3: Codable, Equatable {
    var x: Float
    var y: Float
    var z: Float

    static let zero = MacVec3(x: 0, y: 0, z: 0)
    static let one = MacVec3(x: 1, y: 1, z: 1)

    static func + (a: MacVec3, b: MacVec3) -> MacVec3 {
        MacVec3(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z)
    }

    static func - (a: MacVec3, b: MacVec3) -> MacVec3 {
        MacVec3(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z)
    }

    static func * (a: MacVec3, s: Float) -> MacVec3 {
        MacVec3(x: a.x * s, y: a.y * s, z: a.z * s)
    }
}

// MARK: - The joint override (the core's JointOverride, in Swift)
//
// The pane edits one joint at a time and hands the finished
// delta to the adapter, which hands it to the core — the core
// owns the stored map, the interpolation, and the undo stack.
// This struct is the pane's edit buffer, not a second engine:
// nothing here applies a pose, and no pose is ever computed in
// Swift. A scale delta is saved by the core but NOT rendered
// (the core `JointPose` has no scale channel — Poser.kt KDoc);
// the pane says so next to the scale steppers, it never hides it.

/// One joint's poser delta, as the pane edits it.
struct MacJointOverride: Equatable {
    /// Multiplied on the left of the base rotation (identity = no change).
    var rotationDelta: MacQuat = .identity
    /// Added to the base position (nil = no change).
    var positionDelta: MacVec3? = nil
    /// Added to the base scale (nil = no change). Saved, not rendered.
    var scaleDelta: MacVec3? = nil
    /// Firestorm's zero-base: the delta is an absolute rotation, not
    /// one on top of the base (BVH mode — rotation-only in Firestorm).
    var zeroBase: Bool = false

    /// True when this override changes nothing.
    var isIdentity: Bool {
        rotationDelta.isIdentity && positionDelta == nil && scaleDelta == nil
    }

    static let empty = MacJointOverride()
}

// MARK: - The skeleton (the core's AvatarSkeleton, names only)
//
// The bone table is the core's `BONE_TABLE` (133 bones, incl. all
// 30 finger bones) and the 26 collision volumes — names, parents
// and groups only, copied verbatim from
// `AvatarSkeleton.kt` (generated from the official viewer's
// avatar_skeleton.xml @ cc3888cf). Rest poses, aliases and pivots
// stay in the core: the shell never needs them, and a second copy
// would drift. The vectors script checks this table name-for-name
// against the live core file; a core table change fails the
// vectors here rather than silently desyncing the picker.
//
// `isKnown` is the core's `AvatarSkeleton.isKnown` rule: a name
// is poseable when it is a bone or a collision volume. The core
// refuses unknown names (a typo must not create a phantom joint);
// the picker can only pick names from this table, so it cannot
// send one — the guard is the core's, this table is the pane's.

/// One poseable bone: name, parent bone (nil for the root), group.
struct MacBone: Equatable {
    var name: String
    var parent: String?
    var group: String
}

/// One poseable collision volume: name, parent bone.
struct MacCollisionVolume: Equatable {
    var name: String
    var parentBone: String
}

enum MacSkeleton {
    /// The 133 bones, in the core table's order (parents before children).
    static let bones: [MacBone] = [
        MacBone(name: "mPelvis", parent: nil, group: "Torso"),
        MacBone(name: "mSpine1", parent: "mPelvis", group: "Spine"),
        MacBone(name: "mSpine2", parent: "mSpine1", group: "Spine"),
        MacBone(name: "mTorso", parent: "mSpine2", group: "Torso"),
        MacBone(name: "mSpine3", parent: "mTorso", group: "Spine"),
        MacBone(name: "mSpine4", parent: "mSpine3", group: "Spine"),
        MacBone(name: "mChest", parent: "mSpine4", group: "Torso"),
        MacBone(name: "mNeck", parent: "mChest", group: "Torso"),
        MacBone(name: "mHead", parent: "mNeck", group: "Torso"),
        MacBone(name: "mSkull", parent: "mHead", group: "Extra"),
        MacBone(name: "mEyeRight", parent: "mHead", group: "Extra"),
        MacBone(name: "mEyeLeft", parent: "mHead", group: "Extra"),
        MacBone(name: "mFaceRoot", parent: "mHead", group: "Face"),
        MacBone(name: "mFaceEyeAltRight", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceEyeAltLeft", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceForeheadLeft", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceForeheadRight", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceEyebrowOuterLeft", parent: "mFaceRoot", group: "Eyes"),
        MacBone(name: "mFaceEyebrowCenterLeft", parent: "mFaceRoot", group: "Eyes"),
        MacBone(name: "mFaceEyebrowInnerLeft", parent: "mFaceRoot", group: "Eyes"),
        MacBone(name: "mFaceEyebrowOuterRight", parent: "mFaceRoot", group: "Eyes"),
        MacBone(name: "mFaceEyebrowCenterRight", parent: "mFaceRoot", group: "Eyes"),
        MacBone(name: "mFaceEyebrowInnerRight", parent: "mFaceRoot", group: "Eyes"),
        MacBone(name: "mFaceEyeLidUpperLeft", parent: "mFaceRoot", group: "Eyes"),
        MacBone(name: "mFaceEyeLidLowerLeft", parent: "mFaceRoot", group: "Eyes"),
        MacBone(name: "mFaceEyeLidUpperRight", parent: "mFaceRoot", group: "Eyes"),
        MacBone(name: "mFaceEyeLidLowerRight", parent: "mFaceRoot", group: "Eyes"),
        MacBone(name: "mFaceEar1Left", parent: "mFaceRoot", group: "Ears"),
        MacBone(name: "mFaceEar2Left", parent: "mFaceEar1Left", group: "Ears"),
        MacBone(name: "mFaceEar1Right", parent: "mFaceRoot", group: "Ears"),
        MacBone(name: "mFaceEar2Right", parent: "mFaceEar1Right", group: "Ears"),
        MacBone(name: "mFaceNoseLeft", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceNoseCenter", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceNoseRight", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceCheekLowerLeft", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceCheekUpperLeft", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceCheekLowerRight", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceCheekUpperRight", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceJaw", parent: "mFaceRoot", group: "Mouth"),
        MacBone(name: "mFaceChin", parent: "mFaceJaw", group: "Mouth"),
        MacBone(name: "mFaceTeethLower", parent: "mFaceJaw", group: "Mouth"),
        MacBone(name: "mFaceLipLowerLeft", parent: "mFaceTeethLower", group: "Lips"),
        MacBone(name: "mFaceLipLowerRight", parent: "mFaceTeethLower", group: "Lips"),
        MacBone(name: "mFaceLipLowerCenter", parent: "mFaceTeethLower", group: "Lips"),
        MacBone(name: "mFaceTongueBase", parent: "mFaceTeethLower", group: "Mouth"),
        MacBone(name: "mFaceTongueTip", parent: "mFaceTongueBase", group: "Mouth"),
        MacBone(name: "mFaceJawShaper", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceForeheadCenter", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceNoseBase", parent: "mFaceRoot", group: "Nose"),
        MacBone(name: "mFaceTeethUpper", parent: "mFaceRoot", group: "Mouth"),
        MacBone(name: "mFaceLipUpperLeft", parent: "mFaceTeethUpper", group: "Lips"),
        MacBone(name: "mFaceLipUpperRight", parent: "mFaceTeethUpper", group: "Lips"),
        MacBone(name: "mFaceLipCornerLeft", parent: "mFaceTeethUpper", group: "Lips"),
        MacBone(name: "mFaceLipCornerRight", parent: "mFaceTeethUpper", group: "Lips"),
        MacBone(name: "mFaceLipUpperCenter", parent: "mFaceTeethUpper", group: "Lips"),
        MacBone(name: "mFaceEyecornerInnerLeft", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceEyecornerInnerRight", parent: "mFaceRoot", group: "Face"),
        MacBone(name: "mFaceNoseBridge", parent: "mFaceRoot", group: "Nose"),
        MacBone(name: "mCollarLeft", parent: "mChest", group: "Arms"),
        MacBone(name: "mShoulderLeft", parent: "mCollarLeft", group: "Arms"),
        MacBone(name: "mElbowLeft", parent: "mShoulderLeft", group: "Arms"),
        MacBone(name: "mWristLeft", parent: "mElbowLeft", group: "Arms"),
        MacBone(name: "mHandMiddle1Left", parent: "mWristLeft", group: "Hand"),
        MacBone(name: "mHandMiddle2Left", parent: "mHandMiddle1Left", group: "Hand"),
        MacBone(name: "mHandMiddle3Left", parent: "mHandMiddle2Left", group: "Hand"),
        MacBone(name: "mHandIndex1Left", parent: "mWristLeft", group: "Hand"),
        MacBone(name: "mHandIndex2Left", parent: "mHandIndex1Left", group: "Hand"),
        MacBone(name: "mHandIndex3Left", parent: "mHandIndex2Left", group: "Hand"),
        MacBone(name: "mHandRing1Left", parent: "mWristLeft", group: "Hand"),
        MacBone(name: "mHandRing2Left", parent: "mHandRing1Left", group: "Hand"),
        MacBone(name: "mHandRing3Left", parent: "mHandRing2Left", group: "Hand"),
        MacBone(name: "mHandPinky1Left", parent: "mWristLeft", group: "Hand"),
        MacBone(name: "mHandPinky2Left", parent: "mHandPinky1Left", group: "Hand"),
        MacBone(name: "mHandPinky3Left", parent: "mHandPinky2Left", group: "Hand"),
        MacBone(name: "mHandThumb1Left", parent: "mWristLeft", group: "Hand"),
        MacBone(name: "mHandThumb2Left", parent: "mHandThumb1Left", group: "Hand"),
        MacBone(name: "mHandThumb3Left", parent: "mHandThumb2Left", group: "Hand"),
        MacBone(name: "mCollarRight", parent: "mChest", group: "Arms"),
        MacBone(name: "mShoulderRight", parent: "mCollarRight", group: "Arms"),
        MacBone(name: "mElbowRight", parent: "mShoulderRight", group: "Arms"),
        MacBone(name: "mWristRight", parent: "mElbowRight", group: "Arms"),
        MacBone(name: "mHandMiddle1Right", parent: "mWristRight", group: "Hand"),
        MacBone(name: "mHandMiddle2Right", parent: "mHandMiddle1Right", group: "Hand"),
        MacBone(name: "mHandMiddle3Right", parent: "mHandMiddle2Right", group: "Hand"),
        MacBone(name: "mHandIndex1Right", parent: "mWristRight", group: "Hand"),
        MacBone(name: "mHandIndex2Right", parent: "mHandIndex1Right", group: "Hand"),
        MacBone(name: "mHandIndex3Right", parent: "mHandIndex2Right", group: "Hand"),
        MacBone(name: "mHandRing1Right", parent: "mWristRight", group: "Hand"),
        MacBone(name: "mHandRing2Right", parent: "mHandRing1Right", group: "Hand"),
        MacBone(name: "mHandRing3Right", parent: "mHandRing2Right", group: "Hand"),
        MacBone(name: "mHandPinky1Right", parent: "mWristRight", group: "Hand"),
        MacBone(name: "mHandPinky2Right", parent: "mHandPinky1Right", group: "Hand"),
        MacBone(name: "mHandPinky3Right", parent: "mHandPinky2Right", group: "Hand"),
        MacBone(name: "mHandThumb1Right", parent: "mWristRight", group: "Hand"),
        MacBone(name: "mHandThumb2Right", parent: "mHandThumb1Right", group: "Hand"),
        MacBone(name: "mHandThumb3Right", parent: "mHandThumb2Right", group: "Hand"),
        MacBone(name: "mWingsRoot", parent: "mChest", group: "Wing"),
        MacBone(name: "mWing1Left", parent: "mWingsRoot", group: "Wing"),
        MacBone(name: "mWing2Left", parent: "mWing1Left", group: "Wing"),
        MacBone(name: "mWing3Left", parent: "mWing2Left", group: "Wing"),
        MacBone(name: "mWing4Left", parent: "mWing3Left", group: "Wing"),
        MacBone(name: "mWing4FanLeft", parent: "mWing3Left", group: "Wing"),
        MacBone(name: "mWing1Right", parent: "mWingsRoot", group: "Wing"),
        MacBone(name: "mWing2Right", parent: "mWing1Right", group: "Wing"),
        MacBone(name: "mWing3Right", parent: "mWing2Right", group: "Wing"),
        MacBone(name: "mWing4Right", parent: "mWing3Right", group: "Wing"),
        MacBone(name: "mWing4FanRight", parent: "mWing3Right", group: "Wing"),
        MacBone(name: "mHipRight", parent: "mPelvis", group: "Legs"),
        MacBone(name: "mKneeRight", parent: "mHipRight", group: "Legs"),
        MacBone(name: "mAnkleRight", parent: "mKneeRight", group: "Legs"),
        MacBone(name: "mFootRight", parent: "mAnkleRight", group: "Extra"),
        MacBone(name: "mToeRight", parent: "mFootRight", group: "Extra"),
        MacBone(name: "mHipLeft", parent: "mPelvis", group: "Legs"),
        MacBone(name: "mKneeLeft", parent: "mHipLeft", group: "Legs"),
        MacBone(name: "mAnkleLeft", parent: "mKneeLeft", group: "Legs"),
        MacBone(name: "mFootLeft", parent: "mAnkleLeft", group: "Extra"),
        MacBone(name: "mToeLeft", parent: "mFootLeft", group: "Extra"),
        MacBone(name: "mTail1", parent: "mPelvis", group: "Tail"),
        MacBone(name: "mTail2", parent: "mTail1", group: "Tail"),
        MacBone(name: "mTail3", parent: "mTail2", group: "Tail"),
        MacBone(name: "mTail4", parent: "mTail3", group: "Tail"),
        MacBone(name: "mTail5", parent: "mTail4", group: "Tail"),
        MacBone(name: "mTail6", parent: "mTail5", group: "Tail"),
        MacBone(name: "mGroin", parent: "mPelvis", group: "Groin"),
        MacBone(name: "mHindLimbsRoot", parent: "mPelvis", group: "Limb"),
        MacBone(name: "mHindLimb1Left", parent: "mHindLimbsRoot", group: "Limb"),
        MacBone(name: "mHindLimb2Left", parent: "mHindLimb1Left", group: "Limb"),
        MacBone(name: "mHindLimb3Left", parent: "mHindLimb2Left", group: "Limb"),
        MacBone(name: "mHindLimb4Left", parent: "mHindLimb3Left", group: "Limb"),
        MacBone(name: "mHindLimb1Right", parent: "mHindLimbsRoot", group: "Limb"),
        MacBone(name: "mHindLimb2Right", parent: "mHindLimb1Right", group: "Limb"),
        MacBone(name: "mHindLimb3Right", parent: "mHindLimb2Right", group: "Limb"),
        MacBone(name: "mHindLimb4Right", parent: "mHindLimb3Right", group: "Limb"),
    ]

    /// The 26 collision volumes, in the core table's order.
    static let collisionVolumes: [MacCollisionVolume] = [
        MacCollisionVolume(name: "PELVIS", parentBone: "mPelvis"),
        MacCollisionVolume(name: "BUTT", parentBone: "mPelvis"),
        MacCollisionVolume(name: "BELLY", parentBone: "mTorso"),
        MacCollisionVolume(name: "LEFT_HANDLE", parentBone: "mTorso"),
        MacCollisionVolume(name: "RIGHT_HANDLE", parentBone: "mTorso"),
        MacCollisionVolume(name: "LOWER_BACK", parentBone: "mTorso"),
        MacCollisionVolume(name: "CHEST", parentBone: "mChest"),
        MacCollisionVolume(name: "LEFT_PEC", parentBone: "mChest"),
        MacCollisionVolume(name: "RIGHT_PEC", parentBone: "mChest"),
        MacCollisionVolume(name: "UPPER_BACK", parentBone: "mChest"),
        MacCollisionVolume(name: "NECK", parentBone: "mNeck"),
        MacCollisionVolume(name: "HEAD", parentBone: "mHead"),
        MacCollisionVolume(name: "L_CLAVICLE", parentBone: "mCollarLeft"),
        MacCollisionVolume(name: "L_UPPER_ARM", parentBone: "mShoulderLeft"),
        MacCollisionVolume(name: "L_LOWER_ARM", parentBone: "mElbowLeft"),
        MacCollisionVolume(name: "L_HAND", parentBone: "mWristLeft"),
        MacCollisionVolume(name: "R_CLAVICLE", parentBone: "mCollarRight"),
        MacCollisionVolume(name: "R_UPPER_ARM", parentBone: "mShoulderRight"),
        MacCollisionVolume(name: "R_LOWER_ARM", parentBone: "mElbowRight"),
        MacCollisionVolume(name: "R_HAND", parentBone: "mWristRight"),
        MacCollisionVolume(name: "R_UPPER_LEG", parentBone: "mHipRight"),
        MacCollisionVolume(name: "R_LOWER_LEG", parentBone: "mKneeRight"),
        MacCollisionVolume(name: "R_FOOT", parentBone: "mAnkleRight"),
        MacCollisionVolume(name: "L_UPPER_LEG", parentBone: "mHipLeft"),
        MacCollisionVolume(name: "L_LOWER_LEG", parentBone: "mKneeLeft"),
        MacCollisionVolume(name: "L_FOOT", parentBone: "mAnkleLeft"),
    ]

    /// The picker groups, in the order the pane lists them:
    /// body first, then face, hands, and the extras last.
    /// (The core groups are per-bone; this order is the pane's.)
    static let pickerGroups: [String] = [
        "Torso", "Spine", "Arms", "Legs", "Hand", "Limb",
        "Face", "Eyes", "Ears", "Nose", "Mouth", "Lips",
        "Groin", "Tail", "Wing", "Extra",
    ]

    /// Every poseable name: the 133 bones plus the 26 volumes.
    static let allNames: Set<String> = {
        var names = Set(bones.map { $0.name })
        names.formUnion(collisionVolumes.map { $0.name })
        return names
    }()

    /// True when the core would accept this joint name
    /// (`AvatarSkeleton.isKnown`: a bone or a collision volume).
    static func isKnown(_ name: String) -> Bool {
        allNames.contains(name)
    }

    /// The bones in one picker group, in table order.
    static func bones(in group: String) -> [MacBone] {
        bones.filter { $0.group == group }
    }

    /// The children of one bone, in table order (the core's `childrenOf`).
    static func childrenOf(_ name: String) -> [MacBone] {
        bones.filter { $0.parent == name }
    }

    /// The bone with this name, or nil (the picker only offers table names).
    static func bone(named name: String) -> MacBone? {
        bones.first { $0.name == name }
    }
}

// MARK: - Pose files (per account, the core's LLSD-XML string verbatim)
//
// A saved pose is the core's own `ViewerSession.savePose()`
// string — LLSD-XML in the `linkpoint-pose` v1 record form
// (format / version 1 / delta_save / joints / motion_states) —
// stored verbatim under `~/Library/Application
// Support/Linkpoint/Poses/<account>/`. The shell never parses
// the string and never writes LLSD itself: loading is
// `ViewerSession.loadPose(xml:)` on the file's bytes, and a
// corrupt file fails safe to "no pose" (the core returns false
// and applies nothing). The record's joints are stored deltas
// (a delta-save, always — the overrides ARE deltas, Firestorm's
// own reason for delta saves); joints with no override are
// absent; `motion_states` is whatever the last
// `captureMotionStates` recorded. A record without a `version`
// loads as a legacy absolute pose (Firestorm's pre-format-4
// rule); unknown joint names are skipped, not failed.
//
// This layout mirrors the AO set files (`MacAoSetFile`): the
// same sanitised account directory, the same sanitised file
// names, the same per-account isolation. Presets are NOT files:
// a preset lives in the core session store
// (`ViewerSession.savePoserPreset` / `loadPoserPreset`) and
// dies with the session — the adapter lists them from the core,
// and the pane says so.

/// The per-account pose-file layout under Application Support.
enum MacPoseFile {
    /// The file extension for a saved pose (the core's LLSD-XML string).
    static let fileExtension = "pose"

    /// The account's pose directory. Nil while signed out.
    static func directory(for account: String?) -> URL? {
        guard let account else { return nil }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        return base?
            .appendingPathComponent("Linkpoint", isDirectory: true)
            .appendingPathComponent("Poses", isDirectory: true)
            .appendingPathComponent(sanitizedAccount(account), isDirectory: true)
    }

    /// The file for one pose name in one account. Nil while signed out.
    static func fileURL(for name: String, account: String?) -> URL? {
        directory(for: account)?
            .appendingPathComponent(sanitizedFileName(name))
            .appendingPathExtension(fileExtension)
    }

    /// The pose names on disk for one account, by file name, sorted.
    /// Empty while signed out or before the first pose is saved —
    /// an empty pose list, never an error.
    static func poseNames(for account: String?) -> [String] {
        guard let dir = directory(for: account),
              let files = try? FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil)
        else { return [] }
        return files
            .filter { $0.pathExtension == fileExtension }
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted()
    }

    /// The account directory name: `/`, `\` and control characters
    /// become `-` (the AO precedent — two accounts never collide
    /// into one directory, and a directory traversal cannot escape
    /// the Poses folder). An empty name becomes "Unknown".
    static func sanitizedAccount(_ account: String) -> String {
        var out = ""
        for scalar in account.unicodeScalars {
            if scalar == "/" || scalar == "\\" || scalar.value < 0x20 {
                out.append("-")
            } else {
                out.unicodeScalars.append(scalar)
            }
        }
        return out.isEmpty ? "Unknown" : out
    }

    /// The pose file name: `/`, `:` and control characters become
    /// `_` (the AO precedent). An empty name becomes "Untitled".
    static func sanitizedFileName(_ name: String) -> String {
        var out = ""
        for scalar in name.unicodeScalars {
            if scalar == "/" || scalar == ":" || scalar.value < 0x20 || scalar.value == 0 {
                out.append("_")
            } else {
                out.unicodeScalars.append(scalar)
            }
        }
        return out.isEmpty ? "Untitled" : out
    }
}
