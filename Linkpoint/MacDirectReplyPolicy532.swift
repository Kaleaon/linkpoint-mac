import Foundation

// Mirror cycle 532 (macOS): Android PR #381 (merge
// 3bb6ed93) inline direct-reply on IM / group-chat
// notifications, translated to macOS parameters.
// Android RemoteInput becomes a UNTextInputNotification-
// Action spec (identifier/title/placeholder only — no
// UserNotifications import, no live posting); the
// non-exported BroadcastReceiver becomes the app's own
// UNUserNotificationCenter delegate response, routed by
// category + thread identifier (cycle 512 channels:
// private_im / group_chat) instead of a PendingIntent.
// Replying must not foreground any window (multi-window:
// the key window, if any, stays as it is), but macOS
// text-input actions require authentication, unlike
// Android's generated-replies allowance, which has no
// macOS equivalent and is dropped. Pure policy only.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.
//
// Credited prior work, untouched: MacBackground-
// Notification512 (channels, thread ids, deep-link
// route incl. reconnect flag), cycle 426/434
// notification centre. This slice adds only the #381
// delta: reply target/request, userInfo round-trip,
// dispatch routing, outgoing-reply recording without
// unread inflation, sent/disconnected update plans,
// and the ViewerHost reconnect decision.
//
// Android defects recorded, NOT copied:
//  (1) Unresolved sessionId peer returns Ignored with
//      no notification update, leaving the inline
//      reply spinner hanging. Here it is a
//      disconnected/failure update.
//  (2) A null host still reports Sent (send closures
//      no-op). Here dispatch requires an available
//      sender, checked before any send.
//  (3) Group reply target is built from channel alone
//      (private IM also checks destination); a
//      mismatched deep link could reply to the wrong
//      conversation. Here category and destination
//      must agree.
//  (4) Sent text is uncapped while the recorded line
//      truncates, so notification and wire disagree.
//      Here one sanitized text is used for both.
//  (5) Disconnected fallback re-posts only the reply,
//      dropping tracked history. The update plan
//      carries history lines when tracked.

enum MacDirectReplyPolicy532 {

    static let actionIdentifier = "linkpoint.directReply"
    static let reconnectActionIdentifier =
        "linkpoint.directReply.reconnect"
    static let replyTitle = "Reply"
    static let selfLabel = "You"
    static let disconnectedText =
        "Reply not sent — disconnected. Tap to reconnect."
    static let reconnectTitle = "Reconnect"

    // userInfo keys (Android EXTRA_* equivalents).
    static let keyTargetType = "linkpoint_direct_reply_target_type"
    static let keyPeerId = "linkpoint_direct_reply_peer_id"
    static let keySessionId = "linkpoint_direct_reply_session_id"
    static let keyGroupId = "linkpoint_direct_reply_group_id"
    static let keyTitle = "linkpoint_direct_reply_title"
    static let typePrivateIm = "private_im"
    static let typeGroupChat = "group_chat"

    enum Target: Equatable {
        case privateIm(peerId: UUID?, sessionId: UUID?,
                       peerName: String)
        case groupChat(groupId: UUID, groupName: String)

        var conversationTitle: String {
            switch self {
            case .privateIm(_, _, let name):
                return name.trimmingCharacters(
                    in: .whitespaces).isEmpty
                    ? "Resident" : name
            case .groupChat(_, let name):
                return name.trimmingCharacters(
                    in: .whitespaces).isEmpty
                    ? "Group" : name
            }
        }

        var isGroup: Bool {
            if case .groupChat = self { return true }
            return false
        }

        /// Cycle-512 category/channel identifier.
        var categoryIdentifier: String {
            isGroup ? "group_chat" : "private_im"
        }

        /// Cycle-512 thread identifier; nil when a
        /// private IM has neither peer nor session id.
        var threadIdentifier: String? {
            switch self {
            case .privateIm(let peer, let session, _):
                guard let id = peer ?? session else {
                    return nil
                }
                return "im:\(id.uuidString.lowercased())"
            case .groupChat(let group, _):
                return "group:\(group.uuidString.lowercased())"
            }
        }
    }

