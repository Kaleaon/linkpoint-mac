import Foundation
import LinkpointBase
import Observation

// MARK: - FIRST XCODE BUILD: confirm the base export spellings
//
// This file is the ONLY place (besides the Quick Prefs
// view, which touches no framework) that wires Quick
// Prefs to a live session. It is written against the
// standard Kotlin/Native Obj-C export shapes for the
// base symbols named below — but unlike the presence
// adapter, whose `startAnimation` / `stopAnimation`
// pair already exists in base, the Quick Prefs live
// verbs do NOT exist in base yet (B344-1..B344-3
// below), so this adapter STAGES every session effect
// and says so in its status line. It never sends a
// packet, never calls a session verb that does not
// exist, and never claims a live effect it did not
// perform. When the base verbs land, this file is the
// port: `attach` gains the apply calls and the status
// lines drop the staging notes. No Xcode on this VM;
// base Apple targets UNVERIFIED.
//
// Base gaps (linkpoint-base remote `f251ca87`,
// local base-seed `c7a163f2`, `ViewerSession.kt`
// 6,147 lines — zero hits for any of these):
// - B344-1 SetAlwaysRun: the trunk's
//   `ViewerSession.setAlwaysRun` sends
//   `Messages.setAlwaysRun` (Low 88) when connected.
//   Base has no `alwaysRun`, no `setAlwaysRun`, and
//   no AlwaysRun message builder.
// - B344-2 Hover: the trunk's
//   `ViewerSession.setLocalHoverHeight(zMeters,
//   syncToGrid)` writes the scene hover and syncs
//   `VisualParams.IDX_HOVER` to the grid. Base has
//   no hover verb and no scene hover setter to call.
// - B344-3 Fixed environment: the trunk's
//   `ViewerSession.setFixedEnvironment(sky, water,
//   sourceAssetId)` / `clearFixedEnvironment()`
//   (`RegionEnvironment.fixed` + `EnvironmentSelection
//   .LOCAL` / `.REGION`). Base HAS `Env.DEFAULT_SKY`
//   + `Env.DEFAULT_WATER` but no fixed-environment
//   verb to receive them and no environment-selection
//   state to drive.
// The session-cycle attach call site is specified,
// not faked: no live session exists in this shell yet
// (the cycle-1 note), so no attach call site exists
// for ANY adapter in this tree yet; the session cycle
// calls `attach(session:)` once a `ViewerSession`
// exists, as it does for the presence adapter.

// MARK: - Session adapter (D344-5, D344-7, D344-8, D344-9)

/// Owns the Quick Prefs live state: Always Run,
/// hover height, the active sky + camera presets and
/// the camera rig request. The persisted prefs it
/// reads (hover) come from `MacQuickPrefsStore`; the
/// movement + graphics + presence rows are owned by
/// their own stores/adapters and the view drives
/// those directly — this adapter never duplicates
/// them. Signed out it holds the viewer defaults;
/// `setAccount` re-seeds the hover from the new
/// account and resets the per-login state (Always
/// Run false, Region sky, Rear camera, default rig),
/// exactly as a fresh trunk login does.
@MainActor
@Observable
final class MacQuickPrefsSessionAdapter {
    /// Always Run — the trunk's `session.alwaysRun`
    /// (default false per login). Session state only:
    /// no persisted key, on either platform (D344-5).
    private(set) var alwaysRun: Bool = false
    /// Local hover height in metres (±0.50, default 0).
    /// Seeded from `MacQuickPrefsStore` on
    /// `setAccount`; persisted on every change.
    private(set) var hoverHeight: Float = 0
    /// The active sky preset (in-memory only, like
    /// Android's `remember` — D344-11).
    private(set) var activeSkyPreset: MacQuickSkyPreset = .region
    /// The active camera preset (in-memory only).
    private(set) var activeCameraPreset: MacQuickCameraPreset = .rear
    /// The orbit rig request (D344-8): the values a
    /// preset applied, shown in the window and driven
    /// into the live camera once the 3D view lands.
    private(set) var rig: MacQuickCameraRig = .viewerDefault
    /// True while a live session is attached. The
    /// views read "Not connected" until the session
    /// cycle attaches one; the persisted prefs still
    /// work without a session (the LOD precedent).
    private(set) var isAttached: Bool = false
    /// One-line status for the window subtitle: what
    /// the last action did, and what is still staged
    /// on a missing base verb. Plain words, never a
    /// stack trace.
    private(set) var statusLine: String = "Not connected — Quick Prefs save on this Mac and apply on connect."
    /// The last apply failure, in plain words, or nil
    /// when the last action succeeded.
    private(set) var lastError: String?

