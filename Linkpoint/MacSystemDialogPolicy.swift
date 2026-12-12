import Foundation

// MARK: - Unified system-dialog queue + CSUB registry (mirror cycle 470)
//
// macOS translation of Android PR #236 merge 5fd69719
// "Unified SystemDialog sheet host and shared CSUB sub-view
// registry" (13 files; SystemDialogSheetHost.kt +1031,
// ThemedSegmentedSubViewBar.kt +213, ViewerHost CSUB,
// SystemDialogAndCsubTest). Credited existing mac work, not
// duplicated: ScriptDialogSheetView (cycle 37, session-window
// sheet, keyboard-first), MacNotification434 (cycle 434:
// simulatorAlert kind, caution/DND banner rule, dismiss),
// MacPayment sheet, MacAutoPilot + dispatcher line. Delta
// here is the unified deterministic queue, the region-restart
// detector/actions, the CSUB table/registry, and the shared
// segmented-bar / autopilot-chip presentation decisions.
//
// macOS parameters, never an Android/iOS copy: no bottom
// sheet over a phone viewport — the queue head presents in
// the existing session-window sheet / notification surface,
// mouse + keyboard (Return/Escape, arrow keys in the native
// segmented Picker), multi-window resizable desktop, menu
// bar. No 48dp touch targets; desktop control sizing applies.
// Shared decode/session queues stay base-owned (U-67).
// UNVERIFIED-ON-APPLE (no Xcode).

enum MacSystemDialog470 {

    // MARK: Region-restart detector (exact Android patterns)

    static let restartPatterns: [String] = [
        "region restart",
        "region is restarting",
        "region will restart",
        "simulator is restarting",
        "simulator will restart",
        "will restart in",
        "restarting in",
        "restart for maintenance",
        "shutting down",
        "shut down in",
        "going down for",
        "rolling restart",
    ]

    /// Only SIMULATOR_ALERT records can be restart alerts;
    /// title+body are matched case-insensitively as one string.
    static func isRegionRestartAlert(_ record: MacNotification434.Record) -> Bool {
        guard record.kind == .simulatorAlert else { return false }
        return isRegionRestartMessage(title: record.title, body: record.body)
    }

    static func isRegionRestartMessage(title: String, body: String) -> Bool {
        let combined = "\(title.lowercased()) \(body.lowercased())"
        return restartPatterns.contains { combined.contains($0) }
    }

    /// Evacuation actions, exact Android labels. TELEPORT HOME
    /// teleports then dismisses the record; STAY and DISMISS
    /// both only dismiss it (Android onStay/onDismiss alike).
    enum RestartAction: String, CaseIterable {
        case teleportHome = "TELEPORT HOME"
        case stay = "STAY"
        case dismiss = "DISMISS"
        var teleportsHome: Bool { self == .teleportHome }
        var dismissesRecord: Bool { true }
    }

    // MARK: Unified moment queue (priorities 0...7)

    enum MomentKind: Int, CaseIterable {
        case cautionScriptPermission = 0  // bypasses DND/zen
        case regionRestartAlert = 1       // bypasses DND/zen
        case teleportOffer = 2            // lure / teleport request
        case paymentPrompt = 3            // user-initiated, bypasses
        case inventoryOrSocialOffer = 4
        case scriptPermission = 5
        case simulatorAlert = 6
        case scriptDialog = 7             // llDialog / llTextBox

        var priority: Int { rawValue }
        var bypassesDoNotDisturb: Bool {
            self == .cautionScriptPermission
                || self == .regionRestartAlert
                || self == .paymentPrompt
        }
        /// Android sheet accent: caution, restart and teleport
        /// moments are urgent; a general simulator alert is
        /// urgent only when its record is modal.
        func isUrgent(modal: Bool = false) -> Bool {
            switch self {
            case .cautionScriptPermission, .regionRestartAlert,
                 .teleportOffer:
                return true
            case .simulatorAlert:
                return modal
            default:
                return false
            }
        }
    }

    struct Moment: Equatable {
        var kind: MomentKind
        var id: String
    }

    struct OfferInput: Equatable {
        var id: String
        /// Lure or TeleportRequest (priority 2); every other
        /// offer (inventory/friend/group) is priority 4.
        var isTeleport: Bool
    }

