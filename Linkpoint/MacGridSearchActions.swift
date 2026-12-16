import Foundation
import Observation
import SwiftUI

// Mirror cycle 464 (macOS): Android PR #118 feature
// 2c0aea4cd85c9b740b06e7dcfaaa337c1ebf2e4c "feat(search):
// wire parcel/event/group search actions and align group
// modal" (5 files +262/-38, parent abbdd3dd, read exactly
// via PAT: ViewerHost.kt, GridSearchScreen.kt,
// ProfileIntegrationTest.kt, ViewerSession.kt,
// SplashGestureSearchParcelTest.kt).
//
// Credited, not duplicated: cycle-433 MacWorldMap433
// (Parcel/Event directory coordinates, maturity flags, wire
// ids 54/55, 179/180, 343/344) and MacRlvaPolicy
// canTeleportLocation() (tploc). The gap was policy+modal:
// no teleportToParcel resolution plan, no host-scope
// teleport survival, and no parcel/event/group inspector
// sheet on macOS.
//
// macOS translation, never an iOS/Android copy: the Compose
// dialogs become resizable sheets in the session window
// (mouse + keyboard, Return/Escape via default/cancel
// actions, menu/context-menu presentable); the 48 dp
// result/action floor is kept as the established 48 pt
// MacAccessibleControls row floor; testTags become
// accessibility identifiers with the same names; Material
// icons/colours become SF Symbols/system semantic colours;
// "Tap Confirm Join" becomes "Click Confirm Join".
//
// Wiring honesty: base exposes no shell verb yet for
// requestParcelInfo / requestEventInfo /
// requestGroupProfileAsync (awaitGroupProfile alias) /
// joinGroup / teleportToParcel (U-67), so sheets take
// adapter callbacks and nothing invents wire behaviour.
// Apple proof pending: no Xcode, UNVERIFIED-ON-APPLE.

/// Directory parcel fields the inspector/teleport read
/// (Android `ParcelDirectoryInfo`).
public struct MacParcelDirectoryInfo464: Equatable {
    public var parcelId: UUID
    public var ownerId: UUID
    public var name: String
    public var description: String
    public var simName: String
    public var regionHandle: Int64
    public var gridX: Int
    public var gridY: Int
    public var localX: Float
    public var localY: Float
    public var localZ: Float
    public var maturityLabel: String
    public var dwell: Float
    public var actualArea: Int
    public var salePrice: Int
    public var auctionId: Int

    public init(parcelId: UUID, ownerId: UUID, name: String,
                description: String, simName: String,
                regionHandle: Int64, gridX: Int, gridY: Int,
                localX: Float, localY: Float, localZ: Float,
                maturityLabel: String, dwell: Float,
                actualArea: Int, salePrice: Int, auctionId: Int) {
        self.parcelId = parcelId; self.ownerId = ownerId
        self.name = name; self.description = description
        self.simName = simName; self.regionHandle = regionHandle
        self.gridX = gridX; self.gridY = gridY
        self.localX = localX; self.localY = localY
        self.localZ = localZ; self.maturityLabel = maturityLabel
        self.dwell = dwell; self.actualArea = actualArea
        self.salePrice = salePrice; self.auctionId = auctionId
    }
}

/// Directory event fields the inspector/teleport read
/// (Android `EventDirectoryInfo`).
public struct MacEventDirectoryInfo464: Equatable {
    public var eventId: Int64
    public var name: String
    public var category: String
    public var description: String
    public var date: String
    public var durationMinutes: Int64
    public var maturityLabel: String
    public var simName: String
    public var creator: String
    public var cover: Int64
    public var amount: Int64
    public var regionHandle: Int64
    public var gridX: Int
    public var gridY: Int
    public var localX: Float
    public var localY: Float
    public var localZ: Float

