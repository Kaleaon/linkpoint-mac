import Foundation
import Observation

// MARK: - Render-others-as / avatar-complexity management (U-57, design §14) — macOS shell side
//
// The shared core owns the shape, the defaults, the decision
// functions, and the exceptions file format (linkpoint-base
// `core/render/RenderMode.kt` — read at base remote main
// `f251ca87`, blob `86c1e17d496214b7724a9aae36c61e0201b8df01`;
// `core/render/AvatarComplexity.kt`, blob
// `9feb7781c2ed723a1d3b85e1fb746c6b1e343576`; the session surface
// in `core/ViewerSession.kt`, blob
// `1188ea6930f66cf9f14aa1bc5eb89e7f1bd8a09b`; `core/net/Caps.kt`,
// blob `3087309ae796ea7407315d684ce6fe570d1278e0`):
//
//     RenderComplexityMode  0 LIMIT_BY_COMPLEXITY / 1 ALWAYS_SHOW_FRIENDS / 2 ONLY_SHOW_FRIENDS
//     VisualMuteSettings    0 NORMALLY / 1 DO_NOT_RENDER / 2 ALWAYS_RENDER
//     RenderOthersMode      EVERYONE / IMPOSTERS / SILHOUETTES / SELF_AND_EXCEPTIONS / ONLY_SELF
//                           (all five — Catznip R12.1's Render-Others-As switch; pin all five,
//                           do not guess the fifth)
//     RenderDecision        FULL / IMPOSTER / SILHOUETTE / HIDDEN
//     JellyReason           DO_NOT_RENDER / MUTE_LIST / TOO_COMPLEX / TOO_SLOW / SIMPLE_IMPOSTER
//     RenderSettings        the 19-field bundle, official defaults from official-settings-26.5.xml
//     RenderDecisionInputs  isSelf / setting / isMuted / isFriend / isException / isControlAvatar /
//                           complexity / attachmentSurfaceArea / tooSlow
//     isTooComplex / isTooSlow / isVisuallyMuted / computeTooSlow / shouldImpostor /
//     updateImpostorRendering / decideRender / jellyColor / computeUpdatePeriod / shouldNotifyRegion
//     RenderExceptions      `linkpoint-render-exceptions v1` text form
//     AvatarRenderInfo      GET 15 s / POST 60 s + 2 s per avatar, loop starts only when the cap
//                           is offered (OpenSim 0.9.3.0 does not offer it)
//
// This file mirrors that shape in Swift and owns only the macOS
// half: the pure decision functions (transliterated, so the shell
// can decide without a round-trip through the framework and so
// the vectors can pin them), persistence (the D57.9 pattern —
// the shell owns the files, the core owns the formats), the
// warning-bar lines, and the draw-action mapping. Enforcement
// (the session's `renderDecisionFor`, the ARC totals, the cap
// loop) lives in the core and is reached through
// `RenderModeSessionAdapter.swift`. Nothing here touches the
// framework, so this file compiles without it; the adapter is
// the only file that needs the built framework.
//
// The ARC totals themselves are NOT recomputed here: the core's
// `AvatarComplexityGatherer` owns them (official-viewer formula
// verbatim — body parts 200 each, attachment clamp at
// `DEFAULT_MAX_ATTACHMENT_COMPLEXITY` 1.0e6, mesh streaming-cost
// via `LlMesh.costData`, particle term
// `burstCount * ceil(partMaxAge / burstRate)`, weighted-mesh
// ×1.2 on animated rigged meshes, +1000 animated-object
// surcharge). The shell reads totals through the adapter
// (`complexityFor`), never re-derives them.
//
// What this file does NOT do (pinned, so a later session does
// not mistake the data for a model): the imposter billboard is
// not drawn here, the jelly tint is not drawn here, texture
// downloads are not suppressed for silhouetted avatars, the
// ART render-time feed is not wired (the adapter exposes the
// `setAvatarRenderTime` seam; the renderer cycle feeds it), and
// the visibility rank is the shell's instance-order rank until
// the U-61 camera model supplies a real one (F57.8). The draw
// actions below say exactly which of those can draw yet.

// MARK: - Enums (core mirrors, value for value)

/// `RenderAvatarComplexityMode` (llvoavatar.h:509, RenderMode.kt:36).
enum MacRenderComplexityMode: Int, CaseIterable, Equatable, Codable {
    /// 0 — mute over the complexity limit.
    case limitByComplexity = 0
    /// 1 — friends are always shown fully.
    case alwaysShowFriends = 1
    /// 2 — only friends are shown; every non-friend is muted.
    case onlyShowFriends = 2

    /// The core's `fromValue`: an unknown value is nil, never a
    /// silent default — the caller fails open to
    /// `.limitByComplexity` (the official mode 0), matching the
    /// core's own fail-open parse rule for stored values.
    static func fromValue(_ value: Int) -> MacRenderComplexityMode? {
        MacRenderComplexityMode(rawValue: value)
    }

