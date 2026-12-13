import Foundation

// Mirror cycle 534 (macOS): world-tool host split
// (Android PR #370, merge f342236a: "Split world tools
// into dockable viewport and flat modal sheet hosts").
//
// Android spec derived from the PR diff itself:
//  * ActiveWorldTool gains a presentation mode. Live 3D
//    visual editors (BODY_SHAPE, PHOTOTOOLS, EEP_EDITOR,
//    POSER, BUILD_STUDIO) route to a non-modal
//    bottom-docked viewport host (no scrim, single drag
//    pill, max height 56% of viewport, at least 240dp,
//    width cap 560dp, navigation-bar + IME padding) so
//    upper-viewport gestures still reach the renderer.
//  * Utility/menu drawers (TOOLS_MENU, QUICK_PREFS, AO,
//    VOICE_MIXER, RLVA_AUDIT, LOVENSE_CONTROL) route to
//    a flat ModalBottomSheet host.
//  * ThemedToolPanel gains embeddedInSheet: hosted
//    panels omit the outer Surface, border, shadow and
//    outer padding (single chrome layer) while keeping
//    pane title, header/divider, header focus and the
//    scrollable body; close label defaults to
//    "Close <title>" and is overridable.
//  * Six formerly height-capped drawers (QuickPrefs
//    440, WorldAo 430, Phototools 440, Poser 460,
//    BuildStudio 420, EepEditor 420) enable
//    scrollableBody and drop the fixed caps; several
//    gain a 48dp collapse/expand header toggle.
//  * SystemDialog sheet height becomes viewport-
//    relative: 65% of window height, at least 240dp,
//    480dp fallback when the window size is unknown.
//  * Both hosts are suppressed by zen mode, an active
//    object pick, or the snapshot preview.
//
// macOS translation (own parameters, never an iOS or
// Android copy): mouse + keyboard, multi-window,
// menu bar, macOS sandbox. The docked host is a
// non-modal inspector docked to the world window: no
// scrim, the viewport stays fully interactive for
// orbit/pick while editing, resizing is by a real
// drag edge (not a decorative pill), tools are also
// reachable from the View menu, and Esc closes the
// active tool. The modal host is a window-attached
// sheet. There is no IME/navigation-bar inset on
// macOS; instead both hosts respect the window safe
// area / toolbar and avoid keyboard overlap for text
// fields. Collapse toggles use a 28pt pointer target
// (macOS pointer, not a 48dp touch target) and remain
// keyboard-focusable.
//
// Defects in the Android slice NOT copied:
//  (a) coerceAtLeast(240.dp) can exceed a short
//      viewport, so the docked/system sheet can be
//      taller than the window. Here every height is
//      clamped to the viewport height itself.
//  (b) The docked drag pill is decorative: it neither
//      resizes nor collapses. Here the resize edge
//      and the collapse toggle are functional plans.
//  (c) Suppression (zen/pick/snapshot) silently hides
//      a still-active tool with no recorded reason.
//      Here suppression is explicit state, so the host
//      can explain itself and restores deterministically.
//  (d) The bundled SharedMediaSheet rewrite
//      (+489/-512, mostly restructuring) and the
//      SnapshotPreviewFlowTest tweak are not part of
//      the host-split semantics and are not mirrored.
//
// UNVERIFIED-ON-APPLE: no Xcode on this VM. Live
// SwiftUI wiring (inspector dock, sheet presentation,
// View-menu commands) is catch-up; this file is the
// pinned policy the wiring must follow. Shared-core
// candidate for linkpoint-base once U-67 lands: the
// tool -> presentation-mode classification.

enum MacWorldToolHost534 {

    enum PresentationMode: Equatable {
        case none
        case dockedInspector
        case modalSheet
    }

    enum Tool: String, CaseIterable, Equatable {
        case none
        case toolsMenu
        case quickPrefs
        case ao
        case phototools
        case eepEditor
        case poser
        case bodyShape
        case voiceMixer
        case rlvaAudit
        case lovenseControl
        case buildStudio

