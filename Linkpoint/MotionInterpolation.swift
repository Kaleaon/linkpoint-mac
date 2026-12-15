import Foundation
import Observation
import simd
import SwiftUI

// MARK: - Movement prediction + remote interpolation (U-68, design §14) — macOS shell side
//
// A pure-Swift mirror of the Windows session-179 spec
// (`u68-motion-interpolation-spec.md`, §§0–14, 664 lines —
// read in full this cycle) + design §14 U-68 (:2284) + the
// session-340 survey. The spec is the authority; this file
// translates it into macOS parameters and never re-decides it.
//
// WHAT U-68 IS (spec §3, D-U68-1/D-U68-2): forward
// extrapolation (dead reckoning) from the last update, with a
// phase-out — NO snapshot buffer, NO render delay, NO
// client-side prediction of your own movement with server
// reconciliation. The §14 entry's shooter model is wrong for
// SL (K-U68-1); the survey passage corrects it and this file
// builds on the correction.
//
// THE FIVE SETTINGS (spec §2): shipped identically in
// official viewer 26.5 and Firestorm 7.2.5 `settings.xml` —
// presented under their viewer names, never renamed:
//   VelocityInterpolate               Toggle,  default 1 (ON)
//   PingInterpolate                   Toggle,  default 0 (OFF)
//   InterpolationTime                 seconds, default 3 (1 decimal)
//   InterpolationPhaseOut             seconds, default 1 (1 decimal)
//   RegionCrossingInterpolationTime   seconds, default 1 (1 decimal)
//
// THE INTENDED MAPPING (spec §3, D-U68-1 — load-bearing):
// Linden's code assigns the settings CROSSED
// (`llviewerobjectlist.cpp:841-854` — phase-out gets
// `InterpolationTime` (3), max gets `InterpolationPhaseOut`
// (1)), violating its own invariant
// ("sMaxUpdateInterpolationTime must be greater than
// sPhaseOutUpdateInterpolationTime", `llviewerobject.cpp:129`).
// Shipped viewers extrapolate at full strength for 3 s then
// stop dead; the gradual taper is dead code. Linkpoint
// implements the INTENDED mapping: full strength 0–1 s,
// tapering 1–3 s, hard stop > 3 s. The taper curve shape is
// the core claim's pin (O-U68-4) — this file asserts the
// phase BOUNDARIES only, never a curve.
//
// M2 SHIP SHAPE (spec §4, D-U68-4): all five rows VISIBLE and
// DISABLED in the Settings window GRAPHICS pane (MOTION
// SMOOTHING sub-section), showing the shipped defaults as
// display values only, with the honest line "Motion smoothing
// arrives with the 3D view (M3)." NO FILE IS WRITTEN in M2 —
// a disabled control that writes a settings file is a fake
// control (the voice-processing precedent, D-VPS). The
// per-account store below is the M3 SHAPE ONLY: the Settings
// pane in M2 never creates it, never calls `update`, never
// calls `save`. There is no SAVE CHANGES button in the macOS
// Settings window to claim anything with (SwiftUI Settings
// auto-apply); the disabled rows persist nothing.
//
// THE FRAME CONTRACT (spec §5, D-U68-7): one
// `lp_motion_tick()` per rendered frame, from the Filament
// render loop. The tick takes NO `now` argument — the core
// owns the clock (`animationNow()`, currently private; the
// public-accessor follow-up is O-U68-3, NOT this cycle). No
// Filament world view exists yet, so the seam here is
// `MacMotionFrameDriver`: the call site the world view's
// CVDisplayLink callback will drive. It counts frames and
// sends NOTHING — there is no tick to fake, no Timer, no
// default dt, no live tick claimed.
//
// THE TOGGLE DRIVES BOTH ENDS (spec §2, §8): flipping
// `VelocityInterpolate` sends a reliable
// `VelocityInterpolateOn`/`Off` message to the sim — BUT the
// sim-side send is gated on packet-capture verification
// (G-U68-5, O-U68-5); until that verification lands the
// toggle drives the client-side static only. This file says
// so and never pretends the message is proven.
//
// DIAGNOSTICS (spec §7): the TIME DILATION KPI card is a
// pointer only — NOT this chunk's to wire. No
// extrapolation-state readout is specified (D-U68-9).
//
// NO BASE SURFACE (this cycle): U-68 has no base-side
// landing — no U-68 surface in base commonMain, no queue home
// (G-U68-9), no WORK-QUEUE claim. The spec's §8 C-ABI names
// (2 getters + 6 actions, freeze 152 → 160 proposed-only)
// are PROPOSED ONLY; nothing in this file calls them.
// base-seed was NOT touched (U-63 in flight there,
// Windows-loop Session 2 flag blocks base-seed ops).
//
// macOS PARAMETERS (translation, never an iOS copy):
// - Mouse + keyboard input, multi-window resizable desktop
//   UI, menu bar, macOS entitlements/sandbox and
//   file-access conventions. The Settings surface is a pane
//   of the menu-bar Settings window (⌘,) — the iOS app has
//   no menu bar and no Settings window; its motion UI is a
//   Preferences screen instead.
// - Keyboard-first: Tab moves through the controls in order,
//   Return commits a typed value, Escape closes the Settings
//   window (standard macOS behaviour). Disabled rows are
//   skipped by Tab; nothing here is a touch target, there
//   are no safe areas, no sheets.
// - Per-account data lives in the app's Application Support
//   container — `~/Library/Application Support/Linkpoint/
//   Motion/<account>/` — created by the app itself, so no new
//   sandbox entitlement and no security-scoped bookmark is
//   needed. The directory name is sanitised the same way as
//   the macro (U-59), text-mode (U-60), voice-processing
//   (U-62) and recording-consent (U-67) stores, so an account
//   maps to the same directory name in all of them.
// - The frame callback is CVDisplayLink, not iOS's
//   CADisplayLink (see `LightFade.swift` — the fade piece's
//   frame-interval shape, reused here for the tick seam).
// - Types are the macOS tree's: `SIMD3<Float>` positions and
//   `Float` scalars (iOS uses `[Double]`).
//
// FIRST XCODE BUILD items: this file is Foundation + simd +
// SwiftUI only, no bridge — but the module name, the
// framework link, and every core-export spelling
// (`lp_motion_tick`, the §8 getters/actions) are
// TODO(first-Xcode-build) pins. Nothing here has compiled.
//
// Scope guards (spec §3 — enforced in the core, restated
// here so the shell never asks for an exception): never past
// the 3 s cap; never through a region crossing longer than
// `RegionCrossingInterpolationTime` (1 s); never move a
// selected object; never extrapolate a static object;
// attachments get angular velocity only; stop dead when the
// circuit is dead/blocked; Z clamped to land height for
// avatars / region max otherwise. Own-avatar prediction stays
// server-echo-only, ever (D-U68-8).

