// Golden checks for mirror cycle 607 (Apple PR #195
// shared focus wrappers, macOS parameters). Pure data
// + self-check; mirrored by the python replica run at
// landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacSharedFocus607TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias F = MacSharedFocus607

        // Widths: defaults, floors, caps, non-finite.
        check(F.sanitizedWidths(ring: 2, halo: 1)
              == F.Widths(ring: 2, halo: 1), "widths-default")
        check(F.sanitizedWidths(ring: 0, halo: -3)
              == F.Widths(ring: 2, halo: 1), "widths-floor")
        check(F.sanitizedWidths(ring: 99, halo: 99)
              == F.Widths(ring: 8, halo: 4), "widths-cap")
        check(F.sanitizedWidths(ring: .nan, halo: .infinity)
              == F.Widths(ring: 2, halo: 1), "widths-nonfinite")
        check(F.totalStrokeWidth() == 4, "total-default")
        check(F.totalStrokeWidth(ring: 99, halo: 99) == 16,
              "total-max")
        check(F.totalStrokeWidth(ring: .nan, halo: .nan) == 4,
              "total-nonfinite")

        // Radius: sanitised, clamped to bounds.
        check(F.cornerRadius(requested: 8, boundsWidth: 100,
                             boundsHeight: 40) == 8, "radius-ok")
        check(F.cornerRadius(requested: 99, boundsWidth: 20,
                             boundsHeight: 12) == 6, "radius-clamp")
        check(F.cornerRadius(requested: -1, boundsWidth: 20,
                             boundsHeight: 12) == 8, "radius-neg")
        check(F.cornerRadius(requested: .nan, boundsWidth: 20,
                             boundsHeight: 12) == 8, "radius-nan")

        // Provenance preserved; header resolution = OR.
        check(F.provenance(keyboard: true, voiceOver: true,
                           mouse: false) == .both, "prov-both")
        check(F.provenance(keyboard: false, voiceOver: true,
                           mouse: true) == .voiceOver, "prov-vo")
        check(F.provenance(keyboard: false, voiceOver: false,
                           mouse: true) == .mouse, "prov-mouse")
        check(F.resolvedHeaderFocus(keyboard: false,
                                    voiceOver: true),
              "header-vo")
        check(!F.resolvedHeaderFocus(keyboard: false,
                                     voiceOver: false),
              "header-none")

        // Paint: key window + enabled + keyboard/VO only.
        check(F.shouldPaint(wrapper: .button,
                            provenance: .keyboard,
                            isKeyWindow: true, isEnabled: true),
              "paint-keyboard")
        check(!F.shouldPaint(wrapper: .button,
                             provenance: .mouse,
                             isKeyWindow: true, isEnabled: true),
              "paint-mouse-no")
        check(!F.shouldPaint(wrapper: .surface,
                             provenance: .keyboard,
                             isKeyWindow: false, isEnabled: true),
              "paint-background-window-no")
        check(!F.shouldPaint(wrapper: .textField,
                             provenance: .voiceOver,
                             isKeyWindow: true, isEnabled: false),
              "paint-disabled-no")
        check(!F.shouldPaint(wrapper: .bare,
                             provenance: .both,
                             isKeyWindow: true, isEnabled: true),
              "paint-bare-no")

        // F78 suppression gates.
        check(F.maySuppressSystemEffect(
                wrapper: .button, ringRenders: true,
                contrastVerified: true, isKeyWindow: true,
                boundsWidth: 80, boundsHeight: 24),
              "suppress-ok")
        check(!F.maySuppressSystemEffect(
                wrapper: .button, ringRenders: false,
                contrastVerified: true, isKeyWindow: true,
                boundsWidth: 80, boundsHeight: 24),
              "suppress-no-ring")
        check(!F.maySuppressSystemEffect(
                wrapper: .button, ringRenders: true,
                contrastVerified: false, isKeyWindow: true,
                boundsWidth: 80, boundsHeight: 24),
              "suppress-unverified-contrast")
        check(!F.maySuppressSystemEffect(
                wrapper: .button, ringRenders: true,
                contrastVerified: true, isKeyWindow: true,
                boundsWidth: 3, boundsHeight: 3),
              "suppress-too-small")
        check(!F.appWideSuppressionAllowed(), "suppress-appwide-no")

        // Surface / header validity.
        check(F.surfaceValid(focusable: true,
                             accessibleName: true,
                             keyboardActivation: true),
              "surface-ok")
        check(!F.surfaceValid(focusable: true,
                              accessibleName: false,
                              keyboardActivation: true),
              "surface-unnamed-no")
        check(F.headerValid(headingTrait: true, ring: true,
                            programmaticFocus: true,
                            inTabOrder: false,
                            keyboardOperable: false),
              "header-ok")
        check(!F.headerValid(headingTrait: true, ring: true,
                             programmaticFocus: true,
                             inTabOrder: true,
                             keyboardOperable: false),
              "header-tab-stop-no")
        check(F.zeroLayoutShift(inset: true,
                                reservesSpace: false),
              "zero-shift")

        // Guardrail classifier + empty registry.
        check(F.audit(line: ".focusable(true)",
                      sameScopeHasRing: false,
                      inPolicyFile: false) == .bareFocusable,
              "audit-bare")
        check(F.audit(line: ".focusable(true)",
                      sameScopeHasRing: true,
                      inPolicyFile: false) == .clean,
              "audit-paired")
        check(F.audit(line: ".focusEffectDisabled(true)",
                      sameScopeHasRing: false,
                      inPolicyFile: false) == .suppressedNoRing,
              "audit-suppressed")
        check(F.audit(line: ".onAppear { focused = true }",
                      sameScopeHasRing: true,
                      inPolicyFile: false) == .focusStealOnAppear,
              "audit-steal")
        check(F.audit(line: "linkpointFocusableHeader()",
                      sameScopeHasRing: false,
                      inPolicyFile: false) == .adoption,
              "audit-adoption")
        check(F.audit(line: ".focusable(true)",
                      sameScopeHasRing: false,
                      inPolicyFile: true) == .clean,
              "audit-policy-file")
        check(!F.guardrailPasses(adoptions: 0, violations: 0),
              "guardrail-empty-fails")
        check(F.guardrailPasses(adoptions: 4, violations: 0),
              "guardrail-ok")
        check(F.defectsNotCopied(), "defects-not-copied")
        return failed
    }
}
