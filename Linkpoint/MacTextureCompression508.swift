import Foundation

// Mirror cycle 508 (macOS): Android PR #391
// "feat: add ASTC 4x4 and ETC2 hardware texture
// compression pipeline" (merge 38a8ddb0).
//
// Semantics mirrored: probed compression profile
// (opaque + alpha target pair), ASTC 4x4 preferred
// for both arms, uncompressed RGBA8 fallback,
// exact per-mip GPU byte accounting, complete
// top-down mip pyramid down to 1x1 uploaded level
// by level with generateMipmaps skipped for
// compressed formats, compressor-absent/failure
// falls back cleanly to RGBA8, and the versioned
// "LPTC" v1 disk-cache codec (20-byte little-endian
// header, per-level length-prefixed block bytes,
// strict size validation on decode).
//
// macOS translation, never a copy: Metal has no
// ETC2 pixel formats, so the Android ETC2 arm is
// NOT offered here — profile selection is ASTC 4x4
// (Apple Silicon / ASTC-capable GPUs) or RGBA8.
// ETC2 wire ids stay recognised so a foreign cache
// entry is identified and rejected for re-decode
// instead of being uploaded. No entitlement,
// sandbox, or ATS change; the cache lives in the
// app container's existing cache directory.
//
// Prior mac credit, untouched: MacTextureData /
// MacTextureOps (RGBA8 levels, mip chain),
// MacFilamentTextureUploads (upload isolation),
// TextureEviction / MacUploadedCpuEviction (byte
// accounting) — none carried a compressed-format
// profile or codec; that gap is this chunk.
// UNVERIFIED-ON-APPLE: no Xcode on this VM; live
// Filament/Metal wiring is catch-up, not faked.

enum MacTextureCompression508 {

    // MARK: - Formats (wire ids match Android)

    enum Format: Equatable {
        case rgba8
        case astc4x4
        case etc2EacRgba8
        case etc2Rgb8

        var cacheTag: String {
            switch self {
            case .rgba8: return "rgba8"
            case .astc4x4: return "astc4x4"
            case .etc2EacRgba8: return "etc2rgba8"
            case .etc2Rgb8: return "etc2rgb8"
            }
        }

        var wireId: UInt8 {
            switch self {
            case .rgba8: return 0
            case .astc4x4: return 1
            case .etc2EacRgba8: return 2
            case .etc2Rgb8: return 3
            }
        }

        static func fromWireId(_ id: UInt8) -> Format? {
            switch id {
            case 0: return .rgba8
            case 1: return .astc4x4
            case 2: return .etc2EacRgba8
            case 3: return .etc2Rgb8
            default: return nil
            }
        }

        /// Bytes per 4x4 block; 0 = per-texel format.
        var blockBytes: Int {
            switch self {
            case .rgba8: return 0
            case .astc4x4, .etc2EacRgba8: return 16
            case .etc2Rgb8: return 8
            }
        }

        var isCompressed: Bool { blockBytes > 0 }

        /// Metal can sample ASTC; it has no ETC2
        /// pixel formats, so ETC2 is never usable
        /// on macOS even though the codec knows it.
        var isUsableOnMac: Bool {
            self == .rgba8 || self == .astc4x4
        }

        /// Exact GPU bytes of one mip level.
        /// Dimensions clamp to >= 1 (Android parity).
        func mipLevelBytes(width: Int, height: Int) -> Int64 {
            let w = Int64(max(1, width))
            let h = Int64(max(1, height))
            if !isCompressed { return w * h * 4 }
            let blocksX = (w + 3) / 4
            let blocksY = (h + 3) / 4
            return blocksX * blocksY * Int64(blockBytes)
        }
    }

    // MARK: - Profile selection

    struct Profile: Equatable {
        var opaqueFormat: Format
        var alphaFormat: Format

        var isEnabled: Bool {
            opaqueFormat.isCompressed || alphaFormat.isCompressed
        }

