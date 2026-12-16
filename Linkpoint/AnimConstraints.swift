import Foundation

// MARK: - .anim joint constraints — POINT/PLANE solver (mirror cycle 175)
//
// A Swift mirror of the trunk's `feat(core): .anim joint constraints —
// POINT/PLANE solver, player collection, rig FK apply (Phase 1)`
// (landed remote Linkpoint-Android main `e62cc9fb`, parent exactly
// `d8dc1da7`, +729/−26, 5 files), read in full from the GitHub API by
// the macOS leg itself — never briefed from a summary alone. The trunk's
// commit message is the behaviour, quoted: "AnimConstraints.kt: chain
// shear toward the goal, viewer verlet relaxation (JOINT_LENGTH_K 0.7,
// max 20 iterations), shortest-arc fixups root-down, end joint keeps
// pre-solve world orientation, chainLength == 0 positional move in
// parent space, ease-window weight incl. the easeOutStop == 0 viewer
// quirk; GROUND / unknown-type / chain > 3 / unreachable skipped.
// Stateless first cut — deviations from the viewer documented in the
// file KDoc. AnimationPlayer.evaluate collects live animations'
// constraints into BlendedPose.constraints; AvatarRig.computePose
// solves after the first FK pass and re-runs FK with solved
// rotations/positions; AvatarRenderer treats constraints-only poses
// as non-null."
//
// Semantics follow Second Life's `LLKeyframeMotion::applyConstraint` /
// `applyConstraints` (`indra/llcharacter/llkeyframemotion.cpp`,
// constraint-type values and the chain-length notes from the SL Wiki
// "Internal Animation Format"), exactly as the trunk's file KDoc
// records them:
//
// - Constraint types: 0 = POINT (source volume is pulled straight at
//   the target point), 1 = PLANE (the target is projected onto the
//   plane through the keyframed source position whose normal points
//   from the target joint to the target point). Unknown types are
//   skipped.
// - `targetVolume == "GROUND"` constrains to the ground; there is no
//   ground in avatar-root space, so GROUND constraints are skipped
//   (recorded, not faked).
// - `chainLength` is NOT inclusive of the source bone itself: for
//   source `R_HAND` with chain length 2 the chain joints are
//   `R_LOWER_ARM` (elbow) and `R_UPPER_ARM` (shoulder). The chain is
//   the source joint's ancestors: index 0 is the source joint's
//   parent, index `chainLength` is the root. Per the wiki, chain
//   length 4 crashes the viewer and > 4 prevents the animation from
//   playing, so only 0..3 are applied here.
// - Weight is the constraint's own ease-window factor:
//   `min(clampRescale(time, easeInStart, easeInStop, 0, 1),
//   clampRescale(time, easeOutStart, easeOutStop, 1, 0))`, 0 before
//   `easeInStart`, 0 after `easeOutStop` — including the viewer's
//   quirk that `easeOutStop == 0` deactivates the constraint for any
//   `time > 0` while the weight formula itself treats 0 as "no
//   ease-out". Mirrored exactly.
// - A chain constraint shears the chain toward the goal (each
//   intermediate joint moves toward its keyframed position plus its
//   fraction of the source-to-target vector), relaxes the segment
//   lengths with the viewer's verlet step (`JOINT_LENGTH_K = 0.7`,
//   20 iterations max, early exit when every acceleration is below
//   `0.0005^2`), then rotates each chain joint root-down with a
//   shortest-arc fixup so its child points at the relaxed position.
//   The end joint keeps its pre-solve world orientation.
// - A `chainLength == 0` constraint is positional only: the source
//   joint's local position offset moves by `source_to_target *
//   weight` (in the source joint's parent space).
//
// Known deviations from the viewer (stateless first cut — the solver
// is a pure function of one frame, with no per-constraint state
// carried between frames), carried verbatim from the trunk KDoc:
// - The viewer smooths the reachability weight over frames (`mWeight`
//   lerps 0.3/frame toward 1 when the target is reachable, 0.1/frame
//   toward 0 when it is not) and keeps the previous frame's
//   intermediate positions in pelvis space (`mPositions`,
//   `mFixupDistanceRMS`) to smooth the shear. Here the reachability
//   weight is applied immediately (1 / 0) and each frame's
//   intermediate positions start from the keyframed pose. Constraints
//   are therefore slightly stiffer frame-to-frame than the viewer's.
// - The viewer scales the relaxation iteration count by the
//   character's pixel area (1..20); here it is always at most 20
//   with the same early exit.
// - The viewer's `velocities` array is uninitialised stack memory on
//   the first frame; here it starts at zero (the sane value).
// - The viewer requires every chain joint to have a joint-motion track
//   in the animation (deserialize fails otherwise). Here any rig joint
//   may be a chain joint: the procedural locomotion pose supplies
//   rotations the animation does not track, and the blended pose is
//   what the constraint operates on.
// - A `chainLength == 0` constraint moves the source joint itself
//   here. The viewer moves the END joint (`mJointStateIndices[0]`,
//   the source joint's parent) and only when its joint state has POS
//   usage (pelvis only in practice). The two agree on the source
//   point's world delta; this rig has no parent above `mPelvis` (it
//   is the root) and no POS-usage flags, so moving the source joint
//   is the adaptation that preserves the delta. The chainLength-0
//   tests pin it.
// - `targetDir` / `mUseTargetOffset` are parsed but unused by the
//   viewer's `applyConstraint` in this source version, so they are
//   unused here too.
//
// SEAM STATUS: macOS has no local `.anim` player, rig, or renderer
// anim path yet — the base owns playback and this shell consumes poses
// through the base `JointPose` (`AnimeshSessionAdapter.swift`). This
// file is pure functions the future local rig calls; nothing here
// plays an animation, drives a session, or touches a live avatar.
// The three adapter seams the trunk's other three files land are
// specified (not code) in `docs/ANIM-CONSTRAINTS-MACOS.md` — the
// exact names the future macOS player / rig / renderer must adopt:
// `MacBlendedPose.constraints` (player collection with sample time),
// solve-after-FK + re-run FK in the rig's `computePose`, and
// constraints-only poses counting as non-null in the renderer. Until
// the macOS player exists there is no decoder half to pin either:
// the trunk's `decoderReadsOneConstraintRecord` test (86-byte record,
// `AnimDecoder.decode`) has no macOS counterpart yet — it is a seam
// test, listed in the parity spec, not silently dropped.
//
// macOS parameters: this is shell-side pure Swift — no window, no
// view, no menu-bar surface, no entitlements, no file access. The
// solver runs on the same thread the future rig's FK runs on
// (main thread, per the D142.9 renderer rule); it opens no window and
// takes no input. The iOS shell translates the same trunk commit into
// its own parameters; this file does not copy it — there is nothing
// to copy from, and the two shells translate the same core verbs
// into their own parameters.
//
// MATH NOTE — why this file re-implements the small ops: mac-seed
// currently carries TWO top-level `MacVec3` / `MacQuat` definitions
// (`CameraPresets.swift`, which has `dot` / `cross` / `length` /
// `normalized` / `rotate` but no quat product or inverse, and
// `Poser.swift`, which has the Hamilton product / `inversed()` but
// no `dot` / `cross` / `length` / `normalized` / `rotate`). The app
// target therefore has a pre-existing duplicate-definition break
// (mac loop owns it; same class as the F651.12 `chromePlacementFor`
// error) — this file adds no new type and must not depend on which
// definition survives. Every op the solver needs is a private static
// helper here, built only on component access (`x` / `y` / `z` /
// `w`), the memberwise inits, `.zero` / `.identity`, and the `+` /
// `-` / `* scalar` operators both definitions provide. The one
// external call is `MacSlerpQuat.nlerp` (cycle 133), the trunk
// `KeyframeAnim.nlerpQuat` mirror, for partial-weight blending.
// Verified by the cycle-175 vectors (Python transliteration of this
// file, f32-rounded, against the trunk's `AnimConstraintsTest`
// numbers) — no Xcode here, Apple proof pending.

