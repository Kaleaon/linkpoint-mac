import Foundation

// Mirror cycle 454 (macOS): Android PR #112 pose/rigged-skinning
// unification (merge ea17f1bc, 5 files +412/-630). Vectors mirror
// the three FilamentSharedCoreTest additions: poser overrides
// self-only + dirty marking, mesh-only Animesh tracking +
// JellyDoll, and the unified rigged build/reskin decisions.
// Contract only — no live Metal world view yet; Apple proof
// pending, UNVERIFIED-ON-APPLE.

enum MacRiggedSkinningUnifyTestVectors {
    static func pinnedVectors454() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias C = MacAvatarPoseCoordinator

        // Poser overrides: changed map dirties, same map does not,
        // self-only application (Android test 1).
        let coordinator = C()
        coordinator.registerAvatar(MacAvatarPoseState(localId: 50))
        coordinator.registerAvatar(MacAvatarPoseState(localId: 51))
        let head = MacQuat(x: 0.1, y: -0.2, z: 0.3, w: 0.9)
        coordinator.selfPoserOverrides = ["mHead": head]
        check("poserDirties",
              coordinator.stateFor(avatarLocalId: 50)?.overridesDirty == true
              && coordinator.stateFor(avatarLocalId: 51)?.overridesDirty == true)
        coordinator.clearOverrideDirtyFlags()
        coordinator.selfPoserOverrides = ["mHead": head]
        check("poserSameMapNoDirty",
              coordinator.stateFor(avatarLocalId: 50)?.overridesDirty == false)
        check("poserSelfOnly",
              coordinator.poserOverrides(isSelf: true)["mHead"] == head
              && coordinator.poserOverrides(isSelf: false).isEmpty)
        coordinator.selfPoserOverrides = [:]
        check("poserClearDirties",
              coordinator.stateFor(avatarLocalId: 50)?.overridesDirty == true
              && coordinator.poserOverrides(isSelf: true).isEmpty)

        // Mesh-only Animesh tracking + JellyDoll guard (test 2).
        let tracked = C()
        check("meshAnimeshTracked",
              tracked.registerAnimeshIfMesh(
                  MacAnimeshPoseState(localId: 80), sculptKindIsMesh: true)
              && tracked.animeshStateFor(objectLocalId: 80) != nil)
        check("nonMeshAnimeshFiltered",
              !tracked.registerAnimeshIfMesh(
                  MacAnimeshPoseState(localId: 81), sculptKindIsMesh: false)
              && tracked.animeshStateFor(objectLocalId: 81) == nil)
        check("nonMeshEvictsTracked",
              !tracked.registerAnimeshIfMesh(
                  MacAnimeshPoseState(localId: 80), sculptKindIsMesh: false)
              && tracked.animeshStateFor(objectLocalId: 80) == nil)

        // Unified reskin decision: revision, JellyDoll, missing.
        var owner = MacAvatarPoseState(localId: 90)
        owner.poseRevision = 3
        tracked.registerAvatar(owner)
        check("reskinOnRevisionChange",
              tracked.riggedReskinDecision(
                  ownerLocalId: 90, isAnimesh: false,
                  appliedPoseRevision: 2) == .reskin(poseRevision: 3))
        check("reskinUpToDate",
              tracked.riggedReskinDecision(
                  ownerLocalId: 90, isAnimesh: false,
                  appliedPoseRevision: 3) == .upToDate)
        owner.jellyDolled = true
        tracked.registerAvatar(owner)
        check("reskinJellyDollSkip",
              tracked.riggedReskinDecision(
                  ownerLocalId: 90, isAnimesh: false,
                  appliedPoseRevision: 2) == .skipJellyDolled)
        check("reskinMissingState",
              tracked.riggedReskinDecision(
                  ownerLocalId: 404, isAnimesh: false,
                  appliedPoseRevision: -1) == .skipMissingState
              && tracked.riggedReskinDecision(
                  ownerLocalId: 404, isAnimesh: true,
                  appliedPoseRevision: -1) == .skipMissingState)
        var animesh = MacAnimeshPoseState(localId: 82)
        animesh.poseRevision = 5
        tracked.registerAnimesh(animesh)
        check("reskinAnimesh",
              tracked.riggedReskinDecision(
                  ownerLocalId: 82, isAnimesh: true,
                  appliedPoseRevision: 4) == .reskin(poseRevision: 5))

