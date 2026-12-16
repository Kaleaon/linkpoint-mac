import Foundation
import Observation
import SwiftUI

// MARK: - Voice moderation (U-62, design §14) — macOS shell side
//
// A framework-free Swift mirror of the landed core surface
// (linkpoint-base remote main 17c9be78, record a2ebd045; the
// landing record is base-seed docs/WORK-QUEUE.md:2191-2246 —
// every pin below was cross-checked against remote main
// 17c9be78 via the GitHub raw API, NOT taken from the local
// base-seed tree, which is dirty with U-63 i18n WIP):
//
//   VoiceModeration.kt:42-53 — the flag/power constants
//   VoiceModeration.kt:55-59 — Operand wire strings
//   VoiceModeration.kt:95-120 — Context (everything the
//     predicate reads)
//   VoiceModeration.kt:132-143 — isNearbyChatModerator, verbatim
//     from llnearbyvoicemoderation.cpp:197-224 @ cf586871
//   VoiceModeration.kt:146-163 — canManageEstate /
//     isParcelOwnedByAgent
//   VoiceSession.kt:316-325 — the four moderate verbs
//   VoiceSession.kt:327-334 — moderate() fails closed
//     without the cap (false, no POST, no throw)
//   VoiceSession.kt:477-488 — applyModeratorMute: folds the
//     flag in, cuts the mic on self-mute, emits the event
//   VoiceTypes.kt:118-127 — VoiceParticipant (level /
//     speaking / muted)
//   VoiceTypes.kt:146 — VoiceEvent.SelfModeratorMuted
//   ViewerSession.kt:2157 — voiceProcessingSettingsText()
//   ViewerSession.kt:2167-2184 — moderationContext()
//   ViewerSession.kt:2193-2202 — trustRankFor()
//   TrustRank.kt:66-95 — forAvatar / suggestLocalMute
//
// The control map this file translates into macOS parameters
// is the Windows session-172 moderation-menu spec
// (voice-moderation-menu-spec.md, read-only): the same host
// (the Conversations floater's Nearby-voice participant list),
// the same decisions (D-VMM-1–D-VMM-8) — re-expressed for a
// desktop app: a resizable multi-window list instead of a
// WinUI ListView, a menu-bar Moderation menu and a separate
// moderation window instead of a floater, right-click /
// Ctrl-click / a per-row menu button instead of a WinUI
// MenuFlyout, keyboard-first throughout. No iOS code, no
// touch assumptions, nothing copied from the iOS shell.
//
// This file is the policy + state only. It issues no POST and
// opens no voice session: the four verbs run through the
// `moderateHandler` seam the session cycle attaches once a
// live ViewerSession exists (VoiceSession.moderateMute /
// moderateUnmute / moderateMuteAll / moderateUnmuteAll). Until
// then every verb reports "no live session yet" and nothing is
// faked. The engine APM (Apple VoiceProcessingIO) is U-32's
// half, not this file's — see VoiceProcessingSettings.swift.
//
// FIRST XCODE BUILD items (correct in the session-cycle
// bridge only — no Xcode on this VM, Apple proof pending):
// the `moderateHandler` attachment (the core verbs are
// `suspend fun`s returning Bool — the bridge wraps them in a
// Task and maps the result onto MacModerateResult), the
// `moderationContext()` feed (ViewerSession.kt:2167), the
// participants flow feed, and the SelfModeratorMuted event
// subscription (VoiceTypes.kt:146).

// MARK: - Constants (VoiceModeration.kt:42-53)

/// Parcel flag: residents may use voice chat on this parcel.
/// `PARCEL_FLAG_ALLOW_VOICE_CHAT` (llparcelflags.h:62).
let macParcelFlagAllowVoiceChat: Int = 1 << 29

/// Parcel flag: this parcel uses the estate (region) voice
/// channel, not its own. `PARCEL_FLAG_USE_ESTATE_VOICE_CHAN`
/// (llparcelflags.h:63).
let macParcelFlagUseEstateVoiceChan: Int = 1 << 30

