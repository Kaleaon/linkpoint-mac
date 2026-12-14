// Mirror cycle 570 (macOS) test vectors for
// MacPbrUnify570. Pure checks, no XCTest dependency;
// runAll() returns the names of any failing vectors.

import Foundation

public enum MacPbrUnify570TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacPbrUnify570

        check("catalog", P.canonicalMaterials.count == 5
            && P.retiredSkinnedMaterials.count == 4
            && P.canonicalCatalogCount == 18
            && P.sharedIncludes.count == 8
            && P.isRetired("prim_lit_skinned_blend")
            && !P.isRetired("prim_lit_blend")
            && !P.attachForcesSkinnedResync("prim_lit_blend"))

        // Static and skinned route identically, every kind.
        for alpha in [P.AlphaKind.hidden, .opaque, .mask,
                      .blend] {
            for fullbright in [false, true] {
                check("skinned-same-\(alpha)-\(fullbright)",
                    P.route(alpha: alpha,
                            fullbright: fullbright, glow: 0.5,
                            allowLitBlend: true, isHud: false,
                            skinned: true)
                    == P.route(alpha: alpha,
                               fullbright: fullbright,
                               glow: 0.5, allowLitBlend: true,
                               isHud: false, skinned: false))
            }
        }
        check("glow-mask-lit",
            P.route(alpha: .mask, fullbright: false, glow: 1,
                    allowLitBlend: true, isHud: false,
                    skinned: true) == "prim_lit_mask")
        check("fullbright-mask-unlit",
            P.route(alpha: .mask, fullbright: true, glow: 1,
                    allowLitBlend: true, isHud: false,
                    skinned: false) == "prim_blend")
        check("blend-lit-and-fallback",
            P.route(alpha: .blend, fullbright: false, glow: 0,
                    allowLitBlend: true, isHud: false,
                    skinned: false) == "prim_lit_blend"
            && P.route(alpha: .blend, fullbright: false,
                       glow: 0, allowLitBlend: false,
                       isHud: false, skinned: false)
                == "prim_blend"
            && P.route(alpha: .blend, fullbright: true,
                       glow: 0, allowLitBlend: true,
                       isHud: false, skinned: false)
                == "prim_blend")
        check("opaque-hidden-hud",
            P.route(alpha: .opaque, fullbright: false,
                    glow: 0, allowLitBlend: true,
                    isHud: false, skinned: false) == "prim_lit"
            && P.route(alpha: .opaque, fullbright: true,
                       glow: 0, allowLitBlend: true,
                       isHud: false, skinned: false) == "prim"
            && P.route(alpha: .hidden, fullbright: true,
                       glow: 0, allowLitBlend: false,
                       isHud: false, skinned: true)
                == "prim_lit_mask"
            && P.route(alpha: .blend, fullbright: false,
                       glow: 0, allowLitBlend: true,
                       isHud: true, skinned: false)
                == "prim_blend"
            && P.route(alpha: .opaque, fullbright: false,
                       glow: 0, allowLitBlend: true,
                       isHud: true, skinned: false) == "prim")

        // Keys: cutoff and glow are independent fields.
        let maskedGlow = P.LitKey(masked: true, blended: false,
                                  cutoff: 0.5, glow: 0.25,
                                  doubleSided: false)
        check("key-split", maskedGlow.cutoff == 0.5
            && maskedGlow.glow == 0.25
            && maskedGlow != P.LitKey(masked: true,
                                      blended: false,
                                      cutoff: 0.5, glow: 0,
                                      doubleSided: false)
            && P.LitKey(masked: false, blended: true,
                        cutoff: 0.9, glow: 0.25,
                        doubleSided: false).cutoff == 0)
        check("key-sanitised",
            P.LitKey(masked: true, blended: false,
                     cutoff: .nan, glow: -0.0,
                     doubleSided: false)
            == P.LitKey(masked: true, blended: false,
                        cutoff: 0, glow: 0, doubleSided: false)
            && P.sanitisedUnit(2) == 1
            && P.sanitisedUnit(.infinity) == 0)
        check("unlit-double-sided",
            P.UnlitKey(blend: true, doubleSided: true)
                != P.UnlitKey(blend: true, doubleSided: false))

        check("refog-avatar-diagnostics",
            P.refogBroadcastGroups
                == ["litOpaque", "litMasked", "litBlended"]
            && P.avatarSkinMetallic(isPbr: false,
                                    rigged: true) == 0
            && P.avatarSkinMetallic(isPbr: true,
                                    rigged: true) == nil
            && P.diagnostics(shader: "prim_lit_blend",
                             hasTexture: false, r: 1, g: 1,
                             b: 1, alpha: 1)
                .unlitWhiteUntextured
            && !P.diagnostics(shader: "prim_lit_blend",
                              hasTexture: false, r: 1, g: 1,
                              b: 1, alpha: 1).unlitAlphaBlend
            && !P.diagnostics(shader: "prim_lit_blend",
                              hasTexture: true, r: 1, g: 1,
                              b: 1, alpha: 1)
                .unlitWhiteUntextured)

        // Includes: recursive, guarded.
        let files = [
            "a.glsl": "A\n//!include b.glsl\nA2",
            "b.glsl": "B",
            "self.glsl": "//!include self.glsl",
        ]
        check("include-recursive",
            P.expandIncludes("x\n//!include a.glsl\ny") {
                files[$0]
            } == "x\nA\nB\nA2\ny")
        check("include-quoted",
            P.expandIncludes("//!include \"b.glsl\"") {
                files[$0]
            } == "B")
        check("include-missing-cycle-traversal",
            P.expandIncludes("//!include nope.glsl") {
                files[$0]
            } == nil
            && P.expandIncludes("//!include self.glsl") {
                files[$0]
            } == nil
            && P.expandIncludes("//!include ../secret") {
                files[$0]
            } == nil
            && P.expandIncludes("//!include /etc/passwd") {
                files[$0]
            } == nil)
        check("include-plain-passthrough",
            P.expandIncludes("material { }") { files[$0] }
                == "material { }")

        return failures
    }
}
