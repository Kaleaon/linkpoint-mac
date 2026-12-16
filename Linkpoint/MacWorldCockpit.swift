import Foundation
import Observation
import SwiftUI

// MARK: - WorldScreen rework, chrome/mounts half W5–W9 (mirror cycle 347) — macOS shell side
//
// The Android half (Linkpoint-Android remote main `d7557524`,
// feature commit `a60b1d1c` "feat(viewer): add new UI layout
// packs and movement preferences", v2.0.0.106):
// `WorldScreen.kt` (2,179 lines at `d7557524`, read fresh
// this cycle from `/tmp/c346-WorldScreen.kt` — the
// `d7557524` blob, SHA-matched by the cycle-346 leg; the
// local linkpoint-android tree is stale at `3616dcf`, so
// the /tmp blob is the source, not the local tree).
// The dispatch half (W1–W4) landed in cycle 346
// (`MacWorldMovementDispatch.swift`); this file is the
// chrome/mounts half ONLY (W5–W9). The ThemedToolChrome /
// WorldChatBar-geometry / AdaptiveSplitCockpit NavChrome
// branches are the queued 4-new-packs piece, NOT this
// rework — only `WorldChatBar.onMessageSent` + the
// focus-clear belongs to W9 here. Full parity spec +
// decision list: `docs/WORLDSCREEN-CHROME-MACOS.md`.
//
// macOS parameters throughout (DIFFERENT PARAMETERS RULE —
// never a copy of the iOS shell, never a copy of the
// Android Compose code): mouse + keyboard input (no
// touch, no haptics), multi-window resizable desktop UI,
// first responder / key-window focus instead of Compose
// focus, native controls with keyboard-first Tab order
// (Return submits, Escape dismisses), and the future
// world view's frame loop instead of a Compose
// `LaunchedEffect`. There is no world viewport on macOS
// yet, so — the cycle-338/346 precedent — the models
// are pure values the vectors test, and the views render
// standalone against the future viewport, which wires
// their callbacks to the session adapters. Nothing here
// is wired to a live view or a live session, and nothing
// here changes forward/back behaviour on macOS: there is
// no live forward/back path on macOS today (no viewport,
// no dispatch loop, no prior `setMovement` call site),
// and this leg adds none.
//
// What this leg does NOT do (honest omissions):
// - No world viewport (the mount point) — still missing
//   on macOS and iOS alike. The cockpit row, the pad,
//   the cluster, and the drawer mounts are specified
//   against it, not faked onto a view that does not
//   exist.
// - The QuickPrefs / AO drawers are NOT re-landed here:
//   W8 mounts specify against the cycle-344
//   `MacQuickPrefsView` and the cycle-339
//   `MacClientAoSettingsView` already landed on macOS
//   (D-C347-9).
// - TURN does not reach the sim until base B346-1 lands
//   (base `setMovement` is 6-arg; trunk is 9-arg) —
//   recorded in `MacMovementSendLoss`, never dropped
//   silently (cycle 346).
// - The 4-new-packs NavChrome geometry is NOT landed
//   (queued piece).
// - The `...12E` pbxproj id collision is UNTOUCHED
//   (coordinator's call — do not touch it).

// MARK: - Trunk constants (WorldScreen.kt tail + drawer geometry, verbatim)

// The chrome numbers, pinned from the trunk so no chunk
// invents its own. The dispatch numbers live in
// `MacWorldMovementDispatch` (96 ms, 0.02/0.04 rad,
// 160 ms, 220 ms) and the step numbers in
// `MacWorldStepInput` (nudge 350 ms, turn step 0.28 rad,
// zoom 1.4 m) — NOT repeated here.
enum MacWorldCockpit {
    /// Drawer top offset (pt) — `padding(top = 112.dp)`,
    /// WorldScreen.kt (QuickPrefs / AO / Tools drawers).
    static let drawerTopOffsetPt: CGFloat = 112
    /// Drawer side inset (pt) — `padding(start/end = 10.dp)`.
    static let drawerSideInsetPt: CGFloat = 10
    /// QuickPrefs / AO drawer max width (pt) —
    /// `.widthIn(max = 420.dp)`.
    static let drawerMaxWidthPt: CGFloat = 420
    /// Tools drawer max width (pt) — `.widthIn(max = 380.dp)`.
    static let toolsDrawerMaxWidthPt: CGFloat = 380
    /// Virtual joystick diameter (pt) — the trunk's 136 dp
    /// (`MacVirtualJoystickView` default).
    static let joystickDiameterPt: CGFloat = 136
    /// Movement-pad padding (pt) — 16 → 12 dp in this rework.
    static let padPaddingPt: CGFloat = 12
    /// One HUD scale tap (unitless) — `HUD_SCALE_STEP = 0.15f`.
    static let hudScaleStep: Float = 0.15
    /// |hover| above which the Cam / hover chips read as
    /// set (m) — `abs(localHoverHeight) > 0.004f`.
    static let hoverSetThresholdMeters: Float = 0.004
    /// Hover slider snap (m) — `abs(next) < 0.015f` → 0.
    static let hoverSnapMeters: Float = 0.015
    /// Hover ± stepper step (m) — `± 0.01f`.
    static let hoverStepMeters: Float = 0.01
    /// Hover slider range (m) — `-0.5f..0.5f`.
    static let hoverRangeMeters: ClosedRange<Float> = -0.5...0.5
}

// MARK: - W8: drawer mounts

/// Which in-world drawer is mounted — the trunk's
/// `ActiveWorldTool` cases this cycle mounts
/// (WorldScreen.kt:146, :1802–1827, :1959). Only the
/// three W8 mounts are here: QUICK_PREFS, AO, and
/// TOOLS_MENU. The other `ActiveWorldTool` cases
/// (VOICE_MIXER, AREA_SEARCH, PHOTOTOOLS, GESTURES,
/// RLVA_AUDIT, BUILD_STUDIO, DIAGNOSTICS) are NOT
/// drawer kinds of this cycle — the tools menu
/// navigates to some of them as `MacWorldTool` entries,
/// and their own mounts are follow-ups, not this leg.
enum MacWorldDrawerKind: Equatable, CaseIterable {
    case quickPrefs
    case ao
    case toolsMenu

    /// The trunk's enum name (audit trail).
    var trunkName: String {
        switch self {
        case .quickPrefs: return "QUICK_PREFS"
        case .ao: return "AO"
        case .toolsMenu: return "TOOLS_MENU"
        }
    }

    /// The mounted content (D-C347-9) — the already-landed
    /// macOS piece, not a new drawer view.
    var mountedContent: String {
        switch self {
        case .quickPrefs:
            return "MacQuickPrefsView (cycle 344)"
        case .ao:
            return "MacClientAoSettingsView (cycle 339)"
        case .toolsMenu:
            return "MacWorldToolsMenuView (this cycle)"
        }
    }

    /// Drawer max width (pt) — 420 for QuickPrefs / AO,
    /// 380 for Tools (WorldScreen.kt).
    var maxWidthPt: CGFloat {
        switch self {
        case .quickPrefs, .ao:
            return MacWorldCockpit.drawerMaxWidthPt
        case .toolsMenu:
            return MacWorldCockpit.toolsDrawerMaxWidthPt
        }
    }

    /// The accessibility identifier for the mounted drawer.
    var accessibilityIdentifier: String {
        switch self {
        case .quickPrefs: return "mac_world_quick_prefs_drawer"
        case .ao: return "mac_world_ao_drawer"
        case .toolsMenu: return "world_tools_drawer"
        }
    }
}

