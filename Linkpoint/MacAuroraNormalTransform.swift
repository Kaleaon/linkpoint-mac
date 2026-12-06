import Foundation

// MARK: - Aurora normal transform (mirror cycle 184, Android c1c850b5)
//
// The macOS record of the Android Radar chunk's aurora
// release-gate fix (`GlesShaderLibrary.kt`: `transformNormal`
// restored in all 4 lit/rigged shaders, ES2+ES3) — translated
// to Metal parameters, never a copy of the GLES shaders.
// There are NO `.metal` files in the macOS tree yet and no
// lit/rigged Metal shader to patch, so this file lands the
// pure rule the renderer must apply when those shaders land,
// and the renderer remainder is the next chunk (O184-6).
//
// The rule (Android `transformNormal`, the c1c850b5 aurora
// fix, plus the 7c1b7849 test pin — mirrored in full in
// cycle 186, Android d6a4cc1c):
// - A normal must be transformed by the INVERSE-TRANSPOSE of
//   the model matrix, never by `mat3(model)` directly — a
//   non-uniform scale skews normals under a direct multiply.
//   (The 2 remaining `mat3(` uses in c1c850b5 were
//   `mat3(skinMat)` bone APPLICATION to positions, which is
//   legitimate; only normal transforms go through
//   `transformNormal`.)
// - The transformed normal is normalized, guarded against a
//   zero-length result: 7c1b7849's test pins
//   `transformedLength > 1e-5` — a transformed length at or
//   below 1e-5 yields the zero vector instead of a NaN.
// - The 7c1b7849 delta (`.let` UDP fix + the `nrmLen` →
//   `transformedLength` rename) landed in cycle 186
//   (Android d6a4cc1c, CI #92): the rename half is mirrored
//   here — the `transformNormal` local is now
//   `transformedLength`, matching the 4 renamed GLSL sites —
//   and the `.let` UDP semantics stay a rule, not a copy
//   (see `docs/RADAR-PARITY-MACOS.md`). c1c850b5's
//   LocalGrid test resend workaround is NOT copied as a design.
//
// In Metal terms the shader side is:
// `float3 n = normalize(metal::inverse(metal::transpose(
// float3x3(model))) * normal);` guarded by the same 1e-5
// length check. The pure Swift below is the CPU-side mirror
// the vectors assert (cycle 184, R63); the Metal spelling is
// recorded here so the shader author applies the same rule.
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): the Metal spelling above
// and the call sites in the lit/rigged Metal shaders (none
// exist yet — O184-6). This file itself is Foundation-only.

/// A 3-component float vector — plain Swift, no simd, so the
/// vectors harness can transliterate it exactly.
struct MacFloat3: Equatable {
    var x: Float
    var y: Float
    var z: Float

    static let zero = MacFloat3(x: 0, y: 0, z: 0)

    var length: Float {
        Float((Double(x * x) + Double(y * y) + Double(z * z)).squareRoot())
    }

    func dot(_ other: MacFloat3) -> Float {
        x * other.x + y * other.y + z * other.z
    }
}

/// A 3×3 float matrix stored as three COLUMNS — the Metal
/// `float3x3` layout (column-major). `c0` is the first column.
struct MacFloat3x3: Equatable {
    var c0: MacFloat3
    var c1: MacFloat3
    var c2: MacFloat3

    static let identity = MacFloat3x3(
        c0: MacFloat3(x: 1, y: 0, z: 0),
        c1: MacFloat3(x: 0, y: 1, z: 0),
        c2: MacFloat3(x: 0, y: 0, z: 1))

    /// Row `r`, column `c` (0-based).
    func at(row: Int, col: Int) -> Float {
        let column: MacFloat3
        switch col {
        case 0: column = c0
        case 1: column = c1
        default: column = c2
        }
        switch row {
        case 0: return column.x
        case 1: return column.y
        default: return column.z
        }
    }

    var determinant: Float {
        // det = a(ei − fh) − b(di − fg) + c(dh − eg), rows of
        // the cofactor expansion over the first row.
        let a = at(row: 0, col: 0)
        let b = at(row: 0, col: 1)
        let c = at(row: 0, col: 2)
        let d = at(row: 1, col: 0)
        let e = at(row: 1, col: 1)
        let f = at(row: 1, col: 2)
        let g = at(row: 2, col: 0)
        let h = at(row: 2, col: 1)
        let i = at(row: 2, col: 2)
        return a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
    }