/// The one capabilities key for the whole section (spec §8,
/// D-U68-5 — the five settings live or die as one core
/// chunk). `false` in M2, `true` at the U-68 milestone with a
/// live session. Per-setting keys are not offered.
let macMotionInterpolationAvailable: Bool = false

/// Own-avatar position is NEVER client-predicted (spec §6,
/// D-U68-8). The server is authoritative about agent
/// position; the client is authoritative about camera
/// position and rotation. The agent position moves only on
/// the sim echo (`followOwnAvatar`, 0.01 m threshold); body
/// yaw still turns client-side with the next AgentUpdate.
let macOwnAvatarPositionPredicted: Bool = false

/// The physics timestep the velocity in an update is the
/// AVERAGE of (`llviewerobject.cpp`, survey F340.1): the
/// half-step correction in `predict` exists because the
/// received velocity is the average velocity of the last
/// physics timestep, not the final velocity.
let macPhysicsTimestep: Float = 1.0 / 45.0

/// The five interpolation settings as the macOS shell holds
/// them — field for field, default for default, under the
/// viewer names (spec §2). A pure value type: the predict /
/// ping-advance / phase math below is the spec's formula,
/// transliterated, with no session and no grid behind it.
struct MacMotionInterpolationSettings: Equatable {
    /// Extrapolate object motion from the last packet based
    /// on received velocity (viewer `VelocityInterpolate`,
    /// default 1 = ON). Disabling it also stops
    /// `llTargetOmega` wheels and spinners (spec §2 — the
    /// toggle's help line says so verbatim).
    var velocityInterpolate: Bool = true
    /// Extrapolate object position along the velocity vector
    /// based on ping delay (viewer `PingInterpolate`,
    /// default 0 = OFF). Never enabled silently.
    var pingInterpolate: Bool = false
    /// How long to extrapolate object motion after the last
    /// packet received, seconds (viewer `InterpolationTime`,
    /// default 3). The core's phase table, not this setting,
    /// is the authority on the stop: a user-entered 30 s
    /// still stops extrapolating at 3 s of silence.
    var interpolationTime: Double = 3
    /// Seconds to phase out interpolated motion (viewer
    /// `InterpolationPhaseOut`, default 1).
    var interpolationPhaseOut: Double = 1
    /// How long to extrapolate object motion after crossing
    /// regions, seconds (viewer
    /// `RegionCrossingInterpolationTime`, default 1).
    var regionCrossingInterpolationTime: Double = 1

