// Mirror cycle 488 (macOS): appearance wire encoding, legacy
// bake sync, AvatarAppearance decoding — Android PR #148
// (merge f512f59a, 8 files +556/-68).
//
// Credited prior macOS work, not duplicated: cycle 422/423
// MacAgentWearablesCofSync / MacAgentWearablesFoundation
// (AgentWearablesUpdate parse, COF sync, msg 381/382/383),
// cycle 479 MacShapeSaveBakePolicy (SSA route, legacy
// AgentSetAppearance branch), cycle 487 shape editor.
// PR #148 residual mirrored here as a pure policy (base owns
// the live circuit/session verbs, U-67):
//  - AgentSetAppearance (Low 84) is zerocoded, reliable, and
//    carries WearableData (cacheId UUID + textureIndex u8,
//    capped 255) before the TextureEntry bin2 + visual params
//    (capped 255); non-finite / <=0.01 size falls back.
//  - estimateAvatarSize: IDX_HEIGHT wire index 25 (avatar_lad
//    param id 33; cycle 489 correction), byte/255 -> 1.10..2.40 m,
//    default (0.45, 0.60, 1.75) when the param is absent.
//  - EBakedTextureIndex 0..10 -> TextureEntry slot map.
//  - Client NEVER sends AgentWearablesUpdate (Low 382,
//    Trusted, simulator-only; kept for test mocks) — worn
//    wearables go out as AgentIsNowWearing (Low 383) only,
//    serial still increments, NULL assetId re-requests.
//  - AgentWearablesRequest (Low 381) sent once per login:
//    only when not synced AND the sent-latch flips; latch
//    resets on logout/disconnect.
//  - Legacy bake handshake: on AgentWearablesUpdate without
//    UpdateAvatarAppearance cap -> sync appearance; on
//    AgentCachedTextureResponse (Low 385) cache non-null,
//    non-unset bake UUIDs (NULL preserves known), complete a
//    waiter if present, else (own/null agent, circuit up)
//    send AgentSetAppearance. Foreign agentId is ignored
//    for caching and for the appearance send.
//  - Shared sendAgentSetAppearance decision: params fallback
//    explicit -> existing -> defaults; TextureEntry bytes are
//    preserved verbatim unless a new cached bake fills an
//    empty/unset slot; WearableData sorted by baked index.
//  - AvatarAppearance (Low 158) decode guards: VisualParam
//    truncated to remaining, AppearanceData 9 B/item,
//    AppearanceHover 12 B/item, AttachmentBlock 17 B/item
//    (UUID + point u8); absent trailing blocks are empty.
//  - AgentCachedTextureResponse entry guard 17 B (UUID+u8),
//    hostname str1 optional (missing/truncated -> "").
//  - Empty-wearables rebake: with no forced indices or no
//    upload cap (UploadBakedTexture / NewFileAgentInventory),
//    cancel bake job and send appearance directly instead of
//    overwriting simulator-cached bake slots.
//
// macOS parameters (translation, not an iOS copy): appearance
// sync status surfaces in the resizable Appearance window and
// the menu-bar status item; Cmd-R rebake is refused with the
// same empty-wearables rule; multi-window inspectors observe
// one shared latch so a second window cannot re-request
// wearables. No touch/safe-area assumptions.
//
// UNVERIFIED-ON-APPLE: no Xcode on this VM; swift_balance +
// python mirror only. Live circuit wiring is base/host work.

import Foundation

public enum MacAppearanceWirePolicy488 {
    // Message numbers (Low).
    public static let msgAgentSetAppearanceLow = 84
    public static let msgAvatarAppearanceLow = 158
    public static let msgAgentWearablesRequestLow = 381
    public static let msgAgentWearablesUpdateLow = 382
    public static let msgAgentIsNowWearingLow = 383
    public static let msgAgentCachedTextureLow = 384
    public static let msgAgentCachedTextureResponseLow = 385

    /// Wire byte index in the ID-sorted group="0" visual-param
    /// array (249 params); the avatar_lad param *id* is 33.
    /// Android f9413493 VisualParams.IDX_HEIGHT = 25 // id=33.
    public static let idxHeight = 25
    public static let heightParamId = 33
    public static let defaultAvatarSize: (x: Float, y: Float, z: Float) = (0.45, 0.6, 1.75)
    public static let nullUUID = "00000000-0000-0000-0000-000000000000"

