// Mirror cycle 583 — HUD overlay layout settings and
// edge padding, macOS translation of the newest
// substantive Android landing in 906752ac..764e98e0:
// direct commit 764e98e0 "feat(viewer): add HUD
// overlay layout settings and padding configuration"
// (40 files +3734/-282). That commit also bundles
// unrelated BoM layer manager, chat, voice-APM and
// stream work; only its titled HUD-layout contract is
// mirrored here, the rest stays queued. PR #619
// (login draft / language a11y) therefore remains
// owed its own cycle. Unshipped on Android at read
// time: direct v2.0.0.578 tag lookup 404.
//
// Android semantics, exactly: global HUD scale
// 0.50...1.75 (default 1.0) and horizontal/top/bottom
// edge padding 0...0.30 (default 0), non-finite values
// reset to defaults, out-of-range values clamp.
// Presets: none (0/0/0), compact (.04/.06/.08),
// comfortable (.08/.12/.16), safe_inset (.14/.18/.22),
// matched within 0.006, custom otherwise. Persisted
// as hud_global_scale / hud_padding_horizontal /
// hud_padding_top / hud_padding_bottom. Effective
// per-HUD scale is per-HUD x global; a global-layout
// update that changes nothing is a no-op and does not
// bump the state revision. Anchor math pulls
// edge-anchored HUDs inward (left +x, right -x, top
// -y, bottom +y), recentres centred HUDs by
// bottom-top, and zero padding reduces identically to
// the legacy (-anchorY * aspect, anchorZ). Sliders
// step scale by 0.05 and padding by 0.02. The 2D
// cockpit inset is padding x 80, capped at 24.
//
// Credited, not redone: HudSettings.swift (per-account
// UserDefaults persistence + Settings-window pane),
// HudPlacement.swift (anchor points 31-38, fit math),
// MacHudSlotCoordinator / MacWorldHudSlotHubPolicy484
// (slot ownership). Before this cycle macOS had no
// global HUD scale or edge-padding contract.
//
// macOS parameters (mouse + keyboard, multi-window
// resizable, menu bar; Swift + SwiftUI, Filament/
// Metal; never an iOS/Android copy): settings are
// per account, insets are points not dp, the top
// inset applies BELOW the titlebar (the menu bar and
// titlebar already reserve their space — padding must
// not double-count them), and each window clamps its
// extra inset so a small resizable window keeps a
// usable viewport. Keyboard: Command-0 resets, preset
// selection is a menu command, sliders step as above.
// No notch, no safe-area, no touch targets.
//
// Defects not copied: Android's anchor shift is
// 2 x padding with no overshoot guard, so at maximum
// padding a top/left HUD (anchor 0.5) crosses the
// centre to -0.1 / +0.1 instead of stopping at it;
// here the shift is capped at |anchor|. Android's
// isDefault reads raw fields, so negative padding
// counts as default; here it reads normalized values.
// No Xcode here — UNVERIFIED-ON-APPLE.

import Foundation

enum MacHudPaddingPreset583: String, CaseIterable, Equatable {
    case none
    case compact
    case comfortable
    case safeInset = "safe_inset"

    var horizontalPadding: Float {
        switch self {
        case .none: return 0
        case .compact: return 0.04
        case .comfortable: return 0.08
        case .safeInset: return 0.14
        }
    }
    var topPadding: Float {
        switch self {
        case .none: return 0
        case .compact: return 0.06
        case .comfortable: return 0.12
        case .safeInset: return 0.18
        }
    }
    var bottomPadding: Float {
        switch self {
        case .none: return 0
        case .compact: return 0.08
        case .comfortable: return 0.16
        case .safeInset: return 0.22
        }
    }

    static func fromKey(_ key: String?) -> MacHudPaddingPreset583? {
        guard let key else { return nil }
        return allCases.first {
            $0.rawValue.caseInsensitiveCompare(key) == .orderedSame
        }
    }
}

struct MacHudOverlayLayout583: Equatable {
    var globalScale: Float = 1
    var horizontalPadding: Float = 0
    var topPadding: Float = 0
    var bottomPadding: Float = 0

    static let defaultGlobalScale: Float = 1
    static let minGlobalScale: Float = 0.50
    static let maxGlobalScale: Float = 1.75
    static let maxPadding: Float = 0.30
    /// Core anchor math accepts up to 0.35; the settings
    /// surface caps at 0.30, as on Android.
    static let maxEdgePadding: Float = 0.35
    static let scaleStep: Float = 0.05
    static let paddingStep: Float = 0.02
    static let presetMatchTolerance: Float = 0.006
    static let standard = MacHudOverlayLayout583()

    var normalized: MacHudOverlayLayout583 {
        MacHudOverlayLayout583(
            globalScale: globalScale.isFinite
                ? min(max(globalScale, Self.minGlobalScale),
                      Self.maxGlobalScale)
                : Self.defaultGlobalScale,
            horizontalPadding: Self.clampPadding(horizontalPadding),
            topPadding: Self.clampPadding(topPadding),
            bottomPadding: Self.clampPadding(bottomPadding))
    }

    private static func clampPadding(_ v: Float) -> Float {
        v.isFinite ? min(max(v, 0), min(maxPadding, maxEdgePadding)) : 0
    }

    /// Reads normalized values (Android reads raw, so a
    /// negative padding falsely counts as default there).
    var isDefault: Bool {
        let n = normalized
        return abs(n.globalScale - 1) < 0.001
            && n.horizontalPadding < 0.001
            && n.topPadding < 0.001
            && n.bottomPadding < 0.001
    }