/// One drawer mount — the trunk's `when (activeTool)`
/// mount (WorldScreen.kt:1802–1827, :1959): TopStart
/// anchored, top 112 pt, max width per kind. The future
/// world view hosts the mounted content at this geometry;
/// the mount itself is a pure value the vectors test.
struct MacWorldDrawerMount: Equatable {
    var kind: MacWorldDrawerKind
    /// Top offset (pt) — 112, verbatim.
    var topOffsetPt: CGFloat = MacWorldCockpit.drawerTopOffsetPt
    /// Side inset (pt) — 10, verbatim.
    var sideInsetPt: CGFloat = MacWorldCockpit.drawerSideInsetPt
    /// Max width (pt) — per kind (420 / 380).
    var maxWidthPt: CGFloat

    init(kind: MacWorldDrawerKind) {
        self.kind = kind
        self.maxWidthPt = kind.maxWidthPt
    }
}

/// Which drawer is open — the trunk's single `activeTool`
/// (WorldScreen.kt:281): one drawer at a time, tapping
/// the open drawer's chip closes it, tapping another
/// chip switches to it. The Voice mixer is NOT a kind
/// here (D-C347-2): on Android it is its own sheet
/// (`VOICE_MIXER`); on macOS the voice controls live in
/// `VoiceModerationView`, and the cockpit Voice pill
/// toggles `voiceMixerOpen` in `MacWorldCockpitState`
/// instead.
struct MacWorldDrawerState: Equatable {
    /// The open drawer, or nil (the trunk's
    /// `ActiveWorldTool.NONE`).
    var open: MacWorldDrawerKind?

    /// True when this drawer is the open one.
    func isOpen(_ kind: MacWorldDrawerKind) -> Bool {
        open == kind
    }

    /// Toggle a drawer: open it, or close it when it is
    /// already open; switching closes the previous one
    /// (the trunk's `if (activeTool == X) NONE else X`).
    mutating func toggle(_ kind: MacWorldDrawerKind) {
        open = (open == kind) ? nil : kind
    }

    /// Close whatever is open.
    mutating func close() {
        open = nil
    }
}

// MARK: - W5: the Tools menu entries

/// One entry of the "World Tools" menu — the trunk's
/// `ThemedToolPanel` chips (WorldScreen.kt:1959–2060).
/// Each entry carries its macOS mount status: a tool
/// with no live target is specified and recorded, never
/// faked into opening something it does not open
/// (D-C347-11).
enum MacWorldTool: Equatable, CaseIterable, Hashable {
    case photo
    case gestures
    case search
    case camera
    case quickTouch
    case stats
    case rlva
    case inspect3D

    /// The trunk's chip label. The Camera chip carries
    /// the live mode (`"Camera: <mode>"`); Quick-Touch
    /// reads `"Quick-Touch"` when on, `"Sheet Tap"`
    /// when off; RLVa shows its restriction count.
    func label(cameraMode: MacCameraMode? = nil, quickTouchOn: Bool = false, statsVisible: Bool = false, rlvaRestrictionCount: Int = 0) -> String {
        switch self {
        case .photo: return "Photo"
        case .gestures: return "Gestures"
        case .search: return "Search"
        case .camera:
            if let cameraMode {
                return "Camera: \(cameraMode.label)"
            }
            return "Camera"
        case .quickTouch:
            return quickTouchOn ? "Quick-Touch" : "Sheet Tap"
        case .stats:
            return statsVisible ? "Stats · ON" : "Stats"
        case .rlva:
            return rlvaRestrictionCount > 0 ? "RLVa (\(rlvaRestrictionCount))" : "RLVa"
        case .inspect3D: return "Inspect 3D"
        }
    }

    /// The accessibility identifier (the trunk's testTag
    /// with a `mac_` prefix, the established precedent).
    var accessibilityIdentifier: String {
        switch self {
        case .photo: return "mac_world_phototools_chip"
        case .gestures: return "mac_world_gestures_chip"
        case .search: return "mac_world_area_search_chip"
        case .camera: return "mac_world_camera_mode_chip"
        case .quickTouch: return "mac_world_quick_touch_chip"
        case .stats: return MacRenderStatsContract.statsToggleChipIdentifier
        case .rlva: return "mac_world_rlva_badge"
        case .inspect3D: return "mac_world_inspect_3d_chip"
        }
    }

    /// Whether the entry is shown — the trunk's
    /// conditionals (WorldScreen.kt): RLVa only when
    /// RLVa is enabled, Inspect 3D only in developer
    /// mode (and not while a diagnostic pick is in
    /// progress — no pick mode exists on macOS yet, so
    /// developer mode alone gates it here).
    func isVisible(rlvaEnabled: Bool, developerMode: Bool) -> Bool {
        switch self {
        case .rlva: return rlvaEnabled
        case .inspect3D: return developerMode
        case .photo, .gestures, .search, .camera, .quickTouch, .stats:
            return true
        }
    }

    /// Whether the entry opens a live macOS target today
    /// (D-C347-11). Unmounted entries are shown (where
    /// visible) but disabled, with the reason in `help` —
    /// the QuickPrefs Flight Mode precedent (D344-6).
    var mountStatus: MacWorldToolMount {
        switch self {
        case .photo:
            // No photo-tools drawer view exists on macOS
            // yet (`PhotoToolsSettings` is the settings
            // model only); the trunk's PHOTOTOOLS drawer
            // has no macOS host until one lands.
            return .unmounted("No photo-tools drawer view on macOS yet.")
        case .gestures:
            // The gestures model exists (DockedSessionWindow
            // Gestures section, D-O2-11) but no gestures
            // sheet view exists on macOS yet.
            return .unmounted("No gestures sheet view on macOS yet.")
        case .search:
            // AreaSearchView exists and is the mounted
            // target (the trunk's AREA_SEARCH panel).
            return .mounted("AreaSearchView")
        case .camera:
            // The mode cycles in the model; the live drive
            // waits on the future world camera rig (no rig
            // exists on macOS yet — same gap as the zoom).
            return .mounted("Cycles MacCameraMode; live drive waits on the world camera rig.")
        case .quickTouch:
            // No base verb: `setQuickTouchEnabled` does
            // not exist in base `ViewerSession` (read this
            // cycle — only `standUp()` at :6058 was found
            // for the nearby surface). The chip shows its
            // state and stays disabled until the verb lands.
            return .unmounted("No setQuickTouchEnabled verb in base yet.")
        case .stats:
            // Cycle 416: the toggle itself is mounted on
            // the macOS prefs store (`MacRenderStatsStore`);
            // the strip's live numbers wait on the world
            // view / Filament-on-Metal renderer feeding it.
            return .mounted("Toggles MacRenderStatsStore.showRenderStats; live strip numbers wait on the world view.")
        case .rlva:
            // No RLVa restrictions source exists on macOS
            // (only the Director RLVa gate hook); the
            // entry is hidden until one lands, so this
            // status is only reachable with rlvaEnabled
            // forced on.
            return .unmounted("No RLVa restrictions source on macOS yet.")
        case .inspect3D:
            // No developer-mode flag exists on macOS (0
            // hits for `developerMode` this cycle); the
            // entry is hidden until one lands.
            return .unmounted("No developer-mode flag on macOS yet.")
        }
    }
}

/// Whether a Tools menu entry opens a live target.
enum MacWorldToolMount: Equatable {
    case mounted(String)
    case unmounted(String)

    /// True when the entry opens a live target.
    var isMounted: Bool {
        if case .mounted = self { return true }
        return false
    }

    /// The reason, for the chip's help text.
    var reason: String {
        switch self {
        case .mounted(let reason), .unmounted(let reason):
            return reason
        }
    }
}

// MARK: - W5: the cockpit state

