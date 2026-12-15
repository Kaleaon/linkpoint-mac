import Foundation
import Observation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides MacViewerSession.swift,
// which constructs the session) that touches the generated
// framework for U-57. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols named
// in docs/U57-MACOS.md — it has NOT been compiled against a
// built framework (no Xcode on this VM; base Apple targets
// UNVERIFIED), and no live `ViewerSession` exists in the shell
// yet (cycle 1), so no live session exists to construct this
// adapter with. The adapter takes the session via `attach(_:)`
// on purpose (the U-56 adapter's pattern): it cannot be used
// before a session exists, and it never opens a UDP circuit or
// a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the
// module name itself is the first thing to confirm) and correct,
// in this file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `LinkpointBase.RenderSettings(...)` — Kotlin data class
//     (RenderMode.kt:110): Kotlin default arguments do NOT cross
//     to Swift, so the constructor call below passes ALL 19
//     fields explicitly. Confirm the parameter labels match the
//     Kotlin property names exactly, and that Kotlin `Float`
//     crosses as Swift `Float` (not Double) on each field;
//   * `LinkpointBase.RenderComplexityMode.limitByComplexity` /
//     `.alwaysShowFriends` / `.onlyShowFriends` — Kotlin enum
//     `RenderComplexityMode` (RenderMode.kt:36, values 0/1/2);
//     the Obj-C export spells enum entries as lower-cased class
//     properties on the enum type. If the header names them
//     differently, correct ONLY the `coreComplexityMode(_:)` /
//     `macComplexityMode(from:)` helpers below — every verb call
//     goes through them;
//   * `LinkpointBase.VisualMuteSettings.normally` /
//     `.doNotRender` / `.alwaysRender` — Kotlin enum
//     (RenderMode.kt:52, values 0/1/2); same correction rule,
//     via `coreMuteSetting(_:)` / `macMuteSetting(from:)`;
//   * `LinkpointBase.RenderOthersMode.everyone` / `.imposters` /
//     `.silhouettes` / `.selfAndExceptions` / `.onlySelf` —
//     Kotlin enum (RenderMode.kt:68); same correction rule, via
//     `coreOthersMode(_:)` / `macOthersMode(from:)`;
//   * `LinkpointBase.RenderDecision` — Kotlin enum
//     (RenderMode.kt:86); the cases are spelled `.full` /
//     `.imposter` / `.silhouette` / `.hidden` below (the same
//     spelling the animesh adapter already uses for
//     `renderDecisionFor` — AnimeshSessionAdapter.swift:252);
//   * `session.renderSettings.value` — `StateFlow<RenderSettings>`
//     read (ViewerSession.kt:502-503); confirm `.value` surfaces
//     the data class with its 19 properties readable from Swift;
//   * `session.avatarComplexity.value` — `StateFlow<Map<Uuid,
//     Long>>` read (ViewerSession.kt:509-510); Kotlin Map surfaces
//     as NSDictionary keyed by `Uuid` with NSNumber (Int64)
//     values — confirm the bridging, as the animesh adapter does
//     for `session.animesh.objects.value`;
//   * `session.renderInfoRegion.value` — `StateFlow<
//     RenderInfoRegionReport?>` read (ViewerSession.kt:639-640);
//     Kotlin nullable data class crosses as an optional object —
//     confirm an absent report reads as nil, never as a zero
//     report; `RenderInfoRegionReport.reportingLimit` /
//     `.overlimit` are Kotlin Int → Int32;
//   * `session.reportedComplexity.value` — `StateFlow<Map<Uuid,
//     Int>>` read (ViewerSession.kt:634-637); same NSDictionary
//     bridging as `avatarComplexity`;
//   * `session.setRenderSettings(settings:)` (ViewerSession.kt:
//     5228), `session.setAvatarRenderSetting(id:setting:)`
//     (:5234), `session.clearAvatarRenderSetting(id:)` (:5239),
//     `session.loadRenderExceptions(text:)` (:5243) and
//     `session.renderExceptionsText()` (:5248) — confirm the
//     argument labels (`settings:` / `id:` / `setting:` /
//     `text:`); Kotlin `String?` crosses as `String?`, so
//     `loadRenderExceptions(text: nil)` is the empty-map call;
//   * `session.setAvatarRenderTime(id:ms:)` (ViewerSession.kt:
//     5255) — Kotlin `Float?` crosses as `NSNumber?`; confirm a
//     nil ms clears the feed entry, never writes 0;
//   * `session.complexityFor(id:)` (:5260) and
//     `session.reportedComplexityFor(id:)` (:5266) — Kotlin
//     `Long?` / `Int?` cross as `NSNumber?`; confirm nil while
//     the core has not computed a total yet;
//   * `session.recomputeAvatarComplexity()` (ViewerSession.kt:
//     5276) — a manual recompute; the session already recomputes
//     event-driven on appearance/attachment change, so this is a
//     refresh button, not a per-frame call;
//   * `session.renderDecisionFor(id:visibilityRank:)` (:5293) —
//     Kotlin Int crosses as Int32; the visibility rank is the
//     shell's (see `MacRenderWarningBar.visibilityRank`);
//   * `LinkpointBase.Uuid.companion.fromString(string:)` — the
//     strict-canonical UUID parse (the AO adapter's precedent,
//     AnimationOverrideSessionAdapter.swift:398-399);
//   * `requireConnected()` — every verb throws when the session
//     is not connected (a Kotlin throw from a non-suspend
//     function crosses as an NSException, which Swift cannot
//     catch). The view model therefore gates every verb button
//     on `isConnected` and the adapter is never called without
//     a live session; if the header shows a safer shape, prefer
//     it.
// Do NOT work around a mismatch by re-implementing the ARC
// calculator, the decision functions, or the cap loop in Swift:
// shared behaviour travels via linkpoint-base, always. The shell
// hands the core settings + exceptions and reads back the
// RESULTS.

