import Foundation

// MARK: - Flexible-prim normal recompute (mirror cycle 178)
//
// A framework-free Swift mirror of the Android trunk's flexible-prim
// normal recompute, landed in PR #21 (merge `81ff505b`, v2.0.0.95;
// `DynamicPrimEffects.kt` +37/−1, commit `e278af37` "Fix geometry
// and skinning parity gaps", Aurora Viewer comparison): after a
// flexi deform bends a face's positions, the per-vertex normals are
// recomputed from the deformed triangles — area-weighted face
// normals accumulated per vertex, then normalised — instead of
// reusing the undeformed normals. Degenerate triangles (zero
// accumulated length, <= 1e-12) fall back to the vertex's old
// normal, normalised (a missing old normal defaults to (0, 0, 1)).
// The trunk's `ViewerParityTest` flex assertions pin the same
// contract: deformed normals differ from the input normals and
// every recomputed normal is unit length.
//
// macOS seam: the flexi deform itself lives in linkpoint-base
// (`DynamicPrimEffects.kt`); the macOS shell consumes base meshes
// and has no deform of its own yet — `MacWaterPrimRender` still
// takes the water level from the undeformed mesh "until the flexi
// deform lands". This function is the shell-side rule that deform
// (or a base-deformed mesh the shell re-normals) will call, so the
// rule is pinned here in macOS parameters rather than re-derived
// later. It is platform-agnostic math — mouse/keyboard input,
// multi-window UI, and the menu bar do not change it — and it
// carries no AppKit/SwiftUI.
//
// Water-track compatibility (s460 audit, read-only): the recompute
// keeps normals unit-length and surface-facing, so the water
// surface rule (`MacWaterPrim.isSurfaceFace` — scaled normal z >
// 0.5) still reads correctly on a flexed water-marked prim; the
// recompute sees the deformed shape, which is the correct shape,
// not a regression.
//
// No Xcode compile exists on this VM — Apple proof pending.

/// Pure-function mirror of the trunk's flexi normal recompute
/// (`DynamicPrimEffects.kt`, PR #21).
enum MacFlexiblePrimNormals {

    /// Recompute per-vertex normals from deformed triangles.
    ///
    /// - Parameters:
    ///   - positions: flat xyz per vertex, the *deformed* positions.
    ///   - indices: flat triangle indices into `positions`.
    ///   - oldNormals: flat xyz per vertex, the pre-deform normals
    ///     (fallback source; a missing entry defaults to (0, 0, 1)).
    /// - Returns: flat xyz per vertex, unit length wherever the
    ///   accumulated face normal is non-degenerate.
    static func recomputeNormals(positions: [Float],
                                 indices: [Int],
                                 oldNormals: [Float]) -> [Float] {
        let n = positions.count / 3
        var out = [Float](repeating: 0, count: n * 3)
        var tri = 0
        while tri + 2 < indices.count {
            let ia = indices[tri]
            let ib = indices[tri + 1]
            let ic = indices[tri + 2]
            if ia >= 0 && ia < n && ib >= 0 && ib < n && ic >= 0 && ic < n {
                let a = ia * 3
                let b = ib * 3
                let c = ic * 3
                let abx = positions[b] - positions[a]
                let aby = positions[b + 1] - positions[a + 1]
                let abz = positions[b + 2] - positions[a + 2]
                let acx = positions[c] - positions[a]
                let acy = positions[c + 1] - positions[a + 1]
                let acz = positions[c + 2] - positions[a + 2]
                let nx = aby * acz - abz * acy
                let ny = abz * acx - abx * acz
                let nz = abx * acy - aby * acx
                out[a] += nx
                out[a + 1] += ny
                out[a + 2] += nz
                out[b] += nx
                out[b + 1] += ny
                out[b + 2] += nz
                out[c] += nx
                out[c + 1] += ny
                out[c + 2] += nz
            }
            tri += 3
        }
        for v in 0..<n {
            let i = v * 3
            let length = sqrt(out[i] * out[i]
                                + out[i + 1] * out[i + 1]
                                + out[i + 2] * out[i + 2])
            if length > 1e-12 {
                out[i] /= length
                out[i + 1] /= length
                out[i + 2] /= length
            } else {
                let oldX = i < oldNormals.count ? oldNormals[i] : 0
                let oldY = i + 1 < oldNormals.count ? oldNormals[i + 1] : 0
                let oldZ = i + 2 < oldNormals.count ? oldNormals[i + 2] : 1
                let oldLength = max(sqrt(oldX * oldX
                                           + oldY * oldY
                                           + oldZ * oldZ), 1e-12)
                out[i] = oldX / oldLength
                out[i + 1] = oldY / oldLength
                out[i + 2] = oldZ / oldLength
            }
        }
        return out
    }
}
