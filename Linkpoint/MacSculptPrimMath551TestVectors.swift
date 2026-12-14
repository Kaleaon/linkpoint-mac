import Foundation

// Mirror cycle 551 (macOS) vectors for
// MacSculptPrimMath551 — pure values, no session.
// Goldens mirror Android PR #545's SculptTest /
// PrimVolumeTest (5ff05d98): 16x16 maps, open sphere
// 17x16, pre-duplicated 16x16, plane 16x16, open torus
// 17x17, closed torus 16x16; negative taper
// pathScale 1.5/1.25, collapse at 2.0, centered shear
// bounds -0.75...0.75.

enum MacSculptPrimMath551TestVectors {

    typealias P = MacSculptPrimMath551

    /// (sculptType, seamX, seamY, outCols, outRows,
    ///  vertexCount, indexCount) on a 16x16 map.
    /// Types: 0 none/cylinder-class, 1 sphere,
    /// 2 torus, 3 plane.
    static let seamGoldens: [(Int, Bool, Bool, Int, Int, Int, Int)] = [
        (1, false, false, 17, 16, 17 * 16, 16 * 15 * 6),
        (1, true, false, 16, 16, 16 * 16, 15 * 15 * 6),
        (0, false, false, 17, 16, 17 * 16, 16 * 15 * 6),
        (0, true, false, 16, 16, 16 * 16, 15 * 15 * 6),
        (3, false, false, 16, 16, 16 * 16, 15 * 15 * 6),
        (2, false, false, 17, 17, 17 * 17, 16 * 16 * 6),
        (2, true, true, 16, 16, 16 * 16, 15 * 15 * 6),
        (2, true, false, 16, 17, 16 * 17, 15 * 16 * 6),
        (2, false, true, 17, 16, 17 * 16, 16 * 15 * 6),
    ]

    /// (mirror, invert, reverseWinding, xSign, inward)
    static let flagGoldens: [(Bool, Bool, Bool, Float, Bool)] = [
        (false, false, false, 1, false),
        (false, true, true, 1, true),
        (true, false, true, -1, false),
        (true, true, false, -1, true),
    ]

    /// (pathScale, scale at t=0, scale at t=1), taper 0.
    static let linearGoldens: [(Float, Float, Float)] = [
        (1.0, 1.0, 1.0),
        (1.5, 0.5, 1.0),
        (1.25, 0.75, 1.0),
        (2.0, 0.0, 1.0),
        (0.5, 1.0, 0.5),
        (0.0, 1.0, 0.0),
    ]

    /// (shear, offset t=0, offset t=0.5, offset t=1)
    static let shearGoldens: [(Float, Float, Float, Float)] = [
        (0.5, -0.25, 0, 0.25),
        (-0.5, 0.25, 0, -0.25),
        (0, 0, 0, 0),
    ]

