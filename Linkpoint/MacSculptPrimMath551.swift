import Foundation

// Mirror cycle 551 (macOS): Android PR #545 "Fix sculpt
// seams, invert winding, and linear prim taper/shear
// math" (head 5ff05d98, merge dbd057fc, Android head
// c37beb70; Sculpt.kt +107/-32, PrimVolume.kt +124/-42,
// tests +354/-37). Newest substantive landing in
// ac946d02...c37beb70 (181 commits): #548/#544 above it
// are CI-only, so the B0 fallback does not preempt.
//
// Android semantics mirrored exactly:
//  1. Sculpt seam duplication. wrapsX = baseType != 3
//     (plane), wrapsY = baseType == 2 (torus), where
//     baseType = sculptType & 7. A closing seam column
//     is appended only when wrapsX and the sampled map
//     does NOT already duplicate column 0 in the last
//     column (every row coincident within 0.02); same
//     for the closing row when wrapsY. Pre-duplicated
//     maps keep their exact vertex counts.
//  2. UVs run over the EXPANDED outCols x outRows grid,
//     u = x/(outCols-1), v = y/(outRows-1): monotonic
//     0...1, no modulo index wrap, so no texture smear
//     across the seam quad. Duplicated seam vertices
//     copy column/row 0 positions exactly.
//  3. Invert without mirroring u. Columns always sample
//     forward; mirror (0x80) only negates x. Winding
//     flips to (a,c,b, b,c,d) when reverse = mirror xor
//     invert (0x40); otherwise (a,b,c, b,d,c). Invert
//     turns the surface inside-out (normals negate)
//     with positions and UVs unchanged; mirror keeps
//     outward normals; mirror+invert faces inward.
//  4. Guarded normal averaging: seam normals average
//     ONLY across coincident (<= 0.02) seam vertex
//     pairs, per row/column; sphere (baseType 1) pole
//     rows average whole-row only when pole spread
//     < 0.02, and the duplicated seam column is part
//     of that row.
//  5. Linear prim path: shear is CENTERED,
//     offset = shear * (t - 0.5), so shear 0.5 moves
//     the top +0.25 and the bottom -0.25 (unit bounds
//     -0.75...0.75). Linear scale is
//     taperScale(1 - pathScale, t) * taperScale(taper, t)
//     with taperScale(k,t) = k >= 0 ? 1 - k*t
//         : (1 + k) - k*t.
//     So pathScale 1.5 shrinks the BOTTOM to 0.5 and
//     leaves the top at 1 (negative taper), pathScale
//     2.0 collapses the bottom to a point, pathScale
//     0.5 leaves the bottom at 1 and halves the top.
//
// macOS translation (own parameters, never an iOS or
// Android shell copy): this is a pure geometry contract
// for the Filament/Metal mesh builder — no view code.
// Plans are immutable values, safe to share across
// resizable multi-window scenes and to cache keyed by
// (sculptType, sampled columns, sampled rows, seam
// coincidence). Inspector numeric fields (mouse +
// keyboard, menu-bar Edit commands) feed pathScale /
// taper / shear through the validated entry points
// below; nothing here assumes touch, a single window,
// or a phone lifecycle. Live wiring (mesh builder,
// inspector) is catch-up G-551-mac-1; Xcode/Appetize
// proof is G-551-mac-2. UNVERIFIED-ON-APPLE.
//
// Defects not copied: Android lets non-finite
// pathScale/taper/shear and t outside 0...1 propagate
// into positions (extrapolated scale, NaN bounds);
// the validated wrappers here reject those at the
// shell boundary while the raw formulas stay exact
// for finite in-range inputs. The 0.02 seam epsilon
// is absolute in sculpt unit space (scale-dependent
// on huge/tiny objects) and one non-coincident row
// forces duplication for the whole column — both
// kept for parity, recorded, not silently "fixed".
// Collapsed-bottom (pathScale 2.0) degenerate normals
// stay finite only via the smooth-normal length
// guard; the mac builder must keep that guard.

enum MacSculptPrimMath551 {

    static let gridCap = 32
    static let seamEpsilon: Float = 0.02

    // MARK: - Sculpt seam plan

    struct SeamPlan: Equatable {
        let baseType: Int
        let columns: Int
        let rows: Int
        let outCols: Int
        let outRows: Int
        let wrapsX: Bool
        let wrapsY: Bool
        let duplicateX: Bool
        let duplicateY: Bool

        var vertexCount: Int { outCols * outRows }
        var quadColumns: Int { outCols - 1 }
        var quadRows: Int { outRows - 1 }
        var indexCount: Int { quadColumns * quadRows * 6 }
    }

    /// Sampled grid dimension: Android clamps the map
    /// dimension to 2...32 per axis.
    static func sampledDimension(_ mapDimension: Int) -> Int {
        max(2, min(gridCap, mapDimension))
    }

    static func seamPlan(
        sculptType: Int,
        columns: Int,
        rows: Int,
        seamXCoincident: Bool,
        seamYCoincident: Bool
    ) -> SeamPlan {
        let baseType = sculptType & 7
        let cols = sampledDimension(columns)
        let rws = sampledDimension(rows)
        let wrapsX = baseType != 3
        let wrapsY = baseType == 2
        let dupX = wrapsX && !seamXCoincident
        let dupY = wrapsY && !seamYCoincident
        return SeamPlan(
            baseType: baseType,
            columns: cols,
            rows: rws,
            outCols: dupX ? cols + 1 : cols,
            outRows: dupY ? rws + 1 : rws,
            wrapsX: wrapsX,
            wrapsY: wrapsY,
            duplicateX: dupX,
            duplicateY: dupY)
    }

