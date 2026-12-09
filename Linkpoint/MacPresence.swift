import Foundation

// MARK: - Presence & auto-response (mirror cycle 343)
//
// The PresenceAndLogsUi half of Android `a60b1d1c`
// ("feat(viewer): add new UI layout packs and movement
// preferences", v2.0.0.106 "Linkpoint 2.0.4") — the
// Online / Away / Busy presence state, the Away &
// Busy auto-reply messages, the Busy teleport
// auto-decline, and the multi-account alt switcher
// that rides with it. The ChatLogHistorySheet third
// of that file is cycle 340 (MacChatLogView) — NOT
// re-mirrored here.
//
// Fetched fresh from the `a60b1d1c` tree (`ac97d8af`)
// via the GitHub API this cycle and read in full:
//
//   * `core/.../tools/PresenceAndAo.kt`, blob
//     `983ef37b09264cc763f6e77f8c6354d93495f57d`
//     (454 lines, 17,013 B): `PresenceStatus`
//     (ONLINE / AWAY / BUSY + AWAY_ANIM_ID /
//     BUSY_ANIM_ID), `PresenceConfig`,
//     `PresenceAutoReplyPolicy` (10-minute
//     per-sender cooldown, 256-sender cap).
//   * `core/.../ViewerSession.kt`, blob
//     `f43ea556c8de61372c75d2bcd7fb547f9c09f111`
//     (287,671 B): `presenceConfig` (:248-250),
//     `setPresence` (:3617-3636),
//     `updatePresenceConfig` (:3638-3652), the
//     auto-reply send (:1777-1802, dialog
//     BUSY_AUTO_RESPONSE), the Busy lure decline
//     (:1904-1921, dialog DENY_LURE), and the
//     AgentControl.AWAY flag (:5958-5959).
//   * `core/.../net/Messages.kt`, blob
//     `d32489fcaa114c7511c43e518290b1b5991925df`
//     (100,567 B): `ImDialog` — BUSY_AUTO_RESPONSE
//     = 20, LURE_USER = 22, ACCEPT_LURE = 23,
//     DENY_LURE = 24 (the official viewer's
//     `EInstantMessage` in `llinstantmessage.h`).
//   * `app/.../ViewerHost.kt`, blob
//     `a545103611e0f825089b4340a1482bfd01ddaf7e`
//     (85,979 B): `setPresenceStatus` /
//     `updatePresenceSettings` (:1585-1605) and the
//     launch restore (:459-465, status ONLINE).
//   * `app/.../data/Prefs.kt`, blob
//     `10a46f9e9f8f4fd48556c54624927d67a1461fd9`
//     (31,367 B): `awayMessage` / `busyMessage` /
//     `busyAutoDeclineTp` (:576-590).
//   * `app/.../ui/PresenceAndLogsUi.kt`, blob
//     `71e9341289f48547fdc7451ec39af423a06b73b0`
//     (765 lines, 32,749 B): `PresenceStatusChip`,
//     `PresenceSettingsDialog`,
//     `AltAccountSwitcherDialog` (+ the cycle-340
//     `ChatLogHistorySheet`), and the MoreScreens
//     profile dot (:234, :298-301, :359).
//
// macOS decisions (D-C343-*; full text in
// docs/MIRROR-CYCLE-343.md):
//   * D-C343-1: this file is a verbatim Swift port
//     of the trunk's `PresenceStatus` /
//     `PresenceConfig` / `PresenceAutoReplyPolicy`
//     (the Android CORE module — linkpoint-base has
//     NONE of it: no `presenceConfig`, no
//     `setPresence`, no `updatePresenceConfig` in
//     base `ViewerSession.kt` at local `c7a163f`).
//     Labels, defaults, the 10-minute cooldown,
//     the 256-sender cap, and the suppression rules
//     are the trunk's, word for word.
//   * D-C343-2: the Away / Busy animation UUIDs
//     come from the in-tree `MacBuiltInAnimations`
//     table (`away` / `doNotDisturb`), itself
//     verified against the official viewer's
//     llanimationstates.cpp — the same UUIDs the
//     trunk's `PresenceStatus` companions carry.
//     No new UUID literal is introduced here.
//   * D-C343-3: the LIVE arm — auto-reply sends,
//     Busy lure declines, and the AgentControl.AWAY
//     flag on agent updates — is BASE-BLOCKED
//     (B343-1..B343-3 in the cycle record): base
//     `ImDialog` has no BUSY_AUTO_RESPONSE /
//     LURE_USER / DENY_LURE, base `sendInstantMessage`
//     hardcodes dialog 0, and base `sendAgentUpdate`
//     / `controlFlags` are private. The adapter
//     applies what the shell CAN do (the Away /
//     Busy animation sync through the public
//     `startAnimation` / `stopAnimation` pair) and
//     says plainly what waits on base — it never
//     fakes a send.
//   * D-C343-4: persistence keys match the trunk's
//     `Prefs` keys verbatim
//     (`presence_away_message` /
//     `presence_busy_message` /
//     `presence_busy_auto_decline_tp`) in
//     UserDefaults, with the trunk's 500-character
//     cap on the messages. Status itself is NOT
//     persisted — the trunk restores ONLINE on
//     every launch, and so does this shell.
//   * D-C343-5: the ChatLogHistorySheet third of
//     PresenceAndLogsUi.kt is cycle 340
//     (MacChatLogView) and is NOT touched here.
//   * D-C343-6: mounts are macOS parameters, not
//     an Android copy: the Presence window + the
//     Switch Alt window (Window menu entries, the
//     chat-log precedent), and a presence button in
//     the session scaffold's window-button row (the
//     trunk's ChatScreen chip, translated). The
//     docked-root header chip is a follow-up — the
//     docked header lives in DockedSessionWindow,
//     out of this chunk's scope.
//   * D-C343-7: the alt switcher reads
//     `LoginViewModel.savedAccounts` (cycle 341)
//     and calls its `switchToSavedAccount` /
//     `removeSavedAccount` — the cycle-341 gates
//     (Keychain hash + per-grid ToS) are reused,
//     not re-implemented. The key icon means a
//     Keychain hash exists (the trunk's
//     `savedPassword` non-empty check).
//   * D-C343-8: no Swift test file ships in the
//     repo (no test target exists — the
//     ENABLE_TESTABILITY-only precedent); the
//     policy + config are verified by an
//     independent Python re-implementation run
//     against the trunk's `PresenceAndAoTest.kt`
//     vectors (see the cycle record).
//
// FIRST-XCODE-BUILD note: no Swift toolchain exists
// on this VM — this file is balance-checked and
// vector-traced, never compiled (Apple proof pending,
// as in prior cycles).

