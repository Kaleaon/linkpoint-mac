import Foundation

// MARK: - Evict uploaded CPU copies / stage flips (mirror cycle 442, Android PR60 0cb89702)
//
// Swift translation of Android PR60 (merge 0cb897023a3392d11f330dcbca6a900cabd64475,
// parents cd40b9cb + f3e0a05f, 12 files +807/-156): decoded textures and packed
// geometry are transient CPU copies — once uploaded to the GPU they are evicted
// from RAM unless an explicit backend-swap pin is held, the unread ready-for-GPU
// queue is byte-bounded, and upload staging slabs are borrowed from a pool and
// returned only from the GPU completion callback.
//
// Live-wired this cycle into the existing macOS surfaces:
// - MacSharedRenderResourcePool: backend-swap pin (refcounted), rigged cap
//   24 MiB, consumeAfterGpuUpload / evictUnpinnedTexture /
//   consumeGeometryAfterGpuUpload(keepCpuFacesForSkinning:), readyForGpuBytes stat.
// - MacSharedTextureStreamer: ready-for-GPU byte accounting, bounded enqueue
//   evicting lowest-priority victims from queue + pool, pump gate at cap,
//   onTextureConsumed, default cap 32 MiB.
// - MacPriorityTextureLoadQueue: remove(id:), pollLowestPriority(excludeId:).
//
// This file pins the remaining PR60 rules that have no live macOS call site yet
// (no Filament/Metal upload path consumes them — Apple proof pending, no Xcode
// on this VM; mouse/keyboard multi-window shell parameters unchanged):
// - GpuTextures: pool a decoded copy only while backend-swap pinned; consume
//   after upload for full-res only (preview mips stay for upgrade); staging
//   slab borrowed from textureStagingPool (4 KiB min / 4 MiB max slab /
//   12 MiB retained) and released strictly inside the PixelBufferDescriptor
//   completion callback, never synchronously after setImage; on setImage
//   throw, release immediately and rethrow.
// - SharedTextureStreamer.createFilamentTopDownLevel0Buffer(d, stagingPool):
//   borrow, row-flip into it, caller returns it in the completion callback.
//   PR60 deletes the cached filamentTopDownLevel0 slab + scheduleTopDown
//   preparation; macOS keeps that API for existing callers (catch-up G-442-1).
// - GlesGeometryCache scratch path: static stride 32 (3f pos+3f nrm+2f uv),
//   rigged stride 64 (+4f joints+4f weights), uint indices iff ES3 &&
//   vertexCount > 65535, ushort indices clamped 0...65535, joints clamped
//   0...max(0,maxBoneIndex), weights floored at 0 and renormalised when
//   sum > 1e-5 else (1,0,0,0), scratch slabs released in finally (idx, vert),
//   updateStaticVertices via withScratch. Metal translation: same strides /
//   clamps for the Filament-Metal staging buffers when that path lands.

enum MacUploadedCpuEvictionPolicy {
    static let defaultMaxReadyForGpuBytes: Int64 = 32 * 1024 * 1024
    static let defaultMaxRiggedGeometryPoolBytes: Int64 = 24 * 1024 * 1024
    static let uploadStagingMinSlabBytes = 4 * 1024
    static let uploadStagingMaxRetainedSlabBytes = 4 * 1024 * 1024
    static let uploadStagingMaxTotalRetainedBytes: Int64 = 12 * 1024 * 1024
    static let staticVertexStride = 32
    static let riggedVertexStride = 64
    static let uintIndexVertexThreshold = 65535

    /// PR60 GpuTextures: only retain a pooled CPU copy while pinned.
    static func shouldPoolDecodedCopy(isBackendSwapPinned: Bool) -> Bool {
        isBackendSwapPinned
    }

    /// PR60 GpuTextures.upload: consume after upload, full-res only.
    static func shouldConsumeAfterUpload(isPreviewMip: Bool) -> Bool {
        !isPreviewMip
    }

    /// PR60: staging slab returns in the completion callback, not sync.
    static func releaseStagingSynchronouslyAfterSetImage() -> Bool { false }

    static func useUintIndices(isEs3: Bool, vertexCount: Int) -> Bool {
        isEs3 && vertexCount > uintIndexVertexThreshold
    }

    static func indexBytes(indexCount: Int, useUint: Bool) -> Int {
        indexCount * (useUint ? 4 : 2)
    }

    static func clampedUshortIndex(_ index: Int) -> Int {
        min(max(index, 0), 65535)
    }

    static func clampedJoint(_ joint: Int, maxBoneIndex: Int) -> Int {
        min(max(joint, 0), max(maxBoneIndex, 0))
    }

    /// PR60 fillRiggedVertices weight rule.
    static func normalizedWeights(_ w: [Float]) -> [Float] {
        var out = (0..<4).map { i in max(i < w.count ? w[i] : 0, 0) }
        let sum = out.reduce(0, +)
        if sum > 1e-5 {
            let inv = 1 / sum
            out = out.map { $0 * inv }
        } else {
            out = [1, 0, 0, 0]
        }
        return out
    }

    /// PR60 rigged bounds half extents: +0.5/+0.5/+1.2 padding, floors 1/1/1.2.
    static func riggedHalfExtents(spanX: Float, spanY: Float, spanZ: Float) -> [Float] {
        [
            max(spanX * 0.5 + 0.5, 1.0),
            max(spanY * 0.5 + 0.5, 1.0),
            max(spanZ * 0.5 + 1.2, 1.2),
        ]
    }

    /// PR60 static bounds half extents: half span, floor 1e-4.
    static func staticHalfExtents(spanX: Float, spanY: Float, spanZ: Float) -> [Float] {
        [
            max(spanX * 0.5, 1e-4),
            max(spanY * 0.5, 1e-4),
            max(spanZ * 0.5, 1e-4),
        ]
    }
}