/// Group power: "Can mute people's session" (the 2008
/// 'Moderate Group Chat' ability; roles_constants.h:146).
/// `GP_SESSION_MODERATOR`.
let macGroupPowerSessionModerator: Int64 = 1 << 37

// MARK: - Operands (VoiceModeration.kt:55-59)

/// The four moderation operands, exactly as the viewer POSTs
/// them. The `_all` forms omit `agent_id` on the wire.
enum MacModerationOperand: String, Equatable, CaseIterable {
    case mute = "mute"
    case unmute = "unmute"
    case muteAll = "mute_all"
    case unmuteAll = "unmute_all"
}

// MARK: - The parcel as the eligibility check sees it

/// The parcel as `isNearbyChatModerator` sees it, derived from
/// the ParcelProperties `ParcelData` block (which carries
/// `ParcelFlags` U32, `GroupID` and `IsGroupOwned` on the
/// wire). Mirrors base `VoiceModeration.ParcelView`
/// (VoiceModeration.kt:74-93).
struct MacModerationParcelView: Equatable {
    let localId: Int
    let ownerId: String?
    let groupId: String?
    let isGroupOwned: Bool
    /// `!flags.has(PF_USE_ESTATE_VOICE_CHAN)` — the parcel has
    /// its own voice channel.
    let voiceRestricted: Bool
    /// `flags.has(PF_ALLOW_VOICE_CHAT)`.
    let allowsVoice: Bool

    /// Build from the raw parcel flags (null flags → nil: the
    /// check has no input, so it must not guess).
    static func fromFlags(
        _ flags: Int?,
        localId: Int,
        ownerId: String?,
        groupId: String?,
        isGroupOwned: Bool
    ) -> MacModerationParcelView? {
        guard let flags else { return nil }
        return MacModerationParcelView(
            localId: localId,
            ownerId: ownerId,
            groupId: groupId,
            isGroupOwned: isGroupOwned,
            voiceRestricted: flags & macParcelFlagUseEstateVoiceChan == 0,
            allowsVoice: flags & macParcelFlagAllowVoiceChat != 0)
    }
}

// MARK: - The eligibility context (VoiceModeration.kt:95-120)

/// Everything `isNearbyChatModerator` reads, as values the
/// session supplies. Mirrors base `VoiceModeration.Context`.
/// `isGodlike` has no wire source in the core yet (open pin
/// O62.1 — the login response carries no god level here), so
/// the session passes false until that parse lands; the
/// predicate itself is the viewer's shape, not a guess.
struct MacModerationContext {
    /// SimulatorFeatures answered WebRTC (the
    /// `VoiceAvailability.WebRtc` gate).
    var regionWebRtcEnabled: Bool
    /// The joined channel is the spatial (proximal) one —
    /// session id null, i.e. not a group / ad-hoc call.
    var isSpatialChannel: Bool
    /// The voice session is CONNECTED (the viewer's
    /// `isActionAllowed("speak")` also requires being
    /// voice-connected).
    var voiceConnected: Bool
    /// The current parcel, or nil when no ParcelProperties
    /// has arrived yet.
    var parcel: MacModerationParcelView?
    var isGodlike: Bool
    /// From the RegionHandshake `IsEstateManager` flag.
    var isEstateManager: Bool
    /// From the RegionHandshake `SimOwner` field (the region
    /// owner's id).
    var regionOwnerId: String?
    var localAgentId: String
    /// Our powers in a group, by group id (the session reads
    /// them from its own group list).
    var hasGroupPower: (String, Int64) -> Bool
}