    /// Deterministic queue, exact Android SystemDialogQueueBuilder
    /// semantics: caution permissions, unread restart alerts and
    /// a user-initiated payment always surface; everything else
    /// is suppressed under DND or zen. Only UNREAD simulator
    /// alerts enter (read/dismissed history never re-prompts).
    /// Result is stably sorted by priority — input order is
    /// preserved inside one priority (Kotlin sortedBy).
    static func buildQueue(
        cautionPermissionIds: [String],
        normalPermissionIds: [String],
        notifications: [MacNotification434.Record],
        offers: [OfferInput],
        paymentPresent: Bool,
        dialogIds: [String],
        doNotDisturb: Bool,
        isZen: Bool = false
    ) -> [Moment] {
        var moments: [Moment] = []
        moments += cautionPermissionIds.map {
            Moment(kind: .cautionScriptPermission, id: $0)
        }
        let unreadAlerts = notifications.filter {
            $0.kind == .simulatorAlert && $0.status == .unread
        }
        let restartAlerts = unreadAlerts.filter { isRegionRestartAlert($0) }
        let generalAlerts = unreadAlerts.filter { !isRegionRestartAlert($0) }
        moments += restartAlerts.map {
            Moment(kind: .regionRestartAlert, id: $0.id)
        }
        if paymentPresent {
            moments.append(Moment(kind: .paymentPrompt, id: "payment"))
        }
        if !doNotDisturb && !isZen {
            moments += offers.filter { $0.isTeleport }.map {
                Moment(kind: .teleportOffer, id: $0.id)
            }
            moments += offers.filter { !$0.isTeleport }.map {
                Moment(kind: .inventoryOrSocialOffer, id: $0.id)
            }
            moments += normalPermissionIds.map {
                Moment(kind: .scriptPermission, id: $0)
            }
            moments += generalAlerts.map {
                Moment(kind: .simulatorAlert, id: $0.id)
            }
            moments += dialogIds.map {
                Moment(kind: .scriptDialog, id: $0)
            }
        }
        return moments.enumerated()
            .sorted {
                if $0.element.kind.priority != $1.element.kind.priority {
                    return $0.element.kind.priority < $1.element.kind.priority
                }
                return $0.offset < $1.offset
            }
            .map { $0.element }
    }

    /// "1 OF N" counter, shown only when more than one moment
    /// is queued (Android queueSize > 1 gate).
    static func queueCounterLabel(queueSize: Int) -> String? {
        queueSize > 1 ? "1 OF \(queueSize)" : nil
    }

    // MARK: Auto-Pilot chip label (exact Android wording)

    /// Nil when idle (chip hidden, viewport never compressed);
    /// otherwise "Following <name> · <d> m" /
    /// "Walking to <label> · <d> m", one decimal place.
    static func autoPilotChipLabel(_ state: MacAutoPilotState) -> String? {
        switch state {
        case .idle:
            return nil
        case .following(_, let targetName, let distanceMeters):
            return "Following \(targetName) · "
                + String(format: "%.1f", distanceMeters) + " m"
        case .walkingTo(let label, _, _, _, let distanceMeters):
            return "Walking to \(label) · "
                + String(format: "%.1f", distanceMeters) + " m"
        }
    }

    // MARK: Segmented sub-view bar presentation

    /// The shared bar hides when there is nothing to switch,
    /// and on the LCARS pack (which renders indented spine
    /// sub-segments under the active tab instead). Scrollable
    /// past three entries (Android default).
    static func subViewBarVisible(entryCount: Int, isLcars: Bool,
                                  hideOnLcars: Bool = true) -> Bool {
        if entryCount == 0 { return false }
        if hideOnLcars && isLcars { return false }
        return true
    }
    static func subViewBarScrollable(entryCount: Int) -> Bool {
        entryCount > 3
    }
    /// LCARS spine segment label, e.g. "CAM 01" under WORLD;
    /// accessibility/test id "lcars_subview_world_cam".
    static func lcarsSegmentLabel(_ entry: MacSubViewEntry470) -> String {
        "\(entry.shortLabel) \(entry.code)"
    }
    static func lcarsSegmentId(screenKey: String,
                               entry: MacSubViewEntry470) -> String {
        "lcars_subview_\(screenKey.lowercased())_\(entry.id)"
    }
}

// MARK: - CSUB sub-view registry (exact Android table)

struct MacSubViewEntry470: Equatable {
    var id: String
    var label: String
    var shortLabel: String
    var code: String = ""
    init(id: String, label: String, shortLabel: String? = nil,
         code: String = "") {
        self.id = id
        self.label = label
        self.shortLabel = shortLabel ?? label
        self.code = code
    }
}