    public init(eventId: Int64, name: String, category: String,
                description: String, date: String,
                durationMinutes: Int64, maturityLabel: String,
                simName: String, creator: String, cover: Int64,
                amount: Int64, regionHandle: Int64, gridX: Int,
                gridY: Int, localX: Float, localY: Float,
                localZ: Float) {
        self.eventId = eventId; self.name = name
        self.category = category; self.description = description
        self.date = date; self.durationMinutes = durationMinutes
        self.maturityLabel = maturityLabel; self.simName = simName
        self.creator = creator; self.cover = cover
        self.amount = amount; self.regionHandle = regionHandle
        self.gridX = gridX; self.gridY = gridY
        self.localX = localX; self.localY = localY
        self.localZ = localZ
    }
}

/// Group profile fields the inspector reads (Android
/// `GroupProfile`).
public struct MacGroupProfile464: Equatable {
    public var groupId: UUID
    public var name: String
    public var charter: String
    public var insigniaId: UUID
    public var founderId: UUID
    public var memberTitle: String
    public var memberCount: Int
    public var roleCount: Int
    public var openEnrollment: Bool
    public var membershipFee: Int

    public init(groupId: UUID, name: String, charter: String,
                insigniaId: UUID, founderId: UUID,
                memberTitle: String, memberCount: Int,
                roleCount: Int, openEnrollment: Bool,
                membershipFee: Int) {
        self.groupId = groupId; self.name = name
        self.charter = charter; self.insigniaId = insigniaId
        self.founderId = founderId; self.memberTitle = memberTitle
        self.memberCount = memberCount; self.roleCount = roleCount
        self.openEnrollment = openEnrollment
        self.membershipFee = membershipFee
    }
}

/// How a directory teleport resolves (Android
/// `ViewerSession.teleportToParcel` + the place/event
/// inspector Teleport buttons).
public enum MacDirectoryTeleportPlan464: Equatable {
    case byRegionHandle(handle: Int64, x: Float, y: Float,
                        z: Float, label: String)
    case bySimName(simName: String, x: Float, y: Float, z: Float)
    case rlvaRestricted(message: String)
    case unavailable(message: String)
}

public enum MacGridSearchPolicy464 {
    /// Android waits: ParcelInfo/EventInfo/GroupProfile/
    /// JoinGroup all `withTimeoutOrNull(8_000)`.
    public static let parcelInfoTimeoutMs = 8_000
    public static let eventInfoTimeoutMs = 8_000
    public static let groupProfileTimeoutMs = 8_000
    public static let joinGroupTimeoutMs = 8_000
    /// Group inspector scroll cap (Android 320 -> 360 dp)
    /// and insignia edge (56 dp), as pt.
    public static let groupScrollMaxHeightPt: CGFloat = 360
    public static let insigniaEdgePt: CGFloat = 56

    public static let nullUUID = UUID(
        uuidString: "00000000-0000-0000-0000-000000000000")!

