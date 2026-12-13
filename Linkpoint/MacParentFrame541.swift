import Foundation

// Mirror cycle 541 (macOS) — Android PR #341 "Fix
// parent-frame handling across SceneStore, CameraRig,
// and ViewerSession" (merge 1adc38c3, head dd4f72c0,
// base fea8865c, 9 files +386/-81), read exactly via
// PAT gh.py (GH_LIMIT=1000000).
//
// Android slice, three parent coordinate-frame fixes:
// 1. SceneStore: linear velocity/acceleration extrapolate
//    only for root objects (parentId == 0); parented
//    objects ignore vehicle-echoed linear kinematics so
//    seated avatars / child prims do not double-advance.
//    Angular velocity still dead-reckons locally for
//    root objects and non-avatar child prims (spinning
//    wheels/propellers), never for a parented avatar.
//    One shared predicate (squared epsilon 1e-6) drives
//    interpolatedLocalTransform, recordMotionState and
//    activeMovingLocalIds; extrapolation dt clamps to
//    MAX_EXTRAPOLATION_SECONDS 0.5; parent chains cap at
//    depth 8. Active movers expand to descendants (to
//    depth 8) for the per-frame update set, so a seated
//    avatar is refreshed by its vehicle without itself
//    counting as a mover.
// 2. CameraRig: live seat world frame (origin + rotation,
//    refreshed per frame from the seat parent's
//    interpolatedWorldTransform, cleared on stand-up)
//    rotates the simulator sit eye/at offsets into world
//    space; no frame falls back to avatar position +
//    identity. clearSitCamera and force-mouselook clear
//    offsets and frame; copyFrom carries all three.
//    Sit pose applies only when both offsets exist and
//    are not both zero; a zero at-offset centres on the
//    head, not the frame origin.
// 3. ViewerSession: resolveAvatarWorldPosition composes
//    the scene parent chain (worldTransform) and falls
//    back to coarse radar coordinates only when the
//    scene object or its parent chain is missing.
//    Distance, follow start/step and teleport-to-avatar
//    all consume the resolved world position instead of
//    the raw local (seated) position.
//
// Credited prior macOS work, not duplicated:
// MacSceneIndex.worldTransform (parent-chain composition,
// nil on missing parent), MacAutoPilot (cycle 184:
// distance/step over a caller-resolved target position),
// MotionInterpolation (velocity interpolation policy),
// MacSitLatch535 (sit/stand latch). No parent-frame
// kinematics predicate, sit-frame camera policy, or
// avatar world-position resolution existed — that is
// the gap. Base untouched (U-67; the kinematics
// predicate + world resolution are shared-core
// candidates, noted only).
//
// macOS translation, never an Android/iOS copy: one
// session-scoped parent-frame state shared by every
// window (all windows resolve the same sit pose from
// the same frame; per-window orbit/mouselook stays
// local), View-menu Sit Camera status, People-window
// Follow / Teleport enablement and distance labels for
// seated residents, VoiceOver labels naming the seat
// frame. Mouse + keyboard, multi-window resizable; no
// touch targets, bottom sheet, or safe-area copy. No
// file IO and no entitlement/sandbox change. Policy
// only; no SwiftUI/renderer wiring faked.
// UNVERIFIED-ON-APPLE (no Xcode here).
//
// Origin defects recorded, not copied:
// 1. updateSitFrame(origin, rotation) accepts a
//    half-frame (origin without rotation or rotation
//    without origin); resolve then mixes seat origin
//    with unrotated offsets, or avatar position with
//    seat-rotated offsets. Here the frame is one atomic
//    value: a half update clears it, and non-finite
//    origins / degenerate quaternions are rejected.
// 2. The renderer refreshes the sit frame from
//    parentId alone, even with no sit camera active, so
//    a stale frame can outlive clearSitCamera until the
//    next frame. Here frame updates are gated on
//    actually being seated on that parent, and stand-up
//    clears offsets + frame atomically.
// 3. resolveAvatarWorldPosition silently dropped
//    teleportToAvatar's coarse-z floor (coarse z was
//    coerced to at least the agent z, default 25) when
//    the four call sites unified. Here the resolution
//    carries its source and only the teleport consumer
//    re-applies the floor, to coarse results only —
//    scene-composed positions are never floored.
// 4. Non-finite kinematics were handled only by NaN
//    comparison fall-through. Here non-finite velocity /
//    acceleration / angular velocity is explicitly
//    inactive, and a non-finite dt extrapolates zero.

