import Foundation

// Mirror cycle 510 (macOS): Android PR #368
// "feat(a11y): add contrast-verified focus ring tokens
// and shared focus modifiers" (merge 5486102b, head
// 13bc4bb0, base 3b4a2710, 17 files +341/-75), read
// exactly via PAT gh.py. Semantics from the diff:
// ResolvedLook gains focusRingColor/focusRingHaloColor
// resolved by resolveFocusRingPair (preferred primary;
// ring >= 3:1 against card/panel/header when one colour
// can, else anchored >= 4.5:1 on card; halo = card
// pushed to 9:1 against ring); AccessibleControls gains
// linkpointFocusRing (2 dp ring over a halo stroke of
// ring + 2*1 dp, drawn in drawWithContent, no layout
// shift), linkpointFocusable (ring + focusable), and
// linkpointFocusableHeader (focusRequester + focusable
// + heading semantics). Call sites: every SkinSlider
// NavChrome thumb branch (16 ring applications), 3
// interactive canvases (texture preview, radar,
// minimap), 4 focus-managed headers (tool panel,
// minimap, MCP HUD, script dialog); guardrail tests
// pin contrast over 62 palettes x 21 packs and reject
// bare .focusable() in viewer/ui.
//
// macOS translation, never an iOS/Android copy:
// mouse+keyboard, multi-window. The ring shows for
// keyboard focus in the key window only (a click in a
// background window must not paint a ring there);
// headers take @FocusState targets + isHeader trait +
// the cycle-497 pane title; sliders keep the native
// AppKit focus ring unless a themed thumb is drawn, in
// which case the thumb shape carries this ring.
// Increase Contrast widens the ring (macOS parameter).
// Policy only: no SwiftUI modifier wiring is faked.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.
//
// Prior mac credit, untouched: MacColorContrast
// (cycle 35 ensureMinContrast/Both), MacAccessible-
// Controls (cycle 90), MacLiveRegionFocus497 (panel
// focus transfer/restore, headings, pane titles),
// MacShellChromePolicy header slots. No focus-ring
// tokens, pair resolver, or ring geometry existed.
//
// Android defects recorded, NOT copied:
// (1) The two-colour guarantee is palette-bound, not
//     universal: halo derives from cardSurface only,
//     and a 20,000-case random-surface sweep of the
//     exact algorithm fails max(ring,halo) >= 3:1 on
//     210 cases (worst 2.30:1). Here the resolved pair
//     is VERIFIED against all three surfaces and falls
//     back to the black/white extreme pair (provably
//     >= 4.58:1 two-colour on any surface) on failure.
// (2) The bare-focusable guardrail regex only rejects
//     `.focusable()` with empty parens; a bare
//     `.focusable(enabled = ...)` without a ring slips
//     through. The catalog below classifies by surface
//     kind, not call spelling.
// (3) drawWithContent does not prevent clipping by a
//     clipping ancestor: the halo extends 2 dp past
//     the bounds. Geometry here carries the required
//     overflow allowance explicitly.

enum MacFocusRing510 {
    /// Android linkpointFocusRing defaults, exact.
    static let ringWidthPt = 2.0
    static let haloWidthPt = 1.0
    static let minRatio = MacColorContrast.wcagAAChrome
    static let anchorRatio = MacColorContrast.wcagAAText
    static let haloTargetRatio = 9.0
    /// Halo stroke is centred under the ring stroke:
    /// ring + 2*halo total, halo visible haloWidthPt
    /// on each side, extending ring/2 + halo past the
    /// control bounds.
    static var haloStrokeWidthPt: Double {
        ringWidthPt + haloWidthPt * 2
    }
    static var overflowAllowancePt: Double {
        ringWidthPt / 2 + haloWidthPt
    }

    struct Pair: Equatable {
        var ring: MacRGB
        var halo: MacRGB
        /// True when the Android algorithm's pair failed
        /// verification and the extreme pair was used.
        var usedExtremeFallback: Bool
    }

    /// Android resolveFocusRingPair, exact, plus the
    /// verification/fallback of defect (1).
    static func resolvePair(preferred: MacRGB,
                            cardSurface: MacRGB,
                            panelSurface: MacRGB,
                            headerBackground: MacRGB) -> Pair {
        let surfaces = [cardSurface, panelSurface, headerBackground]
        let allSatisfied = ensureMinContrastAgainstAll(
            preferred, surfaces, minRatio: minRatio)
        let ring: MacRGB
        if surfaces.allSatisfy({
            MacColorContrast.contrastRatio(allSatisfied, $0) >= minRatio
        }) {
            ring = allSatisfied
        } else {
            ring = MacColorContrast.ensureMinContrast(
                preferred, cardSurface, minRatio: anchorRatio)
        }
        let halo = MacColorContrast.ensureMinContrast(
            cardSurface, ring, minRatio: haloTargetRatio)
        let pair = Pair(ring: ring, halo: halo,
                        usedExtremeFallback: false)
        if verifies(pair, surfaces: surfaces) { return pair }
        // Extreme pair: ring is whichever of black/white
        // contrasts more with card (>= 4.58:1 always),
        // halo the other (21:1 against ring; two-colour
        // max >= 4.58:1 on every surface).
        let ringExtreme =
            MacColorContrast.contrastRatio(.black, cardSurface)
            >= MacColorContrast.contrastRatio(.white, cardSurface)
            ? MacRGB.black : MacRGB.white
        return Pair(ring: ringExtreme,
                    halo: ringExtreme == .black ? .white : .black,
                    usedExtremeFallback: true)
    }

