// Pinned vectors for MacDockedViewport569 (mirror cycle 569).
// Not executed here (no Xcode); python replica mirrors these.

import Foundation

public enum MacDockedViewport569TestVectors {
    public static func pinnedVectors569() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacDockedViewport569

        // Classification: QuickPrefs + Camera promoted (PR #531),
        // non-visual tools stay modal.
        check("classify-docked",
              MacDockTool569.quickPrefs.isDockedLivePreview
              && MacDockTool569.cameraControls.isDockedLivePreview
              && MacDockTool569.phototools.isDockedLivePreview
              && MacDockTool569.eepEditor.isDockedLivePreview
              && MacDockTool569.poser.isDockedLivePreview
              && MacDockTool569.bodyShape.isDockedLivePreview
              && MacDockTool569.buildStudio.isDockedLivePreview)
        check("classify-modal",
              MacDockTool569.toolsMenu.isModalSheet
              && MacDockTool569.ao.isModalSheet
              && MacDockTool569.voiceMixer.isModalSheet
              && MacDockTool569.rlvaAudit.isModalSheet
              && MacDockTool569.lovenseControl.isModalSheet
              && MacDockTool569.places.isModalSheet)

        // Heights at 800pt window: 36% / 56% like origin.
        check("heights-800",
              P.height(for: .peek, windowHeight: 800) == 44
              && P.height(for: .compact, windowHeight: 800) == 288
              && P.height(for: .expanded, windowHeight: 800) == 448)
        // Defect 1: floors never cover the viewport strip.
        check("heights-short-window",
              P.height(for: .expanded, windowHeight: 300) == 140
              && P.height(for: .compact, windowHeight: 300) == 140
              && P.height(for: .peek, windowHeight: 300) == 44
              && P.height(for: .expanded, windowHeight: 200) == 44)
        // Defect 2: unknown/non-finite -> peek, never 420 guess.
        check("heights-unknown",
              P.height(for: .expanded, windowHeight: 0) == 44
              && P.height(for: .compact, windowHeight: -10) == 44
              && P.height(for: .expanded, windowHeight: .nan) == 44
              && P.height(for: .expanded, windowHeight: .infinity) == 44)
        check("popover-cap",
              P.actionPopoverMaxHeight(windowHeight: 800) == 448
              && P.actionPopoverMaxHeight(windowHeight: 300) == 140
              && P.actionPopoverMaxHeight(windowHeight: 0) == 44)

        // Stationary snap to nearest detent.
        check("snap-stationary",
              P.resolveSnap(currentHeight: 100, velocityPtPerSec: 0,
                            windowHeight: 800) == .peek
              && P.resolveSnap(currentHeight: 300, velocityPtPerSec: 0,
                               windowHeight: 800) == .compact
              && P.resolveSnap(currentHeight: 420, velocityPtPerSec: 0,
                               windowHeight: 800) == .expanded)
        // Flings (pt/sec, defect 3): up expands one step,
        // down collapses one step.
        check("snap-fling",
              P.resolveSnap(currentHeight: 60, velocityPtPerSec: -900,
                            windowHeight: 800) == .compact
              && P.resolveSnap(currentHeight: 300, velocityPtPerSec: -900,
                               windowHeight: 800) == .expanded
              && P.resolveSnap(currentHeight: 420, velocityPtPerSec: 900,
                               windowHeight: 800) == .compact
              && P.resolveSnap(currentHeight: 280, velocityPtPerSec: 900,
                               windowHeight: 800) == .peek)
        check("snap-nonfinite-nil",
              P.resolveSnap(currentHeight: .nan, velocityPtPerSec: 0,
                            windowHeight: 800) == nil
              && P.resolveSnap(currentHeight: 300, velocityPtPerSec: .nan,
                               windowHeight: 800) == nil
              && P.resolveSnap(currentHeight: 300, velocityPtPerSec: 0,
                               windowHeight: 0) == nil)

        // Defect 4: cycle visits every detent.
        check("cycle",
              P.nextCycle(.peek) == .compact
              && P.nextCycle(.compact) == .expanded
              && P.nextCycle(.expanded) == .peek)
        check("step-clamped",
              P.stepped(.peek, by: -1) == .peek
              && P.stepped(.peek, by: 1) == .compact
              && P.stepped(.expanded, by: 1) == .expanded
              && P.stepped(.expanded, by: -2) == .peek)

        // Defect 5: per-tool peek restore, no inheritance.
        var s = MacDockWindowState569()
        s.open(.quickPrefs)
        check("open-default-compact", s.detent == .compact)
        s.setDetent(.expanded)
        s.togglePeek()
        check("toggle-to-peek", s.detent == .peek
              && !s.detent.chevronPointsDown)
        s.togglePeek()
        check("toggle-restores-own", s.detent == .expanded)
        s.open(.cameraControls)
        check("switch-no-inherit", s.detent == .compact)
        s.togglePeek(); s.togglePeek()
        check("camera-restores-compact", s.detent == .compact)
        s.open(.quickPrefs)
        check("quickprefs-remembers-expanded", s.detent == .expanded)

        // Escape: peek first, then close; modal untouched.
        check("escape-peek-first", s.escape() && s.detent == .peek
              && s.tool == .quickPrefs)
        check("escape-then-close", s.escape() && s.tool == nil)
        s.open(.ao)
        check("escape-modal-noop", !s.escape() && s.tool == .ao)

        // Persistence round-trip; unknown detent -> nil.
        var t = MacDockWindowState569()
        t.open(.phototools); t.setDetent(.expanded); t.togglePeek()
        let restored = MacDockWindowState569.restore(
            from: t.persistedValue(windowID: "w1"))
        check("persist-roundtrip", restored == t)
        check("persist-unknown-nil",
              MacDockWindowState569.restore(from: ["detent": "huge"]) == nil)

        // macOS parameters: menu shortcuts, no dimming, labels.
        check("mac-params",
              P.menuShortcut(for: .peek) == "Command-Option-1"
              && P.menuShortcut(for: .expanded) == "Command-Option-3"
              && !P.dockDimsViewport
              && P.reduceMotionDisablesSnapAnimation
              && P.dividerHitHeight == 12)
        check("a11y-labels",
              MacDockDetent569.peek.accessibilityValue == "Peek header"
              && P.dividerAccessibilityLabel(tool: .cameraControls)
                 == "Resize docked cameraControls panel")
        return failures
    }
}