/// One `.anim` joint constraint, as decoded — the trunk's
/// `KeyframeAnim.AnimConstraint` (`AnimDecoder.kt:48-60`), field for
/// field. `targetDir` is parsed but unused by the viewer's
/// `applyConstraint` in this source version, so it is unused here
/// too; it is carried so a future decoder half can round-trip the
/// 86-byte record without changing this type.
struct MacAnimConstraint: Equatable {
    /// Chain length, NOT inclusive of the source bone itself
    /// (0..3 applied; 4 crashes the viewer, > 4 will not play).
    var chainLength: Int
    /// 0 = POINT, 1 = PLANE. Anything else is skipped.
    var constraintType: Int
    /// Joint whose volume is constrained (e.g. `"L_HAND"`).
    var sourceVolume: String
    /// Offset from the source joint, in the source joint's space.
    var sourceOffset: MacVec3
    /// Joint the constraint pulls toward (or `"GROUND"`, skipped).
    var targetVolume: String
    /// Offset from the target joint, in the target joint's space.
    var targetOffset: MacVec3
    /// Parsed, unused (see the file header).
    var targetDir: MacVec3
    /// Ease-window starts/stops, in animation-sample seconds.
    var easeInStart: Float
    var easeInStop: Float
    var easeOutStart: Float
    var easeOutStop: Float
}

