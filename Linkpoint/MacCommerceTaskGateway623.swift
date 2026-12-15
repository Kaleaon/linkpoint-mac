import Foundation

// MARK: - Capability-gated commerce + task inventory (623)
//
// Origin: Apple (iOS) 58538e2a..9984e75e is one commit,
// "Fix Appetize runtime layers: ChatLog export, l10n
// count, HUD preset" — an iOS runtime/test fix (a
// Transferable DataRepresentation for the iOS chat log
// plus two test-expectation corrections), with no
// substantive contract to translate. This leg therefore
// takes the queued mac parity chunk from cycle 622:
// the object-commerce and task-inventory gateways from
// iOS PR #194's CapabilityGateways.swift, following the
// object-properties gateway landed in cycle 622
// (MacObjectGateway622, remote 9fa96517).
//
// Genuine macOS gap: mac had the buy sheet
// (MacObjectBuySheet, cycle 463) and its result type
// (MacBuyObjectResult) but no gateway layer, so a Buy /
// Contents command would embed an inline stub or invent
// a purchase result / contents rows while linkpoint-base
// buyObjectAsync / task-inventory verbs are unlanded.
// These gateways report honest availability and never
// fabricate grid state: pending buy = .invalidSale with
// the pending notice (never .sent), pending contents =
// [] that must not render as proven-empty (see
// mayDisplayContents).
//
// macOS parameters, not an iOS copy: Buy and Contents
// are reached by right-click context menu, the menu
// bar, or a keyboard command in a resizable
// multi-window shell; selection and session are per
// window, so the gateways are stateless and shared
// while each window passes its own selection count,
// sale type, and session flag. Contents rows reuse the
// existing mac type MacBuySheetContentsItem (the fields
// the mac buy sheet already reads), not iOS
// ShoppingTaskItem. No touch, no safe areas, no
// single-window hub routing. Sandbox/entitlements
// unchanged. UNVERIFIED-ON-APPLE (no Xcode here).

/// Protocol-typed gateway for in-world object purchases
/// (`ObjectBuy` / `buyObjectAsync`), iOS
/// ObjectCommerceGateway semantics over the existing mac
/// result type.
protocol MacObjectCommerceGateway {
    var capabilityStatus: MacCapabilityAvailability { get }

    func buyObject(
        localId: Int64,
        saleType: Int,
        salePrice: Int,
        hasSession: Bool
    ) async -> MacBuyObjectResult
}

/// Default commerce gateway while base `buyObjectAsync`
/// is unlanded on macOS. Stateless: safe to share across
/// windows; per-window state arrives as parameters.
struct MacPendingBaseObjectCommerceGateway:
    MacObjectCommerceGateway
{
    static let pendingBaseNotice =
        "In-world object purchases are not available in "
        + "this build yet."

    var capabilityStatus: MacCapabilityAvailability {
        .pendingBase
    }

    func buyObject(
        localId: Int64,
        saleType: Int,
        salePrice: Int,
        hasSession: Bool
    ) async -> MacBuyObjectResult {
        _ = (localId, saleType, salePrice)
        guard hasSession else { return .disconnected }
        return .invalidSale(reason: Self.pendingBaseNotice)
    }
}

/// Outcome returned by `MacTaskInventoryGateway`
/// mutation operations (iOS TaskInventoryActionResult).
enum MacTaskInventoryActionResult: Equatable, Sendable {
    case succeeded(String)
    case pendingBase(String)
    case noSession
    case failed(String)
}

/// Protocol-typed gateway for in-world task-inventory
/// listing and mutations (`requestTaskInventory`,
/// `copyTaskInventory`, `wearFolderOutfitItems`,
/// `removeTaskInventoryItem`).
protocol MacTaskInventoryGateway {
    var capabilityStatus: MacCapabilityAvailability { get }

    /// Cached task-inventory rows for `localId`, or `[]`
    /// when unlanded — never fabricates contents rows.
    /// An empty result from a non-live gateway is not
    /// proof the object is empty; see
    /// `MacCommerceTaskPolicy623.mayDisplayContents`.
    func cachedContents(
        localId: Int64,
        hasSession: Bool
    ) -> [MacBuySheetContentsItem]

    func requestContents(
        localId: Int64,
        hasSession: Bool
    ) -> MacCapabilityAvailability
    func copyToInventory(
        localId: Int64,
        hasSession: Bool
    ) -> MacTaskInventoryActionResult
    func copyAndWear(
        localId: Int64,
        hasSession: Bool
    ) -> MacTaskInventoryActionResult
    func copyItem(
        localId: Int64,
        item: MacBuySheetContentsItem,
        hasSession: Bool
    ) -> MacTaskInventoryActionResult
    func removeItem(
        localId: Int64,
        item: MacBuySheetContentsItem,
        hasSession: Bool
    ) -> MacTaskInventoryActionResult
}

