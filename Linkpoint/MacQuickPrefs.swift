import Foundation

// MARK: - Quick Prefs models + store (mirror cycle 344)
//
// The QuickPrefsDrawer third of Android `a60b1d1c`
// ("feat(viewer): add new UI layout packs and movement
// preferences", v2.0.0.106), translated to macOS
// parameters: mouse + keyboard input, a resizable
// desktop panel window opened from the Window menu (and
// from the session screen's panel row — the Android
// cockpit-bar "Quick" chip, translated), keyboard-first
// Tab order, Escape closes the window — never an iOS
// copy, never an Android copy.
//
// Android source (re-verified this cycle from the
// `a60b1d1c` tree `ac97d8af`, 761 entries, not
// truncated — do not trust a recorded sha blindly):
// - `ui/QuickPrefsDrawer.kt`, blob
//   `ace465e8c94a054bada1262de3102aaa1a1e738a`
//   (16,047 B, 396 lines, read in full)
// - `data/Prefs.kt`, blob
//   `10a46f9e9f8f4fd48556c54624927d67a1461fd9`
//   (keys + clamps quoted below)
// - `ViewerHost.kt`, blob
//   `a545103611e0f825089b4340a1482bfd01ddaf7e`
//   (1,891 lines — the `set*` verbs + StateFlows)
// - trunk `core/ViewerSession.kt`, blob
//   `f43ea556c8de61372c75d2bcd7fb547f9c09f111`
//   (6,023 lines — the session verbs)
// - trunk `core/scene/CameraRig.kt`, blob
//   `31f529d42f2216c4e47ae8b30db077cb69d5a7ec`
//   (227 lines — rig defaults, reset, mouselook)
// - trunk `core/scene/AvatarComplexity.kt`, blob
//   `05bdf731c4611d7df037d141208caab36297a094`
//   (`DEFAULT_MAX_COMPLEXITY = 120_000`)
// - trunk `core/scene/Glow.kt`, blob
//   `7c0d2c02c84c05bb4d5cb6f7ed84fed8a7d9691b`
//   (`GLOW_DEFAULT = true`)
// - trunk `viewer/world/WorldRenderOptimization.kt`,
//   blob `4b2f03d21ea675273ce29983c30d0591addfbd35`
//   (draw distance 32..512, default 128)
// - Mount: `ui/WorldScreen.kt`, blob
//   `005e11213901af53a959f0ea54829bea25f1cc4b`
//   (2,180 lines) — the drawer is one
//   `ActiveWorldTool.QUICK_PREFS` panel inside the
//   world view, toggled by the cockpit-bar "Quick"
//   chip (`world_quick_prefs_chip`); `onClose`
//   returns the tool to `NONE`. No world view exists
//   on macOS yet, so the panel window IS the mount
//   now; embedding this view in the future world view
//   is the M3 follow-up, not claimed here.
//
// What the drawer surfaces, in Android order:
// Presence chips · Movement style + joystick axis
// chips (cycle 338 — reused, NOT redone here) ·
// Always Run · Flight Mode · Hover Height slider +
// Reset · Camera presets + Reset · Sky presets ·
// Draw Distance slider · Max Avatar Complexity
// slider · Glow / Bloom · Battery Saver (30 FPS).
//
// Decisions (D344-* — full list in
// `docs/MIRROR-CYCLE-344.md`):
// - D344-1 Mount: panel window `quick-prefs` (560×680)
//   + Window-menu entry (no shortcut — the 343
//   precedent; ⌃⌘Q is the system Lock Screen chord)
//   + "Quick Prefs" button in SessionView's panel row
//   (the cockpit "Quick" chip, translated). NOT
//   disabled without a session (the Upload Asset
//   precedent): the persisted prefs work signed out
//   and the live rows show their no-session state.
// - D344-2 Movement: driven through
//   `MacMovementControlStore` (cycle 338) — no new
//   keys, no duplication. The joystick-axis row shows
//   only for the joystick style, as on Android.
// - D344-3 Graphics: driven through
//   `MacGraphicsQualitySettingsStore` — one source of
//   truth with the Graphics pane. Draw distance uses
//   the drawer's 64..256 slider over the pref's
//   32..512 clamp (default 128); battery saver was
//   already persisted there; glow + max complexity
//   are NEW stored fields on that settings struct
//   this cycle (keys `glow_on`, default true, and
//   `max_avatar_complexity`, default 120_000, clamp
//   20_000..350_000 — the trunk's key names verbatim
//   under the store's own prefix), so the drawer's
//   writes and the Graphics pane's preset matching
//   finally see the same values.
// - D344-4 Presence: driven through
//   `MacPresenceSessionAdapter` (cycle 343) — no new
//   presence code.
// - D344-5 Always Run: session state only, NO
//   persisted key — Android's `Prefs.kt` has none
//   either (the trunk keeps it in a
//   `MutableStateFlow(false)` on the session and
//   sends `SetAlwaysRun` Low 88 when connected).
//   The adapter holds it per login and stages the
//   send; inventing a key would diverge from the
//   trunk for no benefit.
// - D344-6 Flight Mode: the row is present but
//   DISABLED with its reason ("needs the 3D world
//   view (M3)") — Android's `onToggleFly` drives a
//   live `fly` state + step jobs in WorldScreen and
//   there is no macOS target for it yet. A toggle
//   that pretended to fly would be faked behaviour
//   (the CameraFloater Mouselook-button precedent).
// - D344-7 Hover height: per-account key
//   `avatar_hover_z_<sanitized-account>` (the
//   movement D-JOY-7 pattern — the trunk keys per
//   avatar UUID, `avatar_hover_z_<UUID>`; macOS
//   files per account, the established translation).
//   Default 0, coerce ±0.50, slider snap <0.015→0,
//   Reset enabled while |h| > 0.004, format "%+.2f m"
//   — all verbatim from the drawer + `Prefs.kt`
//   (`avatarHoverHeight` :553-556) + `ViewerHost`
//   (`setLocalHoverHeight`, coerce ±0.5, <0.004→0).
// - D344-8 Camera presets: `MacQuickCameraRig`
//   mirrors Android `CameraRig`'s orbit fields
//   verbatim (defaults yaw 0 / pitch 0.32 / distance
//   7.5 / fov 60; `resetToDefault` ORBIT + 7.5 +
//   0.32, yaw untouched without an avatar yaw;
//   `toggleMouselook` with the exact clamps) and the
//   five presets carry the drawer's exact numbers
//   (Rear 0.28/6.5, Front yaw+π/0.14/3.8, Side
//   yaw+π/2/0.18/4.6, Overhead 1.15/12.0, Mouselook
//   = toggle). The live drive (rig → `MacCameraState`
//   via the avatar position) is the M3 follow-up:
//   `MacCameraState` is absolute position/rotation,
//   not orbit yaw/pitch/distance, so no honest
//   mapping exists until the world view supplies an
//   avatar position. The rig request is stored in
//   the adapter and shown in the window.
// - D344-9 Sky presets: the five value sets verbatim
//   from the drawer (below); Region = clear. The
//   values ARE the preset — no `buildPhototoolsSky`
//   port is needed; the adapter maps them onto base
//   `Sky`/`Water` when the fixed-environment verbs
//   land (B344-3). Base HAS `Env.DEFAULT_SKY` +
//   `Env.DEFAULT_WATER` (`env/Environment.kt:37-44`)
//   but no fixed-environment verb to receive them.
// - D344-10 Base gaps (stated, not faked — the
//   adapter stages every one): B344-1 SetAlwaysRun
//   verb, B344-2 hover verb (`setLocalHoverHeight` +
//   `VisualParams.IDX_HOVER` sync), B344-3
//   fixed-environment verbs (`setFixedEnvironment` /
//   `clearFixedEnvironment`). Base `ViewerSession.kt`
//   (6,147 lines, local base-seed `c7a163f2`) has
//   ZERO hits for any of them — and for `setPresence`
//   / `presenceConfig` too (the cycle-343 finding).
//   The trunk's session has all of them
//   (`f43ea556…` :setFixedEnvironment,
//   :clearFixedEnvironment, :setAlwaysRun,
//   :setPresence, :setLocalHoverHeight).
// - D344-11 Active sky / camera preset selections are
//   in-memory only, like Android's `remember` —
//   closing the window forgets which chip was lit,
//   exactly as the drawer does.
// - D344-12 Keyboard: native controls, Tab order
//   automatic; Return activates the focused control;
//   Escape closes the window (`.onExitCommand` in
//   the view). No custom key handling beyond that
//   (the Settings-pane precedent).

