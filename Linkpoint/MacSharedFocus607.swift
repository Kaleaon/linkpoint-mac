import Foundation

// Mirror cycle 607 (macOS): close owed Apple PR #195
// "feat(a11y): wire shared focus wrappers with CI
// guardrail" (merge 9506d7cf, head cccd6ce9, base
// b027cb3a, 34f +892/-259). Newest Apple landing
// 5ffabfca..3654c92f is a trivial CommerceInventoryStore
// compile fix (initialName, handler call) — iOS names,
// nothing to mirror — so the c606 fallback owed here
// is taken. Windows c533e316 / Linux 5e6697fc landed
// #195 in c606; Android verified, iOS origin.
// Semantics credited to #195: four shared wrappers
// (button style, surface, header, text field) over
// sanitizedWidths (non-finite -> default, ring floored
// 2 capped 8, halo floored 1 capped 4),
// totalStrokeWidth = ring + 2*halo, default corner
// radius 8, resolvedHeaderFocus = keyboard OR
// accessibility focus, F78: system focus effect
// suppressed only where the custom ring renders, and
// a check-focus-rings guardrail. WCAG 2.2 SC 2.4.7 /
// 1.4.11 / 2.4.13, techniques C40/G195, failure F78.
// Ring pair/geometry credited to MacFocusRing510
// (c510) and pane-title transfer to
// MacLiveRegionFocus497 — not re-landed.
//
// macOS translation, never an iOS copy: mouse +
// keyboard, menu bar, multi-window resizable desktop.
// The ring paints only in the KEY window (a click
// that activates a background window must not paint
// there), only for keyboard / Full Keyboard Access /
// menu-shortcut / VoiceOver provenance — a mouse
// click that merely focuses does not paint — and
// never on a disabled control. Headers are reached
// by VoiceOver rotor and pane-title transfer, not by
// joining the Tab order. Suppression is per-control
// (.focusEffectDisabled), never app-wide, and needs
// the c510 contrast pair verified. Policy only: no
// SwiftUI wiring is faked. UNVERIFIED-ON-APPLE.
//
// Defects in #195, NOT copied: panel onAppear
// stealing accessibility focus; header losing its
// heading trait; non-interactive header in the tab
// order; 12-line-window guardrail pairing crediting
// unrelated neighbours; unconditional suppression
// (hard-coded shouldSuppress(true)); pointer/touch
// painting; focusable surface with no accessible
// name or keyboard activation; unsanitised
// radius/shape; tested totalStrokeWidth not the drawn
// value; guardrail passing vacuously on an empty
// registry; disabled state outside the contract;
// keyboard/accessibility provenance conflated by OR.

enum MacSharedFocus607 {
    static let defaultRingWidth = 2.0
    static let defaultHaloWidth = 1.0
    static let maxRingWidth = 8.0
    static let maxHaloWidth = 4.0
    static let defaultCornerRadius = 8.0

    struct Widths: Equatable { var ring: Double; var halo: Double }

    static func sanitizedWidths(ring: Double,
                                halo: Double) -> Widths {
        Widths(
            ring: ring.isFinite
                ? min(max(ring, defaultRingWidth), maxRingWidth)
                : defaultRingWidth,
            halo: halo.isFinite
                ? min(max(halo, defaultHaloWidth), maxHaloWidth)
                : defaultHaloWidth)
    }

    /// The drawn value, not a parallel tested value:
    /// callers stroke exactly this total.
    static func totalStrokeWidth(ring: Double = defaultRingWidth,
                                 halo: Double = defaultHaloWidth)
        -> Double {
        let w = sanitizedWidths(ring: ring, halo: halo)
        return w.ring + 2 * w.halo
    }

    /// Radius sanitised and clamped to the bounds, so
    /// a small control never gets a pill it cannot draw.
    static func cornerRadius(requested: Double,
                             boundsWidth: Double,
                             boundsHeight: Double) -> Double {
        guard requested.isFinite, requested >= 0,
              boundsWidth.isFinite, boundsHeight.isFinite
        else { return defaultCornerRadius }
        let cap = min(boundsWidth, boundsHeight) / 2
        return cap > 0 ? min(requested, cap) : 0
    }

    enum Wrapper: Equatable {
        case button, surface, header, textField, bare
    }

    /// Provenance preserved (repair of the OR): a stuck
    /// VoiceOver focus stays distinguishable from Tab.
    enum Provenance: Equatable {
        case none, keyboard, voiceOver, both, mouse
    }