// MARK: - Presence status

/// Resident online presence state, mirrored to the
/// simulator (AgentControl.AWAY + the standard SL
/// Away / Busy built-in animations) and used to
/// trigger rate-limited IM auto-responses — the
/// trunk's `PresenceStatus`, verbatim.
public enum MacPresenceStatus: String, CaseIterable, Identifiable {
    case online = "ONLINE"
    case away = "AWAY"
    case busy = "BUSY"

    public var id: String { rawValue }

    /// The trunk's `label` — "Busy (Do Not Disturb)"
    /// in full, not the short form.
    public var label: String {
        switch self {
        case .online: return "Online"
        case .away: return "Away"
        case .busy: return "Busy (Do Not Disturb)"
        }
    }

    /// The trunk's `shortLabel` — what the
    /// auto-reply echo tags a sent reply with
    /// ("[Auto-Reply · Busy] …").
    public var shortLabel: String {
        switch self {
        case .online: return "Online"
        case .away: return "Away"
        case .busy: return "Busy"
        }
    }

    /// The built-in animation the trunk starts while
    /// in this status (none while Online) — the
    /// `MacBuiltInAnimations` table, verified against
    /// the official viewer's llanimationstates.cpp.
    public var animationUuidString: String? {
        switch self {
        case .online: return nil
        case .away: return MacBuiltInAnimations.away
        case .busy: return MacBuiltInAnimations.doNotDisturb
        }
    }

    /// The trunk's `fromKey` — case-insensitive,
    /// anything unknown falls back to Online.
    public static func fromKey(_ raw: String?) -> MacPresenceStatus {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return .online
        }
        return allCases.first(where: { $0.rawValue.caseInsensitiveCompare(raw) == .orderedSame }) ?? .online
    }
}

// MARK: - Presence config

/// Editable presence configuration, persisted
/// locally — the trunk's `PresenceConfig`, verbatim.
/// Status itself is session-lived: it always starts
/// Online (the trunk's launch restore), and only
/// the messages + the decline flag are stored.
public struct MacPresenceConfig: Equatable {
    public static let defaultAwayMessage = "I am currently away from my device and will reply when I return."
    public static let defaultBusyMessage = "I am in Busy mode right now and cannot respond to messages."

    /// The trunk's `Prefs` 500-character cap on both
    /// messages (`.take(500)`).
    public static let maxMessageLength = 500

    public var status: MacPresenceStatus
    public var awayMessage: String
    public var busyMessage: String
    public var busyAutoDeclineTp: Bool

    public init(
        status: MacPresenceStatus = .online,
        awayMessage: String = defaultAwayMessage,
        busyMessage: String = defaultBusyMessage,
        busyAutoDeclineTp: Bool = true
    ) {
        self.status = status
        self.awayMessage = awayMessage
        self.busyMessage = busyMessage
        self.busyAutoDeclineTp = busyAutoDeclineTp
    }

    /// The trunk's `activeAutoReplyText()` — nil
    /// while Online; a blank custom message falls
    /// back to the default for the status.
    public func activeAutoReplyText() -> String? {
        switch status {
        case .online:
            return nil
        case .away:
            let trimmed = awayMessage.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? Self.defaultAwayMessage : trimmed
        case .busy:
            let trimmed = busyMessage.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? Self.defaultBusyMessage : trimmed
        }
    }

