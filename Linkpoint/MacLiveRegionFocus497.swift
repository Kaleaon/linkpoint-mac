import Foundation

// Mirror cycle 497 (macOS) — Android PR #268 "Extend local
// live regions and non-modal panel focus across Compose UI"
// (merge f3131b1c, head 4495b736, base 5bdff57c, 20 files
// +1455/-92), read exactly via PAT gh.py. PR #237 is
// tooling-only, not this target. Pure value policy; VoiceOver
// posting / @FocusState wiring stay view-layer (base U-67).
//
// Credited prior macOS work, not duplicated: cycle 90
// MacAccessibleControls (polite/assertive helpers, chat
// formatting, 1500 ms chat-only coalescer, merged rows),
// MacShellChromePolicy panel chrome, existing login/teleport/
// inventory live regions. Residual mirrored here: group-chat
// coalescing + suppress/discard, slash-command result
// announcements, MCP approval/kill/pending announcements,
// transition-keyed Auto-Pilot/waypoint announcements,
// non-modal panel paneTitle/heading/focus transfer+restore,
// chat-window visibility refcount, and the loading/alert/
// status surface catalog (crash, SLURL, local region,
// clipboard, render engine, quick banner, silent-local
// teleport, script dialog).
//
// Body vs patch: body says 17 NavChrome packs / 67 callers;
// the added test says 21 packs. Neither count is pinned
// here — the contract is per-panel paneTitle = title with
// nested panels resetting the ambient header focus target.
//
// Android defects NOT copied: (1) suppress on one channel
// clears ALL pending incl. the other channel — discard is
// channel-scoped; (2) high-water mark assigned in iteration
// order, so an out-of-order snapshot can re-queue — marks
// are monotonic maxima, queue sorted by id; (3) mixed
// chat+group flush drops the group label — kept; (4) focus
// restore on dispose steals focus even if the user already
// moved to another window/control — restore only when focus
// is still inside the closing panel in the same window;
// (5) negative pending count formats "-1 pending…" — clamped;
// (6) blank follow/look names announce trailing space —
// "Unknown" fallback; (7) global chat-screen-visible flag
// suppresses every window — refcount is per window (macOS
// multi-window translation); (8) same announcement text
// re-set never re-fires a live region — announcements carry
// a monotonic sequence so repeats are distinct postings.
//
// macOS translation: mouse+keyboard, resizable multi-window,
// menu-bar/toolbar triggers are the restore targets, Escape
// or Cmd-W closes a non-modal panel and restores its trigger,
// VoiceOver live regions via the cycle-90 helpers, headings
// via accessibilityHeading. No iOS/Android shell code copied.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacLivePriority497: Equatable { case polite, assertive }

struct MacAnnouncement497: Equatable {
    var sequence: Int
    var priority: MacLivePriority497
    var text: String
    var identifier: String
}

/// Monotonic posting sequence (defect 8).
struct MacAnnouncementSequencer497: Equatable {
    private(set) var next = 1
    mutating func post(_ priority: MacLivePriority497,
                       _ text: String, _ identifier: String)
        -> MacAnnouncement497? {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        defer { next += 1 }
        return MacAnnouncement497(sequence: next, priority: priority,
                                  text: text, identifier: identifier)
    }
}

struct MacChatLine497: Equatable {
    var id: Int64; var fromName: String; var fromId: String?
    var text: String; var outgoing: Bool
    var kind: MacChatAnnouncementKind = .local
    var chatType: Int = 1
}

struct MacGroupLine497: Equatable {
    var id: Int64; var groupId: String; var fromName: String
    var fromId: String?; var text: String; var outgoing: Bool
}

/// Chat + group coalescer extending the cycle-90 chat-only
/// MacChatAnnouncementCoalescer with PR #268 semantics.
final class MacLiveCoalescer497 {
    let throttleMs: Int64
    private enum Pending {
        case chat(MacChatLine497)
        case group(MacGroupLine497, String?)
        var isChat: Bool { if case .chat = self { return true }; return false }
    }
    private var initializedChat = false
    private var initializedGroup = false
    private var lastSeenChat: Int64 = .min
    private var lastSeenGroup: [String: Int64] = [:]
    private var lastEmitMs: Int64 = .min
    private var pending: [Pending] = []
    var hasPending: Bool { !pending.isEmpty }
    init(throttleMs: Int64 = MacAccessibleControls.chatAnnounceThrottleMs) {
        self.throttleMs = throttleMs
    }