    static func isBlank(_ s: String) -> Bool {
        s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Destination label: "<name|sim> (<x>, <y>, <z>)",
    /// coordinates truncated toward zero (Kotlin toInt()).
    public static func destinationLabel(name: String,
                                        simName: String,
                                        x: Float, y: Float,
                                        z: Float) -> String {
        let base = isBlank(name) ? simName : name
        return "\(base) (\(Int(x)), \(Int(y)), \(Int(z)))"
    }

    /// `teleportToParcel`: RLVa gate first, then the 8 s
    /// ParcelInfo resolution, then handle/sim-name/error.
    /// `info == nil` is the timed-out/unavailable reply.
    public static func parcelTeleportPlan(
        canTeleportLocation: Bool,
        info: MacParcelDirectoryInfo464?
    ) -> MacDirectoryTeleportPlan464 {
        if !canTeleportLocation {
            return .rlvaRestricted(
                message: "Teleporting by location is restricted by RLVa")
        }
        guard let info else {
            return .unavailable(
                message: "Parcel details unavailable for teleport")
        }
        return directoryTeleportPlan(
            name: info.name, simName: info.simName,
            regionHandle: info.regionHandle,
            x: info.localX, y: info.localY, z: info.localZ)
    }

    /// Place/event inspector Teleport button resolution.
    public static func directoryTeleportPlan(
        name: String, simName: String, regionHandle: Int64,
        x: Float, y: Float, z: Float
    ) -> MacDirectoryTeleportPlan464 {
        if regionHandle != 0 {
            return .byRegionHandle(
                handle: regionHandle, x: x, y: y, z: z,
                label: destinationLabel(name: name,
                                        simName: simName,
                                        x: x, y: y, z: z))
        }
        if !isBlank(simName) {
            return .bySimName(simName: simName, x: x, y: y, z: z)
        }
        return .unavailable(
            message: "Destination coordinates unavailable for \(name)")
    }

    public static func teleportEnabled(regionHandle: Int64,
                                       simName: String) -> Bool {
        regionHandle != 0 || !isBlank(simName)
    }

    // MARK: Parcel inspector copy

    public static func parcelTitle(_ info: MacParcelDirectoryInfo464) -> String {
        isBlank(info.name) ? "Parcel" : info.name
    }

    public static func parcelSubtitle(_ info: MacParcelDirectoryInfo464) -> String {
        let sim = isBlank(info.simName)
            ? "Region \(info.gridX), \(info.gridY)" : info.simName
        return "\(sim) (\(Int(info.localX)), \(Int(info.localY)), "
            + "\(Int(info.localZ))) · \(info.maturityLabel) · "
            + "Traffic: \(String(format: "%.0f", Double(info.dwell)))"
    }

    public static func parcelMeta(_ info: MacParcelDirectoryInfo464) -> String? {
        var parts: [String] = []
        if info.actualArea > 0 { parts.append("Area: \(info.actualArea) m²") }
        if info.salePrice > 0 { parts.append("For Sale: L$\(info.salePrice)") }
        if info.auctionId > 0 { parts.append("Auction #\(info.auctionId)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // MARK: Event inspector copy

    public static func eventTitle(_ info: MacEventDirectoryInfo464) -> String {
        isBlank(info.name) ? "Event #\(info.eventId)" : info.name
    }

    public static func eventSubtitle(_ info: MacEventDirectoryInfo464) -> String {
        var parts: [String] = []
        if !isBlank(info.category) { parts.append(info.category) }
        if !isBlank(info.date) { parts.append(info.date) }
        if info.durationMinutes > 0 {
            parts.append("\(info.durationMinutes) min")
        }
        parts.append(info.maturityLabel)
        return parts.joined(separator: " · ")
    }

    public static func eventLocationLabel(_ info: MacEventDirectoryInfo464) -> String {
        let sim = isBlank(info.simName)
            ? "Region \(info.gridX), \(info.gridY)" : info.simName
        var label = "\(sim) (\(Int(info.localX)), \(Int(info.localY)), "
            + "\(Int(info.localZ)))"
        if info.cover > 0 { label += " · Cover: L$\(info.amount)" }
        if !isBlank(info.creator) { label += " · Host: \(info.creator)" }
        return label
    }

    // MARK: Group inspector copy (PR #118 alignment)

    public static func groupTitle(_ p: MacGroupProfile464) -> String {
        isBlank(p.name) ? "Group" : p.name
    }

    /// Role count moved out of the subtitle into the
    /// insignia card (PR #118).
    public static func groupSubtitle(_ p: MacGroupProfile464) -> String {
        "\(p.memberCount) members · "
            + (p.openEnrollment ? "Open enrollment" : "Invite only")
            + (p.membershipFee > 0 ? " · Fee: L$\(p.membershipFee)"
                                   : " · Free")
    }

    public static func insigniaDescription(_ p: MacGroupProfile464) -> String {
        "\(groupTitle(p)) insignia"
    }

    public static func memberTitleLine(_ p: MacGroupProfile464) -> String {
        "Member title: \(isBlank(p.memberTitle) ? "—" : p.memberTitle)"
    }

    public static func rolesLine(_ p: MacGroupProfile464) -> String {
        "\(p.roleCount) roles · "
            + (p.openEnrollment ? "Open enrollment" : "Invite only")
    }

    public static let charterHeading = "CHARTER"

    public static func charterText(_ p: MacGroupProfile464) -> String {
        isBlank(p.charter) ? "No group charter provided." : p.charter
    }

    public static func needsFeeConfirmation(
        _ p: MacGroupProfile464, isMember: Bool,
        confirmJoinFeeGroupId: UUID?
    ) -> Bool {
        !isMember && p.openEnrollment && p.membershipFee > 0
            && confirmJoinFeeGroupId == p.groupId
    }

    /// Fee banner shows for any non-member open-enrollment
    /// fee group, not only while confirming (PR #118);
    /// nil hides it.
    public static func feeBannerText(
        _ p: MacGroupProfile464, isMember: Bool,
        needsFeeConfirmation: Bool
    ) -> String? {
        guard !isMember && p.openEnrollment
                && p.membershipFee > 0 else { return nil }
        if needsFeeConfirmation {
            return "Confirm joining \(p.name) for "
                + "L$\(p.membershipFee). Click Confirm Join to proceed."
        }
        return "Joining this group charges a "
            + "L$\(p.membershipFee) enrollment fee."
    }

    /// Founder Profile hides while fee-confirming (PR #118).
    public static func founderProfileVisible(
        _ p: MacGroupProfile464, needsFeeConfirmation: Bool
    ) -> Bool {
        !needsFeeConfirmation && p.founderId != nullUUID
    }

    public static func founderProfileName(knownName: String?) -> String {
        knownName ?? "Founder"
    }

    public static func joinLabel(_ p: MacGroupProfile464) -> String {
        p.membershipFee > 0
            ? "Join Group (L$\(p.membershipFee))" : "Join Group"
    }

    public static func confirmJoinLabel(_ p: MacGroupProfile464) -> String {
        "Confirm Join (L$\(p.membershipFee))"
    }

    /// Accessibility identifiers, same names as Android
    /// testTags (ProfileIntegrationTest contract).
    public static let identifiers = [
        "grid_search_place_dialog", "grid_search_place_teleport",
        "grid_search_place_owner_profile",
        "grid_search_event_dialog", "grid_search_event_teleport",
        "grid_search_event_host_profile",
        "grid_search_group_dialog",
        "grid_search_group_founder_profile",
        "grid_search_group_join", "grid_search_group_join_confirm",
        "grid_search_group_invite_only",
        "grid_search_group_activate", "grid_search_group_chat",
    ]
}

/// Host-scope teleport launcher (Android ViewerHost
/// `teleportByRegionHandle` / `teleportToParcel` on the
/// host scope): owned by the session window, never by a
/// sheet, so dismissing the inspector does not cancel an
/// in-flight teleport. Failures are swallowed exactly as
/// Android's runCatching launch (the session surfaces its
/// own notices); a zero handle is a no-op.
@MainActor
@Observable
public final class MacGridSearchTeleportHost464 {
    // Mirror cycle 644 (@Observable batch 24, final): no
    // view reads this host (code search: definition only);
    // the retained task table is @ObservationIgnored.
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []

    public init() {}

    public func teleportByRegionHandle(
        regionHandle: Int64, x: Float, y: Float, z: Float,
        destinationLabel: String = "Map Destination",
        perform: @escaping () async throws -> Void
    ) {
        if regionHandle == 0 { return }
        launch(perform)
    }

    public func teleportToParcel(
        parcelId: UUID,
        perform: @escaping () async throws -> Void
    ) {
        launch(perform)
    }

    private func launch(
        _ perform: @escaping () async throws -> Void
    ) {
        let task = Task { try? await perform() }
        tasks.append(task)
    }

    /// Test/inspection hook: launches retained by the host.
    public var retainedLaunchCount: Int { tasks.count }
}

// MARK: - Inspector sheets

private struct MacInspectorActionRow464<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        HStack(spacing: 8) {
            Spacer()
            content
        }
    }
}

public struct MacParcelInspectorSheet464: View {
    public let info: MacParcelDirectoryInfo464
    public let ownerName: String
    public let onOwnerProfile: (UUID, String) -> Void
    public let onTeleport: (MacDirectoryTeleportPlan464) -> Void
    public let onClose: () -> Void

    public init(info: MacParcelDirectoryInfo464, ownerName: String,
                onOwnerProfile: @escaping (UUID, String) -> Void,
                onTeleport: @escaping (MacDirectoryTeleportPlan464) -> Void,
                onClose: @escaping () -> Void) {
        self.info = info; self.ownerName = ownerName
        self.onOwnerProfile = onOwnerProfile
        self.onTeleport = onTeleport; self.onClose = onClose
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(MacGridSearchPolicy464.parcelTitle(info))
                .font(.title2)
            Text(MacGridSearchPolicy464.parcelSubtitle(info))
                .foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(MacGridSearchPolicy464.isBlank(info.description)
                         ? "No description." : info.description)
                    if let meta = MacGridSearchPolicy464.parcelMeta(info) {
                        Text(meta).font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 320)
            MacInspectorActionRow464 {
                if info.ownerId != MacGridSearchPolicy464.nullUUID {
                    Button("Owner Profile") {
                        onOwnerProfile(info.ownerId, ownerName)
                    }
                    .frame(minHeight: MacAccessibleControls.minControlRowHeight)
                    .accessibilityLabel(MacAccessibleControls.formatEntityActionLabel(
                        action: "Owner Profile", entity: ownerName))
                    .help(MacAccessibleControls.formatEntityActionLabel(
                        action: "Owner Profile", entity: ownerName))
                    .accessibilityIdentifier("grid_search_place_owner_profile")
                }
                Button("Teleport") {
                    onTeleport(MacGridSearchPolicy464.directoryTeleportPlan(
                        name: info.name, simName: info.simName,
                        regionHandle: info.regionHandle,
                        x: info.localX, y: info.localY, z: info.localZ))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!MacGridSearchPolicy464.teleportEnabled(
                    regionHandle: info.regionHandle,
                    simName: info.simName))
                .frame(minHeight: MacAccessibleControls.minControlRowHeight)
                .accessibilityLabel(MacAccessibleControls.formatEntityActionLabel(
                    action: "Teleport", entity: info.name,
                    fallbackEntity: info.simName))
                .help(MacAccessibleControls.formatEntityActionLabel(
                    action: "Teleport", entity: info.name,
                    fallbackEntity: info.simName))
                .accessibilityIdentifier("grid_search_place_teleport")
            }
        }
        .padding(16)
        .frame(minWidth: 420, idealWidth: 520, maxWidth: 640)
        .accessibilityIdentifier("grid_search_place_dialog")
    }
}

public struct MacEventInspectorSheet464: View {
    public let info: MacEventDirectoryInfo464
    public let ownerId: UUID
    public let hostName: String
    public let onHostProfile: (UUID, String) -> Void
    public let onTeleport: (MacDirectoryTeleportPlan464) -> Void
    public let onClose: () -> Void