    var displayName: String {
        switch self {
        case .limitByComplexity: return "Limit by complexity"
        case .alwaysShowFriends: return "Friends always full"
        case .onlyShowFriends: return "Only friends"
        }
    }
}

/// Per-avatar `VisualMuteSettings` (llvoavatar.h:521, RenderMode.kt:52).
enum MacVisualMuteSetting: Int, CaseIterable, Equatable, Codable {
    /// 0 — decide normally.
    case normally = 0
    /// 1 — never render (jellydoll).
    case doNotRender = 1
    /// 2 — always render fully.
    case alwaysRender = 2

    static func fromValue(_ value: Int) -> MacVisualMuteSetting? {
        MacVisualMuteSetting(rawValue: value)
    }

    var displayName: String {
        switch self {
        case .normally: return "Normally"
        case .doNotRender: return "Do not render"
        case .alwaysRender: return "Always render"
        }
    }
}

/// Catznip R12.1's Render-Others-As modes (RenderMode.kt:68) — all
/// five, pinned from the file, never guessed.
enum MacRenderOthersMode: String, CaseIterable, Equatable, Codable {
    /// Everyone normally (default; subject to the two sliders).
    case everyone
    /// Everyone as imposters — overrides # Non-impostors; all
    /// non-exceptions become textured imposters.
    case imposters
    /// Everyone as silhouettes — forces the muted path for all
    /// non-exceptions.
    case silhouettes
    /// Only self + exceptions render; everyone else is de-rendered.
    case selfAndExceptions
    /// Only myself renders.
    case onlySelf

    var displayName: String {
        switch self {
        case .everyone: return "Everyone"
        case .imposters: return "Imposters"
        case .silhouettes: return "Silhouettes"
        case .selfAndExceptions: return "Self + exceptions"
        case .onlySelf: return "Only self"
        }
    }
}

/// The reason a jellydoll is tinted `macJellyColor`'s colour
/// (RenderMode.kt:94).
enum MacJellyReason: Equatable {
    case doNotRender
    case muteList
    case tooComplex
    case tooSlow
    case simpleImposter
}

// MARK: - Settings (core mirror, default for default)

/// The render settings bundle — a Swift mirror of base
/// `RenderSettings` (RenderMode.kt:110-172), field for field,
/// default for default. Every official setting carries its
/// verified default from `official-settings-26.5.xml` @ cf586871;
/// the Catznip additions carry the core's choice (D57.4:
/// `friendsAlwaysFull` defaults ON, `nearbyExceptions` OFF).
/// Send it to the core through
/// `MacRenderModeSessionAdapter.applySettings(_:)`; never hand
/// the shell's copy to the renderer directly.
struct MacRenderSettings: Equatable, Codable {
    var complexityMode: MacRenderComplexityMode = .limitByComplexity
    /// 0 = disabled (unlimited). Over the limit → solid-colour jelly.
    var maxComplexity: Int = 0
    /// Nearest N avatars render full; the rest become textured imposters.
    var maxNonImpostors: Int = 12
    /// GPU render-time limit in ms; over it → the too-slow path.
    var maxArtMs: Float = 4.699
    /// Hide all non-friends (does not affect animesh or self).
    var friendsOnly: Bool = false
    /// Avatar LOD multiplier on screen area (shell LOD; carried as data).
    var lodFactor: Float = 0.5
    /// Avatar-physics LOD (shell LOD; carried as data).
    var physicsLodFactor: Float = 1.0
    /// Distance-based impostors (opt-in in the viewer).
    var autoTuneImpostorByDist: Bool = false
    /// Beyond this distance an avatar is optimised (distance variant only).
    var autoTuneImpostorFarAwayDistance: Float = 64.0
    /// The own avatar may be impostored.
    var allowSelfImpostor: Bool = false
    /// Per-attachment clamp ceiling.
    var maxAttachmentComplexity: Float = 1.0e6
    /// Attachment-surface-area mute gate; 0 disables the gate.
    var autoMuteSurfaceAreaLimit: Float = 1000.0
    /// Seconds to show own-complexity notices (0 = off; the viewer code default is 20).
    var showMyComplexityChanges: Int = 0
    /// Seconds between over-limit pop-ups.
    var complexityChangesPopUpDelay: Int = 300
    /// Colourise jellydolls by UUID spectrum (`COLORIZE_JELLYDOLLS`).
    /// The official build does NOT define it, so the official-build
    /// behaviour is grey — this defaults to false (D57.8).
    var colorizeJellydolls: Bool = false
    /// Catznip: friends always render fully (the exceptions checkbox).
    var friendsAlwaysFull: Bool = true
    /// Catznip: nearby avatars (within `nearbyRangeMeters`) are exceptions.
    var nearbyExceptions: Bool = false
    /// Chat range, the Catznip "nearby" distance.
    var nearbyRangeMeters: Float = 20.0
    /// The Catznip mode switch.
    var othersMode: MacRenderOthersMode = .everyone

