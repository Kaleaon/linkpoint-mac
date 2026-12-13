import Foundation

// Mirror cycle 534 (macOS): pinned vectors for
// MacWorldToolHost534 (Android PR #370 world-tool
// host split). UNVERIFIED-ON-APPLE (no Xcode);
// first Xcode run executes pinnedVectors534().

enum MacWorldToolHost534TestVectors {

    static func pinnedVectors534() -> [String: Bool] {
        typealias M = MacWorldToolHost534
        var out: [String: Bool] = [:]

        // Classification: 5 docked live editors,
        // 6 modal utility drawers, none -> none,
        // every tool accounted for.
        let docked: [M.Tool] = [
            .bodyShape, .phototools, .eepEditor,
            .poser, .buildStudio,
        ]
        let modal: [M.Tool] = [
            .toolsMenu, .quickPrefs, .ao,
            .voiceMixer, .rlvaAudit, .lovenseControl,
        ]
        out["dockedClassification"] = docked.allSatisfy {
            $0.presentationMode == .dockedInspector
                && $0.isLiveVisualEditor
        }
        out["modalClassification"] = modal.allSatisfy {
            $0.presentationMode == .modalSheet
                && !$0.isLiveVisualEditor
        }
        out["noneClassification"] =
            M.Tool.none.presentationMode == .none
            && M.Tool.allCases.count
                == 1 + docked.count + modal.count

        // Exactly one host visible; switching replaces.
        var s = M.HostState()
        out["idleNoHost"] = !s.dockedActive
            && !s.modalActive
            && s.visibleMode == .none
            && s.suppression == nil
        s.select(.poser)
        out["dockedVisible"] = s.dockedActive
            && !s.modalActive
        s.select(.quickPrefs)
        out["switchReplacesHost"] = s.modalActive
            && !s.dockedActive
        s.toggle(.quickPrefs)
        out["toggleCloses"] = s.activeTool == .none
            && !s.modalActive
        s.toggle(.bodyShape)
        out["toggleOpens"] = s.dockedActive
        s.close()
        out["closeClears"] = s.activeTool == .none

        // Suppression is explicit and restores.
        s.select(.phototools)
        s.zenMode = true
        out["zenSuppresses"] = !s.dockedActive
            && s.suppression == .zenMode
            && s.activeTool == .phototools
        s.zenMode = false
        s.pickPresented = true
        out["pickSuppresses"] = !s.dockedActive
            && s.suppression == .objectPick
        s.pickPresented = false
        s.snapshotPreviewPresented = true
        out["snapshotSuppresses"] = !s.dockedActive
            && s.suppression == .snapshotPreview
        s.snapshotPreviewPresented = false
        out["unsuppressRestores"] = s.dockedActive
            && s.suppression == nil

        // Collapse only while docked and visible.
        s.toggleCollapsed()
        out["collapseToggles"] = s.collapsed
        s.select(.ao)
        s.toggleCollapsed()
        out["collapseIgnoredWhenModal"] = s.collapsed
        s.close()
        out["closeResetsCollapse"] = !s.collapsed

        // Interaction: docked is non-modal with a
        // functional resize edge (defect (b) fixed);
        // modal blocks the viewport.
        let d = M.interactionPlan(for: .dockedInspector)
        out["dockedInteraction"] = !d.hasScrim
            && d.viewportInteractive
            && d.orbitWhileEditing
            && d.escapeCloses && d.viewMenuToggle
            && d.functionalResizeEdge
        let m = M.interactionPlan(for: .modalSheet)
        out["modalInteraction"] = m.hasScrim
            && !m.viewportInteractive
            && !m.orbitWhileEditing
            && m.escapeCloses && m.viewMenuToggle
            && !m.functionalResizeEdge

        // Single chrome when embedded; full chrome
        // standalone; close label default + override.
        let e = M.chromePlan(
            title: "Poser", embeddedInHost: true)
        out["embeddedSingleChrome"] = !e.outerSurface
            && !e.border && !e.shadow && !e.outerPadding
            && e.headerAndDivider && e.paneTitle
            && e.headerFocusable && e.scrollableBody
            && e.closeLabel == "Close Poser"
            && e.collapseToggleTargetPt == 28
        let f = M.chromePlan(
            title: "Tools", embeddedInHost: false,
            closeLabelOverride: "Close world tools")
        out["standaloneChrome"] = f.outerSurface
            && f.border && f.shadow && f.outerPadding
            && f.closeLabel == "Close world tools"

        // No fixed height caps anywhere.
        out["noFixedCaps"] =
            M.formerlyCappedDrawers.count == 6
            && M.Tool.allCases.allSatisfy {
                M.fixedHeightCapPt(for: $0) == nil
            }

        // Sizing: fractions, floor, viewport clamp
        // (defect (a) fixed), unknown fallback.
        out["dockedHeightFraction"] =
            M.dockedMaxHeightPt(viewportHeightPt: 1000)
                == 560
        out["systemHeightFraction"] =
            M.systemSheetMaxHeightPt(
                viewportHeightPt: 1000) == 650
        out["heightFloor"] =
            M.dockedMaxHeightPt(viewportHeightPt: 500)
                == 280
            && M.dockedMaxHeightPt(
                viewportHeightPt: 400) == 240
        out["heightNeverExceedsViewport"] =
            M.dockedMaxHeightPt(viewportHeightPt: 200)
                == 200
            && M.systemSheetMaxHeightPt(
                viewportHeightPt: 180) == 180
        out["unknownViewportFallback"] =
            M.dockedMaxHeightPt(viewportHeightPt: 0)
                == 480
            && M.systemSheetMaxHeightPt(
                viewportHeightPt: -10) == 480
            && M.dockedMaxHeightPt(
                viewportHeightPt: .nan) == 480
        out["collapsedHeight"] =
            M.dockedMaxHeightPt(
                viewportHeightPt: 1000,
                collapsed: true) == 44
            && M.dockedMaxHeightPt(
                viewportHeightPt: 30,
                collapsed: true) == 30
        out["dockedWidth"] =
            M.dockedWidthPt(viewportWidthPt: 1200)
                == 560
            && M.dockedWidthPt(viewportWidthPt: 500)
                == 476
            && M.dockedWidthPt(viewportWidthPt: 0)
                == 560

        // Insets: macOS safe area / toolbar / keyboard,
        // never Android nav-bar or IME padding.
        let i = M.insetPlan(for: .dockedInspector)
        out["macInsets"] = i.respectsWindowSafeArea
            && i.avoidsToolbar
            && i.avoidsKeyboardOverlap
            && !i.navigationBarPadding && !i.imePadding
        let n = M.insetPlan(for: .none)
        out["noHostNoInsets"] =
            !n.respectsWindowSafeArea && !n.avoidsToolbar

        return out
    }
}
