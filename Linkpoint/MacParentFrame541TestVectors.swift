// Mirror cycle 541 pinned vectors —
// MacParentFrame541. Android PR #341 parent-frame
// semantics pinned on macOS parameters (shared session
// frame across windows, View-menu status, People-window
// actions). UNVERIFIED-ON-APPLE until first Xcode run.

import Foundation

enum MacParentFrame541Vectors {
    static func pinnedVectors541() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func near(
            _ a: MacVec3_541, _ x: Float, _ y: Float,
            _ z: Float, _ eps: Float = 1e-3
        ) -> Bool {
            abs(a.x - x) <= eps && abs(a.y - y) <= eps
                && abs(a.z - z) <= eps
        }
        typealias K = MacParentKinematics541
        typealias Obj = MacParentObject541

        // Predicate matrix: linear root-only, angular
        // root + non-avatar child, never parented avatar.
        let vel = MacVec3_541(x: 12, y: 0, z: 0)
        let spin = MacVec3_541(x: 0, y: 0, z: 1.5)
        func obj(
            _ id: Int64, parent: Int64, avatar: Bool,
            pos: MacVec3_541 = .zero,
            rot: MacQuat541 = .identity,
            v: MacVec3_541 = .zero,
            a: MacVec3_541 = .zero,
            w: MacVec3_541 = .zero
        ) -> Obj {
            Obj(
                localId: id, parentId: parent,
                isAvatar: avatar, position: pos,
                rotation: rot, velocity: v,
                acceleration: a, angularVelocity: w)
        }
        check("rootLinear", K.hasActiveLocalLinear(
            obj(1, parent: 0, avatar: false, v: vel)))
        check("childLinearIgnored", !K.hasActiveLocalLinear(
            obj(2, parent: 1, avatar: false, v: vel)))
        check("seatedAvatarLinearIgnored",
            !K.hasActiveLocalLinear(
                obj(3, parent: 1, avatar: true, v: vel)))
        check("seatedAvatarAngularIgnored",
            !K.hasActiveLocalAngular(
                obj(3, parent: 1, avatar: true, w: spin)))
        check("wheelAngularKept", K.hasActiveLocalAngular(
            obj(4, parent: 1, avatar: false, w: spin)))
        check("rootAvatarAngularKept",
            K.hasActiveLocalAngular(
                obj(5, parent: 0, avatar: true, w: spin)))
        // Epsilon is strict: dot == 1e-6 inactive.
        check("epsBoundary", !K.hasActiveLocalLinear(obj(
            6, parent: 0, avatar: false,
            v: MacVec3_541(x: 0.001, y: 0, z: 0)))
            && K.hasActiveLocalLinear(obj(
                6, parent: 0, avatar: false,
                v: MacVec3_541(x: 0.002, y: 0, z: 0))))
        check("nonFiniteInactive", !K.hasActiveLocalKinematics(
            obj(7, parent: 0, avatar: false,
                v: MacVec3_541(x: .nan, y: 0, z: 0),
                w: MacVec3_541(x: 0, y: 0, z: .infinity))))
        check("dtClamp", K.clampedDt(2) == 0.5
            && K.clampedDt(-1) == 0
            && K.clampedDt(.nan) == 0
            && K.clampedDt(0.25) == 0.25)

        // Android seated-avatar example: vehicle root
        // (100,50,25) v=(12,0,0) a=(4,0,0); seated avatar
        // local (0,0,0.5) with echoed kinematics. At
        // dt=0.25 parent x=103.125, avatar exactly
        // parent-composed (103.125,50,25.5), no drift.
        let vehicle = obj(
            200, parent: 0, avatar: false,
            pos: MacVec3_541(x: 100, y: 50, z: 25),
            v: vel, a: MacVec3_541(x: 4, y: 0, z: 0))
        let seated = obj(
            201, parent: 200, avatar: true,
            pos: MacVec3_541(x: 0, y: 0, z: 0.5),
            v: vel, a: MacVec3_541(x: 4, y: 0, z: 0),
            w: spin)
        let scene1: [Int64: Obj] = [200: vehicle, 201: seated]
        let parentT = K.worldTransform(
            id: 200, objects: scene1, dt: 0.25)
        let avatarT = K.worldTransform(
            id: 201, objects: scene1, dt: 0.25)
        check("vehicleExtrapolated",
            parentT.map { near($0.position, 103.125, 50, 25) }
                ?? false)
        check("seatedNoDoubleExtrapolation",
            avatarT.map {
                near($0.position, 103.125, 50, 25.5, 1e-4)
            } ?? false)
        check("moversVsFrameSet",
            K.activeMovers(scene1) == [200]
                && K.frameUpdateSet(scene1) == [200, 201])

