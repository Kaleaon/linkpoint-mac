import Foundation

// Mirror cycle 442 (Android PR60 0cb89702) test vectors.
// Exercised by the python mirror in docs/MIRROR-CYCLE-442.md;
// Apple proof pending — no Xcode compile on this VM.

enum MacUploadedCpuEvictionTestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        let p = MacUploadedCpuEvictionPolicy.self
        check("ready-cap-32mib", p.defaultMaxReadyForGpuBytes == 33_554_432)
        check("rigged-cap-24mib", p.defaultMaxRiggedGeometryPoolBytes == 25_165_824)
        check("staging-caps", p.uploadStagingMinSlabBytes == 4096
            && p.uploadStagingMaxRetainedSlabBytes == 4_194_304
            && p.uploadStagingMaxTotalRetainedBytes == 12_582_912)
        check("strides", p.staticVertexStride == 32 && p.riggedVertexStride == 64)
        check("pool-only-pinned", !p.shouldPoolDecodedCopy(isBackendSwapPinned: false)
            && p.shouldPoolDecodedCopy(isBackendSwapPinned: true))
        check("consume-full-only", p.shouldConsumeAfterUpload(isPreviewMip: false)
            && !p.shouldConsumeAfterUpload(isPreviewMip: true))
        check("no-sync-staging-release", !p.releaseStagingSynchronouslyAfterSetImage())
        check("uint-threshold", !p.useUintIndices(isEs3: true, vertexCount: 65535)
            && p.useUintIndices(isEs3: true, vertexCount: 65536)
            && !p.useUintIndices(isEs3: false, vertexCount: 70000))
        check("index-bytes", p.indexBytes(indexCount: 3, useUint: true) == 12
            && p.indexBytes(indexCount: 3, useUint: false) == 6)
        check("ushort-clamp", p.clampedUshortIndex(-1) == 0
            && p.clampedUshortIndex(70000) == 65535)
        check("joint-clamp", p.clampedJoint(9, maxBoneIndex: 4) == 4
            && p.clampedJoint(-2, maxBoneIndex: -1) == 0)
        check("weights-renorm", p.normalizedWeights([2, 2, 0, 0]) == [0.5, 0.5, 0, 0])
        check("weights-zero", p.normalizedWeights([0, 0, 0, 0]) == [1, 0, 0, 0])
        check("weights-negative-floored", p.normalizedWeights([-1, 1, 0, 0]) == [0, 1, 0, 0])
        check("rigged-half", p.riggedHalfExtents(spanX: 0, spanY: 4, spanZ: 0) == [1.0, 2.5, 1.2])
        check("static-half-floor", p.staticHalfExtents(spanX: 0, spanY: 2, spanZ: 0)[1] == 1.0)

        // Queue: lowest-priority victim + remove.
        let q = MacPriorityTextureLoadQueue()
        let a = UUID(), b = UUID(), c = UUID()
        q.enqueue(id: a, priorityTier: 0, distanceSq: 1, targetMaxDimension: 512)
        q.enqueue(id: b, priorityTier: 4, distanceSq: 9, targetMaxDimension: 64)
        q.enqueue(id: c, priorityTier: 4, distanceSq: 2, targetMaxDimension: 64)
        check("poll-lowest", q.pollLowestPriority(excludeId: a)?.id == b)
        check("remove", q.remove(id: c) && !q.remove(id: c))
        check("poll-lowest-exclude", q.pollLowestPriority(excludeId: a) == nil)

        // Pool: pin blocks consume; unpinned consume evicts.
        let pool = MacSharedRenderResourcePool()
        let texId = UUID()
        let data = MacTextureData(width: 4, height: 4, hasAlpha: false,
                                  levels: [Data(count: 64)])
        _ = pool.putTexture(texId, data: data)
        pool.beginBackendSwapPin()
        check("pin-blocks-consume", pool.isBackendSwapPinned
            && !pool.consumeAfterGpuUpload(id: texId)
            && pool.peekTexture(texId) != nil)
        pool.endBackendSwapPin()
        pool.endBackendSwapPin()
        check("pin-floors-zero", !pool.isBackendSwapPinned)
        check("consume-evicts", pool.consumeAfterGpuUpload(id: texId)
            && pool.peekTexture(texId) == nil)
        check("consume-missing", !pool.consumeAfterGpuUpload(id: texId))

        // Geometry: keepCpuFaces drops packed, keeps faces under rigged cap.
        let key = MacSharedGeometryKey.mesh(assetId: UUID(), lod: "high", mirrorMask: 0)
        let face = MacMeshFace(faceIndex: 0,
                               positions: [0, 0, 0, 1, 0, 0, 0, 1, 0],
                               normals: [0, 0, 1, 0, 0, 1, 0, 0, 1],
                               uvs: [0, 0, 1, 0, 0, 1],
                               indices: [0, 1, 2])
        let packed = MacPackedFilamentMeshFace(
            faceIndex: 0, vertexCount: 3, indexCount: 3, isGpuSkinned: false,
            useUintIndices: false, vertexBuffer: Data(count: 96), skinBuffer: nil,
            indexBuffer: Data(count: 6), boundsCenter: [0, 0, 0],
            boundsHalfExtents: [1, 1, 1])
        _ = pool.putGeometry(key, faces: [face], filamentPacked: [packed])
        check("geom-keep-faces", pool.consumeGeometryAfterGpuUpload(
                key: key, keepCpuFacesForSkinning: true)
            && pool.getGeometry(key)?.filamentPacked == nil
            && pool.getGeometry(key)?.faces.count == 1)
        check("geom-consume-all", pool.consumeGeometryAfterGpuUpload(key: key)
            && pool.getGeometry(key) == nil)
        check("stats-ready-bytes", pool.stats().readyForGpuBytes == 0)
        return failures
    }
}