    /// Matrix × vector.
    func applied(to v: MacFloat3) -> MacFloat3 {
        MacFloat3(
            x: at(row: 0, col: 0) * v.x + at(row: 0, col: 1) * v.y + at(row: 0, col: 2) * v.z,
            y: at(row: 1, col: 0) * v.x + at(row: 1, col: 1) * v.y + at(row: 1, col: 2) * v.z,
            z: at(row: 2, col: 0) * v.x + at(row: 2, col: 1) * v.y + at(row: 2, col: 2) * v.z)
    }

    /// The inverse-transpose — the matrix a normal must be
    /// transformed by. `nil` when the model matrix is singular
    /// (determinant 0): there is no inverse-transpose, and the
    /// caller must fall back to the zero vector, never to a
    /// direct `mat3(model)` multiply.
    var inverseTranspose: MacFloat3x3? {
        let det = determinant
        if det == 0 { return nil }
        // inverse = adjugate / det; inverse-transpose is the
        // transpose of that, i.e. the cofactor matrix / det.
        // Cofactors, row by row:
        let a = at(row: 0, col: 0)
        let b = at(row: 0, col: 1)
        let c = at(row: 0, col: 2)
        let d = at(row: 1, col: 0)
        let e = at(row: 1, col: 1)
        let f = at(row: 1, col: 2)
        let g = at(row: 2, col: 0)
        let h = at(row: 2, col: 1)
        let i = at(row: 2, col: 2)
        // Cofactor matrix C (rows): C00 = +(ei−fh), C01 = −(di−fg),
        // C02 = +(dh−eg), C10 = −(bi−ch), C11 = +(ai−cg),
        // C12 = −(ah−bg), C20 = +(bf−ce), C21 = −(af−cd),
        // C22 = +(ae−bd). inverseTranspose = C / det, stored
        // column-major, so column j of the result is row j of C.
        func cof(_ v: Float) -> Float { v / det }
        return MacFloat3x3(
            c0: MacFloat3(
                x: cof(e * i - f * h),
                y: cof(-(d * i - f * g)),
                z: cof(d * h - e * g)),
            c1: MacFloat3(
                x: cof(-(b * i - c * h)),
                y: cof(a * i - c * g),
                z: cof(-(a * h - b * g))),
            c2: MacFloat3(
                x: cof(b * f - c * e),
                y: cof(-(a * f - c * d)),
                z: cof(a * e - b * d)))
    }
}

/// The inverse-transpose normal transform — Android
/// `transformNormal` (`GlesShaderLibrary.kt`), in Metal
/// parameters.
enum MacNormalTransform {
    /// Minimum transformed length that still normalizes —
    /// the 7c1b7849 test pin `transformedLength > 1e-5`.
    static let minimumTransformedLength: Float = 1e-5

    /// Transform `normal` by the inverse-transpose of `model`
    /// and normalize. Returns `.zero` when the model matrix is
    /// singular or the transformed length is at or below
    /// 1e-5 — never a NaN, never a direct `mat3(model)`
    /// multiply.
    static func transformNormal(model: MacFloat3x3, normal: MacFloat3) -> MacFloat3 {
        guard let inverseTranspose = model.inverseTranspose else { return .zero }
        let transformed = inverseTranspose.applied(to: normal)
        let transformedLength = transformed.length
        if transformedLength <= minimumTransformedLength { return .zero }
        return MacFloat3(
            x: transformed.x / transformedLength,
            y: transformed.y / transformedLength,
            z: transformed.z / transformedLength)
    }

    /// The transformed length itself, for the caller's own
    /// guard — the value 7c1b7849's test pins (`nrmLen` in
    /// c1c850b5, renamed `transformedLength` in 7c1b7849,
    /// re-affirmed by d6a4cc1c in cycle 186, which renames
    /// the GLSL helper local to the same name).
    /// `nil` when the model matrix is singular.
    static func transformedLength(model: MacFloat3x3, normal: MacFloat3) -> Float? {
        guard let inverseTranspose = model.inverseTranspose else { return nil }
        return inverseTranspose.applied(to: normal).length
    }
}
