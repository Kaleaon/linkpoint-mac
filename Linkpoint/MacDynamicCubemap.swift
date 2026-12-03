import Foundation
import simd

// MARK: - Killer Frost water prims, reflections cubemap source (cycle 93)
//
// A framework-free Swift mirror of the Android trunk's
// `DynamicCubemap.kt` (core, at remote main `84017d51`, tree
// `993924d9`; blob `8cf2fe1c`, 12,818 B), grounded in design §6,
// W-3 (dynamic sky IBL, step 3 — the reflections cubemap and the
// skybox, regenerated from the resolved sky). Trunk refs:
// `hidden_files/c93-ref-android-mac/`
// (`commit-84017d51.json`, `DynamicCubemap.kt` blob `8cf2fe1c`,
// `ReflectionsManager.kt` blob `d0709bbf`,
// `EnvironmentMapBind.kt` blob `37b1c087`,
// `DynamicCubemapTest.kt` blob `5e242663`,
// `WaterReflectionEnvTest.kt` blob `bf6f23d7`,
// `EnvironmentRenderer.kt` blob `c58130bc`,
// `WorldRenderer.kt` blob `8691321d` — all seven blob SHAs
// recomputed with `git hash-object` and matching the commit
// tree JSON exactly).
//
// This is the SOURCE half of the cycle-91 bind: cycle 91
// mirrored the bind (`MacEnvironmentMapBind.swift`, the pure
// resolver) and the session state the world view's environment
// sync writes (`MacWaterPrimSessionAdapter.currentEnvironmentMap`,
// D91-3), but the cubemap itself had no macOS model — no
// generator, no manager, no region-water bind. This file is the
// generator; `MacReflectionsManager.swift` is the manager that
// owns the texture + skybox and gates rebuilds on the SH
// fingerprint; `MacEnvironmentRenderer.swift` is the
// region-water bind counterpart beside the prim-water bind.
//
// macOS parameters: there is NO Filament world view in the shell
// yet (O85-1), so this file holds the pure half — the face
// mapping, the R11F_G11F_B10F packing, the mip chain, and the
// generation — behind a radiance closure the future sky-sample
// feed supplies (D-93-2). The packed words are `[UInt32]`, not
// NIO `ByteBuffer`s: the Filament Metal backend uploads them
// per face / per level (the Filament 1.81 per-face `setImage`
// precedent — the face-offsets overload is gone in 1.81, so the
// per-face path is the only cubemap upload path, trunk
// `ReflectionsManager.buildTexture`).
//
// No Xcode compile exists on this VM — Apple proof pending.

// MARK: - Constants

/// The dynamic-sky reflections cubemap: face mapping, packing,
/// and generation, mirroring the trunk's `DynamicCubemap` object
/// (core, pure — no Filament imports).
enum MacDynamicCubemap {
    /// Faces in Filament Texture.CubemapFace / KTX1 order.
    static let faceCount = 6
    static let facePosX = 0
    static let faceNegX = 1
    static let facePosY = 2
    static let faceNegY = 3
    static let facePosZ = 4
    static let faceNegZ = 5

    /// Level-0 edge length in texels (64x64 per face, 7 levels
    /// down to 1x1).
    static let baseSize = 64

    /// Mip levels for a cubemap of edge `size` (`log2(size) + 1`;
    /// 7 for the 64px default) — the probe-mip max level is
    /// `levelsFor() - 1` (design §6, PBR glint; session 249).
    /// Nil when `size` is not a power of two >= 1: the trunk
    /// throws `IllegalArgumentException` there (`rejectsBadSize`);
    /// Swift has no throw site in this pure model, so the
    /// rejection is an Optional (D-93-1), and `generate` returns
    /// nil for the same sizes.
    static func levelsFor(size: Int = baseSize) -> Int? {
        guard size >= 1 && size & (size - 1) == 0 else { return nil }
        return (Int.bitWidth - 1) - size.leadingZeroBitCount + 1
    }

    /// Sky direction for texel (u, v) on `face`, OpenGL cubemap
    /// convention (trunk header): face order +X -X +Y -Y +Z -Z,
    /// and for texel (u, v) with sc = 2u-1, tc = 2v-1 the
    /// direction is +X (1, -tc, -sc), -X (-1, -tc, sc),
    /// +Y (sc, 1, tc), -Y (sc, -1, -tc), +Z (sc, -tc, 1),
    /// -Z (-sc, -tc, -1). Texel row 0 is the t = 0 row. Which
    /// row a device shows at the top of a face is the V-flip
    /// question Lumiya sessions 29–30 left device-pending — the
    /// mapping is pinned in the vectors exactly as written
    /// here, so a device check that finds it flipped changes
    /// one sign, not the structure.
    static func faceDirection(face: Int, u: Double, v: Double) -> SIMD3<Double> {
        let sc = 2.0 * u - 1.0
        let tc = 2.0 * v - 1.0
        let d: SIMD3<Double>
        switch face {
        case facePosX: d = SIMD3<Double>(1.0, -tc, -sc)
        case faceNegX: d = SIMD3<Double>(-1.0, -tc, sc)
        case facePosY: d = SIMD3<Double>(sc, 1.0, tc)
        case faceNegY: d = SIMD3<Double>(sc, -1.0, -tc)
        case facePosZ: d = SIMD3<Double>(sc, -tc, 1.0)
        default: d = SIMD3<Double>(-sc, -tc, -1.0) // faceNegZ
        }
        let len = simd_length(d)
        return d / len
    }