// MARK: - Sky presets (drawer values, verbatim)

// One EEP sky preset: the numbers
// `applyQuickSkyPreset` passes to `buildPhototoolsSky`
// (base `Env.DEFAULT_SKY`, water `Env.DEFAULT_WATER`)
// — azimuth / elevation in degrees, RGB triples,
// haze horizon, star brightness. `region` carries no
// values: it clears the fixed environment back to the
// region sky.
struct MacQuickSkyPresetValues: Equatable {
    var azimuthDeg: Double
    var elevationDeg: Double
    var sunlight: (Double, Double, Double)
    var ambient: (Double, Double, Double)
    var blueHorizon: (Double, Double, Double)
    var blueDensity: (Double, Double, Double)
    var hazeHorizon: Double
    var starBrightness: Double

    // Tuples are not Equatable by synthesis — compare
    // field by field so the struct stays Equatable.
    static func == (lhs: MacQuickSkyPresetValues, rhs: MacQuickSkyPresetValues) -> Bool {
        lhs.azimuthDeg == rhs.azimuthDeg
            && lhs.elevationDeg == rhs.elevationDeg
            && lhs.sunlight.0 == rhs.sunlight.0 && lhs.sunlight.1 == rhs.sunlight.1 && lhs.sunlight.2 == rhs.sunlight.2
            && lhs.ambient.0 == rhs.ambient.0 && lhs.ambient.1 == rhs.ambient.1 && lhs.ambient.2 == rhs.ambient.2
            && lhs.blueHorizon.0 == rhs.blueHorizon.0 && lhs.blueHorizon.1 == rhs.blueHorizon.1 && lhs.blueHorizon.2 == rhs.blueHorizon.2
            && lhs.blueDensity.0 == rhs.blueDensity.0 && lhs.blueDensity.1 == rhs.blueDensity.1 && lhs.blueDensity.2 == rhs.blueDensity.2
            && lhs.hazeHorizon == rhs.hazeHorizon
            && lhs.starBrightness == rhs.starBrightness
    }
}