    static let viewerDefaults = MacMotionInterpolationSettings()

    /// Shell-side validation (spec §2): each NumberBox
    /// accepts any finite, non-negative number. The shell
    /// invents no max — the official min/max/step are
    /// unpinned (G-U68-1) and the effective caps live in the
    /// core (§3 phase table).
    static func isValidNumber(_ value: Double) -> Bool {
        value.isFinite && value >= 0
    }

    /// Where the taper starts, seconds since the last update
    /// (spec §8): the core clamps the taper start to
    /// `min(phase_out, interpolation_time)` — a `phase_out`
    /// larger than `interpolation_time` does NOT resurrect
    /// the swap. With shipped defaults this is 1 s.
    var taperStartSeconds: Double {
        Swift.min(interpolationPhaseOut, interpolationTime)
    }

    /// The extrapolation phase at `secondsSinceUpdate`
    /// seconds since the last update (spec §3 phase table,
    /// T11): full strength up to the taper start, tapering
    /// until `interpolationTime`, hard stop at or after it.
    /// The taper curve shape between the boundaries is
    /// O-U68-4 — this asserts the boundaries only, never a
    /// curve, so there is deliberately no strength value
    /// between them here.
    func phase(atSecondsSinceUpdate t: Double) -> MacExtrapolationPhase {
        // The stopped check comes first: when the taper start
        // equals `interpolationTime` (a `phase_out` larger than
        // `interpolation_time`, clamped by `taperStartSeconds`),
        // t == interpolationTime must stop, not read full.
        if t >= interpolationTime { return .stopped }
        if t <= taperStartSeconds { return .full }
        return .tapering
    }

    /// True while any extrapolation is still running at
    /// `t` seconds since the last update (T14: no update for
    /// `interpolationTime` seconds → hard stop, no runaway).
    func isExtrapolating(atSecondsSinceUpdate t: Double) -> Bool {
        phase(atSecondsSinceUpdate: t) != .stopped
    }

    /// Forward extrapolation, one frame (survey F340.1,
    /// spec §10): `new_pos = pos + (vel + 0.5·(dt − 1/45)·
    /// accel)·dt`, `new_v = vel + accel·dt`, with `dt` the
    /// frame interval scaled by region time dilation. The
    /// half-step term is the discriminator: a naive
    /// `vel·dt + 0.5·accel·dt²` gives 2.5 for T2, not
    /// 2.488889.
    static func predict(
        position: SIMD3<Float>,
        velocity: SIMD3<Float>,
        acceleration: SIMD3<Float>,
        frameInterval: Float,
        timeDilation: Float
    ) -> (position: SIMD3<Float>, velocity: SIMD3<Float>) {
        let dt = frameInterval * timeDilation
        let halfStep = 0.5 * (dt - macPhysicsTimestep)
        let newPosition = position + (velocity + halfStep * acceleration) * dt
        let newVelocity = velocity + acceleration * dt
        return (newPosition, newVelocity)
    }