    /// EBakedTextureIndex 0..10 -> TextureEntry face slot.
    public static let bakedIndexToSlotTable: [Int] = [
        8,   // 0 head
        9,   // 1 upper
        10,  // 2 lower
        11,  // 3 eyes
        19,  // 4 skirt
        20,  // 5 hair
        40,  // 6 left arm
        41,  // 7 left leg
        42,  // 8 aux1
        43,  // 9 aux2
        44,  // 10 aux3
    ]

    public static func bakedIndexToSlot(_ bakedIndex: Int) -> Int? {
        guard bakedIndexToSlotTable.indices.contains(bakedIndex) else { return nil }
        return bakedIndexToSlotTable[bakedIndex]
    }

    /// Height param byte -> bounding size; absent -> default.
    public static func estimateAvatarSize(visualParams: [UInt8]) -> (x: Float, y: Float, z: Float) {
        guard visualParams.indices.contains(idxHeight) else { return defaultAvatarSize }
        let normalized = Float(visualParams[idxHeight]) / 255.0
        return (defaultAvatarSize.x, defaultAvatarSize.y, 1.10 + normalized * 1.30)
    }

    /// Size actually written: finite and > 0.01 on every axis,
    /// else the default bounding size.
    public static func resolvedSize(_ candidate: (x: Float, y: Float, z: Float)?,
                                    visualParams: [UInt8]) -> (x: Float, y: Float, z: Float) {
        let size = candidate ?? estimateAvatarSize(visualParams: visualParams)
        let ok = [size.x, size.y, size.z].allSatisfy { $0.isFinite && $0 > 0.01 }
        return ok ? size : defaultAvatarSize
    }

    public struct OutgoingPlan: Equatable {
        public let msgLow: Int
        public let reliable: Bool
        public let zeroCoded: Bool
        public let wearableDataCount: Int
        public let visualParamCount: Int
    }

    /// AgentSetAppearance wire plan: zerocoded + reliable,
    /// WearableData and visual params each capped at 255.
    public static func agentSetAppearancePlan(wearableDataCount: Int,
                                              visualParamCount: Int) -> OutgoingPlan {
        OutgoingPlan(msgLow: msgAgentSetAppearanceLow, reliable: true, zeroCoded: true,
                     wearableDataCount: min(max(wearableDataCount, 0), 255),
                     visualParamCount: min(max(visualParamCount, 0), 255))
    }

    /// WearableData entries sorted by baked index (cacheId kept).
    public static func wearableDataSorted(_ entries: [(bakedIndex: Int, cacheId: String)])
        -> [(bakedIndex: Int, cacheId: String)] {
        Array(entries.sorted { $0.bakedIndex < $1.bakedIndex }.prefix(255))
    }

    // MARK: - Client must not send AgentWearablesUpdate

    public struct TransmitWornPlan: Equatable {
        public let sendsAgentIsNowWearing: Bool
        public let sendsAgentWearablesUpdate: Bool
        public let incrementsSerial: Bool
        public let reRequestsWearables: Bool
    }

    /// nil when wearables are not yet synced from the server
    /// or there is no circuit (Android early-returns).
    public static func transmitWornPlan(syncedFromServer: Bool, circuitUp: Bool,
                                        assetIds: [String]) -> TransmitWornPlan? {
        guard syncedFromServer, circuitUp else { return nil }
        return TransmitWornPlan(
            sendsAgentIsNowWearing: true,
            sendsAgentWearablesUpdate: false,
            incrementsSerial: true,
            reRequestsWearables: assetIds.contains(nullUUID))
    }

    // MARK: - Once-per-login AgentWearablesRequest latch

    public struct WearablesRequestLatch: Equatable {
        public var syncedFromServer = false
        public var requestSent = false
        public init() {}
        /// True exactly once: first call while unsynced flips
        /// the latch; later calls (enterSimulator, movement
        /// complete, teleport) are suppressed.
        public mutating func shouldSendRequest() -> Bool {
            guard !syncedFromServer, !requestSent else { return false }
            requestSent = true
            return true
        }
        public mutating func resetForLogout() {
            syncedFromServer = false
            requestSent = false
        }
    }

    // MARK: - Legacy bake handshake