/// One rig joint for the solver: name + parent name (nil for the
/// root). The trunk's `AvatarRig.JointDef` also carries the rest
/// position (`pos`); the solver takes per-joint local offsets as a
/// separate array (rest + shape morph + `.anim` position tracks,
/// scaled — the same values the FK pass used), so `pos` is not
/// repeated here.
struct MacRigJoint: Equatable {
    var name: String
    var parent: String?
}

/// `.anim` joint-constraint application — the trunk's
/// `AnimConstraints` (`AnimConstraints.kt`), in Swift.
enum MacAnimConstraints {

    /// Constraint type 0: pull the source volume straight at the target point.
    static let constraintTypePoint = 0

    /// Constraint type 1: pull the source volume at the target point projected onto a plane.
    static let constraintTypePlane = 1

    /// Target volume name the viewer reserves for a ground constraint.
    static let groundTargetVolume = "GROUND"

    /// Chain lengths above this are not applied (wiki: 4 crashes the viewer, > 4 will not play).
    static let maxAppliedChainLength = 3

    private static let jointLengthK: Float = 0.7
    private static let maxIterations = 20
    private static let minIterationCount = 1
    private static let minAccelerationSquared: Float = 0.0005 * 0.0005
    private static let unreachableSlop: Float = 0.95

    /// One live constraint with its animation-sample time, owning
    /// animation priority, sequence ID, and track ease weight
    /// (mirror cycle 672, Android PR #1105 `5172327e`).
    struct ConstraintApplication {
        var constraint: MacAnimConstraint
        var sampleTimeSec: Float
        var priority: Int = 0
        var sequenceId: Int = 0
        var trackWeight: Float = 1
    }

    /// Highest contributing `.anim` joint priority and its total
    /// claimed weight for one joint — the trunk `BlendedPose`
    /// `jointPriorities`/`jointWeights` pair (cycle 672). The future
    /// macOS player records these while blending; the solver
    /// arbitrates constraints against them.
    struct JointOwnership: Equatable {
        var priority: Int
        var weight: Float
    }

