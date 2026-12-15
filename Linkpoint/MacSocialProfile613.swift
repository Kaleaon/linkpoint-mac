import Foundation

// Mirror cycle 613 (macOS): Apple PR #207 (origin 722483d7)
// social/profile/contacts/llTextBox, translated to macOS
// parameters -- never an iOS copy: the profile surface is a
// resizable auxiliary window / sidebar inspector driven by
// mouse + keyboard (menu-bar People commands, Return submits,
// Escape dismisses), contacts are a desktop table with a
// search field, and no touch target, safe-area, single-window
// sheet, or iOS entitlement assumption travels. This file is
// the pure shell policy those surfaces bind to; live base
// verbs (requestProfile / sendFriendRequest / muteStore /
// PendingOffer reconstruction) are adapter work, labelled
// catch-up in docs/MIRROR-CYCLE-613.md. No protocol behaviour
// is invented: field names, the AgentProfile LLSD keys, the
// 254-byte llTextBox cap, and the marker-substitution reply
// are the origin's exactly. UNVERIFIED-ON-APPLE (no Xcode).

/// Load state for grid-fetched profile details. Never
/// fabricates grid data when disconnected or unresolved.
enum MacResidentProfileLoadState613: Equatable {
    case loading
    case pendingBaseVerb
    case loaded
    case unavailable(String)
}

struct MacResidentProfilePick613: Identifiable, Equatable {
    var id: UUID
    var name: String
    var description: String = ""
    var simName: String = ""
    var snapshotId: UUID?
}

struct MacResidentProfileGroup613: Identifiable, Equatable {
    var id: UUID
    var name: String
    var title: String = ""
    var insigniaId: UUID?
}

/// Grid-fetched profile payload (origin ResidentProfileDetails).
struct MacResidentProfileDetails613: Equatable {
    var bio: String?
    var firstLifeBio: String?
    var bornOn: String?
    var partnerId: UUID?
    var profileUrl: String?
    var imageId: UUID?
    var firstLifeImageId: UUID?
    var picks: [MacResidentProfilePick613] = []
    var groups: [MacResidentProfileGroup613] = []
    var allowPublish: Bool = true
}

/// Editable self-profile fields (AgentProfile capability PUT).
struct MacResidentProfileEditDraft613: Equatable {
    var about: String
    var firstLifeAbout: String = ""
    var allowPublish: Bool = true
}

/// One server-synced mute-list entry (origin flags default 0xF).
struct MacMutedResidentEntry613: Identifiable, Equatable {
    var id: UUID
    var name: String
    var flags: Int = 0xF
}

struct MacResidentProfile613: Identifiable, Equatable {
    /// All-zeros UUID for an unresolved name -- never a
    /// fabricated random UUID (origin PR #207 rule).
    static let nilUUID = UUID(
        uuidString: "00000000-0000-0000-0000-000000000000")!

    var id: UUID
    var displayName: String
    var isFriend: Bool
    var isOnline: Bool?
    var distanceMeters: Double?
    var sharedGroups: [String]
    var bio: String?
    var firstLifeBio: String?
    var bornOn: String?
    var partnerId: UUID?
    var profileUrl: String?
    var imageId: UUID?
    var firstLifeImageId: UUID?
    var picks: [MacResidentProfilePick613]
    var groups: [MacResidentProfileGroup613]
    var allowPublish: Bool
    var isMuted: Bool
    var isSelf: Bool
    var loadState: MacResidentProfileLoadState613

    var hasValidUUID: Bool { id != Self.nilUUID }