    static let viewerDefaults = MacRenderSettings()

    /// The # Non-impostors slider's maximum: setting the slider to
    /// max means unlimited (`sMaxNonImpostors = 0`,
    /// `sLimitNonImpostors = false`) — RenderMode.kt:171.
    static let nonImpostorsMaxSlider: Int = 66

    /// The slider ranges the Settings pane enforces. The complexity
    /// cap has no viewer ceiling; 100,000 is the pane's own ceiling
    /// (five times a crowded-event ARC total is still under it) —
    /// the core itself applies no ceiling here.
    static let maxComplexityRange: ClosedRange<Int> = 0...100_000
    static let maxComplexityStep: Int = 500
    static let maxNonImpostorsRange: ClosedRange<Int> = 0...66
    static let maxArtMsRange: ClosedRange<Float> = 0.5...20.0
    static let maxArtMsStep: Float = 0.5
    static let nearbyRangeRange: ClosedRange<Float> = 1.0...100.0
    static let nearbyRangeStep: Float = 1.0
    static let farAwayDistanceRange: ClosedRange<Float> = 32.0...256.0
    static let farAwayDistanceStep: Float = 8.0
}

/// Everything `macDecideRender` needs about one avatar — the Swift
/// mirror of base `RenderDecisionInputs` (RenderMode.kt:176-210).
struct MacRenderDecisionInputs: Equatable {
    var isSelf: Bool
    var setting: MacVisualMuteSetting = .normally
    /// The avatar is on the mute list (blocked).
    var isMuted: Bool = false
    var isFriend: Bool = false
    /// A Catznip exception: a friend (when `friendsAlwaysFull`),
    /// a nearby avatar (when `nearbyExceptions`), or an individual
    /// exception. The session computes it; the decision function
    /// only consumes it.
    var isException: Bool = false
    /// An animesh control avatar (U-58); only the too-slow rule applies to it, and the hiding modes exempt it.
    var isControlAvatar: Bool = false
    /// The avatar's ARC total.
    var complexity: Int64 = 0
    /// The avatar's attachment surface area. The core does not compute
    /// it yet (F57.5), so the gatherer passes 0 and the surface-area
    /// gate never fires; a shell that computes it can feed it here.
    var attachmentSurfaceArea: Float = 0
    /// The mTooSlow flag from the ART feed (`macComputeTooSlow`).
    var tooSlow: Bool = false
}

// MARK: - Decision functions (transliterated from RenderMode.kt, pure Swift)
//
// The line pins are the core file's, at base remote main f251ca87.
// These are transliterations, not re-implementations: the core is
// the authority, and the vectors pin the same goldens the core's
// RenderModeTest pins. Where the core records a divergence from
// the viewer, the same divergence is recorded here (D57.7).

/// `LLVOAvatar::isTooComplex`, verbatim (RenderMode.kt:213-226).
func macIsTooComplex(_ inputs: MacRenderDecisionInputs, _ settings: MacRenderSettings) -> Bool {
    let renderFriend = inputs.isFriend && settings.complexityMode != .limitByComplexity
    if inputs.isSelf || renderFriend || inputs.setting == .alwaysRender { return false }
    if settings.complexityMode == .onlyShowFriends && !inputs.isControlAvatar { return true }
    return settings.maxComplexity > 0
        && (inputs.complexity > Int64(settings.maxComplexity)
            || (settings.autoMuteSurfaceAreaLimit > 0
                && inputs.attachmentSurfaceArea > settings.autoMuteSurfaceAreaLimit))
}

/// `LLVOAvatar::isTooSlow`, verbatim (RenderMode.kt:228-236).
func macIsTooSlow(_ inputs: MacRenderDecisionInputs, _ settings: MacRenderSettings) -> Bool {
    if inputs.isControlAvatar { return inputs.tooSlow }
    let renderFriend = inputs.isFriend && settings.complexityMode != .limitByComplexity
    if renderFriend || inputs.setting == .alwaysRender { return false }
    if settings.complexityMode == .onlyShowFriends { return true }
    if !inputs.isFriend && settings.friendsOnly { return true }
    return inputs.tooSlow
}

/// `LLVOAvatar::isVisuallyMuted`, verbatim (RenderMode.kt:238-246).
func macIsVisuallyMuted(_ inputs: MacRenderDecisionInputs, _ settings: MacRenderSettings) -> Bool {
    if inputs.isSelf && !settings.allowSelfImpostor { return false }
    if inputs.setting == .alwaysRender { return false }
    if inputs.setting == .doNotRender { return true }
    if inputs.isMuted { return true }
    if inputs.isControlAvatar { return macIsTooSlow(inputs, settings) }
    return macIsTooComplex(inputs, settings) || macIsTooSlow(inputs, settings)
}