    struct Request: Equatable {
        var target: Target
        var replyText: String
    }

    /// Trim; blank replies are rejected (Android
    /// sanitizeReplyText).
    static func sanitize(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(
            in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func userInfo(for target: Target)
        -> [String: String] {
        var info: [String: String] = [:]
        switch target {
        case .privateIm(let peer, let session, let name):
            info[keyTargetType] = typePrivateIm
            if let peer {
                info[keyPeerId] = peer.uuidString
            }
            if let session {
                info[keySessionId] = session.uuidString
            }
            if sanitize(name) != nil {
                info[keyTitle] = name
            }
        case .groupChat(let group, let name):
            info[keyTargetType] = typeGroupChat
            info[keyGroupId] = group.uuidString
            if sanitize(name) != nil {
                info[keyTitle] = name
            }
        }
        return info
    }

    /// Parse a delegate response: userInfo + the text
    /// the resident typed. Invalid UUIDs, unknown
    /// types, missing ids and blank text all reject.
    static func parse(userInfo: [String: String],
                      replyText: String?) -> Request? {
        guard let text = sanitize(replyText) else {
            return nil
        }
        let title = sanitize(userInfo[keyTitle]) ?? ""
        switch userInfo[keyTargetType] {
        case typePrivateIm:
            let peer = uuid(userInfo[keyPeerId])
            let session = uuid(userInfo[keySessionId])
            guard peer != nil || session != nil else {
                return nil
            }
            return Request(
                target: .privateIm(peerId: peer,
                                   sessionId: session,
                                   peerName: title),
                replyText: text)
        case typeGroupChat:
            guard let group = uuid(userInfo[keyGroupId])
            else { return nil }
            return Request(
                target: .groupChat(groupId: group,
                                   groupName: title),
                replyText: text)
        default:
            return nil
        }
    }

    private static func uuid(_ raw: String?) -> UUID? {
        guard let clean = sanitize(raw) else { return nil }
        return UUID(uuidString: clean)
    }

    // MARK: Action spec (UNTextInputNotificationAction)

    struct ActionSpec: Equatable {
        var identifier: String
        var title: String
        var textInputButtonTitle: String
        var textInputPlaceholder: String
        var requiresForeground: Bool
        var requiresAuthentication: Bool
        var categoryIdentifier: String
        var threadIdentifier: String?
    }

    /// Reply action for a conversation notification.
    /// Nil when the target cannot be threaded (defect
    /// (3): category/destination must agree, checked by
    /// the caller passing its destination kind).
    static func actionSpec(
        for target: Target,
        destinationIsGroup: Bool
    ) -> ActionSpec? {
        guard target.isGroup == destinationIsGroup,
              let thread = target.threadIdentifier
        else { return nil }
        return ActionSpec(
            identifier: actionIdentifier,
            title: replyTitle,
            textInputButtonTitle: replyTitle,
            textInputPlaceholder: replyTitle,
            requiresForeground: false,
            requiresAuthentication: true,
            categoryIdentifier: target.categoryIdentifier,
            threadIdentifier: thread)
    }

    // MARK: Dispatch

    enum Outcome: Equatable {
        case sent, disconnected, ignored
    }

    enum SendFailure: Error { case notConnected }

    /// Route a parsed request. Disconnected, sender
    /// unavailable, unresolved peer and a throwing
    /// send (Android IllegalStateException from
    /// requireConnected) all produce the failure
    /// update — never a silent hang (defects (1)(2)).
    static func dispatch(
        _ request: Request?,
        connected: Bool,
        senderAvailable: Bool,
        resolvePeer: (UUID) -> UUID?,
        sendPrivate: (UUID, String, String?) throws -> Void,
        sendGroup: (UUID, String) throws -> Void,
        onSent: (Request) -> Void,
        onDisconnected: (Request) -> Void
    ) -> Outcome {
        guard let request else { return .ignored }
        guard connected, senderAvailable else {
            onDisconnected(request)
            return .disconnected
        }
        do {
            switch request.target {
            case .privateIm(let peer, let session, let name):
                guard let resolved = peer
                    ?? session.flatMap(resolvePeer)
                else {
                    onDisconnected(request)
                    return .disconnected
                }
                try sendPrivate(
                    resolved, request.replyText,
                    sanitize(name))
            case .groupChat(let group, _):
                try sendGroup(group, request.replyText)
            }
        } catch {
            onDisconnected(request)
            return .disconnected
        }
        onSent(request)
        return .sent
    }

    // MARK: Outgoing reply recording

    struct Line: Equatable {
        var text: String
        var senderName: String?
        var outgoing: Bool
        var timestampMs: Int64
    }

    struct Conversation: Equatable {
        var unreadCount: Int
        var lines: [Line]

        /// Append a sent inline reply without inflating
        /// unread (recordOutgoingReply); oldest lines
        /// evict past maxLines. False on blank text.
        mutating func recordOutgoingReply(
            senderName: String, text: String,
            timestampMs: Int64, maxLines: Int
        ) -> Bool {
            guard let clean = sanitize(text),
                  maxLines > 0 else { return false }
            lines.append(Line(
                text: clean,
                senderName: sanitize(senderName) ?? selfLabel,
                outgoing: true,
                timestampMs: timestampMs))
            while lines.count > maxLines {
                lines.removeFirst()
            }
            return true
        }

        /// Inbox rendering: outgoing lines prefixed
        /// "You: …" (Android toSnapshot).
        var inboxLines: [String] {
            lines.map { line in
                guard line.outgoing else { return line.text }
                let sender = sanitize(line.senderName)
                    ?? selfLabel
                return "\(sender): \(line.text)"
            }
        }
    }

    // MARK: Notification update plans

    struct UpdatePlan: Equatable {
        var title: String
        var body: String
        var categoryIdentifier: String
        var threadIdentifier: String?
        var onlyAlertOnce: Bool
        var historyLines: [String]
        var offersReplyAction: Bool
        var offersReconnect: Bool
        var reconnectDeepLink: Bool
    }

    /// Re-post after a sent reply, clearing the reply
    /// progress indicator; history retained (defect
    /// (5)) and the reply action offered again.
    static func sentPlan(
        _ request: Request,
        history: [String] = []
    ) -> UpdatePlan {
        UpdatePlan(
            title: request.target.conversationTitle,
            body: request.replyText,
            categoryIdentifier:
                request.target.categoryIdentifier,
            threadIdentifier: request.target.threadIdentifier,
            onlyAlertOnce: true,
            historyLines: history,
            offersReplyAction: true,
            offersReconnect: false,
            reconnectDeepLink: false)
    }

    /// Failure re-post: tap routes through the cycle-
    /// 512 deep link with reconnect=true.
    static func disconnectedPlan(
        _ request: Request,
        history: [String] = []
    ) -> UpdatePlan {
        UpdatePlan(
            title: request.target.conversationTitle,
            body: disconnectedText,
            categoryIdentifier:
                request.target.categoryIdentifier,
            threadIdentifier: request.target.threadIdentifier,
            onlyAlertOnce: true,
            historyLines: history,
            offersReplyAction: false,
            offersReconnect: true,
            reconnectDeepLink: true)
    }

    // MARK: Reconnect deep link (ViewerHost, PR #381)

    enum ReconnectDecision: Equatable {
        case retryRecovery
        case scheduleAutoReconnect
        case none
    }

    static func reconnectDecision(
        connectionState: String
    ) -> ReconnectDecision {
        switch connectionState {
        case "RECONNECTING": return .retryRecovery
        case "DISCONNECTED": return .scheduleAutoReconnect
        default: return .none
        }
    }
}