    init(id: UUID, displayName: String, isFriend: Bool,
         isOnline: Bool?, distanceMeters: Double?,
         sharedGroups: [String], bio: String? = nil,
         firstLifeBio: String? = nil, bornOn: String? = nil,
         partnerId: UUID? = nil, profileUrl: String? = nil,
         imageId: UUID? = nil, firstLifeImageId: UUID? = nil,
         picks: [MacResidentProfilePick613] = [],
         groups: [MacResidentProfileGroup613] = [],
         allowPublish: Bool = true, isMuted: Bool = false,
         isSelf: Bool = false,
         loadState: MacResidentProfileLoadState613
             = .pendingBaseVerb) {
        self.id = id
        self.displayName = displayName
        self.isFriend = isFriend
        self.isOnline = isOnline
        self.distanceMeters = distanceMeters
        self.sharedGroups = sharedGroups
        self.bio = bio
        self.firstLifeBio = firstLifeBio
        self.bornOn = bornOn
        self.partnerId = partnerId == Self.nilUUID
            ? nil : partnerId
        self.profileUrl = profileUrl
        self.imageId = imageId == Self.nilUUID ? nil : imageId
        self.firstLifeImageId = firstLifeImageId == Self.nilUUID
            ? nil : firstLifeImageId
        self.picks = picks
        self.groups = groups
        self.allowPublish = allowPublish
        self.isMuted = isMuted
        self.isSelf = isSelf
        self.loadState = loadState
    }
}

struct MacFriendEntry613: Equatable {
    var id: UUID
    var name: String
    var isOnline: Bool
}

struct MacNearbyEntry613: Equatable {
    var id: UUID
    var name: String
    var distanceMeters: Double?
}

enum MacSocialProfile613 {
    // MARK: Profile assembly (origin ResidentProfileBuilder)

    /// Name resolution: friend name, else nearby name, else
    /// fallback. Group names: explicit shared groups win,
    /// else fetched profile groups (empties dropped). Bio:
    /// fetched details win over a locally supplied bio.
    static func buildProfile(
        id: UUID, fallbackName: String,
        friends: [MacFriendEntry613],
        nearby: [MacNearbyEntry613],
        sharedGroups: [String] = [], bio: String? = nil,
        details: MacResidentProfileDetails613? = nil,
        isMuted: Bool = false, isSelf: Bool = false,
        loadState: MacResidentProfileLoadState613
            = .pendingBaseVerb
    ) -> MacResidentProfile613 {
        let friend = friends.first(where: { $0.id == id })
        let nearbyAvatar = nearby.first(where: { $0.id == id })
        let name: String = {
            if let friend, !friend.name.isEmpty {
                return friend.name
            }
            if let nearbyAvatar, !nearbyAvatar.name.isEmpty {
                return nearbyAvatar.name
            }
            return fallbackName
        }()
        let resolvedGroups = details?.groups ?? []
        let resolvedGroupNames = sharedGroups.isEmpty
            ? resolvedGroups.map(\.name).filter { !$0.isEmpty }
            : sharedGroups
        return MacResidentProfile613(
            id: id, displayName: name,
            isFriend: friend != nil,
            isOnline: friend?.isOnline,
            distanceMeters: nearbyAvatar?.distanceMeters,
            sharedGroups: resolvedGroupNames,
            bio: details?.bio ?? bio,
            firstLifeBio: details?.firstLifeBio,
            bornOn: details?.bornOn,
            partnerId: details?.partnerId,
            profileUrl: details?.profileUrl,
            imageId: details?.imageId,
            firstLifeImageId: details?.firstLifeImageId,
            picks: details?.picks ?? [],
            groups: resolvedGroups,
            allowPublish: details?.allowPublish ?? true,
            isMuted: isMuted, isSelf: isSelf,
            loadState: loadState)
    }

    /// Initial load state on open. Disconnected never
    /// fabricates; cached details show loaded; an unresolved
    /// nilUUID is unavailable immediately (the origin leaves
    /// it in .loading forever because refresh early-returns
    /// -- not copied).
    static func initialLoadState(
        id: UUID, hasSession: Bool, hasCachedDetails: Bool
    ) -> MacResidentProfileLoadState613 {
        if id == MacResidentProfile613.nilUUID {
            return .unavailable(
                "Resident UUID is not available.")
        }
        if !hasSession {
            return .unavailable(
                "Not connected to Second Life.")
        }
        return hasCachedDetails ? .loaded : .loading
    }