        // Unified build classification + static fallback.
        check("buildRiggedAttachment",
              C.riggedBuildKind(ownerAvatarLocalId: 90, isAnimesh: false,
                                sculptKindIsMesh: true, hasSkin: true,
                                anyFaceRigged: true) == .riggedAttachment)
        check("buildRiggedAnimesh",
              C.riggedBuildKind(ownerAvatarLocalId: nil, isAnimesh: true,
                                sculptKindIsMesh: true, hasSkin: true,
                                anyFaceRigged: true) == .riggedAnimesh)
        check("buildStaticFallback",
              C.riggedBuildKind(ownerAvatarLocalId: 90, isAnimesh: false,
                                sculptKindIsMesh: true, hasSkin: true,
                                anyFaceRigged: false) == .staticMesh
              && C.riggedBuildKind(ownerAvatarLocalId: nil, isAnimesh: true,
                                   sculptKindIsMesh: true, hasSkin: false,
                                   anyFaceRigged: true) == .staticMesh)
        check("buildNotThisPath",
              C.riggedBuildKind(ownerAvatarLocalId: nil, isAnimesh: false,
                                sculptKindIsMesh: true, hasSkin: true,
                                anyFaceRigged: true) == nil
              && C.riggedBuildKind(ownerAvatarLocalId: 90, isAnimesh: false,
                                   sculptKindIsMesh: false, hasSkin: true,
                                   anyFaceRigged: true) == nil)

        // Streaming priority: self always, distance strict <,
        // progressive off never.
        check("prioritizeSelf",
              C.shouldPrioritizeRiggedMesh(
                  progressiveStreaming: true, ownerAvatarLocalId: 7,
                  selfLocalId: 7, distance: 500, skinDistance: 32))
        check("prioritizeDistanceStrict",
              C.shouldPrioritizeRiggedMesh(
                  progressiveStreaming: true, ownerAvatarLocalId: nil,
                  selfLocalId: 7, distance: 31.9, skinDistance: 32)
              && !C.shouldPrioritizeRiggedMesh(
                  progressiveStreaming: true, ownerAvatarLocalId: nil,
                  selfLocalId: 7, distance: 32, skinDistance: 32))
        check("prioritizeProgressiveOff",
              !C.shouldPrioritizeRiggedMesh(
                  progressiveStreaming: false, ownerAvatarLocalId: 7,
                  selfLocalId: 7, distance: 1, skinDistance: 32))

        // Distance gate inclusive, GPU limit separate from CPU.
        check("distanceGateInclusive",
              C.riggedReskinWithinDistance(
                  dx: 3, dy: 4, dz: 0, isGpuSkinned: false,
                  maxSkinDistanceSquared: 25,
                  maxGpuSkinDistanceSquared: 9))
        check("distanceGateGpuLimit",
              !C.riggedReskinWithinDistance(
                  dx: 3, dy: 4, dz: 0, isGpuSkinned: true,
                  maxSkinDistanceSquared: 25,
                  maxGpuSkinDistanceSquared: 9)
              && C.riggedReskinWithinDistance(
                  dx: 3, dy: 0, dz: 0, isGpuSkinned: true,
                  maxSkinDistanceSquared: 25,
                  maxGpuSkinDistanceSquared: 9))
        check("boneCount",
              C.riggedBoneCount(useGpuSkinning: true, jointCount: 133) == 133
              && C.riggedBoneCount(useGpuSkinning: false, jointCount: 133) == 0)
        return failures
    }
}