    // MARK: R11F_G11F_B10F packing

    /// Packs one linear channel into its R11F/G11F/B10F field:
    /// 5-bit exponent (bias 15) in the high bits,
    /// `mantissaBits` mantissa bits below it. Zero, negative
    /// and NaN pack to zero; infinities and over-range values
    /// clamp to the largest finite field. The trunk's
    /// `packChannel`, verbatim apart from Swift's unsigned
    /// bit pattern (`Float.bitPattern`).
    static func packChannel(_ value: Float, mantissaBits: Int) -> Int {
        if !(value > 0) { return 0 }
        if value.isInfinite { return maxField(mantissaBits) }
        let bits = value.bitPattern
        var exp = Int((bits >> 23) & 0xFF) - 127
        let mantissa = bits & 0x7FFFFF
        let shift = 23 - mantissaBits
        var m = (mantissa + (UInt32(1) << (shift - 1))) >> shift
        if m == (UInt32(1) << mantissaBits) {
            m = 0
            exp += 1
        }
        let expField = exp + 15
        if expField <= 0 { return 0 }
        if expField >= 31 { return maxField(mantissaBits) }
        return (expField << mantissaBits) | Int(m)
    }

    /// Largest finite field for `mantissaBits` mantissa bits
    /// (exponent 30, mantissa all 1s).
    static func maxField(_ mantissaBits: Int) -> Int {
        (30 << mantissaBits) | ((1 << mantissaBits) - 1)
    }

    /// Packs linear RGB into one R11F_G11F_B10F word: R low, G
    /// middle, B high.
    static func packPixel(_ r: Float, _ g: Float, _ b: Float) -> Int {
        let rf = packChannel(r, mantissaBits: 6)
        let gf = packChannel(g, mantissaBits: 6)
        let bf = packChannel(b, mantissaBits: 5)
        return rf | (gf << 11) | (bf << 22)
    }

    /// Unpacks one channel field back to a linear float (test
    /// support).
    static func unpackChannel(_ field: Int, mantissaBits: Int) -> Float {
        let expField = field >> mantissaBits
        if expField == 0 { return 0 }
        let m = field & ((1 << mantissaBits) - 1)
        let mantissa = 1.0 + Double(m) / Double(1 << mantissaBits)
        return Float(mantissa * pow(2.0, Double(expField - 15)))
    }

    /// Unpacks one R11F_G11F_B10F word back to linear float RGB
    /// (test support).
    static func unpackPixel(_ packed: Int) -> SIMD3<Float> {
        SIMD3<Float>(
            unpackChannel(packed & 0x7FF, mantissaBits: 6),
            unpackChannel((packed >> 11) & 0x7FF, mantissaBits: 6),
            unpackChannel((packed >> 22) & 0x3FF, mantissaBits: 5))
    }

    // MARK: Generation

    /// Renders the resolved sky into a cubemap. `radiance` is
    /// the sky's LINEAR radiance in a world-space direction —
    /// the trunk calls `DynamicSH.skyRadiance` then
    /// `srgbToLinear` per texel; macOS has no `DynamicSH`
    /// mirror yet (no sky function in the shell, BF-87-3), so
    /// the caller supplies the already-linearised radiance
    /// (D-93-2) and the future sky-sample feed linearises it
    /// the same way. `size` is the level-0 edge (power of two,
    /// 64 by default); `levels` follows as log2(size) + 1.
    /// Returns nil for a non-power-of-two size (D-93-1).
    /// Level 0 is the sky function; each higher level is the
    /// 2x2 box average of its parent in linear float space —
    /// a box-filtered approximation of cmgen's roughness
    /// convolution, not a GGX prefilter (trunk header): the
    /// chain gets smoother with roughness the way a
    /// reflections map must, but the per-level blur is not the
    /// GGX lobe a cmgen run would produce.
    static func generate(
        radiance: (SIMD3<Double>) -> SIMD3<Double>,
        size: Int = baseSize
    ) -> MacCubemap? {
        guard let levels = levelsFor(size: size) else { return nil }
        var data: [[[Float]]] = []
        for level in 0..<levels {
            let s = size >> level
            data.append(Array(repeating: Array(repeating: Float(0), count: s * s * 3),
                              count: faceCount))
        }
        // Level 0: the sky function, linear.
        for face in 0..<faceCount {
            for y in 0..<size {
                for x in 0..<size {
                    let dir = faceDirection(
                        face: face,
                        u: (Double(x) + 0.5) / Double(size),
                        v: (Double(y) + 0.5) / Double(size))
                    let rgb = radiance(dir)
                    let i = (y * size + x) * 3
                    data[0][face][i] = Float(rgb.x)
                    data[0][face][i + 1] = Float(rgb.y)
                    data[0][face][i + 2] = Float(rgb.z)
                }
            }
        }
        // Mip chain: 2x2 box average of the parent, in linear space.
        for level in 1..<levels {
            let parentSize = size >> (level - 1)
            let s = size >> level
            for face in 0..<faceCount {
                for y in 0..<s {
                    for x in 0..<s {
                        let di = (y * s + x) * 3
                        for c in 0..<3 {
                            let a = data[level - 1][face][((2 * y) * parentSize + 2 * x) * 3 + c]
                            let b = data[level - 1][face][((2 * y) * parentSize + 2 * x + 1) * 3 + c]
                            let cc = data[level - 1][face][((2 * y + 1) * parentSize + 2 * x) * 3 + c]
                            let d = data[level - 1][face][((2 * y + 1) * parentSize + 2 * x + 1) * 3 + c]
                            data[level][face][di + c] = (a + b + cc + d) * 0.25
                        }
                    }
                }
            }
        }
        return MacCubemap(size: size, levels: levels, data: data)
    }
}