/// Whether the local user may moderate nearby (spatial) voice
/// right now — the viewer's `isNearbyChatModerator()` in core
/// terms (`llnearbyvoicemoderation.cpp:197-224` @ cf586871),
/// mirrored verbatim (VoiceModeration.kt:132-143): WebRTC
/// region, spatial channel, voice connected, parcel allows
/// voice; then restricted parcels go to the parcel owner,
/// everything else to the estate. With no parcel known yet
/// the viewer falls through to the estate branch
/// (`isVoiceRestricted` is false without a parcel), so this
/// does the same.
func macIsNearbyChatModerator(_ ctx: MacModerationContext) -> Bool {
    if !ctx.regionWebRtcEnabled { return false }
    if !ctx.isSpatialChannel { return false }
    if !ctx.voiceConnected { return false }
    guard let parcel = ctx.parcel else { return macCanManageEstate(ctx) }
    if !parcel.allowsVoice { return false }
    if parcel.voiceRestricted { return macIsParcelOwnedByAgent(parcel, ctx) }
    return macCanManageEstate(ctx)
}

/// `LLViewerParcelMgr::canManageEstate`
/// (`llviewerregion.cpp:942-947` @ cf586871): godlike, estate
/// manager, or the region owner.
func macCanManageEstate(_ ctx: MacModerationContext) -> Bool {
    ctx.isGodlike || ctx.isEstateManager ||
        (ctx.regionOwnerId != nil && ctx.regionOwnerId == ctx.localAgentId)
}

/// `LLViewerParcelMgr::isParcelOwnedByAgent`
/// (`llviewerparcelmgr.cpp:2638-2669` @ cf586871): godlike,
/// then the parcel owner, then — for group-owned parcels,
/// where the owner id IS the group id — the
/// `GP_SESSION_MODERATOR` power in that group. Public land
/// (no owner) is false for everyone but gods.
func macIsParcelOwnedByAgent(_ parcel: MacModerationParcelView, _ ctx: MacModerationContext) -> Bool {
    if ctx.isGodlike { return true }
    guard let owner = parcel.ownerId else { return false }
    if owner == ctx.localAgentId { return true }
    if owner == "00000000-0000-0000-0000-000000000000" { return false }
    return ctx.hasGroupPower(owner, macGroupPowerSessionModerator)
}

// MARK: - Trust ranks (TrustRank.kt)

/// VRChat's ladder as a client-side display badge + local
/// defaults. Mirrors base `TrustRank` (TrustRank.kt:18-42).
/// The thresholds are LINKPOINT-CHOSEN heuristics, labelled
/// as such — VRChat's inner workings are intentionally
/// hidden, so no threshold here is VRChat's. A rank gates
/// nothing server-side and confers no moderation power; the
/// nameplate badge half is a shell UI decision, and this
/// file's badge is display-only.
enum MacTrustRank: Equatable {
    case visitor
    case newUser
    case user
    case knownUser
    case trustedUser
    case nuisance

    /// The nameplate badge text.
    var label: String {
        switch self {
        case .visitor: return "Visitor"
        case .newUser: return "New User"
        case .user: return "User"
        case .knownUser: return "Known User"
        case .trustedUser: return "Trusted User"
        case .nuisance: return "Nuisance"
        }
    }

    /// Days of account age below which an avatar is
    /// brand-new.
    static let newUserDays: Int64 = 7
    /// Days of account age below which an avatar is still new.
    static let userDays: Int64 = 30
    /// Days of account age at which an avatar is known.
    static let knownUserDays: Int64 = 180
    /// Days of account age at which an avatar may be trusted
    /// (with a friend or a shared group — see forAvatar).
    static let trustedUserDays: Int64 = 365
    /// Participants at or above this count make a parcel
    /// "crowded" for the visitor default-mute.
    static let crowdThreshold: Int = 10

    /// The rank for one avatar, from client-side inputs only
    /// (TrustRank.kt:66-85). `ageDays` is nil when the account
    /// age is unknown (no profile fetched yet) — unknown age
    /// never promotes above Visitor on its own. A friend is at
    /// least a User; Trusted User needs a year of age AND a
    /// friend or a shared group. Locally blocked or muted (our
    /// own mute list) is always Nuisance.
    static func forAvatar(
        ageDays: Int64?,
        isFriend: Bool,
        sharedGroupCount: Int,
        locallyBlockedOrMuted: Bool
    ) -> MacTrustRank {
        if locallyBlockedOrMuted { return .nuisance }
        let base: MacTrustRank
        switch ageDays {
        case nil:
            base = .visitor
        case let age? where age < newUserDays:
            base = .visitor
        case let age? where age < userDays:
            base = .newUser
        case let age? where age < knownUserDays:
            base = .user
        case let age? where age < trustedUserDays:
            base = .knownUser
        case _ where isFriend || sharedGroupCount > 0:
            base = .trustedUser
        default:
            base = .knownUser
        }
        if !isFriend { return base }
        // A friend is at least a User, whatever their age.
        if base == .visitor || base == .newUser { return .user }
        return base
    }