        var presentationMode: PresentationMode {
            switch self {
            case .none:
                return .none
            case .phototools, .eepEditor, .poser,
                 .bodyShape, .buildStudio:
                // Live visual editors: the 3D viewport
                // must stay visible and interactive.
                return .dockedInspector
            case .toolsMenu, .quickPrefs, .ao,
                 .voiceMixer, .rlvaAudit,
                 .lovenseControl:
                return .modalSheet
            }
        }

        var isLiveVisualEditor: Bool {
            presentationMode == .dockedInspector
        }
    }

    // MARK: - Host state

    enum Suppression: Equatable {
        case zenMode
        case objectPick
        case snapshotPreview
    }

    struct HostState: Equatable {
        var activeTool: Tool = .none
        var zenMode = false
        var pickPresented = false
        var snapshotPreviewPresented = false
        var collapsed = false

        /// Why the active tool's host is hidden, if it
        /// is. Android hides silently; macOS records
        /// the reason (defect (c) not copied).
        var suppression: Suppression? {
            if activeTool == .none { return nil }
            if zenMode { return .zenMode }
            if pickPresented { return .objectPick }
            if snapshotPreviewPresented {
                return .snapshotPreview
            }
            return nil
        }

        var visibleMode: PresentationMode {
            guard suppression == nil else { return .none }
            return activeTool.presentationMode
        }

        var dockedActive: Bool {
            visibleMode == .dockedInspector
        }

        var modalActive: Bool {
            visibleMode == .modalSheet
        }

        /// Selecting a tool replaces any current tool:
        /// exactly one host is ever visible, so docked
        /// and modal can never stack.
        mutating func select(_ tool: Tool) {
            activeTool = tool
            if tool == .none { collapsed = false }
        }

        /// Toggling the active tool closes it (menu-bar
        /// and keyboard parity with the close button).
        mutating func toggle(_ tool: Tool) {
            select(activeTool == tool ? .none : tool)
        }

        mutating func close() {
            select(.none)
        }

        mutating func toggleCollapsed() {
            guard dockedActive else { return }
            collapsed.toggle()
        }
    }

    // MARK: - Interaction plan

    struct InteractionPlan: Equatable {
        var hasScrim: Bool
        var viewportInteractive: Bool
        var orbitWhileEditing: Bool
        var escapeCloses: Bool
        var viewMenuToggle: Bool
        var functionalResizeEdge: Bool
    }

    static func interactionPlan(
        for mode: PresentationMode
    ) -> InteractionPlan {
        switch mode {
        case .none:
            return InteractionPlan(
                hasScrim: false,
                viewportInteractive: true,
                orbitWhileEditing: false,
                escapeCloses: false,
                viewMenuToggle: false,
                functionalResizeEdge: false)
        case .dockedInspector:
            // Non-modal: no scrim, viewport keeps mouse
            // orbit/pick, real resize edge.
            return InteractionPlan(
                hasScrim: false,
                viewportInteractive: true,
                orbitWhileEditing: true,
                escapeCloses: true,
                viewMenuToggle: true,
                functionalResizeEdge: true)
        case .modalSheet:
            // Window-attached sheet: viewport blocked
            // until dismissed, Esc dismisses.
            return InteractionPlan(
                hasScrim: true,
                viewportInteractive: false,
                orbitWhileEditing: false,
                escapeCloses: true,
                viewMenuToggle: true,
                functionalResizeEdge: false)
        }
    }

    // MARK: - Single-chrome embedded panel

    struct ChromePlan: Equatable {
        var outerSurface: Bool
        var border: Bool
        var shadow: Bool
        var outerPadding: Bool
        var headerAndDivider: Bool
        var paneTitle: Bool
        var headerFocusable: Bool
        var scrollableBody: Bool
        var closeLabel: String
        var collapseToggleTargetPt: Double
    }