import LinkpointBase

// MARK: - The adapter

/// The U-57 half of the base session, behind a class the Settings
/// pane, the session screen, and the world view drive once a
/// session is connected. Constructed with no session; the session
/// cycle calls `attach(session:)` once a `ViewerSession` exists,
/// then `loadStoredExceptions(_:)` with the store's file text (or
/// nil for a fresh install) and `applySettings(_:)` with the
/// store's settings.
///
/// Threading: the core's flows are read on the caller's thread
/// here; the session cycle owns deciding whether the world view
/// reads them on the main actor or a background queue, and whether
/// the flows are observed via a Kotlin `collect` helper (see the
/// FIRST XCODE BUILD banner). This adapter adds no thread of its
/// own. The region-notification state (`lastShownReport` /
/// `lastShownAt`) is adapter-side only — the 300 s pop-up delay
/// and the "did it change enough" call are shell-side (D57.10).
///
/// The settings and the exceptions survive disconnect/relog
/// (per-account preference, D57.9); the complexity values, the
/// reported weights, and the region report are per-region state
/// and clear on connect/teardown — the adapter mirrors that:
/// `detach()` clears the region read-outs and leaves the settings
/// alone.
@MainActor
@Observable
final class MacRenderModeSessionAdapter {

    /// The settings the session currently holds, as the core
    /// reports them — or nil while no session is attached. The
    /// Settings pane reads this after attaching so its controls
    /// show what the session actually has, not what the store
    /// last wrote — the two can disagree until the session cycle
    /// applies the stored value.
    private(set) var currentSettings: MacRenderSettings?

    /// The region's reporting-limit / over-limit counts from the
    /// last AvatarRenderInfo GET, or nil while the region has not
    /// reported (the local OpenSim never offers the cap, so this
    /// stays nil there). Per-region: `detach()` clears it.
    private(set) var regionReport: (reportingLimit: Int, overlimit: Int)?

