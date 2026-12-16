import Foundation
import Observation
import SwiftUI

// Mirror cycle 647 (macOS) - G-638M-1 live Friends wiring.
// Cycle 646 landed G-645M-1 (session-recovery live wiring,
// b249907d), so this leg takes the next queued chunk: the
// c638 Friends header/segmented policy gets a live surface.
//
// macOS translation, never an Android/iOS copy: Friends is
// its own resizable desktop window (Conversations menu,
// Cmd-Shift-F), the header stacks the own name full panel
// width with Conference / My Profile flowing underneath at
// every width, and the segmented bar scrolls by PANEL width
// (MacFriendsHeaderPolicy638) - a wide window with a narrow
// Friends window is the starvation case #853 fixed. Mouse +
// keyboard: rows are a native List (arrow-key selection),
// tabs are buttons with whole labels when scrolling, 28pt
// desktop minimum height, truncated name keeps the full
// string as tooltip/accessibility. No touch targets, no
// safe areas, no single-window sheet.
//
// The base seam is explicit and honest: no friends feed is
// exposed to this shell yet, so the adapter starts
// unattached and the window shows the no-session state with
// the header policy live; ingest() is the one entry point
// the session cycle calls when the base link exposes the
// friends list. Nothing fakes a friend, an online state,
// or a Conference/Profile action (both stay disabled until
// their surfaces attach). UNVERIFIED-ON-APPLE (no Xcode).

/// One friends-list row as the base feed will supply it.
/// `id` is the avatar UUID string; display only here.
struct MacFriends647Row: Equatable, Identifiable {
    let id: String
    var displayName: String
    var isOnline: Bool
    /// Base `Friend.online` is nullable (c648): false here
    /// means presence is not known yet - rendered Unknown,
    /// never faked Offline. Defaults true for known feeds.
    var isOnlineKnown: Bool = true

    var presenceLabel: String {
        if isOnline { return "Online" }
        return isOnlineKnown ? "Offline" : "Unknown"
    }
}

enum MacFriends647Tab: String, CaseIterable, Identifiable {
    case all
    case online

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "All Friends"
        case .online: return "Online"
        }
    }
}

/// Pure core under the adapter; vectors drive this directly
/// (no window, no session, no network).
final class MacFriends647Core {
    private(set) var selfName: String?
    private(set) var rows: [MacFriends647Row] = []
    private(set) var isAttached = false

    /// Exactly-once ingest: an identical snapshot is a
    /// no-op (returns false), so a chatty base collector
    /// cannot churn the window. Rows are stored sorted:
    /// online first, then case-insensitive name, then id
    /// (stable for duplicate display names). Blank-named
    /// rows are dropped rather than rendered as ghosts.
    @discardableResult
    func ingest(
        selfName: String?,
        rows next: [MacFriends647Row]
    ) -> Bool {
        let cleaned = next.filter {
            !$0.displayName.trimmingCharacters(
                in: .whitespacesAndNewlines).isEmpty
        }
        let sorted = cleaned.sorted { a, b in
            if a.isOnline != b.isOnline { return a.isOnline }
            // Known-offline before unknown presence (c648).
            if a.isOnlineKnown != b.isOnlineKnown {
                return a.isOnlineKnown
            }
            let byName = a.displayName.localizedCaseInsensitiveCompare(
                b.displayName)
            if byName != .orderedSame {
                return byName == .orderedAscending
            }
            return a.id < b.id
        }
        guard selfName != self.selfName || sorted != rows
            || !isAttached else { return false }
        self.selfName = selfName
        rows = sorted
        isAttached = true
        return true
    }

    /// Account switch / logout: no previous account's
    /// friends or name may leak into the next session.
    func reset() {
        selfName = nil
        rows = []
        isAttached = false
    }

    var onlineCount: Int { rows.filter(\.isOnline).count }

    func visibleRows(tab: MacFriends647Tab) -> [MacFriends647Row] {
        switch tab {
        case .all: return rows
        case .online: return rows.filter(\.isOnline)
        }
    }

    var header: MacFriendsHeaderPolicy638.HeaderLayout {
        MacFriendsHeaderPolicy638.headerLayout(selfName: selfName)
    }
}

@Observable
@MainActor
final class MacFriends647Adapter {
    private let core = MacFriends647Core()
    private(set) var selfName: String?
    private(set) var rows: [MacFriends647Row] = []
    private(set) var isAttached = false

    var onlineCount: Int { rows.filter(\.isOnline).count }
    var header: MacFriendsHeaderPolicy638.HeaderLayout {
        MacFriendsHeaderPolicy638.headerLayout(selfName: selfName)
    }

    func visibleRows(tab: MacFriends647Tab) -> [MacFriends647Row] {
        switch tab {
        case .all: return rows
        case .online: return rows.filter(\.isOnline)
        }
    }

