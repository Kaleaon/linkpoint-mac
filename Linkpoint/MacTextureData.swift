import Foundation

// MARK: - Decoded texture data (mirror cycle 185, Android c6c98df0 pipeline remainder)
//
// Swift mirror of the trunk's `TextureData` / `TextureOps`
// / `J2kHeader` (`core/image/TextureData.kt` at Android
// trunk `c6c98df0`) — the decoded-texture value the shared
// pool and streamer pass around. Same fields, same rules,
// translated to macOS parameters:
//
// - Pixel levels are `[Data]` (RGBA8, level 0 first, each
//   level's first row the *bottom* of the image, v = 0 —
//   the trunk's `TextureData` contract). `ByteBuffer`
//   becomes `Data`: the trunk's `.duplicate()` cursor
//   independence is `Data`'s copy-on-write (a copied
//   `Data` shares storage until written, and reads never
//   move a shared cursor — the pool's top-down slab uses
//   the same rule, see `MacSharedTextureEntry`).
// - No J2K decoder exists on macOS yet, so `fromImage`
//   has no binding here: the pure helpers that the pool
//   and the vectors need (`packRgb565`, `mipChain`,
//   `expectedGpuMipLevels`, `gpuBytes`,
//   `recommendedTargetDimension`) land, and the J2K
//   codestream decode is the pending fetcher seam
//   (O185-2). Nothing here opens a socket or decodes.
// - `TextureEviction.gpuBytes(_:)` (the trunk's
//   `TextureEviction.gpuBytes(data:)` from this same
//   commit) lives on `TextureEviction` in
//   `TextureEviction.swift`, next to the existing
//   level-list form — it calls `MacTextureData.gpuBytes`
//   here.
// - Apple proof pending — no Xcode compile on this VM.

/// A texture ready for the GPU: RGBA8 mip levels, level 0
/// first, each level's first row being the *bottom* of the
/// image (v = 0). (Trunk `TextureData`.)
struct MacTextureData: Equatable {
    var width: Int
    var height: Int
    var hasAlpha: Bool
    var levels: [Data]
    /// True when the image carries an alpha channel and
    /// every single pixel has alpha == 0 (e.g. a full-body
    /// avatar alpha mask).
    var isFullyTransparent: Bool = false
    /// True when this decoded texture is a lower-resolution
    /// predictive preview mipmap awaiting a full-res upgrade.
    var isPreviewMip: Bool = false
    /// Target max dimension constraint under which this
    /// texture was decoded (used for distance-based
    /// upgrades).
    var targetMaxDimension: Int

    init(
        width: Int,
        height: Int,
        hasAlpha: Bool,
        levels: [Data],
        isFullyTransparent: Bool = false,
        isPreviewMip: Bool = false,
        targetMaxDimension: Int? = nil
    ) {
        self.width = width
        self.height = height
        self.hasAlpha = hasAlpha
        self.levels = levels
        self.isFullyTransparent = isFullyTransparent
        self.isPreviewMip = isPreviewMip
        self.targetMaxDimension = targetMaxDimension ?? max(width, height)
    }

    func levelWidth(_ l: Int) -> Int { max(1, width >> l) }
    func levelHeight(_ l: Int) -> Int { max(1, height >> l) }

    /// Full hardware mip-pyramid level count expected on
    /// the GPU (down to 1x1).
    func expectedGpuMipLevels() -> Int {
        let m = max(max(width, height), 1)
        return max(Int(floor(log2(Double(m)))) + 1, 1)
    }

    /// Exact GPU bytes of an uploaded texture (trunk
    /// `TextureEviction.gpuBytes(data:)` from `c6c98df0`):
    /// the sum of its mip levels when provided on CPU, or
    /// the computed RGBA8 hardware mipmap pyramid down to
    /// 1x1 when generated on GPU.
    var gpuBytes: Int64 {
        if levels.count > 1 || (width <= 1 && height <= 1) {
            return levels.reduce(0) { $0 + Int64($1.count) }
        }
        var sum: Int64 = 0
        var w = max(width, 1)
        var h = max(height, 1)
        while true {
            sum += Int64(w) * Int64(h) * 4
            if w <= 1 && h <= 1 { break }
            w = max(w / 2, 1)
            h = max(h / 2, 1)
        }
        return sum
    }
}

/// Pure pixel helpers (trunk `TextureOps`).
enum MacTextureOps {
    /// Pack bottom-up RGBA8 texels into tightly-packed
    /// little-endian RGB565 (2 bytes/pixel) for opaque
    /// textures. Goldens: pure red -> 0xF800, pure green ->
    /// 0x07E0, pure blue -> 0x001F, white -> 0xFFFF
    /// (V185-9).
    static func packRgb565(rgba: Data, pixelCount: Int) -> Data {
        let count = min(max(pixelCount, 0), rgba.count / 4)
        var out = Data(count: count * 2)
        rgba.withUnsafeBytes { src in
            out.withUnsafeMutableBytes { dst in
                guard let s = src.baseAddress, let d = dst.baseAddress else { return }
                let sp = s.assumingMemoryBound(to: UInt8.self)
                let dp = d.assumingMemoryBound(to: UInt8.self)
                for i in 0..<count {
                    let r = UInt16(sp[i * 4]) >> 3
                    let g = UInt16(sp[i * 4 + 1]) >> 2
                    let b = UInt16(sp[i * 4 + 2]) >> 3
                    let packed = (r << 11) | (g << 5) | b
                    dp[i * 2] = UInt8(packed & 0xFF)
                    dp[i * 2 + 1] = UInt8((packed >> 8) & 0xFF)
                }
            }
        }
        return out
    }