/// The Compact Essentials Cockpit state (W5) — the
/// trunk's top row (WorldScreen.kt:1122–1226) as pure
/// values: 4 calm essentials (Voice, Quick, AO, Tools)
/// plus the contextual pills. The world view owns one
/// of these and feeds it from the session adapters; the
/// views below only read it and toggle through it.
struct MacWorldCockpitState: Equatable {
    /// Which drawer is open (W8).
    var drawers = MacWorldDrawerState()
    /// The voice-mixer sheet is open (D-C347-2 — a flag,
    /// not a drawer kind).
    var voiceMixerOpen: Bool = false
    /// Zen 3D mode is on (the TopEnd toggle).
    var zenOn: Bool = false
    /// Client-side AO is enabled (the trunk's
    /// `aoRuntime.enabled` — the AO chip label rule
    /// reads it, D-C347-3).
    var aoEnabled: Bool = false
    /// The AO runtime's detected slot short label — the
    /// world view reads it from
    /// `MacClientAoSessionAdapter.runtime.detectedSlot
    /// .shortLabel` (cycle 339); "" until evaluated.
    var aoSlotShortLabel: String = ""
    /// Voice is connected (the trunk's voice pill state;
    /// macOS: `MacVoiceSessionAdapter.voiceState ==
    /// .connected`).
    var voiceConnected: Bool = false
    /// Stereo / XR preview is on (the trunk's
    /// `stereoEnabled` — the Recenter / Exit chips show
    /// only then).
    var stereoEnabled: Bool = false
    /// The avatar is seated (the trunk's `isSeated` —
    /// the Stand pill shows only then).
    var seated: Bool = false
    /// An active beacon is set (the trunk's
    /// `activeBeacon != null` — the Beacon pill shows
    /// only then; no macOS source exposes a beacon yet,
    /// D-C347-12, so this stays false until one lands).
    var beaconPresent: Bool = false
    /// Any secondary tool panel is open (the trunk's
    /// `secondaryToolActive` inputs that are NOT the
    /// tools menu itself: a photo/search/gestures/RLVa/
    /// diagnostics panel open, or render-filter
    /// overrides active — the world view feeds this).
    var secondaryToolActive: Bool = false
    /// Quick-Touch is on (the trunk's `quickTouch` —
    /// feeds the Tools chip's active state; the toggle
    /// itself is unmounted, D-C347-11).
    var quickTouchOn: Bool = false
    /// RLVa restriction count (feeds the Tools chip's
    /// active state; 0 on macOS until a source lands).
    var rlvaRestrictionCount: Int = 0
    /// Render-filter overrides are active (feeds the
    /// Tools chip's active state; false on macOS — no
    /// render-filter state exists yet).
    var renderFilterOverridesActive: Bool = false
    /// Compact render-stats strip is on (cycle 416, trunk
    /// `showRenderStats`, pref `show_render_stats`,
    /// default false — hidden until World Tools → Stats).
    var showRenderStats: Bool = false
    /// Full Performance Monitor overlay is on (trunk
    /// `performanceMonitorEnabled`, default false). It
    /// takes precedence over the compact strip.
    var performanceMonitorEnabled: Bool = false

    /// The Stats chip reads ON while either surface shows
    /// (trunk `statsVisible = showRenderStats ||
    /// perfMonitorEnabled`).
    var statsVisible: Bool {
        showRenderStats || performanceMonitorEnabled
    }

    /// The AO chip label — verbatim (WorldScreen.kt:1160):
    /// `"AO · <slot>"` only while AO is enabled, else
    /// plain `"AO"`. (The brief's bare `"AO · <slot>"`
    /// is corrected here from the source.)
    var aoChipLabel: String {
        aoEnabled && !aoSlotShortLabel.isEmpty
            ? "AO · \(aoSlotShortLabel)" : "AO"
    }

    /// The AO chip's active state — verbatim
    /// (WorldScreen.kt:1160): active while AO is enabled
    /// OR its drawer is open.
    var aoChipActive: Bool {
        aoEnabled || drawers.isOpen(.ao)
    }

    /// The Tools chip's active state — verbatim
    /// (WorldScreen.kt:1125–1132): active while the
    /// tools menu is open, or any secondary tool panel
    /// is open, or Quick-Touch is on, or RLVa
    /// restrictions exist, or render-filter overrides
    /// are active.
    var toolsChipActive: Bool {
        drawers.isOpen(.toolsMenu) || secondaryToolActive
            || quickTouchOn || showRenderStats
            || performanceMonitorEnabled
            || rlvaRestrictionCount > 0
            || renderFilterOverridesActive
    }

    /// World Tools → Stats (cycle 416): turning stats OFF
    /// clears BOTH the compact strip and the full
    /// Performance Monitor; turning it ON sets only the
    /// compact strip (the trunk chip's exact rule). The
    /// world view persists via `MacRenderStatsStore`.
    mutating func toggleStatsChip() {
        if statsVisible {
            showRenderStats = false
            performanceMonitorEnabled = false
        } else {
            showRenderStats = true
        }
    }

    /// Toggle a drawer (W8 — one at a time).
    mutating func toggleDrawer(_ kind: MacWorldDrawerKind) {
        drawers.toggle(kind)
    }

    /// Toggle the voice-mixer sheet.
    mutating func toggleVoiceMixer() {
        voiceMixerOpen.toggle()
    }

    /// Toggle Zen 3D mode.
    mutating func toggleZen() {
        zenOn.toggle()
    }
}

// MARK: - W5: the views

/// One cockpit chip — a small bordered toggle button,
/// selected state in the accent colour. A Button, not a
/// 48 pt touch target — macOS parameters (the
/// QuickPrefs-chip precedent, `MacQuickPrefChip`).
/// Minimum height 48 pt throughout (spec S16).
private struct MacWorldCockpitChip: View {
    var label: String
    var active: Bool
    var identifier: String
    var help: String? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(active ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.12))
                .foregroundStyle(active ? Color.accentColor : Color.primary)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .frame(minHeight: 48)
        .accessibilityIdentifier(identifier)
        .help(help ?? label)
    }
}

/// The Compact Essentials Cockpit row (W5) — the trunk's
/// top row (WorldScreen.kt:1122–1226): Voice, Quick, AO,
/// Tools, then the contextual pills (Recenter XR / Exit
/// Stereo only while stereo is on, Stand only while
/// seated, Beacon only while a beacon is set). The row
/// scrolls horizontally (the trunk's `Row` with
/// `horizontalScroll`); the Zen toggle stands alone
/// TopEnd in `MacWorldZenToggleView`, NOT in this row.
/// Live effects are closures the future world view wires:
/// Stand → the session's stand-up
/// (`GameControlSessionAdapter.standUp()` — base
/// `standUp()` exists, D-C347-12); Recenter → the XR
/// rig (no recenter call exists on macOS yet — the
/// closure is the seam, hidden while `stereoEnabled`
/// is false); Beacon → clears the beacon (no macOS
/// source yet — hidden while `beaconPresent` is false).
struct MacWorldEssentialsRow: View {
    @Binding var state: MacWorldCockpitState
    var onStandUp: () -> Void = {}
    var onClearBeacon: () -> Void = {}
    var onRecenterXR: () -> Void = {}
    var onExitStereo: () -> Void = {}

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                MacWorldCockpitChip(
                    label: "Voice",
                    active: state.voiceMixerOpen || state.voiceConnected,
                    identifier: "mac_world_voice_chip",
                    help: "Voice — opens the voice mixer."
                ) {
                    state.toggleVoiceMixer()
                }
                MacWorldCockpitChip(
                    label: "Quick",
                    active: state.drawers.isOpen(.quickPrefs),
                    identifier: "mac_world_quick_prefs_chip",
                    help: "Quick Prefs — opens the Quick Prefs drawer."
                ) {
                    state.toggleDrawer(.quickPrefs)
                }
                MacWorldCockpitChip(
                    label: state.aoChipLabel,
                    active: state.aoChipActive,
                    identifier: "mac_world_ao_chip",
                    help: "Animation Overrider — opens the AO drawer."
                ) {
                    state.toggleDrawer(.ao)
                }
                MacWorldCockpitChip(
                    label: "Tools",
                    active: state.toolsChipActive,
                    identifier: "mac_world_tools_menu_chip",
                    help: "World Tools — opens the tools menu."
                ) {
                    state.toggleDrawer(.toolsMenu)
                }
                if state.stereoEnabled {
                    MacWorldCockpitChip(
                        label: "Recenter XR",
                        active: true,
                        identifier: "mac_world_xr_recenter_chip",
                        help: "Recenter XR — recenters the XR view."
                    ) {
                        onRecenterXR()
                    }
                    MacWorldCockpitChip(
                        label: "Exit Stereo",
                        active: false,
                        identifier: "mac_world_xr_exit_chip",
                        help: "Exit Stereo — leaves the stereo preview."
                    ) {
                        onExitStereo()
                    }
                }
                if state.seated {
                    MacWorldCockpitChip(
                        label: "Stand",
                        active: true,
                        identifier: "mac_world_stand_up_chip",
                        help: "Stand — stands the avatar up."
                    ) {
                        onStandUp()
                    }
                }
                if state.beaconPresent {
                    MacWorldCockpitChip(
                        label: "Beacon",
                        active: true,
                        identifier: "mac_world_clear_beacon_chip",
                        help: "Beacon — clears the active beacon."
                    ) {
                        onClearBeacon()
                    }
                }
            }
        }
        .accessibilityIdentifier("mac_world_essentials_row")
    }
}