    /// After AgentWearablesUpdate: sync appearance only when
    /// the grid has no UpdateAvatarAppearance (SSA) cap.
    public static func syncAfterWearablesUpdate(hasUpdateAvatarAppearanceCap: Bool,
                                                circuitUp: Bool) -> Bool {
        !hasUpdateAvatarAppearanceCap && circuitUp
    }

    public struct CachedTextureEntry: Equatable {
        public let textureIndex: Int
        public let textureId: String
        public init(textureIndex: Int, textureId: String) {
            self.textureIndex = textureIndex
            self.textureId = textureId
        }
    }

    public struct CachedTextureResponsePlan: Equatable {
        public let cacheUpdates: [Int: String]
        public let completesWaiter: Bool
        public let sendsAgentSetAppearance: Bool
    }

    /// NULL / unset bake UUIDs never overwrite a known texture.
    /// `isUnset` is the host's AvatarTextureSlots check.
    public static func cachedTextureResponsePlan(
        responseAgentId: String, selfAgentId: String, entries: [CachedTextureEntry],
        hasWaiter: Bool, circuitUp: Bool, isUnset: (String) -> Bool
    ) -> CachedTextureResponsePlan {
        let ours = responseAgentId == selfAgentId || responseAgentId == nullUUID
        var updates: [Int: String] = [:]
        if ours {
            for entry in entries where entry.textureId != nullUUID && !isUnset(entry.textureId) {
                updates[entry.textureIndex] = entry.textureId
            }
        }
        return CachedTextureResponsePlan(
            cacheUpdates: updates,
            completesWaiter: hasWaiter,
            sendsAgentSetAppearance: !hasWaiter && ours && circuitUp)
    }

    // MARK: - Shared sendAgentSetAppearance decision

    public enum TextureEntrySource: Equatable {
        case preserveExistingBytes
        case rebuildWithCachedBakes
    }

    /// Rebuild only when a cached bake fills a slot that is
    /// absent or unset in the existing entry; otherwise the
    /// simulator-cached TextureEntry bytes ride verbatim.
    public static func textureEntrySource(
        hasExistingBytes: Bool, cachedBakes: [Int: String],
        explicitSlots: [Int: String], isUnset: (String) -> Bool
    ) -> TextureEntrySource {
        let hasNew = cachedBakes.contains { bakedIndex, texId in
            guard let slot = bakedIndexToSlot(bakedIndex) else { return false }
            guard texId != nullUUID, !isUnset(texId) else { return false }
            guard let existing = explicitSlots[slot] else { return true }
            return isUnset(existing)
        }
        return (!hasNew && hasExistingBytes) ? .preserveExistingBytes : .rebuildWithCachedBakes
    }

    /// Explicit params -> existing params -> defaults.
    public static func paramsSource(explicitCount: Int, existingCount: Int) -> String {
        if explicitCount > 0 { return "explicit" }
        if existingCount > 0 { return "existing" }
        return "default"
    }

    // MARK: - AvatarAppearance decode guards (bytes remaining)

    /// Items actually decodable from a counted block.
    public static func decodableCount(declared: Int, remainingBytes: Int,
                                      itemBytes: Int) -> Int {
        guard declared > 0, itemBytes > 0, remainingBytes >= itemBytes else { return 0 }
        return min(declared, remainingBytes / itemBytes)
    }

    public static let appearanceDataItemBytes = 9
    public static let appearanceHoverItemBytes = 12
    public static let attachmentItemBytes = 17
    public static let cachedTextureEntryBytes = 17

    /// VisualParam block: count byte may itself be absent;
    /// params truncate to the bytes actually remaining.
    public static func visualParamCount(declared: Int?, remainingBytes: Int) -> Int {
        guard let declared else { return 0 }
        return min(max(declared, 0), max(remainingBytes, 0))
    }

    // MARK: - Empty-wearables rebake shortcut

    public enum RebakePlan: Equatable {
        case sendAppearanceDirectly(cancelBakeJob: Bool)
        case runBakeJob
    }

    public static func rebakePlan(wornWearableCount: Int, forcedRebakeCount: Int,
                                  hasUploadBakedTextureCap: Bool,
                                  hasNewFileAgentInventoryCap: Bool) -> RebakePlan {
        let hasUploadCap = hasUploadBakedTextureCap || hasNewFileAgentInventoryCap
        if wornWearableCount == 0 && (forcedRebakeCount == 0 || !hasUploadCap) {
            return .sendAppearanceDirectly(cancelBakeJob: true)
        }
        return .runBakeJob
    }
}