    /// Record keyframe ownership of a joint, trunk
    /// `recordOwnership` semantics: a strictly higher priority
    /// replaces, an equal priority keeps the larger weight, a lower
    /// priority is ignored, and weights at or below `1e-4` (after
    /// clamping to `0...1`) record nothing.
    static func recordOwnership(
        _ ownership: inout [String: JointOwnership],
        joint: String,
        priority: Int,
        weight: Float
    ) {
        let clamped = min(max(weight, 0), 1)
        if clamped <= 1e-4 { return }
        if let current = ownership[joint], current.weight > 0 {
            if priority > current.priority {
                ownership[joint] = JointOwnership(priority: priority, weight: clamped)
            } else if priority == current.priority && clamped > current.weight {
                ownership[joint] = JointOwnership(priority: priority, weight: clamped)
            }
        } else {
            ownership[joint] = JointOwnership(priority: priority, weight: clamped)
        }
    }

    /// Leftover blend weight in `0...1` available on a joint for a
    /// constraint at `(priority, sequenceId)`, after subtracting
    /// claims from strictly higher-priority keyframes or strictly
    /// higher `(priority, sequenceId)` constraints already applied
    /// this frame (trunk `availableJointWeight`). When both claims
    /// sit at the same priority they describe the same ownership, so
    /// the larger counts once instead of summing.
    static func availableJointWeight(
        priority: Int,
        sequenceId: Int,
        keyframeClaim: JointOwnership?,
        constraintClaim: (priority: Int, sequenceId: Int, weight: Float)?
    ) -> Float {
        var keyframeClaimed: Float = 0
        var keyframePriority = Int.min
        if let claim = keyframeClaim, claim.weight > 0, claim.priority > priority {
            keyframeClaimed = claim.weight
            keyframePriority = claim.priority
        }
        var constraintClaimed: Float = 0
        var constraintPriority = Int.min
        if let claim = constraintClaim, claim.weight > 0,
            claim.priority > priority || (claim.priority == priority && claim.sequenceId > sequenceId) {
            constraintClaimed = claim.weight
            constraintPriority = claim.priority
        }
        let claimed: Float
        if keyframeClaimed > 0 && constraintClaimed > 0 && keyframePriority == constraintPriority {
            claimed = max(keyframeClaimed, constraintClaimed)
        } else {
            claimed = min(max(keyframeClaimed + constraintClaimed, 0), 1)
        }
        return min(max(1 - claimed, 0), 1)
    }

    /// Record that a constraint at `(priority, sequenceId)` applied
    /// with `weight` on a joint (trunk `recordConstraintClaim`): a
    /// strictly higher priority replaces the claim, the same
    /// `(priority, sequenceId)` keeps the larger weight, anything
    /// else accumulates clamped to `0...1`.
    static func recordConstraintClaim(
        _ claims: inout [Int: (priority: Int, sequenceId: Int, weight: Float)],
        jointIdx: Int,
        priority: Int,
        sequenceId: Int,
        weight: Float
    ) {
        let clamped = min(max(weight, 0), 1)
        if clamped <= 0 { return }
        guard let current = claims[jointIdx], current.weight > 0 else {
            claims[jointIdx] = (priority, sequenceId, clamped)
            return
        }
        if priority > current.priority {
            claims[jointIdx] = (priority, sequenceId, clamped)
        } else if priority == current.priority && sequenceId == current.sequenceId {
            if clamped > current.weight {
                claims[jointIdx] = (priority, sequenceId, clamped)
            }
        } else {
            claims[jointIdx] = (current.priority, current.sequenceId, min(max(current.weight + clamped, 0), 1))
        }
    }

    /// Adjusted local rotations (full map: every input entry, chain
    /// joints replaced) plus extra local position offsets (only joints
    /// a `chainLength == 0` positional constraint moved).
    struct SolvedConstraints {
        var rotations: [String: MacQuat]
        var positions: [String: MacVec3]
    }

    // MARK: - Small ops (see the MATH NOTE in the file header)

    private static func dot(_ a: MacVec3, _ b: MacVec3) -> Float {
        a.x * b.x + a.y * b.y + a.z * b.z
    }

    private static func cross(_ a: MacVec3, _ b: MacVec3) -> MacVec3 {
        MacVec3(x: a.y * b.z - a.z * b.y, y: a.z * b.x - a.x * b.z, z: a.x * b.y - a.y * b.x)
    }