// MARK: - One generated cubemap

/// One generated cubemap: linear float RGB per texel per level
/// (packed on demand into R11F_G11F_B10F by `faceWords` /
/// `levelWords`). Levels are `levels` deep, level 0 is
/// `size`x`size`. The trunk's `DynamicCubemap.Cubemap`.
struct MacCubemap {
    /// Level-0 edge length in texels.
    let size: Int
    /// Mip levels (`log2(size) + 1`).
    let levels: Int
    /// Linear RGB per texel: `[level][face][flat y * s + x, 3]`.
    private let data: [[[Float]]]

    init(size: Int, levels: Int, data: [[[Float]]]) {
        self.size = size
        self.levels = levels
        self.data = data
    }

    /// Edge length of `level` in texels.
    func levelSize(_ level: Int) -> Int { size >> level }

    /// Bytes of one face at `level` (4 bytes per texel).
    func faceBytes(_ level: Int) -> Int {
        let s = levelSize(level)
        return s * s * 4
    }

    /// Total bytes of all faces at all levels.
    func totalBytes() -> Int {
        var total = 0
        for level in 0..<levels { total += MacDynamicCubemap.faceCount * faceBytes(level) }
        return total
    }

    /// The packed R11F_G11F_B10F words of one face at one
    /// level, in face order (+X -X +Y -Y +Z -Z) — the Swift
    /// form of the trunk's `faceBuffer`: a fresh `[UInt32]`
    /// per call, which the Filament Metal backend uploads per
    /// face (the 1.81 per-face `setImage` path — the
    /// face-offsets overload is gone in 1.81, so the per-face
    /// path is the only cubemap upload path).
    func faceWords(level: Int, face: Int) -> [UInt32] {
        let s = levelSize(level)
        let src = data[level][face]
        var words: [UInt32] = []
        words.reserveCapacity(s * s)
        for i in 0..<(s * s) {
            words.append(UInt32(MacDynamicCubemap.packPixel(src[i * 3], src[i * 3 + 1], src[i * 3 + 2])))
        }
        return words
    }

    /// Byte offsets of the 6 faces within `levelWords` for the
    /// face-offsets upload shape (kept for the accounting the
    /// trunk's `faceOffsets` pins — the 1.81 backend uploads
    /// per face, but the offsets still describe the level
    /// layout).
    func faceOffsets(level: Int) -> [Int] {
        let stride = faceBytes(level)
        return (0..<MacDynamicCubemap.faceCount).map { $0 * stride }
    }

    /// All 6 faces at `level` packed contiguously (+X -X +Y -Y
    /// +Z -Z), matching `faceOffsets`.
    func levelWords(level: Int) -> [UInt32] {
        var words: [UInt32] = []
        words.reserveCapacity(MacDynamicCubemap.faceCount * levelSize(level) * levelSize(level))
        for face in 0..<MacDynamicCubemap.faceCount {
            words.append(contentsOf: faceWords(level: level, face: face))
        }
        return words
    }

    /// The packed word of one texel (for tests; the packed form
    /// is the stored form).
    func packedTexel(level: Int, face: Int, x: Int, y: Int) -> Int {
        let src = data[level][face]
        let i = (y * levelSize(level) + x) * 3
        return MacDynamicCubemap.packPixel(src[i], src[i + 1], src[i + 2])
    }

    /// One texel unpacked back to linear float RGB (for tests).
    func unpackTexel(level: Int, face: Int, x: Int, y: Int) -> SIMD3<Float> {
        MacDynamicCubemap.unpackPixel(packedTexel(level: level, face: face, x: x, y: y))
    }

    /// The sky direction a texel looks in (for tests and for
    /// the sun-glow pin).
    func texelDirection(face: Int, x: Int, y: Int) -> SIMD3<Double> {
        let s = levelSize(0)
        return MacDynamicCubemap.faceDirection(
            face: face,
            u: (Double(x) + 0.5) / Double(s),
            v: (Double(y) + 0.5) / Double(s))
    }
}