    /// Ping interpolation (survey F340.4, spec §10 T6–T8):
    /// advances a freshly received position by
    /// `velocity × 0.5 × dilation × (ping + one frame)` at
    /// apply time. OFF by default; a stationary object never
    /// moves (velocity 0 → advance 0). Dilation shrinks the
    /// advance even when the ping is longer (T7).
    static func pingAdvance(
        velocity: SIMD3<Float>,
        pingSeconds: Float,
        frameIntervalSeconds: Float,
        timeDilation: Float
    ) -> SIMD3<Float> {
        let delay = 0.5 * timeDilation * (pingSeconds + frameIntervalSeconds)
        return velocity * delay
    }

    /// Angular velocity keeps rotating while translation
    /// stops (spec §10 T9/T16 — the official code
    /// deliberately does not kill angular velocity on
    /// phase-out, `llviewerobject.cpp:2598` comment). An
    /// `llTargetOmega` spinner rotates `omega × dt` radians;
    /// disabling `VelocityInterpolate` stops it (spec §2).
    static func omegaRotation(
        omegaRadiansPerSecond: Float,
        seconds: Float
    ) -> Float {
        omegaRadiansPerSecond * seconds
    }

    /// The effective frame dt at a time dilation (spec §10
    /// T10): the frame interval scaled by dilation — the
    /// core's job per frame, never a fixed 1/60.
    static func effectiveFrameInterval(
        frameInterval: Float,
        timeDilation: Float
    ) -> Float {
        frameInterval * timeDilation
    }

    // MARK: - M3 file format (NOT written in M2)

    /// The core's file format, line for line (the U-62
    /// voice-processing / U-59 macro / U-60 text-mode v1
    /// pattern): the version header, then one `key=value`
    /// line per field, in the core's order. M3 SHAPE ONLY —
    /// no file is written in M2 (see the file header); the
    /// Settings pane never creates the store below.
    func serialize() -> String {
        """
        # linkpoint-motion-interpolation-settings v1
        velocity_interpolate=\(velocityInterpolate)
        ping_interpolate=\(pingInterpolate)
        interpolation_time=\(interpolationTime)
        interpolation_phase_out=\(interpolationPhaseOut)
        region_crossing_interpolation_time=\(regionCrossingInterpolationTime)
        """
    }

    /// Parses the v1 format with the core's tolerant rules:
    /// blank lines, `#` comments and unknown keys are
    /// ignored; a missing or unparseable value fails safe to
    /// its shipped default. A bad file can never silently
    /// disable interpolation or invent a longer extrapolation.
    static func parse(_ text: String) -> MacMotionInterpolationSettings {
        var velocity = viewerDefaults.velocityInterpolate
        var ping = viewerDefaults.pingInterpolate
        var time = viewerDefaults.interpolationTime
        var phaseOut = viewerDefaults.interpolationPhaseOut
        var crossing = viewerDefaults.regionCrossingInterpolationTime
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[line.startIndex..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "velocity_interpolate":
                if let parsed = parseBool(value) { velocity = parsed }
            case "ping_interpolate":
                if let parsed = parseBool(value) { ping = parsed }
            case "interpolation_time":
                if let parsed = Double(value), isValidNumber(parsed) { time = parsed }
            case "interpolation_phase_out":
                if let parsed = Double(value), isValidNumber(parsed) { phaseOut = parsed }
            case "region_crossing_interpolation_time":
                if let parsed = Double(value), isValidNumber(parsed) { crossing = parsed }
            default:
                continue
            }
        }
        return MacMotionInterpolationSettings(
            velocityInterpolate: velocity,
            pingInterpolate: ping,
            interpolationTime: time,
            interpolationPhaseOut: phaseOut,
            regionCrossingInterpolationTime: crossing)
    }

    /// "true"/"1" → true, "false"/"0" → false, anything else
    /// → nil (keep the default).
    private static func parseBool(_ value: String) -> Bool? {
        switch value.lowercased() {
        case "true", "1": return true
        case "false", "0": return false
        default: return nil
        }
    }
}