/// The 1-tap Zen 3D toggle, alone in the TopEnd corner
/// (W5, WorldScreen.kt:1230–1249): a filled tonal icon
/// button, 48 pt, fullscreen / fullscreen-exit icon.
/// macOS: SF Symbols `arrow.up.left.and.arrow.down.right`
/// (enter) / `arrow.down.right.and.arrow.up.left` (exit).
struct MacWorldZenToggleView: View {
    @Binding var state: MacWorldCockpitState

    var body: some View {
        Button {
            state.toggleZen()
        } label: {
            Image(systemName: state.zenOn
                  ? "arrow.down.right.and.arrow.up.left"
                  : "arrow.up.left.and.arrow.down.right")
                .font(.title3)
                .frame(minWidth: 48, minHeight: 48)
                .background(Color.secondary.opacity(0.18))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("mac_world_zen_toggle")
        .accessibilityLabel(state.zenOn ? "Exit Zen 3D mode" : "Enter Zen 3D mode")
        .help(state.zenOn ? "Exit Zen 3D mode" : "Enter Zen 3D mode")
    }
}

/// The "World Tools" menu (W5 + W8) — the trunk's
/// `ThemedToolPanel` (WorldScreen.kt:1959–2060): title
/// "World Tools", subtitle "Photo, Stats, Gestures,
/// Search, Camera & Tap Mode" (cycle 416), entries in a wrapping
/// grid (the macOS `FlowRow` — `LazyVGrid` with
/// adaptive columns), max 380 pt wide, TopStart, top
/// 112 pt (the mount geometry in `MacWorldDrawerMount`).
/// Selecting an entry calls `onSelect`; the future world
/// view opens the entry's target (or records the
/// unmounted reason — the entries never pretend).
/// Unmounted entries render disabled with their reason
/// as help (D-C347-11).
struct MacWorldToolsMenuView: View {
    /// The camera mode for the Camera chip label.
    var cameraMode: MacCameraMode?
    /// Quick-Touch state for the Quick-Touch chip label.
    var quickTouchOn: Bool = false
    /// Stats visible (compact strip or full monitor) for
    /// the Stats chip label/active state (cycle 416).
    var statsVisible: Bool = false
    /// Called when the Stats chip is clicked; the world
    /// view applies `toggleStatsChip()` + persists.
    var onToggleStats: () -> Void = {}
    /// RLVa enabled (the RLVa entry shows only then).
    var rlvaEnabled: Bool = false
    /// RLVa restriction count for the RLVa chip label.
    var rlvaRestrictionCount: Int = 0
    /// Developer mode (the Inspect 3D entry shows only
    /// then — false on macOS until a flag lands).
    var developerMode: Bool = false
    /// Called when an entry is tapped.
    var onSelect: (MacWorldTool) -> Void = { _ in }
    /// Called to close the menu.
    var onClose: () -> Void = {}

    private var visibleTools: [MacWorldTool] {
        MacWorldTool.allCases.filter { $0.isVisible(rlvaEnabled: rlvaEnabled, developerMode: developerMode) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("World Tools")
                        .font(.headline)
                    Text("Photo, Stats, Gestures, Search, Camera & Tap Mode")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close") { onClose() }
                    .accessibilityIdentifier("mac_world_tools_close")
                    .help("Close the World Tools menu.")
            }
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 120), spacing: 8)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(visibleTools, id: \.self) { tool in
                    MacWorldCockpitChip(
                        label: tool.label(
                            cameraMode: cameraMode,
                            quickTouchOn: quickTouchOn,
                            statsVisible: statsVisible,
                            rlvaRestrictionCount: rlvaRestrictionCount),
                        active: tool == .stats && statsVisible,
                        identifier: tool.accessibilityIdentifier,
                        help: tool == .stats
                            ? MacRenderStatsContract.statsChipHelp(statsVisible: statsVisible)
                            : tool.mountStatus.reason
                    ) {
                        if tool == .stats {
                            onToggleStats()
                        } else {
                            onSelect(tool)
                        }
                    }
                    .disabled(!tool.mountStatus.isMounted)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: MacWorldCockpit.toolsDrawerMaxWidthPt)
        .accessibilityIdentifier("world_tools_drawer")
    }
}

// MARK: - W6: the movement pad

/// The movement pad's model (W6) — the trunk's pad Box
/// state (WorldScreen.kt:1292–1382): the control style
/// and the joystick state. The style lives in the
/// cycle-338 `MacMovementControlStore` (per account);
/// this model observes it so a style change from ANY
/// path — the corner toggle here, or the QuickPrefs /
/// Settings pickers — resets the joystick state to
/// NEUTRAL first (the cycle-346 §10.5 stale-stick fix,
/// D-C347-5: the trunk resets only on the corner toggle;
/// the QuickPrefs path does NOT, and a stale stick keeps
/// driving `touchFwd` / `touchTurn` until the next
/// joystick touch. macOS resets on EVERY style change).
@MainActor
@Observable
final class MacWorldMovementPadModel {
    /// The control style, mirrored from the store.
    private(set) var style: MacMovementControlStyle
    /// The resolved joystick state (NEUTRAL when released
    /// or after a style change).
    private(set) var joystickState: MacJoystickState = .neutral

    @ObservationIgnored private let store: MacMovementControlStore
    @ObservationIgnored private var lastStyle: MacMovementControlStyle

    init(store: MacMovementControlStore) {
        self.store = store
        self.style = store.movementControlStyle
        self.lastStyle = store.movementControlStyle
        observeStoreStyle()
    }

    /// Mirror 643: the store migrated to @Observable in
    /// batch 618, so the old Combine `$movementControlStyle`
    /// publisher no longer exists (latent compile defect).
    /// Observation tracking re-registers after each change;
    /// only a real change resets the stick.
    private func observeStoreStyle() {
        withObservationTracking {
            _ = store.movementControlStyle
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let next = self.store.movementControlStyle
                if next != self.lastStyle {
                    self.lastStyle = next
                    self.style = next
                    self.joystickState = .neutral
                }
                self.observeStoreStyle()
            }
        }
    }

    /// Swap the control style (the corner toggle, and the
    /// only style-change path the pad itself offers):
    /// reset the joystick state to NEUTRAL FIRST, then
    /// persist the new style (the trunk's order,
    /// WorldScreen.kt:1351–1359). The store observation
    /// above is the backstop for changes made elsewhere.
    func setStyle(_ next: MacMovementControlStyle) {
        if joystickState != .neutral { joystickState = .neutral }
        lastStyle = next
        if style != next { style = next }
        store.updateStyle(next)
    }

    /// The next style (the corner toggle's target).
    var nextStyle: MacMovementControlStyle {
        style == .joystick ? .dpad : .joystick
    }

    /// Note a resolved joystick drag (the joystick view's
    /// `onStateChanged`).
    func noteJoystickState(_ state: MacJoystickState) {
        guard state != joystickState else { return }
        joystickState = state
    }

    /// Reset the joystick state to NEUTRAL (release /
    /// disappear also report NEUTRAL from the view).
    func resetJoystickState() {
        guard joystickState != .neutral else { return }
        joystickState = .neutral
    }
}