    static func failures() -> [String] {
        var bad: [String] = []
        func check(_ ok: Bool, _ label: String) {
            if !ok { bad.append(label) }
        }
        func near(_ a: Float, _ b: Float) -> Bool {
            abs(a - b) <= 1e-6
        }

        for (type, sx, sy, oc, orws, vc, ic) in seamGoldens {
            let plan = P.seamPlan(
                sculptType: type, columns: 16, rows: 16,
                seamXCoincident: sx, seamYCoincident: sy)
            check(plan.outCols == oc, "outCols type \(type)")
            check(plan.outRows == orws, "outRows type \(type)")
            check(plan.vertexCount == vc, "verts type \(type)")
            check(plan.indexCount == ic, "indices type \(type)")
        }
        // Flag bits do not change the seam plan.
        let flagged = P.seamPlan(
            sculptType: 1 | 0x80 | 0x40, columns: 16, rows: 16,
            seamXCoincident: false, seamYCoincident: false)
        check(flagged.baseType == 1 && flagged.outCols == 17,
            "flags masked from baseType")
        // Dimension clamp 2...32.
        check(P.sampledDimension(1) == 2, "clamp low")
        check(P.sampledDimension(64) == 32, "clamp high")
        check(P.sampledDimension(16) == 16, "clamp mid")
        // Seam source wrap only at the appended index.
        check(P.sourceIndex(output: 16, sampled: 16) == 0,
            "seam source wraps to 0")
        check(P.sourceIndex(output: 15, sampled: 16) == 15,
            "non-seam source is itself")
        // Monotonic UV, exact endpoints, one-step span.
        check(near(P.uv(output: 0, outCount: 17), 0), "u0")
        check(near(P.uv(output: 16, outCount: 17), 1), "u1")
        check(near(P.maxUvStep(outCount: 17), 1.0 / 16.0),
            "max u step")
        var prev: Float = -1
        for x in 0...16 {
            let u = P.uv(output: x, outCount: 17)
            check(u > prev, "u monotonic \(x)")
            prev = u
        }
        // Coincidence guard, epsilon inclusive.
        check(P.coincident(dx: 0.02, dy: 0, dz: 0),
            "epsilon inclusive")
        check(!P.coincident(dx: 0.021, dy: 0, dz: 0),
            "beyond epsilon")
        check(P.shouldAverageSeamPair(dx: 0, dy: 0, dz: 0),
            "coincident pair averages")
        check(!P.shouldAverageSeamPair(dx: 0.5, dy: 0, dz: 0),
            "open pair does not average")
        // Pole row: sphere only, strict spread.
        check(P.shouldAveragePoleRow(baseType: 1, spread: 0.019),
            "pole averages")
        check(!P.shouldAveragePoleRow(baseType: 1, spread: 0.02),
            "pole spread strict")
        check(!P.shouldAveragePoleRow(baseType: 2, spread: 0),
            "non-sphere pole never")

        for (mirror, invert, reverse, sign, inward) in flagGoldens {
            let type = (mirror ? 0x80 : 0) | (invert ? 0x40 : 0) | 1
            let f = P.flags(sculptType: type)
            check(f.mirror == mirror && f.invert == invert,
                "flags \(type)")
            check(f.reverseWinding == reverse, "reverse \(type)")
            check(f.xSign == sign, "xSign \(type)")
            check(f.facesInward == inward, "inward \(type)")
        }
        check(P.winding(reverse: false) == [0, 1, 2, 1, 3, 2],
            "forward winding")
        check(P.winding(reverse: true) == [0, 2, 1, 1, 2, 3],
            "reverse winding")
        check(P.sampleColumn(output: 7) == 7,
            "columns sample forward")

        for (ps, bottom, top) in linearGoldens {
            check(near(P.linearScale(pathScale: ps, t: 0), bottom),
                "linear bottom \(ps)")
            check(near(P.linearScale(pathScale: ps, t: 1), top),
                "linear top \(ps)")
        }
        // Separate taper multiplies: pathScale 1.5 with
        // taper 0.5 gives 0.5 at bottom, 0.5 at top.
        check(near(P.stepScale(pathScale: 1.5, taper: 0.5, t: 0), 0.5),
            "combined bottom")
        check(near(P.stepScale(pathScale: 1.5, taper: 0.5, t: 1), 0.5),
            "combined top")
        for (shear, at0, atMid, at1) in shearGoldens {
            check(near(P.shearOffset(shear: shear, t: 0), at0),
                "shear bottom \(shear)")
            check(near(P.shearOffset(shear: shear, t: 0.5), atMid),
                "shear centre \(shear)")
            check(near(P.shearOffset(shear: shear, t: 1), at1),
                "shear top \(shear)")
        }
        // Centered shear unit bounds: profile half 0.5
        // plus shear 0.5 * 0.5 reaches exactly 0.75.
        check(near(0.5 + P.shearOffset(shear: 0.5, t: 1), 0.75),
            "shear bound top")
        check(near(-0.5 + P.shearOffset(shear: 0.5, t: 0), -0.75),
            "shear bound bottom")
        // Full step: collapse bottom, unit top, centred z.
        let collapsed = P.linearStep(
            pathScaleX: 2, pathScaleY: 2, taperX: 0, taperY: 0,
            shearX: 0.5, shearY: -0.5, t: 0)
        check(collapsed.scaleX == 0 && collapsed.scaleY == 0,
            "collapsed bottom scale")
        check(near(collapsed.offsetX, -0.25)
            && near(collapsed.offsetY, 0.25)
            && near(collapsed.offsetZ, -0.5), "collapsed offsets")
        // Validated boundary rejects Android-propagated junk.
        check(P.validatedLinearStep(
            pathScaleX: .nan, pathScaleY: 1, taperX: 0, taperY: 0,
            shearX: 0, shearY: 0, t: 0) == nil, "NaN rejected")
        check(P.validatedLinearStep(
            pathScaleX: 1, pathScaleY: 1, taperX: 0, taperY: 0,
            shearX: .infinity, shearY: 0, t: 0) == nil,
            "infinity rejected")
        check(P.validatedLinearStep(
            pathScaleX: 1, pathScaleY: 1, taperX: 0, taperY: 0,
            shearX: 0, shearY: 0, t: 1.5) == nil,
            "t out of range rejected")
        check(P.validatedLinearStep(
            pathScaleX: 1.5, pathScaleY: 1.25, taperX: 0, taperY: 0,
            shearX: 0, shearY: 0, t: 0) != nil, "valid accepted")
        return bad
    }
}
