import Foundation

// Mirror cycle 513 (macOS): Android PR #390 (merge
// 671b9b4e, head 27a88e77, base 2969e570, 21 files
// +770/-71) Picture-in-Picture for the 3D World
// viewport, TRANSLATED to macOS parameters. macOS has
// no activity PiP; the equivalent is a separate
// floating mini world window: NSWindow at .floating
// level, collectionBehavior canJoinAllSpaces +
// fullScreenAuxiliary, 16:9 aspect lock, chrome-free
// (movable by background), opened from the View menu
// (mouse + keyboard, multi-window: the main window
// stays open and closing the mini window never
// disconnects). Pure policy only: no AppKit import,
// no live window — wiring the NSWindow/SwiftUI scene
// and the menu command is a follow-up.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.
//
// Credited prior work: cycle 509 thermal headroom
// tiers (stricter caps compose, see renderPlan),
// cycle 512 background-notification foreground gate,
// MacWindowGeometry. This slice adds only the #390
// delta: opt-in eligibility, floating-window plan,
// AgentPause suppression while visible, 30 FPS /
// 0.65x render caps with HUD paused, mute + restore
// actions.
//
// Android defects recorded, NOT copied:
//  (1) PiP branch wins over thermal/battery in
//      AdaptiveVSyncController and the resolution
//      profile, so a thermal cap below 30 FPS /
//      0.65x is defeated while in PiP. Here the
//      strictest cap wins (min of all active caps).
//  (2) Eligibility loss while already in PiP
//      (disconnect, setting switched off) is never
//      handled: autoEnter params update but the PiP
//      window stays up on a dead session. Here it
//      plans an automatic restore.
//  (3) The mute RemoteAction is always present even
//      with no voice session / mic permission. Here
//      the mute action exists only when voice is
//      connected.
//  (4) Source-rect hint is the whole decor view
//      (chrome included), not the viewport, and the
//      16:9 ratio is fixed regardless of the actual
//      viewport. Here the mini size is fitted from
//      the proposed size at 16:9 within min/max.
//  (5) GLES path caps only the telemetry
//      maxRenderScalePercent (65), not the actual
//      render scale. The single renderPlan here is
//      the one source both Filament-Metal paths read.
//  (6) onDestroy clears PiP state, firing a
//      background/AgentPause transition on activity
//      recreation. Here teardown is distinct from
//      user exit and emits no transition.

enum MacPictureInPicture513 {

    // MARK: Constants (Android PictureInPicturePolicy
    // + WorldRenderOptimization PiP caps)

    static let aspectNumerator = 16
    static let aspectDenominator = 9
    static let targetFps = 30
    static let minRenderScale = 0.50
    static let maxRenderScale = 0.65
    /// Opt-in, default off (Prefs.picture_in_picture_enabled).
    static let settingDefaultEnabled = false
    static let settingKey = "picture_in_picture_enabled"

    // Mini-window geometry (points).
    static let minWidth = 320.0
    static let maxWidth = 960.0
    static var minHeight: Double {
        minWidth * Double(aspectDenominator)
            / Double(aspectNumerator)
    }
    static var maxHeight: Double {
        maxWidth * Double(aspectDenominator)
            / Double(aspectNumerator)
    }

    enum Connection: Equatable {
        case disconnected, connecting, connected
        case reconnecting
    }

    enum Tab: String, Equatable {
        case world, chat, people, map, more
    }

    // MARK: Eligibility (isEligible, translated)

    struct Eligibility: Equatable {
        var connection: Connection
        var activeTab: Tab
        var settingEnabled: Bool
        /// A world window exists to float (macOS:
        /// multi-window, not a device feature flag).
        var worldWindowOpen: Bool = true
        var alreadyFloating: Bool = false
    }

    /// Connected or reconnecting, on the World tab,
    /// opted in — Android's rule — plus a world
    /// window to float and not already floating.
    static func isEligible(_ e: Eligibility) -> Bool {
        guard e.settingEnabled, e.worldWindowOpen,
              !e.alreadyFloating else { return false }
        guard e.connection == .connected
                || e.connection == .reconnecting
        else { return false }
        return e.activeTab == .world
    }

    /// View-menu command enablement ("Float World
    /// Window", Option-Command-P): eligible to enter,
    /// or already floating (command then restores).
    static func menuCommandEnabled(_ e: Eligibility)
        -> Bool {
        e.alreadyFloating || isEligible(e)
    }

    // MARK: Floating-window plan

    struct WindowPlan: Equatable {
        var width: Double
        var height: Double
        var level: String          // NSWindow.Level
        var collectionBehavior: [String]
        var chromeFree: Bool
        var movableByBackground: Bool
        var aspectLocked: Bool
        var hidesOnDeactivate: Bool
    }

    /// Fit a proposed size to 16:9 within
    /// [320x180, 960x540]; non-finite / non-positive
    /// proposals fall back to the minimum size.
    /// Defect (4): fitted, not a fixed ratio stamped
    /// on an unrelated rect.
    static func fittedSize(proposedWidth: Double,
                           proposedHeight: Double)
        -> (width: Double, height: Double) {
        let ratio = Double(aspectNumerator)
            / Double(aspectDenominator)
        var w = proposedWidth
        if !w.isFinite || w <= 0 {
            w = proposedHeight.isFinite
                && proposedHeight > 0
                ? proposedHeight * ratio : minWidth
        }
        w = min(max(w, minWidth), maxWidth)
        return (w, w / ratio)
    }