        // Android wheel example: parent (40,20,22)
        // v=(8,0,0), wheel child local (1,0,0) echoed
        // linear + spin z=pi/2. dt=0.25: wheel world
        // (43,20,22), local yaw pi/8; both are movers.
        let hull = obj(
            300, parent: 0, avatar: false,
            pos: MacVec3_541(x: 40, y: 20, z: 22),
            v: MacVec3_541(x: 8, y: 0, z: 0))
        let wheel = obj(
            301, parent: 300, avatar: false,
            pos: MacVec3_541(x: 1, y: 0, z: 0),
            v: MacVec3_541(x: 8, y: 0, z: 0),
            w: MacVec3_541(x: 0, y: 0, z: Float.pi / 2))
        let scene2: [Int64: Obj] = [300: hull, 301: wheel]
        let wheelT = K.worldTransform(
            id: 301, objects: scene2, dt: 0.25)
        check("wheelFollowsParent",
            wheelT.map { near($0.position, 43, 20, 22) }
                ?? false)
        check("wheelLocalSpin",
            wheelT.map {
                abs(abs($0.rotation.z)
                    - sin(Float.pi / 16)) <= 1e-3
            } ?? false)
        check("wheelIsMover",
            K.activeMovers(scene2) == [300, 301])

        // Chain limits: 8 parents compose, 9 do not;
        // missing parent and cycles resolve nil.
        var chain: [Int64: Obj] = [:]
        for i in Int64(0)...9 {
            chain[i] = obj(
                i, parent: i == 9 ? 0 : i + 1,
                avatar: false,
                pos: MacVec3_541(x: 1, y: 0, z: 0))
        }
        check("depth8Composes",
            K.worldTransform(id: 1, objects: chain)
                .map { near($0.position, 9, 0, 0) } ?? false)
        check("depth9Nil",
            K.worldTransform(id: 0, objects: chain) == nil)
        check("missingParentNil", K.worldTransform(
            id: 201,
            objects: [201: obj(
                201, parent: 9999, avatar: true)]) == nil)
        check("cycleNil", K.worldTransform(
            id: 1,
            objects: [
                1: obj(1, parent: 2, avatar: false),
                2: obj(2, parent: 1, avatar: false),
            ]) == nil)

        // Sit camera: Android 90-degree yaw example.
        // Seat (180,90,25) rotZ(+90), eye (-3,0,1.5) ->
        // (180,87,26.5), at (1,0,0.8) -> (180,91,25.8).
        var cam = MacSitCamera541()
        check("applyNoForce", !cam.applySitCamera(
            eyeOffset: MacVec3_541(x: -3, y: 0, z: 1.5),
            atOffset: MacVec3_541(x: 1, y: 0, z: 0.8),
            forceMouselook: false))
        check("frameAccepted", cam.updateSitFrame(
            origin: MacVec3_541(x: 180, y: 90, z: 25),
            rotation: .aroundZ(Float.pi / 2),
            isSeated: true, parentId: 700))
        let avatarPos = MacVec3_541(x: 180, y: 90, z: 25.5)
        let head = MacVec3_541(x: 180, y: 90, z: 27.12)
        let pose = cam.resolve(
            avatarPosition: avatarPos, headPosition: head)
        check("sitEyeRotated",
            pose.map { near($0.eye, 180, 87, 26.5, 1e-4) }
                ?? false)
        check("sitCenterRotated",
            pose.map { near($0.center, 180, 91, 25.8, 1e-4) }
                ?? false)
        // Half-frame clears, fallback is avatar + raw.
        check("halfFrameClears", !cam.updateSitFrame(
            origin: MacVec3_541(x: 180, y: 90, z: 25),
            rotation: nil, isSeated: true, parentId: 700)
            && cam.frame == nil)
        let fallback = cam.resolve(
            avatarPosition: avatarPos, headPosition: head)
        check("sitFallback",
            fallback.map {
                near($0.eye, 177, 90, 27)
                    && near($0.center, 181, 90, 26.3)
            } ?? false)
        // Zero at-offset centres on head, frame or not.
        var cam2 = MacSitCamera541()
        _ = cam2.applySitCamera(
            eyeOffset: MacVec3_541(x: -3, y: 0, z: 1.5),
            atOffset: .zero, forceMouselook: false)
        _ = cam2.updateSitFrame(
            origin: MacVec3_541(x: 180, y: 90, z: 25),
            rotation: .aroundZ(Float.pi / 2),
            isSeated: true, parentId: 700)
        check("zeroAtCentresHead",
            cam2.resolve(
                avatarPosition: avatarPos,
                headPosition: head)?.center == head)
        // Both-zero offsets: sit camera does not apply.
        var cam3 = MacSitCamera541()
        _ = cam3.applySitCamera(
            eyeOffset: .zero, atOffset: .zero,
            forceMouselook: false)
        check("bothZeroNoPose", cam3.resolve(
            avatarPosition: avatarPos,
            headPosition: head) == nil)
        // Stand-up clears offsets + frame atomically;
        // force-mouselook does the same and reports.
        check("standClearsAll", !cam.updateSitFrame(
            origin: nil, rotation: nil,
            isSeated: false, parentId: 0)
            && cam.eyeOffset == nil && cam.frame == nil)
        var cam4 = MacSitCamera541()
        _ = cam4.applySitCamera(
            eyeOffset: MacVec3_541(x: -3, y: 0, z: 1.5),
            atOffset: MacVec3_541(x: 1, y: 0, z: 0.8),
            forceMouselook: false)
        _ = cam4.updateSitFrame(
            origin: MacVec3_541(x: 180, y: 90, z: 25),
            rotation: .identity,
            isSeated: true, parentId: 700)
        let snapshot = cam4
        check("snapshotCarriesFrame",
            snapshot.frame != nil
                && snapshot.eyeOffset == cam4.eyeOffset)
        check("forceMouselookClears", cam4.applySitCamera(
            eyeOffset: .zero, atOffset: .zero,
            forceMouselook: true)
            && cam4.eyeOffset == nil && cam4.frame == nil)
        check("degenerateFrameRejected",
            MacSitFrame541(
                origin: .zero,
                rotation: MacQuat541(
                    x: 0, y: 0, z: 0, w: 0)) == nil)

