// Golden checks for mirror cycle 583 (Android HUD
// overlay layout settings, commit 764e98e0). Pure data
// + self-check; mirrored by the python replica run at
// landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacHudOverlayLayout583TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        func near(_ a: Float, _ b: Float) -> Bool {
            abs(a - b) < 0.0001
        }
        typealias Layout = MacHudOverlayLayout583

        // Normalization clamps and resets non-finite.
        let raw = Layout(globalScale: 9.9,
                         horizontalPadding: -0.5,
                         topPadding: .nan,
                         bottomPadding: 0.99).normalized
        check(near(raw.globalScale, 1.75), "clamp-scale")
        check(near(raw.horizontalPadding, 0), "clamp-h")
        check(near(raw.topPadding, 0), "nan-top")
        check(near(raw.bottomPadding, 0.30), "clamp-bottom")
        check(near(Layout(globalScale: .infinity)
            .normalized.globalScale, 1), "inf-scale")

        // Presets apply, match, and go custom.
        check(Layout.standard.matchingPreset == .none,
              "preset-none")
        check(Layout.standard.isDefault, "default")
        let comfy = Layout.standard.withPreset(.comfortable)
        check(comfy.matchingPreset == .comfortable,
              "preset-comfortable")
        check(!comfy.isDefault, "comfy-not-default")
        check(comfy.extraHorizontalInsetPoints > 0
              && comfy.extraTopInsetPoints > 0
              && comfy.extraBottomInsetPoints > 0,
              "comfy-insets")
        var custom = comfy
        custom.topPadding = 0.26
        check(custom.matchingPreset == nil, "custom-nil")
        check(MacHudPaddingPreset583.fromKey("SAFE_INSET")
              == .safeInset, "preset-key-case")
        check(MacHudPaddingPreset583.fromKey("nope") == nil,
              "preset-key-unknown")
        // Negative padding is not "default" by accident:
        // normalized to 0 it IS default, scale still gates.
        check(Layout(globalScale: 1.2,
                     horizontalPadding: -1).isDefault == false,
              "default-scale-gates")

        // Effective scale and revision no-op rule.
        var state = MacHudLayoutState583()
        let next = Layout(globalScale: 0.75,
                          horizontalPadding: 0.08,
                          topPadding: 0.12,
                          bottomPadding: 0.16)
        check(state.setGlobalLayout(next), "state-change")
        check(state.revision == 1, "state-revision")
        check(!state.setGlobalLayout(next), "state-noop")
        check(state.revision == 1, "state-noop-revision")
        check(near(state.layout.effectiveScale(perHudScale: 1.2),
                   0.90), "effective-1")
        check(near(state.layout.effectiveScale(perHudScale: 1),
                   0.75), "effective-2")

        // Slider snapping.
        check(near(Layout.snappedScale(0.73), 0.75),
              "snap-scale")
        check(near(Layout.snappedPadding(0.085), 0.08),
              "snap-padding")
        check(near(Layout.snappedScale(.nan), 1), "snap-nan")

        // Zero padding = legacy anchor exactly.
        let legacy = Layout.anchorViewPosition(
            anchorY: 0.5, anchorZ: 0.5, aspect: 1.6)
        check(near(legacy.x, -0.8) && near(legacy.y, 0.5),
              "legacy-anchor")

        // Padding pulls edges inward, centre recentres,
        // opposing edge untouched (Android test values).
        let tl = Layout.anchorViewPosition(
            anchorY: 0.5, anchorZ: 0.5, aspect: 2,
            paddingH: 0.10, paddingTop: 0.15)
        check(near(tl.y, 0.20), "tl-y")
        check(tl.x > -1 && tl.x < 0, "tl-x-inward")
        let br = Layout.anchorViewPosition(
            anchorY: -0.5, anchorZ: -0.5, aspect: 2,
            paddingH: 0.10, paddingTop: 0.15)
        check(near(br.y, -0.50), "br-y-untouched")
        check(br.x < 1 && br.x > 0, "br-x-inward")
        let centre = Layout.anchorViewPosition(
            anchorY: 0, anchorZ: 0, aspect: 2,
            paddingH: 0.10, paddingTop: 0.15)
        check(near(centre.x, 0) && near(centre.y, -0.15),
              "centre-shift")

        // Overshoot guard: maximum padding stops AT the
        // centre, never crosses it (Android defect).
        let maxed = Layout.anchorViewPosition(
            anchorY: 0.5, anchorZ: 0.5, aspect: 1,
            paddingH: 0.35, paddingTop: 0.35)
        check(near(maxed.x, 0) && near(maxed.y, 0),
              "no-overshoot")

        // Per-window inset clamp keeps 480x320 usable.
        let safe = Layout.standard.withPreset(.safeInset)
        let big = safe.windowInsets(contentWidth: 1600,
                                    contentHeight: 1000)
        check(big.horizontal > 0 && big.top > 0
              && big.bottom > 0, "window-big")
        let small = safe.windowInsets(contentWidth: 500,
                                      contentHeight: 340)
        check(small.horizontal <= 10, "window-small-h")
        check(small.top + small.bottom <= 20.001,
              "window-small-v")

        return failed
    }
}