    /// The trunk's cap, applied the same way
    /// (`take(500)` — a prefix, never an error).
    public static func capped(_ message: String) -> String {
        String(message.prefix(maxMessageLength))
    }
}

// MARK: - Auto-reply rate limiter

/// Pure, loop-safe IM auto-responder rate limiter —
/// the trunk's `PresenceAutoReplyPolicy`, verbatim.
/// Sends at most one auto-response per unique sender
/// within `cooldownMs` (default 10 minutes), and
/// suppresses replies to self, group messages,
/// system / object IMs, or other auto-responses.
/// The live arm that CALLS this lives in the core's
/// `onInstantMessage` on the trunk; on macOS it
/// waits on the base presence surface (B343-2),
/// so nothing calls it yet — but the policy object
/// is the port the base-landing cycle wires in, and
/// its rules are verified by this cycle's vector
/// check.

public final class MacPresenceAutoReplyPolicy {
    public static let defaultCooldownMs: Int64 = 10 * 60 * 1_000
    private static let maxTrackedSenders = 256

    public let cooldownMs: Int64

    /// Insertion-ordered sender history: the last
    /// reply time per sender, eldest first — the
    /// trunk's `LinkedHashMap` (insertion order, NOT
    /// access order: re-putting a sender does not
    /// move it).
    private var lastRepliedBySender: [UUID: Int64] = [:]
    private var senderOrder: [UUID] = []

    public init(cooldownMs: Int64 = defaultCooldownMs) {
        self.cooldownMs = cooldownMs
    }

    public func clearHistory() {
        lastRepliedBySender = [:]
        senderOrder = []
    }

    /// The auto-response text to send for an incoming
    /// IM, or nil if no auto-reply should be sent —
    /// the trunk's `evaluateReply`, verbatim,
    /// including the clock-skew edge: a reply time in
    /// the FUTURE (negative diff) does NOT suppress,
    /// because the trunk's `in 0L until cooldownMs`
    /// range excludes it.
    public func evaluateReply(
        config: MacPresenceConfig,
        senderId: UUID,
        selfId: UUID?,
        fromGroup: Bool,
        isStandardAgentIm: Bool,
        nowMs: Int64
    ) -> String? {
        guard let reply = config.activeAutoReplyText() else { return nil }
        guard isStandardAgentIm, !fromGroup else { return nil }
        guard senderId != macPresenceZeroUuid, senderId != selfId else { return nil }
        if let prev = lastRepliedBySender[senderId] {
            let diff = nowMs - prev
            if diff >= 0 && diff < cooldownMs { return nil }
        }
        lastRepliedBySender[senderId] = nowMs
        if !senderOrder.contains(senderId) {
            senderOrder.append(senderId)
        }
        if senderOrder.count > Self.maxTrackedSenders, let eldest = senderOrder.first {
            senderOrder.removeFirst()
            lastRepliedBySender.removeValue(forKey: eldest)
        }
        return reply
    }
}

/// The zero UUID the policy compares senders
/// against (`UUID(0, 0)` on the trunk) — the
/// in-tree zero constant, not a new literal.
private let macPresenceZeroUuid = UUID(uuidString: macAoZeroUuid)!

// MARK: - Persistence

/// The presence store: the trunk's `Prefs`
/// presence keys, verbatim, in UserDefaults.
/// Status is deliberately NOT stored (see
/// `MacPresenceConfig` — every launch starts
/// Online, the trunk's restore rule).
public enum MacPresenceStore {
    public static let awayMessageKey = "presence_away_message"
    public static let busyMessageKey = "presence_busy_message"
    public static let busyAutoDeclineTpKey = "presence_busy_auto_decline_tp"

    /// Load the stored messages + flag, with the
    /// status always Online (the trunk's launch
    /// restore, `ViewerHost.kt:459-465`).
    public static func loadConfig(defaults: UserDefaults = .standard) -> MacPresenceConfig {
        let away = defaults.string(forKey: awayMessageKey) ?? MacPresenceConfig.defaultAwayMessage
        let busy = defaults.string(forKey: busyMessageKey) ?? MacPresenceConfig.defaultBusyMessage
        let decline = defaults.object(forKey: busyAutoDeclineTpKey) as? Bool ?? true
        return MacPresenceConfig(
            status: .online,
            awayMessage: MacPresenceConfig.capped(away),
            busyMessage: MacPresenceConfig.capped(busy),
            busyAutoDeclineTp: decline)
    }

    /// Persist the messages + flag at once (the
    /// trunk's `updatePresenceSettings` write).
    /// Status is never written.
    public static func saveConfig(_ config: MacPresenceConfig, defaults: UserDefaults = .standard) {
        defaults.set(MacPresenceConfig.capped(config.awayMessage), forKey: awayMessageKey)
        defaults.set(MacPresenceConfig.capped(config.busyMessage), forKey: busyMessageKey)
        defaults.set(config.busyAutoDeclineTp, forKey: busyAutoDeclineTpKey)
    }
}