    static func windowPlan(proposedWidth: Double,
                           proposedHeight: Double)
        -> WindowPlan {
        let size = fittedSize(
            proposedWidth: proposedWidth,
            proposedHeight: proposedHeight)
        return WindowPlan(
            width: size.width, height: size.height,
            level: "floating",
            collectionBehavior: [
                "canJoinAllSpaces",
                "fullScreenAuxiliary",
            ],
            chromeFree: true,
            movableByBackground: true,
            aspectLocked: true,
            // The point of PiP: stays visible while
            // another app is active.
            hidesOnDeactivate: false)
    }

    // MARK: Actions (RemoteActions, translated)

    enum Action: Equatable {
        case toggleVoiceMute(muted: Bool)
        case restoreMainWindow
    }

    /// Mute + restore, in Android's order — but the
    /// mute action only exists with a live voice
    /// session (defect 3). Restore always exists:
    /// it raises the main window and closes the mini
    /// window; it never disconnects.
    static func actions(voiceConnected: Bool,
                        voiceMuted: Bool) -> [Action] {
        var out: [Action] = []
        if voiceConnected {
            out.append(.toggleVoiceMute(muted: voiceMuted))
        }
        out.append(.restoreMainWindow)
        return out
    }

    static func actionLabel(_ action: Action) -> String {
        switch action {
        case .toggleVoiceMute(let muted):
            return muted ? "Unmute Voice" : "Mute Voice"
        case .restoreMainWindow:
            return "Return to Main Window"
        }
    }

    // MARK: Session foreground (AgentPause rule)

    /// SessionLifecycleTracker, translated: the
    /// session counts as foreground while any main
    /// window is visible OR the mini window is up,
    /// so AgentPause throttling is skipped while the
    /// floating viewport is visible even when the
    /// app is inactive. Transitions fire once.
    struct ForegroundTracker: Equatable {
        private(set) var visibleMainWindows = 0
        private(set) var miniVisible = false
        private(set) var appInForeground = false

        /// Returns the new foreground value on a
        /// transition, nil otherwise.
        @discardableResult
        mutating func mainWindowShown() -> Bool? {
            visibleMainWindows += 1
            return recompute()
        }

        @discardableResult
        mutating func mainWindowHidden() -> Bool? {
            visibleMainWindows =
                max(0, visibleMainWindows - 1)
            return recompute()
        }

        @discardableResult
        mutating func setMiniVisible(_ visible: Bool)
            -> Bool? {
            miniVisible = visible
            return recompute()
        }

        /// Window teardown / app termination: clears
        /// state WITHOUT emitting a background
        /// transition (defect 6).
        mutating func teardown() {
            visibleMainWindows = 0
            miniVisible = false
            appInForeground = false
        }

        private mutating func recompute() -> Bool? {
            let next = visibleMainWindows > 0
                || miniVisible
            guard next != appInForeground else {
                return nil
            }
            appInForeground = next
            return next
        }
    }

    /// shouldRenderWorldViewport, translated: render
    /// while the world surface is active and either
    /// a main window is key/visible or the mini
    /// window is up; stop when neither is.
    static func shouldRenderViewport(
        surfaceActive: Bool,
        mainWindowVisible: Bool,
        miniVisible: Bool) -> Bool {
        surfaceActive
            && (mainWindowVisible || miniVisible)
    }

    // MARK: Render caps (30 FPS / 0.65x, HUD paused)

    struct RenderPlan: Equatable {
        var targetFps: Int
        var minScale: Double
        var maxScale: Double
        var capOptionalPostFx: Bool
        var hudPaused: Bool
        var badge: String
    }

    /// PiP caps composed with any stricter thermal /
    /// battery caps already in force: the strictest
    /// wins (defect 1). `otherFpsCap` /
    /// `otherMaxScale` are the caps from cycle-509
    /// thermal tiers / battery saver, nil if none.
    /// Non-finite scale input is ignored, fps caps
    /// are floored at 1.
    static func renderPlan(
        miniVisible: Bool,
        otherFpsCap: Int? = nil,
        otherMaxScale: Double? = nil) -> RenderPlan {
        var fps = miniVisible ? targetFps : Int.max
        if let other = otherFpsCap {
            fps = min(fps, max(1, other))
        }
        var maxScale = miniVisible ? maxRenderScale : 1.0
        if let other = otherMaxScale, other.isFinite {
            maxScale = min(maxScale, other)
        }
        maxScale = min(max(maxScale, 0.1), 1.0)
        let minScale = min(minRenderScale, maxScale)
        return RenderPlan(
            targetFps: fps,
            minScale: miniVisible ? minScale : maxScale,
            maxScale: maxScale,
            capOptionalPostFx: miniVisible
                || maxScale < 1.0,
            hudPaused: miniVisible,
            badge: miniVisible ? "PiP \(fps)Hz" : "")
    }

    // MARK: Enter / exit state machine

    enum Phase: Equatable {
        case mainWindow, floating
    }

    enum Event: Equatable {
        case enterRequested
        case restoreRequested
        case miniWindowClosed
        case eligibilityLost
        case teardown
    }

    /// Idempotent transitions. Eligibility loss
    /// while floating (disconnect, opt-in switched
    /// off) auto-restores (defect 2); reconnecting
    /// keeps eligibility, so a transient drop does
    /// not yank the window. Closing the mini window
    /// returns to the main window, session intact.
    static func transition(
        phase: Phase, event: Event,
        eligible: Bool) -> Phase {
        switch (phase, event) {
        case (.mainWindow, .enterRequested):
            return eligible ? .floating : .mainWindow
        case (.floating, .restoreRequested),
             (.floating, .miniWindowClosed),
             (.floating, .eligibilityLost):
            return .mainWindow
        default:
            return phase
        }
    }
}