enum MacQuickSkyPreset: String, CaseIterable, Equatable {
    case region = "Region"
    case midday = "Midday"
    case portrait = "Portrait"
    case sunset = "Sunset"
    case midnight = "Midnight"

    var label: String { rawValue }

    /// The drawer's values for this preset, or nil for
    /// Region (clear — `clearFixedEnvironment`).
    var values: MacQuickSkyPresetValues? {
        switch self {
        case .region:
            return nil
        case .midday:
            // azimuth 20°, elevation 76°, sunlight
            // (0.95, 0.96, 1.0), ambient (0.32, 0.34,
            // 0.38), blue horizon (0.45, 0.56, 0.78),
            // blue density (0.22, 0.48, 0.84), haze
            // 0.14, stars 0.0.
            return MacQuickSkyPresetValues(
                azimuthDeg: 20.0, elevationDeg: 76.0,
                sunlight: (0.95, 0.96, 1.0),
                ambient: (0.32, 0.34, 0.38),
                blueHorizon: (0.45, 0.56, 0.78),
                blueDensity: (0.22, 0.48, 0.84),
                hazeHorizon: 0.14, starBrightness: 0.0)
        case .portrait:
            // The drawer's CalWL-inspired portrait sky
            // (`buildPortraitCalWlSky`): azimuth 42°,
            // elevation 52°, sunlight (0.92, 0.91,
            // 0.90), ambient (0.56, 0.56, 0.58), blue
            // horizon (0.62, 0.72, 0.86), blue density
            // (0.28, 0.46, 0.72), haze 0.12, stars 0.0.
            return MacQuickSkyPresetValues(
                azimuthDeg: 42.0, elevationDeg: 52.0,
                sunlight: (0.92, 0.91, 0.90),
                ambient: (0.56, 0.56, 0.58),
                blueHorizon: (0.62, 0.72, 0.86),
                blueDensity: (0.28, 0.46, 0.72),
                hazeHorizon: 0.12, starBrightness: 0.0)
        case .sunset:
            // azimuth 265°, elevation 6°, sunlight
            // (0.98, 0.44, 0.24), ambient (0.22, 0.16,
            // 0.22), blue horizon (0.84, 0.34, 0.28),
            // blue density (0.22, 0.24, 0.48), haze
            // 0.46, stars 120.0.
            return MacQuickSkyPresetValues(
                azimuthDeg: 265.0, elevationDeg: 6.0,
                sunlight: (0.98, 0.44, 0.24),
                ambient: (0.22, 0.16, 0.22),
                blueHorizon: (0.84, 0.34, 0.28),
                blueDensity: (0.22, 0.24, 0.48),
                hazeHorizon: 0.46, starBrightness: 120.0)
        case .midnight:
            // azimuth 180°, elevation −28°, sunlight
            // (0.08, 0.10, 0.16), ambient (0.08, 0.10,
            // 0.16), blue horizon (0.06, 0.09, 0.18),
            // blue density (0.04, 0.07, 0.16), haze
            // 0.20, stars 500.0.
            return MacQuickSkyPresetValues(
                azimuthDeg: 180.0, elevationDeg: -28.0,
                sunlight: (0.08, 0.10, 0.16),
                ambient: (0.08, 0.10, 0.16),
                blueHorizon: (0.06, 0.09, 0.18),
                blueDensity: (0.04, 0.07, 0.16),
                hazeHorizon: 0.20, starBrightness: 500.0)
        }
    }
}