    /// Output column/row -> sampled column/row. Only the
    /// appended closing seam wraps, back to 0; every
    /// other index is itself (no modulo smear).
    static func sourceIndex(output: Int, sampled: Int) -> Int {
        output == sampled ? 0 : output
    }

    /// Monotonic UV over the expanded grid.
    static func uv(output: Int, outCount: Int) -> Float {
        Float(output) / Float(outCount - 1)
    }

    /// Largest UV step any single triangle may span on
    /// an axis: one grid step, never a seam jump.
    static func maxUvStep(outCount: Int) -> Float {
        1 / Float(outCount - 1)
    }

    /// Coincidence test for seam pairs and for the
    /// pre-duplicated column/row detection (<= epsilon).
    static func coincident(dx: Float, dy: Float, dz: Float) -> Bool {
        (dx * dx + dy * dy + dz * dz).squareRoot() <= seamEpsilon
    }

    /// Seam normals average only across coincident
    /// pairs; non-coincident seam vertices keep their
    /// own normals.
    static func shouldAverageSeamPair(
        dx: Float, dy: Float, dz: Float
    ) -> Bool {
        coincident(dx: dx, dy: dy, dz: dz)
    }

    /// Sphere pole rows average whole-row only when the
    /// pole spread is strictly under epsilon (Android
    /// uses < here, <= for pair coincidence).
    static func shouldAveragePoleRow(
        baseType: Int, spread: Float
    ) -> Bool {
        baseType == 1 && spread < seamEpsilon
    }

    // MARK: - Mirror / invert

    struct Flags: Equatable {
        let mirror: Bool
        let invert: Bool
        var reverseWinding: Bool { mirror != invert }
        var xSign: Float { mirror ? -1 : 1 }
        /// Invert (with or without mirror) faces inward;
        /// mirror alone stays outward.
        var facesInward: Bool { invert }
    }

    static func flags(sculptType: Int) -> Flags {
        Flags(
            mirror: sculptType & 0x80 != 0,
            invert: sculptType & 0x40 != 0)
    }

    /// Columns always sample forward; invert never
    /// reverses the column order or mirrors u.
    static func sampleColumn(output: Int) -> Int { output }

    /// Triangle corner order for quad corners
    /// a=(x,y), b=(x+1,y), c=(x,y+1), d=(x+1,y+1),
    /// as offsets into [a, b, c, d].
    static func winding(reverse: Bool) -> [Int] {
        reverse ? [0, 2, 1, 1, 2, 3] : [0, 1, 2, 1, 3, 2]
    }

    // MARK: - Linear prim taper / shear

    /// Android taperScale, exact.
    static func taperScale(taper: Float, t: Float) -> Float {
        taper >= 0 ? 1 - taper * t : (1 + taper) - taper * t
    }

    /// Linear path scale for one axis before the
    /// separate taper term: taperScale(1 - pathScale, t).
    static func linearScale(pathScale: Float, t: Float) -> Float {
        taperScale(taper: 1 - pathScale, t: t)
    }

    /// Full linear step scale for one axis.
    static func stepScale(
        pathScale: Float, taper: Float, t: Float
    ) -> Float {
        linearScale(pathScale: pathScale, t: t)
            * taperScale(taper: taper, t: t)
    }

    /// Centered shear offset for one axis.
    static func shearOffset(shear: Float, t: Float) -> Float {
        shear * (t - 0.5)
    }

    struct LinearStep: Equatable {
        let offsetX: Float
        let offsetY: Float
        let offsetZ: Float
        let scaleX: Float
        let scaleY: Float
    }

    static func linearStep(
        pathScaleX: Float, pathScaleY: Float,
        taperX: Float, taperY: Float,
        shearX: Float, shearY: Float,
        t: Float
    ) -> LinearStep {
        LinearStep(
            offsetX: shearOffset(shear: shearX, t: t),
            offsetY: shearOffset(shear: shearY, t: t),
            offsetZ: t - 0.5,
            scaleX: stepScale(
                pathScale: pathScaleX, taper: taperX, t: t),
            scaleY: stepScale(
                pathScale: pathScaleY, taper: taperY, t: t))
    }

    // MARK: - Validated shell boundary (defect guard)

    /// Inspector/menu entry points reject what Android
    /// propagates: non-finite values and t outside
    /// 0...1. Returns nil instead of NaN geometry.
    static func validatedLinearStep(
        pathScaleX: Float, pathScaleY: Float,
        taperX: Float, taperY: Float,
        shearX: Float, shearY: Float,
        t: Float
    ) -> LinearStep? {
        let inputs = [
            pathScaleX, pathScaleY, taperX, taperY,
            shearX, shearY, t,
        ]
        guard inputs.allSatisfy({ $0.isFinite }),
            (0...1).contains(t)
        else { return nil }
        return linearStep(
            pathScaleX: pathScaleX, pathScaleY: pathScaleY,
            taperX: taperX, taperY: taperY,
            shearX: shearX, shearY: shearY, t: t)
    }
}