/// Region-space vector (SL metres, z-up), cycle-541
/// suffixed per the mac tree's duplicate-type rule.
struct MacVec3_541: Equatable {
    var x: Float
    var y: Float
    var z: Float

    static let zero = MacVec3_541(x: 0, y: 0, z: 0)

    var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }
    var lengthSquared: Float { x * x + y * y + z * z }

    static func + (a: MacVec3_541, b: MacVec3_541) -> MacVec3_541 {
        MacVec3_541(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z)
    }

    static func * (a: MacVec3_541, s: Float) -> MacVec3_541 {
        MacVec3_541(x: a.x * s, y: a.y * s, z: a.z * s)
    }
}

/// Quaternion (x, y, z, w), cycle-541 suffixed.
struct MacQuat541: Equatable {
    var x: Float
    var y: Float
    var z: Float
    var w: Float

    static let identity = MacQuat541(x: 0, y: 0, z: 0, w: 1)

    var isFinite: Bool {
        x.isFinite && y.isFinite && z.isFinite && w.isFinite
    }

    var lengthSquared: Float { x * x + y * y + z * z + w * w }

    /// Unit form, or nil for a degenerate/non-finite quat.
    var normalized: MacQuat541? {
        guard isFinite, lengthSquared > 1e-12 else { return nil }
        let inv = 1 / lengthSquared.squareRoot()
        return MacQuat541(
            x: x * inv, y: y * inv, z: z * inv, w: w * inv)
    }

    static func aroundZ(_ radians: Float) -> MacQuat541 {
        MacQuat541(
            x: 0, y: 0,
            z: sin(radians / 2), w: cos(radians / 2))
    }

    /// Hamilton product (apply `b`, then `self`).
    func multiplied(by b: MacQuat541) -> MacQuat541 {
        MacQuat541(
            x: w * b.x + x * b.w + y * b.z - z * b.y,
            y: w * b.y - x * b.z + y * b.w + z * b.x,
            z: w * b.z + x * b.y - y * b.x + z * b.w,
            w: w * b.w - x * b.x - y * b.y - z * b.z)
    }

    /// Rotate a vector; a degenerate quat rotates nothing
    /// (identity), never NaN.
    func rotate(_ v: MacVec3_541) -> MacVec3_541 {
        guard let q = normalized, v.isFinite else { return v }
        let u = MacVec3_541(x: q.x, y: q.y, z: q.z)
        let crossUV = MacVec3_541(
            x: u.y * v.z - u.z * v.y,
            y: u.z * v.x - u.x * v.z,
            z: u.x * v.y - u.y * v.x)
        let crossUCross = MacVec3_541(
            x: u.y * crossUV.z - u.z * crossUV.y,
            y: u.z * crossUV.x - u.x * crossUV.z,
            z: u.x * crossUV.y - u.y * crossUV.x)
        return v + crossUV * (2 * q.w) + crossUCross * 2
    }

    /// Dead-reckon by angular velocity (rad/s, parent
    /// frame) for `dt` seconds.
    func stepped(
        angularVelocity: MacVec3_541, dt: Float
    ) -> MacQuat541 {
        let speedSq = angularVelocity.lengthSquared
        guard angularVelocity.isFinite, dt > 0, speedSq > 0
        else { return self }
        let speed = speedSq.squareRoot()
        let half = speed * dt / 2
        let scale = sin(half) / speed
        let delta = MacQuat541(
            x: angularVelocity.x * scale,
            y: angularVelocity.y * scale,
            z: angularVelocity.z * scale,
            w: cos(half))
        return delta.multiplied(by: self).normalized ?? self
    }
}

/// One scene object in parent-frame terms. `parentId`
/// 0 is a root object (Android SimObject.parentId).
struct MacParentObject541: Equatable {
    let localId: Int64
    let parentId: Int64
    let isAvatar: Bool
    var position: MacVec3_541
    var rotation: MacQuat541
    var velocity: MacVec3_541 = .zero
    var acceleration: MacVec3_541 = .zero
    var angularVelocity: MacVec3_541 = .zero
}