/// The movement pad (W6) — the trunk's BottomStart Box
/// (WorldScreen.kt:1292–1382): JOYSTICK mounts the
/// virtual touch joystick (136 pt); otherwise the DPad
/// column. A corner toggle (TopEnd of the pad Box)
/// swaps styles, resetting joystick state to NEUTRAL.
/// Pad padding is 12 pt (16 → 12 in this rework).
/// The pad dims to 0.45 alpha while hardware input is
/// active (keyboard / gamepad held — the trunk's
/// `padAlpha`); the world view feeds `hardwareActive`.
/// macOS: pointer-drag joystick (cycle 338), mouse
/// buttons for the DPad (D-C347-6).
struct MacWorldMovementPadView: View {
    var model: MacWorldMovementPadModel
    /// The resolved palette tokens for the joystick.
    var theme: MacResolvedTheme
    /// The joystick horizontal mode (TURN / STRAFE).
    var horizontalMode: MacJoystickHorizontalMode
    /// True while hardware input (keyboard / gamepad) is
    /// active — the pad dims to 0.45 (the trunk's
    /// `padAlpha`).
    var hardwareActive: Bool = false
    /// DPad press began (the adapter's `padPressBegan()` —
    /// records the W4 press start).
    var onPadPressBegan: () -> Void = {}
    /// DPad tap (the world view gates it through the
    /// adapter's `padTapShouldSuppress()` and applies a
    /// `MacWorldStepInput`-duration pulse when it fires).
    var onPadStepTap: (MacMovementPulseAction) -> Void = { _ in }
    /// DPad held state changed (the world view feeds it
    /// into `MacMovementSources` forward/back/turn).
    var onPadHeldChanged: (MacMovementPulseAction, Bool) -> Void = { _, _ in }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if model.style == .joystick {
                    MacVirtualJoystickView(
                        horizontalMode: horizontalMode,
                        theme: theme,
                        onStateChanged: { state in
                            model.noteJoystickState(state)
                        },
                        diameter: MacWorldCockpit.joystickDiameterPt
                    )
                } else {
                    MacWorldDPadColumnView(
                        onPressBegan: onPadPressBegan,
                        onStepTap: onPadStepTap,
                        onHeldChanged: onPadHeldChanged
                    )
                }
            }
            .padding(MacWorldCockpit.padPaddingPt)
            .opacity(hardwareActive ? 0.45 : 1)
            // The corner toggle (WorldScreen.kt:1351–1382):
            // swaps styles, resetting joystick state to
            // NEUTRAL first (the model owns the reset,
            // D-C347-5). JOYSTICK shows ControlCamera
            // ("Switch to D-Pad"), DPAD shows Gamepad
            // ("Switch to Touch Joystick"), 18 pt icons.
            Button {
                model.setStyle(model.nextStyle)
            } label: {
                Image(systemName: model.style == .joystick ? "camera" : "gamecontroller")
                    .font(.system(size: 18))
                    .frame(minWidth: 48, minHeight: 48)
                    .background(Color.secondary.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("mac_world_movement_style_toggle")
            .accessibilityLabel(model.style == .joystick ? "Switch to D-Pad" : "Switch to Touch Joystick")
            .help(model.style == .joystick ? "Switch to D-Pad" : "Switch to Touch Joystick")
        }
        .accessibilityIdentifier("mac_world_movement_pad")
    }
}

/// One DPad button — the trunk's `DirectionalPadButton`
/// (WorldScreen.kt:2130–2171) in macOS parameters: a
/// 48 pt button whose press is tracked with a simultaneous
/// zero-distance drag gesture (SwiftUI `Button` exposes
/// no press-down), reporting press-began, held changes,
/// and the tap. The W4 hold gate lives in the adapter
/// (`MacWorldMovementSessionAdapter.padTapShouldSuppress`)
/// — the world view consults it on `onStepTap`, so a
/// ≥ 220 ms hold moves continuously via `onHeldChanged`
/// and fires no extra step on release.
private struct MacWorldPadButton: View {
    var action: MacMovementPulseAction
    var systemImage: String
    var label: String
    var identifier: String
    var onPressBegan: () -> Void
    var onStepTap: (MacMovementPulseAction) -> Void
    var onHeldChanged: (MacMovementPulseAction, Bool) -> Void

    @State private var pressed = false

    var body: some View {
        Button {
            onStepTap(action)
        } label: {
            Image(systemName: systemImage)
                .font(.title2)
                .frame(width: 48, height: 48)
                .background(Color.secondary.opacity(0.18))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityLabel(label)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !pressed else { return }
                    pressed = true
                    onPressBegan()
                    onHeldChanged(action, true)
                }
                .onEnded { _ in
                    guard pressed else { return }
                    pressed = false
                    onHeldChanged(action, false)
                }
        )
    }
}

/// The DPad column (W6) — the trunk's `Column`
/// (WorldScreen.kt:1306–1350): Forward on top, Turn
/// Left / Turn Right flanking a 48 pt spacer, Back at
/// the bottom, 4 pt spacing, testTag `world_dpad`.
/// Tap steps are 350 ms (`MacWorldStepInput.nudgeMs`);
/// turn taps also orbit the camera 0.28 rad
/// (`MacWorldStepInput.turnStepRad`) — both applied by
/// the world view through the dispatch adapter.
struct MacWorldDPadColumnView: View {
    var onPressBegan: () -> Void = {}
    var onStepTap: (MacMovementPulseAction) -> Void = { _ in }
    var onHeldChanged: (MacMovementPulseAction, Bool) -> Void = { _, _ in }

    var body: some View {
        VStack(spacing: 4) {
            MacWorldPadButton(
                action: .moveForward,
                systemImage: "chevron.up",
                label: "Forward",
                identifier: "mac_world_move_forward",
                onPressBegan: onPressBegan,
                onStepTap: onStepTap,
                onHeldChanged: onHeldChanged
            )
            HStack(spacing: 4) {
                MacWorldPadButton(
                    action: .turnLeft,
                    systemImage: "chevron.left",
                    label: "Turn Left",
                    identifier: "mac_world_turn_left",
                    onPressBegan: onPressBegan,
                    onStepTap: onStepTap,
                    onHeldChanged: onHeldChanged
                )
                Spacer()
                    .frame(width: 48, height: 48)
                MacWorldPadButton(
                    action: .turnRight,
                    systemImage: "chevron.right",
                    label: "Turn Right",
                    identifier: "mac_world_turn_right",
                    onPressBegan: onPressBegan,
                    onStepTap: onStepTap,
                    onHeldChanged: onHeldChanged
                )
            }
            MacWorldPadButton(
                action: .moveBackward,
                systemImage: "chevron.down",
                label: "Back",
                identifier: "mac_world_move_back",
                onPressBegan: onPressBegan,
                onStepTap: onStepTap,
                onHeldChanged: onHeldChanged
            )
        }
        .accessibilityIdentifier("mac_world_dpad")
    }
}

// MARK: - W7: the bottom-end Cam/Hover cluster