/// The extrapolation phase at a time since the last update
/// (spec §3 phase table). There is deliberately no strength
/// value on `.tapering`: the curve shape is O-U68-4, and the
/// shell asserts the boundaries only.
enum MacExtrapolationPhase: Equatable {
    /// Full strength (1.0): `t` at or before the taper start.
    case full
    /// Strictly decreasing (1.0 → 0) between the taper start
    /// and `interpolationTime`; curve shape unpinned (O-U68-4).
    case tapering
    /// Hard stop (0.0): at or after `interpolationTime`.
    case stopped
}

/// The scope guards (spec §3), as one pure predicate the
/// core's tick applies before extrapolating an object —
/// restated here so the shell never asks for an exception
/// and the vectors can pin the rule table (T15/T17–T19):
/// never move a selected object; never extrapolate a static
/// object; stop dead when the circuit is dead or blocked;
/// never extrapolate through a region crossing longer than
/// `RegionCrossingInterpolationTime`; never past the
/// `interpolationTime` cap. A zero-velocity update halts
/// extrapolation at once (T13) because `predict` with
/// velocity 0 and acceleration 0 displaces 0 — it needs no
/// separate guard, and none is invented here.
enum MacMotionExtrapolationGuards {
    static func allowsExtrapolation(
        settings: MacMotionInterpolationSettings,
        secondsSinceUpdate: Double,
        isSelected: Bool,
        isStatic: Bool,
        circuitDeadOrBlocked: Bool,
        secondsSinceRegionCrossing: Double?
    ) -> Bool {
        if isSelected { return false }
        if isStatic { return false }
        if circuitDeadOrBlocked { return false }
        if !settings.isExtrapolating(atSecondsSinceUpdate: secondsSinceUpdate) { return false }
        if let crossing = secondsSinceRegionCrossing,
           crossing > settings.regionCrossingInterpolationTime { return false }
        return true
    }
}

// MARK: - Persistence (per account, D56.5) — M3 SHAPE ONLY, NOT USED IN M2

/// Owns the motion-interpolation settings file for one
/// account: loads the stored settings (or the viewer defaults
/// when nothing is stored), persists every change in the v1
/// format. Settings are per-account, like the saved-account
/// profiles — they are NOT cleared on disconnect.
///
/// M2 WARNING: this store is the M3 shape, written and
/// vector-verified this cycle but NEVER INSTANTIATED in M2.
/// The Settings pane shows the shipped defaults as display
/// values only and calls nothing here — no file is written
/// until the U-68 milestone, when the section becomes live
/// and the shell persists the values in the shell settings
/// store + pushes them to the core once per login (the U-67
/// push pattern: once, always, even when default).
///
/// The store is deliberately file-based, not UserDefaults:
/// the settings file is a core-format file the user can read,
/// copy, or hand-edit. The directory is the app's Application
/// Support container (see the file header) — no entitlement,
/// no bookmark, no user-selected-file dance.
@MainActor
@Observable
final class MacMotionInterpolationSettingsStore {
    private(set) var settings: MacMotionInterpolationSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two
    /// accounts on one Mac keep separate settings.
    private(set) var account: String?