    enum GatewayKind: Equatable {
        case live, unsupported, failed
    }

    /// Refresh outcome -> load state (origin mapping):
    /// unsupported from a pending-base gateway stays
    /// pendingBaseVerb; any other unsupported/failed is
    /// unavailable with its reason.
    static func loadStateAfterRefresh(
        kind: GatewayKind, reason: String,
        gatewayPendingBase: Bool
    ) -> MacResidentProfileLoadState613 {
        switch kind {
        case .live:
            return .loaded
        case .unsupported:
            return gatewayPendingBase
                ? .pendingBaseVerb : .unavailable(reason)
        case .failed:
            return .unavailable(reason)
        }
    }

    /// A fetch completion applies only to the profile still
    /// open AND the generation that requested it (the origin
    /// guards by id only, so a stale same-id fetch can
    /// overwrite a newer one -- not copied).
    static func shouldApplyFetch(
        currentId: UUID?, fetchId: UUID,
        currentGeneration: Int, fetchGeneration: Int
    ) -> Bool {
        currentId == fetchId
            && currentGeneration == fetchGeneration
    }

    // MARK: Profile actions (desktop menu/inspector surface)

    enum ProfileAction: String, Equatable {
        case message, copyUUID, addFriend, removeFriend, pay,
             offerTeleport, mute, unmute, editProfile
    }

    /// Self + valid UUID: edit + copy only. Other + valid:
    /// message, copy, add/remove friend, pay (two-step
    /// payment flow), offer teleport, mute/unmute.
    /// Unresolved nilUUID: no grid action at all.
    static func profileActions(
        _ profile: MacResidentProfile613
    ) -> [ProfileAction] {
        guard profile.hasValidUUID else { return [] }
        if profile.isSelf {
            return [.editProfile, .copyUUID]
        }
        return [.message, .copyUUID,
                profile.isFriend ? .removeFriend : .addFriend,
                .pay, .offerTeleport,
                profile.isMuted ? .unmute : .mute]
    }

    // MARK: Gateway honesty (origin PendingBase gateway)

    enum SocialVerb: String, Equatable {
        case fetchProfile, updateOwnProfile, sendFriendRequest,
             removeFriend, offerTeleport, requestMuteList,
             muteResident, unmuteResident
    }

    struct GatewayDecision: Equatable {
        var kind: GatewayKind
        var message: String
    }

    /// Pending-base gateway: no session is a failure, a
    /// session without the live verb is unsupported -- the
    /// two are never conflated, and no verb fakes success.
    static func pendingGatewayDecision(
        verb: SocialVerb, hasSession: Bool
    ) -> GatewayDecision {
        guard hasSession else {
            return GatewayDecision(
                kind: .failed,
                message: "Not connected to Second Life.")
        }
        let message: String
        switch verb {
        case .fetchProfile:
            message = "Grid profile service is not connected."
        case .updateOwnProfile:
            message = "Profile editing is not available "
                + "without an active grid connection."
        case .sendFriendRequest:
            message = "Friend requests require an active "
                + "grid connection."
        case .removeFriend:
            message = "Removing friends requires an active "
                + "grid connection."
        case .offerTeleport:
            message = "Teleport offers require an active "
                + "grid connection."
        case .requestMuteList:
            message = "Mute list sync requires an active "
                + "grid connection."
        case .muteResident:
            message = "Muting residents requires an active "
                + "grid connection."
        case .unmuteResident:
            message = "Unmuting residents requires an active "
                + "grid connection."
        }
        return GatewayDecision(kind: .unsupported,
                               message: message)
    }

    /// Optimistic local state changes (remove friend, mute,
    /// unmute) apply only on a live outcome.
    static func shouldApplyLocalMutation(
        kind: GatewayKind
    ) -> Bool {
        kind == .live
    }