        func formatFor(hasAlpha: Bool) -> Format {
            hasAlpha ? alphaFormat : opaqueFormat
        }

        var cacheKeySuffix: String {
            "\(opaqueFormat.cacheTag)_\(alphaFormat.cacheTag)"
        }

        static let uncompressed = Profile(
            opaqueFormat: .rgba8, alphaFormat: .rgba8)
    }

    /// Android priority, translated: ASTC 4x4 for
    /// both arms when the GPU supports it, else
    /// uncompressed. The ETC2 middle arm does not
    /// exist on Metal and is deliberately absent.
    static func selectProfile(astcSupported: Bool) -> Profile {
        if astcSupported {
            return Profile(opaqueFormat: .astc4x4,
                           alphaFormat: .astc4x4)
        }
        return .uncompressed
    }

    // MARK: - Mip pyramid shape

    /// Level dimensions halving (floor, min 1)
    /// down to and including 1x1.
    static func mipDimensions(width: Int, height: Int)
        -> [(width: Int, height: Int)] {
        guard width > 0, height > 0 else { return [] }
        var out: [(width: Int, height: Int)] = []
        var w = width
        var h = height
        while true {
            out.append((width: w, height: h))
            if w == 1 && h == 1 { break }
            w = max(1, w / 2)
            h = max(1, h / 2)
        }
        return out
    }

    /// Total GPU bytes of a complete chain; this
    /// is the figure eviction accounting must use
    /// for compressed textures (not w*h*4).
    static func chainGpuBytes(format: Format,
                              width: Int, height: Int) -> Int64 {
        mipDimensions(width: width, height: height)
            .reduce(Int64(0)) {
                $0 + format.mipLevelBytes(width: $1.width,
                                          height: $1.height)
            }
    }

    // MARK: - Upload / fallback plan

    enum UploadPlan: Equatable {
        /// Upload every pre-compressed level;
        /// generateMipmaps is unsupported on
        /// compressed formats and must be skipped.
        case compressedLevels(count: Int)
        /// Upload level 0, let the GPU generate.
        case uncompressedGenerateMipmaps
    }

    static func uploadPlan(format: Format,
                           levelCount: Int) -> UploadPlan {
        if format.isCompressed && format.isUsableOnMac
            && levelCount > 0 {
            return .compressedLevels(count: levelCount)
        }
        return .uncompressedGenerateMipmaps
    }

    /// Effective format for one texture: profile
    /// arm only when a compressor exists and
    /// succeeds; any failure falls back to RGBA8
    /// (Android parity), and a non-Mac format can
    /// never be selected.
    static func effectiveFormat(profile: Profile,
                                hasAlpha: Bool,
                                compressorAvailable: Bool,
                                compressionSucceeded: Bool)
        -> Format {
        let wanted = profile.formatFor(hasAlpha: hasAlpha)
        guard wanted.isCompressed, wanted.isUsableOnMac,
              compressorAvailable, compressionSucceeded
        else { return .rgba8 }
        return wanted
    }

    // MARK: - LPTC v1 disk-cache codec

    static let cacheFormatVersion: UInt16 = 1
    static let cacheVersionTag = "v1"
    static let headerBytes = 20
    static let maxDimension = 16384
    static let maxLevels = 16

    struct CachedChain: Equatable {
        var format: Format
        var width: Int
        var height: Int
        var hasAlpha: Bool
        var isFullyTransparent: Bool
        var isPreviewMip: Bool
        var levels: [Data]
    }

