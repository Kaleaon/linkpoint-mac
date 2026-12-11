import Foundation

// Mirror cycle 459 (macOS): pinned vectors transcribing Android
// MathTest (PR #116, 4ea36fc3) case-for-case. Kotlin assertSame
// on the out-array has no Swift value-type analogue; the inout
// write is checked by contents instead. Pinned, not executed
// here — no Xcode/swiftc, Apple proof pending.

enum MacMathTestVectors {
    static func pinnedVectors459() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func near(_ a: Float, _ b: Float, _ tol: Float = 1e-6) -> Bool {
            abs(a - b) <= tol
        }
        typealias M = MacMath

        // vec3NormalizedRespectsDefaultAndCustomEpsilonAndFallback
        let v = M.Vec3(3, 4, 0).normalized()
        check("vec3Norm", near(v.x, 0.6) && near(v.y, 0.8) && near(v.z, 0))
        check("vec3ZeroFallback",
              M.Vec3.zero.normalized() == M.Vec3(0, 0, 1))
        check("vec3TinyFallback",
              M.Vec3(1e-13, 0, 0).normalized() == M.Vec3(0, 0, 1))
        check("vec3CustomFallbackHit",
              M.Vec3(5e-7, 0, 0).normalized(eps: 1e-6,
                                            fallback: M.Vec3(1, 0, 0))
              == M.Vec3(1, 0, 0))
        check("vec3CustomFallbackMiss",
              M.Vec3(5e-6, 0, 0).normalized(eps: 1e-5,
                                            fallback: M.Vec3(0, -1, 0))
              == M.Vec3(0, -1, 0))

        // quatNormalizedHandlesNonUnitAndNearZero
        let q = M.Quat(0, 0, 3, 4).normalized()
        check("quatNorm", near(q.x, 0) && near(q.y, 0)
              && near(q.z, 0.6) && near(q.w, 0.8))
        check("quatZeroFallback",
              M.Quat(0, 0, 0, 0).normalized() == M.Quat.identity)
        check("quatTinyFallback",
              M.Quat(1e-7, 0, 0, 0).normalized() == M.Quat.identity)
        check("quatCustomFallback",
              M.Quat(1e-4, 0, 0, 0).normalized(eps: 1e-3,
                                               fallback: M.Quat(1, 0, 0, 0))
              == M.Quat(1, 0, 0, 0))

        // smoothstepEvaluatesCurveAndEqualEdgeGuard
        check("smoothBelow", near(M.smoothstep(0, 1, -0.5), 0))
        check("smoothAt0", near(M.smoothstep(0, 1, 0), 0))
        check("smoothMid", near(M.smoothstep(0, 1, 0.5), 0.5))
        check("smoothAt1", near(M.smoothstep(0, 1, 1), 1))
        check("smoothAbove", near(M.smoothstep(0, 1, 2), 1))
        check("smoothQuarter", near(M.smoothstep(2, 6, 3), 0.15625))
        check("smoothEqualBelow", near(M.smoothstep(0.5, 0.5, 0.49), 0))
        check("smoothEqualAt", near(M.smoothstep(0.5, 0.5, 0.5), 1))
        check("smoothEqualAbove", near(M.smoothstep(0.5, 0.5, 0.51), 1))

        // composeTrsMatrixMatchesColumnMajorTranslationRotationScale
        let pos = M.Vec3(10, 20, 30)
        let rot = M.Quat.aroundZ(Float.pi / 2)
        var out = [Float](repeating: 0, count: 16)
        M.composeTrsMatrix(position: pos, rotation: rot,
                           sx: 2, sy: 3, sz: 4, into: &out)
        let expected: [Float] = [0, 2, 0, 0, -3, 0, 0, 0,
                                 0, 0, 4, 0, 10, 20, 30, 1]
        check("trsVec", zip(out, expected).allSatisfy {
            near($0.0, $0.1, 1e-5)
        })
        var scalar = [Float](repeating: 0, count: 16)
        M.composeTrsMatrix(px: pos.x, py: pos.y, pz: pos.z,
                           qx: rot.x, qy: rot.y, qz: rot.z, qw: rot.w,
                           sx: 2, sy: 3, sz: 4, into: &scalar)
        check("trsScalar", zip(scalar, expected).allSatisfy {
            near($0.0, $0.1, 1e-5)
        })
        let uniform = M.composeTrsMatrix(position: M.Vec3(1, 2, 3),
                                         rotation: .identity, scale: 5)
        check("trsUniform", uniform == [5, 0, 0, 0, 0, 5, 0, 0,
                                        0, 0, 5, 0, 1, 2, 3, 1])

        // normalizeVec3ArrayNormalizesInPlaceAndAppliesFallback
        var arr: [Float] = [3, 4, 0, 0, 0, 0, 1, 1, 1]
        M.normalizeVec3Array(&arr, eps: 1e-6, fallback: M.Vec3(0, 1, 0))
        let inv = 1 / sqrt(Float(3))
        check("normalizeArray",
              zip(arr, [0.6, 0.8, 0, 0, 1, 0, inv, inv, inv] as [Float])
              .allSatisfy { near($0.0, $0.1) })

        // computeSmoothNormalsHandlesValidTrianglesOutOfBoundsAndFallbacks
        let positions: [Float] = [0, 0, 0, 1, 0, 0, 0, 1, 0,
                                  1, 1, 0, 5, 5, 5]
        let indices = [0, 1, 2, 1, 3, 2, 0, 99, 1, -1, 0, 1]
        let normals = M.computeSmoothNormals(positions: positions,
                                             indices: indices)
        check("normalsSize", normals.count == positions.count)
        check("normalsUp", (0..<4).allSatisfy {
            near(normals[$0 * 3], 0) && near(normals[$0 * 3 + 1], 0)
            && near(normals[$0 * 3 + 2], 1)
        })
        check("normalsDegenerateZ",
              near(normals[12], 0) && near(normals[13], 0)
              && near(normals[14], 1))
        let yFb = M.computeSmoothNormals(positions: positions,
                                         indices: indices,
                                         fallback: M.Vec3(0, 1, 0))
        check("normalsDegenerateY",
              near(yFb[12], 0) && near(yFb[13], 1) && near(yFb[14], 0))
        var prev = [Float](repeating: 0, count: 15)
        prev[13] = 3
        prev[14] = 4
        let withPrev = M.computeSmoothNormals(positions: positions,
                                              indices: indices,
                                              fallbackNormals: prev)
        check("normalsFallbackArray",
              near(withPrev[12], 0) && near(withPrev[13], 0.6)
              && near(withPrev[14], 0.8))

        return failures
    }
}