/// The `mTooSlow` / `mTooSlowWithoutShadows` flags (`updateTooSlow`),
/// verbatim (RenderMode.kt:262-286). Divergence, recorded (D57.7):
/// the viewer's shadow flag is sticky within a slow episode; the
/// core — and this mirror — recompute it from the current render
/// time. The two agree whenever the avatar is slow and clear
/// together when it recovers.
func macComputeTooSlow(
    gpuRenderTimeMs: Float,
    settings: MacRenderSettings,
    inputs: MacRenderDecisionInputs,
    ignoreTune: Bool = false
) -> (tooSlow: Bool, tooSlowWithoutShadows: Bool) {
    let exceeds = settings.maxArtMs > 0 && gpuRenderTimeMs >= settings.maxArtMs
    if !exceeds || ignoreTune { return (false, false) }
    let renderFriendOrException = (settings.complexityMode != .limitByComplexity && inputs.isFriend)
        || inputs.setting == .alwaysRender
    let tooSlowWithoutShadows: Bool
    if (!inputs.isSelf || settings.allowSelfImpostor) && !renderFriendOrException {
        // NOTE: assumes shadow rendering doubles render time.
        tooSlowWithoutShadows = gpuRenderTimeMs * 2 >= settings.maxArtMs
            || (settings.complexityMode == .onlyShowFriends && !inputs.isControlAvatar)
    } else {
        tooSlowWithoutShadows = false
    }
    return (true, tooSlowWithoutShadows)
}

/// `LLVOAvatar::shouldImpostor(rank_factor)`, verbatim (RenderMode.kt:288-299).
func macShouldImpostor(
    _ inputs: MacRenderDecisionInputs,
    _ settings: MacRenderSettings,
    visibilityRank: Int,
    rankFactor: Float = 1.0
) -> Bool {
    if inputs.isSelf && !settings.allowSelfImpostor { return false }
    if macIsVisuallyMuted(inputs, settings) { return true }
    let limit = macUpdateImpostorRendering(settings.maxNonImpostors)
    return limit.limited && Float(visibilityRank) > Float(limit.budget) * rankFactor
}

/// `LLVOAvatar::updateImpostorRendering` (RenderMode.kt:305-309):
/// the slider value becomes the non-impostor budget; the slider at
/// max (66) means unlimited — returns (budget, limited?).
func macUpdateImpostorRendering(_ maxNonImpostorsSetting: Int) -> (budget: Int, limited: Bool) {
    if maxNonImpostorsSetting >= MacRenderSettings.nonImpostorsMaxSlider { return (0, false) }
    return (maxNonImpostorsSetting, true)
}

/// The render decision for one avatar (RenderMode.kt:335-372):
/// `getOverallAppearance`'s priority layered with the Catznip mode
/// switch (D57.1: a per-avatar setting beats the mode switch; the
/// mute list beats everything) and the imposter-count rule.
/// D57.2: ONLY_SELF is absolute for non-self avatars, but control
/// avatars are exempt from both hiding modes.
func macDecideRender(
    _ inputs: MacRenderDecisionInputs,
    _ settings: MacRenderSettings,
    visibilityRank: Int
) -> MacRenderDecision {
    if inputs.isSelf && !settings.allowSelfImpostor { return .full }
    // The mute list beats everything: a blocked avatar is invisible,
    // never a jelly or an imposter.
    if inputs.isMuted { return .hidden }
    if inputs.setting == .alwaysRender { return .full }
    if inputs.setting == .doNotRender { return .silhouette }

    switch settings.othersMode {
    case .onlySelf:
        if !inputs.isControlAvatar { return .hidden }
    case .selfAndExceptions:
        if !inputs.isException && !inputs.isControlAvatar { return .hidden }
    case .imposters:
        if !inputs.isException { return .imposter }
    case .silhouettes:
        if !inputs.isException { return .silhouette }
    case .everyone:
        break
    }

    // The official predicates: control avatars only the too-slow
    // rule; everyone else too-complex or too-slow.
    let muted = inputs.isControlAvatar
        ? macIsTooSlow(inputs, settings)
        : macIsTooComplex(inputs, settings) || macIsTooSlow(inputs, settings)
    if muted { return .silhouette }

    // The imposter-count rule: a full render demoted by rank.
    if macShouldImpostor(inputs, settings, visibilityRank: visibilityRank) { return .imposter }
    return .full
}

