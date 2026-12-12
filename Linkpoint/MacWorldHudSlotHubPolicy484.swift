import Foundation

// Mirror cycle 484 (macOS) — Android PR #278 "Implement
// slot-managed World HUD and categorized bottom-sheet tool
// hub" (merge 7ba8e83b00402c58b68d4054ed9e5ce2b42d5e48,
// feature head 979a28e958676a0fcc0378131f85dbec7e06ba45,
// base c66e14bca8124766f32145eea7a31e1679e9507e; 19 files
// +2243/-1947, WorldScreen.kt +1773/-1673 the bulk; read
// exactly via PAT gh.py GH_LIMIT=100000, STATUS 200).
// Android head at brief time cbe5c2df (PR #297 tooling)
// already contained #278; head moved to b28b84cb (PR #246
// tooling) during this leg — neither changes #278.
//
// Credited, not duplicated: cycle-472 MacHudSlotPolicy472 /
// MacHudOverlayState472 / MacActiveWorldTool472 (measured
// top clearance, overlay mutual exclusion, Escape order),
// cycle-468 chip hit-target floor, existing Minimap /
// MacWorldCockpit / HudPlacement (worn-HUD geometry).
// This file adds only the PR #278 delta as pure policy.
//
// macOS translation (DIFFERENT PARAMETERS RULE — not an
// iOS/Android copy): no bottom sheets, no thumb zone, no
// safeDrawing insets, no 48dp touch rule as touch. The
// tool hub is a menu-bar/toolbar popover that can detach
// into its own window; Camera & Hover is an inspector
// panel/window; every action is reachable by mouse AND
// keyboard shortcut / menu command; each resizable
// session window owns its slot state; titlebar/toolbar
// insets apply in normal and Zen modes alike. Keyboard
// movement (WASD/arrows) is primary — the movement
// cluster is an optional mouse overlay, never the only
// way to move. UNVERIFIED-ON-APPLE (no Xcode here).

// MARK: - Movement-cluster placement (ThumbstickPlacement)

/// Android ThumbstickPlacement, verbatim keys/labels.
/// Persisted under Android's `thumbstick_placement` key
/// (Prefs.kt; ViewerHost.setThumbstickPlacement writes
/// prefs then state) so a shared profile reads the same.
enum MacMovementClusterPlacement484: String, Equatable, CaseIterable {
    case left = "LEFT"
    case right = "RIGHT"
    case autoHide = "AUTO_HIDE"

    var label: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        case .autoHide: return "Auto-Hide"
        }
    }
    var shortLabel: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        case .autoHide: return "Auto"
        }
    }
    static let persistenceKey = "thumbstick_placement"

    /// Android fromKey: trim, case-insensitive name match,
    /// anything else (incl. nil) defaults to LEFT.
    static func fromKey(_ raw: String?) -> MacMovementClusterPlacement484 {
        guard let raw else { return .left }
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return allCases.first {
            $0.rawValue.caseInsensitiveCompare(key) == .orderedSame
        } ?? .left
    }
}

enum MacHudCorner484: String, Equatable {
    case bottomLeading, bottomTrailing
}

/// Android WorldHudBottomSlots, in window corners. The
/// Cam/Fly cluster always mirrors opposite the movement
/// cluster; AUTO_HIDE keeps the LEFT geometry and adds
/// idle hiding.
struct MacHudBottomSlots484: Equatable {
    var movementCorner: MacHudCorner484
    var camFlyCorner: MacHudCorner484
    var autoHideWhenIdle: Bool
    /// macOS addition: hiding the mouse cluster never
    /// disables keyboard movement.
    var keyboardMovementAlwaysAvailable = true
}

enum MacHudSlotLayout484 {
    static func resolve(
        _ placement: MacMovementClusterPlacement484
    ) -> MacHudBottomSlots484 {
        switch placement {
        case .left:
            return MacHudBottomSlots484(
                movementCorner: .bottomLeading,
                camFlyCorner: .bottomTrailing,
                autoHideWhenIdle: false)
        case .right:
            return MacHudBottomSlots484(
                movementCorner: .bottomTrailing,
                camFlyCorner: .bottomLeading,
                autoHideWhenIdle: false)
        case .autoHide:
            return MacHudBottomSlots484(
                movementCorner: .bottomLeading,
                camFlyCorner: .bottomTrailing,
                autoHideWhenIdle: true)
        }
    }

