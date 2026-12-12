import Foundation

// Mirror cycle 491 pinned vectors: parcel-admin gating
// (Android PR #177(b)). Cases mirror Android
// ParcelPermissionsAndSyncTest verbatim where they exist,
// plus the macOS menu/window translation and the
// terraform-guard defect fix. Pure Foundation; verified
// on this VM by the python mirror in
// docs/MIRROR-CYCLE-491.md (no Xcode — UNVERIFIED-ON-APPLE).

enum MacParcelAdminGate491TestVectors {
    static func pinnedVectors491() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias G = MacParcelAdminGate491
        typealias P = MacParcelGroupPowers491

        let selfId = UUID(uuidString:
            "11111111-1111-1111-1111-111111111111")!
        let otherId = UUID(uuidString:
            "22222222-2222-2222-2222-222222222222")!
        let groupId = UUID(uuidString:
            "33333333-3333-3333-3333-333333333333")!
        let zeroId = G.nilUUID

        func parcel(_ localId: Int, _ owner: UUID?,
                    group: UUID? = nil)
            -> MacParcelGateParcel491 {
            MacParcelGateParcel491(localId: localId,
                                   ownerId: owner,
                                   groupId: group)
        }

        // Android canManageParcelAllowsOwnerAndDeniesVisitor.
        out["ownerAndVisitor"] =
            G.canManage(parcel: parcel(1, selfId),
                        selfId: selfId, groups: [])
            && !G.canManage(parcel: parcel(2, otherId),
                            selfId: selfId, groups: [])
            && !G.canManage(parcel: parcel(3, zeroId),
                            selfId: selfId, groups: [])
            && !G.canManage(parcel: parcel(4, nil),
                            selfId: selfId, groups: [])
            && !G.canManage(parcel: parcel(1, selfId),
                            selfId: nil, groups: [])
            && G.authority(parcel: parcel(1, selfId),
                           selfId: selfId, groups: [])
                == .owner

        // Android canManageParcelChecksGroupPowersFor
        // GroupDeededLand (owner == group id).
        let groupParcel = parcel(5, groupId, group: groupId)
        func grp(_ id: UUID, _ powers: Int64)
            -> MacParcelGateGroup491 {
            MacParcelGateGroup491(id: id, powers: powers)
        }
        out["groupPowers"] =
            !G.canManage(parcel: groupParcel,
                         selfId: selfId, groups: [])
            && !G.canManage(parcel: groupParcel,
                            selfId: selfId,
                            groups: [grp(groupId, 0)])
            && !G.canManage(
                parcel: groupParcel, selfId: selfId,
                groups: [grp(UUID(), P.manageParcelMask)])
            && G.canManage(
                parcel: groupParcel, selfId: selfId,
                groups: [grp(groupId, P.landChangeIdentity)])
            && G.canManage(
                parcel: groupParcel, selfId: selfId,
                groups: [grp(groupId,
                             P.landReturnGroupOwned)])
            && G.authority(
                parcel: groupParcel, selfId: selfId,
                groups: [grp(groupId, P.landChangeIdentity)])
                == .groupOfficer
            // Coarse mask, kept for parity: LAND_ALLOW_FLY
            // alone grants full admin (defect, header).
            && G.canManage(parcel: groupParcel,
                           selfId: selfId,
                           groups: [grp(groupId,
                                        P.landAllowFly)])
            // SESSION_MODERATOR alone does NOT grant.
            && !G.canManage(
                parcel: groupParcel, selfId: selfId,
                groups: [grp(groupId, P.sessionModerator)])