/// The bottom-end cluster state (W7) — the trunk's
/// BottomEnd column (WorldScreen.kt:1385–1740) as pure
/// values: the Cam toggle collapses the zoom/hover area,
/// the Fly chip + Up/Down show only while flying, HUD
/// scale shows only while a HUD is displayed.
struct MacWorldCameraClusterState: Equatable {
    /// The Cam area is expanded (the trunk's
    /// `camControlsExpanded`).
    var camExpanded: Bool = false
    /// The hover popover is open (the trunk's
    /// `showHoverPopover`).
    var hoverPopoverVisible: Bool = false
    /// Flying (the trunk's `fly` — owned by the
    /// QuickPrefs Flight Mode toggle, D344-6; this
    /// state only reads it).
    var fly: Bool = false
    /// HUDs are worn (the trunk's `wornHuds.isNotEmpty()`
    /// — the HUD button shows only then; macOS: the HUD
    /// adapter's candidates are non-empty).
    var hudWorn: Bool = false
    /// A HUD is displayed (the trunk's
    /// `displayedHud != null` — the HUD scale row shows
    /// only then; macOS: the HUD adapter's
    /// `displayedRootLocalId != nil`).
    var hudDisplayed: Bool = false
    /// How many HUDs are worn (the trunk's single-HUD
    /// toggle vs multi-HUD menu branch).
    var wornHudCount: Int = 0
    /// Local hover height (m) — the trunk's
    /// `localHoverHeight`; macOS: the QuickPrefs
    /// adapter's `hoverHeight` (same value, B344-2
    /// stages the grid sync).
    var hoverHeight: Float = 0

    /// The Cam chip's selected state — verbatim
    /// (WorldScreen.kt:1645): selected while expanded
    /// OR while |hover| is set.
    var camChipSelected: Bool {
        camExpanded || abs(hoverHeight) > MacWorldCockpit.hoverSetThresholdMeters
    }

    /// The hover chip label — verbatim (WorldScreen.kt):
    /// `"Hover"` plain, or `"Hover +0.10m"` while set.
    var hoverChipLabel: String {
        abs(hoverHeight) > MacWorldCockpit.hoverSetThresholdMeters
            ? "Hover \(MacQuickPrefsStore.formatHoverHeight(hoverHeight))"
            : "Hover"
    }

    /// The hover chip's selected state — verbatim: the
    /// popover is open OR |hover| is set.
    var hoverChipSelected: Bool {
        hoverPopoverVisible || abs(hoverHeight) > MacWorldCockpit.hoverSetThresholdMeters
    }

    /// Zoom ± / hover chip live inside the expanded area.
    var expandedControlsVisible: Bool { camExpanded }

    /// Fly chip + Up/Down only while flying (verbatim).
    var flyControlsVisible: Bool { fly }

    /// HUD scale row only while a HUD is displayed
    /// (verbatim).
    var hudScaleVisible: Bool { hudDisplayed }

    /// HUD button only while HUDs are worn (verbatim).
    var hudButtonVisible: Bool { hudWorn }

    /// Toggle the Cam area (W7). Closing Cam hides the
    /// hover popover — verbatim (WorldScreen.kt:1649–
    /// 1652: `if (!next) showHoverPopover = false`).
    mutating func toggleCam() {
        let next = !camExpanded
        camExpanded = next
        if !next { hoverPopoverVisible = false }
    }

    /// Set the Cam area explicitly (same close rule).
    mutating func setCamExpanded(_ expanded: Bool) {
        camExpanded = expanded
        if !expanded { hoverPopoverVisible = false }
    }

    /// Toggle the hover popover (inside the expanded area).
    mutating func toggleHoverPopover() {
        hoverPopoverVisible.toggle()
    }

    /// Close the hover popover.
    mutating func closeHoverPopover() {
        hoverPopoverVisible = false
    }

    /// Set the fly state (the QuickPrefs toggle owns the
    /// change; turning fly off cancels the vertical step
    /// — the world view cancels the adapter's up step job,
    /// the trunk's `upStepJob?.cancel(); stepUp = 0`).
    mutating func setFly(_ flying: Bool) {
        fly = flying
    }
}

