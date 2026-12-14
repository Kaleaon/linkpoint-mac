// Linkpoint for macOS — unified static/GPU-skinned PBR
// material contract (mirror cycle 570).
//
// Origin: Android PR #527 "Unify static and GPU-skinned PBR
// materials with lit blending", merge
// acda9de93097c6bdfa33de9b461ee0e2daea445f (head 84feca0b,
// base 4d6b86a5, 49f +840/-2124; Android main 16c066df).
// Static and GPU-skinned faces share Filament's canonical
// core prim materials because a vertexDomain:object
// material with no skinning variantFilter gets skinning
// variants compiled automatically; the four duplicate
// *_skinned materials/caches retire, shared GLSL moves to
// materials/include/*.glsl expanded via //!include in both
// matc and the runtime fallback compiler, prim_lit_mask
// gains uGlow so glowing AlphaMode.MASK faces stay
// MASKED_LIT, non-fullbright BLEND / semi-transparent faces
// route BLEND_LIT with a Battery-Saver/CONSERVE
// allowLitBlend fallback, LitMaterialKey.cutoffOrGlow
// splits into cutoff + glow, UnlitMaterialKey gains
// doubleSided, refog / forEachLitAndMaskedInstance
// broadcast to opaque+masked+blended lit instances, the
// AVATAR_SKIN_PBR metallic=0 fallback is preserved for
// non-PBR rigged bodies/clothing, and diagnostics check
// prim_lit_blend for UNLIT_WHITE_UNTEXTURED without
// UNLIT_ALPHA_BLEND. #540 remainder still owed, not folded.
//
// Credited, not duplicated: LitMaterial (c51 — its
// glowing-mask-to-unlit rule is superseded by this cycle),
// MacLitBlend519 (lit blend + allowLitBlend gate; its
// 22-material catalog drops by the four retired skinned
// materials to 18), MacLitShaderContract554 (normal
// ordering / exposure-independent emissive over what were
// six lit shaders — now three canonical lit materials,
// each with a skinning variant), MacFullbrightPbr558.
//
// macOS translation (never an iOS/Android copy): Swift +
// SwiftUI, Filament on Metal, macosArm64/macosX64. The
// catalog and instance caches are per-SESSION, shared by
// every world window (multi-window shell), so no window
// can hold a retired skinned material another has dropped;
// the allowLitBlend gate is likewise global, driven by
// Low Power Mode + adaptive CONSERVE tier. Include files
// are bundled app resources resolved inside the sandbox
// container — never user-selected files, never paths
// escaping the bundle. The Graphics settings / View-menu
// copy reads "GPU skinning via Filament's core prim
// materials". Mouse/keyboard input does not affect
// material selection. No .mat/.filamat binaries are
// mirrored (Metal bundles are built per-platform; byte
// sizes are not invented). Policy + contract only until
// the live Filament seam wires it. UNVERIFIED-ON-APPLE.
//
// Origin defects NOT copied:
//  1. MatFileParser.expandIncludes was single-pass: an
//     include inside an included file was left literal,
//     so runtime source could differ from matc output.
//     Here expansion is recursive.
//  2. It had no cycle or depth guard and accepted any
//     \S+ name, including "../" traversal. Here cycles,
//     depth > 8, absolute and parent-escaping names are
//     rejected with a typed nil, and a missing include
//     is nil rather than a thrown stringly error.
//  3. PR body said 7 includes; the tree adds 8 .glsl
//     files. The catalog below lists all 8 by name.
//  4. Glow/cutoff entered cache keys unsanitised, so NaN
//     glow minted a distinct instance per face and -0.0
//     split keys. Here both are sanitised (finite,
//     clamped 0...1, -0.0 normalised) before keying.

import Foundation

public enum MacPbrUnify570 {

    // MARK: Catalog

    public static let canonicalMaterials = [
        "prim_lit", "prim_lit_mask", "prim_lit_blend",
        "prim", "prim_blend",
    ]
    public static let retiredSkinnedMaterials = [
        "prim_lit_skinned", "prim_lit_skinned_mask",
        "prim_lit_skinned_blend", "prim_unlit_skinned",
    ]
    /// MacLitBlend519 catalog 22 minus the four retired
    /// skinned materials; matches Android's 18 remaining
    /// .filamat bundles. No byte sizes invented.
    public static let canonicalCatalogCount = 18
    public static let sharedIncludes = [
        "pbr_lit_params.glsl", "pbr_lit_helpers.glsl",
        "pbr_lit_base_sample.glsl", "pbr_lit_channels.glsl",
        "pbr_lit_normal_and_post.glsl",
        "pbr_water_fog_params.glsl",
        "pbr_water_fog_helpers.glsl", "pbr_water_fog.glsl",
    ]
    public static func isRetired(_ name: String) -> Bool {
        retiredSkinnedMaterials.contains(name)
    }
    /// Attaching a canonical material never forces a
    /// skinned-mesh re-sync: skinning is a compiled
    /// variant of the same material (supersedes the
    /// cycle-519 skinned-blend attach rule).
    public static func attachForcesSkinnedResync(
        _ name: String
    ) -> Bool { false }

    // MARK: Routing (selectFilamentFaceShader contract)

    public enum AlphaKind: Equatable {
        case hidden, opaque, mask, blend
    }