    @ObservationIgnored private var directory: URL?
    @ObservationIgnored private var settingsURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("motion-interpolation-settings.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            self.settings = MacMotionInterpolationSettings.parse(text)
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the
    /// login changes): reloads that account's file, or the
    /// viewer defaults when it has none. A nil account clears
    /// back to the defaults — another account's settings must
    /// never leak into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("motion-interpolation-settings.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            settings = MacMotionInterpolationSettings.parse(text)
        } else {
            settings = .viewerDefaults
        }
    }

    /// Replace the settings and persist them immediately.
    /// Called from the Settings window once the section is
    /// live (M3); the session adapter picks the new value up
    /// on the next apply. With no account (signed out) the
    /// value still updates in memory but is not written
    /// anywhere — there is no account to file it under.
    func update(_ newValue: MacMotionInterpolationSettings) {
        guard newValue != settings else { return }
        settings = newValue
        save()
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("Motion")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// Avatar names cannot contain a slash, but a directory
    /// name must never be built from unchecked input: strip
    /// path separators and control characters so the account
    /// can never escape its own Motion directory. Same
    /// sanitiser as the macro (U-59), text-mode (U-60),
    /// voice-processing (U-62) and recording-consent (U-67)
    /// stores — the stores must agree, so an account maps to
    /// the same directory name in all of them.
    static func sanitizedAccount(_ account: String) -> String {
        var name = ""
        name.reserveCapacity(account.count)
        for scalar in account.unicodeScalars {
            if scalar == "/" || scalar == "\\" || scalar.value < 0x20 {
                name.append("-")
            } else {
                name.unicodeScalars.append(scalar)
            }
        }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "unknown-account" : name
    }

    private func save() {
        guard let directory, let settingsURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try settings.serialize().write(
                to: settingsURL, atomically: true, encoding: .utf8)
        } catch {
            MacLog.e("motion", "could not save motion-interpolation settings \(settingsURL.path)", error: error)
        }
    }
}

// MARK: - Frame-contract seam (M3; the world view drives it)

/// The per-frame motion-tick seam (spec §5): one
/// `lp_motion_tick()` per rendered frame, from the Filament
/// render loop. No Filament world view exists yet, so this
/// driver is the call site the world view will drive — on
/// macOS its frame callback is a CVDisplayLink callback (the
/// same shape the fade piece uses for its frame interval in
/// `LightFade.swift`), not iOS's CADisplayLink.
///
/// THE CALL SITE, for the world view (do not call this from
/// anywhere else — one tick per rendered frame, never per
/// timer, never per event):
/// ```swift
/// // In the world view's CVDisplayLink callback, per frame:
/// motionDriver.noteFrameRendered()
/// // ...once the core export lands (O-U68-3 clock accessor
/// // + the §8 C-ABI claim), the same callback also fires:
/// // lp_motion_tick(session)   // NO `now` argument (D-U68-7)
/// ```
/// Until then this driver counts frames and sends NOTHING:
/// `ticksSent` stays 0, there is no Timer, no default dt, and
/// no live tick is faked. A paused tick loses nothing — the
/// tick recomputes from MotionState each frame, so when the
/// viewport is hidden or minimised no frame is rendered, no
/// tick is needed, and nothing is drawn from stale
/// predictions.
final class MacMotionFrameDriver {
    /// Frames the world view has rendered since the driver
    /// was created (or last reset). Incremented once per
    /// rendered frame by the CVDisplayLink callback.
    private(set) var framesRendered: Int = 0

    /// Ticks actually sent to the core. 0 until
    /// `lp_motion_tick` exists — this file never claims a
    /// tick was sent, because none can be.
    private(set) var ticksSent: Int = 0

    /// One rendered frame. Called once per frame by the
    /// world view's CVDisplayLink callback — and nowhere else.
    func noteFrameRendered() {
        framesRendered += 1
    }

    /// True while the core has no `lp_motion_tick` export to
    /// call (no U-68 surface in base yet, O-U68-3 open). While
    /// true, `noteFrameRendered` is the whole contract: count
    /// the frame, send nothing.
    var tickNotYetAvailable: Bool { true }

    /// Clear the frame count (logout / region change).
    func reset() {
        framesRendered = 0
    }
}

