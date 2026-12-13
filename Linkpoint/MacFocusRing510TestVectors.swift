import Foundation

// Mirror cycle 510 (macOS): Android PR #368 focus-ring
// tokens + shared focus modifiers. Vectors pin the pair
// resolver contract, the extreme-pair fallback for the
// palette-bound guarantee defect, ring geometry, and
// the macOS key-window/keyboard presentation policy.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacFocusRing510TestVectors {
    static func pinnedVectors510() -> [String: Bool] {
        typealias P = MacFocusRing510
        var out: [String: Bool] = [:]

        // Constants match Android PR #368 exactly.
        out["constants"] = P.ringWidthPt == 2.0
            && P.haloWidthPt == 1.0
            && P.minRatio == 3.0
            && P.anchorRatio == 4.5
            && P.haloTargetRatio == 9.0
        out["geometry"] = P.haloStrokeWidthPt == 4.0
            && P.overflowAllowancePt == 2.0

        let dark = MacRGB(red: 0.10, green: 0.10, blue: 0.12)
        let darkPanel = MacRGB(red: 0.15, green: 0.15, blue: 0.18)
        let darkHeader = MacRGB(red: 0.05, green: 0.05, blue: 0.08)
        let blue = MacRGB(red: 0.20, green: 0.50, blue: 1.0)

        // Dark surfaces: preferred already passes, kept.
        let darkPair = P.resolvePair(
            preferred: blue, cardSurface: dark,
            panelSurface: darkPanel, headerBackground: darkHeader)
        out["darkKeepsPreferred"] = darkPair.ring == blue
            && !darkPair.usedExtremeFallback
        out["darkVerifies"] = P.verifies(
            darkPair, surfaces: [dark, darkPanel, darkHeader])

        // Light surfaces: preferred passes on all three.
        let lightPair = P.resolvePair(
            preferred: MacRGB(red: 0, green: 0.4, blue: 0.9),
            cardSurface: .white,
            panelSurface: MacRGB(red: 0.95, green: 0.95, blue: 0.97),
            headerBackground: MacRGB(red: 0.9, green: 0.9, blue: 0.92))
        out["lightVerifies"] = P.verifies(
            lightPair,
            surfaces: [.white,
                       MacRGB(red: 0.95, green: 0.95, blue: 0.97),
                       MacRGB(red: 0.9, green: 0.9, blue: 0.92)])
            && !lightPair.usedExtremeFallback

        // LCARS-like: header is the accent itself; the
        // all-surfaces arm cannot hold, anchor on card.
        let lcarsOrange = MacRGB(red: 1, green: 0.6, blue: 0)
        let lcarsPair = P.resolvePair(
            preferred: lcarsOrange,
            cardSurface: MacRGB(red: 0.05, green: 0.05, blue: 0.10),
            panelSurface: MacRGB(red: 0.10, green: 0.10, blue: 0.15),
            headerBackground: lcarsOrange)
        out["lcarsAnchors"] = lcarsPair.ring == lcarsOrange
            && P.verifies(lcarsPair, surfaces: [
                MacRGB(red: 0.05, green: 0.05, blue: 0.10),
                MacRGB(red: 0.10, green: 0.10, blue: 0.15),
                lcarsOrange])

        // Mid-grey everything: ring pushed to 3:1, halo
        // to 9:1 against ring, pair still verifies.
        let grey = MacRGB(red: 0.5, green: 0.5, blue: 0.5)
        let greyPair = P.resolvePair(
            preferred: grey, cardSurface: grey,
            panelSurface: grey, headerBackground: grey)
        out["greyVerifies"] = P.verifies(
            greyPair, surfaces: [grey, grey, grey])

        // Defect (1) witness: surfaces where the exact
        // Android algorithm's pair fails two-colour 3:1
        // (python sweep, worst class) — fallback engages
        // and the extreme pair verifies everywhere.
        let hardCard = MacRGB(red: 0.871, green: 0.982, blue: 0.820)
        let hardPanel = MacRGB(red: 0.455, green: 0.710, blue: 0.936)
        let hardHeader = MacRGB(red: 0.224, green: 0.052, blue: 0.037)
        let hardPair = P.resolvePair(
            preferred: MacRGB(red: 0.955, green: 0.462, blue: 0.957),
            cardSurface: hardCard, panelSurface: hardPanel,
            headerBackground: hardHeader)
        out["hardSurfacesVerify"] = P.verifies(
            hardPair, surfaces: [hardCard, hardPanel, hardHeader])
        out["hardUsesFallback"] = hardPair.usedExtremeFallback
            && (hardPair.ring == .black || hardPair.ring == .white)
            && hardPair.halo != hardPair.ring

        // Extreme pair invariant: black/white two-colour
        // max is >= 4.58:1 on any surface (sqrt(21)).
        out["extremeInvariant"] = [grey, hardPanel, blue].allSatisfy {
            max(MacColorContrast.contrastRatio(.black, $0),
                MacColorContrast.contrastRatio(.white, $0)) >= 4.58
        }

        // ensureAgainstAll: already-passing kept verbatim;
        // failing colour adjusted to pass all surfaces.
        out["ensureAllKeeps"] = P.ensureMinContrastAgainstAll(
            blue, [dark, darkPanel, darkHeader], minRatio: 3.0) == blue
        let adjusted = P.ensureMinContrastAgainstAll(
            grey, [dark, .white], minRatio: 3.0)
        out["ensureAllAdjusts"] =
            MacColorContrast.contrastRatio(adjusted, dark) >= 2.99
            && MacColorContrast.contrastRatio(adjusted, .white) >= 2.99

        // macOS presentation: keyboard/programmatic in
        // key window only; mouse, VoiceOver, non-key,
        // disabled, unfocused never paint this ring.
        out["showKeyboardKey"] = P.shouldShowRing(
            isFocused: true, origin: .keyboard,
            windowIsKey: true, enabled: true)
        out["showProgrammaticKey"] = P.shouldShowRing(
            isFocused: true, origin: .programmatic,
            windowIsKey: true, enabled: true)
        out["hideMouse"] = !P.shouldShowRing(
            isFocused: true, origin: .mouse,
            windowIsKey: true, enabled: true)
        out["hideVoiceOver"] = !P.shouldShowRing(
            isFocused: true, origin: .voiceOver,
            windowIsKey: true, enabled: true)
        out["hideNonKeyWindow"] = !P.shouldShowRing(
            isFocused: true, origin: .keyboard,
            windowIsKey: false, enabled: true)
        out["hideDisabled"] = !P.shouldShowRing(
            isFocused: true, origin: .keyboard,
            windowIsKey: true, enabled: false)
        out["hideUnfocused"] = !P.shouldShowRing(
            isFocused: false, origin: .keyboard,
            windowIsKey: true, enabled: true)

        // Increase Contrast widens ring + halo stroke.
        out["increaseContrast"] =
            P.ringWidth(increaseContrast: false) == 2.0
            && P.ringWidth(increaseContrast: true) == 3.0
            && P.haloStrokeWidth(increaseContrast: true) == 5.0

        // Catalogs: native control/slider keep AppKit
        // ring; themed thumbs, canvases, headers share.
        out["thumbCatalog"] = P.ThumbShape.circle.needsCustomRing
            && P.ThumbShape.rotatedSquare.needsCustomRing
            && !P.ThumbShape.native.needsCustomRing
        out["surfaceCatalog"] = P.SurfaceKind.sliderThumb.needsSharedRing
            && P.SurfaceKind.interactiveCanvas.needsSharedRing
            && P.SurfaceKind.panelHeader.needsSharedRing
            && P.SurfaceKind.panelHeader.isHeading
            && !P.SurfaceKind.nativeControl.needsSharedRing
            && !P.SurfaceKind.interactiveCanvas.isHeading

        // Header spec: title trimmed, blank falls back,
        // focus target id stable per panel.
        let header = P.headerSpec(title: "  Mini-Map ", panelId: "minimap")
        out["headerSpec"] = header.title == "Mini-Map"
            && header.focusTargetId == "header-minimap"
            && header.isHeading && header.needsSharedRing
        out["headerBlankTitle"] =
            P.headerSpec(title: " ", panelId: "mcp").title == "Panel"

        return out
    }
}