    /// How many avatars in this region are over the session's
    /// complexity limit right now (0 = unlimited, so never any).
    /// The warning bar's count. Per-region: `detach()` clears it.
    private(set) var overLimitCount: Int = 0

    /// True while a live session is attached. The pane reads
    /// "Not connected" until the session cycle attaches one.
    private(set) var isConnected: Bool = false

    /// The last load / apply failure, in plain words, or nil
    /// when the last action succeeded. The pane shows this; it
    /// never shows a stack trace.
    private(set) var lastError: String?

    /// The region report the notice was last shown (or
    /// acknowledged) for, and when — the shell-side half of the
    /// 300 s pop-up delay (D57.10). Starts at (0, 0, distant
    /// past) so the first real report can notify.
    @ObservationIgnored private var lastShownReport: (reporting: Int, overlimit: Int) = (0, 0)
    @ObservationIgnored private var lastShownAt: Date = .distantPast

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?

    // MARK: - Session cycle

    /// Attach the live session. The session cycle calls this
    /// once a `ViewerSession` exists, then
    /// `loadStoredExceptions(_:)` with the store's file text and
    /// `applySettings(_:)` with the store's settings — attach
    /// loads nothing and applies nothing on its own, so the
    /// adapter holds no settings until the stored values are
    /// loaded into the core. Until then the adapter holds no
    /// read-out and the pane never applies.
    func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        if isConnected != true { isConnected = true }
        refreshReadout()
    }

    /// Detach on logout / teardown. The region read-outs clear
    /// with the session; the settings file is untouched, and the
    /// core's settings are left as-is: the next login loads its
    /// own account's files over them. The region-notice state
    /// resets too — a notice for a torn-down region must never
    /// fire after relog.
    func detach() {
        session = nil
        if isConnected != false { isConnected = false }
        if currentSettings != nil { currentSettings = nil }
        if regionReport != nil { regionReport = nil }
        if overLimitCount != 0 { overLimitCount = 0 }
        lastShownReport = (0, 0)
        lastShownAt = .distantPast
        if lastError != nil { lastError = nil }
    }

    /// Alias the session window's Log Out path uses, matching the
    /// other adapters' `resetOnDisconnected` spelling.
    func resetOnDisconnected() {
        detach()
    }

    // MARK: - Verbs (the session surface, ViewerSession.kt:5228-5293)

    /// Apply the shell's render settings (`setRenderSettings`,
    /// ViewerSession.kt:5228-5230). The core owns the shape and
    /// the defaults; the shell persists them
    /// (`MacRenderSettingsStore`); the core holds the bundle in a
    /// flow and every later `renderDecisionFor` reads it. Safe to
    /// call while connected (the decision changes at once — there
    /// is no AgentUpdate to re-send for a render preference).
    /// A repeated call with the same settings is a no-op — the
    /// core replaces the flow value unconditionally, and the
    /// mirror must not re-apply a value the core already holds.
    func applySettings(_ settings: MacRenderSettings) {
        guard let session else {
            if lastError != "No session connected — the render settings are stored locally and apply on the next login." { lastError = "No session connected — the render settings are stored locally and apply on the next login." }
            return
        }
        guard settings != currentSettings else { return }
        session.setRenderSettings(settings: Self.coreSettings(settings))
        if lastError != nil { lastError = nil }
        refreshReadout()
    }

    /// Load the stored per-avatar exceptions into the core
    /// (`loadRenderExceptions`, ViewerSession.kt:5243-5245): nil
    /// means no stored preference — the core takes the empty map.
    /// A stored text parses per `RenderExceptions.parse`
    /// (fail-open: bad lines are dropped, never fatal).
    func loadStoredExceptions(_ text: String?) {
        guard let session else {
            if lastError != "No session connected — the stored render exceptions cannot be loaded yet." { lastError = "No session connected — the stored render exceptions cannot be loaded yet." }
            return
        }
        session.loadRenderExceptions(text: text)
        if lastError != nil { lastError = nil }
        refreshReadout()
    }

    /// Set one avatar's per-avatar render setting
    /// (`setAvatarRenderSetting`, ViewerSession.kt:5234-5236):
    /// DO_NOT_RENDER / ALWAYS_RENDER; NORMALLY clears it (the
    /// store's `setAvatarSetting` already folds NORMALLY to a
    /// clear — this verb takes the setting as given). The caller
    /// persists the new exceptions with `renderExceptionsText()`.
    func setAvatarSetting(id: String, setting: MacVisualMuteSetting) {
        guard let session else {
            if lastError != "No session connected — the avatar render setting is stored locally and applies on the next login." { lastError = "No session connected — the avatar render setting is stored locally and applies on the next login." }
            return
        }
        session.setAvatarRenderSetting(id: Self.coreUuid(id), setting: Self.coreMuteSetting(setting))
        if lastError != nil { lastError = nil }
        refreshReadout()
    }

    /// Clear one avatar's per-avatar render setting
    /// (`clearAvatarRenderSetting`, ViewerSession.kt:5239-5241).
    /// The caller persists the new exceptions with
    /// `renderExceptionsText()`.
    func clearAvatarSetting(id: String) {
        guard let session else {
            if lastError != "No session connected — the avatar render setting is stored locally and applies on the next login." { lastError = "No session connected — the avatar render setting is stored locally and applies on the next login." }
            return
        }
        session.clearAvatarRenderSetting(id: Self.coreUuid(id))
        if lastError != nil { lastError = nil }
        refreshReadout()
    }

    /// The core's current exceptions, serialized for the shell's
    /// per-account file (`renderExceptionsText`,
    /// ViewerSession.kt:5248) — the exact
    /// `linkpoint-render-exceptions v1` text. The session cycle
    /// reads this after every exceptions change and hands it to
    /// the store's `saveCoreExceptionsText(_:)`. Nil while no
    /// session is attached — the store keeps its own text then.
    func renderExceptionsText() -> String? {
        guard let session else { return nil }
        return session.renderExceptionsText()
    }

    /// Feed one avatar's GPU render time in ms from the shell's
    /// renderer (`setAvatarRenderTime`, ViewerSession.kt:5255-
    /// 5256) — the ART feed (O298.4 / F57.9). Nil clears it. The
    /// feed drives the too-slow half of the render decision; an
    /// avatar with no feed entry is never slow. The renderer
    /// cycle owns calling this per frame (or per profiling
    /// sample); this adapter only passes the number through.
    func setAvatarRenderTime(id: String, ms: Float?) {
        guard let session else { return }
        session.setAvatarRenderTime(id: Self.coreUuid(id), ms: ms)
    }

    /// Recompute every avatar's ARC total from the scene +
    /// appearance stores (`recomputeAvatarComplexity`,
    /// ViewerSession.kt:5276-5291). The session already
    /// recomputes event-driven on appearance/attachment change
    /// (D57.5), so this is a manual refresh — a refresh button,
    /// never a per-frame call.
    func recomputeComplexity() {
        guard let session else { return }
        session.recomputeAvatarComplexity()
        refreshReadout()
    }

    /// The pure render decision for one avatar at a shell-supplied
    /// visibility rank (`renderDecisionFor`, ViewerSession.kt:
    /// 5293-5294). The rank comes from
    /// `MacRenderWarningBar.visibilityRank` — self = 1, visible
    /// avatars 2, 3, 4… in draw order, invisible avatars
    /// `maxNonImpostors × 5` — until the U-61 camera model
    /// supplies a real rank (F57.8). The decision reads the
    /// avatar's own complexity through the core's `complexityFor`
    /// fallback, so an animesh root's own cap can fire too.
    /// Returns the shared `MacRenderDecision` (defined in
    /// AnimeshSessionAdapter.swift — the two adapters share the
    /// type, they do not each define one).
    func renderDecision(id: String, visibilityRank: Int) -> MacRenderDecision {
        guard let session else { return .hidden }
        switch session.renderDecisionFor(id: Self.coreUuid(id), visibilityRank: Int32(visibilityRank)) {
        case .full: return .full
        case .imposter: return .imposter
        case .silhouette: return .silhouette
        case .hidden: return .hidden
        @unknown default: return .hidden
        }
    }

    /// This avatar's ARC total (`complexityFor`,
    /// ViewerSession.kt:5260) — nil while the core has not
    /// computed it yet. An animesh root's own total answers here
    /// too (the core falls back to the control-avatar map).
    func complexity(id: String) -> Int64? {
        guard let session else { return nil }
        return session.complexityFor(id: Self.coreUuid(id))?.int64Value
    }

    /// The region's reported complexity for this avatar
    /// (`reportedComplexityFor`, ViewerSession.kt:5266) — nil
    /// while the region has not reported it (the local OpenSim
    /// never reports: no AvatarRenderInfo cap).
    func reportedComplexity(id: String) -> Int? {
        guard let session else { return nil }
        return session.reportedComplexityFor(id: Self.coreUuid(id))?.intValue
    }

    // MARK: - Region notification (D57.10, shell-side)

    /// The region-notification line, when it is due: the pure
    /// `macShouldNotifyRegion` change rule AND the
    /// `complexityChangesPopUpDelay` (default 300 s) since the
    /// notice was last shown or acknowledged. Returns nil when
    /// the region has not reported, when nothing changed enough,
    /// or while the delay is still running — the caller shows
    /// the line only when this returns one. Showing the line
    /// records it as shown (the next call will not repeat it
    /// until something changes enough again AND the delay has
    /// passed).
    ///
    /// - Parameter now: the current time — the caller passes the
    ///   clock, the adapter never reads the wall clock itself, so
    ///   a test can drive the delay exactly.
    func regionNoticeIfDue(now: Date) -> String? {
        guard let report = regionReport else { return nil }
        let delay = TimeInterval(currentSettings?.complexityChangesPopUpDelay ?? 300)
        guard now.timeIntervalSince(lastShownAt) >= delay else { return nil }
        let should = macShouldNotifyRegion(
            reporting: report.reportingLimit, overlimit: report.overlimit,
            previousReporting: lastShownReport.reporting, previousOverlimit: lastShownReport.overlimit)
        guard should else { return nil }
        guard let line = MacRenderWarningBar.regionNoticeLine(
            reportingLimit: report.reportingLimit, overlimit: report.overlimit) else { return nil }
        lastShownReport = (report.reportingLimit, report.overlimit)
        lastShownAt = now
        return line
    }

    /// Acknowledge (dismiss) the region notice without showing
    /// it: records the current report as last-shown, so the next
    /// notice waits for a real change AND the full delay. The
    /// warning bar's reset button calls this.
    func acknowledgeRegionNotice(now: Date) {
        guard let report = regionReport else { return }
        lastShownReport = (report.reportingLimit, report.overlimit)
        lastShownAt = now
    }

    // MARK: - Read-out

    /// Re-read the core's settings, the region report, and the
    /// over-limit count into the published read-outs. Called
    /// after attach, after every verb, and after login. The
    /// over-limit count reads the live `avatarComplexity` map
    /// against the live limit — it is a count of the session's
    /// own computation, never of the region's report.
    func refreshReadout() {
        guard let session else {
            if currentSettings != nil { currentSettings = nil }
            if regionReport != nil { regionReport = nil }
            if overLimitCount != 0 { overLimitCount = 0 }
            return
        }
        let core = session.renderSettings.value
        if currentSettings != Self.macSettings(from: core) { currentSettings = Self.macSettings(from: core) }
        if let report = session.renderInfoRegion.value {
            if regionReport?.reportingLimit != Int(report.reportingLimit)
                || regionReport?.overlimit != Int(report.overlimit) {
                regionReport = (Int(report.reportingLimit), Int(report.overlimit))
            }
        } else {
            if regionReport != nil { regionReport = nil }
        }
        let limit = currentSettings?.maxComplexity ?? 0
        if limit > 0,
           let complexities = session.avatarComplexity.value as? NSDictionary {
            var count = 0
            for case let value as NSNumber in complexities.allValues {
                if value.int64Value > Int64(limit) { count += 1 }
            }
            if overLimitCount != count { overLimitCount = count }
        } else {
            if overLimitCount != 0 { overLimitCount = 0 }
        }
    }

    // MARK: - Bridging helpers (FIRST XCODE BUILD pins — see the banner)

    /// The core's `RenderSettings` for shell settings. Correct
    /// ONLY this helper if the generated header names the
    /// constructor or its labels differently — every verb call
    /// goes through it. All 19 fields are passed explicitly:
    /// Kotlin default arguments do not cross to Swift.
    private static func coreSettings(_ settings: MacRenderSettings) -> LinkpointBase.RenderSettings {
        LinkpointBase.RenderSettings(
            complexityMode: coreComplexityMode(settings.complexityMode),
            maxComplexity: Int32(settings.maxComplexity),
            maxNonImpostors: Int32(settings.maxNonImpostors),
            maxArtMs: settings.maxArtMs,
            friendsOnly: settings.friendsOnly,
            lodFactor: settings.lodFactor,
            physicsLodFactor: settings.physicsLodFactor,
            autoTuneImpostorByDist: settings.autoTuneImpostorByDist,
            autoTuneImpostorFarAwayDistance: settings.autoTuneImpostorFarAwayDistance,
            allowSelfImpostor: settings.allowSelfImpostor,
            maxAttachmentComplexity: settings.maxAttachmentComplexity,
            autoMuteSurfaceAreaLimit: settings.autoMuteSurfaceAreaLimit,
            showMyComplexityChanges: Int32(settings.showMyComplexityChanges),
            complexityChangesPopUpDelay: Int32(settings.complexityChangesPopUpDelay),
            colorizeJellydolls: settings.colorizeJellydolls,
            friendsAlwaysFull: settings.friendsAlwaysFull,
            nearbyExceptions: settings.nearbyExceptions,
            nearbyRangeMeters: settings.nearbyRangeMeters,
            othersMode: coreOthersMode(settings.othersMode))
    }

    /// The shell settings for a core `RenderSettings`. Correct
    /// ONLY this helper if the generated header names the
    /// properties differently.
    private static func macSettings(from core: LinkpointBase.RenderSettings) -> MacRenderSettings {
        MacRenderSettings(
            complexityMode: macComplexityMode(from: core.complexityMode),
            maxComplexity: Int(core.maxComplexity),
            maxNonImpostors: Int(core.maxNonImpostors),
            maxArtMs: core.maxArtMs,
            friendsOnly: core.friendsOnly,
            lodFactor: core.lodFactor,
            physicsLodFactor: core.physicsLodFactor,
            autoTuneImpostorByDist: core.autoTuneImpostorByDist,
            autoTuneImpostorFarAwayDistance: core.autoTuneImpostorFarAwayDistance,
            allowSelfImpostor: core.allowSelfImpostor,
            maxAttachmentComplexity: core.maxAttachmentComplexity,
            autoMuteSurfaceAreaLimit: core.autoMuteSurfaceAreaLimit,
            showMyComplexityChanges: Int(core.showMyComplexityChanges),
            complexityChangesPopUpDelay: Int(core.complexityChangesPopUpDelay),
            colorizeJellydolls: core.colorizeJellydolls,
            friendsAlwaysFull: core.friendsAlwaysFull,
            nearbyExceptions: core.nearbyExceptions,
            nearbyRangeMeters: core.nearbyRangeMeters,
            othersMode: macOthersMode(from: core.othersMode))
    }

    /// The core's `RenderComplexityMode` for a shell mode. Correct
    /// ONLY this helper if the generated header names the enum
    /// entries differently.
    private static func coreComplexityMode(_ mode: MacRenderComplexityMode) -> LinkpointBase.RenderComplexityMode {
        switch mode {
        case .limitByComplexity: return LinkpointBase.RenderComplexityMode.limitByComplexity
        case .alwaysShowFriends: return LinkpointBase.RenderComplexityMode.alwaysShowFriends
        case .onlyShowFriends: return LinkpointBase.RenderComplexityMode.onlyShowFriends
        }
    }

    /// The shell mode for a core `RenderComplexityMode`. The core
    /// has no fourth mode — the default arm is unreachable, and
    /// it fails OPEN to `.limitByComplexity` (the official mode
    /// 0), matching the core's own fail-open parse rule: an
    /// unknown mode must never silently hide friends.
    private static func macComplexityMode(from core: LinkpointBase.RenderComplexityMode) -> MacRenderComplexityMode {
        if core == LinkpointBase.RenderComplexityMode.alwaysShowFriends { return .alwaysShowFriends }
        if core == LinkpointBase.RenderComplexityMode.onlyShowFriends { return .onlyShowFriends }
        return .limitByComplexity
    }

    /// The core's `VisualMuteSettings` for a shell setting.
    /// Correct ONLY this helper if the generated header names the
    /// enum entries differently.
    private static func coreMuteSetting(_ setting: MacVisualMuteSetting) -> LinkpointBase.VisualMuteSettings {
        switch setting {
        case .normally: return LinkpointBase.VisualMuteSettings.normally
        case .doNotRender: return LinkpointBase.VisualMuteSettings.doNotRender
        case .alwaysRender: return LinkpointBase.VisualMuteSettings.alwaysRender
        }
    }

    /// The core's `RenderOthersMode` for a shell mode. Correct
    /// ONLY this helper if the generated header names the enum
    /// entries differently.
    private static func coreOthersMode(_ mode: MacRenderOthersMode) -> LinkpointBase.RenderOthersMode {
        switch mode {
        case .everyone: return LinkpointBase.RenderOthersMode.everyone
        case .imposters: return LinkpointBase.RenderOthersMode.imposters
        case .silhouettes: return LinkpointBase.RenderOthersMode.silhouettes
        case .selfAndExceptions: return LinkpointBase.RenderOthersMode.selfAndExceptions
        case .onlySelf: return LinkpointBase.RenderOthersMode.onlySelf
        }
    }

    /// The shell mode for a core `RenderOthersMode`. Fails open
    /// to `.everyone`: an unknown mode must never silently hide
    /// avatars.
    private static func macOthersMode(from core: LinkpointBase.RenderOthersMode) -> MacRenderOthersMode {
        if core == LinkpointBase.RenderOthersMode.imposters { return .imposters }
        if core == LinkpointBase.RenderOthersMode.silhouettes { return .silhouettes }
        if core == LinkpointBase.RenderOthersMode.selfAndExceptions { return .selfAndExceptions }
        if core == LinkpointBase.RenderOthersMode.onlySelf { return .onlySelf }
        return .everyone
    }

    /// The core's `Uuid` for a shell UUID string. Strict-canonical
    /// parse (the AO adapter's precedent) — a malformed id is a
    /// programmer error, never a stored value: the store only ever
    /// hands this adapter ids the core itself wrote.
    private static func coreUuid(_ string: String) -> LinkpointBase.Uuid {
        LinkpointBase.Uuid.companion.fromString(string: string)
    }
}