    /// Whether the local client should mute this participant
    /// by default (a local mute-list action, applied by the
    /// shell via `setPeerMuted`): always for Nuisance; for a
    /// brand-new stranger only in a crowded parcel.
    /// Everything else is left alone — the rank is a badge,
    /// not a ban.
    static func suggestLocalMute(rank: MacTrustRank, participantCount: Int) -> Bool {
        rank == .nuisance || (rank == .visitor && participantCount >= crowdThreshold)
    }
}

/// The client-side inputs for one avatar's rank. Age is nil
/// when the profile was never fetched — never guessed from
/// anything else.
struct MacTrustInputs: Equatable {
    var ageDays: Int64?
    var isFriend: Bool = false
    var sharedGroupCount: Int = 0
    var locallyBlockedOrMuted: Bool = false
}

// MARK: - Participants (VoiceTypes.kt:118-127)

/// One voice participant of the spatial channel, as the
/// moderation menu sees them. Mirrors base
/// `VoiceParticipant` (level 0–1, speaking, muted). The
/// `muted` flag is shown WITHOUT attribution — it is set by
/// `applyModeratorMute` on inbound `ModeratorMute` frames,
/// and the same frame carries the local user's own personal
/// mute (our `muteFrame` is echoed back over the same wire),
/// so the tag means "muted by someone — a moderator, or me"
/// and the shell must never label it "muted by a moderator"
/// or "muted by you" (Windows spec §2.3, correction K3).
struct MacVoiceParticipant: Equatable, Identifiable {
    var id: String { agentId }
    let agentId: String
    var displayName: String
    var speaking: Bool = false
    /// The viewer's meter curve, 0–1. Read-only; the shell
    /// never recomputes a level.
    var level: Float = 0
    /// Moderator mute OR the local user's personal-mute echo
    /// — conflated, unattributed (see above).
    var muted: Bool = false
}

// MARK: - Actions + menu (Windows spec §3, D-VMM-3–D-VMM-5)

/// One of the four moderator actions. Labels are
/// Linkpoint's; the viewer's exact XUI strings are a G1
/// implementation pin (check `llfloaterconversation.cpp` /
/// the floater's XUI at implementation time — do not assume
/// these four strings are the viewer's).
enum MacModerationAction: Equatable, CaseIterable {
    case mute
    case unmute
    case muteAll
    case unmuteAll

    /// The wire operand the core POSTs for this action.
    var operand: MacModerationOperand {
        switch self {
        case .mute: return .mute
        case .unmute: return .unmute
        case .muteAll: return .muteAll
        case .unmuteAll: return .unmuteAll
        }
    }

    /// The menu item label (Windows spec §3.1).
    var label: String {
        switch self {
        case .mute: return "Mute voice"
        case .unmute: return "Unmute voice"
        case .muteAll: return "Mute all voices"
        case .unmuteAll: return "Unmute all voices"
        }
    }

    /// The status line on success (Windows spec §5.3). The
    /// row tag updates when the `"m"` echo arrives — not
    /// before.
    func successStatusLine(displayName: String) -> String {
        switch self {
        case .mute: return "Muted \(displayName)'s voice."
        case .unmute: return "Unmuted \(displayName)'s voice."
        case .muteAll: return "Muted all voices on this parcel."
        case .unmuteAll: return "Unmuted all voices on this parcel."
        }
    }
}