    public init(info: MacEventDirectoryInfo464, ownerId: UUID,
                hostName: String,
                onHostProfile: @escaping (UUID, String) -> Void,
                onTeleport: @escaping (MacDirectoryTeleportPlan464) -> Void,
                onClose: @escaping () -> Void) {
        self.info = info; self.ownerId = ownerId
        self.hostName = hostName
        self.onHostProfile = onHostProfile
        self.onTeleport = onTeleport; self.onClose = onClose
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(MacGridSearchPolicy464.eventTitle(info))
                .font(.title2)
            Text(MacGridSearchPolicy464.eventSubtitle(info))
                .foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(MacGridSearchPolicy464.isBlank(info.description)
                         ? "No description." : info.description)
                    Text(MacGridSearchPolicy464.eventLocationLabel(info))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 320)
            MacInspectorActionRow464 {
                if ownerId != MacGridSearchPolicy464.nullUUID {
                    Button("Host Profile") {
                        onHostProfile(ownerId, hostName)
                    }
                    .frame(minHeight: MacAccessibleControls.minControlRowHeight)
                    .accessibilityLabel(MacAccessibleControls.formatEntityActionLabel(
                        action: "Host Profile", entity: hostName))
                    .help(MacAccessibleControls.formatEntityActionLabel(
                        action: "Host Profile", entity: hostName))
                    .accessibilityIdentifier("grid_search_event_host_profile")
                }
                Button("Teleport") {
                    onTeleport(MacGridSearchPolicy464.directoryTeleportPlan(
                        name: info.name, simName: info.simName,
                        regionHandle: info.regionHandle,
                        x: info.localX, y: info.localY, z: info.localZ))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!MacGridSearchPolicy464.teleportEnabled(
                    regionHandle: info.regionHandle,
                    simName: info.simName))
                .frame(minHeight: MacAccessibleControls.minControlRowHeight)
                .accessibilityLabel(MacAccessibleControls.formatEntityActionLabel(
                    action: "Teleport", entity: info.name,
                    fallbackEntity: info.simName))
                .help(MacAccessibleControls.formatEntityActionLabel(
                    action: "Teleport", entity: info.name,
                    fallbackEntity: info.simName))
                .accessibilityIdentifier("grid_search_event_teleport")
            }
        }
        .padding(16)
        .frame(minWidth: 420, idealWidth: 520, maxWidth: 640)
        .accessibilityIdentifier("grid_search_event_dialog")
    }
}