        // Android canManageParcelAllowsEstateOwnerAnd
        // GodlikeSessions.
        let tenant = parcel(6, otherId)
        out["estateAndGodlike"] =
            G.canManage(parcel: tenant, selfId: selfId,
                        groups: [], estateOwnerId: selfId)
            && !G.canManage(parcel: tenant, selfId: selfId,
                            groups: [],
                            estateOwnerId: otherId)
            && G.canManage(parcel: tenant, selfId: selfId,
                           groups: [], isGodlike: true)
            && G.authority(parcel: tenant, selfId: selfId,
                           groups: [],
                           estateOwnerId: selfId)
                == .estateOwner
            && G.authority(parcel: tenant, selfId: selfId,
                           groups: [], isGodlike: true)
                == .godlike
            // Check order: estate owner manages even an
            // unowned parcel; godlike passes with no self;
            // neither passes with no parcel / bad localId.
            && G.canManage(parcel: parcel(7, nil),
                           selfId: selfId, groups: [],
                           estateOwnerId: selfId)
            && G.canManage(parcel: tenant, selfId: nil,
                           groups: [], isGodlike: true)
            && !G.canManage(parcel: nil, selfId: selfId,
                            groups: [], isGodlike: true)
            && !G.canManage(parcel: parcel(-1, selfId),
                            selfId: selfId, groups: [],
                            isGodlike: true)

        // Mask composition: 17 powers, moderator excluded.
        out["mask"] =
            P.manageParcelMask.nonzeroBitCount == 17
            && (P.manageParcelMask & P.sessionModerator) == 0
            && (P.manageParcelMask & P.landChangeIdentity)
                != 0
            && (P.manageParcelMask
                & P.landReturnGroupOwned) != 0
            && P.landChangeIdentity == 1 << 15
            && P.landReturnGroupOwned == 1 << 48

        // Android session refusal: unauthorized mutations
        // refused, no-parcel refused distinctly; every
        // surface incl. terraform shares the guard (the
        // terraform session-gate defect is fixed here).
        out["mutationGuard"] =
            G.mutationVerdict(parcel: nil, selfId: selfId,
                              groups: []) == .noParcel
            && G.mutationVerdict(parcel: parcel(-1, selfId),
                                 selfId: selfId, groups: [])
                == .noParcel
            && G.mutationVerdict(parcel: tenant,
                                 selfId: selfId, groups: [])
                == .notAuthorized
            && G.mutationVerdict(parcel: parcel(1, selfId),
                                 selfId: selfId, groups: [])
                == .allowed
            && MacParcelSurface491.allCases.count == 7
            && MacParcelSurface491.allCases.allSatisfy {
                G.mutationEnabled($0,
                                  parcel: parcel(1, selfId),
                                  selfId: selfId,
                                  groups: [])
                && !G.mutationEnabled($0, parcel: tenant,
                                      selfId: selfId,
                                      groups: [])
            }

        // macOS translation: window opens read-only for
        // everyone; Land menu present-but-disabled when
        // unauthorized, enabled for the owner.
        out["macWindowAndMenu"] =
            G.windowOpenableReadonly
            && !G.landMenuItemsEnabled(parcel: tenant,
                                       selfId: selfId,
                                       groups: [])
            && !G.landMenuItemsEnabled(parcel: nil,
                                       selfId: selfId,
                                       groups: [])
            && G.landMenuItemsEnabled(
                parcel: parcel(1, selfId), selfId: selfId,
                groups: [])

        // Return-objects: 8/4 offered with verbatim copy,
        // confirm required and never the default action;
        // owner type 2 not offered.
        out["returnObjects"] =
            G.returnOthersType == 8
            && G.returnGroupType == 4
            && G.returnOwnerTypeNotOffered == 2
            && G.returnRequiresConfirm
            && !G.returnConfirmIsDefaultAction
            && G.returnTitle(forType: 8)
                == "Return Non-Owner Objects?"
            && G.returnTitle(forType: 4)
                == "Return Group Objects?"
            && G.returnTitle(forType: 2) == nil
            && (G.returnMessage(forType: 8) ?? "")
                .hasSuffix("This cannot be undone.")
            && (G.returnMessage(forType: 4) ?? "")
                .hasSuffix("This cannot be undone.")

        // Copy pins (Android strings verbatim).
        out["copy"] =
            G.readonlyNotice.hasPrefix("Read-only: only "
                + "the parcel owner")
            && G.notAuthorizedMessage
                == "You do not have permission to edit "
                + "this parcel."
            && G.waitingForParcelData
                == "Waiting for parcel data from the "
                + "region…"
            && G.returnOthersLabel == "Return Others"
            && G.returnGroupLabel == "Return Group"

        return out
    }
}
