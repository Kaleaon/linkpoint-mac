// MacFullbrightPbr558.swift
// Mirror cycle 558 (macOS) — Android PR #554 fullbright PBR/emissive slice.
//
// Origin semantics (Kaleaon/Linkpoint-Android PR #554, merge 32e5b083):
// GlesDrawListPlanner.requiresLitFullbright / resolveProgramId route a
// fullbright face to the lit program (uFullbright = 1.0) whenever it is
// PBR, has an emissive map, has a positive emissive factor channel, or
// carries a base/emissive KHR texture transform — so glTF PBR, KHR UV
// transforms and emissive survive fullbright. Plain fullbright faces keep
// the unlit program. Rigged faces with bone matrices take the rigged
// program first. In the lit shader, emissive moved out of the shaded
// accumulation and is added AFTER the fullbright mix, exactly once:
//   lit = mix(shaded, base, clamp(uFullbright,0,1)) + emissive + glowTerm
//
// macOS translation (never an iOS/Android copy): Filament on Metal, one
// pure stateless decision shared by every window's View so multi-window
// scenes can never disagree on a face's material variant; no per-window
// cache, no sandbox/entitlement surface, menu-bar/keyboard input does not
// affect material selection. Live wiring into the mac draw-list/material
// instance creation is G-558-mac-1. UNVERIFIED-ON-APPLE (no Xcode here).
//
// Origin defects not copied: NaN/infinite emissive factor channels are
// sanitised to 0 before the >0 test and before composition (origin: NaN
// silently failed the >0 test while still entering the shader uniform);
// negative emissive is clamped to 0 (origin added it raw post-mix, which
// could darken a fullbright face below its base colour); the rigged
// precedence is kept but the contract now requires the rigged variant to
// honour the same fullbright uniform + post-mix emissive, instead of
// silently dropping fullbright for rigged PBR faces.

import Foundation

/// Material program variant for one face, macOS Filament/Metal naming.
enum MacFaceProgram558: String, Equatable {
    case riggedMesh
    case primLit
    case primUnlit
}

/// Pure descriptor of the face properties the routing decision reads.
struct MacFaceDescriptor558: Equatable {
    var isRigged: Bool = false
    var hasBoneMatrices: Bool = false
    var fullbright: Bool = false
    var isPbr: Bool = false
    var hasEmissiveMap: Bool = false
    var emissiveR: Float = 0
    var emissiveG: Float = 0
    var emissiveB: Float = 0
    var hasBaseKhrTransform: Bool = false
    var hasEmissiveKhrTransform: Bool = false
}

enum MacFullbrightPbr558 {
    /// Sanitised emissive channel: finite and non-negative, else 0.
    static func sanitisedEmissiveChannel(_ value: Float) -> Float {
        guard value.isFinite, value > 0 else { return 0 }
        return value
    }

    /// True when a fullbright face must stay on the lit program so PBR,
    /// KHR UV transforms and emissive remain active (origin rule, with
    /// sanitised emissive channels).
    static func requiresLitFullbright(_ face: MacFaceDescriptor558) -> Bool {
        face.isPbr
            || face.hasEmissiveMap
            || sanitisedEmissiveChannel(face.emissiveR) > 0
            || sanitisedEmissiveChannel(face.emissiveG) > 0
            || sanitisedEmissiveChannel(face.emissiveB) > 0
            || face.hasBaseKhrTransform
            || face.hasEmissiveKhrTransform
    }

    /// Program selection, origin precedence: rigged (with bones) first,
    /// then plain fullbright to unlit, everything else lit.
    static func resolveProgram(_ face: MacFaceDescriptor558) -> MacFaceProgram558 {
        if face.isRigged && face.hasBoneMatrices { return .riggedMesh }
        if face.fullbright && !requiresLitFullbright(face) { return .primUnlit }
        return .primLit
    }

    /// The uFullbright uniform the selected program must receive: 1 only
    /// for a fullbright face routed to a program that shades (lit or
    /// rigged); the unlit program needs no uniform. This closes the
    /// origin gap where rigged fullbright faces lost the uniform.
    static func fullbrightUniform(_ face: MacFaceDescriptor558) -> Float {
        guard face.fullbright else { return 0 }
        switch resolveProgram(face) {
        case .primUnlit: return 0
        case .primLit, .riggedMesh: return 1
        }
    }

    /// Post-mix composition contract for the lit/rigged variants:
    /// emissive is added exactly once, after the fullbright mix, and is
    /// never part of the shaded accumulation. Channels are sanitised.
    /// `glowTerm` is the caller's existing glow contribution, unchanged.
    static func composeLit(
        shaded: (Float, Float, Float),
        base: (Float, Float, Float),
        fullbright: Float,
        emissive: (Float, Float, Float),
        glowTerm: (Float, Float, Float)
    ) -> (Float, Float, Float) {
        let t = fullbright.isFinite ? min(max(fullbright, 0), 1) : 0
        func channel(_ s: Float, _ b: Float, _ e: Float, _ g: Float) -> Float {
            s + (b - s) * t + sanitisedEmissiveChannel(e) + g
        }
        return (
            channel(shaded.0, base.0, emissive.0, glowTerm.0),
            channel(shaded.1, base.1, emissive.1, glowTerm.1),
            channel(shaded.2, base.2, emissive.2, glowTerm.2)
        )
    }
}
