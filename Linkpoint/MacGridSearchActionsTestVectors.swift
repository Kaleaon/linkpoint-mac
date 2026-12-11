import Foundation

// Mirror cycle 464 (macOS) pinned vectors: Android PR #118
// feature 2c0aea4c — SplashGestureSearchParcelTest fixture
// values (ParcelInfoReply/EventInfoReply/JoinGroupReply)
// and ProfileIntegrationTest identifier contract, plus the
// teleportToParcel / group-modal policy. First Xcode run
// must execute pinnedVectors464(); UNVERIFIED-ON-APPLE.

public enum MacGridSearchActionsTestVectors464 {
    public static func pinnedVectors464() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacGridSearchPolicy464
        let nullId = P.nullUUID
        let parcelId = UUID()
        let ownerId = UUID()
        let groupId = UUID()
        let founderId = UUID()

        // Timeouts: all four Android waits are 8 s.
        check("timeouts", P.parcelInfoTimeoutMs == 8_000
            && P.eventInfoTimeoutMs == 8_000
            && P.groupProfileTimeoutMs == 8_000
            && P.joinGroupTimeoutMs == 8_000)
        check("geometry", P.groupScrollMaxHeightPt == 360
            && P.insigniaEdgePt == 56
            && MacAccessibleControls.minControlRowHeight == 48)

        // Android fixture: ParcelInfoReply global
        // (256128, 256064, 24) flags 0x01 -> local
        // (128, 64), Moderate (cycle-433 DirectoryPlace).
        let fixtureParcel = MacWorldMap433.DirectoryPlace(
            globalX: 256_128, globalY: 256_064, globalZ: 24,
            flags: 0x01)
        check("fixtureParcel", fixtureParcel.localX == 128
            && fixtureParcel.localY == 64
            && fixtureParcel.maturityLabel == "Moderate"
            && fixtureParcel.regionHandle != 0)
        // Android fixture: EventInfoReply global
        // (256140, 256090, 26) -> local (140, 90).
        let fixtureEvent = MacWorldMap433.DirectoryPlace(
            globalX: 256_140, globalY: 256_090, globalZ: 26,
            flags: 0)
        check("fixtureEvent", fixtureEvent.localX == 140
            && fixtureEvent.localY == 90
            && fixtureEvent.maturityLabel == "General")

        let parcel = MacParcelDirectoryInfo464(
            parcelId: parcelId, ownerId: ownerId,
            name: "Builders Plaza", description: "Community sandbox",
            simName: "BuildersRegion",
            regionHandle: fixtureParcel.regionHandle,
            gridX: 1000, gridY: 1000, localX: 128, localY: 64,
            localZ: 24, maturityLabel: "Moderate", dwell: 42.5,
            actualArea: 2048, salePrice: 0, auctionId: 0)

        // teleportToParcel: RLVa gate precedes resolution.
        check("rlvaGate", P.parcelTeleportPlan(
            canTeleportLocation: false, info: parcel)
            == .rlvaRestricted(message:
                "Teleporting by location is restricted by RLVa"))
        check("rlvaGateNil", P.parcelTeleportPlan(
            canTeleportLocation: false, info: nil)
            == .rlvaRestricted(message:
                "Teleporting by location is restricted by RLVa"))
        // Timed-out ParcelInfo (nil after 8 s).
        check("parcelUnavailable", P.parcelTeleportPlan(
            canTeleportLocation: true, info: nil)
            == .unavailable(message:
                "Parcel details unavailable for teleport"))
        // Handle path with exact label.
        check("parcelHandle", P.parcelTeleportPlan(
            canTeleportLocation: true, info: parcel)
            == .byRegionHandle(
                handle: fixtureParcel.regionHandle,
                x: 128, y: 64, z: 24,
                label: "Builders Plaza (128, 64, 24)"))
        // Sim-name fallback when handle is 0.
        var simParcel = parcel
        simParcel.regionHandle = 0
        check("parcelSimFallback", P.parcelTeleportPlan(
            canTeleportLocation: true, info: simParcel)
            == .bySimName(simName: "BuildersRegion",
                          x: 128, y: 64, z: 24))
        // No handle, no sim name: exact error.
        simParcel.simName = "  "
        check("parcelNoCoords", P.parcelTeleportPlan(
            canTeleportLocation: true, info: simParcel)
            == .unavailable(message:
                "Destination coordinates unavailable for Builders Plaza"))
        check("teleportEnabled", P.teleportEnabled(
                regionHandle: 1, simName: "")
            && P.teleportEnabled(regionHandle: 0,
                                 simName: "BuildersRegion")
            && !P.teleportEnabled(regionHandle: 0, simName: " "))
        // Label falls back to sim name, truncates coords.
        check("label", P.destinationLabel(
                name: "", simName: "BuildersRegion",
                x: 128.9, y: 64.1, z: 24.5)
            == "BuildersRegion (128, 64, 24)")

        // Parcel inspector copy.
        check("parcelCopy", P.parcelTitle(parcel) == "Builders Plaza"
            && P.parcelSubtitle(parcel)
                == "BuildersRegion (128, 64, 24) · Moderate · Traffic: 42"
            && P.parcelMeta(parcel) == "Area: 2048 m²")
        var saleParcel = parcel
        saleParcel.salePrice = 500
        saleParcel.auctionId = 7
        check("parcelMetaSale", P.parcelMeta(saleParcel)
            == "Area: 2048 m² · For Sale: L$500 · Auction #7")
        var blankParcel = parcel
        blankParcel.name = ""
        blankParcel.simName = ""
        blankParcel.actualArea = 0
        check("parcelBlank", P.parcelTitle(blankParcel) == "Parcel"
            && P.parcelSubtitle(blankParcel).hasPrefix("Region 1000, 1000")
            && P.parcelMeta(blankParcel) == nil)