    /// embeddedInHost mirrors Android embeddedInSheet:
    /// the host owns the single chrome layer.
    static func chromePlan(
        title: String,
        embeddedInHost: Bool,
        closeLabelOverride: String? = nil
    ) -> ChromePlan {
        ChromePlan(
            outerSurface: !embeddedInHost,
            border: !embeddedInHost,
            shadow: !embeddedInHost,
            outerPadding: !embeddedInHost,
            headerAndDivider: true,
            paneTitle: true,
            headerFocusable: true,
            scrollableBody: true,
            closeLabel: closeLabelOverride
                ?? "Close \(title)",
            // macOS pointer target, keyboard-focusable;
            // not Android's 48dp touch toggle.
            collapseToggleTargetPt: 28)
    }

    /// Drawers whose fixed height caps Android removed
    /// in favour of a scrollable body. None of them
    /// may reintroduce a fixed cap on macOS.
    static let formerlyCappedDrawers: [Tool] = [
        .quickPrefs, .ao, .phototools, .poser,
        .buildStudio, .eepEditor,
    ]

    static func fixedHeightCapPt(
        for tool: Tool
    ) -> Double? {
        // Viewport-relative sizing only (see below).
        _ = tool
        return nil
    }

    // MARK: - Viewport-relative sizing

    static let dockedHeightFraction = 0.56
    static let systemSheetHeightFraction = 0.65
    static let minimumHostHeightPt = 240.0
    static let unknownViewportHeightPt = 480.0
    static let dockedWidthCapPt = 560.0
    static let collapsedHeaderHeightPt = 44.0

    /// Fraction of the viewport, at least the minimum,
    /// but never taller than the viewport itself
    /// (defect (a) not copied) and never negative.
    /// Unknown/invalid viewport heights fall back to
    /// the Android 480 fallback.
    static func hostMaxHeightPt(
        viewportHeightPt: Double,
        fraction: Double
    ) -> Double {
        guard viewportHeightPt.isFinite,
              viewportHeightPt > 0 else {
            return unknownViewportHeightPt
        }
        let scaled = viewportHeightPt * fraction
        let floored = max(scaled, minimumHostHeightPt)
        return min(floored, viewportHeightPt)
    }

    static func dockedMaxHeightPt(
        viewportHeightPt: Double,
        collapsed: Bool = false
    ) -> Double {
        if collapsed {
            guard viewportHeightPt.isFinite,
                  viewportHeightPt > 0 else {
                return collapsedHeaderHeightPt
            }
            return min(collapsedHeaderHeightPt,
                       viewportHeightPt)
        }
        return hostMaxHeightPt(
            viewportHeightPt: viewportHeightPt,
            fraction: dockedHeightFraction)
    }

    static func systemSheetMaxHeightPt(
        viewportHeightPt: Double
    ) -> Double {
        hostMaxHeightPt(
            viewportHeightPt: viewportHeightPt,
            fraction: systemSheetHeightFraction)
    }

    /// Docked width: capped at 560pt, but always
    /// leaves a margin inside narrow windows instead
    /// of overflowing them.
    static func dockedWidthPt(
        viewportWidthPt: Double
    ) -> Double {
        guard viewportWidthPt.isFinite,
              viewportWidthPt > 0 else {
            return dockedWidthCapPt
        }
        return max(0, min(dockedWidthCapPt,
                          viewportWidthPt - 24))
    }

    // MARK: - Insets (macOS parameters)

    struct InsetPlan: Equatable {
        var respectsWindowSafeArea: Bool
        var avoidsToolbar: Bool
        var avoidsKeyboardOverlap: Bool
        // Android's navigation-bar / IME padding has
        // no macOS counterpart and is never emitted.
        var navigationBarPadding: Bool
        var imePadding: Bool
    }

    static func insetPlan(
        for mode: PresentationMode
    ) -> InsetPlan {
        InsetPlan(
            respectsWindowSafeArea: mode != .none,
            avoidsToolbar: mode != .none,
            avoidsKeyboardOverlap: mode != .none,
            navigationBarPadding: false,
            imePadding: false)
    }
}
