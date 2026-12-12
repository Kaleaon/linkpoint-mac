import Foundation
import SwiftUI

// MARK: - Parcel-admin gating (mirror cycle 491)
//
// Android PR #177(b) (merge f9413493, shipped v2.0.0.346;
// cycle 490 mirrored #177(a) confirm/Undo and excluded
// this half): parcel administration is gated by
// `canManageParcel` (Models.kt) — godlike, estate owner,
// direct parcel owner, or a member of the owning group
// holding at least one parcel-management group power
// (`ParcelGroupPowers.MANAGE_PARCEL_MASK`, powers decoded
// from AgentGroupDataUpdate). The ParcelAdminScreen stays
// navigable read-only for everyone else (readonly banner,
// fields readOnly, switches/buttons disabled), and the
// session refuses unauthorized mutations outright
// (updateParcelProperties / updateParcelAccessList /
// returnParcelObjects return false, state untouched).
// Return-objects (8 = others, 4 = group) additionally sit
// behind the #177(a) confirm dialog.
//
// macOS translation (mouse + keyboard, multi-window, menu
// bar — never an iOS/Android copy):
//   * The Land & Parcel window/panel opens for everyone
//     (read-only, like Android's navigable tabs); only
//     mutation controls disable. Menu-bar Land items are
//     present-but-disabled when unauthorized — the macOS
//     menu convention (contrast voice moderation's
//     hidden-not-disabled context menu, cycle 18).
//   * Return-objects confirmation is a window-attached
//     alert; per cycle 490 the destructive button is
//     never the default action (Return cannot confirm),
//     Cancel is cancel-role (Escape).
//   * Enablement is recomputed from live inputs, never
//     cached: group powers can arrive after login
//     (AgentGroupDataUpdate), and a cached "not
//     authorized" would strand an officer (same rule as
//     VoiceModeration, cycle 18).
//
// Android defects recorded, not copied:
//   * `terraformLand` is NOT session-gated on Android —
//     only the Apply button disables. Here terraform is
//     in the mutation-guard set like every other verb.
//   * The session `canManageParcel()` never passes
//     `isGodlike` (defaults false), so the godlike path
//     is dead in the shipped session. The predicate keeps
//     the parameter; wiring must pass it explicitly.
//   * The mask is coarse: ANY one of the 17 powers (even
//     LAND_ALLOW_FLY alone) grants full admin including
//     ban-list and return-objects. Kept for parity with
//     Android's pinned test; per-action refinement is a
//     base/U-67 decision, not a shell divergence.
//   * Group lookup keys on `ownerId == group.id` only;
//     `groupId`/`isGroupOwned` are ignored, so a parcel
//     set (not deeded) to a group grants its officers
//     nothing. Estate MANAGERS are likewise excluded —
//     only the estate owner. Both kept verbatim.
//   * Return-owner (type 2) exists in the session verb
//     but no UI offers it; only 8/4 are offered here too.
//
// Wiring honesty: base (U-67) exposes no parcel state,
// group powers, or parcel verbs to this shell yet, so
// the live panel below renders the gate with no parcel
// (waiting + read-only, every mutation disabled) and the
// Land menu items ship disabled. The predicate, guard,
// and enablement map are complete for the day base
// lands them; nothing here invents protocol behaviour.

/// Group powers that count toward parcel management
/// (Android `ParcelGroupPowers`, Models.kt verbatim).
enum MacParcelGroupPowers491 {
    static let landChangeIdentity: Int64 = 1 << 15
    static let landSetLandingPoint: Int64 = 1 << 16
    static let landChangeMedia: Int64 = 1 << 17
    static let landEdit: Int64 = 1 << 18
    static let landOptions: Int64 = 1 << 19
    static let landAllowEditLand: Int64 = 1 << 20
    static let landAllowFly: Int64 = 1 << 21
    static let landAllowCreate: Int64 = 1 << 22
    static let landAllowLandmark: Int64 = 1 << 23
    static let landAllowSetHome: Int64 = 1 << 25
    static let landManageAllowed: Int64 = 1 << 26
    static let landManageBanned: Int64 = 1 << 27
    static let landManagePasses: Int64 = 1 << 28
    static let landAdmin: Int64 = 1 << 29
    static let landReturnGroupSet: Int64 = 1 << 33
    static let landReturnNonGroup: Int64 = 1 << 34
    static let sessionModerator: Int64 = 1 << 37
    static let landReturnGroupOwned: Int64 = 1 << 48

