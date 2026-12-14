// MacFullbrightPbr558TestVectors.swift
// Golden vectors for mirror cycle 558 (Android PR #554 fullbright slice).
// Pure data + a self-check the Xcode test target can call; also mirrored
// by the python replica run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacFullbrightPbr558TestVectors {
    struct RoutingVector {
        let name: String
        let face: MacFaceDescriptor558
        let program: MacFaceProgram558
        let uniform: Float
    }

    static let routing: [RoutingVector] = [
        .init(name: "plain-lit",
              face: MacFaceDescriptor558(),
              program: .primLit, uniform: 0),
        .init(name: "plain-fullbright-unlit",
              face: MacFaceDescriptor558(fullbright: true),
              program: .primUnlit, uniform: 0),
        .init(name: "fullbright-pbr-lit",
              face: MacFaceDescriptor558(fullbright: true, isPbr: true),
              program: .primLit, uniform: 1),
        .init(name: "fullbright-emissive-map-lit",
              face: MacFaceDescriptor558(fullbright: true, hasEmissiveMap: true),
              program: .primLit, uniform: 1),
        .init(name: "fullbright-emissive-factor-lit",
              face: MacFaceDescriptor558(fullbright: true, emissiveG: 0.25),
              program: .primLit, uniform: 1),
        .init(name: "fullbright-base-khr-lit",
              face: MacFaceDescriptor558(fullbright: true, hasBaseKhrTransform: true),
              program: .primLit, uniform: 1),
        .init(name: "fullbright-emissive-khr-lit",
              face: MacFaceDescriptor558(fullbright: true, hasEmissiveKhrTransform: true),
              program: .primLit, uniform: 1),
        .init(name: "fullbright-nan-emissive-unlit",
              face: MacFaceDescriptor558(fullbright: true, emissiveR: .nan),
              program: .primUnlit, uniform: 0),
        .init(name: "fullbright-negative-emissive-unlit",
              face: MacFaceDescriptor558(fullbright: true, emissiveB: -1),
              program: .primUnlit, uniform: 0),
        .init(name: "rigged-with-bones",
              face: MacFaceDescriptor558(isRigged: true, hasBoneMatrices: true),
              program: .riggedMesh, uniform: 0),
        .init(name: "rigged-fullbright-pbr-keeps-uniform",
              face: MacFaceDescriptor558(isRigged: true, hasBoneMatrices: true,
                                         fullbright: true, isPbr: true),
              program: .riggedMesh, uniform: 1),
        .init(name: "rigged-no-bones-falls-through",
              face: MacFaceDescriptor558(isRigged: true, fullbright: true),
              program: .primUnlit, uniform: 0),
        .init(name: "pbr-not-fullbright-lit",
              face: MacFaceDescriptor558(isPbr: true, emissiveR: 1),
              program: .primLit, uniform: 0),
    ]

    /// Returns the names of failing vectors; empty means all pass.
    static func failures() -> [String] {
        var failed: [String] = []
        for v in routing {
            if MacFullbrightPbr558.resolveProgram(v.face) != v.program
                || MacFullbrightPbr558.fullbrightUniform(v.face) != v.uniform {
                failed.append(v.name)
            }
        }
        // Composition: fullbright mix to base, emissive added once after.
        let composed = MacFullbrightPbr558.composeLit(
            shaded: (0.1, 0.2, 0.3), base: (0.4, 0.5, 0.6),
            fullbright: 1, emissive: (0.05, 0, .nan), glowTerm: (0, 0.01, 0))
        if abs(composed.0 - 0.45) > 0.0001
            || abs(composed.1 - 0.51) > 0.0001
            || abs(composed.2 - 0.6) > 0.0001 {
            failed.append("compose-fullbright-emissive-once")
        }
        // Half mix, negative emissive clamped, no double-count in shaded.
        let half = MacFullbrightPbr558.composeLit(
            shaded: (0, 0, 0), base: (1, 1, 1),
            fullbright: 0.5, emissive: (-2, 0.25, 0), glowTerm: (0, 0, 0))
        if abs(half.0 - 0.5) > 0.0001 || abs(half.1 - 0.75) > 0.0001 {
            failed.append("compose-half-mix-clamp")
        }
        return failed
    }
}