// MARK: - Settings UI (menu-bar Settings window GRAPHICS pane, keyboard-first)
//
// macOS parameters: this is the MOTION SMOOTHING sub-section
// of the GRAPHICS pane of the app's Settings window (opened
// from the menu bar, ⌘, — the iOS app has no menu bar and no
// Settings window; its motion UI is a Preferences screen
// instead). Mouse + keyboard first: Tab moves through the
// controls in order, Return commits a typed value, Escape
// closes the Settings window (standard macOS behaviour).
// Disabled rows are skipped by Tab; there are no touch
// targets, no safe areas, no sheets — a resizable desktop
// window pane, like the rest of the app's settings.
//
// M2 SHAPE (spec §4): every row is VISIBLE and DISABLED,
// showing the shipped defaults as display values only. The
// view takes NO store and has NO onChange: nothing here can
// write a file, stage a value, or claim a save — a disabled
// control that writes a settings file is a fake control.
// When the U-68 milestone lands, this view gains the store +
// onChange (the voice-processing pane's shape) and the rows
// become live.
//
// GRAPHICS PANE NOTE: the six renderer rows the Windows spec
// puts above this sub-section (Draw Distance / Quality /
// Framerate / Complexity / Shadows / Battery) do not exist on
// macOS yet — this sub-section is the GRAPHICS pane's first
// content, not a claim that the renderer rows landed. They
// arrive with the renderer prefs (M3); this section sits
// below them when they do.

struct MotionInterpolationSettingsView: View {
    /// The shipped defaults, as display values only — the
    /// view holds no store, writes no file, stages nothing.
    private let display = MacMotionInterpolationSettings.viewerDefaults

    var body: some View {
        Form {
            MotionSmoothingSettingsSections(display: display)
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 320)
    }
}

/// The motion-smoothing sections on their own, so the
/// Settings window's GRAPHICS tab can hold them below the
/// renderer rows in a single Form (mirror cycle 116: the
/// graphics-quality sections sit above these, the M3 note).
/// `MotionInterpolationSettingsView` above is the standalone
/// Form wrapper; the tab uses this struct directly.
struct MotionSmoothingSettingsSections: View {
    let display: MacMotionInterpolationSettings

    var body: some View {
        Section("Motion smoothing") {
            Toggle("VelocityInterpolate", isOn: .constant(display.velocityInterpolate))
                .disabled(true)
                .help("Turning this off also stops llTargetOmega wheels and spinners.")
            Toggle("PingInterpolate", isOn: .constant(display.pingInterpolate))
                .disabled(true)
                .help("The viewer's PingInterpolate (default off). Extrapolates object position along the velocity vector based on ping delay.")
            TextField("InterpolationTime", text: .constant(String(display.interpolationTime)))
                .disabled(true)
                .help("The viewer's InterpolationTime in seconds (default 3). How long to extrapolate object motion after the last packet received.")
            TextField("InterpolationPhaseOut", text: .constant(String(display.interpolationPhaseOut)))
                .disabled(true)
                .help("The viewer's InterpolationPhaseOut in seconds (default 1). Seconds to phase out interpolated motion.")
            TextField("RegionCrossingInterpolationTime", text: .constant(String(display.regionCrossingInterpolationTime)))
                .disabled(true)
                .help("The viewer's RegionCrossingInterpolationTime in seconds (default 1). How long to extrapolate object motion after crossing regions.")
            Text("Motion smoothing arrives with the 3D view (M3).")
                .font(.callout)
                .foregroundStyle(.secondary)
        }

        Section {
            Text("Display only in M2: these are the shipped viewer defaults (1 / 0 / 3 / 1 / 1). Nothing here is saved — no settings file is written until the 3D view lands — and the section reports motion_interpolation false until then. Own-avatar position is never predicted: the server is authoritative, the sim echo moves you.")
                .font(.caption)
                .foregroundStyle(.secondary)
        } footer: {
            Text("Forward extrapolation from the last update, tapering from 1 s and stopping at 3 s — the intended mapping, not the shipped viewers' crossed assignment. No snapshot buffer, no render delay.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