// MARK: - Camera presets + rig (drawer values, verbatim)

/// The drawer's five camera presets. The numbers are
/// `applyQuickCameraPreset`'s, applied to
/// `MacQuickCameraRig` below.
enum MacQuickCameraPreset: String, CaseIterable, Equatable {
    case rear = "Rear"
    case front = "Front"
    case side = "Side"
    case overhead = "Overhead"
    case mouselook = "Mouselook"

    var label: String { rawValue }
}

/// The orbit camera mode — Android `CameraMode`
/// (`CameraRig.kt:8-17`): ORBIT / MOUSELOOK / FOCUS /
/// FREE_PAN. Only ORBIT and MOUSELOOK are reachable
/// from the Quick Prefs presets; FOCUS / FREE_PAN
/// exist so the rig can hold whatever the world view
/// later sets without losing the mode.
enum MacQuickCameraMode: String, Equatable {
    case orbit = "Orbit"
    case mouselook = "Mouselook"
    case focus = "Focus"
    case freePan = "Free Pan"
}

/// The orbit rig — Android `CameraRig` (`CameraRig.kt`)
/// transliterated to a pure-Swift value: mode, yaw,
/// pitch, distance, fov. The resolve math that turns
/// these into a `MacCameraState` (absolute position /
/// rotation) needs the avatar position, so it lives
/// with the world view (M3); this struct is the
/// request the Quick Prefs window stores and shows.
struct MacQuickCameraRig: Equatable {
    var mode: MacQuickCameraMode = .orbit
    var yaw: Float = 0
    var pitch: Float = 0.32
    var distance: Float = 7.5
    var fovDegrees: Float = 60

    /// The trunk's defaults (`CameraRig.kt`: yaw 0,
    /// pitch 0.32, distance 7.5, fov 60).
    static let viewerDefault = MacQuickCameraRig()

    /// `resetToDefault` (`CameraRig.kt:134-141`):
    /// ORBIT, distance 7.5, pitch 0.32; yaw untouched
    /// unless an avatar yaw is given.
    mutating func resetToDefault(avatarYaw: Float? = nil) {
        mode = .orbit
        distance = 7.5
        pitch = 0.32
        if let avatarYaw { yaw = avatarYaw }
    }

    /// `toggleMouselook` (PR #324, cycle 504):
    /// crossing the mouselook boundary negates pitch
    /// (orbit 0.32 and mouselook -0.32 both look down)
    /// with the asymmetric clamps — MOUSELOOK → ORBIT
    /// clamp(-pitch, −0.45, 1.42) and distance ≥ 4.5;
    /// entering clamp(-pitch, −1.2, 1.2).
    mutating func toggleMouselook() {
        pitch = MacMouselookPitch504.transitionPitch(
            fromMouselook: mode == .mouselook,
            toMouselook: mode != .mouselook, pitch: pitch)
        if mode == .mouselook {
            mode = .orbit
            distance = max(distance, 4.5)
        } else {
            mode = .mouselook
        }
    }

