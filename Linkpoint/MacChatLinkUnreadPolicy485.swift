import Foundation

// Mirror cycle 485 (macOS) — Android PR #276 "feat(chat):
// inline clickable SLURLs, web links, and session read-cursor
// unread badges" (merge 657a6a795310dd338934bfc2f67d0953744fc1b6,
// feature head 938f199d8da6d16181adf295cb8ba5a883e06536,
// base d92d55df7a0a33e9bc695bebff4e8322c852df00; 10 files:
// ChatLinkParser +116, ChatLinkText +102, ViewerSession
// +151/-29, Models +11, ViewerHost +26, ChatScreen/Root
// wiring, 3 test files). PR #246 (b28b84cb, Spotless) is
// tooling-only, so this is the genuine target; #223 not
// needed. Read exactly via gh_fetch.py (PAT route).
//
// Credited, not duplicated: cycle-74 MacSlurlParser (the
// one SLURL parser — chat links route through it, exactly
// as Android routes through SlurlParser.parseUrl),
// MacSlurlDeepLink/MacExternalTeleportConfirmView (teleport
// confirmation), MacNotification434.validateLoadUrl +
// web-link caution records (ScriptDialog.swift). This file
// adds only the PR #276 delta: inline link detection in
// chat text, link routing, and per-channel read cursors.
//
// macOS translation (DIFFERENT PARAMETERS RULE): no Compose
// LinkAnnotation, no bottom tab badge. Links render in
// selectable NSTextView/SwiftUI text: pointer cursor +
// hover tooltip (destination / host), right-click context
// menu (Open…, Copy Link, Copy Destination), keyboard
// focusable with Return to activate, VoiceOver link trait.
// Unread shows as sidebar/conversation-row badges, the
// Window-menu / chat-window title count, and the Dock tile
// badge. A key chat window with the channel visible marks
// it read on arrival. UNVERIFIED-ON-APPLE (no Xcode here).

// MARK: - Inline chat links (ChatLinkParser)

enum MacChatLinkKind485: Equatable {
    case slurl
    case web
}

struct MacChatLinkSpan485: Equatable {
    /// UTF-16 offsets into the original message (NSTextView /
    /// NSAttributedString ranges), end exclusive, after
    /// trailing sentence punctuation is trimmed.
    var start: Int
    var endExclusive: Int
    var rawText: String
    var url: String
    var kind: MacChatLinkKind485
    var destination: MacSlurlDestination?
    /// Android LinkAnnotation tags, kept for parity/logging.
    var tag: String { kind == .slurl ? "slurl" : "web" }
    /// Hover tooltip: where the click actually goes.
    var tooltip: String {
        switch kind {
        case .slurl:
            return destination.map { "Teleport to \($0.toDisplayLabel())" } ?? url
        case .web:
            return url
        }
    }
}

enum MacChatLinkParser485 {
    private static let schemePrefixes = [
        "secondlife://", "sl://", "hop://", "https://", "http://",
    ]
    private static let bareHosts = [
        "maps.secondlife.com/secondlife/",
        "www.slurl.com/secondlife/",
        "slurl.com/secondlife/",
    ]
    private static let alwaysTrim: Set<Character> = [
        ".", ",", "!", "?", ";", ":", ">", "\"", "'",
    ]

    static func parse(_ text: String) -> [MacChatLinkSpan485] {
        if text.isEmpty { return [] }
        let chars = Array(text)
        let lower = Array(text.lowercased())
        var spans: [MacChatLinkSpan485] = []
        var i = 0
        while i < chars.count {
            guard let prefixLen = candidateLength(lower, at: i),
                  hasBoundary(chars, at: i) else {
                i += 1
                continue
            }
            // Candidate runs to the next whitespace (Android \S+).
            var end = i + prefixLen
            while end < chars.count, !chars[end].isWhitespace { end += 1 }
            let candidate = String(chars[i..<end])
            let trimmed = trimTrailingPunctuation(candidate)
            if !trimmed.isEmpty, let span = classify(
                trimmed, utf16Start: String(chars[..<i]).utf16.count) {
                spans.append(span)
            }
            i = max(end, i + 1)
        }
        return spans
    }

    private static func candidateLength(_ lower: [Character], at i: Int) -> Int? {
        for prefix in schemePrefixes + bareHosts {
            let p = Array(prefix)
            if i + p.count <= lower.count, Array(lower[i..<(i + p.count)]) == p {
                return p.count
            }
        }
        return nil
    }