    /// Android MANAGE_PARCEL_MASK: 17 powers.
    /// SESSION_MODERATOR is deliberately NOT in the mask
    /// (it gates voice moderation, cycle 18).
    static let manageParcelMask: Int64 =
        landChangeIdentity | landSetLandingPoint
        | landChangeMedia | landEdit | landOptions
        | landAllowEditLand | landAllowFly
        | landAllowCreate | landAllowLandmark
        | landAllowSetHome | landManageAllowed
        | landManageBanned | landManagePasses
        | landAdmin | landReturnGroupSet
        | landReturnNonGroup | landReturnGroupOwned
}

/// The parcel facts the gate reads (Android `ParcelInfo`
/// subset; `groupId`/`isGroupOwned` carried for display
/// even though the predicate ignores them — see header).
struct MacParcelGateParcel491: Equatable {
    var localId: Int
    var ownerId: UUID?
    var groupId: UUID?
    var isGroupOwned: Bool

    init(localId: Int, ownerId: UUID?, groupId: UUID? = nil,
         isGroupOwned: Bool = false) {
        self.localId = localId
        self.ownerId = ownerId
        self.groupId = groupId
        self.isGroupOwned = isGroupOwned
    }
}

/// One group membership with its powers (Android
/// `GroupInfo` subset; powers from AgentGroupDataUpdate).
struct MacParcelGateGroup491: Equatable {
    var id: UUID
    var powers: Int64
}

/// Why the gate allows (or not) — Android check order.
enum MacParcelAuthority491: Equatable {
    case none
    case godlike
    case estateOwner
    case owner
    case groupOfficer
}

/// Mutation surfaces the gate controls (Android tabs:
/// General / Options / Access & Return / Terraform /
/// Estate, plus the session verbs behind them).
enum MacParcelSurface491: String, CaseIterable {
    case general
    case options
    case accessList
    case banList
    case returnObjects
    case terraform
    case estate
}

/// Session-level mutation verdict (Android verbs return
/// false and leave state untouched when unauthorized).
enum MacParcelMutationVerdict491: Equatable {
    case allowed
    case noParcel
    case notAuthorized
}

enum MacParcelAdminGate491 {
    static let nilUUID = UUID(uuidString:
        "00000000-0000-0000-0000-000000000000")!

    // Android strings_settings.xml, verbatim.
    static let readonlyNotice =
        "Read-only: only the parcel owner or authorized "
        + "group officers can modify parcel settings or "
        + "return objects."
    static let notAuthorizedMessage =
        "You do not have permission to edit this parcel."
    static let waitingForParcelData =
        "Waiting for parcel data from the region…"

    // Return-objects (Android ParcelAdminScreen): only
    // others (8) and group (4) are offered; owner (2)
    // exists in the verb but has no UI on either shell.
    static let returnOthersType: Int64 = 8
    static let returnGroupType: Int64 = 4
    static let returnOwnerTypeNotOffered: Int64 = 2
    static let returnOthersLabel = "Return Others"
    static let returnGroupLabel = "Return Group"
    static let returnOthersTitle = "Return Non-Owner Objects?"
    static let returnOthersMessage =
        "Returns all objects on this parcel owned by other "
        + "residents back to their owners' inventories. "
        + "This cannot be undone."
    static let returnGroupTitle = "Return Group Objects?"
    static let returnGroupMessage =
        "Returns all group-owned or group-set objects on "
        + "this parcel back to their owners' inventories. "
        + "This cannot be undone."

    /// Android `canManageParcel` verbatim, check order
    /// included: no parcel / negative localId denies even
    /// godlike; godlike passes before the self check;
    /// estate owner passes before the owner checks (so an
    /// estate owner manages even an unowned parcel);
    /// nil/zero owner denies everyone else.
    static func authority(
        parcel: MacParcelGateParcel491?,
        selfId: UUID?,
        groups: [MacParcelGateGroup491],
        estateOwnerId: UUID? = nil,
        isGodlike: Bool = false
    ) -> MacParcelAuthority491 {
        guard let parcel, parcel.localId >= 0 else {
            return .none
        }
        if isGodlike { return .godlike }
        guard let selfId, selfId != nilUUID else {
            return .none
        }
        if let estateOwnerId, estateOwnerId == selfId {
            return .estateOwner
        }
        guard let owner = parcel.ownerId, owner != nilUUID
        else { return .none }
        if owner == selfId { return .owner }
        guard let owningGroup = groups.first(where: {
            $0.id == owner
        }) else { return .none }
        return (owningGroup.powers
            & MacParcelGroupPowers491.manageParcelMask) != 0
            ? .groupOfficer : .none
    }

    static func canManage(
        parcel: MacParcelGateParcel491?,
        selfId: UUID?,
        groups: [MacParcelGateGroup491],
        estateOwnerId: UUID? = nil,
        isGodlike: Bool = false
    ) -> Bool {
        authority(parcel: parcel, selfId: selfId,
                  groups: groups,
                  estateOwnerId: estateOwnerId,
                  isGodlike: isGodlike) != .none
    }