/// What a moderation verb returned. The core's `moderate()`
/// returns false both when the local user is not a moderator
/// AND when the region never granted the cap — the two cannot
/// be told apart from the Bool, so the bridge maps a false
/// onto `.capNotGranted` when no cap URL is held and onto
/// `.requestFailed` when the POST itself failed (Windows
/// spec §5.3).
enum MacModerateResult: Equatable {
    /// The POST went out (fire-and-forget — the effect
    /// arrives back over SLData as `"m"` frames).
    case sent
    /// No moderation cap was granted — the honest case on
    /// OpenSim (no moderation cap, no voice service) and on
    /// any grid that withholds the cap.
    case capNotGranted
    /// The POST was attempted and failed.
    case requestFailed
    /// No live session exists to moderate through yet.
    case noSession

    /// The status line for this result (Windows spec §5.3).
    func statusLine(action: MacModerationAction, displayName: String) -> String {
        switch self {
        case .sent:
            return action.successStatusLine(displayName: displayName)
        case .capNotGranted:
            return "Voice moderation is not available in this region."
        case .requestFailed:
            return "Voice moderation request failed."
        case .noSession:
            return "Voice moderation needs a live session — no session connected."
        }
    }
}

/// One row of the moderation menu: the header (not
/// clickable) or one of the four actions.
enum MacModerationMenuItem: Equatable {
    /// `<display name> — <trust rank>` (Windows spec §7).
    /// Display-only; never gates or labels an action.
    case header(displayName: String, rank: MacTrustRank)
    case action(MacModerationAction)
}

/// Build the "Moderation options" submenu for one
/// participant row — fresh at every menu open (D-VMM-6: the
/// shell reads `moderationContext()` + `isNearbyChatModerator`
/// at build time, never cached at login). Returns nil when
/// the local user is NOT a moderator right now: the submenu
/// is then ABSENT from the context menu entirely, never
/// greyed out (D-VMM-3). When shown it contains all four
/// moderator actions, never a Mute/Unmute toggle (D-VMM-4:
/// `participants[].muted` cannot pick the toggle label, and
/// sticky mute-all has no readback). No personal-mute item
/// inside (D-VMM-5), no gain item, no settings item.
func macModerationMenuItems(
    participant: MacVoiceParticipant,
    rank: MacTrustRank,
    isModerator: Bool
) -> [MacModerationMenuItem]? {
    guard isModerator else { return nil }
    return [
        .header(displayName: participant.displayName, rank: rank),
        .action(.mute),
        .action(.unmute),
        .action(.muteAll),
        .action(.unmuteAll),
    ]
}

// MARK: - Session adapter (framework-free)

/// The per-session voice-moderation adapter the moderation
/// window, the session window, and the menu bar read. It owns
/// only shell state: the participant list, the last context
/// the session cycle fed it, the trust-rank inputs, the
/// self-mute state, and the status line. It invents no live
/// value: until the session cycle feeds it, the participant
/// list is empty and the menu is absent; until the session
/// cycle attaches the `moderateHandler`, every verb reports
/// "no live session yet" and starts nothing.
///
/// macOS parameters: one adapter per SESSION, not per window
/// — every world-view window of that session shows the same
/// participant list and the menu bar's Moderation menu reads
/// this same object (LinkpointApp owns it at app level, like
/// the voice adapter). Status is text in the moderation
/// window and in the Moderation menu; there is no phone-style
/// sheet, no badge, no sound — a desktop status line, nothing
/// more.
@Observable
final class MacVoiceModerationAdapter {
    /// The current-region voice participants only (voice is
    /// region-local; D-VMM-8). A participant who teleports
    /// away leaves this list, and their row's menu disappears
    /// with them — no menu item can address an avatar in
    /// another region, by construction.
    private(set) var participants: [MacVoiceParticipant] = []

    /// The last moderation context the session cycle fed in
    /// (from `ViewerSession.moderationContext()`), or nil
    /// before any feed. Nil is "not a moderator" (no menu, no
    /// error).
    private(set) var moderationContext: MacModerationContext?

    /// The trust-rank inputs per participant (profile age,
    /// friend status, shared groups, local mute list). Absent
    /// means no profile fetched — ageDays nil, base VISITOR.
    private(set) var trustInputs: [String: MacTrustInputs] = [:]