    /// `applyQuickCameraPreset` (`QuickPrefsDrawer.kt`):
    /// Rear = ORBIT 0.28 / 6.5; Front = ORBIT, yaw
    /// +π, 0.14 / 3.8; Side = ORBIT, yaw +π/2,
    /// 0.18 / 4.6; Overhead = ORBIT 1.15 / 12.0;
    /// Mouselook = toggle. Yaw deltas accumulate, as
    /// on Android (tapping Front twice turns twice).
    mutating func applyPreset(_ preset: MacQuickCameraPreset) {
        switch preset {
        case .rear:
            mode = .orbit
            pitch = 0.28
            distance = 6.5
        case .front:
            mode = .orbit
            yaw += Float.pi
            pitch = 0.14
            distance = 3.8
        case .side:
            mode = .orbit
            yaw += Float.pi / 2
            pitch = 0.18
            distance = 4.6
        case .overhead:
            mode = .orbit
            pitch = 1.15
            distance = 12.0
        case .mouselook:
            toggleMouselook()
        }
    }

    /// One-line read-out for the window ("Orbit ·
    /// pitch 0.28 · 6.5 m").
    var summary: String {
        String(format: "%@ · pitch %.2f · %.1f m", mode.rawValue, pitch, distance)
    }
}

// MARK: - Hover height persistence (D344-7)

/// The hover-height half of the drawer, persistence
/// only — the live value lives in
/// `MacQuickPrefsSessionAdapter`. Home: UserDefaults,
/// key `avatar_hover_z_<sanitized-account>` (the
/// trunk's base key `avatar_hover_z_<UUID>` +
/// the macOS per-account suffix, D-JOY-7 pattern).
/// Signed out there is no account to file under, so
/// load returns the viewer default and save writes
/// nothing (the movement-store rule).
enum MacQuickPrefsStore {
    static let defaultHoverHeight: Float = 0

    static func key(account: String?) -> String? {
        guard let account else { return nil }
        return "avatar_hover_z_\(MacAccessibilitySettingsStore.sanitizedAccount(account))"
    }

    static func loadHoverHeight(account: String?, defaults: UserDefaults = .standard) -> Float {
        guard let key = key(account: account) else { return defaultHoverHeight }
        guard defaults.object(forKey: key) != nil else { return defaultHoverHeight }
        return clampHoverHeight(defaults.float(forKey: key))
    }

    static func saveHoverHeight(_ value: Float, account: String?, defaults: UserDefaults = .standard) {
        guard let key = key(account: account) else { return }
        defaults.set(clampHoverHeight(value), forKey: key)
    }

    /// The trunk's coerce (`ViewerHost.setLocalHoverHeight`):
    /// ±0.50, and anything under 0.004 in magnitude is 0.
    static func clampHoverHeight(_ value: Float) -> Float {
        let clamped = min(max(value, -0.5), 0.5)
        return abs(clamped) < 0.004 ? 0 : clamped
    }

    /// The drawer's slider snap (`onValueChange`): a
    /// dragged value under 0.015 in magnitude snaps to 0
    /// before it reaches the host.
    static func snapSliderHoverHeight(_ value: Float) -> Float {
        abs(value) < 0.015 ? 0 : value
    }

    /// The drawer's Reset-button enable rule.
    static func hoverResetEnabled(_ value: Float) -> Bool {
        abs(value) > 0.004
    }

    /// The drawer's hover label ("%+.2f m").
    static func formatHoverHeight(_ value: Float) -> String {
        String(format: "%+.2f m", value)
    }

    /// The drawer's Max Avatar Complexity slider rule
    /// (`Prefs.kt:224-227`): snap to a 5,000 step,
    /// clamp 20,000..350,000, format "120k ARC".
    static func snapAvatarComplexity(_ value: Float) -> Int {
        let stepped = (value / 5_000).rounded() * 5_000
        return Int(min(max(stepped, 20_000), 350_000))
    }

    static func formatAvatarComplexity(_ value: Int) -> String {
        "\(Int((Float(value) / 1_000).rounded()))k ARC"
    }

    /// The drawer's Draw Distance slider range
    /// (64..256 m) — the pref itself clamps wider
    /// (32..512, default 128) via
    /// `MacWorldRenderOptimization`.
    static let drawerDrawDistanceRange: ClosedRange<Float> = 64...256
}