/// `LLVOAvatar::calcMutedAVColor`, verbatim (RenderMode.kt:374-418).
/// Returns RGB floats 0..1 (the viewer's alpha is 1 except the
/// colourised path, which scales all four components by 0.28; the
/// shell's jelly material owns its alpha).
func macJellyColor(id: UUID, reason: MacJellyReason, colorize: Bool = false) -> (Float, Float, Float) {
    switch reason {
    case .doNotRender, .muteList:
        return (0.3, 0.3, 0.3)
    case .simpleImposter:
        return (1, 1, 1)
    case .tooComplex, .tooSlow:
        if !colorize {
            return (0.3, 0.3, 0.3)
        }
        // Select a colour based on the first byte of the agent's
        // uuid so any muted agent is always the same colour.
        let spectrum = Float(id.uuid.0) / 256 * 6
        let index1 = Int(spectrum)
        let index2 = index1 + 1
        let fract = spectrum - Float(index1)
        // Arranged so only one RGB colour changes between each
        // step, looping back to red for an even distribution.
        let colors: [(Float, Float, Float)] = [
            (1, 0, 0), (1, 0, 1), (0, 0, 1), (0, 1, 1), (0, 1, 0), (1, 1, 0), (1, 0, 0),
        ]
        let c1 = colors[index1]
        let c2 = colors[index2]
        let lerped = (
            c1.0 + (c2.0 - c1.0) * fract,
            c1.1 + (c2.1 - c1.1) * fract,
            c1.2 + (c2.2 - c1.2) * fract)
        let len = (lerped.0 * lerped.0 + lerped.1 * lerped.1 + lerped.2 * lerped.2).squareRoot()
        return ((lerped.0 / len) * 0.28, (lerped.1 / len) * 0.28, (lerped.2 / len) * 0.28)
    }
}

/// `LLVOAvatar::computeUpdatePeriod`, verbatim (RenderMode.kt:421-452).
/// `halfExtentsDiagonal` is half the diagonal length of the avatar's
/// spatial extents (the session computes it from
/// `avatarSpatialExtents`); `distanceToCamera` is the drawable's
/// distance to the camera; `rezzedStatus` is the avatar's rezzed
/// status (≤ 0 is a cloud avatar). The viewer notes (Oct 2020) that
/// these rates may never have had effect — the core implements the
/// function as written and leaves the scheduling to the shell.
func macComputeUpdatePeriod(
    _ inputs: MacRenderDecisionInputs,
    _ settings: MacRenderSettings,
    visibilityRank: Int,
    distanceToCamera: Float,
    halfExtentsDiagonal: Float,
    rezzedStatus: Int,
    isVisible: Bool = true,
    isUiAvatar: Bool = false,
    needsAnimUpdate: Bool = false
) -> Int {
    let visuallyMuted = macIsVisuallyMuted(inputs, settings)
    let limit = macUpdateImpostorRendering(settings.maxNonImpostors)
    if isVisible && (!inputs.isSelf || visuallyMuted) && !isUiAvatar
        && (limit.limited || visuallyMuted) && !needsAnimUpdate {
        if visuallyMuted { return 64 }
        if !macShouldImpostor(inputs, settings, visibilityRank: visibilityRank)
            || distanceToCamera < 1 + halfExtentsDiagonal { return 1 }
        if macShouldImpostor(inputs, settings, visibilityRank: visibilityRank, rankFactor: 4.0) { return 64 }
        if rezzedStatus <= 0 { return 64 }
        if macShouldImpostor(inputs, settings, visibilityRank: visibilityRank, rankFactor: 3.0) { return 48 }
        return 32
    }
    return 1
}

/// The region-notification change rule
/// (`LLAvatarRenderNotifier::updateNotificationRegion`,
/// RenderMode.kt:500-519): the "N% of avatars can't see you fully"
/// notice shows on a significant change (`RENDER_ALLOWED_CHANGE_PCT`
/// = 0.1) or a drop to/from zero, with a 300 s pop-up delay
/// (`RenderSettings.complexityChangesPopUpDelay`) — the delay itself
/// is shell-side timing (the adapter holds it); this is the pure
/// "did it change enough" half.
func macShouldNotifyRegion(
    reporting: Int,
    overlimit: Int,
    previousReporting: Int,
    previousOverlimit: Int
) -> Bool {
    if reporting == 0 && previousReporting != 0 { return true }
    if reporting != 0 && previousReporting == 0 { return true }
    if overlimit == 0 && previousOverlimit != 0 { return true }
    if overlimit != 0 && previousOverlimit == 0 { return true }
    if previousReporting > 0 {
        let change = Float(abs(reporting - previousReporting)) / Float(previousReporting)
        if change > 0.1 { return true }
    }
    if previousOverlimit > 0 {
        let change = Float(abs(overlimit - previousOverlimit)) / Float(previousOverlimit)
        if change > 0.1 { return true }
    }
    return false
}