    /// Android defaultChromeCoverageFraction, exact
    /// constants (top-start 210x48, Zen 48x48, joystick
    /// circle 112 <600 wide else 136, style toggle 48x48,
    /// Cam/Fly 132x48, chat bar min(width-16, 680)x48;
    /// clamped 0...1; non-positive viewport -> 1).
    /// Kept for parity vectors only — see defect note in
    /// docs/MIRROR-CYCLE-484.md; macOS uses measured areas.
    static func androidDefaultChromeCoverageFraction(
        viewportWidth: Double, viewportHeight: Double,
        joystickDiameter: Double? = nil
    ) -> Double {
        if viewportWidth <= 0 || viewportHeight <= 0 { return 1 }
        let diameter = joystickDiameter
            ?? (viewportWidth < 600 ? 112 : 136)
        let radius = diameter * 0.5
        let joystickArea = Double.pi * radius * radius
        let chatWidth = min(max(viewportWidth - 16, 0), 680)
        let total = 210.0 * 48 + 48 * 48 + joystickArea
            + 48 * 48 + 132 * 48 + chatWidth * 48
        return min(max(total / (viewportWidth * viewportHeight), 0), 1)
    }

    /// macOS form: measured per-window chrome areas over
    /// the window's content area. Invalid window -> nil
    /// (Android's return-1-on-invalid is not copied: a
    /// bogus viewport must not read as "100% chrome").
    static func measuredChromeCoverageFraction(
        windowWidth: Double, windowHeight: Double,
        chromeAreas: [Double]
    ) -> Double? {
        guard windowWidth > 0, windowHeight > 0 else { return nil }
        let total = chromeAreas.filter { $0 > 0 }.reduce(0, +)
        return min(max(total / (windowWidth * windowHeight), 0), 1)
    }
    /// Android guardrail: default chrome <= 15%.
    static let maxDefaultChromeFraction = 0.15
}

/// AUTO_HIDE reveal state. Android reveals/hides only by
/// tapping the 48dp gamepad/close buttons (no idle timer
/// despite the name — defect, not copied): macOS adds an
/// idle timeout the host drives, and changing placement
/// resets the reveal so a stale `revealed` cannot strand
/// the cluster visible in AUTO_HIDE.
struct MacMovementClusterReveal484: Equatable {
    var placement: MacMovementClusterPlacement484 = .left
    var revealed = false
    var clusterVisible: Bool {
        placement != .autoHide || revealed
    }
    var revealControlVisible: Bool {
        placement == .autoHide && !revealed
    }
    var hideControlVisible: Bool {
        placement == .autoHide && revealed
    }
    mutating func setPlacement(_ next: MacMovementClusterPlacement484) {
        placement = next
        revealed = false
    }
    mutating func reveal() { revealed = true }
    mutating func hide() { revealed = false }
    /// Host idle timer fired (mouse idle, no keys held).
    mutating func idleTimeoutFired() {
        if placement == .autoHide { revealed = false }
    }
}

// MARK: - Four slots + single top-center banner

/// Android's 4 non-overlapping slots, window-relative:
/// top-leading essentials (Voice, Quick, Tools),
/// top-trailing Zen, top-center single banner, bottom
/// movement/Cam-Fly/chat. Insets (titlebar/toolbar on
/// macOS) apply unconditionally, Zen included — the
/// Android unconditional-safeDrawing rule.
enum MacWorldHudSlot484: String, Equatable, CaseIterable {
    case topLeadingEssentials, topTrailingZen
    case topCenterBanner, bottomClusters
}
enum MacHudEssential484: String, Equatable, CaseIterable {
    case voice, quick, tools
}