/// Shared registry driving both the segmented bar and LCARS
/// spine sub-segments without desynchronization. Reset on
/// disconnect, logout and account switch (Android lifecycle).
struct MacSubViewRegistry470: Equatable {
    static let screenChat = "CHAT"
    static let screenPeople = "PEOPLE"
    static let screenRadar = "RADAR"
    static let screenMap = "MAP"
    static let screenWorld = "WORLD"
    static let screenOutfits = "OUTFITS"
    static let screenBuild = "BUILD"

    /// Canonical CSUB table, in Android declaration order.
    static let csub: [(screen: String, entries: [MacSubViewEntry470])] = [
        (screenChat, [
            MacSubViewEntry470(id: "local", label: "Local", shortLabel: "LOC", code: "01"),
            MacSubViewEntry470(id: "im", label: "Messages", shortLabel: "IM", code: "02"),
            MacSubViewEntry470(id: "group", label: "Groups", shortLabel: "GRP", code: "03"),
        ]),
        (screenPeople, [
            MacSubViewEntry470(id: "all", label: "All Friends", shortLabel: "ALL", code: "01"),
            MacSubViewEntry470(id: "online", label: "Online", shortLabel: "ONL", code: "02"),
            MacSubViewEntry470(id: "offline", label: "Offline", shortLabel: "OFF", code: "03"),
        ]),
        (screenRadar, [
            MacSubViewEntry470(id: "nearby", label: "Nearby", shortLabel: "NBY", code: "01"),
            MacSubViewEntry470(id: "friends", label: "Friends", shortLabel: "FRD", code: "02"),
        ]),
        (screenMap, [
            MacSubViewEntry470(id: "region", label: "Region", shortLabel: "REG", code: "01"),
            MacSubViewEntry470(id: "landmarks", label: "Landmarks", shortLabel: "LMK", code: "02"),
        ]),
        (screenWorld, [
            MacSubViewEntry470(id: "cam", label: "Camera", shortLabel: "CAM", code: "01"),
            MacSubViewEntry470(id: "gfx", label: "Graphics", shortLabel: "GFX", code: "02"),
        ]),
        (screenOutfits, [
            MacSubViewEntry470(id: "outfits", label: "Outfits", shortLabel: "WORN", code: "01"),
            MacSubViewEntry470(id: "shape", label: "Body Shape", shortLabel: "SHP", code: "02"),
        ]),
        (screenBuild, [
            MacSubViewEntry470(id: "create", label: "Create", shortLabel: "NEW", code: "01"),
            MacSubViewEntry470(id: "object", label: "Object", shortLabel: "OBJ", code: "02"),
            MacSubViewEntry470(id: "permissions", label: "Perms", shortLabel: "PRM", code: "03"),
            MacSubViewEntry470(id: "shape", label: "Shape", shortLabel: "SHP", code: "04"),
            MacSubViewEntry470(id: "texture", label: "Texture", shortLabel: "TEX", code: "05"),
            MacSubViewEntry470(id: "contents", label: "Contents", shortLabel: "CNT", code: "06"),
        ]),
    ]

    private(set) var activeSubViews: [String: String]

    init() {
        activeSubViews = Self.defaultSelections()
    }

    static func defaultSelections() -> [String: String] {
        var out: [String: String] = [:]
        for (screen, entries) in csub {
            if let first = entries.first { out[screen] = first.id }
        }
        return out
    }

    func entriesFor(_ screenKey: String) -> [MacSubViewEntry470] {
        let key = screenKey.uppercased()
        return Self.csub.first { $0.screen == key }?.entries ?? []
    }

    func activeSubView(_ screenKey: String) -> String {
        let key = screenKey.uppercased()
        let entries = entriesFor(key)
        if let current = activeSubViews[key],
           entries.isEmpty || entries.contains(where: { $0.id == current }) {
            return current
        }
        return entries.first?.id ?? ""
    }

    /// Unknown id for a registered screen is ignored; an
    /// unregistered screen still records its selection
    /// (exact Android select()).
    mutating func select(screenKey: String, subViewId: String) {
        let key = screenKey.uppercased()
        let registered = Self.csub.contains { $0.screen == key }
        if registered && !entriesFor(key).contains(where: { $0.id == subViewId }) {
            return
        }
        if activeSubViews[key] != subViewId {
            activeSubViews[key] = subViewId
        }
    }

    mutating func reset() {
        activeSubViews = Self.defaultSelections()
    }
}