    static func formatGroup(_ entries: [MacGroupLine497],
                            names: [String: String] = [:]) -> String {
        guard let latest = entries.last else { return "" }
        let sender = latest.fromName.trimmingCharacters(in: .whitespaces).isEmpty
            ? "Unknown" : latest.fromName
        let label = names[latest.groupId].flatMap {
            $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        if entries.count == 1 {
            return label.map { "Incoming in \($0) from \(sender): \(latest.text)" }
                ?? "Incoming group message from \(sender): \(latest.text)"
        }
        return label.map {
            "\(entries.count) new group messages. Latest in \($0) from \(sender): \(latest.text)" }
            ?? "\(entries.count) new group messages. Latest from \(sender): \(latest.text)"
    }

    /// First call baselines scrollback. Suppress advances the
    /// mark and discards this channel's pending only.
    @discardableResult
    func ingestChat(_ entries: [MacChatLine497],
                    mutedIds: Set<String> = [],
                    suppress: Bool = false) -> Bool {
        if !initializedChat {
            initializedChat = true
            lastSeenChat = entries.map(\.id).max() ?? .min
            return false
        }
        let baseline = lastSeenChat
        lastSeenChat = max(lastSeenChat, entries.map(\.id).max() ?? .min)
        if suppress {
            pending.removeAll { $0.isChat }
            return false
        }
        var added = false
        for e in entries.sorted(by: { $0.id < $1.id }) where e.id > baseline {
            if e.outgoing { continue }
            if let f = e.fromId, mutedIds.contains(f) { continue }
            if e.text.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            pending.append(.chat(e)); added = true
        }
        return added
    }

    @discardableResult
    func ingestGroup(_ entries: [MacGroupLine497],
                     groupNames: [String: String] = [:],
                     mutedIds: Set<String> = [],
                     suppress: Bool = false) -> Bool {
        if !initializedGroup {
            initializedGroup = true
            for e in entries {
                lastSeenGroup[e.groupId] = max(lastSeenGroup[e.groupId] ?? .min, e.id)
            }
            return false
        }
        let baseline = lastSeenGroup
        for e in entries {
            lastSeenGroup[e.groupId] = max(lastSeenGroup[e.groupId] ?? .min, e.id)
        }
        if suppress {
            pending.removeAll { !$0.isChat }
            return false
        }
        var added = false
        for e in entries.sorted(by: { $0.id < $1.id })
        where e.id > (baseline[e.groupId] ?? .min) {
            if e.outgoing { continue }
            if let f = e.fromId, mutedIds.contains(f) { continue }
            if e.text.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            pending.append(.group(e, groupNames[e.groupId])); added = true
        }
        return added
    }

    /// Clears queued announcements, marks untouched.
    func discardPending() { pending.removeAll() }

    func remainingDelayMs(nowMs: Int64) -> Int64 {
        if pending.isEmpty { return 0 }
        if lastEmitMs == .min { return throttleMs }
        return max(throttleMs - max(nowMs - lastEmitMs, 0), 0)
    }

    func flush(nowMs: Int64, force: Bool = false) -> String? {
        if pending.isEmpty { return nil }
        if !force && lastEmitMs != .min && nowMs - lastEmitMs < throttleMs {
            return nil
        }
        let snapshot = pending; pending.removeAll(); lastEmitMs = nowMs
        if snapshot.allSatisfy({ $0.isChat }) {
            let lines = snapshot.compactMap { p -> MacChatLine497? in
                if case .chat(let e) = p { return e }; return nil }
            return Self.formatChat(lines)
        }
        if snapshot.allSatisfy({ !$0.isChat }) {
            var lines: [MacGroupLine497] = []; var names: [String: String] = [:]
            for p in snapshot {
                if case .group(let e, let n) = p {
                    lines.append(e)
                    if let n, !n.trimmingCharacters(in: .whitespaces).isEmpty {
                        names[e.groupId] = n
                    }
                }
            }
            return Self.formatGroup(lines, names: names)
        }
        switch snapshot.last! {
        case .chat(let e):
            let sender = e.fromName.trimmingCharacters(in: .whitespaces).isEmpty
                ? "Unknown" : e.fromName
            return "\(snapshot.count) new messages. Latest from \(sender): \(Self.body(e))"
        case .group(let e, let name):
            let sender = e.fromName.trimmingCharacters(in: .whitespaces).isEmpty
                ? "Unknown" : e.fromName
            if let name, !name.trimmingCharacters(in: .whitespaces).isEmpty {
                return "\(snapshot.count) new messages. Latest in \(name) from \(sender): \(e.text)"
            }
            return "\(snapshot.count) new messages. Latest from \(sender): \(e.text)"
        }
    }

    static func body(_ e: MacChatLine497) -> String {
        if e.kind == .local && e.chatType == 0 { return "(whispers) \(e.text)" }
        if e.kind == .local && e.chatType == 2 { return "(shouts) \(e.text)" }
        return e.text
    }
    static func formatChat(_ entries: [MacChatLine497]) -> String {
        guard let latest = entries.last else { return "" }
        let sender = latest.fromName.trimmingCharacters(in: .whitespaces).isEmpty
            ? "Unknown" : latest.fromName
        if entries.count == 1 {
            switch latest.kind {
            case .im: return "Incoming message from \(sender): \(body(latest))"
            case .system: return "System notice: \(body(latest))"
            case .local, .objectIm: return "Incoming from \(sender): \(body(latest))"
            }
        }
        return "\(entries.count) new messages. Latest from \(sender): \(body(latest))"
    }
}

// MARK: - Slash-command result (WorldChatBar / ChatScreen)

enum MacSlashResult497: Equatable {
    case ignored, chatSent
    case status(String)
    case error(String, clearInput: Bool)
    var clearInput: Bool {
        switch self {
        case .ignored: return false
        case .chatSent, .status: return true
        case .error(_, let c): return c
        }
    }
    var announcement: (MacLivePriority497, String)? {
        switch self {
        case .status(let m): return (.polite, m)
        case .error(let m, _): return (.assertive, m)
        case .ignored, .chatSent: return nil
        }
    }
    static func teleportCoords(x: Double, y: Double, z: Double) -> MacSlashResult497 {
        .status("Teleporting to \(Int(x)), \(Int(y)), \(Int(z))")
    }
    static func teleportRegion(_ name: String, started: Bool) -> MacSlashResult497 {
        started ? .status("Teleporting to \(name)")
            : .error("Teleport to \"\(name)\" could not be started", clearInput: true)
    }
    static let teleportHome = MacSlashResult497.status("Teleporting home")
    static let homeSet = MacSlashResult497.status("Home location set")
    static func landmark(_ name: String?) -> MacSlashResult497 {
        if let name, !name.trimmingCharacters(in: .whitespaces).isEmpty {
            return .status("Landmark \"\(name)\" created")
        }
        return .status("Landmark created")
    }
    static let stopAutoPilot = MacSlashResult497.status("Auto-Pilot stopped")
    static func follow(matchName: String?, query: String) -> MacSlashResult497 {
        guard let matchName else {
            return .error("No nearby resident matching \"\(query)\"", clearInput: false)
        }
        let n = matchName.trimmingCharacters(in: .whitespaces).isEmpty
            ? "Unknown" : matchName
        return .status("Following \(n)")
    }
    static func lookAt(matchName: String?, query: String) -> MacSlashResult497 {
        guard let matchName else {
            return .error("No nearby resident matching \"\(query)\"", clearInput: false)
        }
        let n = matchName.trimmingCharacters(in: .whitespaces).isEmpty
            ? "Unknown" : matchName
        return .status("Looking at \(n)")
    }
    static func failure(_ message: String?) -> MacSlashResult497 {
        if let message, !message.trimmingCharacters(in: .whitespaces).isEmpty {
            return .error(message, clearInput: false)
        }
        return .error("Command failed", clearInput: false)
    }
}

// MARK: - MCP HUD announcements

enum MacMcpAnnounce497 {
    static let expiryWarningThresholdSec: Int64 = 10
    static func approvalRequest(client: String, tool: String,
                                category: String, remainingSec: Int64) -> String {
        "Agent action request: \(client) wants to run \(tool) (\(category)). "
            + "Expires in \(max(remainingSec, 0)) seconds."
    }
    static func expiryWarning(tool: String, remainingSec: Int64) -> String {
        "\(max(remainingSec, 1)) seconds remaining to approve or deny \(tool)."
    }
    static let killSwitchAlert =
        "MCP emergency kill switch engaged. All agent actions halted."
    static func pendingCount(_ count: Int) -> String {
        switch max(count, 0) {
        case 0: return "No pending MCP approvals."
        case 1: return "1 pending MCP approval."
        case let n: return "\(n) pending MCP approvals."
        }
    }
    /// Polite pending post: on change, or initial/returning
    /// positive count; never while kill switch engaged.
    static func shouldPostPending(previous: Int, current: Int,
                                  killEngaged: Bool) -> Bool {
        !killEngaged && (current != previous || current > 0)
    }
}

/// At most one expiry warning per approval (500 ms ticks).
struct MacMcpExpiryTracker497: Equatable {
    private(set) var warned = false
    mutating func onTick(remainingSec: Int64, tool: String) -> String? {
        if warned || remainingSec <= 0
            || remainingSec > MacMcpAnnounce497.expiryWarningThresholdSec {
            return nil
        }
        warned = true
        return MacMcpAnnounce497.expiryWarning(tool: tool, remainingSec: remainingSec)
    }
}

// MARK: - Auto-Pilot / waypoint transitions

enum MacAutoPilot497: Equatable {
    case idle
    case following(targetId: String, targetName: String)
    case walkingTo(label: String, x: Double, y: Double)
}

struct MacTransition497: Equatable {
    var key: String; var active: Bool
    var activeAnnouncement: String?; var stoppedAnnouncement: String
    static func roundHalfUp(_ v: Double) -> Int { Int(floor(v + 0.5)) }
    static func snapshot(_ state: MacAutoPilot497) -> MacTransition497 {
        switch state {
        case .idle:
            return .init(key: "autopilot:idle", active: false,
                         activeAnnouncement: nil,
                         stoppedAnnouncement: "Auto-Pilot stopped")
        case .following(let id, let name):
            let n = name.trimmingCharacters(in: .whitespaces).isEmpty
                ? "Unknown" : name
            return .init(key: "autopilot:following:\(id)", active: true,
                         activeAnnouncement: "Following \(n)",
                         stoppedAnnouncement: "Auto-Pilot stopped")
        case .walkingTo(let label, let x, let y):
            return .init(
                key: "autopilot:walking:\(label):\(roundHalfUp(x)):\(roundHalfUp(y))",
                active: true, activeAnnouncement: "Walking to \(label)",
                stoppedAnnouncement: "Arrived at \(label)")
        }
    }
    static func waypoint(label: String?, x: Double, y: Double,
                         fallback: MacAutoPilot497) -> MacTransition497 {
        let dest = label.flatMap {
            $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
            ?? "(\(roundHalfUp(x)), \(roundHalfUp(y)))"
        return .init(
            key: "waypoint:\(dest):\(roundHalfUp(x)):\(roundHalfUp(y))",
            active: true, activeAnnouncement: "Walking to waypoint \(dest)",
            stoppedAnnouncement: "Waypoint navigation ended")
    }
}

/// Distance ticks share the key and never re-announce.
struct MacTransitionTracker497: Equatable {
    private var lastKey: String?
    private var wasActive = false
    private var lastStopped = "Auto-Pilot stopped"
    mutating func onTransition(_ s: MacTransition497) -> String? {
        if s.key == lastKey { return nil }
        let prevActive = wasActive
        lastKey = s.key; wasActive = s.active
        if s.active {
            lastStopped = s.stoppedAnnouncement
            return s.activeAnnouncement
        }
        return prevActive ? lastStopped : nil
    }
}

// MARK: - Non-modal panel focus + pane descriptors

struct MacPanelDescriptor497: Equatable {
    var identifier: String
    var paneTitle: String
    var heading: String
    var headerFocusable: Bool
    /// ThemedToolPanel: paneTitle = title on the shared
    /// surface; nested panels reset ambient header focus.
    static func themedPanel(title: String, nested: Bool) -> MacPanelDescriptor497 {
        .init(identifier: "themed_tool_panel", paneTitle: title,
              heading: title, headerFocusable: !nested)
    }
    static let minimap = MacPanelDescriptor497(
        identifier: "world_minimap", paneTitle: "Mini-Map",
        heading: "Mini-Map", headerFocusable: true)
    static func hover(title: String) -> MacPanelDescriptor497 {
        .init(identifier: "world_hover_popover", paneTitle: title,
              heading: title, headerFocusable: true)
    }
    static func mcpApproval(title: String) -> MacPanelDescriptor497 {
        .init(identifier: "mcp_approval_card", paneTitle: title,
              heading: title, headerFocusable: true)
    }
    static func scriptDialog(objectName: String) -> MacPanelDescriptor497 {
        let label = objectName.trimmingCharacters(in: .whitespaces).isEmpty
            ? "Object" : objectName
        return .init(identifier: "script_dialog_card",
                     paneTitle: "Script dialog from \(label)",
                     heading: label, headerFocusable: true)
    }
    static func teleportBanner(failed: Bool) -> MacPanelDescriptor497 {
        .init(identifier: "teleport_status_banner",
              paneTitle: failed ? "Teleport failed" : "Teleport progress",
              heading: failed ? "Teleport failed" : "Teleport progress",
              headerFocusable: false)
    }
}

enum MacFocusAction497: Equatable {
    case focusHeader(panel: String, window: String)
    case restoreTrigger(String, window: String)
    case none
}

/// Window-scoped non-modal focus (defects 4/7). Opening moves
/// keyboard/VoiceOver focus to the panel header; closing
/// restores the menu-bar/toolbar trigger only if focus is
/// still inside that panel in that window.
struct MacPanelFocus497: Equatable {
    private(set) var openPanel: String?
    private(set) var window: String?
    private(set) var trigger: String?
    mutating func open(panel: String, window: String,
                       trigger: String?) -> MacFocusAction497 {
        openPanel = panel; self.window = window; self.trigger = trigger
        return .focusHeader(panel: panel, window: window)
    }
    mutating func close(focusStillInsidePanel: Bool,
                        currentWindow: String) -> MacFocusAction497 {
        defer { openPanel = nil; window = nil; trigger = nil }
        guard focusStillInsidePanel, currentWindow == window,
              let trigger, let window else { return .none }
        return .restoreTrigger(trigger, window: window)
    }
}

/// Per-window chat visibility refcount (ViewerHost, defect 7).
struct MacChatVisibility497: Equatable {
    private var counts: [String: Int] = [:]
    mutating func setVisible(_ visible: Bool, window: String) {
        let next = visible ? (counts[window] ?? 0) + 1
            : max((counts[window] ?? 0) - 1, 0)
        counts[window] = next
    }
    func isVisible(window: String) -> Bool { (counts[window] ?? 0) > 0 }
    func suppressChatSpeech(window: String, inputFocused: Bool) -> Bool {
        inputFocused || isVisible(window: window)
    }
}

// MARK: - Surface catalog (loading / alert / status)

enum MacSurfaceAnnounce497 {
    static func postCrash(title: String) -> (MacLivePriority497, String, String) {
        (.assertive, "Crash detected from previous session: \(title)",
         "login_post_crash_alert")
    }
    static let slurlError = (MacLivePriority497.assertive, "slurl_webview_error_alert")
    static let localGridError = (MacLivePriority497.assertive, "settings_local_region_error")
    static let loadingIdentifiers = ["grid_info_loading_state",
        "login_working_loading_state", "connecting_status_loader"]
    static let politeMergedIdentifiers = ["settings_render_engine_status",
        "world_quick_touch_banner"]
    enum LocalRegion: Equatable { case starting, hosting, stopped, failed }
    /// Transition-only polite text; Failed is assertive-only.
    static func localRegionTransition(previous: LocalRegion?,
                                      current: LocalRegion,
                                      shareable: Bool) -> String? {
        guard let previous, previous != current else { return nil }
        switch current {
        case .starting: return "Starting local region simulator"
        case .hosting:
            return shareable
                ? "Local region running and shared on Wi-Fi or LAN"
                : "Local region running on this device only"
        case .stopped: return "Local region simulator stopped"
        case .failed: return nil
        }
    }
    static func clipboard(copiedInviteCode: Bool) -> String {
        copiedInviteCode ? "Copied local region invite code to clipboard"
            : "Copied local region login URL to clipboard"
    }
    enum TeleportPhase497: Equatable {
        case other, arriving, completed, failed, cancelled
    }
    static func silentLocal(phase: TeleportPhase497, silentLocal: Bool,
                            regionName: String?, destination: String,
                            statusText: String) -> String? {
        guard silentLocal, phase != .failed, phase != .cancelled else { return nil }
        let target = regionName.flatMap {
            $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
            ?? (destination.trimmingCharacters(in: .whitespaces).isEmpty
                ? "current region" : destination)
        switch phase {
        case .completed: return "Arrived at \(target)"
        case .arriving: return "Arriving at \(target)"
        default:
            return statusText.trimmingCharacters(in: .whitespaces).isEmpty
                ? "Teleporting within \(target)" : statusText
        }
    }
    static func scriptDialog(objectName: String, message: String) -> String {
        let label = objectName.trimmingCharacters(in: .whitespaces).isEmpty
            ? "Object" : objectName
        return message.trimmingCharacters(in: .whitespaces).isEmpty
            ? "Script dialog from \(label)"
            : "Script dialog from \(label): \(message)"
    }
    /// Mini-feed rows merge descendants into one VoiceOver stop.
    static let mergedRowIdentifiers = ["world_chat_mini_feed_row"]
}