// MARK: - Per-avatar render-setting exceptions (core format, shell file)

/// The per-avatar render-setting exceptions (`LLRenderMuteList` in
/// the viewer; its persistence filename/format is unpinned — O298.2
/// — so the core owns the format and the shell owns the file, the
/// same split as U-51/U-53/U-54). The session holds the in-memory
/// map; the shell persists it per account in the core's exact
/// `linkpoint-render-exceptions v1` text form, so the same file
/// round-trips through core `RenderExceptions.parse` — the shell
/// never invents its own format for this file.
struct MacRenderExceptions: Equatable {
    var settings: [UUID: MacVisualMuteSetting] = [:]

    static let empty = MacRenderExceptions()

    func settingFor(_ id: UUID) -> MacVisualMuteSetting {
        settings[id] ?? .normally
    }

    func with(_ id: UUID, _ setting: MacVisualMuteSetting) -> MacRenderExceptions {
        if setting == .normally { return without(id) }
        var next = settings
        next[id] = setting
        return MacRenderExceptions(settings: next)
    }

    func without(_ id: UUID) -> MacRenderExceptions {
        var next = settings
        next.removeValue(forKey: id)
        return MacRenderExceptions(settings: next)
    }

    /// The `linkpoint-render-exceptions v1` text form
    /// (RenderMode.kt:466-474): one header line, then one
    /// `<uuid> <value>` line per entry, sorted by UUID string.
    /// The closing `"""` on its own line leaves the trailing
    /// newline the core's `appendLine` writes — the two
    /// serializations are byte-identical for the same value.
    func serialize() -> String {
        var out = "# linkpoint-render-exceptions v1\n"
        for id in settings.keys.sorted(by: { $0.uuidString < $1.uuidString }) {
            out += "\(id.uuidString.lowercased()) \(settings[id]!.rawValue)\n"
        }
        return out
    }

    /// Fail-open parse (RenderMode.kt:478-494): unknown lines, bad
    /// UUIDs and bad setting values are dropped, never fatal.
    /// A NORMALLY entry removes the id, exactly as the core's does.
    static func parse(_ text: String?) -> MacRenderExceptions {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .empty
        }
        var map: [UUID: MacVisualMuteSetting] = [:]
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard parts.count == 2 else { continue }
            guard let id = UUID(uuidString: parts[0]) else { continue }
            guard let value = Int(parts[1]),
                  let setting = MacVisualMuteSetting.fromValue(value) else { continue }
            if setting == .normally {
                map.removeValue(forKey: id)
            } else {
                map[id] = setting
            }
        }
        return MacRenderExceptions(settings: map)
    }
}

// MARK: - Persistence (per account, D57.9)

/// Owns the render settings + exceptions files for one account:
/// loads the stored values (or the viewer defaults when nothing
/// is stored), persists every change. The store is deliberately
/// file-based, not UserDefaults: the exceptions file is a
/// core-format file the user can read, copy, or hand-edit — the
/// U-51 blacklist / U-56 mode / U-59 macro / U-60 text-mode
/// precedent — and the settings file sits beside it so one
/// account's whole render preference travels as one directory.
///
/// The files live in `RenderMode/<account>/` under the app's
/// Application Support container (`~/Library/Application
/// Support/Linkpoint/RenderMode/<account>/`):
/// `render-settings.json` (shell-owned JSON — the core has no
/// settings serialize format, D57.9) and
/// `render-exceptions.txt` (the core's
/// `linkpoint-render-exceptions v1` text, byte-identical to what
/// the core's `RenderExceptions.serialize` writes).
///
/// The settings and the exceptions are per-account preferences:
/// the session holds them in flows and they are NOT cleared on
/// connect/disconnect (ViewerSession.kt:494-506).
@MainActor
@Observable
final class MacRenderSettingsStore {
    private(set) var settings: MacRenderSettings
    private(set) var exceptions: MacRenderExceptions

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two accounts
    /// on one Mac keep separate render settings.
    private(set) var account: String?