    /// Android's regex lets a scheme match mid-word
    /// ("xhttps://…" links the suffix) and only guards the
    /// bare-host form. Mac requires a boundary for both:
    /// start, whitespace, or opening punctuation/quote.
    private static func hasBoundary(_ chars: [Character], at i: Int) -> Bool {
        if i == 0 { return true }
        let prev = chars[i - 1]
        return prev.isWhitespace || "([<\"'".contains(prev)
    }

    private static func classify(_ trimmed: String, utf16Start: Int)
        -> MacChatLinkSpan485? {
        let normalized = trimmed.contains("://") ? trimmed : "https://" + trimmed
        let end = utf16Start + trimmed.utf16.count
        if let dest = MacSlurlParser.parseUrl(normalized) {
            return MacChatLinkSpan485(
                start: utf16Start, endExclusive: end, rawText: trimmed,
                url: normalized, kind: .slurl, destination: dest)
        }
        let lower = trimmed.lowercased()
        guard lower.hasPrefix("http://") || lower.hasPrefix("https://") else {
            return nil
        }
        if case .valid(let url, _, _) = MacNotification434.validateLoadUrl(trimmed) {
            return MacChatLinkSpan485(
                start: utf16Start, endExclusive: end, rawText: trimmed,
                url: url, kind: .web, destination: nil)
        }
        return nil
    }

    /// Android trim set verbatim; `)`/`]` trim only when
    /// unbalanced, so "(game)" URLs survive.
    static func trimTrailingPunctuation(_ candidate: String) -> String {
        var chars = Array(candidate)
        while let last = chars.last {
            let trim: Bool
            if alwaysTrim.contains(last) {
                trim = true
            } else if last == ")" {
                trim = chars.filter { $0 == ")" }.count
                    > chars.filter { $0 == "(" }.count
            } else if last == "]" {
                trim = chars.filter { $0 == "]" }.count
                    > chars.filter { $0 == "[" }.count
            } else {
                trim = false
            }
            if !trim { break }
            chars.removeLast()
        }
        return String(chars)
    }

    /// Plain/link segments covering the whole message, for
    /// the host to style (underline + link color) without
    /// re-deriving ranges. Concatenation == original text.
    static func segments(_ text: String)
        -> [(text: String, link: MacChatLinkSpan485?)] {
        let spans = parse(text)
        if spans.isEmpty { return text.isEmpty ? [] : [(text, nil)] }
        let ns = text as NSString
        var out: [(String, MacChatLinkSpan485?)] = []
        var cursor = 0
        for span in spans {
            if span.start > cursor {
                out.append((ns.substring(
                    with: NSRange(location: cursor,
                                  length: span.start - cursor)), nil))
            }
            out.append((span.rawText, span))
            cursor = span.endExclusive
        }
        if cursor < ns.length {
            out.append((ns.substring(from: cursor), nil))
        }
        return out
    }
}

// MARK: - Link routing (ViewerHost delta)

enum MacChatLinkAction485: Equatable {
    /// Route to MacSlurlDeepLink confirmation — never
    /// teleport straight from a chat click.
    case teleportConfirm(url: String, destination: MacSlurlDestination)
    /// Route to the web-link caution sheet. Always, even
    /// Command-click: Android's openWebLinkCaution falls
    /// back to the raw URL when validation fails; mac
    /// refuses instead (defect not copied).
    case webCaution(url: String, host: String, senderName: String?, body: String)
    case refuse(reason: String)
}

enum MacChatLinkRouter485 {
    static func activate(_ span: MacChatLinkSpan485,
                         senderName: String? = nil,
                         body: String = "") -> MacChatLinkAction485 {
        switch span.kind {
        case .slurl:
            guard let dest = span.destination
                ?? MacSlurlParser.parseUrl(span.url) else {
                return .refuse(reason: "Unparseable SLURL")
            }
            return .teleportConfirm(url: span.url, destination: dest)
        case .web:
            guard case .valid(let url, _, let host)
                = MacNotification434.validateLoadUrl(span.url) else {
                return .refuse(reason: "Invalid web link")
            }
            let sender = senderName?.trimmingCharacters(
                in: .whitespacesAndNewlines)
            return .webCaution(
                url: url, host: host,
                senderName: (sender?.isEmpty == false) ? sender : nil,
                body: body)
        }
    }