/// Android TopCenterBannerKind, strict priority order.
enum MacTopCenterBannerKind484: String, Equatable, CaseIterable {
    case hudAdjust = "HUD_ADJUST"
    case diagnosticPick = "DIAGNOSTIC_PICK"
    case mcpApproval = "MCP_APPROVAL"
    case lovenseConsent = "LOVENSE_CONSENT"
    case renderFallback = "RENDER_FALLBACK"
    case autopilot = "AUTOPILOT"
    case captureStatus = "CAPTURE_STATUS"
}

/// Raw banner inputs; gating lives in `resolve` exactly
/// as Android's WorldScreen call site (not in the queue):
/// everything is Zen-suppressed EXCEPT MCP approval;
/// Lovense also needs !doNotDisturb + enabled + pending;
/// autopilot needs a waypoint or a non-idle autopilot;
/// capture needs non-blank status.
struct MacBannerInputs484: Equatable {
    var zenMode = false
    var hudEditLayoutMode = false
    var displayedHudPresent = false
    var diagnosticPickMode = false
    var mcpApprovalsPending = false
    var doNotDisturb = false
    var lovenseEnabled = false
    var lovensePromptsPending = false
    var renderFallbackVisible = false
    var autopilotWaypointPresent = false
    var autopilotRunning = false
    var captureStatus: String? = nil
}

struct MacBannerSelection484: Equatable {
    var selected: MacTopCenterBannerKind484?
    /// Lower-priority banners still pending, in priority
    /// order. Android drops them from view with no queue
    /// record (defect, not copied): macOS surfaces the
    /// suppressed set so the host can badge/announce them
    /// and they appear when the winner clears.
    var suppressed: [MacTopCenterBannerKind484]
}

enum MacWorldHudBannerQueue484 {
    /// Android selectHighestPriority, verbatim order.
    static func selectHighestPriority(
        hudAdjustActive: Bool = false,
        diagnosticPickActive: Bool = false,
        mcpApprovalPending: Bool = false,
        lovenseConsentPending: Bool = false,
        renderFallbackVisible: Bool = false,
        autopilotActive: Bool = false,
        captureStatusVisible: Bool = false
    ) -> MacTopCenterBannerKind484? {
        if hudAdjustActive { return .hudAdjust }
        if diagnosticPickActive { return .diagnosticPick }
        if mcpApprovalPending { return .mcpApproval }
        if lovenseConsentPending { return .lovenseConsent }
        if renderFallbackVisible { return .renderFallback }
        if autopilotActive { return .autopilot }
        if captureStatusVisible { return .captureStatus }
        return nil
    }

    static func resolve(_ i: MacBannerInputs484) -> MacBannerSelection484 {
        let active: [(MacTopCenterBannerKind484, Bool)] = [
            (.hudAdjust, !i.zenMode && i.hudEditLayoutMode
                && i.displayedHudPresent),
            (.diagnosticPick, !i.zenMode && i.diagnosticPickMode),
            (.mcpApproval, i.mcpApprovalsPending),
            (.lovenseConsent, !i.zenMode && !i.doNotDisturb
                && i.lovenseEnabled && i.lovensePromptsPending),
            (.renderFallback, !i.zenMode && i.renderFallbackVisible),
            (.autopilot, !i.zenMode
                && (i.autopilotWaypointPresent || i.autopilotRunning)),
            (.captureStatus, !i.zenMode
                && !(i.captureStatus ?? "")
                    .trimmingCharacters(in: .whitespaces).isEmpty),
        ]
        let kinds = active.filter { $0.1 }.map { $0.0 }
        return MacBannerSelection484(
            selected: kinds.first,
            suppressed: Array(kinds.dropFirst()))
    }
}

// MARK: - Minimap auto-hide

enum MacMinimapVisibility484 {
    /// Android: anyBottomSheetExpanded = cam expanded ||
    /// activeTool != NONE || pick != nil || sharedMedia
    /// != nil; showMinimap = !that. (Name says "bottom
    /// sheet" but pick/shared-media also hide it — the
    /// behaviour is pinned, the name is not copied.)
    /// Final gate also needs the minimap's own visible
    /// flag and the RLVa can-show-minimap rule.
    static func showMinimap(
        camPanelExpanded: Bool, activeToolOpen: Bool,
        pickPresent: Bool, sharedMediaPresent: Bool,
        minimapVisible: Bool, rlvaCanShowMinimap: Bool
    ) -> Bool {
        let anyPanelExpanded = camPanelExpanded || activeToolOpen
            || pickPresent || sharedMediaPresent
        return !anyPanelExpanded && minimapVisible && rlvaCanShowMinimap
    }
}