    @ObservationIgnored private var directory: URL?
    @ObservationIgnored private var settingsURL: URL?
    @ObservationIgnored private var exceptionsURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("render-settings.json")
        self.exceptionsURL = directory?.appendingPathComponent("render-exceptions.txt")
        if let url = settingsURL,
           let data = try? Data(contentsOf: url),
           let stored = try? JSONDecoder().decode(MacRenderSettings.self, from: data) {
            self.settings = stored
        } else {
            self.settings = .viewerDefaults
        }
        if let url = exceptionsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            self.exceptions = MacRenderExceptions.parse(text)
        } else {
            self.exceptions = .empty
        }
    }

    /// Point the store at another account (called when the login
    /// changes): reloads that account's files, or the viewer
    /// defaults when it has none. A nil account clears back to
    /// the defaults — another account's settings must never leak
    /// into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("render-settings.json")
        self.exceptionsURL = directory?.appendingPathComponent("render-exceptions.txt")
        if let url = settingsURL,
           let data = try? Data(contentsOf: url),
           let stored = try? JSONDecoder().decode(MacRenderSettings.self, from: data) {
            settings = stored
        } else {
            settings = .viewerDefaults
        }
        if let url = exceptionsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            exceptions = MacRenderExceptions.parse(text)
        } else {
            exceptions = .empty
        }
    }

    /// Replace the settings and persist them immediately. Called
    /// from the Settings pane; the session adapter picks the new
    /// value up on the next apply (or the caller applies it right
    /// away — see `RenderModeSettingsView`).
    func updateSettings(_ newValue: MacRenderSettings) {
        guard newValue != settings else { return }
        settings = newValue
        saveSettings()
    }

    /// Replace the exceptions and persist them immediately in the
    /// core's text format.
    func updateExceptions(_ newValue: MacRenderExceptions) {
        guard newValue != exceptions else { return }
        exceptions = newValue
        saveExceptions()
    }

    /// Set one avatar's per-avatar render setting (DO_NOT_RENDER /
    /// ALWAYS_RENDER; NORMALLY clears it), persisted at once.
    func setAvatarSetting(id: UUID, setting: MacVisualMuteSetting) {
        updateExceptions(exceptions.with(id, setting))
    }

    /// Clear one avatar's per-avatar render setting, persisted at once.
    func clearAvatarSetting(id: UUID) {
        updateExceptions(exceptions.without(id))
    }

    /// The exceptions file's text for the core's
    /// `loadRenderExceptions` (ViewerSession.kt:5243): nil when no
    /// file exists, so the core takes the empty map instead of
    /// parsing an empty string.
    func exceptionsTextForCore() -> String? {
        guard let url = exceptionsURL else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    /// Write core-serialized exceptions text (the
    /// `renderExceptionsText()` the session cycle reads back)
    /// into this account's file. The text parses through
    /// `MacRenderExceptions.parse` first, so a core serialization
    /// the shell cannot read back is never persisted over a good
    /// file.
    func saveCoreExceptionsText(_ text: String) {
        exceptions = MacRenderExceptions.parse(text)
        saveExceptions()
    }

    /// Back to the viewer defaults, persisted — both the settings
    /// and the exceptions (an empty exceptions map is the viewer
    /// default: every avatar decides normally).
    func resetToViewerDefaults() {
        settings = .viewerDefaults
        exceptions = .empty
        saveSettings()
        saveExceptions()
    }

    static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("RenderMode")
            .appendingPathComponent(MacViewerModeStore.sanitizedAccount(account))
    }

    private func saveSettings() {
        guard let directory, let settingsURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(settings).write(to: settingsURL, options: .atomic)
        } catch {
            MacLog.e("rendermode", "could not save render settings \(settingsURL.path)", error: error)
        }
    }

    private func saveExceptions() {
        guard let directory, let exceptionsURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try exceptions.serialize().write(
                to: exceptionsURL, atomically: true, encoding: .utf8)
        } catch {
            MacLog.e("rendermode", "could not save render exceptions \(exceptionsURL.path)", error: error)
        }
    }
}

// MARK: - Warning bar + visibility rank + draw decisions

/// The U-57 warning bar ("Not Everyone Is Rendered Fully") and
/// its lines, as pure formatting — the bar itself (which avatars
/// it lists, when it appears) lands with the session cycle's
/// world view; these helpers only guarantee the lines read the
/// right numbers. Builds on the cycle-2 animesh formatter
/// (`AnimeshWarningLine` in AnimeshSettings.swift — the animesh
/// line lives there and is NOT duplicated here): this enum owns
/// the regular-avatar line, the bar header, and the region
/// notice line.
enum MacRenderWarningBar {
    /// One line for a regular avatar over the limit — the
    /// animesh line's sibling (`AnimeshWarningLine.overLimitLine`
    /// is the control-avatar line; this one reads the avatar's
    /// own ARC total from `complexityFor`, never an animesh
    /// root's control cost).
    ///
    /// - Parameters:
    ///   - name: the avatar's display name when the shell knows it,
    ///     otherwise its agent id.
    ///   - complexity: the avatar's ARC total, from
    ///     `MacRenderModeSessionAdapter.complexity(_:)`.
    ///   - limit: the session's `RenderSettings.maxComplexity` (0 =
    ///     unlimited — the caller must not show the line then).
    static func overLimitLine(name: String, complexity: Int64, limit: Int) -> String {
        "Avatar “\(name)” is over the complexity limit — ARC \(complexity) of \(limit)."
    }