/// The bottom-end cluster view (W7) — the trunk's
/// BottomEnd column (WorldScreen.kt:1385–1740): HUD
/// scale row on top (only while a HUD is displayed),
/// Up/Down (only while flying), then the Cam / Fly /
/// HUD button row, with the expanded zoom + hover area
/// below it and the hover popover under that. All live
/// effects are closures the future world view wires:
/// zoom → the camera rig (`± CAMERA_ZOOM_STEP_METERS`,
/// `MacWorldStepInput.zoomStepMeters`); hover → the
/// QuickPrefs adapter's `setHoverHeight` (grid sync
/// staged, B344-2); fly → the QuickPrefs Flight Mode
/// toggle's target; HUD scale → the HUD adapter's
/// `setZoom` (step `HUD_SCALE_STEP`); HUD button →
/// single-HUD toggle / multi-HUD menu by `wornHudCount`.
struct MacWorldCameraClusterView: View {
    @Binding var state: MacWorldCameraClusterState
    /// Camera zoom step (m) — positive zooms OUT (the
    /// trunk's `renderer.cameraRig.zoom(+1.4)` on the
    /// zoom-out button, `zoom(-1.4)` on zoom-in).
    var onZoom: (Float) -> Void = { _ in }
    /// Hover height changed (m) — the world view passes
    /// it to the QuickPrefs adapter.
    var onHoverHeight: (Float) -> Void = { _ in }
    /// Fly toggled — the world view drives the flight
    /// toggle and cancels the vertical step when turning
    /// off.
    var onToggleFly: (Bool) -> Void = { _ in }
    /// HUD scale stepped by ±`HUD_SCALE_STEP` (the world
    /// view computes the new scale from the HUD
    /// adapter's `userScale`).
    var onHudScaleStep: (Float) -> Void = { _ in }
    /// Reset the HUD scale and position.
    var onResetHudLayout: () -> Void = {}
    /// HUD button tapped (single HUD: toggle display;
    /// multiple: open the picker menu).
    var onHudButton: () -> Void = {}
    /// Fly Up tapped — the world view applies the trunk's
    /// `pulseVerticalStep(1)` through the dispatch adapter.
    var onFlyUp: () -> Void = {}
    /// Fly Down tapped — the trunk's `pulseVerticalStep(-1)`.
    var onFlyDown: () -> Void = {}

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            if state.hudScaleVisible {
                HStack(spacing: 6) {
                    Button {
                        onHudScaleStep(-MacWorldCockpit.hudScaleStep)
                    } label: {
                        Image(systemName: "minus.magnifyingglass")
                            .frame(minWidth: 48, minHeight: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mac_world_hud_scale_down")
                    .accessibilityLabel("Decrease HUD scale")
                    .help("Decrease HUD scale")
                    Button {
                        onHudScaleStep(MacWorldCockpit.hudScaleStep)
                    } label: {
                        Image(systemName: "plus.magnifyingglass")
                            .frame(minWidth: 48, minHeight: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mac_world_hud_scale_up")
                    .accessibilityLabel("Increase HUD scale")
                    .help("Increase HUD scale")
                    Button {
                        onResetHudLayout()
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .frame(minWidth: 48, minHeight: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mac_world_hud_reset_layout")
                    .accessibilityLabel("Reset HUD scale and position")
                    .help("Reset HUD scale and position")
                }
            }
            if state.flyControlsVisible {
                HStack(spacing: 6) {
                    Button("Up") { onFlyUp() }
                        .frame(minHeight: 48)
                        .accessibilityIdentifier("mac_world_fly_up")
                        .help("Up — rise while flying.")
                    Button("Down") { onFlyDown() }
                        .frame(minHeight: 48)
                        .accessibilityIdentifier("mac_world_fly_down")
                        .help("Down — descend while flying.")
                }
            }
            HStack(spacing: 6) {
                MacWorldCockpitChip(
                    label: "Cam",
                    active: state.camChipSelected,
                    identifier: "mac_world_cam_controls_toggle",
                    help: "Cam — expand the camera and hover controls."
                ) {
                    state.toggleCam()
                }
                MacWorldCockpitChip(
                    label: "Fly",
                    active: state.fly,
                    identifier: "mac_world_fly_chip",
                    help: "Fly — toggles flight mode."
                ) {
                    let next = !state.fly
                    state.setFly(next)
                    onToggleFly(next)
                }
                if state.hudButtonVisible {
                    MacWorldCockpitChip(
                        label: "HUD",
                        active: state.hudDisplayed,
                        identifier: "mac_world_hud_button",
                        help: state.wornHudCount == 1
                            ? "HUD — show or hide the worn HUD."
                            : "HUD — pick which worn HUD to show."
                    ) {
                        onHudButton()
                    }
                }
            }
            if state.expandedControlsVisible {
                HStack(spacing: 6) {
                    MacWorldCockpitChip(
                        label: state.hoverChipLabel,
                        active: state.hoverChipSelected,
                        identifier: "mac_world_hover_chip",
                        help: "Hover Height — open the hover height popover."
                    ) {
                        state.toggleHoverPopover()
                    }
                    Button {
                        onZoom(MacWorldStepInput.zoomStepMeters)
                    } label: {
                        Image(systemName: "minus.magnifyingglass")
                            .frame(minWidth: 48, minHeight: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mac_world_zoom_out")
                    .accessibilityLabel("Zoom out")
                    .help("Zoom out")
                    Button {
                        onZoom(-MacWorldStepInput.zoomStepMeters)
                    } label: {
                        Image(systemName: "plus.magnifyingglass")
                            .frame(minWidth: 48, minHeight: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mac_world_zoom_in")
                    .accessibilityLabel("Zoom in")
                    .help("Zoom in")
                }
                if state.hoverPopoverVisible {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Hover Height · \(MacQuickPrefsStore.formatHoverHeight(state.hoverHeight))")
                                .font(.callout)
                                .fontWeight(.semibold)
                            Spacer()
                            Button {
                                state.closeHoverPopover()
                            } label: {
                                Image(systemName: "xmark")
                                    .frame(minWidth: 48, minHeight: 48)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("mac_world_hover_close")
                            .accessibilityLabel("Close hover height")
                        }
                        Slider(
                            value: Binding(
                                get: { state.hoverHeight },
                                set: { next in
                                    let snapped = MacQuickPrefsStore.snapSliderHoverHeight(next)
                                    state.hoverHeight = snapped
                                    onHoverHeight(snapped)
                                }
                            ),
                            in: MacWorldCockpit.hoverRangeMeters,
                            step: 0.01
                        )
                        .accessibilityIdentifier("mac_world_hover_slider")
                        HStack {
                            Button {
                                let next = MacQuickPrefsStore.clampHoverHeight(state.hoverHeight - MacWorldCockpit.hoverStepMeters)
                                state.hoverHeight = next
                                onHoverHeight(next)
                            } label: {
                                Image(systemName: "minus")
                                    .frame(minWidth: 48, minHeight: 48)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("mac_world_hover_minus")
                            .accessibilityLabel("Lower hover height")
                            Spacer()
                            Button {
                                let next = MacQuickPrefsStore.clampHoverHeight(state.hoverHeight + MacWorldCockpit.hoverStepMeters)
                                state.hoverHeight = next
                                onHoverHeight(next)
                            } label: {
                                Image(systemName: "plus")
                                    .frame(minWidth: 48, minHeight: 48)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("mac_world_hover_plus")
                            .accessibilityLabel("Raise hover height")
                        }
                    }
                    .padding(12)
                    .frame(minWidth: 240, maxWidth: 300)
                    .background(Color.secondary.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .accessibilityIdentifier("mac_world_hover_popover")
                }
            }
        }
        .accessibilityIdentifier("mac_world_camera_cluster")
    }
}

// MARK: - W9: chat-bar focus hand-off

/// The W9 focus rule, as a pure value — the trunk's
/// `WorldChatBar(onMessageSent = {
/// requestViewportFocus(clearComposeFocus = false) })`
/// (WorldScreen.kt:2078–2086). On send the chat bar
/// clears its own focus and calls `onMessageSent`; the
/// future world view wires that callback to
/// `MacWorldViewportFocusRequester.requestViewportFocus(
/// worldView:clearTextFocus: false, gates:)` (cycle 346,
/// W3). The hand-off fires ONLY for a send the adapter
/// made (`.sent` / `.consumedAsCommand` — the same cases
/// that clear the draft); a refusal keeps the text AND
/// the focus, so nothing typed is lost (the D126-O2-8
/// rule, extended to focus).
enum MacWorldChatBarSend {
    /// True when a send result hands focus back to the
    /// viewport (clear the composer's focus, then call
    /// `onMessageSent`).
    static func handsOffFocus(for result: MacDockedLocalChatSendResult) -> Bool {
        switch result {
        case .sent, .consumedAsCommand:
            return true
        case .refused:
            return false
        }
    }
}

// MARK: - Camera mode label

extension MacCameraMode {
    /// The mode's display label for the Tools menu's
    /// "Camera: <mode>" chip (the trunk's
    /// `camModeLabel`, from `renderer.cameraRig.mode
    /// .label`). Base `CameraMode` carries no label
    /// (read this cycle — `core/scene/Camera.kt:69`),
    /// and the trunk's label strings are an Android-side
    /// spelling, so the macOS labels are the plain mode
    /// names, not claimed as the trunk's strings.
    var label: String {
        switch self {
        case .thirdPerson: return "Third Person"
        case .mouselook: return "Mouselook"
        case .flycam: return "Flycam"
        case .orbit: return "Orbit"
        }
    }
}

// MARK: - Compact render-stats HUD toggle (mirror cycle 416)
//
// Android `b3e3f113` ("feat(viewer): add compact render
// stats HUD toggle to World Tools", parent `087c87c7`):
// `Prefs.showRenderStats` (key `show_render_stats`,
// default false), `ViewerHost.showRenderStats` +
// `setShowRenderStats`, the compact strip gated
// `else if (showRenderStats)` behind the full Performance
// Monitor overlay, a Stats chip in World Tools that also
// clears the perf monitor when turning stats off, and
// DeveloperSettings copy pointing at the Stats toggle.
//
// macOS translation (not a copy): mouse/keyboard chip in
// the World Tools menu (above), UserDefaults per machine
// behind one store seam (the LOD/Diagnostics precedent),
// Filament-on-Metal wording in help text. No live world
// view or renderer feeds strip numbers yet — the strip
// view renders caller-supplied lines only, and nothing
// here invents FPS/avatar/mesh values.

/// Pinned identifiers + copy from Android `b3e3f113`.
enum MacRenderStatsContract {
    /// Compact strip identifier (trunk testTag, verbatim).
    static let overlayIdentifier = "world_render_stats_overlay"
    /// Stats chip identifier (trunk testTag, verbatim).
    static let statsToggleChipIdentifier = "world_stats_toggle_chip"
    /// Prefs key (trunk `show_render_stats`, verbatim).
    static let showRenderStatsKey = "show_render_stats"
    /// Perf-monitor prefs key (trunk, verbatim).
    static let performanceMonitorKey = "performance_monitor_enabled"
    /// World Tools subtitle after cycle 416 (verbatim).
    static let worldToolsSubtitle =
        "Photo, Stats, Gestures, Search, Camera & Tap Mode"

    /// Stats chip help — macOS wording (Filament on
    /// Metal; the trunk says "Filament and OpenGL ES").
    static func statsChipHelp(statsVisible: Bool) -> String {
        statsVisible
            ? "Hide Filament render stats"
            : "Show Filament render stats"
    }

    /// Breadcrumb the trunk records on toggle
    /// (`ViewerHost.setShowRenderStats`).
    static func breadcrumb(shown: Bool) -> String {
        shown ? "Render stats HUD shown" : "Render stats HUD hidden"
    }
}

/// Which stats surface the world view shows — the trunk's
/// `if (perfMonitor) { full } else if (showRenderStats)
/// { compact }` precedence, as a pure value.
enum MacRenderStatsSurface: Equatable {
    case hidden
    case compactStrip
    case performanceMonitor

    static func resolve(showRenderStats: Bool,
                        performanceMonitorEnabled: Bool)
        -> MacRenderStatsSurface {
        if performanceMonitorEnabled { return .performanceMonitor }
        if showRenderStats { return .compactStrip }
        return .hidden
    }
}

/// DeveloperSettings Performance Monitor copy after
/// `b3e3f113` (verbatim strings; no DeveloperSettings
/// pane exists on macOS yet, so the copy is pinned here
/// for that pane rather than faked into another pane).
enum MacDeveloperSettingsPerfCopy {
    static let title = "Performance Monitor Overlay"
    static func subtitle(perfMonitorEnabled: Bool) -> String {
        perfMonitorEnabled
            ? "Live renderer & memory HUD enabled on World view"
            : "Uses World Tools Stats toggle (hidden by default)"
    }
    static func summary(perfMonitorEnabled: Bool) -> String {
        perfMonitorEnabled
            ? "Enabled — overlays real-time FPS, frame time (ms), drawn/culled object counts, VRAM budget usage, GPU skinning, and mipmap preloading on World view."
            : "Disabled — compact stats remain hidden unless turned on via World Tools → Stats."
    }
}

/// Owns the render-stats prefs: loads stored values
/// (both default false — hidden by default), persists
/// every change immediately. The macOS analogue of trunk
/// `Prefs` + `ViewerHost.setShowRenderStats` /
/// `setPerformanceMonitorEnabled`.
@Observable
final class MacRenderStatsStore {
    private(set) var showRenderStats: Bool
    private(set) var performanceMonitorEnabled: Bool
    /// Last trunk-style breadcrumb, for the bug reporter
    /// seam to drain; nil until the first toggle.
    private(set) var lastBreadcrumb: String?

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // bool(forKey:) is false when unset — the trunk
        // defaults (both false) with no registration.
        self.showRenderStats =
            defaults.bool(forKey: MacRenderStatsContract.showRenderStatsKey)
        self.performanceMonitorEnabled =
            defaults.bool(forKey: MacRenderStatsContract.performanceMonitorKey)
    }

    var statsVisible: Bool {
        showRenderStats || performanceMonitorEnabled
    }

    var surface: MacRenderStatsSurface {
        MacRenderStatsSurface.resolve(
            showRenderStats: showRenderStats,
            performanceMonitorEnabled: performanceMonitorEnabled)
    }

    func setShowRenderStats(_ enabled: Bool) {
        guard enabled != showRenderStats else { return }
        showRenderStats = enabled
        defaults.set(enabled,
                     forKey: MacRenderStatsContract.showRenderStatsKey)
        lastBreadcrumb =
            MacRenderStatsContract.breadcrumb(shown: enabled)
    }

    func setPerformanceMonitorEnabled(_ enabled: Bool) {
        guard enabled != performanceMonitorEnabled else { return }
        performanceMonitorEnabled = enabled
        defaults.set(enabled,
                     forKey: MacRenderStatsContract.performanceMonitorKey)
    }

    /// World Tools → Stats: off clears BOTH surfaces
    /// (compact + perf monitor), on sets only compact.
    func toggleStatsChip() {
        if statsVisible {
            setShowRenderStats(false)
            if performanceMonitorEnabled {
                setPerformanceMonitorEnabled(false)
            }
        } else {
            setShowRenderStats(true)
        }
    }
}

/// The compact render-stats strip — renders only while
/// the surface resolves to `.compactStrip` (the trunk's
/// `else if (showRenderStats)` gate), with caller-supplied
/// lines from the future Filament-on-Metal world view.
/// Empty lines render nothing; no values are invented.
struct MacRenderStatsStripView: View {
    var showRenderStats: Bool
    var performanceMonitorEnabled: Bool
    var lines: [String]

    var body: some View {
        if MacRenderStatsSurface.resolve(
            showRenderStats: showRenderStats,
            performanceMonitorEnabled: performanceMonitorEnabled)
            == .compactStrip && !lines.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(lines, id: \.self) { line in
                    Text(line)
                        .font(.caption.monospacedDigit())
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.secondary.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .accessibilityIdentifier(
                MacRenderStatsContract.overlayIdentifier)
        }
    }
}

/// Cycle-416 vectors, mirroring the trunk tests added in
/// `b3e3f113` (default-off + reload persistence, gated
/// strip + chip identifiers) plus the chip-clear rule.
enum MacRenderStatsTestVectors {
    static func checkAll() -> [String] {
        checkDefaultsAndPersistence()
            + checkSurfaceGate()
            + checkStatsChip()
            + checkCopyAndIdentifiers()
    }

    static func checkDefaultsAndPersistence() -> [String] {
        var f: [String] = []
        let suite = "linkpoint.cycle416.vectors"
        guard let defaults = UserDefaults(suiteName: suite) else {
            return ["vectors suite unavailable"]
        }
        defaults.removePersistentDomain(forName: suite)
        let store = MacRenderStatsStore(defaults: defaults)
        if store.showRenderStats {
            f.append("compact render stats must default off")
        }
        if store.performanceMonitorEnabled {
            f.append("performance monitor must default off")
        }
        store.setShowRenderStats(true)
        store.setPerformanceMonitorEnabled(true)
        let reloaded = MacRenderStatsStore(defaults: defaults)
        if !reloaded.showRenderStats
            || !reloaded.performanceMonitorEnabled {
            f.append("both prefs must persist across reload")
        }
        if store.lastBreadcrumb != "Render stats HUD shown" {
            f.append("shown breadcrumb mismatch")
        }
        defaults.removePersistentDomain(forName: suite)
        return f
    }

    static func checkSurfaceGate() -> [String] {
        var f: [String] = []
        let cases: [(Bool, Bool, MacRenderStatsSurface)] = [
            (false, false, .hidden),
            (true, false, .compactStrip),
            (false, true, .performanceMonitor),
            (true, true, .performanceMonitor),
        ]
        for (show, perf, want) in cases {
            let got = MacRenderStatsSurface.resolve(
                showRenderStats: show,
                performanceMonitorEnabled: perf)
            if got != want {
                f.append("surface gate \(show)/\(perf) != \(want)")
            }
        }
        return f
    }

    static func checkStatsChip() -> [String] {
        var f: [String] = []
        var state = MacWorldCockpitState()
        if state.statsVisible || state.toolsChipActive {
            f.append("stats must start hidden, Tools inactive")
        }
        state.toggleStatsChip()
        if !state.showRenderStats || state.performanceMonitorEnabled
            || !state.toolsChipActive {
            f.append("chip on must set compact only + Tools active")
        }
        if MacWorldTool.stats.label(statsVisible: true)
            != "Stats · ON" {
            f.append("chip label must read Stats · ON")
        }
        state.performanceMonitorEnabled = true
        state.toggleStatsChip()
        if state.showRenderStats || state.performanceMonitorEnabled {
            f.append("chip off must clear compact AND perf monitor")
        }
        if MacWorldTool.stats.label() != "Stats" {
            f.append("chip label must read Stats when off")
        }
        return f
    }

    static func checkCopyAndIdentifiers() -> [String] {
        var f: [String] = []
        if MacRenderStatsContract.overlayIdentifier
            != "world_render_stats_overlay" {
            f.append("overlay identifier mismatch")
        }
        if MacWorldTool.stats.accessibilityIdentifier
            != "world_stats_toggle_chip" {
            f.append("chip identifier mismatch")
        }
        if !MacWorldTool.stats.isVisible(
            rlvaEnabled: false, developerMode: false) {
            f.append("Stats chip must always show in World Tools")
        }
        if MacDeveloperSettingsPerfCopy.subtitle(
            perfMonitorEnabled: false)
            != "Uses World Tools Stats toggle (hidden by default)" {
            f.append("developer subtitle (off) mismatch")
        }
        if MacDeveloperSettingsPerfCopy.summary(
            perfMonitorEnabled: false)
            != "Disabled — compact stats remain hidden unless turned on via World Tools → Stats." {
            f.append("developer summary (off) mismatch")
        }
        return f
    }
}