// MARK: - Categorized tool hub

enum MacWorldToolCategory484: String, Equatable, CaseIterable {
    case inWorldDaily = "In-World Daily"
    case safetyIntegrations = "Safety & Integrations"
    case openInMore = "Open in More"
}

/// Daily grid, Android order. Inspect is developer-mode
/// only; teleport history is an expandable row, not a
/// grid chip. Poser/Mini-Map/Stats carry "· ON" labels.
enum MacDailyTool484: String, Equatable, CaseIterable {
    case photo, poser, miniMap, ao, quickTouch
    case teleports, stats, inspect, teleportHistory

    var label: String {
        switch self {
        case .photo: return "Photo"
        case .poser: return "Poser"
        case .miniMap: return "Mini-Map"
        case .ao: return "AO"
        case .quickTouch: return "Quick-Touch"
        case .teleports: return "Teleports"
        case .stats: return "Stats"
        case .inspect: return "Inspect"
        case .teleportHistory: return "Teleport History"
        }
    }
    func label(isOn: Bool) -> String {
        switch self {
        case .poser, .miniMap, .stats:
            return isOn ? "\(label) · ON" : label
        default:
            return label
        }
    }
}

struct MacDailyToolState484: Equatable {
    var developerMode = false
    var poserOn = false
    var miniMapOn = false
    var statsOn = false
}

/// Safety pills, shown only when enabled/active, each
/// <= 2 actions from the HUD (open hub + click; on macOS
/// also a menu command / shortcut = 1). Panic Stop is
/// immediate (a safety stop must not wait on a dialog);
/// Kill Switch confirms first — Android fires both
/// unconfirmed (defect for Kill Switch, not copied).
enum MacSafetyTool484: String, Equatable, CaseIterable {
    case rlva, lovense, panicStop, killSwitch

    var isDestructive: Bool {
        self == .panicStop || self == .killSwitch
    }
    var requiresConfirmation: Bool { self == .killSwitch }
    var maxActionsFromHud: Int { 2 }
}

struct MacSafetyToolState484: Equatable {
    var rlvaEnabled = false
    var rlvaRestrictionCount = 0
    var lovenseEnabled = false
    var lovensePanicStopped = false
    var mcpRunning = false
    var mcpKillSwitchEngaged = false

    /// Android hasSafetyIntegrations.
    var hasSafetyIntegrations: Bool {
        rlvaEnabled || lovenseEnabled || mcpRunning
            || mcpKillSwitchEngaged
    }
    func rlvaLabel() -> String {
        rlvaRestrictionCount > 0
            ? "RLVa (\(rlvaRestrictionCount))" : "RLVa"
    }
    func lovenseLabel() -> String {
        lovensePanicStopped ? "Lovense · Paused" : "Lovense"
    }
}

/// "Open in More" deep links: canonical destinations,
/// routed with return-to-World (Root.kt sets
/// returnTab = WORLD before navigating). Raw values are
/// Android's destination strings; MCP_CENTER is accepted
/// as an alias for MCP_AGENT at the routing site.
enum MacMoreDestination484: String, Equatable, CaseIterable {
    case gestures = "GESTURES"
    case areaSearch = "AREA_SEARCH"
    case mcpAgent = "MCP_AGENT"
    case diagnostics = "DIAGNOSTICS"

    var label: String {
        switch self {
        case .gestures: return "Gestures"
        case .areaSearch: return "Area Search"
        case .mcpAgent: return "MCP Agent"
        case .diagnostics: return "Diagnostics"
        }
    }
    static func routed(from raw: String) -> MacMoreDestination484? {
        if raw == "MCP_CENTER" { return .mcpAgent }
        return MacMoreDestination484(rawValue: raw)
    }
    /// One action back to the world window/tab.
    static let returnToWorldLabel = "Return to World"
}