    /// The bar's header, shown when at least one avatar in the
    /// region is over the limit: the viewer's "Not Everyone Is
    /// Rendered Fully" line, with the count.
    static func headerLine(overLimitCount: Int) -> String {
        overLimitCount == 1
            ? "Not Everyone Is Rendered Fully — 1 avatar is over the complexity limit."
            : "Not Everyone Is Rendered Fully — \(overLimitCount) avatars are over the complexity limit."
    }

    /// The region-notification line (`shouldNotifyRegion`'s
    /// notice): "N% of avatars can't see you fully". Nil when
    /// the region has not reported (reportingLimit 0) or nobody
    /// is over the limit — no notice then, by the same rule.
    static func regionNoticeLine(reportingLimit: Int, overlimit: Int) -> String? {
        guard reportingLimit > 0, overlimit > 0 else { return nil }
        let percent = overlimit * 100 / reportingLimit
        return "\(percent)% of avatars can't see you fully — \(overlimit) of \(reportingLimit) reporting avatars are over the limit."
    }

    /// The shell-supplied visibility rank (`decideRender`'s
    /// third argument; the core's camera model (U-61) does not
    /// carry a visibility rank, so the shell owns it — F57.8).
    /// Self is rank 1; visible avatars are 2, 3, 4… in the
    /// shell's avatar draw order (`instanceIndex` 0-based);
    /// invisible avatars are `maxNonImpostors × 5`
    /// (RenderMode.kt:319-320's doc).
    static func visibilityRank(
        isSelf: Bool,
        instanceIndex: Int,
        isVisible: Bool,
        maxNonImpostors: Int
    ) -> Int {
        if isSelf { return 1 }
        if !isVisible { return maxNonImpostors * 5 }
        return 2 + instanceIndex
    }
}

/// What the renderer does with one avatar's decision — the
/// shell-side half of "the core decides; the shell draws"
/// (RenderMode.kt:29-33). FULL draws the avatar normally; HIDDEN
/// skips it; IMPOSTER is the textured billboard
/// (`LLPipeline::generateImpostor`); SILHOUETTE is the solid-colour
/// jelly (billboard tinted by `macJellyColor`).
///
/// Honest limit, stated on the type: only FULL and HIDDEN can draw
/// yet. The textured-billboard draw and the jelly tint land with
/// the renderer cycle — `drawnByRendererYet` is false for those
/// two until then, and the world view must fall back to drawing
/// the avatar normally (never to hiding it) while a decision it
/// cannot draw yet is in force. Texture-download suppression for
/// silhouetted avatars (Catznip silhouettes prevent avatar texture
/// downloads) lands with the same renderer cycle.
enum MacRenderDrawAction: Equatable {
    case drawNormal
    case drawTexturedImposter
    case drawSolidJelly(rgb: (Float, Float, Float))
    case skipDraw

    static func == (lhs: MacRenderDrawAction, rhs: MacRenderDrawAction) -> Bool {
        switch (lhs, rhs) {
        case (.drawNormal, .drawNormal), (.drawTexturedImposter, .drawTexturedImposter), (.skipDraw, .skipDraw):
            return true
        case let (.drawSolidJelly(l), .drawSolidJelly(r)):
            return l == r
        default:
            return false
        }
    }

    /// True when the renderer can perform this action today.
    /// IMPOSTER and SILHOUETTE are false until the renderer
    /// cycle lands the billboard + jelly draws — the caller falls
    /// back to `.drawNormal` for those, never to `.skipDraw`.
    var drawnByRendererYet: Bool {
        switch self {
        case .drawNormal, .skipDraw: return true
        case .drawTexturedImposter, .drawSolidJelly: return false
        }
    }

    /// The draw action for a decision, with the jelly colour for
    /// the silhouette path. `jellyRGB` is the `macJellyColor` for
    /// the avatar + reason — the caller picks the reason (the
    /// decision alone does not say why the avatar is muted; see
    /// `MacRenderDrawAction.reason`).
    static func action(for decision: MacRenderDecision, jellyRGB: (Float, Float, Float)) -> MacRenderDrawAction {
        switch decision {
        case .full: return .drawNormal
        case .imposter: return .drawTexturedImposter
        case .silhouette: return .drawSolidJelly(rgb: jellyRGB)
        case .hidden: return .skipDraw
        }
    }

    /// The jelly reason for a muted avatar, in the priority the
    /// core's `getOverallAppearance` implies: the per-avatar
    /// setting first, then the mute list, then too-complex /
    /// too-slow (a control avatar can only be too slow).
    static func reason(
        setting: MacVisualMuteSetting,
        isMuted: Bool,
        isTooComplex: Bool,
        isTooSlow: Bool
    ) -> MacJellyReason {
        if setting == .doNotRender { return .doNotRender }
        if isMuted { return .muteList }
        if isTooComplex { return .tooComplex }
        if isTooSlow { return .tooSlow }
        return .simpleImposter
    }
}