    /// The contract Android's test pins per palette:
    /// ring vs card, halo vs ring, and two-colour max
    /// vs every surface, all >= 3:1 (0.01 tolerance,
    /// matching the Android assertion).
    static func verifies(_ pair: Pair, surfaces: [MacRGB]) -> Bool {
        guard let card = surfaces.first else { return false }
        let tol = minRatio - 0.01
        if MacColorContrast.contrastRatio(pair.ring, card) < tol {
            return false
        }
        if MacColorContrast.contrastRatio(pair.halo, pair.ring) < tol {
            return false
        }
        return surfaces.allSatisfy { surface in
            max(MacColorContrast.contrastRatio(pair.ring, surface),
                MacColorContrast.contrastRatio(pair.halo, surface)) >= tol
        }
    }

    /// Generalises MacColorContrast.ensureMinContrast-
    /// AgainstBoth to N surfaces (Android's
    /// ensureMinContrastAgainstAll; mac had only Both).
    static func ensureMinContrastAgainstAll(
        _ fg: MacRGB, _ surfaces: [MacRGB],
        minRatio: Double = MacColorContrast.wcagAAText
    ) -> MacRGB {
        if surfaces.allSatisfy({
            MacColorContrast.contrastRatio(fg, $0) >= minRatio
        }) { return fg }
        let avgLum = surfaces.reduce(0.0) {
            $0 + MacColorContrast.relativeLuminance($1)
        } / Double(max(surfaces.count, 1))
        let order: [MacRGB] = avgLum < 0.35
            ? [.white, .black] : [.black, .white]
        for target in order {
            if let found = searchTowardAll(fg, target, surfaces, minRatio) {
                return found
            }
        }
        return [.white, .black].max {
            (a: MacRGB, b: MacRGB) in
            let minA = surfaces.map {
                MacColorContrast.contrastRatio(a, $0)
            }.min() ?? 0
            let minB = surfaces.map {
                MacColorContrast.contrastRatio(b, $0)
            }.min() ?? 0
            return minA < minB
        } ?? .black
    }

    private static func searchTowardAll(
        _ fg: MacRGB, _ target: MacRGB,
        _ surfaces: [MacRGB], _ minRatio: Double
    ) -> MacRGB? {
        if surfaces.contains(where: {
            MacColorContrast.contrastRatio(target, $0) < minRatio
        }) { return nil }
        var lo = 0.0
        var hi = 1.0
        for _ in 0..<16 {
            let mid = (lo + hi) * 0.5
            let c = MacColorContrast.blend(fg, target, mid)
            if surfaces.allSatisfy({
                MacColorContrast.contrastRatio(c, $0) >= minRatio
            }) { hi = mid } else { lo = mid }
        }
        return MacColorContrast.blend(fg, target, hi)
    }

    // MARK: - macOS presentation policy

    enum FocusOrigin: Equatable {
        case keyboard, mouse, programmatic, voiceOver
    }

    /// Ring visibility in macOS parameters: keyboard
    /// (and programmatic panel landings, cycle 497) in
    /// the key window show the ring; mouse clicks rely
    /// on the native control appearance; a non-key
    /// window never paints a ring. VoiceOver cursor is
    /// the system-drawn rectangle, not this ring.
    static func shouldShowRing(isFocused: Bool,
                               origin: FocusOrigin,
                               windowIsKey: Bool,
                               enabled: Bool) -> Bool {
        guard isFocused, windowIsKey, enabled else { return false }
        switch origin {
        case .keyboard, .programmatic: return true
        case .mouse, .voiceOver: return false
        }
    }

    /// Increase Contrast (System Settings > Accessibility
    /// > Display) widens the ring; halo scales with it.
    static func ringWidth(increaseContrast: Bool) -> Double {
        increaseContrast ? 3.0 : ringWidthPt
    }

    static func haloStrokeWidth(increaseContrast: Bool) -> Double {
        ringWidth(increaseContrast: increaseContrast)
            + haloWidthPt * 2
    }

    /// Thumb shapes across Android's NavChrome branches;
    /// mac themed sliders reuse the same shape catalog
    /// so the ring follows the thumb, never a bounding
    /// box. Native (unthemed) sliders keep AppKit's ring.
    enum ThumbShape: Equatable {
        case circle, pill, rectangle, chamfered,
             roundedRectangle, rotatedSquare, native
        var needsCustomRing: Bool { self != .native }
    }

    /// Surface catalog from the PR's call sites,
    /// translated: canvases and headers that must carry
    /// the shared ring instead of bare focusability.
    enum SurfaceKind: Equatable {
        case sliderThumb, interactiveCanvas, panelHeader,
             nativeControl
        var needsSharedRing: Bool { self != .nativeControl }
        var isHeading: Bool { self == .panelHeader }
    }

    struct HeaderSpec: Equatable {
        var title: String
        /// @FocusState target identifier for the panel
        /// landing (Android FocusRequester equivalent).
        var focusTargetId: String
        var isHeading: Bool { true }
        var needsSharedRing: Bool { true }
    }

    static func headerSpec(title: String,
                           panelId: String) -> HeaderSpec {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        return HeaderSpec(
            title: trimmed.isEmpty ? "Panel" : trimmed,
            focusTargetId: "header-\(panelId)")
    }
}