    /// The local user's own personal mutes (SLData `"m"`
    /// frame, local only — the OTHER wire path from moderator
    /// mute). Kept apart from the moderator verbs by design
    /// (D-VMM-5): personal mute has its own row affordance and
    /// never appears inside "Moderation options".
    private(set) var personalMutedIds: Set<String> = []

    /// Whether the local user is currently muted BY A
    /// MODERATOR (core `VoiceEvent.SelfModeratorMuted`). Set
    /// only by `noteSelfModeratorMuted`, on change only.
    private(set) var selfMutedByModerator: Bool = false

    /// The microphone's push-to-talk state as this adapter
    /// shows it. Starts live; a moderator self-mute cuts it
    /// (see `noteSelfModeratorMuted`). An unmute NEVER
    /// re-enables it — the user presses push-to-talk again,
    /// exactly as the viewer behaves.
    private(set) var microphoneEnabled: Bool = true

    /// The one-line status the moderation window and the menu
    /// bar show. Every action reports here, never silently
    /// (D-VMM-7).
    private(set) var statusLine: String = "Voice moderation: no session connected."

    /// The honest explanation behind `statusLine`.
    private(set) var statusDetail: String =
        "The participant list and the moderation menu appear once a voice session is connected."

    /// A self-mute that arrived before the local user joined
    /// (the core's `pendingModeratorMute`: the `"m"`-before-
    /// join race is held in a pending map and applied on
    /// join, so no phantom participant and no lost mute).
    /// Held here until `applyPendingSelfMuteOnJoin()`.
    @ObservationIgnored private var pendingSelfMute: Bool?

    /// The latest voice-processing settings the Settings pane
    /// staged (see `stageVoiceProcessingSettings`). Applied at
    /// join and on update by the session cycle — the APM
    /// itself is the engine's (U-32's half), never faked.
    @ObservationIgnored private(set) var stagedVoiceProcessingSettings: MacVoiceProcessingSettings = .viewerDefaults

    /// The session cycle's verb seam: the core's
    /// `moderateMute` / `moderateUnmute` / `moderateMuteAll` /
    /// `moderateUnmuteAll` (`VoiceSession.kt:316-325`), wrapped
    /// by the bridge (they are `suspend fun`s returning Bool).
    /// Nil until a live session exists — the adapter never
    /// calls a verb it has not been given.
    @ObservationIgnored var moderateHandler: ((MacModerationAction, String?) async -> MacModerateResult)?

    /// The session cycle's personal-mute seam: the core's
    /// `setPeerMuted` (SLData `muteFrame` only — it touches no
    /// participant flag). Nil until a live session exists.
    @ObservationIgnored var peerMuteHandler: ((String, Bool) async -> Void)?

    /// The session cycle's voice-processing seam: the core's
    /// `applyVoiceProcessing` / `updateVoiceProcessingSettings`
    /// (`VoiceSession.kt`, `ViewerSession.kt`). Nil until a
    /// live session exists — settings still persist locally
    /// without one.
    @ObservationIgnored var voiceProcessingHandler: ((MacVoiceProcessingSettings) -> Void)?

    /// Whether the "Moderation options" submenu is shown for a
    /// menu open RIGHT NOW — evaluated fresh from the last fed
    /// context (D-VMM-6). Never cached across opens: group
    /// powers may populate after login, and a cached "not a
    /// moderator" would hide the menu from a group moderator
    /// for the whole session.
    var isModeratorNow: Bool {
        guard let ctx = moderationContext else { return false }
        return macIsNearbyChatModerator(ctx)
    }

    /// The trust rank for one participant, from the inputs the
    /// session cycle fed in (or VISITOR when none were).
    func trustRank(for agentId: String) -> MacTrustRank {
        let inputs = trustInputs[agentId] ?? MacTrustInputs()
        return MacTrustRank.forAvatar(
            ageDays: inputs.ageDays,
            isFriend: inputs.isFriend,
            sharedGroupCount: inputs.sharedGroupCount,
            locallyBlockedOrMuted: inputs.locallyBlockedOrMuted)
    }