    /// Encode, or nil if the chain is not a valid
    /// compressed chain. Unlike Android's encoder,
    /// every level size is validated against the
    /// format before writing, so a corrupt chain
    /// can never enter the cache.
    static func encode(_ chain: CachedChain) -> Data? {
        guard chain.format.isCompressed,
              chain.format.isUsableOnMac,
              !chain.levels.isEmpty,
              chain.levels.count <= maxLevels,
              chain.width > 0, chain.height > 0,
              chain.width <= maxDimension,
              chain.height <= maxDimension
        else { return nil }
        let dims = mipDimensions(width: chain.width,
                                 height: chain.height)
        guard chain.levels.count == dims.count else {
            return nil
        }
        for (level, dim) in zip(chain.levels, dims) {
            let expected = chain.format.mipLevelBytes(
                width: dim.width, height: dim.height)
            guard Int64(level.count) == expected else {
                return nil
            }
        }
        var out = Data()
        appendLE32(&out, 0x4354_504C) // "LPTC"
        appendLE16(&out, cacheFormatVersion)
        out.append(chain.format.wireId)
        var flags: UInt8 = 0
        if chain.hasAlpha { flags |= 1 << 0 }
        if chain.isFullyTransparent { flags |= 1 << 1 }
        if chain.isPreviewMip { flags |= 1 << 2 }
        out.append(flags)
        appendLE32(&out, UInt32(chain.width))
        appendLE32(&out, UInt32(chain.height))
        appendLE32(&out, UInt32(chain.levels.count))
        for level in chain.levels {
            appendLE32(&out, UInt32(level.count))
            out.append(level)
        }
        return out
    }

    /// Decode strictly: bad magic/version/wire id,
    /// uncompressed or non-Mac (ETC2) format,
    /// unknown flag bits, out-of-range dimensions
    /// or level count, wrong level sizes, short
    /// or trailing bytes all reject to nil so the
    /// caller re-decodes from source.
    static func decode(_ bytes: Data) -> CachedChain? {
        let b = [UInt8](bytes)
        guard b.count >= headerBytes else { return nil }
        guard readLE32(b, 0) == 0x4354_504C else { return nil }
        guard readLE16(b, 4) == cacheFormatVersion else {
            return nil
        }
        guard let format = Format.fromWireId(b[6]),
              format.isCompressed, format.isUsableOnMac
        else { return nil }
        let flags = b[7]
        guard flags & ~UInt8(0b111) == 0 else { return nil }
        let width = Int(readLE32(b, 8))
        let height = Int(readLE32(b, 12))
        let levelCount = Int(readLE32(b, 16))
        guard width > 0, height > 0,
              width <= maxDimension, height <= maxDimension,
              levelCount > 0, levelCount <= maxLevels
        else { return nil }
        let dims = mipDimensions(width: width, height: height)
        guard levelCount == dims.count else { return nil }
        var offset = headerBytes
        var levels: [Data] = []
        for dim in dims {
            guard offset + 4 <= b.count else { return nil }
            let len = Int(readLE32(b, offset))
            offset += 4
            let expected = format.mipLevelBytes(
                width: dim.width, height: dim.height)
            guard len > 0, Int64(len) == expected,
                  offset + len <= b.count
            else { return nil }
            levels.append(Data(b[offset..<(offset + len)]))
            offset += len
        }
        guard offset == b.count else { return nil }
        return CachedChain(
            format: format, width: width, height: height,
            hasAlpha: flags & (1 << 0) != 0,
            isFullyTransparent: flags & (1 << 1) != 0,
            isPreviewMip: flags & (1 << 2) != 0,
            levels: levels)
    }

    // MARK: - Little-endian helpers

    private static func appendLE16(_ data: inout Data,
                                   _ value: UInt16) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }

    private static func appendLE32(_ data: inout Data,
                                   _ value: UInt32) {
        for shift in [0, 8, 16, 24] {
            data.append(UInt8((value >> UInt32(shift)) & 0xFF))
        }
    }

    private static func readLE16(_ b: [UInt8],
                                 _ offset: Int) -> UInt16 {
        UInt16(b[offset]) | (UInt16(b[offset + 1]) << 8)
    }

    private static func readLE32(_ b: [UInt8],
                                 _ offset: Int) -> UInt32 {
        var value: UInt32 = 0
        for i in 0..<4 {
            value |= UInt32(b[offset + i]) << UInt32(i * 8)
        }
        return value
    }
}