    // MARK: AgentProfile edit codec + capability URL

    /// LLSD XML for the AgentProfile PUT (origin keys
    /// verbatim, full XML escaping, allow_publish 1/0).
    static func encodeAgentProfileUpdate(
        _ draft: MacResidentProfileEditDraft613
    ) -> String {
        let publishTag = draft.allowPublish
            ? "<boolean>1</boolean>" : "<boolean>0</boolean>"
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <llsd><map>\
        <key>sl_about_text</key><string>\(xmlEscape(draft.about))</string>\
        <key>fl_about_text</key><string>\(xmlEscape(draft.firstLifeAbout))</string>\
        <key>allow_publish</key>\(publishTag)\
        </map></llsd>
        """
    }

    static func xmlEscape(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for char in text {
            switch char {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&apos;"
            default: out.append(char)
            }
        }
        return out
    }

    /// AgentProfile capability URL for one agent: missing or
    /// blank capability is unsupported (nil), trailing
    /// slashes are stripped, agent id is lowercase.
    static func agentProfileUpdateURL(
        capabilityBase: String?, agentId: UUID
    ) -> String? {
        var base = (capabilityBase ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard !base.isEmpty else { return nil }
        return base + "/"
            + agentId.uuidString.lowercased()
    }

    // MARK: Fetched-profile field mapping (origin bridge)

    static func nilIfEmpty(_ text: String) -> String? {
        text.isEmpty ? nil : text
    }

    /// allow_publish is profile flag bit 0x01.
    static func allowPublish(flags: Int) -> Bool {
        (flags & 0x01) != 0
    }

    /// Picks are capped at 12 on fetch (origin prefix(12)).
    static let maxProfilePicks = 12

    // MARK: llTextBox reply (origin ScriptDialogQueue)

    enum TextBoxRefusal: Equatable {
        case notTextBox
        case empty
        case tooLong(byteCount: Int)
    }

    struct TextBoxReply: Equatable {
        var buttonIndex: Int
        var buttonLabel: String
    }

    enum TextBoxOutcome: Equatable {
        case sent(TextBoxReply)
        case refused(TextBoxRefusal)
    }

    /// Validate a text-box answer: marker button present,
    /// non-empty, at most 254 UTF-8 bytes. Valid input is
    /// .sent with the marker's index and the typed label;
    /// the caller dequeues only on .sent.
    static func textBoxReply(
        buttons: [String], text: String
    ) -> TextBoxOutcome {
        guard let index = buttons.firstIndex(
            of: MacScriptDialog.textBoxMarker) else {
            return .refused(.notTextBox)
        }
        guard !text.isEmpty else {
            return .refused(.empty)
        }
        let byteCount = macScriptDialogReplyByteCount(text)
        guard byteCount <= MacScriptDialog.maxReplyBytes else {
            return .refused(.tooLong(byteCount: byteCount))
        }
        return .sent(TextBoxReply(buttonIndex: index,
                                  buttonLabel: text))
    }

    static func shouldDequeueTextBox(
        _ outcome: TextBoxOutcome
    ) -> Bool {
        if case .sent = outcome { return true }
        return false
    }

    /// Marker substitution (origin SessionBridge): the
    /// reconstructed offer's button list is the original
    /// with the marker slot replaced by the typed text, so
    /// respondToScriptDialog(index) sends ScriptDialogReply
    /// (Low 191) carrying the text -- no ChatFromViewer
    /// substitution, every other button preserved.
    static func substitutedButtons(
        buttons: [String], reply: TextBoxReply
    ) -> [String]? {
        guard reply.buttonIndex >= 0,
              reply.buttonIndex < buttons.count else {
            return nil
        }
        var updated = buttons
        updated[reply.buttonIndex] = reply.buttonLabel
        return updated
    }
}

// MARK: - Unified contacts directory (origin merger)

struct MacFriendRow613: Equatable {
    var id: UUID
    var name: String
    var online: Bool
}

struct MacLocalContact613: Identifiable, Equatable {
    var id: UUID
    var name: String
    var residentUUID: String?
    var notes: String = ""
    var slurl: String = ""

    var parsedResidentUUID: UUID? {
        residentUUID.flatMap { UUID(uuidString: $0) }
    }

    var validSlurlURL: URL? {
        guard let url = URL(string: slurl),
              let scheme = url.scheme?.lowercased(),
              ["secondlife", "http", "https"].contains(scheme),
              let host = url.host, !host.isEmpty else {
            return nil
        }
        return url
    }
}

struct MacContactDirectoryEntry613: Identifiable, Equatable {
    var id: String
    var displayName: String
    var residentId: UUID?
    var isFriend: Bool
    var isOnline: Bool
    var localContact: MacLocalContact613?

    var notes: String { localContact?.notes ?? "" }
    var slurl: String { localContact?.slurl ?? "" }
    var validSlurlURL: URL? { localContact?.validSlurlURL }
}

enum MacContactsDirectory613 {
    /// Merge synced grid friends with local contacts: a
    /// local contact matches a friend by parsed UUID when
    /// it has one, else by case-insensitive name; each
    /// local is consumed once. Blank friend names fall back
    /// to the matched local name, then the UUID string.
    /// Sort: friends before local-only, online friends
    /// first, then localized name, then id. Query filters
    /// name / UUID / notes / SLurl (case-insensitive).
    static func merge(
        friends: [MacFriendRow613],
        localContacts: [MacLocalContact613],
        query: String = ""
    ) -> [MacContactDirectoryEntry613] {
        var remainingLocals = localContacts
        var merged: [MacContactDirectoryEntry613] = []

        for friend in friends {
            let localIndex = remainingLocals.firstIndex { local in
                if let parsed = local.parsedResidentUUID {
                    return parsed == friend.id
                }
                return local.name.caseInsensitiveCompare(
                    friend.name) == .orderedSame
            }
            let matchedLocal: MacLocalContact613? =
                localIndex.map { remainingLocals.remove(at: $0) }
            let resolvedName = friend.name
                .trimmingCharacters(
                    in: .whitespacesAndNewlines).isEmpty
                ? (matchedLocal?.name ?? friend.id.uuidString)
                : friend.name
            merged.append(MacContactDirectoryEntry613(
                id: "friend-"
                    + friend.id.uuidString.lowercased(),
                displayName: resolvedName,
                residentId: friend.id,
                isFriend: true,
                isOnline: friend.online,
                localContact: matchedLocal))
        }

        for local in remainingLocals {
            merged.append(MacContactDirectoryEntry613(
                id: "local-" + local.id.uuidString.lowercased(),
                displayName: local.name,
                residentId: local.parsedResidentUUID,
                isFriend: false,
                isOnline: false,
                localContact: local))
        }

        let sorted = merged.sorted { lhs, rhs in
            if lhs.isFriend != rhs.isFriend {
                return lhs.isFriend && !rhs.isFriend
            }
            if lhs.isFriend && lhs.isOnline != rhs.isOnline {
                return lhs.isOnline && !rhs.isOnline
            }
            let nameOrder = lhs.displayName
                .localizedCaseInsensitiveCompare(rhs.displayName)
            if nameOrder != .orderedSame {
                return nameOrder == .orderedAscending
            }
            return lhs.id < rhs.id
        }

        let trimmed = query.trimmingCharacters(
            in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return sorted }
        let needle = trimmed.lowercased()
        return sorted.filter { entry in
            entry.displayName.lowercased().contains(needle)
                || (entry.residentId?.uuidString
                    .lowercased().contains(needle) ?? false)
                || entry.notes.lowercased().contains(needle)
                || entry.slurl.lowercased().contains(needle)
        }
    }
}