    /// Whether the local client should mute this participant
    /// by default (TrustRank.kt:88-95): always for Nuisance;
    /// for a brand-new stranger only in a crowded parcel.
    func suggestedLocalMute(for agentId: String) -> Bool {
        MacTrustRank.suggestLocalMute(
            rank: trustRank(for: agentId),
            participantCount: participants.count)
    }

    /// The menu for one participant row, built fresh at open
    /// time (D-VMM-6). Nil when not a moderator — the submenu
    /// is absent, never disabled (D-VMM-3).
    func menuItems(for participant: MacVoiceParticipant) -> [MacModerationMenuItem]? {
        macModerationMenuItems(
            participant: participant,
            rank: trustRank(for: participant.agentId),
            isModerator: isModeratorNow)
    }

    // MARK: Feeds (session cycle)

    /// Feed the participant list from the core's
    /// `participants` StateFlow (`VoiceSession.kt:71-72`).
    /// Personal-mute state is NOT carried in the rows (the
    /// flag is conflated — see MacVoiceParticipant); the
    /// adapter's own `personalMutedIds` set survives a feed.
    func updateParticipants(_ next: [MacVoiceParticipant]) {
        if next != participants { participants = next }
    }

    /// Feed the moderation context from
    /// `ViewerSession.moderationContext()`
    /// (`ViewerSession.kt:2167-2184`). Nil when there is no
    /// session self id — treated as "not a moderator".
    func updateContext(_ ctx: MacModerationContext?) {
        moderationContext = ctx
    }

    /// Feed one participant's trust-rank inputs (profile age
    /// from `lp_profile_json` → `member_since`, friend status
    /// from the buddy list, shared groups from the profile's
    /// groups block, locally blocked/muted from the mute
    /// list). Missing inputs stay missing — never guessed.
    func updateTrustInputs(_ inputs: MacTrustInputs, for agentId: String) {
        if trustInputs[agentId] != inputs { trustInputs[agentId] = inputs }
    }

    /// Fold one inbound moderator-mute flag into the
    /// participants map (the core's `applyModeratorMute`,
    /// `VoiceSession.kt:477-488` — the shell-side echo of the
    /// same fold, for the feed path that hands the shell
    /// already-folded rows). A participant who has not joined
    /// yet is created from the frame, never dropped.
    func applyModeratorMute(agentId: String, muted: Bool) {
        if let index = participants.firstIndex(where: { $0.agentId == agentId }) {
            if participants[index].muted != muted {
                participants[index].muted = muted
            }
        } else {
            participants.append(MacVoiceParticipant(
                agentId: agentId,
                displayName: agentId,
                muted: muted))
        }
    }

    /// Handle the core's `VoiceEvent.SelfModeratorMuted`
    /// (VoiceTypes.kt:146) — the moderator-mute half that
    /// targets the LOCAL user on the spatial channel. On
    /// change only (the core emits on change only); the
    /// multiagent case never reaches here (the core's
    /// `applyModeratorMute` returns early off the spatial
    /// channel, so `isSpatial == false` is ignored, not
    /// treated as a cut). On mute: the microphone is cut and
    /// the notification shows. On unmute: the notification
    /// shows the unmute half — but the microphone is NEVER
    /// re-enabled: the user presses push-to-talk again.
    func noteSelfModeratorMuted(_ muted: Bool, isSpatial: Bool) {
        guard isSpatial else { return }
        guard muted != selfMutedByModerator else { return }
        selfMutedByModerator = muted
        if muted {
            microphoneEnabled = false
            statusLine = "A moderator muted your voice. Your microphone is muted."
            statusDetail = "Press push-to-talk again to speak — the microphone is not re-enabled automatically."
        } else {
            statusLine = "A moderator unmuted your voice."
            statusDetail = "Your microphone stays muted — press push-to-talk to speak."
        }
    }

