import Foundation

// Mirror cycle 539 (macOS) — Android PR #358 "Standardize
// overlay pane semantics and alert toast live regions"
// (merge b3e4fddb, head f48c0f82, base bfc2a50d, 5 files
// +261/-19), read exactly via PAT gh.py. Android added
// accessibleOverlayPane(title) = paneTitle + isTraversalGroup
// on PlacesDrawer / SnapshotPreviewSheet /
// NotificationCenterDrawer (titles from the same localized
// strings as their visible headings), and
// AlertToastAccessibility: assertive live region iff
// requiresCaution || modal || region-restart alert, polite
// otherwise, on every AlertToastHost card.
//
// Credited prior macOS work, not duplicated: cycle 90
// MacAccessibleControls (macPoliteStatus / macAssertiveAlert
// live-region helpers, chat coalescing), cycle 497
// MacLiveRegionFocus497 (non-modal panel pane descriptors,
// window-scoped focus transfer/restore, announcement
// sequencing), cycle 492 snapshot preview, cycle 510 focus
// ring, cycles 522/523 banner/field-error announcements
// (staged). Residual mirrored here: the three named overlay
// panes as traversal groups with heading = pane title, and
// the alert-toast politeness classification incl. the exact
// 12-pattern region-restart detector (kind-gated to
// simulator alerts, case-insensitive title+body).
//
// macOS translation (never an iOS/Android shell copy):
// drawers/sheets become window-scoped overlay panes in a
// resizable multi-window app; VoiceOver announcements post
// only to the owning window and only while it is key (a
// background window's toast never interrupts speech in the
// key window — it is held until its window becomes key);
// keyboard focus moves to the pane heading on open and
// restores to the menu-bar/toolbar trigger on close only
// when focus is still inside the pane in that window
// (cycle-497 rule); Escape closes the topmost pane of the
// key window only. SwiftUI wiring at adoption:
// accessibilityElement(children: .contain) +
// accessibilityLabel(paneTitle) + accessibilityHeading on
// the heading, macPoliteStatus/macAssertiveAlert on toast
// cards — descendants are never cleared/merged.
//
// Android defects NOT copied: (1) a blank localized title
// would set an empty paneTitle — blank falls back to the
// pane's default title; (2) a modal record shown both as a
// modal dialog and a toast would announce twice — when the
// modal dialog is presented the toast live region is
// suppressed; (3) re-rendering the same toast re-set the
// live region — a toast announces once per presentation
// per window, dismissal re-arms it; (4) the whole toast
// card is one click-to-dismiss target — VoiceOver gets a
// distinct "Dismiss alert" action, card text stays
// readable. Region-restart substring patterns are kept
// exact for parity (kind gate limits false positives).
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacOverlayKind539: Equatable, CaseIterable {
    case places
    case snapshotPreview
    case notificationCenter

    var identifier: String {
        switch self {
        case .places: return "places_drawer"
        case .snapshotPreview: return "snapshot_preview_sheet"
        case .notificationCenter: return "notification_center_drawer"
        }
    }
    /// Fallback when the localized title is blank (defect 1);
    /// matches Android's string resources in English.
    var defaultTitle: String {
        switch self {
        case .places: return "Places"
        case .snapshotPreview: return "Snapshot Preview"
        case .notificationCenter: return "Notifications"
        }
    }
}

/// One overlay pane: paneTitle + traversal group, heading
/// carries the same title, descendants untouched.
struct MacOverlayPane539: Equatable {
    var kind: MacOverlayKind539
    var paneTitle: String
    var windowId: String
    var isTraversalGroup: Bool { true }
    var clearsDescendants: Bool { false }
    var heading: String { paneTitle }
    var identifier: String { kind.identifier }

    init(kind: MacOverlayKind539, localizedTitle: String?,
         windowId: String) {
        self.kind = kind
        let trimmed = (localizedTitle ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.paneTitle = trimmed.isEmpty ? kind.defaultTitle : trimmed
        self.windowId = windowId
    }

    /// VoiceOver pane announcement on open — owning window
    /// only, and only while that window is key.
    func openAnnouncement(keyWindowId: String?) -> String? {
        guard keyWindowId == windowId else { return nil }
        return paneTitle
    }
}

enum MacOverlayFocus539: Equatable {
    case focusHeading(pane: String, window: String)
    case restoreTrigger(String, window: String)
    case none
}

/// Per-window overlay stack. Windows are independent: the
/// same pane may be open in two windows, Escape and focus
/// restore act only in the key window.
struct MacOverlayStack539: Equatable {
    private(set) var panes: [MacOverlayPane539] = []
    private var triggers: [String: String] = [:] // pane id -> trigger

    func panes(inWindow windowId: String) -> [MacOverlayPane539] {
        panes.filter { $0.windowId == windowId }
    }
    func top(inWindow windowId: String) -> MacOverlayPane539? {
        panes(inWindow: windowId).last
    }

