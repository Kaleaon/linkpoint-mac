import Foundation

// Mirror cycle 508 (macOS): Android PR #391
// ASTC/ETC2 texture compression. Vectors pin
// profile selection (ASTC-or-RGBA8 on Metal, no
// ETC2 arm), mip byte accounting, pyramid shape,
// upload/fallback plans, and the LPTC v1 codec's
// strict validation.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacTextureCompression508TestVectors {
    static func pinnedVectors508() -> [String: Bool] {
        typealias P = MacTextureCompression508
        var out: [String: Bool] = [:]

        // Profile selection.
        let astc = P.selectProfile(astcSupported: true)
        out["astcBothArms"] = astc.opaqueFormat == .astc4x4
            && astc.alphaFormat == .astc4x4 && astc.isEnabled
        let none = P.selectProfile(astcSupported: false)
        out["noAstcUncompressed"] = none == .uncompressed
            && !none.isEnabled
        out["formatForAlpha"] =
            astc.formatFor(hasAlpha: true) == .astc4x4
            && astc.formatFor(hasAlpha: false) == .astc4x4
        out["cacheKeySuffix"] =
            astc.cacheKeySuffix == "astc4x4_astc4x4"
            && none.cacheKeySuffix == "rgba8_rgba8"
        out["etc2NotUsableOnMac"] =
            !P.Format.etc2EacRgba8.isUsableOnMac
            && !P.Format.etc2Rgb8.isUsableOnMac
            && P.Format.astc4x4.isUsableOnMac
            && P.Format.rgba8.isUsableOnMac

        // Wire ids / tags match Android.
        out["wireIds"] = P.Format.rgba8.wireId == 0
            && P.Format.astc4x4.wireId == 1
            && P.Format.etc2EacRgba8.wireId == 2
            && P.Format.etc2Rgb8.wireId == 3
            && P.Format.fromWireId(9) == nil
        out["cacheTags"] = P.Format.astc4x4.cacheTag == "astc4x4"
            && P.Format.etc2Rgb8.cacheTag == "etc2rgb8"

        // Mip byte accounting.
        out["astcBytes256"] =
            P.Format.astc4x4.mipLevelBytes(width: 256, height: 256)
            == 65536
        out["rgbaBytes256"] =
            P.Format.rgba8.mipLevelBytes(width: 256, height: 256)
            == 262144
        out["astcPartialBlocks"] =
            P.Format.astc4x4.mipLevelBytes(width: 5, height: 3)
            == 32
        out["etc2RgbHalfRate"] =
            P.Format.etc2Rgb8.mipLevelBytes(width: 256, height: 256)
            == 32768
        out["dimClamp"] =
            P.Format.astc4x4.mipLevelBytes(width: 0, height: 0)
            == 16

        // Pyramid shape.
        let dims = P.mipDimensions(width: 256, height: 128)
        out["pyramidCount"] = dims.count == 9
            && dims.first?.width == 256
            && dims.last?.width == 1 && dims.last?.height == 1
        out["pyramidNonPow2"] =
            P.mipDimensions(width: 5, height: 3).map { $0.width }
            == [5, 2, 1]
        out["pyramidEmpty"] =
            P.mipDimensions(width: 0, height: 8).isEmpty
        out["chainBytes"] =
            P.chainGpuBytes(format: .astc4x4,
                            width: 4, height: 4) == 16 + 16 + 16

        // Upload / fallback plans.
        out["uploadCompressed"] =
            P.uploadPlan(format: .astc4x4, levelCount: 9)
            == .compressedLevels(count: 9)
        out["uploadRgbaGenerates"] =
            P.uploadPlan(format: .rgba8, levelCount: 1)
            == .uncompressedGenerateMipmaps
        out["uploadEtc2Never"] =
            P.uploadPlan(format: .etc2EacRgba8, levelCount: 9)
            == .uncompressedGenerateMipmaps
        out["effectiveOk"] = P.effectiveFormat(
            profile: astc, hasAlpha: true,
            compressorAvailable: true,
            compressionSucceeded: true) == .astc4x4
        out["effectiveNoCompressor"] = P.effectiveFormat(
            profile: astc, hasAlpha: false,
            compressorAvailable: false,
            compressionSucceeded: true) == .rgba8
        out["effectiveFailureFallsBack"] = P.effectiveFormat(
            profile: astc, hasAlpha: false,
            compressorAvailable: true,
            compressionSucceeded: false) == .rgba8

        // Codec round-trip.
        let chain = P.CachedChain(
            format: .astc4x4, width: 8, height: 8,
            hasAlpha: true, isFullyTransparent: false,
            isPreviewMip: true,
            levels: [Data(count: 64), Data(count: 16),
                     Data(count: 16), Data(count: 16)])
        let encoded = P.encode(chain)
        out["codecRoundTrip"] = encoded != nil
            && P.decode(encoded!) == chain
        out["codecHeaderSize"] = encoded?.count
            == 20 + (4 + 64) + 3 * (4 + 16)
        out["codecMagic"] = encoded.map {
            Array($0.prefix(4)) == [0x4C, 0x50, 0x54, 0x43]
        } ?? false

        // Codec rejection paths.
        var badLevel = chain
        badLevel.levels = [Data(count: 63), Data(count: 16),
                           Data(count: 16), Data(count: 16)]
        out["encodeRejectsBadLevelSize"] =
            P.encode(badLevel) == nil
        var rgbaChain = chain
        rgbaChain.format = .rgba8
        out["encodeRejectsUncompressed"] =
            P.encode(rgbaChain) == nil
        var etc2Chain = chain
        etc2Chain.format = .etc2EacRgba8
        out["encodeRejectsEtc2OnMac"] =
            P.encode(etc2Chain) == nil
        if var bytes = encoded {
            bytes[0] = 0
            out["decodeRejectsMagic"] = P.decode(bytes) == nil
        }
        if var bytes = encoded {
            bytes[4] = 2
            out["decodeRejectsVersion"] = P.decode(bytes) == nil
        }
        if var bytes = encoded {
            bytes[6] = 2 // ETC2 wire id
            out["decodeRejectsEtc2OnMac"] =
                P.decode(bytes) == nil
        }
        if var bytes = encoded {
            bytes[7] |= 0x08 // unknown flag bit
            out["decodeRejectsUnknownFlags"] =
                P.decode(bytes) == nil
        }
        if let bytes = encoded {
            out["decodeRejectsTrailing"] =
                P.decode(bytes + Data([0])) == nil
            out["decodeRejectsTruncated"] =
                P.decode(bytes.dropLast()) == nil
        }
        out["decodeRejectsShort"] = P.decode(Data(count: 19)) == nil

        return out
    }
}
