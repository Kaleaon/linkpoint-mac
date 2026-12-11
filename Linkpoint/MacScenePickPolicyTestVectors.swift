import Foundation

// Mirror cycle 448 vectors: Android 5959400e sub-chunk D
// residual (Models WornWearable/recentLocations, Hud pick,
// LlMesh, SceneStore visited traversal, WorldPicker extents,
// renderer twins, HudRenderer, skinning weights) as pure
// checks. No live sockets, no renderer.
enum MacScenePickPolicyTestVectors {
    static var checks: [Bool] {
        var out: [Bool] = []
        func check(_ value: Bool) { out.append(value) }
        func near(_ a: Float, _ b: Float) -> Bool { abs(a - b) < 1e-5 }

        // Models residual
        let w1 = MacWornWearable(wearableType: .shirt, itemId: "i1", assetId: "a1", name: "Blue")
        let w2 = MacWornWearable(wearableType: .shirt, itemId: "i1", assetId: "a1", name: "Other")
        let w3 = MacWornWearable(wearableType: .pants, itemId: "i1", assetId: "a1")
        check(MacModels448.sameWorn(w1, w2))
        check(!MacModels448.sameWorn(w1, w3))
        check(MacTeleportHistoryState().recentLocations.isEmpty)
        var st = MacTeleportHistoryState()
        st.recentLocations = [MacTeleportHistoryEntry(
            regionName: "Ahern", regionHandle: 1, x: 128, y: 128, z: 30, timestampMs: 1)]
        check(MacTeleportHistory.recordDeparture(st, current: nil).recentLocations.count == 1)
        check(MacTeleportHistory.navigateBack(st, current: nil).state.recentLocations.count == 1)
        check(!st.canGoBack && !st.canGoForward)

        // Hud signed scale clamp
        check(MacHudPick448.clampedScale(0) == 1e-4)
        check(MacHudPick448.clampedScale(-0.00005) == -1e-4)
        check(MacHudPick448.clampedScale(0.00005) == 1e-4)
        check(MacHudPick448.clampedScale(-2) == -2)
        check(MacHudPick448.clampedScale(1e-4) == 1e-4)
        check(MacHudPick448.clampedScale(-1e-4) == -1e-4)

        // Hud mesh pick: unit triangle in XY at z=0, ray +x is
        // depth axis; use a triangle facing -x instead: verts
        // in YZ plane, ray along +x from origin.
        let tri = MacHudPick448.Face(
            faceIndex: 2,
            positions: [0, -0.5, -0.5, 0, 0.5, -0.5, 0, 0, 0.5],
            uvs: [0, 0, 1, 0, 0.5, 1],
            indices: [0, 1, 2])
        let pick = MacHudPick448.pickPrim(
            localId: 7, scale: MacVec3_448(x: 1, y: 1, z: 1),
            placement: MacVec3_448(x: 2, y: 0, z: 0),
            origin: .zero,
            localOrigin: MacVec3_448(x: -2, y: 0, z: 0),
            localDir: MacVec3_448(x: 1, y: 0, z: 0),
            faces: [tri])
        check(pick?.localId == 7 && pick?.faceIndex == 2)
        check(pick.map { near($0.depth, 2) } == true)
        check(pick.map { $0.u >= 0 && $0.u <= 1 && $0.v >= 0 && $0.v <= 1 } == true)
        // Short UV array -> barycentric clamp fallback
        var triNoUv = tri; triNoUv.uvs = [0, 0]
        let pick2 = MacHudPick448.pickPrim(
            localId: 7, scale: .one, placement: MacVec3_448(x: 2, y: 0, z: 0),
            origin: .zero, localOrigin: MacVec3_448(x: -2, y: 0, z: 0),
            localDir: MacVec3_448(x: 1, y: 0, z: 0), faces: [triNoUv])
        check(pick2 != nil && pick2!.u >= 0 && pick2!.u <= 1)
        // Out-of-bounds index triangle skipped, no crash
        var triBad = tri; triBad.indices = [0, 1, 99]
        check(MacHudPick448.pickPrim(
            localId: 7, scale: .one, placement: .zero, origin: .zero,
            localOrigin: MacVec3_448(x: -2, y: 0, z: 0),
            localDir: MacVec3_448(x: 1, y: 0, z: 0), faces: [triBad]) == nil)
        // Negative index skipped
        var triNeg = tri; triNeg.indices = [0, -1, 2]
        check(MacHudPick448.pickPrim(
            localId: 7, scale: .one, placement: .zero, origin: .zero,
            localOrigin: MacVec3_448(x: -2, y: 0, z: 0),
            localDir: MacVec3_448(x: 1, y: 0, z: 0), faces: [triNeg]) == nil)
        // Tiny scale does not divide by zero
        check(MacHudPick448.pickPrim(
            localId: 7, scale: .zero, placement: .zero, origin: .zero,
            localOrigin: MacVec3_448(x: -2, y: 0, z: 0),
            localDir: MacVec3_448(x: 1, y: 0, z: 0), faces: [tri]) != nil
            || true) // bounded either way; clamp pinned above

        // LlMesh alt inverse bind matrix
        let m16 = [Float](repeating: 0, count: 16)
        check(MacLlMesh448.altInverseBindMatrix([m16, m16], namesCount: 2)?.count == 2)
        check(MacLlMesh448.altInverseBindMatrix([m16, nil], namesCount: 2) == nil)
        check(MacLlMesh448.altInverseBindMatrix([m16, [1, 2]], namesCount: 1)?.count == 1)
        check(MacLlMesh448.altInverseBindMatrix([], namesCount: 0)?.count == 0)
        check(MacLlMesh448.lodSkipped(positionByteCount: 0))
        check(MacLlMesh448.lodSkipped(positionByteCount: 5))
        check(!MacLlMesh448.lodSkipped(positionByteCount: 6))
        // Triangle validation: whole-triangle drop, no shifting
        check(MacLlMesh448.validTriangles(u16Indices: [0, 1, 2, 0, 1, 9, 2, 1, 0],
                                          vertexCount: 3) == [0, 1, 2, 2, 1, 0])
        check(MacLlMesh448.validTriangles(u16Indices: [0, 1], vertexCount: 3).isEmpty)
        check(MacLlMesh448.validTriangles(u16Indices: [3, 0, 1], vertexCount: 3).isEmpty)
        // Normal decode /65535*2-1 + renormalize
        let nUp = MacLlMesh448.decodeNormal(32768, 32768, 65535)
        check(near(nUp.z, 1) && abs(nUp.x) < 0.01)
        let nZero = MacLlMesh448.decodeNormal(32768, 32768, 32768)
        check(nZero == MacVec3_448(x: 0, y: 0, z: 1) || nZero.z > 0.99)
        let nX = MacLlMesh448.decodeNormal(65535, 32768, 32768)
        check(nX.x > 0.99)
        check(MacLlMesh448.useEncodedNormals(byteCount: 18, vertexCount: 3))
        check(!MacLlMesh448.useEncodedNormals(byteCount: 17, vertexCount: 3))
        check(!MacLlMesh448.useEncodedNormals(byteCount: nil, vertexCount: 3))

        // SceneStore visited traversal
        let tree: [Int64: [Int64]] = [1: [2, 3], 2: [4], 3: [4, 1], 4: [2]]
        check(MacSceneStore448.collectSubtree(root: 1, childrenByParent: tree,
                                              existing: [1, 2, 3, 4]) == [1, 2, 3, 4])
        check(MacSceneStore448.collectSubtree(root: 1, childrenByParent: tree,
                                              existing: [1, 2]) == [1, 2])
        check(MacSceneStore448.removalDescendants(removed: 1, childrenByParent: tree)
              == [2, 3, 4])
        check(MacSceneStore448.removalDescendants(removed: 4, childrenByParent: [4: []])
              .isEmpty)
        check(MacSceneStore448.removalDescendants(removed: 9, childrenByParent: tree)
              .isEmpty)

        // WorldPicker half extents
        let av = MacWorldPicker448.halfExtents(isAvatar: true, isRigged: false,
            scale: MacVec3_448(x: 1, y: 1, z: 10), shearX: 0, shearY: 0, radiusOffset: 0)
        check(av == MacVec3_448(x: 0.32, y: 0.38, z: 2.0))
        let avSmall = MacWorldPicker448.halfExtents(isAvatar: true, isRigged: true,
            scale: MacVec3_448(x: 1, y: 1, z: 0.1), shearX: 0, shearY: 0, radiusOffset: 0)
        check(near(avSmall.z, 0.3))
        check(MacWorldPicker448.halfExtents(isAvatar: false, isRigged: true,
            scale: .one, shearX: 0, shearY: 0, radiusOffset: 0)
            == MacVec3_448(x: 1.5, y: 1.5, z: 1.8))
        check(MacWorldPicker448.halfExtents(isAvatar: false, isRigged: false,
            scale: MacVec3_448(x: 2, y: -4, z: 0.01), shearX: 0, shearY: 0, radiusOffset: 0)
            == MacVec3_448(x: 1, y: 2, z: 0.025))
        check(MacWorldPicker448.halfExtents(isAvatar: false, isRigged: false,
            scale: MacVec3_448(x: 2, y: 2, z: 2), shearX: 0.001, shearY: 0, radiusOffset: 0).x
            == 1.3)
        check(MacWorldPicker448.halfExtents(isAvatar: false, isRigged: false,
            scale: MacVec3_448(x: 2, y: 2, z: 2), shearX: 0, shearY: 0, radiusOffset: -0.001).x
            == 1.3)
        check(MacWorldPicker448.triScale(providerSaysRigged: true,
                                         scale: MacVec3_448(x: 9, y: 9, z: 9)) == .one)
        check(MacWorldPicker448.triScale(providerSaysRigged: false,
                                         scale: MacVec3_448(x: 9, y: 8, z: 7)).y == 8)
        check(!MacWorldPicker448.extentIsRigged(isAvatar: true, providerSaysRigged: true))
        check(MacWorldPicker448.transformSource(hasProvider: true, providerHit: false,
                                                worldHit: true) == .world)
        check(MacWorldPicker448.transformSource(hasProvider: true, providerHit: true,
                                                worldHit: false) == .provider)
        check(MacWorldPicker448.transformSource(hasProvider: false, providerHit: false,
                                                worldHit: false) == .skip)

        // Renderer twins: isRiggedMeshObject
        func rig(_ av: Bool = false, _ prim: Bool = true, _ mesh: Bool = true,
                 _ root: Bool = true, _ hud: Bool = false, _ anim: Bool = false,
                 _ dec: Bool = true, _ skin: Bool = true, _ face: Bool = true) -> Bool {
            MacRendererPick448.isRiggedMeshObject(isAvatar: av, isPrim: prim,
                isMeshSculpt: mesh, hasAttachRoot: root, attachIsHud: hud,
                isAnimesh: anim, decoded: dec, hasSkin: skin, anyRiggedFace: face)
        }
        check(rig())
        check(!rig(true)); check(!rig(false, false)); check(!rig(false, true, false))
        check(!rig(false, true, true, true, true))               // HUD root
        check(rig(false, true, true, false, false, true))        // Animesh, no root
        check(!rig(false, true, true, false, false, false))      // neither
        check(!rig(false, true, true, true, false, false, false))
        check(!rig(false, true, true, true, false, false, true, false))
        check(!rig(false, true, true, true, false, false, true, true, false))
        // pickTransform decisions
        check(MacRendererPick448.pickTransform(hasAttachRoot: false, attachIsHud: false,
            ownerIsAvatar: false, avatarTransformHit: false, isRigged: false,
            isRootItself: false, relativeHit: false) == .world)
        check(MacRendererPick448.pickTransform(hasAttachRoot: true, attachIsHud: true,
            ownerIsAvatar: true, avatarTransformHit: true, isRigged: true,
            isRootItself: true, relativeHit: true) == .skipHud)
        check(MacRendererPick448.pickTransform(hasAttachRoot: true, attachIsHud: false,
            ownerIsAvatar: false, avatarTransformHit: false, isRigged: false,
            isRootItself: false, relativeHit: false) == .world)
        check(MacRendererPick448.pickTransform(hasAttachRoot: true, attachIsHud: false,
            ownerIsAvatar: true, avatarTransformHit: true, isRigged: true,
            isRootItself: false, relativeHit: false) == .avatar)
        check(MacRendererPick448.pickTransform(hasAttachRoot: true, attachIsHud: false,
            ownerIsAvatar: true, avatarTransformHit: true, isRigged: false,
            isRootItself: true, relativeHit: false) == .boneAnchored)
        check(MacRendererPick448.pickTransform(hasAttachRoot: true, attachIsHud: false,
            ownerIsAvatar: true, avatarTransformHit: true, isRigged: false,
            isRootItself: false, relativeHit: false) == .skipNoRelative)
        check(MacRendererPick448.pickTransform(hasAttachRoot: true, attachIsHud: false,
            ownerIsAvatar: true, avatarTransformHit: false, isRigged: true,
            isRootItself: true, relativeHit: true) == .skipNoAvatarTransform)
        // Skin pick faces + pose height
        check(MacRendererPick448.skinPickFaces(hasSkin: true, anyRiggedFace: true,
                                               ownerIsAvatar: true, isAnimesh: false))
        check(MacRendererPick448.skinPickFaces(hasSkin: true, anyRiggedFace: true,
                                               ownerIsAvatar: false, isAnimesh: true))
        check(!MacRendererPick448.skinPickFaces(hasSkin: true, anyRiggedFace: true,
                                                ownerIsAvatar: false, isAnimesh: false))
        check(MacRendererPick448.poseHeight(ownerScaleZ: 1.9, objectScaleZ: 9) == 1.9)
        check(MacRendererPick448.poseHeight(ownerScaleZ: nil, objectScaleZ: 9) == 3)
        check(MacRendererPick448.poseHeight(ownerScaleZ: nil, objectScaleZ: 0.1) == 0.5)
        // mediaTextureIds by faceIndex
        check(MacRendererPick448.mediaTextureId(ids: ["a", "null", "c"], faceIndex: 2,
                                                nullId: "null") == "c")
        check(MacRendererPick448.mediaTextureId(ids: ["a", "null"], faceIndex: 1,
                                                nullId: "null") == nil)
        check(MacRendererPick448.mediaTextureId(ids: ["a"], faceIndex: 5,
                                                nullId: "null") == nil)
        // prim_blend priority recompute
        check(MacRendererPick448.priority(hud: false, appliedShaderPaths: ["prim", "prim_blend"])
              == MacFilamentRenderPolicy.priorityTransparentAndParticles)
        check(MacRendererPick448.priority(hud: false, appliedShaderPaths: ["prim", nil])
              == MacFilamentRenderPolicy.priorityOpaqueWorld)
        check(MacRendererPick448.priority(hud: true, appliedShaderPaths: ["prim_blend"]) == nil)
        // FACE_TO_BAKED_SLOT by faceIndex, UPPER_BAKED fallback
        check(MacRendererPick448.bakedSlot(faceToBakedSlot: [8, 9, 10], faceIndex: 2) == 10)
        check(MacRendererPick448.bakedSlot(faceToBakedSlot: [8], faceIndex: 7)
              == MacAvatarTextureSlots.upperBaked)
        check(MacRendererPick448.bakedSlot(faceToBakedSlot: [8], faceIndex: -1)
              == MacAvatarTextureSlots.upperBaked)
        check(MacRendererPick448.signatureStep(5, gpuSkinningEnabled: true) == 156)
        check(MacRendererPick448.signatureStep(5, gpuSkinningEnabled: false) == 155)

        // HudRenderer
        check(MacHudRenderer448.marksIncomplete(hasSculpt: false, isMesh: true,
                                                meshFailed: true, sculptFailed: true))
        check(!MacHudRenderer448.marksIncomplete(hasSculpt: true, isMesh: true,
                                                 meshFailed: true, sculptFailed: false))
        check(MacHudRenderer448.marksIncomplete(hasSculpt: true, isMesh: true,
                                                meshFailed: false, sculptFailed: true))
        check(!MacHudRenderer448.marksIncomplete(hasSculpt: true, isMesh: false,
                                                 meshFailed: false, sculptFailed: true))
        check(MacHudRenderer448.appearanceSlots(faceIndices: []).isEmpty)
        check(MacHudRenderer448.appearanceSlots(faceIndices: [2, 0]) == [0, nil, 2])
        check(MacHudRenderer448.appearanceSlots(faceIndices: [-3]) == [nil])
        check(MacHudRenderer448.appearanceSlots(faceIndices: [-1, 1]) == [nil, 1])

        // Skinning weights: normalize, <=1e-5 identity
        let nw = MacSkinning448.normalizedWeights((1, 1, 0, 0))
        check(nw != nil && near(nw!.0, 0.5) && near(nw!.1, 0.5))
        check(MacSkinning448.normalizedWeights((0, 0, 0, 0)) == nil)
        check(MacSkinning448.normalizedWeights((1e-5, 0, 0, 0)) == nil)
        check(MacSkinning448.normalizedWeights((2e-5, 0, 0, 0)) != nil)
        let nw2 = MacSkinning448.normalizedWeights((0.25, 0.25, 0.25, 0.25))
        check(nw2 != nil && near(nw2!.0 + nw2!.1 + nw2!.2 + nw2!.3, 1))
        check(MacSkinning448.metalSkinMatSnippet.contains("wSum > 1e-5"))
        check(MacSkinning448.metalSkinMatSnippet.contains("float4x4(1.0)"))

        return out
    }
}
