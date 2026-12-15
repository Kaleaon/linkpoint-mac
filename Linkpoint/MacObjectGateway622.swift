import Foundation

// MARK: - Capability-gated object properties (mirror 622)
//
// Origin: Apple (iOS) 9f61b26b..75c04208 lands three
// Stitch PRs (#194 More Hub docked tool hosts, #213
// settings hub/social, #209 localization) plus the s1311
// accessibility-audit fix. The newest substantive,
// bounded semantic in that range is PR #194's
// capability-gateway layer (CapabilityGateways.swift):
// protocol-typed gateways report honest availability
// (.unavailable / .pendingBase / .available) and never
// fabricate grid state while linkpoint-base verbs are
// unlanded. macOS had no gateway layer at all (code
// search: ObjectPropertiesGateway 0 hits), so an Inspect
// surface here would either embed an inline stub or
// invent object names/sale prices. This leg translates
// the object-properties gateway — the read side an
// Inspect window needs first — to macOS parameters.
// Object commerce / task inventory gateways stay queued
// (they need BuyObjectResult / task-item shapes wired
// per window; separate bounded chunks).
//
// macOS parameters, not an iOS copy: Inspect is reached
// by right-click context menu, the menu bar, or a
// keyboard command in a resizable multi-window shell;
// selection is per window, so the gateway is stateless
// and shared while each window passes its own selection
// count and session flag. No touch, no safe areas, no
// single-window hub routing. Sandbox/entitlements
// unchanged. UNVERIFIED-ON-APPLE (no Xcode here).

/// Honest availability reported by a mac capability
/// gateway (iOS CapabilityAvailability semantics).
enum MacCapabilityAvailability: Equatable, Sendable {
    /// No active session or prerequisite is missing.
    case unavailable
    /// Shell surface wired, base capability unlanded.
    case pendingBase
    /// Core capability live and active.
    case available
}

/// Snapshot of in-world object metadata and sale terms,
/// returned only when base object-properties verbs are
/// live. Field set mirrors the iOS snapshot exactly so
/// a future live gateway swaps in with no UI rewrite.
struct MacObjectPropertiesSnapshot: Equatable, Sendable {
    let localId: Int64
    let objectId: UUID?
    let name: String
    let description: String
    let creatorId: UUID?
    let ownerId: UUID?
    let saleType: Int
    let saleTypeLabel: String
    let salePrice: Int
}

/// Protocol-typed gateway for in-world object properties
/// (`ObjectProperties` / `RequestObjectPropertiesFamily`).
protocol MacObjectPropertiesGateway {
    var capabilityStatus: MacCapabilityAvailability { get }

    /// Cached properties for `localId`, or `nil` when
    /// unlanded/unavailable — never fabricates names or
    /// sale prices.
    func cachedProperties(
        localId: Int64,
        hasSession: Bool
    ) -> MacObjectPropertiesSnapshot?

    /// Requests fresh properties from the simulator.
    func requestProperties(
        localId: Int64,
        hasSession: Bool
    ) -> MacCapabilityAvailability
}

/// Default gateway while base object-property verbs are
/// unlanded on macOS. Stateless: safe to share across
/// windows; per-window state arrives as parameters.
struct MacPendingBaseObjectPropertiesGateway:
    MacObjectPropertiesGateway
{
    var capabilityStatus: MacCapabilityAvailability {
        .pendingBase
    }

    func cachedProperties(
        localId: Int64,
        hasSession: Bool
    ) -> MacObjectPropertiesSnapshot? {
        _ = (localId, hasSession)
        return nil
    }

    func requestProperties(
        localId: Int64,
        hasSession: Bool
    ) -> MacCapabilityAvailability {
        _ = localId
        return hasSession ? .pendingBase : .unavailable
    }
}

/// How a mac Inspect command (context menu / menu bar /
/// keyboard) presents for one window's selection.
enum MacObjectInspectPresentation: Equatable, Sendable {
    /// Nothing selected in this window: command disabled.
    case disabledNoSelection
    /// Selection exists but no session: disabled, and no
    /// pending-base notice (sign-in is the real blocker).
    case disabledNoSession
    /// Session live, base unlanded: command enabled, the
    /// Inspect window shows the honest pending notice
    /// instead of fabricated properties.
    case pendingBaseNotice
    /// Live properties may be shown.
    case available
}

enum MacObjectGatewayPolicy622 {
    static let pendingBaseNotice =
        "Object properties are not available in this "
        + "build yet."

    /// Selection is checked before session: a window with
    /// no selection disables Inspect regardless of login,
    /// matching menu-validation order on macOS (the
    /// command has no target). Multi-selection inspects
    /// the primary object only, so any count >= 1 counts
    /// as a selection; negative counts are treated as 0.
    static func presentation(
        availability: MacCapabilityAvailability,
        hasSession: Bool,
        selectionCount: Int
    ) -> MacObjectInspectPresentation {
        guard selectionCount > 0 else {
            return .disabledNoSelection
        }
        guard hasSession else { return .disabledNoSession }
        switch availability {
        case .available:
            return .available
        case .pendingBase, .unavailable:
            // .unavailable with a live session means a
            // prerequisite is missing in base, not sign-in;
            // the honest surface is the pending notice,
            // never fabricated rows.
            return .pendingBaseNotice
        }
    }

    /// A snapshot may be displayed only from a live
    /// gateway; a pending/unavailable gateway must yield
    /// `nil` cached properties (never-fabricate rule).
    static func mayDisplaySnapshot(
        availability: MacCapabilityAvailability,
        snapshotPresent: Bool
    ) -> Bool {
        availability == .available && snapshotPresent
    }
}