    private static func length(_ v: MacVec3) -> Float { sqrt(dot(v, v)) }

    private static func normalized(_ v: MacVec3) -> MacVec3 {
        let l = length(v)
        return l > 1e-12 ? v * (1 / l) : MacVec3(x: 0, y: 0, z: 1)
    }

    /// The core's standard Hamilton product (`Quat.times`, Math.kt).
    private static func quatMultiply(_ a: MacQuat, _ b: MacQuat) -> MacQuat {
        MacQuat(
            x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
            y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
            z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
            w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z)
    }

    /// The inverse rotation: the conjugate divided by the squared
    /// length; a zero quaternion inverts to identity (`Quat.inversed`).
    private static func quatInverse(_ q: MacQuat) -> MacQuat {
        let n = q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w
        guard n > 1e-12 else { return .identity }
        return MacQuat(x: -q.x / n, y: -q.y / n, z: -q.z / n, w: q.w / n)
    }

    /// Rotate a vector by a unit quaternion (the u-cross formula).
    private static func quatRotate(_ q: MacQuat, _ v: MacVec3) -> MacVec3 {
        let u = MacVec3(x: q.x, y: q.y, z: q.z)
        let t = cross(u, v) * 2
        return v + t * q.w + cross(u, t)
    }

    private static func normalizeQuat(_ q: MacQuat) -> MacQuat {
        let len = sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w)
        return len > 1e-6
            ? MacQuat(x: q.x / len, y: q.y / len, z: q.z / len, w: q.w / len)
            : .identity
    }

    /// The constraint's own ease-window weight at [timeSec], mirroring
    /// the viewer's early returns and weight formula exactly (see the
    /// file header).
    static func constraintWeight(_ c: MacAnimConstraint, _ timeSec: Float) -> Float {
        if timeSec < c.easeInStart { return 0 }
        if timeSec > c.easeOutStop { return 0 }
        if c.easeOutStop == 0 { return 1 }
        let easeIn = clampRescale(timeSec, c.easeInStart, c.easeInStop, 0, 1)
        let easeOut = clampRescale(timeSec, c.easeOutStart, c.easeOutStop, 1, 0)
        return min(max(min(easeIn, easeOut), 0), 1)
    }

    /// `clamp_rescale` with a guard for degenerate (zero-span) windows.
    static func clampRescale(_ value: Float, _ inMin: Float, _ inMax: Float, _ outMin: Float, _ outMax: Float) -> Float {
        if inMax - inMin <= 1e-9 { return value >= inMin ? outMax : outMin }
        let t = min(max((value - inMin) / (inMax - inMin), 0), 1)
        return outMin + t * (outMax - outMin)
    }

    /// Shortest-arc rotation taking [from] onto [to] (both need not be unit).
    static func shortestArc(_ from: MacVec3, _ to: MacVec3) -> MacQuat {
        if length(from) < 1e-9 || length(to) < 1e-9 { return .identity }
        let f = normalized(from)
        let t = normalized(to)
        let d = min(max(dot(f, t), -1), 1)
        if d > 1 - 1e-6 { return .identity }
        if d < -1 + 1e-6 {
            // 180 degrees: any axis perpendicular to `from` will do.
            let axis = abs(f.x) < 0.9 ? cross(MacVec3(x: 1, y: 0, z: 0), f) : cross(MacVec3(x: 0, y: 1, z: 0), f)
            let a = normalized(axis)
            return MacQuat(x: a.x, y: a.y, z: a.z, w: 0)
        }
        let c = cross(f, t)
        let q = MacQuat(x: c.x, y: c.y, z: c.z, w: 1 + d)
        return normalizeQuat(q)
    }

    /// World position of a volume: its joint's world position plus
    /// [offset] rotated by the joint's world rotation.
    private static func volumePos(_ jointIdx: Int, _ worldPositions: [MacVec3], _ worldRotations: [MacQuat], _ offset: MacVec3) -> MacVec3 {
        worldPositions[jointIdx] + quatRotate(worldRotations[jointIdx], offset)
    }

    /// Apply [applications] to the posed skeleton.
    ///
    /// [joints] is the rig (parent-before-child order); [localOffsets]
    /// the per-joint local offsets in parent space (rest + shape morph
    /// + `.anim` position tracks, scaled — the same values the FK pass
    /// used); [localRotations] the local rotations the FK pass used;
    /// [worldPositions]/[worldRotations] the FK result for those inputs.
    /// [forwardKinematics] re-runs the FK for new rotations / extra
    /// position offsets and returns the new world positions and
    /// rotations; it is called after each joint fixup so the next
    /// fixup sees live values, exactly as the viewer's live joints do.
    ///
    /// Constraints are sorted stably in descending
    /// `(priority, sequenceId)` order before solving and arbitrated
    /// against [jointOwnership] and previously applied
    /// higher-priority constraints (cycle 672): a constraint's
    /// effective weight is its ease weight times its clamped track
    /// weight, capped by the leftover weight on every joint it
    /// touches. Unknown volumes, unknown types, GROUND targets,
    /// out-of-range chain lengths, and zero-weight or fully
    /// suppressed constraints are skipped without touching the pose.
    ///
    /// macOS parameters: arbitration state is local to one solve —
    /// each window's avatar rig arbitrates independently, so a
    /// second resizable window never inherits another window's
    /// claims. Low Power Mode does not change arbitration (it is a
    /// correctness rule, not a quality knob); frame-rate reduction
    /// stays the renderer's decision. No menu-bar, keyboard, or
    /// mouse surface is involved.
    static func apply(
        joints: [MacRigJoint],
        localOffsets: [MacVec3],
        localRotations: [String: MacQuat],
        worldPositions: [MacVec3],
        worldRotations: [MacQuat],
        applications: [ConstraintApplication],
        jointOwnership: [String: JointOwnership] = [:],
        forwardKinematics: ([String: MacQuat], [String: MacVec3]) -> ([MacVec3], [MacQuat])
    ) -> SolvedConstraints {
        var jointIndex: [String: Int] = [:]
        for (i, j) in joints.enumerated() { jointIndex[j.name] = i }
        var rotations = localRotations
        var extraPositions: [String: MacVec3] = [:]
        var worldPos = worldPositions
        var worldRot = worldRotations

        var keyframeClaims: [Int: JointOwnership] = [:]
        for (name, claim) in jointOwnership {
            guard let idx = jointIndex[name] else { continue }
            let weight = claim.weight.isFinite ? min(max(claim.weight, 0), 1) : 0
            keyframeClaims[idx] = JointOwnership(priority: claim.priority, weight: weight)
        }
        var constraintClaims: [Int: (priority: Int, sequenceId: Int, weight: Float)] = [:]

        let orderedApps = applications.count <= 1
            ? applications
            : applications.sorted {
                $0.priority != $1.priority
                    ? $0.priority > $1.priority
                    : $0.sequenceId > $1.sequenceId
            }

        for app in orderedApps {
            let c = app.constraint
            let trackWeight = app.trackWeight.isFinite ? min(max(app.trackWeight, 0), 1) : 0
            let easeWeight = constraintWeight(c, app.sampleTimeSec) * trackWeight
            if easeWeight <= 1e-4 { continue }
            if c.constraintType != constraintTypePoint && c.constraintType != constraintTypePlane { continue }
            if c.targetVolume == groundTargetVolume { continue } // No ground in avatar-root space.
            guard let srcIdx = jointIndex[c.sourceVolume] else { continue }
            guard let tgtIdx = jointIndex[c.targetVolume] else { continue }
            let chainLength = c.chainLength
            if chainLength < 0 || chainLength > maxAppliedChainLength { continue }

            // Keyframed source point and target point (both in avatar-root space).
            let keyframeSourcePos = volumePos(srcIdx, worldPos, worldRot, c.sourceOffset)
            var targetPos = volumePos(tgtIdx, worldPos, worldRot, c.targetOffset)
            if c.constraintType == constraintTypePlane {
                var norm = targetPos - worldPos[tgtIdx]
                if length(norm) < 1e-9 {
                    norm = quatRotate(worldRot[srcIdx], c.sourceOffset * -1)
                }
                norm = normalized(norm)
                targetPos = keyframeSourcePos + norm * dot(targetPos - keyframeSourcePos, norm)
            }
            let sourceToTarget = targetPos - keyframeSourcePos

            if chainLength == 0 {
                let availableWeight = availableJointWeight(
                    priority: app.priority,
                    sequenceId: app.sequenceId,
                    keyframeClaim: keyframeClaims[srcIdx],
                    constraintClaim: constraintClaims[srcIdx])
                let weight = min(easeWeight, availableWeight)
                if weight <= 1e-4 { continue }
                // Simple positional constraint: move the source joint's
                // local position offset by source_to_target * weight,
                // expressed in the source joint's parent space.
                let parentIdx = joints[srcIdx].parent.flatMap { jointIndex[$0] }
                let parentRot = parentIdx.map { worldRot[$0] } ?? .identity
                let delta = quatRotate(quatInverse(parentRot), sourceToTarget * weight)
                let name = joints[srcIdx].name
                extraPositions[name] = (extraPositions[name] ?? .zero) + delta
                recordConstraintClaim(
                    &constraintClaims, jointIdx: srcIdx,
                    priority: app.priority, sequenceId: app.sequenceId, weight: weight)
                let (np, nr) = forwardKinematics(rotations, extraPositions)
                worldPos = np
                worldRot = nr
                continue
            }

            // Chain indices: index 0 is the source joint's parent, index
            // `chainLength` is the root (chainLength-th ancestor).
            var chain: [Int] = []
            chain.reserveCapacity(chainLength + 1)
            var cur = srcIdx
            var chainOk = true
            for _ in 0...chainLength {
                guard let parent = joints[cur].parent.flatMap({ jointIndex[$0] }) else {
                    chainOk = false
                    break
                }
                chain.append(parent)
                cur = parent
            }
            if !chainOk { continue }

            // Minimum available leftover weight across the chain: the
            // most-claimed joint caps the whole constraint.
            var minAvailableWeight: Float = 1
            for idx in chain {
                let available = availableJointWeight(
                    priority: app.priority,
                    sequenceId: app.sequenceId,
                    keyframeClaim: keyframeClaims[idx],
                    constraintClaim: constraintClaims[idx])
                if available < minAvailableWeight { minAvailableWeight = available }
            }
            if minAvailableWeight <= 1e-4 { continue }

            let rootIdx = chain[chainLength]
            let rootPos = worldPos[rootIdx]

            // Segment lengths from the current (keyframed) world positions.
            var jointLengths = [Float](repeating: 0, count: chainLength)
            jointLengths[0] = length(worldPos[chain[1]] - keyframeSourcePos)
            if chainLength > 1 {
                for j in 1..<chainLength {
                    jointLengths[j] = length(worldPos[chain[j]] - worldPos[chain[j + 1]])
                }
            }
            let totalLength = jointLengths.reduce(0, +) + length(keyframeSourcePos - worldPos[chain[0]])
            if totalLength <= 1e-9 { continue }
            var fractions = [Float](repeating: 0, count: chainLength)
            if chainLength > 1 {
                for j in 1..<chainLength {
                    fractions[j] = jointLengths[j] / totalLength
                }
            }

            // Reachability: the viewer smooths this over frames
            // (mWeight); the stateless cut applies it immediately.
            let toTarget = rootPos - targetPos
            let toTargetSq = dot(toTarget, toTarget)
            let reachable = toTargetSq * unreachableSlop <= totalLength * totalLength
            let baseWeight: Float = reachable ? easeWeight : 0
            let weight = min(baseWeight, minAvailableWeight)
            if weight <= 1e-4 { continue }

            // Shear the chain toward the goal, then relax segment lengths.
            var positions = [MacVec3](repeating: .zero, count: chainLength + 1)
            positions[0] = keyframeSourcePos + sourceToTarget * weight
            positions[chainLength] = rootPos
            if chainLength > 1 {
                for j in 1..<chainLength {
                    positions[j] = worldPos[chain[j]] + sourceToTarget * fractions[j]
                }
            }
            var velocities = [MacVec3](repeating: .zero, count: max(0, chainLength - 1))
            for iteration in 0..<maxIterations {
                var finished = 0
                if chainLength > 1 {
                    for j in 1..<chainLength {
                        let toChild = positions[j - 1] - positions[j]
                        let toParent = positions[j + 1] - positions[j]
                        let accel = toChild * ((length(toChild) - jointLengths[j - 1]) * jointLengthK)
                            + toParent * ((length(toParent) - jointLengths[j]) * jointLengthK)
                        if dot(accel, accel) < minAccelerationSquared { finished += 1 }
                        velocities[j - 1] = velocities[j - 1] * 0.7
                        positions[j] = positions[j] + velocities[j - 1] + accel * 0.5
                        velocities[j - 1] = velocities[j - 1] + accel
                    }
                }
                if iteration >= minIterationCount && finished == chainLength - 1 { break }
            }

            // Shortest-arc fixups, root down. The end joint keeps its
            // pre-solve world orientation.
            let endIdx = chain[0]
            let endWorldRotBefore = worldRot[endIdx]
            for j in stride(from: chainLength, through: 1, by: -1) {
                let curIdx = chain[j]
                let childIdx = chain[j - 1]
                let curRot = worldRot[curIdx]
                let targetAt = positions[j - 1] - positions[j]
                let currentAt: MacVec3
                if j == 1 {
                    currentAt = volumePos(srcIdx, worldPos, worldRot, c.sourceOffset) - worldPos[curIdx]
                } else {
                    let childOff = localOffsets[childIdx] + (extraPositions[joints[childIdx].name] ?? .zero)
                    currentAt = quatRotate(curRot, childOff)
                }
                let fixup = shortestArc(currentAt, targetAt)
                let targetWorldRot = quatMultiply(curRot, fixup)
                let parentIdx = joints[curIdx].parent.flatMap { jointIndex[$0] }
                let parentRot = parentIdx.map { worldRot[$0] } ?? .identity
                var targetLocal = quatMultiply(targetWorldRot, quatInverse(parentRot))
                if weight < 1 - 1e-6 {
                    let curLocal = rotations[joints[curIdx].name] ?? .identity
                    targetLocal = MacSlerpQuat.nlerp(curLocal, targetLocal, weight)
                }
                rotations[joints[curIdx].name] = normalizeQuat(targetLocal)
                let (np, nr) = forwardKinematics(rotations, extraPositions)
                worldPos = np
                worldRot = nr
            }
            let endParentIdx = joints[endIdx].parent.flatMap { jointIndex[$0] }
            let endParentRot = endParentIdx.map { worldRot[$0] } ?? .identity
            let endLocal = quatMultiply(endWorldRotBefore, quatInverse(endParentRot))
            if weight < 1 - 1e-6 {
                let curLocal = rotations[joints[endIdx].name] ?? .identity
                rotations[joints[endIdx].name] = MacSlerpQuat.nlerp(curLocal, normalizeQuat(endLocal), weight)
            } else {
                rotations[joints[endIdx].name] = normalizeQuat(endLocal)
            }
            for idx in chain {
                recordConstraintClaim(
                    &constraintClaims, jointIdx: idx,
                    priority: app.priority, sequenceId: app.sequenceId, weight: weight)
            }
            let (np, nr) = forwardKinematics(rotations, extraPositions)
            worldPos = np
            worldRot = nr
        }

        return SolvedConstraints(rotations: rotations, positions: extraPositions)
    }
}