enum MacWorldToolHub484 {
    /// macOS presentation: toolbar/menu popover, detachable
    /// to a window; grid columns grow with window width
    /// (Android pins 3 columns on a phone sheet).
    static func dailyColumns(windowWidth: Double) -> Int {
        if windowWidth < 640 { return 3 }
        if windowWidth < 1024 { return 4 }
        return 6
    }
    static func dailyTools(
        _ s: MacDailyToolState484
    ) -> [MacDailyTool484] {
        MacDailyTool484.allCases.filter {
            $0 != .inspect || s.developerMode
        }
    }
    /// Empty when nothing is enabled/active — the whole
    /// Safety section is omitted, header included.
    static func safetyTools(
        _ s: MacSafetyToolState484
    ) -> [MacSafetyTool484] {
        var out: [MacSafetyTool484] = []
        if s.rlvaEnabled { out.append(.rlva) }
        if s.lovenseEnabled { out.append(contentsOf: [.lovense, .panicStop]) }
        if s.mcpRunning || s.mcpKillSwitchEngaged {
            out.append(.killSwitch)
        }
        return out
    }
    static func visibleCategories(
        safety: MacSafetyToolState484
    ) -> [MacWorldToolCategory484] {
        safety.hasSafetyIntegrations
            ? MacWorldToolCategory484.allCases
            : [.inWorldDaily, .openInMore]
    }
}

// MARK: - Camera & Hover panel + dedup rules

/// Android Cam sheet sections, in order (replaces the
/// floating 336pt camera panel + 300pt hover popover).
/// Bookmarks render only when saved bookmarks exist;
/// hover is -0.5...+0.5 m in 0.01 m steps, reset enabled
/// only when |hover| > 0.004 m. macOS: inspector panel /
/// window, sliders + keyboard steppers, menu commands.
enum MacCamPanelSection484: String, Equatable, CaseIterable {
    case cameraMode, anglePresets, bookmarks
    case zoomAndPitch, hoverHeight
}
enum MacCamPanel484 {
    static let title = "Camera & Hover"
    static func sections(hasBookmarks: Bool) -> [MacCamPanelSection484] {
        MacCamPanelSection484.allCases.filter {
            $0 != .bookmarks || hasBookmarks
        }
    }
    static let hoverRange: ClosedRange<Double> = -0.5...0.5
    static let hoverStep = 0.01
    static func clampedHover(_ v: Double) -> Double {
        min(max(v, hoverRange.lowerBound), hoverRange.upperBound)
    }
    static func hoverResetEnabled(_ v: Double) -> Bool {
        abs(v) > 0.004
    }
    /// Cam panel shows only outside Zen with no pick open
    /// (Android: !zenMode && pick == null && expanded).
    static func visible(
        zenMode: Bool, pickPresent: Bool, expanded: Bool
    ) -> Bool {
        !zenMode && !pickPresent && expanded
    }
}

/// Duplicate-control removal (PR #278): one canonical
/// home per control. Stand keeps only the bottom-cluster
/// button (top chip removed); camera mode lives only in
/// the Cam panel (top chip removed); Quick Prefs keeps
/// Presence / Placement / Sky & Lighting / Graphics &
/// Performance and drops the movement/flight/hover/camera
/// duplicates (subtitle "Presence · Thumbstick ·
/// Lighting · Graphics" — macOS: "Presence · Movement
/// Cluster · Lighting · Graphics").
enum MacQuickPrefsSection484: String, Equatable, CaseIterable {
    case presence, movementClusterPlacement
    case skyAndLighting, graphicsAndPerformance
}
enum MacHudDedup484 {
    static let removedFromQuickPrefs = [
        "movementStyle", "joystickAxisMode", "alwaysRun",
        "flightMode", "hoverHeight", "cameraPresets",
    ]
    static let removedHudChips = ["standUpChip", "cameraModeChip"]
    static let keptStandControl = "standUpButton"
    static let quickPrefsSubtitle =
        "Presence · Movement Cluster · Lighting · Graphics"
}