    /// Hold a self-mute that arrived before join (the
    /// `"m"`-before-join race — the core's pending map).
    func notePendingSelfMute(_ muted: Bool) {
        pendingSelfMute = muted
    }

    /// Apply a held pre-join self-mute at join time, then
    /// clear it. No-op when nothing was held.
    func applyPendingSelfMuteOnJoin() {
        guard let muted = pendingSelfMute else { return }
        pendingSelfMute = nil
        noteSelfModeratorMuted(muted, isSpatial: true)
    }

    // MARK: Verbs

    /// Issue one moderator action for a row (or for the whole
    /// parcel — the `_all` forms take no target). The menu is
    /// only ever shown to a moderator, but the verb is still
    /// fail-closed: without a live session it reports "no
    /// session" and sends nothing, and a false from the core
    /// is a status line, never an exception dialog and never a
    /// reason to hide the menu (Windows spec §5.3). The
    /// effect arrives back over SLData as `"m"` frames — the
    /// shell never polls for it and never invents a
    /// confirmation from the POST itself.
    func perform(_ action: MacModerationAction, for participant: MacVoiceParticipant?) {
        guard let handler = moderateHandler else {
            report(.noSession, action: action, displayName: participant?.displayName ?? "all voices")
            return
        }
        let targetId = participant?.agentId
        let name = participant?.displayName ?? "all voices"
        Task {
            let result = await handler(action, targetId)
            report(result, action: action, displayName: name)
        }
    }

    /// The row's personal-mute affordance ("Mute for me
    /// only") — the SLData `"m"` frame via `setPeerMuted`,
    /// local only, never a moderator action (D-VMM-5). The
    /// status text says "for me only", never just "Mute".
    func togglePersonalMute(for participant: MacVoiceParticipant) {
        guard let handler = peerMuteHandler else {
            statusLine = "Personal mute needs a live session — no session connected."
            statusDetail = "This mutes them for you only; it is not a moderator action."
            return
        }
        let next = !personalMutedIds.contains(participant.agentId)
        if next {
            personalMutedIds.insert(participant.agentId)
        } else {
            personalMutedIds.remove(participant.agentId)
        }
        let name = participant.displayName
        Task {
            await handler(participant.agentId, next)
        }
        if next {
            statusLine = "Muted \(name) for me only."
            statusDetail = "A personal mute — other residents still hear them. It is not a moderator action."
        } else {
            statusLine = "Unmuted \(name) for me only."
            statusDetail = "A personal mute was cleared — other residents are unaffected."
        }
    }

    /// Stage new voice-processing settings (from the Settings
    /// pane) and hand them to the live session when one is
    /// attached. The core applies them at join and on update;
    /// the APM itself is the engine's (U-32's half).
    func stageVoiceProcessingSettings(_ settings: MacVoiceProcessingSettings) {
        stagedVoiceProcessingSettings = settings
        voiceProcessingHandler?(settings)
    }

    /// Reset on disconnect: participants, context, self-mute
    /// state and the status line all clear; the microphone
    /// returns to live (there is no moderator left to have
    /// cut it). Personal mutes clear too — they belong to a
    /// session's participant list, not to the account.
    func resetOnDisconnected() {
        participants = []
        moderationContext = nil
        trustInputs = [:]
        personalMutedIds = []
        selfMutedByModerator = false
        microphoneEnabled = true
        pendingSelfMute = nil
        statusLine = "Voice moderation: no session connected."
        statusDetail = "The participant list and the moderation menu appear once a voice session is connected."
    }

    private func report(_ result: MacModerateResult, action: MacModerationAction, displayName: String) {
        statusLine = result.statusLine(action: action, displayName: displayName)
        switch result {
        case .sent:
            statusDetail = "The effect arrives over SLData — the row's muted tag updates when the echo arrives, not before."
        case .capNotGranted:
            statusDetail = "The menu stays shown — the predicate does not read the cap, and a failed verb never hides it."
        case .requestFailed:
            statusDetail = "The request was attempted and failed. Nothing was muted or unmuted by this attempt."
        case .noSession:
            statusDetail = "No live session exists to moderate through yet."
        }
    }
}