/// Parent-frame kinematics + world composition
/// (Android SceneStore slice of PR #341).
enum MacParentKinematics541 {
    /// KINEMATICS_EPS_SQ: squared-magnitude threshold,
    /// strictly greater-than (Android `> 1e-6f`).
    static let kinematicsEpsSq: Float = 1e-6
    /// MAX_EXTRAPOLATION_SECONDS.
    static let maxExtrapolationSeconds: Float = 0.5
    /// Parent-chain / descendant depth cap.
    static let maxDepth = 8

    /// Linear dead-reckoning is root-only: a parented
    /// object's linear kinematics are the vehicle's,
    /// echoed, and already move it via the parent.
    static func hasActiveLocalLinear(
        _ o: MacParentObject541
    ) -> Bool {
        o.parentId == 0
            && ((o.velocity.isFinite
                    && o.velocity.lengthSquared
                        > kinematicsEpsSq)
                || (o.acceleration.isFinite
                    && o.acceleration.lengthSquared
                        > kinematicsEpsSq))
    }

    /// Angular dead-reckoning is local for roots and
    /// non-avatar children (wheels, propellers); a
    /// parented avatar's angular echo is the seat's.
    static func hasActiveLocalAngular(
        _ o: MacParentObject541
    ) -> Bool {
        (o.parentId == 0 || !o.isAvatar)
            && o.angularVelocity.isFinite
            && o.angularVelocity.lengthSquared
                > kinematicsEpsSq
    }

    static func hasActiveLocalKinematics(
        _ o: MacParentObject541
    ) -> Bool {
        hasActiveLocalLinear(o) || hasActiveLocalAngular(o)
    }

    /// Clamped extrapolation step: dt in [0, 0.5],
    /// non-finite dt is zero (never NaN-poison a pose).
    static func clampedDt(_ dt: Float) -> Float {
        guard dt.isFinite else { return 0 }
        return min(max(dt, 0), maxExtrapolationSeconds)
    }

    /// Interpolated local transform: linear term only
    /// for active-linear (root) objects, angular term
    /// only for active-angular objects; otherwise the
    /// stored local pose verbatim.
    static func extrapolatedLocal(
        _ o: MacParentObject541, dt: Float
    ) -> (position: MacVec3_541, rotation: MacQuat541) {
        let step = clampedDt(dt)
        guard step > 0 else { return (o.position, o.rotation) }
        var pos = o.position
        if hasActiveLocalLinear(o) {
            pos = o.position + o.velocity * step
                + o.acceleration * (0.5 * step * step)
        }
        var rot = o.rotation
        if hasActiveLocalAngular(o) {
            rot = o.rotation.stepped(
                angularVelocity: o.angularVelocity, dt: step)
        }
        return (pos, rot)
    }

    /// World transform composed up the parent chain.
    /// Nil when a parent is missing, the chain exceeds
    /// depth 8, or it cycles — the caller then falls
    /// back (coarse radar), never to the raw local pose.
    /// `dt` extrapolates each level by the same parent-
    /// frame rules (0 = stored poses).
    static func worldTransform(
        id: Int64,
        objects: [Int64: MacParentObject541],
        dt: Float = 0
    ) -> (position: MacVec3_541, rotation: MacQuat541)? {
        guard let start = objects[id] else { return nil }
        var local = extrapolatedLocal(start, dt: dt)
        var pos = local.position
        var rot = local.rotation
        var cur = start
        var seen: Set<Int64> = [start.localId]
        var depth = 0
        while cur.parentId != 0 {
            depth += 1
            guard depth <= maxDepth,
                let parent = objects[cur.parentId],
                !seen.contains(parent.localId)
            else { return nil }
            seen.insert(parent.localId)
            local = extrapolatedLocal(parent, dt: dt)
            pos = local.position + local.rotation.rotate(pos)
            rot = local.rotation.multiplied(by: rot)
            cur = parent
        }
        return (pos, rot.normalized ?? rot)
    }