/// Default task-inventory gateway while base
/// task-inventory verbs are unlanded on macOS.
/// Stateless, shared across windows.
struct MacPendingBaseTaskInventoryGateway:
    MacTaskInventoryGateway
{
    static let pendingBaseNotice =
        "Viewing and editing object contents is not "
        + "available in this build yet."

    var capabilityStatus: MacCapabilityAvailability {
        .pendingBase
    }

    func cachedContents(
        localId: Int64,
        hasSession: Bool
    ) -> [MacBuySheetContentsItem] {
        _ = (localId, hasSession)
        return []
    }

    func requestContents(
        localId: Int64,
        hasSession: Bool
    ) -> MacCapabilityAvailability {
        _ = localId
        return hasSession ? .pendingBase : .unavailable
    }

    func copyToInventory(
        localId: Int64,
        hasSession: Bool
    ) -> MacTaskInventoryActionResult {
        _ = localId
        guard hasSession else { return .noSession }
        return .pendingBase(
            "Copying object contents to Inventory is not "
                + "available in this build yet."
        )
    }

    func copyAndWear(
        localId: Int64,
        hasSession: Bool
    ) -> MacTaskInventoryActionResult {
        _ = localId
        guard hasSession else { return .noSession }
        return .pendingBase(
            "Copy & Wear is not available in this build yet."
        )
    }

    func copyItem(
        localId: Int64,
        item: MacBuySheetContentsItem,
        hasSession: Bool
    ) -> MacTaskInventoryActionResult {
        _ = localId
        guard hasSession else { return .noSession }
        return .pendingBase(
            "Copying \(item.name) to Inventory is not "
                + "available in this build yet."
        )
    }

    func removeItem(
        localId: Int64,
        item: MacBuySheetContentsItem,
        hasSession: Bool
    ) -> MacTaskInventoryActionResult {
        _ = localId
        guard hasSession else { return .noSession }
        return .pendingBase(
            "Removing \(item.name) from object contents "
                + "is not available in this build yet."
        )
    }
}

/// How a mac Buy / Contents command (context menu /
/// menu bar / keyboard) presents for one window.
enum MacCommercePresentation: Equatable, Sendable {
    /// Nothing selected in this window: disabled.
    case disabledNoSelection
    /// Selected object is not for sale (sale type
    /// outside 1...3, the mac buy sheet's
    /// Original/Copy/Contents set): Buy disabled.
    case disabledNotForSale
    /// Selection exists but no session: disabled, and
    /// no pending-base notice (sign-in is the blocker).
    case disabledNoSession
    /// Session live, base unlanded: enabled, the
    /// surface shows the honest pending notice instead
    /// of a fabricated result or rows.
    case pendingBaseNotice
    /// Live gateway may act.
    case available
}

enum MacCommerceTaskPolicy623 {
    /// Buy presentation. Validation order: selection
    /// first (no target = disabled regardless of login,
    /// as in cycle 622), then sale type (intrinsic to
    /// the selected object — a not-for-sale object never
    /// shows a pending-purchase notice), then session,
    /// then gateway availability. Multi-selection buys
    /// the primary object only, so any count >= 1 is a
    /// selection; negative counts are treated as 0.
    static func buyPresentation(
        availability: MacCapabilityAvailability,
        hasSession: Bool,
        selectionCount: Int,
        saleType: Int
    ) -> MacCommercePresentation {
        guard selectionCount > 0 else {
            return .disabledNoSelection
        }
        guard (1...3).contains(saleType) else {
            return .disabledNotForSale
        }
        guard hasSession else { return .disabledNoSession }
        switch availability {
        case .available:
            return .available
        case .pendingBase, .unavailable:
            // .unavailable with a live session means a
            // base prerequisite is missing, not sign-in;
            // the honest surface is the pending notice.
            return .pendingBaseNotice
        }
    }

    /// Contents presentation: same order minus the sale
    /// gate (contents exist whether or not the object
    /// is for sale).
    static func contentsPresentation(
        availability: MacCapabilityAvailability,
        hasSession: Bool,
        selectionCount: Int
    ) -> MacCommercePresentation {
        guard selectionCount > 0 else {
            return .disabledNoSelection
        }
        guard hasSession else { return .disabledNoSession }
        switch availability {
        case .available:
            return .available
        case .pendingBase, .unavailable:
            return .pendingBaseNotice
        }
    }

    /// Cached contents may be displayed as fact only
    /// from a live gateway. A pending/unavailable
    /// gateway returns `[]`, which must never render
    /// as "this object is empty" (never-fabricate
    /// rule, contents form).
    static func mayDisplayContents(
        availability: MacCapabilityAvailability
    ) -> Bool {
        availability == .available
    }
}