    /// Session-cycle entry point when the base friends feed
    /// attaches; equality-suppressed via the core.
    func ingest(selfName: String?, rows: [MacFriends647Row]) {
        guard core.ingest(selfName: selfName, rows: rows)
        else { return }
        publish()
    }

    func reset() {
        core.reset()
        publish()
    }

    private func publish() {
        if selfName != core.selfName { selfName = core.selfName }
        if rows != core.rows { rows = core.rows }
        if isAttached != core.isAttached {
            isAttached = core.isAttached
        }
    }
}

struct MacFriends647View: View {
    var adapter: MacFriends647Adapter
    var account: String?
    @State private var tab: MacFriends647Tab = .all
    @State private var selection: String?

    var body: some View {
        GeometryReader { proxy in
            VStack(alignment: .leading, spacing: 0) {
                header
                Divider()
                segmentedBar(panelWidth: proxy.size.width)
                Divider()
                content
            }
        }
        .frame(minWidth: 280, minHeight: 360)
    }

    // Stacked at every panel width (policy638): own name
    // full width, one line, ellipsis, full name as
    // tooltip/accessibility; actions flow underneath.
    private var header: some View {
        let layout = MacFriendsHeaderPolicy638.headerLayout(
            selfName: adapter.selfName ?? account)
        return VStack(
            alignment: .leading,
            spacing: MacFriendsHeaderPolicy638.headerStackSpacing
        ) {
            Text(layout.displayName)
                .font(.headline)
                .lineLimit(layout.nameMaxLines)
                .truncationMode(.tail)
                .help(layout.fullName)
                .accessibilityLabel(layout.fullName)
                .accessibilityIdentifier(
                    MacFriendsHeaderPolicy638
                        .nameAccessibilityIdentifier)
            HStack(
                spacing: MacFriendsHeaderPolicy638
                    .actionFlowSpacing
            ) {
                Button("Conference") {}
                    .disabled(true)
                    .help("Conference attaches with the "
                        + "friends feed")
                Button("My Profile") {}
                    .disabled(true)
                    .help("Profile attaches with the "
                        + "friends feed")
                Spacer()
                if adapter.isAttached {
                    Text("\(adapter.onlineCount) online")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal,
                 MacFriendsHeaderPolicy638.headerHorizontalPad)
        .padding(.vertical,
                 MacFriendsHeaderPolicy638.headerVerticalPad)
    }

    // Scrolling keeps whole labels (narrow panel); wide
    // panels share width equally. Panel width, never the
    // window width of any other window.
    @ViewBuilder
    private func segmentedBar(panelWidth: Double) -> some View {
        let layout = MacFriendsHeaderPolicy638.segmentedLayout(
            requestedScrollable: false,
            isPivot: false,
            adaptiveScroll: false,
            panelWidth: panelWidth)
        if layout.scrollable {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MacFriends647Tab.allCases) { item in
                        tabButton(item, wholeLabel: true)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
        } else {
            HStack(spacing: 8) {
                ForEach(MacFriends647Tab.allCases) { item in
                    tabButton(item, wholeLabel: false)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    private func tabButton(
        _ item: MacFriends647Tab,
        wholeLabel: Bool
    ) -> some View {
        Button {
            tab = item
        } label: {
            Text(item.label)
                .lineLimit(1)
                .fixedSize(horizontal: wholeLabel, vertical: false)
                .frame(
                    minWidth: wholeLabel
                        ? MacFriendsHeaderPolicy638
                            .minScrollableItemWidth : nil,
                    minHeight: MacFriendsHeaderPolicy638
                        .minItemHeight)
        }
        .buttonStyle(.bordered)
        .tint(tab == item ? .accentColor : nil)
        .accessibilityAddTraits(
            tab == item ? [.isSelected] : [])
    }

    @ViewBuilder
    private var content: some View {
        if !adapter.isAttached {
            VStack(spacing: 8) {
                Text(account == nil
                    ? "Log in to see your friends."
                    : "Friends list arrives with the session feed.")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if adapter.visibleRows(tab: tab).isEmpty {
            VStack(spacing: 8) {
                Text(tab == .online
                    ? "No friends online."
                    : "No friends yet.")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(adapter.visibleRows(tab: tab),
                 selection: $selection) { row in
                HStack(spacing: 8) {
                    Circle()
                        .fill(row.isOnline
                            ? Color.green
                            : row.isOnlineKnown
                                ? Color.secondary
                                : Color.orange)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text(row.displayName)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(row.displayName)
                    Spacer()
                    Text(row.presenceLabel)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(
                    "\(row.displayName), "
                        + row.presenceLabel.lowercased())
            }
        }
    }
}