    /// Box-filtered mip chain down to 1x1 (trunk
    /// `TextureOps.mipChain`). The base level is `base`
    /// itself; each next level averages 2x2 texels
    /// ((s + 2) / 4 per channel, the trunk's rounding).
    static func mipChain(base: Data, width w: Int, height h: Int) -> [Data] {
        var out: [Data] = [base]
        var cw = w
        var ch = h
        var cur = base
        while cw > 1 || ch > 1 {
            let nw = max(1, cw / 2)
            let nh = max(1, ch / 2)
            var next = Data(count: nw * nh * 4)
            cur.withUnsafeBytes { src in
                next.withUnsafeMutableBytes { dst in
                    guard let s = src.baseAddress, let d = dst.baseAddress else { return }
                    let sp = s.assumingMemoryBound(to: UInt8.self)
                    let dp = d.assumingMemoryBound(to: UInt8.self)
                    for y in 0..<nh {
                        for x in 0..<nw {
                            let x0 = min(2 * x, cw - 1)
                            let x1 = min(2 * x + 1, cw - 1)
                            let y0 = min(2 * y, ch - 1)
                            let y1 = min(2 * y + 1, ch - 1)
                            for k in 0..<4 {
                                let sum = Int(sp[(y0 * cw + x0) * 4 + k]) + Int(sp[(y0 * cw + x1) * 4 + k]) +
                                    Int(sp[(y1 * cw + x0) * 4 + k]) + Int(sp[(y1 * cw + x1) * 4 + k])
                                dp[(y * nw + x) * 4 + k] = UInt8((sum + 2) / 4)
                            }
                        }
                    }
                }
            }
            out.append(next)
            cur = next
            cw = nw
            ch = nh
        }
        return out
    }
}

/// JPEG 2000 header rules (trunk `J2kHeader`).
enum MacJ2kTargetDimension {
    /// Lumiya-inspired screen-coverage & distance-based
    /// J2K decode dimension target. Large distant objects
    /// or close objects decode full `maxDimension`; small
    /// distant scenery steps down by wavelet power-of-two
    /// levels (especially when `discardBoost` > 0 under GPU
    /// load — the governor's `distantDiscardBoost` feeds
    /// this). Goldens in V185-10.
    static func recommendedTargetDimension(
        distanceMeters: Float,
        boundingRadiusMeters: Float = 1.5,
        maxDimension: Int = 512,
        discardBoost: Int = 0,
        isAvatarOrAttachment: Bool = false
    ) -> Int {
        let safeMax = max(maxDimension, MacTextureFetcherLimits.minPreloadMipDim)
        let safeDist: Float = distanceMeters.isFinite && distanceMeters >= 0 ? distanceMeters : 0
        if isAvatarOrAttachment && safeDist <= 28 { return safeMax }
        let safeRadius = max(boundingRadiusMeters, 0.25)
        // Apparent angular ratio: radius / distance. Close
        // or huge objects get full resolution.
        let angular = safeRadius / max(safeDist, 1)
        var shift: Int
        if safeDist <= 14 || angular >= 0.30 {
            shift = 0
        } else if safeDist <= 38 || angular >= 0.10 {
            shift = 1
        } else if safeDist <= 85 || angular >= 0.04 {
            shift = 2
        } else {
            shift = 3
        }
        if safeDist > 16 && discardBoost > 0 {
            shift += min(max(discardBoost, 0), 2)
        }
        return min(max(safeMax >> shift, MacTextureFetcherLimits.minPreloadMipDim), safeMax)
    }

    /// How many resolution levels to drop so the larger
    /// side is at most `maxDimension` (trunk
    /// `J2kHeader.discardLevelsFor`, internal there).
    static func discardLevelsFor(_ bytes: Data, maxDimension: Int) -> Int {
        guard let (w, h) = size(bytes) else { return 0 }
        let target = max(1, maxDimension)
        var d = 0
        var m = max(w, h)
        while m > target {
            m = (m + 1) / 2
            d += 1
        }
        return d
    }

    /// The codestream's pixel dimensions from its header
    /// (trunk `J2kHeader.size`): JP2 box walk to the
    /// codestream, then the SIZ marker. Nil when the bytes
    /// are not a recognisable JPEG 2000 codestream.
    static func size(_ bytes: Data) -> (Int, Int)? {
        func u16(_ p: Int) -> Int {
            guard p + 1 < bytes.count else { return 0 }
            return (Int(bytes[p]) << 8) | Int(bytes[p + 1])
        }
        func u32(_ p: Int) -> Int {
            (u16(p) << 16) | u16(p + 2)
        }
        var p = 0
        if bytes.count > 4 && u16(0) != 0xFF4F {
            // JP2: find the codestream box.
            while p + 8 <= bytes.count {
                var len = u32(p)
                let type = u32(p + 4)
                let header = len == 1 ? 16 : 8
                if len == 1 {
                    len = (u32(p + 8) << 32) | u32(p + 12)
                }
                if len == 0 { len = bytes.count - p }
                if len < header { return nil }
                if type == 0x6A703263 { p += header; break }
                p += len
            }
        }
        if p + 2 + 40 > bytes.count || u16(p) != 0xFF4F || u16(p + 2) != 0xFF51 { return nil }
        // SIZ marker: Rsiz(2) Xsiz(4) Ysiz(4) XOsiz(4) YOsiz(4) XTsiz(4) YTsiz(4) ...
        let xSize = u32(p + 6)
        let ySize = u32(p + 10)
        return (xSize, ySize)
    }
}
