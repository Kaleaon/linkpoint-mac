// Mirror cycle 488 (macOS) test vectors for
// MacAppearanceWirePolicy488 (Android PR #148).
// UNVERIFIED-ON-APPLE: no Xcode here; vectors run when the
// host test target next builds on a Mac.

import Foundation

public enum MacAppearanceWirePolicy488TestVectors {
    public static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) { if !ok { failures.append(name) } }
        typealias P = MacAppearanceWirePolicy488

        check("msgNumbers", P.msgAgentSetAppearanceLow == 84
            && P.msgAvatarAppearanceLow == 158
            && P.msgAgentWearablesRequestLow == 381
            && P.msgAgentWearablesUpdateLow == 382
            && P.msgAgentIsNowWearingLow == 383
            && P.msgAgentCachedTextureLow == 384
            && P.msgAgentCachedTextureResponseLow == 385)
        // Cycle 489 canonical pin: EBakedTextureIndex 0...10 ->
        // ETextureIndex [8,9,10,11,19,20,40,41,42,43,44], and
        // MacAvatarTextureSlots must agree slot for slot.
        check("bakedSlots", P.bakedIndexToSlotTable == [8, 9, 10, 11, 19, 20, 40, 41, 42, 43, 44]
            && P.bakedIndexToSlotTable == [MacAvatarTextureSlots.headBaked,
                MacAvatarTextureSlots.upperBaked, MacAvatarTextureSlots.lowerBaked,
                MacAvatarTextureSlots.eyesBaked, MacAvatarTextureSlots.skirtBaked,
                MacAvatarTextureSlots.hairBaked, MacAvatarTextureSlots.leftArmBaked,
                MacAvatarTextureSlots.leftLegBaked, MacAvatarTextureSlots.aux1Baked,
                MacAvatarTextureSlots.aux2Baked, MacAvatarTextureSlots.aux3Baked]
            && P.bakedIndexToSlot(0) == 8 && P.bakedIndexToSlot(4) == 19
            && P.bakedIndexToSlot(10) == 44
            && P.bakedIndexToSlot(11) == nil && P.bakedIndexToSlot(-1) == nil)
        check("idxHeight", P.idxHeight == 25 && P.heightParamId == 33)
        check("sizeDefault", P.estimateAvatarSize(visualParams: []).z == 1.75)
        var params = [UInt8](repeating: 0, count: 34)
        params[25] = 0
        params[33] = 255 // param id, not wire index: must not drive size
        check("sizeMin", abs(P.estimateAvatarSize(visualParams: params).z - 1.10) < 0.001)
        params[25] = 255
        check("sizeMax", abs(P.estimateAvatarSize(visualParams: params).z - 2.40) < 0.001)
        check("sizeResolvedFallback",
              P.resolvedSize((0, 0.6, 1.75), visualParams: []).z == 1.75
              && P.resolvedSize((Float.nan, 0.6, 1.75), visualParams: []).x == 0.45)
        let plan = P.agentSetAppearancePlan(wearableDataCount: 300, visualParamCount: 249)
        check("wirePlan", plan.zeroCoded && plan.reliable
            && plan.wearableDataCount == 255 && plan.visualParamCount == 249)
        check("wearableDataSorted",
              P.wearableDataSorted([(2, "c"), (0, "a")]).map { $0.bakedIndex } == [0, 2])
        check("transmitWorn", P.transmitWornPlan(syncedFromServer: false, circuitUp: true,
                                                 assetIds: []) == nil
            && P.transmitWornPlan(syncedFromServer: true, circuitUp: true,
                                  assetIds: [P.nullUUID])?.reRequestsWearables == true
            && P.transmitWornPlan(syncedFromServer: true, circuitUp: true,
                                  assetIds: ["x"])?.sendsAgentWearablesUpdate == false)
        var latch = P.WearablesRequestLatch()
        check("latchOnce", latch.shouldSendRequest() && !latch.shouldSendRequest())
        latch.resetForLogout()
        check("latchReset", latch.shouldSendRequest())
        latch.syncedFromServer = true
        latch.requestSent = false
        check("latchSynced", !latch.shouldSendRequest())
        check("syncAfterUpdate", P.syncAfterWearablesUpdate(
                hasUpdateAvatarAppearanceCap: false, circuitUp: true)
            && !P.syncAfterWearablesUpdate(hasUpdateAvatarAppearanceCap: true, circuitUp: true))
        let resp = P.cachedTextureResponsePlan(
            responseAgentId: P.nullUUID, selfAgentId: "me",
            entries: [P.CachedTextureEntry(textureIndex: 0, textureId: "bake"),
                      P.CachedTextureEntry(textureIndex: 1, textureId: P.nullUUID),
                      P.CachedTextureEntry(textureIndex: 2, textureId: "unset")],
            hasWaiter: false, circuitUp: true, isUnset: { $0 == "unset" })
        check("cachedResponse", resp.cacheUpdates == [0: "bake"]
            && resp.sendsAgentSetAppearance && !resp.completesWaiter)
        let foreign = P.cachedTextureResponsePlan(
            responseAgentId: "other", selfAgentId: "me",
            entries: [P.CachedTextureEntry(textureIndex: 0, textureId: "bake")],
            hasWaiter: false, circuitUp: true, isUnset: { _ in false })
        check("cachedForeign", foreign.cacheUpdates.isEmpty && !foreign.sendsAgentSetAppearance)
        check("tePreserve", P.textureEntrySource(
                hasExistingBytes: true, cachedBakes: [0: "bake"],
                explicitSlots: [8: "real"], isUnset: { $0 == "unset" }) == .preserveExistingBytes
            && P.textureEntrySource(hasExistingBytes: true, cachedBakes: [0: "bake"],
                                    explicitSlots: [:], isUnset: { _ in false }) == .rebuildWithCachedBakes
            && P.textureEntrySource(hasExistingBytes: false, cachedBakes: [:],
                                    explicitSlots: [:], isUnset: { _ in false }) == .rebuildWithCachedBakes)
        check("paramsSource", P.paramsSource(explicitCount: 1, existingCount: 1) == "explicit"
            && P.paramsSource(explicitCount: 0, existingCount: 1) == "existing"
            && P.paramsSource(explicitCount: 0, existingCount: 0) == "default")
        check("decodeGuards", P.decodableCount(declared: 3, remainingBytes: 20, itemBytes: 9) == 2
            && P.decodableCount(declared: 2, remainingBytes: 11, itemBytes: 12) == 0
            && P.decodableCount(declared: 4, remainingBytes: 68, itemBytes: 17) == 4
            && P.visualParamCount(declared: nil, remainingBytes: 10) == 0
            && P.visualParamCount(declared: 249, remainingBytes: 10) == 10)
        check("rebake", P.rebakePlan(wornWearableCount: 0, forcedRebakeCount: 0,
                                     hasUploadBakedTextureCap: true,
                                     hasNewFileAgentInventoryCap: false)
                == .sendAppearanceDirectly(cancelBakeJob: true)
            && P.rebakePlan(wornWearableCount: 0, forcedRebakeCount: 1,
                            hasUploadBakedTextureCap: true,
                            hasNewFileAgentInventoryCap: false) == .runBakeJob
            && P.rebakePlan(wornWearableCount: 2, forcedRebakeCount: 0,
                            hasUploadBakedTextureCap: false,
                            hasNewFileAgentInventoryCap: false) == .runBakeJob)
        return failures
    }
}