    /// Opening a pane already open in that window re-focuses
    /// its heading instead of stacking a duplicate.
    mutating func open(_ pane: MacOverlayPane539,
                       trigger: String?) -> MacOverlayFocus539 {
        if let existing = panes.first(where: {
            $0.kind == pane.kind && $0.windowId == pane.windowId
        }) {
            return .focusHeading(pane: existing.identifier,
                                 window: pane.windowId)
        }
        panes.append(pane)
        if let trigger {
            triggers["\(pane.windowId)/\(pane.identifier)"] = trigger
        }
        return .focusHeading(pane: pane.identifier,
                             window: pane.windowId)
    }

    /// Close the topmost pane of `windowId` (Escape). Focus
    /// restores to its trigger only if focus is still inside
    /// the pane and that window is still key (cycle 497).
    mutating func closeTop(windowId: String, keyWindowId: String?,
                           focusStillInside: Bool)
        -> (closed: MacOverlayPane539?, focus: MacOverlayFocus539) {
        guard let pane = top(inWindow: windowId) else {
            return (nil, .none)
        }
        panes.removeAll {
            $0.kind == pane.kind && $0.windowId == windowId
        }
        let key = "\(windowId)/\(pane.identifier)"
        let trigger = triggers.removeValue(forKey: key)
        guard focusStillInside, keyWindowId == windowId,
              let trigger else { return (pane, .none) }
        return (pane, .restoreTrigger(trigger, window: windowId))
    }
}

// MARK: - Alert toast live regions

enum MacAlertKind539: Equatable {
    case simulatorAlert
    case other
}

struct MacAlertToast539: Equatable {
    var id: String
    var title: String
    var body: String
    var kind: MacAlertKind539
    var requiresCaution: Bool
    var modal: Bool
    var windowId: String
    /// True when the same record is also presented as a
    /// modal dialog, which announces itself (defect 2).
    var modalDialogPresented: Bool = false

    /// Exact Android RegionRestartAlertDetector patterns.
    static let restartPatterns = [
        "region restart", "region is restarting",
        "region will restart", "simulator is restarting",
        "simulator will restart", "will restart in",
        "restarting in", "restart for maintenance",
        "shutting down", "shut down in", "going down for",
        "rolling restart",
    ]

    var isRegionRestart: Bool {
        guard kind == .simulatorAlert else { return false }
        let combined = (title + " " + body).lowercased()
        return Self.restartPatterns.contains { combined.contains($0) }
    }

    /// AlertToastAccessibility.isCriticalOrErrorAlert.
    var isCriticalOrError: Bool {
        requiresCaution || modal || isRegionRestart
    }

    /// Live-region priority, or nil when the toast must not
    /// announce (modal dialog already announcing).
    var livePriority: MacLivePriority497? {
        if modalDialogPresented { return nil }
        return isCriticalOrError ? .assertive : .polite
    }

    var announcementText: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return b }
        if b.isEmpty { return t }
        return "\(t): \(b)"
    }

    /// Distinct VoiceOver action; card text stays readable
    /// (defect 4).
    var dismissActionLabel: String { "Dismiss alert" }
}

struct MacToastAnnouncement539: Equatable {
    var toastId: String
    var priority: MacLivePriority497
    var text: String
    var windowId: String
}

/// Window-scoped toast announcer: announce once per
/// presentation (defect 3), hold while the owning window
/// is not key, assertive before polite on flush.
struct MacToastAnnouncer539: Equatable {
    private(set) var presented: Set<String> = [] // window/id
    private(set) var held: [MacAlertToast539] = []

    private func key(_ toast: MacAlertToast539) -> String {
        "\(toast.windowId)/\(toast.id)"
    }

    /// Returns the announcement to post now, or nil when
    /// suppressed, already announced, or held for its
    /// window to become key.
    mutating func present(_ toast: MacAlertToast539,
                          keyWindowId: String?)
        -> MacToastAnnouncement539? {
        guard toast.livePriority != nil,
              !toast.announcementText.isEmpty else { return nil }
        guard !presented.contains(key(toast)) else { return nil }
        presented.insert(key(toast))
        guard keyWindowId == toast.windowId else {
            held.append(toast)
            return nil
        }
        return announcement(for: toast)
    }

    /// Flush held toasts when a window becomes key:
    /// assertive first, arrival order within a priority.
    mutating func windowBecameKey(_ windowId: String)
        -> [MacToastAnnouncement539] {
        let mine = held.filter { $0.windowId == windowId }
        held.removeAll { $0.windowId == windowId }
        let ordered = mine.filter { $0.livePriority == .assertive }
            + mine.filter { $0.livePriority == .polite }
        return ordered.compactMap { announcement(for: $0) }
    }

    /// Dismissal re-arms the toast and drops any held copy.
    mutating func dismiss(id: String, windowId: String) {
        presented.remove("\(windowId)/\(id)")
        held.removeAll { $0.id == id && $0.windowId == windowId }
    }

    private func announcement(for toast: MacAlertToast539)
        -> MacToastAnnouncement539? {
        guard let priority = toast.livePriority else { return nil }
        return MacToastAnnouncement539(
            toastId: toast.id, priority: priority,
            text: toast.announcementText, windowId: toast.windowId)
    }
}