        // Event inspector copy (Android fixture values).
        let event = MacEventDirectoryInfo464(
            eventId: 4242, name: "Mesh Workshop",
            category: "Education",
            description: "Hands-on mesh upload workshop",
            date: "2026-12-11 18:00", durationMinutes: 90,
            maturityLabel: "General", simName: "BuildersRegion",
            creator: "Host Resident", cover: 0, amount: 0,
            regionHandle: fixtureEvent.regionHandle,
            gridX: 1000, gridY: 1000, localX: 140, localY: 90,
            localZ: 26)
        check("eventCopy", P.eventTitle(event) == "Mesh Workshop"
            && P.eventSubtitle(event)
                == "Education · 2026-12-11 18:00 · 90 min · General"
            && P.eventLocationLabel(event)
                == "BuildersRegion (140, 90, 26) · Host: Host Resident")
        var coverEvent = event
        coverEvent.cover = 1
        coverEvent.amount = 100
        check("eventCover", P.eventLocationLabel(coverEvent)
            == "BuildersRegion (140, 90, 26) · Cover: L$100"
                + " · Host: Host Resident")
        var blankEvent = event
        blankEvent.name = ""
        blankEvent.category = ""
        blankEvent.date = ""
        blankEvent.durationMinutes = 0
        check("eventBlank", P.eventTitle(blankEvent) == "Event #4242"
            && P.eventSubtitle(blankEvent) == "General")

        // Group modal alignment.
        let group = MacGroupProfile464(
            groupId: groupId, name: "Builders", charter: "Build well.",
            insigniaId: UUID(), founderId: founderId,
            memberTitle: "Builder", memberCount: 120,
            roleCount: 4, openEnrollment: true, membershipFee: 250)
        check("groupSubtitle", P.groupSubtitle(group)
            == "120 members · Open enrollment · Fee: L$250")
        check("groupCard", P.memberTitleLine(group)
                == "Member title: Builder"
            && P.rolesLine(group) == "4 roles · Open enrollment"
            && P.insigniaDescription(group) == "Builders insignia"
            && P.charterHeading == "CHARTER"
            && P.charterText(group) == "Build well.")
        var freeGroup = group
        freeGroup.membershipFee = 0
        freeGroup.memberTitle = ""
        freeGroup.charter = ""
        check("groupFree", P.groupSubtitle(freeGroup)
                == "120 members · Open enrollment · Free"
            && P.memberTitleLine(freeGroup) == "Member title: —"
            && P.charterText(freeGroup)
                == "No group charter provided."
            && P.joinLabel(freeGroup) == "Join Group")
        var inviteGroup = group
        inviteGroup.openEnrollment = false
        check("groupInvite", P.groupSubtitle(inviteGroup)
                == "120 members · Invite only · Fee: L$250"
            && P.rolesLine(inviteGroup) == "4 roles · Invite only")

        // Fee confirmation state machine.
        check("feeConfirmState", !P.needsFeeConfirmation(
                group, isMember: false, confirmJoinFeeGroupId: nil)
            && P.needsFeeConfirmation(
                group, isMember: false,
                confirmJoinFeeGroupId: groupId)
            && !P.needsFeeConfirmation(
                group, isMember: true,
                confirmJoinFeeGroupId: groupId)
            && !P.needsFeeConfirmation(
                inviteGroup, isMember: false,
                confirmJoinFeeGroupId: groupId)
            && !P.needsFeeConfirmation(
                freeGroup, isMember: false,
                confirmJoinFeeGroupId: groupId))
        // Fee banner: visible before confirming too.
        check("feeBanner", P.feeBannerText(
                group, isMember: false,
                needsFeeConfirmation: false)
                == "Joining this group charges a L$250 enrollment fee."
            && P.feeBannerText(
                group, isMember: false,
                needsFeeConfirmation: true)
                == "Confirm joining Builders for L$250. "
                    + "Click Confirm Join to proceed."
            && P.feeBannerText(
                group, isMember: true,
                needsFeeConfirmation: false) == nil
            && P.feeBannerText(
                inviteGroup, isMember: false,
                needsFeeConfirmation: false) == nil
            && P.feeBannerText(
                freeGroup, isMember: false,
                needsFeeConfirmation: false) == nil)
        // Founder profile: hidden while confirming / null id.
        check("founder", P.founderProfileVisible(
                group, needsFeeConfirmation: false)
            && !P.founderProfileVisible(
                group, needsFeeConfirmation: true)
            && P.founderProfileName(knownName: nil) == "Founder"
            && P.founderProfileName(knownName: "Ada") == "Ada")
        var founderless = group
        founderless.founderId = nullId
        check("founderNull", !P.founderProfileVisible(
            founderless, needsFeeConfirmation: false))
        // Join labels (PR #118: "Join Group (L$…)").
        check("joinLabels", P.joinLabel(group)
                == "Join Group (L$250)"
            && P.confirmJoinLabel(group) == "Confirm Join (L$250)")

        // Identifier contract (ProfileIntegrationTest).
        check("identifiers", P.identifiers.count == 13
            && Set(P.identifiers).count == 13
            && P.identifiers.contains("grid_search_place_teleport")
            && P.identifiers.contains("grid_search_event_host_profile")
            && P.identifiers.contains("grid_search_group_founder_profile")
            && P.identifiers.contains("grid_search_group_join_confirm")
            && P.identifiers.contains("grid_search_group_invite_only"))

        return failures
    }
}