    /// The account these prefs belong to (full name,
    /// e.g. "Linkpoint Tester").
    private(set) var account: String?

    @ObservationIgnored private var defaults: UserDefaults
    @ObservationIgnored private var session: LinkpointBase.ViewerSession?

    init(account: String? = nil, defaults: UserDefaults = .standard) {
        self.account = account
        self.defaults = defaults
        self.hoverHeight = MacQuickPrefsStore.loadHoverHeight(account: account, defaults: defaults)
    }

    /// Point the adapter at another account (called
    /// when the login changes): reload that account's
    /// hover, reset the per-login state (Always Run,
    /// sky, camera, rig) to the viewer defaults.
    /// A nil account clears back to the defaults —
    /// another account's hover must never leak into
    /// this window.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        let hover = MacQuickPrefsStore.loadHoverHeight(account: account, defaults: defaults)
        if hoverHeight != hover { hoverHeight = hover }
        if alwaysRun { alwaysRun = false }
        if activeSkyPreset != .region {
            activeSkyPreset = .region
        }
        if activeCameraPreset != .rear {
            activeCameraPreset = .rear
        }
        if rig != .viewerDefault { rig = .viewerDefault }
        if lastError != nil { lastError = nil }
        refreshStatusLine()
    }

    // MARK: Session cycle

    /// Attach the live session. The session cycle
    /// calls this once a `ViewerSession` exists.
    /// Nothing is sent here: the base verbs the
    /// staged state needs (B344-1..B344-3) do not
    /// exist yet, so the attach only records that a
    /// session exists and reports what is staged.
    /// When they land, this is where the staged
    /// Always Run / hover / sky apply calls go.
    func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        if !isAttached { isAttached = true }
        if lastError != nil { lastError = nil }
        refreshStatusLine()
    }

    /// Detach on logout / teardown. The persisted
    /// hover stays; the per-login state (Always Run,
    /// sky, camera, rig) resets to the viewer
    /// defaults, as a fresh trunk login would show.
    func detach() {
        session = nil
        if isAttached { isAttached = false }
        if alwaysRun { alwaysRun = false }
        if activeSkyPreset != .region {
            activeSkyPreset = .region
        }
        if activeCameraPreset != .rear {
            activeCameraPreset = .rear
        }
        if rig != .viewerDefault { rig = .viewerDefault }
        if lastError != nil { lastError = nil }
        refreshStatusLine()
    }

    /// Alias the session window's Log Out path uses,
    /// matching the other adapters'
    /// `resetOnDisconnected` spelling.
    func resetOnDisconnected() {
        detach()
    }

    // MARK: Always Run (B344-1)

    /// Set Always Run (the trunk's
    /// `ViewerHost.session.setAlwaysRun` → core
    /// `setAlwaysRun`, `Messages.setAlwaysRun` Low
    /// 88 when connected). The toggle updates at
    /// once and stages the send: base has no
    /// AlwaysRun verb (B344-1), so nothing is sent
    /// until it lands — the status line says so.
    func setAlwaysRun(_ enabled: Bool) {
        guard enabled != alwaysRun else { return }
        alwaysRun = enabled
        if lastError != nil { lastError = nil }
        let line = enabled
            ? "Always Run on — the SetAlwaysRun send waits on the base verb (B344-1)."
            : "Always Run off — the SetAlwaysRun send waits on the base verb (B344-1)."
        if statusLine != line { statusLine = line }
    }

    // MARK: Hover height (B344-2)

    /// Set the hover height (the trunk's
    /// `ViewerHost.setLocalHoverHeight(zMeters,
    /// syncImmediately)` → core `setLocalHoverHeight`
    /// + `VisualParams.IDX_HOVER` sync). Coerces
    /// ±0.50 and <0.004→0 (the trunk's rule),
    /// persists at once, and stages the grid sync:
    /// base has no hover verb (B344-2).
    func setHoverHeight(_ value: Float, syncImmediately: Bool = false) {
        let next = MacQuickPrefsStore.clampHoverHeight(value)
        guard next != hoverHeight else { return }
        hoverHeight = next
        MacQuickPrefsStore.saveHoverHeight(next, account: account, defaults: defaults)
        if lastError != nil { lastError = nil }
        let line: String
        if next == 0 {
            line = "Hover height reset to 0.00 m — the grid sync waits on the base verb (B344-2)."
        } else if syncImmediately {
            line = "Hover height \(MacQuickPrefsStore.formatHoverHeight(next)) — the grid sync waits on the base verb (B344-2)."
        } else {
            line = "Hover height \(MacQuickPrefsStore.formatHoverHeight(next)) saved."
        }
        if statusLine != line { statusLine = line }
    }

    /// The drawer's Reset button: back to 0.00 m with
    /// an immediate sync request (staged, B344-2).
    func resetHoverHeight() {
        setHoverHeight(0, syncImmediately: true)
    }

    // MARK: Sky presets (B344-3)

    /// Apply a sky preset (the trunk's
    /// `applyQuickSkyPreset` → `setFixedEnvironment` /
    /// `clearFixedEnvironment`). The selection updates
    /// at once and stages the apply: base has no
    /// fixed-environment verb (B344-3).
    func applySkyPreset(_ preset: MacQuickSkyPreset) {
        guard preset != activeSkyPreset else { return }
        activeSkyPreset = preset
        if lastError != nil { lastError = nil }
        let line: String
        if preset == .region {
            line = "Sky: Region — the fixed sky clears on connect (base verb B344-3)."
        } else {
            line = "Sky: \(preset.label) — applies on connect (base verb B344-3)."
        }
        if statusLine != line { statusLine = line }
    }

    // MARK: Camera presets (M3)

    /// Apply a camera preset (the trunk's
    /// `applyQuickCameraPreset` on the rig). The rig
    /// updates at once — it is a shell-side request
    /// with verbatim trunk numbers — and the live
    /// drive into `MacCameraState` waits on the 3D
    /// world view (M3), which alone can resolve an
    /// orbit rig against the avatar position.
    func applyCameraPreset(_ preset: MacQuickCameraPreset) {
        var nextRig = rig
        nextRig.applyPreset(preset)
        if rig != nextRig { rig = nextRig }
        if activeCameraPreset != preset {
            activeCameraPreset = preset
        }
        if lastError != nil { lastError = nil }
        let line = "Camera: \(preset.label) (\(rig.summary)) — drives the live camera once the 3D view lands (M3)."
        if statusLine != line { statusLine = line }
    }

    /// The drawer's Reset chip: the rig back to the
    /// trunk defaults and the active preset back to
    /// Rear (the drawer resets both together).
    func resetCamera() {
        var nextRig = rig
        nextRig.resetToDefault()
        if rig != nextRig { rig = nextRig }
        if activeCameraPreset != .rear {
            activeCameraPreset = .rear
        }
        if lastError != nil { lastError = nil }
        let line = "Camera reset — \(rig.summary)."
        if statusLine != line { statusLine = line }
    }

    // MARK: Status

    private func refreshStatusLine() {
        let line: String
        if !isAttached {
            line = "Not connected — Quick Prefs save on this Mac and apply on connect."
        } else if activeSkyPreset != .region {
            line = "Sky: \(activeSkyPreset.label) — applies on connect (base verb B344-3)."
        } else {
            line = "Connected — Quick Prefs live."
        }
        if statusLine != line { statusLine = line }
    }
}