    /// The window/panel and its tabs open for everyone;
    /// only mutations gate (Android readonly banner).
    static let windowOpenableReadonly = true

    /// Every mutation surface shares the one predicate —
    /// Android has no per-surface refinement (coarse-mask
    /// defect, header). Terraform included here even
    /// though Android's session verb forgot it.
    static func mutationEnabled(
        _ surface: MacParcelSurface491,
        parcel: MacParcelGateParcel491?,
        selfId: UUID?,
        groups: [MacParcelGateGroup491],
        estateOwnerId: UUID? = nil,
        isGodlike: Bool = false
    ) -> Bool {
        _ = surface
        return canManage(parcel: parcel, selfId: selfId,
                         groups: groups,
                         estateOwnerId: estateOwnerId,
                         isGodlike: isGodlike)
    }

    /// Menu-bar Land items: present-but-disabled when
    /// unauthorized (macOS menu convention).
    static func landMenuItemsEnabled(
        parcel: MacParcelGateParcel491?,
        selfId: UUID?,
        groups: [MacParcelGateGroup491],
        estateOwnerId: UUID? = nil,
        isGodlike: Bool = false
    ) -> Bool {
        canManage(parcel: parcel, selfId: selfId,
                  groups: groups,
                  estateOwnerId: estateOwnerId,
                  isGodlike: isGodlike)
    }

    /// Session-verb guard: refuse before any send, leave
    /// state untouched (Android update*/return* false).
    static func mutationVerdict(
        parcel: MacParcelGateParcel491?,
        selfId: UUID?,
        groups: [MacParcelGateGroup491],
        estateOwnerId: UUID? = nil,
        isGodlike: Bool = false
    ) -> MacParcelMutationVerdict491 {
        guard let parcel, parcel.localId >= 0 else {
            return .noParcel
        }
        return canManage(parcel: parcel, selfId: selfId,
                         groups: groups,
                         estateOwnerId: estateOwnerId,
                         isGodlike: isGodlike)
            ? .allowed : .notAuthorized
    }

    /// Return-objects always confirms first (#177(a)
    /// dialog; cycle 490: never the default action).
    static let returnRequiresConfirm = true
    static let returnConfirmIsDefaultAction = false

    static func returnTitle(forType type: Int64) -> String? {
        switch type {
        case returnOthersType: return returnOthersTitle
        case returnGroupType: return returnGroupTitle
        default: return nil
        }
    }

    static func returnMessage(forType type: Int64) -> String? {
        switch type {
        case returnOthersType: return returnOthersMessage
        case returnGroupType: return returnGroupMessage
        default: return nil
        }
    }
}

/// Live Land & Parcel panel (panel id "parcel", More-hub
/// PARCEL destination). Base exposes no parcel state yet
/// (U-67), so this renders the honest gate state: waiting
/// for parcel data, read-only banner, every mutation
/// control disabled. When base lands parcel/groups, the
/// same view takes live inputs and enablement follows
/// `MacParcelAdminGate491` with no shape change.
struct MacParcelAdminGateView491: View {
    var parcel: MacParcelGateParcel491?
    var selfId: UUID?
    var groups: [MacParcelGateGroup491] = []
    var estateOwnerId: UUID?
    var isGodlike: Bool = false

    private var canManage: Bool {
        MacParcelAdminGate491.canManage(
            parcel: parcel, selfId: selfId, groups: groups,
            estateOwnerId: estateOwnerId,
            isGodlike: isGodlike)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Land & Parcel")
                .font(.title3)
            if parcel == nil {
                Text(MacParcelAdminGate491
                    .waitingForParcelData)
                    .foregroundStyle(.secondary)
            }
            if !canManage {
                Text(MacParcelAdminGate491.readonlyNotice)
                    .font(.callout)
                    .padding(10)
                    .background(.quaternary,
                                in: RoundedRectangle(
                                    cornerRadius: 8))
                    .accessibilityIdentifier(
                        "parcel_readonly_banner")
            }
            HStack(spacing: 8) {
                Button(MacParcelAdminGate491
                    .returnOthersLabel) {}
                    .disabled(!canManage)
                    .accessibilityIdentifier(
                        "parcel_return_others")
                Button(MacParcelAdminGate491
                    .returnGroupLabel) {}
                    .disabled(!canManage)
                    .accessibilityIdentifier(
                        "parcel_return_group")
            }
            Spacer()
        }
        .padding(16)
        .frame(minWidth: 360, minHeight: 280,
               alignment: .topLeading)
        .accessibilityIdentifier("parcel_admin_screen")
    }
}