    var globalScalePercent: Int {
        Int((normalized.globalScale * 100).rounded())
    }

    /// Extra cockpit inset in points (Android: dp),
    /// padding x 80 capped at 24.
    var extraHorizontalInsetPoints: Int {
        Int((normalized.horizontalPadding * 80).rounded())
    }
    var extraTopInsetPoints: Int {
        Int((normalized.topPadding * 80).rounded())
    }
    var extraBottomInsetPoints: Int {
        Int((normalized.bottomPadding * 80).rounded())
    }

    var matchingPreset: MacHudPaddingPreset583? {
        let n = normalized
        return MacHudPaddingPreset583.allCases.first { p in
            abs(n.horizontalPadding - p.horizontalPadding)
                <= Self.presetMatchTolerance
                && abs(n.topPadding - p.topPadding)
                <= Self.presetMatchTolerance
                && abs(n.bottomPadding - p.bottomPadding)
                <= Self.presetMatchTolerance
        }
    }

    func withPreset(_ p: MacHudPaddingPreset583) -> MacHudOverlayLayout583 {
        var next = self
        next.horizontalPadding = p.horizontalPadding
        next.topPadding = p.topPadding
        next.bottomPadding = p.bottomPadding
        return next.normalized
    }

    /// Slider snapping: scale in 5% steps, padding 2%.
    static func snappedScale(_ raw: Float) -> Float {
        guard raw.isFinite else { return defaultGlobalScale }
        let snapped = (raw / scaleStep).rounded() * scaleStep
        return min(max(snapped, minGlobalScale), maxGlobalScale)
    }
    static func snappedPadding(_ raw: Float) -> Float {
        guard raw.isFinite else { return 0 }
        let snapped = (raw / paddingStep).rounded() * paddingStep
        return min(max(snapped, 0), maxPadding)
    }

    /// Per-account UserDefaults keys (HudSettings pattern);
    /// field names match Android's persisted keys.
    static func defaultsKey(account: String, field: String) -> String {
        "app.linkpoint.mac.hudLayout.\(account).\(field)"
    }
    static let persistedFields = [
        "hud_global_scale", "hud_padding_horizontal",
        "hud_padding_top", "hud_padding_bottom",
    ]

    /// Effective scale for one worn HUD: per-HUD x global.
    func effectiveScale(perHudScale: Float) -> Float {
        let per = perHudScale.isFinite ? perHudScale : 1
        return per * normalized.globalScale
    }

    /// Per-window extra insets for a resizable window:
    /// never shrink the usable viewport below 480x320
    /// points, however large the padding. Top inset is
    /// below the titlebar, never into menu-bar space.
    func windowInsets(contentWidth: Float,
                      contentHeight: Float)
        -> (horizontal: Float, top: Float, bottom: Float) {
        let maxH = max(0, (contentWidth - 480) / 2)
        let maxV = max(0, contentHeight - 320)
        let h = min(Float(extraHorizontalInsetPoints), maxH)
        var top = Float(extraTopInsetPoints)
        var bottom = Float(extraBottomInsetPoints)
        if top + bottom > maxV, top + bottom > 0 {
            let ratio = maxV / (top + bottom)
            top *= ratio
            bottom *= ratio
        }
        return (h, top, bottom)
    }

    /// Orthographic anchor position with edge padding.
    /// Zero padding is exactly the legacy position. The
    /// inward shift is capped at |anchor| so maximum
    /// padding stops AT the centre instead of crossing
    /// it (the Android overshoot defect).
    static func anchorViewPosition(
        anchorY: Float, anchorZ: Float, aspect: Float = 1,
        paddingH: Float = 0, paddingTop: Float = 0,
        paddingBottom: Float = 0
    ) -> (x: Float, y: Float) {
        let safeAspect = max(aspect.isFinite ? aspect : 1, 0.1)
        func clampEdge(_ v: Float) -> Float {
            v.isFinite ? min(max(v, 0), maxEdgePadding) : 0
        }
        let h = clampEdge(paddingH)
        let top = clampEdge(paddingTop)
        let bottom = clampEdge(paddingBottom)
        let shiftX = min(2 * h, abs(anchorY))
        let x: Float
        if anchorY > 0 {
            x = (-anchorY + shiftX) * safeAspect
        } else if anchorY < 0 {
            x = (-anchorY - shiftX) * safeAspect
        } else {
            x = 0
        }
        let y: Float
        if anchorZ > 0 {
            y = anchorZ - min(2 * top, abs(anchorZ))
        } else if anchorZ < 0 {
            y = anchorZ + min(2 * bottom, abs(anchorZ))
        } else {
            y = min(max(bottom - top, -0.5), 0.5)
        }
        return (x, y)
    }

    /// Menu-bar commands for the Settings pane.
    enum MenuCommand: Equatable {
        case resetToDefaults  // Command-0
        case applyPreset(MacHudPaddingPreset583)
    }
}

/// Global-layout state with Android's revision rule:
/// an update that changes nothing is a no-op and does
/// not bump the revision.
struct MacHudLayoutState583: Equatable {
    private(set) var layout = MacHudOverlayLayout583.standard
    private(set) var revision = 0

    @discardableResult
    mutating func setGlobalLayout(
        _ next: MacHudOverlayLayout583) -> Bool {
        let normalized = next.normalized
        guard normalized != layout else { return false }
        layout = normalized
        revision += 1
        return true
    }
}