public struct MacGroupInspectorSheet464: View {
    public let profile: MacGroupProfile464
    public let isMember: Bool
    public let founderKnownName: String?
    public let insigniaImage: Image?
    public let onFounderProfile: (UUID, String) -> Void
    public let onActivateTag: (UUID) -> Void
    public let onGroupChat: (UUID) -> Void
    public let onJoin: (UUID) async -> Bool
    public let onStatus: (Bool, String) -> Void
    public let onClose: () -> Void

    @State private var confirmJoinFeeGroupId: UUID?
    @State private var joiningGroup = false

    public init(profile: MacGroupProfile464, isMember: Bool,
                founderKnownName: String?,
                insigniaImage: Image? = nil,
                onFounderProfile: @escaping (UUID, String) -> Void,
                onActivateTag: @escaping (UUID) -> Void,
                onGroupChat: @escaping (UUID) -> Void,
                onJoin: @escaping (UUID) async -> Bool,
                onStatus: @escaping (Bool, String) -> Void,
                onClose: @escaping () -> Void) {
        self.profile = profile; self.isMember = isMember
        self.founderKnownName = founderKnownName
        self.insigniaImage = insigniaImage
        self.onFounderProfile = onFounderProfile
        self.onActivateTag = onActivateTag
        self.onGroupChat = onGroupChat; self.onJoin = onJoin
        self.onStatus = onStatus; self.onClose = onClose
    }