    /// Objects that are movers in their own right
    /// (Android activeMovingCount basis).
    static func activeMovers(
        _ objects: [Int64: MacParentObject541]
    ) -> Set<Int64> {
        Set(objects.values
            .filter { hasActiveLocalKinematics($0) }
            .map(\.localId))
    }

    /// Per-frame update set: movers plus their
    /// descendants to depth 8 (Android
    /// activeMovingLocalIds). A seated avatar appears
    /// here via its vehicle, not as a mover itself.
    static func frameUpdateSet(
        _ objects: [Int64: MacParentObject541]
    ) -> Set<Int64> {
        var children: [Int64: [Int64]] = [:]
        for o in objects.values where o.parentId != 0 {
            children[o.parentId, default: []].append(o.localId)
        }
        var out = activeMovers(objects)
        var frontier = Array(out)
        var depth = 0
        while !frontier.isEmpty && depth < maxDepth {
            depth += 1
            var next: [Int64] = []
            for id in frontier {
                for child in children[id] ?? []
                where !out.contains(child) {
                    out.insert(child)
                    next.append(child)
                }
            }
            frontier = next
        }
        return out
    }
}

/// Live seat world frame: origin + rotation as ONE
/// atomic value (defect 1 fix).
struct MacSitFrame541: Equatable {
    let origin: MacVec3_541
    let rotation: MacQuat541

    init?(origin: MacVec3_541, rotation: MacQuat541) {
        guard origin.isFinite,
            let unit = rotation.normalized
        else { return nil }
        self.origin = origin
        self.rotation = unit
    }
}

/// Sit-camera state (Android CameraRig slice).
struct MacSitCamera541: Equatable {
    private(set) var eyeOffset: MacVec3_541?
    private(set) var atOffset: MacVec3_541?
    private(set) var frame: MacSitFrame541?

    /// Apply simulator sit offsets. Force-mouselook
    /// clears offsets AND frame (Android applySitCamera
    /// via clearSitCamera) and reports the mode switch.
    mutating func applySitCamera(
        eyeOffset: MacVec3_541,
        atOffset: MacVec3_541,
        forceMouselook: Bool
    ) -> Bool {
        if forceMouselook {
            clearSitCamera()
            return true
        }
        self.eyeOffset = eyeOffset.isFinite ? eyeOffset : nil
        self.atOffset = atOffset.isFinite ? atOffset : nil
        return false
    }

    mutating func clearSitCamera() {
        eyeOffset = nil
        atOffset = nil
        frame = nil
    }

    /// Per-frame seat-frame refresh, gated on actually
    /// being seated on a parent (defect 2 fix). A half
    /// frame (either side nil) or a degenerate frame
    /// clears instead of mixing frames (defect 1 fix);
    /// standing up clears frame + offsets atomically.
    /// Returns whether a live frame is now held.
    mutating func updateSitFrame(
        origin: MacVec3_541?,
        rotation: MacQuat541?,
        isSeated: Bool,
        parentId: Int64
    ) -> Bool {
        guard isSeated, parentId != 0 else {
            clearSitCamera()
            return false
        }
        guard let origin, let rotation,
            let next = MacSitFrame541(
                origin: origin, rotation: rotation)
        else {
            frame = nil
            return false
        }
        frame = next
        return true
    }

    /// Resolved sit pose, or nil when the sit camera
    /// does not apply (offsets missing or both zero —
    /// caller uses its orbit pose). With a live frame
    /// the offsets rotate in the seat world frame about
    /// the seat origin; without one they add to the
    /// avatar position unrotated. A zero at-offset
    /// centres on `headPosition` either way.
    func resolve(
        avatarPosition: MacVec3_541,
        headPosition: MacVec3_541
    ) -> (eye: MacVec3_541, center: MacVec3_541)? {
        guard let eyeOffset, let atOffset,
            eyeOffset != .zero || atOffset != .zero
        else { return nil }
        let origin = frame?.origin ?? avatarPosition
        func place(_ offset: MacVec3_541) -> MacVec3_541 {
            origin + (frame?.rotation.rotate(offset) ?? offset)
        }
        return (
            eye: place(eyeOffset),
            center: atOffset != .zero
                ? place(atOffset) : headPosition)
    }
}

/// Where a resolved avatar position came from; the
/// source drives consumer rules (defect 3 fix).
enum MacAvatarPositionSource541: Equatable {
    case sceneWorld
    case coarseRadar
}