        // Avatar world resolution: Android example, seat
        // (180,90,25), avatar local (0,0,0.5) resolves
        // (180,90,25.5); distance from (170,90,25.5)=10.
        let seat = obj(
            700, parent: 0, avatar: false,
            pos: MacVec3_541(x: 180, y: 90, z: 25))
        let friend = obj(
            701, parent: 700, avatar: true,
            pos: MacVec3_541(x: 0, y: 0, z: 0.5))
        let resolved = MacAvatarWorld541.resolve(
            targetId: 701,
            objects: [700: seat, 701: friend],
            coarsePosition: MacVec3_541(x: 1, y: 1, z: 1))
        check("seatedWorldResolved",
            resolved.map {
                $0.source == .sceneWorld
                    && near($0.position, 180, 90, 25.5)
            } ?? false)
        check("seatedDistance", resolved.map {
            abs(MacAvatarWorld541.distance(
                myPosition: MacVec3_541(
                    x: 170, y: 90, z: 25.5),
                target: $0) - 10) <= 1e-3
        } ?? false)
        // Missing parent -> coarse (210,120,40), marked.
        let orphan = obj(
            702, parent: 9999, avatar: true,
            pos: MacVec3_541(x: 0, y: 0, z: 0.5))
        let coarse = MacAvatarWorld541.resolve(
            targetId: 702, objects: [702: orphan],
            coarsePosition: MacVec3_541(x: 210, y: 120, z: 40))
        check("coarseFallback",
            coarse.map {
                $0.source == .coarseRadar
                    && near($0.position, 210, 120, 40)
            } ?? false)
        check("unresolvableNil", MacAvatarWorld541.resolve(
            targetId: 702, objects: [702: orphan],
            coarsePosition: nil) == nil)
        // Teleport z floor: coarse only, agent z else 25;
        // scene positions never floored.
        let lowCoarse = MacAvatarResolution541(
            position: MacVec3_541(x: 210, y: 120, z: 4),
            source: .coarseRadar)
        check("teleportCoarseFloor",
            MacAvatarWorld541.teleportTarget(
                lowCoarse, agentZ: 30).z == 30
                && MacAvatarWorld541.teleportTarget(
                    lowCoarse, agentZ: nil).z == 25
                && MacAvatarWorld541.teleportTarget(
                    coarse!, agentZ: 30).z == 40)
        check("teleportSceneUnfloored", resolved.map {
            MacAvatarWorld541.teleportTarget(
                $0, agentZ: 99).z == 25.5
        } ?? false)

        // macOS presentation.
        typealias UI = MacParentFramePresentation541
        check("statusLines",
            UI.sitCameraStatus(cam, isSeated: false)
                == "Sit Camera: not seated"
                && UI.sitCameraStatus(snapshot, isSeated: true)
                    == "Sit Camera: scripted "
                        + "(live seat frame)")
        check("followGate",
            UI.canFollowOrTeleport(
                resolution: resolved, isSelf: false)
                && !UI.canFollowOrTeleport(
                    resolution: resolved, isSelf: true)
                && !UI.canFollowOrTeleport(
                    resolution: nil, isSelf: false))
        check("distanceLabels", resolved.map {
            UI.distanceLabel(
                $0,
                myPosition: MacVec3_541(
                    x: 170, y: 90, z: 25.5)) == "10 m"
        } ?? false && coarse.map {
            UI.distanceLabel(
                $0,
                myPosition: MacVec3_541(
                    x: 210, y: 120, z: 30))
                == "≈10 m (radar)"
        } ?? false)
        check("seatedRowLabel", resolved.map {
            UI.seatedRowLabel(name: "Seated Friend", target: $0)
                == "Seated Friend, seated, world position "
                    + "180, 90, 26"
        } ?? false)

        return failures
    }
}