    /// One route for static and GPU-skinned faces alike:
    /// `skinned` selects the material's compiled skinning
    /// variant, never a different material. Glowing MASK
    /// stays prim_lit_mask (uGlow emissive additive);
    /// only fullbright mask falls to prim_blend. BLEND is
    /// prim_lit_blend unless fullbright or the global
    /// allowLitBlend gate (Low Power Mode / CONSERVE)
    /// is closed. HUD is always unlit prim/prim_blend.
    public static func route(
        alpha: AlphaKind, fullbright: Bool, glow: Float,
        allowLitBlend: Bool, isHud: Bool, skinned: Bool
    ) -> String {
        _ = skinned
        _ = sanitisedUnit(glow)
        if isHud {
            return alpha == .blend || alpha == .mask
                ? "prim_blend" : "prim"
        }
        switch alpha {
        case .hidden:
            return "prim_lit_mask"
        case .opaque:
            return fullbright ? "prim" : "prim_lit"
        case .mask:
            return fullbright ? "prim_blend" : "prim_lit_mask"
        case .blend:
            return !fullbright && allowLitBlend
                ? "prim_lit_blend" : "prim_blend"
        }
    }

    // MARK: Cache keys (cutoff/glow split, doubleSided)

    public static func sanitisedUnit(_ value: Float) -> Float {
        guard value.isFinite else { return 0 }
        let clamped = min(max(value, 0), 1)
        return clamped == 0 ? 0 : clamped
    }

    public struct LitKey: Equatable, Hashable {
        public var masked: Bool
        public var blended: Bool
        public var cutoff: Float
        public var glow: Float
        public var doubleSided: Bool
        public init(masked: Bool, blended: Bool,
                    cutoff: Float, glow: Float,
                    doubleSided: Bool) {
            self.masked = masked
            self.blended = blended
            // Masked faces carry BOTH cutoff and glow now;
            // opaque/blended carry glow with cutoff 0.
            self.cutoff = masked
                ? MacPbrUnify570.sanitisedUnit(cutoff) : 0
            self.glow = MacPbrUnify570.sanitisedUnit(glow)
            self.doubleSided = doubleSided
        }
    }

    public struct UnlitKey: Equatable, Hashable {
        public var blend: Bool
        public var doubleSided: Bool
        public init(blend: Bool, doubleSided: Bool) {
            self.blend = blend
            self.doubleSided = doubleSided
        }
    }

    // MARK: Broadcast + avatar fallback + diagnostics

    /// refog / forEachLitAndMaskedInstance reach every
    /// lit group, blended included — a fog change must
    /// not leave lit-blend instances stale.
    public static let refogBroadcastGroups = [
        "litOpaque", "litMasked", "litBlended",
    ]

    /// Non-PBR rigged bodies/clothing keep the
    /// AVATAR_SKIN_PBR fallback with metallic pinned 0,
    /// so skin never reads as metal under IBL.
    public static func avatarSkinMetallic(
        isPbr: Bool, rigged: Bool
    ) -> Float? {
        (!isPbr && rigged) ? 0 : nil
    }

    /// prim_lit_blend is eligible for the untextured-
    /// white diagnostic but must not raise the unlit
    /// alpha-blend label — it is a lit material.
    public static func diagnostics(
        shader: String, hasTexture: Bool,
        r: Float, g: Float, b: Float, alpha: Float
    ) -> (unlitWhiteUntextured: Bool,
          unlitAlphaBlend: Bool) {
        let white = !hasTexture && r > 0.90 && g > 0.90
            && b > 0.90 && alpha > 0.25
            && ["prim", "prim_blend", "prim_lit",
                "prim_lit_blend"].contains(shader)
        return (white, shader == "prim_blend" && white)
    }

    // MARK: //!include expansion (recursive, guarded)

    public static let maxIncludeDepth = 8

    /// Expand `//!include <name>` lines recursively.
    /// Returns nil on a missing include, a cycle, depth
    /// over the cap, or a name that is absolute or
    /// escapes the bundled include directory. The
    /// resolver reads bundled sandbox resources only.
    public static func expandIncludes(
        _ source: String,
        resolve: (String) -> String?
    ) -> String? {
        expand(source, resolve: resolve, stack: [])
    }

    private static func expand(
        _ source: String,
        resolve: (String) -> String?,
        stack: [String]
    ) -> String? {
        var out: [String] = []
        for line in source.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(
                in: .whitespaces)
            guard trimmed.hasPrefix("//!include ") else {
                out.append(line)
                continue
            }
            var name = String(
                trimmed.dropFirst("//!include ".count))
                .trimmingCharacters(in: .whitespaces)
            if name.hasPrefix("\"") && name.hasSuffix("\"")
                && name.count > 1 {
                name = String(name.dropFirst().dropLast())
            }
            guard !name.isEmpty, !name.contains(" "),
                  !name.hasPrefix("/"),
                  !name.split(separator: "/")
                      .contains(".."),
                  stack.count < maxIncludeDepth,
                  !stack.contains(name),
                  let content = resolve(name),
                  let expanded = expand(
                      content, resolve: resolve,
                      stack: stack + [name])
            else { return nil }
            out.append(expanded)
        }
        return out.joined(separator: "\n")
    }
}