struct MacAvatarResolution541: Equatable {
    let position: MacVec3_541
    let source: MacAvatarPositionSource541
}

/// Avatar world-position resolution (Android
/// ViewerSession slice): scene parent-chain first,
/// coarse radar only when the scene chain is missing.
enum MacAvatarWorld541 {
    static func resolve(
        sceneWorldPosition: MacVec3_541?,
        coarsePosition: MacVec3_541?
    ) -> MacAvatarResolution541? {
        if let sceneWorldPosition,
            sceneWorldPosition.isFinite {
            return MacAvatarResolution541(
                position: sceneWorldPosition,
                source: .sceneWorld)
        }
        if let coarsePosition, coarsePosition.isFinite {
            return MacAvatarResolution541(
                position: coarsePosition,
                source: .coarseRadar)
        }
        return nil
    }

    /// Convenience over a scene snapshot: compose the
    /// target's chain, else coarse. A seated target
    /// resolves to its seat-composed world position,
    /// never its raw local offset.
    static func resolve(
        targetId: Int64,
        objects: [Int64: MacParentObject541],
        coarsePosition: MacVec3_541?
    ) -> MacAvatarResolution541? {
        resolve(
            sceneWorldPosition: MacParentKinematics541
                .worldTransform(id: targetId, objects: objects)?
                .position,
            coarsePosition: coarsePosition)
    }

    /// 3D distance (Android computeDistanceToAvatar;
    /// agent defaults 128/128/30 when unknown).
    static func distance(
        myPosition: MacVec3_541?,
        target: MacAvatarResolution541
    ) -> Float {
        let my = myPosition
            ?? MacVec3_541(x: 128, y: 128, z: 30)
        let dx = target.position.x - my.x
        let dy = target.position.y - my.y
        let dz = target.position.z - my.z
        return (dx * dx + dy * dy + dz * dz).squareRoot()
    }

    /// Teleport target: coarse results keep the
    /// pre-PR-341 z floor (at least agent z, default
    /// 25); scene-composed positions are exact and
    /// never floored (defect 3 fix).
    static func teleportTarget(
        _ target: MacAvatarResolution541,
        agentZ: Float?
    ) -> MacVec3_541 {
        guard target.source == .coarseRadar else {
            return target.position
        }
        var pos = target.position
        pos.z = max(pos.z, agentZ ?? 25)
        return pos
    }
}

/// macOS presentation: one session frame shared by all
/// windows, View-menu status, People-window actions.
enum MacParentFramePresentation541 {
    /// View menu / menu-bar sit-camera status line.
    static func sitCameraStatus(
        _ camera: MacSitCamera541, isSeated: Bool
    ) -> String {
        if !isSeated { return "Sit Camera: not seated" }
        if camera.eyeOffset == nil {
            return "Sit Camera: seat default"
        }
        return camera.frame == nil
            ? "Sit Camera: scripted (seat frame pending)"
            : "Sit Camera: scripted (live seat frame)"
    }

    /// People-window Follow / Teleport enablement: a
    /// resolved position (scene or coarse) and not
    /// self. Identical in every window.
    static func canFollowOrTeleport(
        resolution: MacAvatarResolution541?,
        isSelf: Bool
    ) -> Bool {
        resolution != nil && !isSelf
    }

    /// Distance label; coarse-sourced distances are
    /// marked approximate so a seated resident's exact
    /// scene distance is never confused with radar.
    static func distanceLabel(
        _ target: MacAvatarResolution541,
        myPosition: MacVec3_541?
    ) -> String {
        let metres = MacAvatarWorld541.distance(
            myPosition: myPosition, target: target)
        let rounded = Int(metres.rounded())
        return target.source == .coarseRadar
            ? "≈\(rounded) m (radar)"
            : "\(rounded) m"
    }

    /// VoiceOver label for a seated resident row.
    static func seatedRowLabel(
        name: String, target: MacAvatarResolution541
    ) -> String {
        "\(name), seated, world position "
            + "\(Int(target.position.x.rounded())), "
            + "\(Int(target.position.y.rounded())), "
            + "\(Int(target.position.z.rounded()))"
    }
}