    private var needsFeeConfirmation: Bool {
        MacGridSearchPolicy464.needsFeeConfirmation(
            profile, isMember: isMember,
            confirmJoinFeeGroupId: confirmJoinFeeGroupId)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(MacGridSearchPolicy464.groupTitle(profile))
                .font(.title2)
            Text(MacGridSearchPolicy464.groupSubtitle(profile))
                .foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Group {
                            if let insigniaImage {
                                insigniaImage.resizable()
                                    .aspectRatio(contentMode: .fit)
                            } else {
                                Image(systemName: "person.3.fill")
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: MacGridSearchPolicy464.insigniaEdgePt,
                               height: MacGridSearchPolicy464.insigniaEdgePt)
                        .accessibilityLabel(
                            MacGridSearchPolicy464.insigniaDescription(profile))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(MacGridSearchPolicy464.memberTitleLine(profile))
                                .lineLimit(1)
                            Text(MacGridSearchPolicy464.rolesLine(profile))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .overlay(RoundedRectangle(cornerRadius: 6)
                        .stroke(Color(nsColor: .separatorColor)))
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(MacGridSearchPolicy464.charterHeading)
                            .font(.caption).foregroundStyle(.secondary)
                        Text(MacGridSearchPolicy464.charterText(profile))
                    }

                    if let banner = MacGridSearchPolicy464.feeBannerText(
                        profile, isMember: isMember,
                        needsFeeConfirmation: needsFeeConfirmation) {
                        HStack(spacing: 8) {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(needsFeeConfirmation
                                                 ? Color.orange
                                                 : Color.accentColor)
                            Text(banner).font(.callout)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .overlay(RoundedRectangle(cornerRadius: 6)
                            .stroke(Color(nsColor: .separatorColor)
                                .opacity(0.7)))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: MacGridSearchPolicy464.groupScrollMaxHeightPt)

            MacInspectorActionRow464 {
                if MacGridSearchPolicy464.founderProfileVisible(
                    profile,
                    needsFeeConfirmation: needsFeeConfirmation) {
                    Button("Founder Profile") {
                        onFounderProfile(
                            profile.founderId,
                            MacGridSearchPolicy464.founderProfileName(
                                knownName: founderKnownName))
                    }
                    .frame(minHeight: MacAccessibleControls.minControlRowHeight)
                    .accessibilityIdentifier("grid_search_group_founder_profile")
                }
                if isMember {
                    Button("Activate Tag") {
                        onActivateTag(profile.groupId)
                        onStatus(false,
                                 "Activated tag for \(profile.name)")
                    }
                    .frame(minHeight: MacAccessibleControls.minControlRowHeight)
                    .accessibilityIdentifier("grid_search_group_activate")
                    Button("Group Chat") {
                        onGroupChat(profile.groupId)
                        onStatus(false,
                                 "Group chat started for \(profile.name)")
                        onClose()
                    }
                    .keyboardShortcut(.defaultAction)
                    .frame(minHeight: MacAccessibleControls.minControlRowHeight)
                    .accessibilityIdentifier("grid_search_group_chat")
                } else if profile.openEnrollment {
                    if needsFeeConfirmation {
                        Button("Cancel") { confirmJoinFeeGroupId = nil }
                            .keyboardShortcut(.cancelAction)
                            .frame(minHeight: MacAccessibleControls.minControlRowHeight)
                        Button(MacGridSearchPolicy464.confirmJoinLabel(profile)) {
                            join()
                        }
                        .keyboardShortcut(.defaultAction)
                        .disabled(joiningGroup)
                        .frame(minHeight: MacAccessibleControls.minControlRowHeight)
                        .accessibilityIdentifier("grid_search_group_join_confirm")
                    } else {
                        Button(MacGridSearchPolicy464.joinLabel(profile)) {
                            if profile.membershipFee > 0 {
                                confirmJoinFeeGroupId = profile.groupId
                            } else {
                                join()
                            }
                        }
                        .keyboardShortcut(.defaultAction)
                        .disabled(joiningGroup)
                        .frame(minHeight: MacAccessibleControls.minControlRowHeight)
                        .accessibilityIdentifier("grid_search_group_join")
                    }
                } else {
                    Button("Invite Only") {}
                        .disabled(true)
                        .frame(minHeight: MacAccessibleControls.minControlRowHeight)
                        .accessibilityIdentifier("grid_search_group_invite_only")
                }
            }
        }
        .padding(16)
        .frame(minWidth: 420, idealWidth: 520, maxWidth: 640)
        .accessibilityIdentifier("grid_search_group_dialog")
    }

    private func join() {
        joiningGroup = true
        confirmJoinFeeGroupId = nil
        Task {
            let ok = await onJoin(profile.groupId)
            joiningGroup = false
            onStatus(!ok, ok ? "Joined \(profile.name)"
                             : "Could not join \(profile.name)")
            if ok { onClose() }
        }
    }
}