    static func provenance(keyboard: Bool, voiceOver: Bool,
                           mouse: Bool) -> Provenance {
        if keyboard && voiceOver { return .both }
        if keyboard { return .keyboard }
        if voiceOver { return .voiceOver }
        if mouse { return .mouse }
        return .none
    }

    static func resolvedHeaderFocus(keyboard: Bool,
                                    voiceOver: Bool) -> Bool {
        keyboard || voiceOver
    }

    /// Paint rule in macOS parameters: key window only,
    /// enabled only, keyboard/VoiceOver provenance only.
    /// Menu-bar shortcut activation counts as keyboard.
    static func shouldPaint(wrapper: Wrapper,
                            provenance: Provenance,
                            isKeyWindow: Bool,
                            isEnabled: Bool) -> Bool {
        guard wrapper != .bare, isKeyWindow, isEnabled
        else { return false }
        switch provenance {
        case .keyboard, .voiceOver, .both: return true
        case .none, .mouse: return false
        }
    }

    /// F78: .focusEffectDisabled only where the custom
    /// ring actually renders, its c510 pair verified,
    /// in the key window, on bounds big enough to draw
    /// the total stroke; otherwise the native AppKit
    /// ring stays. Never app-wide.
    static func maySuppressSystemEffect(
        wrapper: Wrapper, ringRenders: Bool,
        contrastVerified: Bool, isKeyWindow: Bool,
        boundsWidth: Double, boundsHeight: Double) -> Bool {
        guard wrapper != .bare, ringRenders,
              contrastVerified, isKeyWindow else { return false }
        let need = totalStrokeWidth()
        return boundsWidth >= need && boundsHeight >= need
    }

    static func appWideSuppressionAllowed() -> Bool { false }
    static func windowPairingAllowed() -> Bool { false }

    /// A focusable surface (radar/minimap/preview) must
    /// be named and keyboard-operable (Return/Space);
    /// focusable-but-inert is the #195 defect.
    static func surfaceValid(focusable: Bool,
                             accessibleName: Bool,
                             keyboardActivation: Bool) -> Bool {
        focusable && accessibleName && keyboardActivation
    }

    /// Header: heading trait + ring + programmatic
    /// (rotor/pane-title) focus, and NOT a Tab stop
    /// unless it is itself keyboard-operable.
    static func headerValid(headingTrait: Bool, ring: Bool,
                            programmaticFocus: Bool,
                            inTabOrder: Bool,
                            keyboardOperable: Bool) -> Bool {
        headingTrait && ring && programmaticFocus
            && (!inTabOrder || keyboardOperable)
    }

    /// Inset ring, zero outer extent, zero layout shift
    /// in a resizable multi-window layout.
    static func zeroLayoutShift(inset: Bool,
                                reservesSpace: Bool) -> Bool {
        inset && !reservesSpace
    }

    enum Audit: Equatable {
        case clean, adoption, bareFocusable
        case suppressedNoRing, focusStealOnAppear
    }

    /// Guardrail classifier on comment/string-stripped
    /// source. Pairing must be same-scope (repair of
    /// the 12-line window); onAppear focus theft is
    /// its own violation class.
    static func audit(line: String, sameScopeHasRing: Bool,
                      inPolicyFile: Bool) -> Audit {
        if inPolicyFile { return .clean }
        let adoption = line.contains("linkpointFocusRing(")
            || line.contains("linkpointFocusableHeader(")
            || line.contains("linkpointFocusableSurface(")
            || line.contains("LinkpointFocusableButtonStyle(")
            || line.contains("MacSharedFocus607")
        if adoption { return .adoption }
        if line.contains(".onAppear")
            && (line.contains("focused = true")
                || line.contains("accessibilityFocused = true")) {
            return .focusStealOnAppear
        }
        if line.contains(".focusable(") && !sameScopeHasRing {
            return .bareFocusable
        }
        if line.contains(".focusEffectDisabled(")
            && !sameScopeHasRing {
            return .suppressedNoRing
        }
        return .clean
    }

    /// An empty registry fails: the guardrail may not
    /// pass vacuously with no adoption at all.
    static func guardrailPasses(adoptions: Int,
                                violations: Int) -> Bool {
        adoptions > 0 && violations == 0
    }

    static func defectsNotCopied() -> Bool {
        !windowPairingAllowed() && !appWideSuppressionAllowed()
            && provenance(keyboard: true, voiceOver: true,
                          mouse: false) == .both
            && !surfaceValid(focusable: true,
                             accessibleName: false,
                             keyboardActivation: false)
            && !guardrailPasses(adoptions: 0, violations: 0)
            && !shouldPaint(wrapper: .button,
                            provenance: .mouse,
                            isKeyWindow: true, isEnabled: true)
    }
}