    /// Right-click menu (macOS parameter): open is first,
    /// copy actions never navigate.
    static func contextMenuTitles(_ span: MacChatLinkSpan485) -> [String] {
        switch span.kind {
        case .slurl: return ["Teleport…", "Copy Link", "Copy Destination"]
        case .web: return ["Open Link…", "Copy Link"]
        }
    }
}

// MARK: - Read cursors + unread state (ChatUnreadState)

enum MacChatChannel485: Equatable, Hashable {
    case local
    case im(UUID)
    case group(UUID)
}

struct MacChatEntry485: Equatable {
    var id: Int64
    var channel: MacChatChannel485
    var senderId: UUID?
    var outgoing: Bool = false
    /// System lines (Android trackUnread=false) never count.
    /// Carried on the entry instead of Android's separate
    /// nonUnreadLocalIds set, which needs pruning on trim.
    var tracksUnread: Bool = true
}

struct MacChatUnreadState485: Equatable {
    var localCount: Int = 0
    var imCounts: [UUID: Int] = [:]
    var groupCounts: [UUID: Int] = [:]
    var imTotal: Int { imCounts.values.reduce(0, +) }
    var groupTotal: Int { groupCounts.values.reduce(0, +) }
    var totalCount: Int { localCount + imTotal + groupTotal }

    /// Sidebar/Dock badge text; nil hides the badge.
    static func badgeText(_ count: Int) -> String? {
        if count <= 0 { return nil }
        return count > 99 ? "99+" : String(count)
    }
    var dockBadgeText: String? { Self.badgeText(totalCount) }
    var accessibilityLabel: String {
        totalCount == 0 ? "Chat, no unread messages"
            : "Chat, \(totalCount) unread message\(totalCount == 1 ? "" : "s")"
    }
}

/// Per-channel message-ID read cursors. Counts are derived
/// from the entry list on every change (Android recompute),
/// so muting retroactively drops a sender's unread and
/// unmuting restores it — pinned, not accidental.
struct MacChatReadCursors485: Equatable {
    private(set) var localCursor: Int64 = 0
    private(set) var imCursors: [UUID: Int64] = [:]
    private(set) var groupCursors: [UUID: Int64] = [:]

    static let nullUUID = UUID(
        uuidString: "00000000-0000-0000-0000-000000000000")!

    func cursor(for channel: MacChatChannel485) -> Int64 {
        switch channel {
        case .local: return localCursor
        case .im(let id): return imCursors[id] ?? 0
        case .group(let id): return groupCursors[id] ?? 0
        }
    }

    /// Advance to the newest entry in the channel (any
    /// direction, as Android); never moves backwards.
    mutating func markRead(_ channel: MacChatChannel485,
                           entries: [MacChatEntry485]) {
        let latest = entries.filter { $0.channel == channel }
            .map(\.id).max() ?? 0
        guard latest > cursor(for: channel) else { return }
        switch channel {
        case .local: localCursor = latest
        case .im(let id): imCursors[id] = latest
        case .group(let id): groupCursors[id] = latest
        }
    }

    mutating func markAllImsRead(entries: [MacChatEntry485]) {
        for entry in entries {
            if case .im = entry.channel {
                markRead(entry.channel, entries: entries)
            }
        }
    }

    mutating func markAllGroupsRead(entries: [MacChatEntry485]) {
        for entry in entries {
            if case .group = entry.channel {
                markRead(entry.channel, entries: entries)
            }
        }
    }

    mutating func reset() {
        localCursor = 0
        imCursors = [:]
        groupCursors = [:]
    }

    func unreadState(entries: [MacChatEntry485], selfId: UUID?,
                     mutedIds: Set<UUID>) -> MacChatUnreadState485 {
        var state = MacChatUnreadState485()
        for entry in entries {
            if entry.outgoing || !entry.tracksUnread { continue }
            if let sender = entry.senderId {
                if sender == selfId { continue }
                if sender != Self.nullUUID, mutedIds.contains(sender) {
                    continue
                }
            }
            guard entry.id > cursor(for: entry.channel) else { continue }
            switch entry.channel {
            case .local: state.localCount += 1
            case .im(let id): state.imCounts[id, default: 0] += 1
            case .group(let id): state.groupCounts[id, default: 0] += 1
            }
        }
        return state
    }

    /// macOS parameter: a key chat window showing the
    /// channel reads it on arrival; a background/minimized
    /// window or another channel selected still badges.
    static func shouldAutoMarkRead(appActive: Bool, chatWindowKey: Bool,
                                   channelVisible: Bool) -> Bool {
        appActive && chatWindowKey && channelVisible
    }
}
