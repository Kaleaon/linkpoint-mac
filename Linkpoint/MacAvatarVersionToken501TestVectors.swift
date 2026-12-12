import Foundation

// Mirror cycle 501 pinned vectors: PR #292 avatar
// BoM/ARC/VisualParams monotonic version tokens
// (newest Android delta was CI-only; fall-through).
// Pure Foundation; UNVERIFIED-ON-APPLE.

enum MacAvatarVersionToken501TestVectors {
    static func pinnedVectors501() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias M = MacAvatarVersionToken501

        // Sentinels.
        out["unversioned"] = M.unversioned == -1
        out["noReadyFilter"] = M.noReadyFilterVersion == -2
        out["noPbr"] = M.noPbrVersion == -3
        out["neverCached"] = M.neverCached == Int64.min

        // Completion counter.
        var counter = M.CompletionCounter()
        out["counterStarts0"] = counter.version == 0
        counter.assetCompleted(success: true)
        out["counterSuccessBumps"] = counter.version == 1
        counter.assetCompleted(success: false)
        out["counterFailureNoBump"] = counter.version == 1
        counter.evicted(removedEntry: true)
        out["counterEvictBumps"] = counter.version == 2
        counter.evicted(removedEntry: false)
        out["counterNoopEvictNoBump"] = counter.version == 2
        counter.bulkEvicted(removedAny: true)
        out["counterBulkOnce"] = counter.version == 3
        counter.bulkEvicted(removedAny: false)
        out["counterBulkEmptyNoBump"] = counter.version == 3
        counter.cleared(hadEntries: true)
        out["counterClearBumps"] = counter.version == 4
        counter.cleared(hadEntries: false)
        out["counterEmptyClearNoBump"] = counter.version == 4

        // Base-colour resolution (BASE_COLOR = slot 0).
        let base = UUID()
        let over = UUID()
        out["overrideWins"] = M.resolveBaseColorTexture(
            baseBaseColor: base, overrideSlots: [over]) == over
        out["nilSlotFallsToBase"] = M.resolveBaseColorTexture(
            baseBaseColor: base, overrideSlots: [nil]) == base
        out["emptySlotsFallToBase"] = M.resolveBaseColorTexture(
            baseBaseColor: base, overrideSlots: []) == base
        out["noOverrideBase"] = M.resolveBaseColorTexture(
            baseBaseColor: base, overrideSlots: nil) == base
        out["bothNil"] = M.resolveBaseColorTexture(
            baseBaseColor: nil, overrideSlots: nil) == nil
        out["overrideOnly"] = M.resolveBaseColorTexture(
            baseBaseColor: nil, overrideSlots: [over]) == over

        // PBR scan gating.
        out["scanNoResolver"] = !M.needsPbrScan(
            hasBaseColorResolver: false, hasPbrResolver: false,
            materialIdCount: 3, hasPbrOverrides: true)
        out["scanMaterialIds"] = M.needsPbrScan(
            hasBaseColorResolver: true, hasPbrResolver: false,
            materialIdCount: 1, hasPbrOverrides: false)
        out["scanOverridesTrue"] = M.needsPbrScan(
            hasBaseColorResolver: false, hasPbrResolver: true,
            materialIdCount: 0, hasPbrOverrides: true)
        out["scanSkipped"] = !M.needsPbrScan(
            hasBaseColorResolver: true, hasPbrResolver: true,
            materialIdCount: 0, hasPbrOverrides: false)
        out["scanAbsentPredicateDefaultsScan"] = M.needsPbrScan(
            hasBaseColorResolver: true, hasPbrResolver: false,
            materialIdCount: 0, hasPbrOverrides: nil)

        // Effective face texture preference.
        let face = UUID()
        out["faceResolverWins"] = M.effectiveFaceTexture(
            faceTextureId: face, baseColorResolverResult: over,
            hasBaseColorResolver: true) == over
        out["faceResolverNilFallsBack"] = M.effectiveFaceTexture(
            faceTextureId: face, baseColorResolverResult: nil,
            hasBaseColorResolver: true) == face
        out["faceNoResolver"] = M.effectiveFaceTexture(
            faceTextureId: face, baseColorResolverResult: over,
            hasBaseColorResolver: false) == face

        // Complexity-settings counter: change-only bumps.
        var settings = M.ComplexitySettings(
            maxAvatarComplexity: 80_000, overridesToken: 7)
        settings.setMaxAvatarComplexity(80_000)
        out["settingsSameNoBump"] = settings.version == 0
        settings.setMaxAvatarComplexity(50_000)
        out["settingsChangeBumps"] = settings.version == 1
        settings.setOverridesToken(7)
        out["overridesSameNoBump"] = settings.version == 1
        settings.setOverridesToken(8)
        out["overridesChangeBumps"] = settings.version == 2

        // Dirty verdicts.
        let me = UUID()
        let fresh = M.AvatarCacheTokens()
        let first = M.dirtyVerdict(
            cached: fresh, structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, hasReadyFilter: false, hasPbr: false)
        out["firstBomDirty"] = first.bomDirty
        out["firstArcDirty"] = first.arcDirty
        out["firstEffectiveReady"] =
            first.effectiveReadyVersion == M.noReadyFilterVersion
        out["firstEffectiveMaterial"] =
            first.effectiveMaterialVersion == M.noPbrVersion

        let recorded = M.recordedTokens(
            visualParams: Data([1, 2, 3]), structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, verdict: first)
        let steady = M.dirtyVerdict(
            cached: recorded, structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, hasReadyFilter: false, hasPbr: false)
        out["steadyClean"] = !steady.bomDirty && !steady.arcDirty

        let structural = M.dirtyVerdict(
            cached: recorded, structuralVersion: 6,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, hasReadyFilter: false, hasPbr: false)
        out["structuralBothDirty"] =
            structural.bomDirty && structural.arcDirty

        let settingsOnly = M.dirtyVerdict(
            cached: recorded, structuralVersion: 5,
            complexitySettingsVersion: 3, isSelf: true,
            fullId: me, hasReadyFilter: false, hasPbr: false)
        out["settingsArcOnly"] =
            !settingsOnly.bomDirty && settingsOnly.arcDirty

        let selfFlip = M.dirtyVerdict(
            cached: recorded, structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: false,
            fullId: me, hasReadyFilter: false, hasPbr: false)
        out["selfFlipArcOnly"] = !selfFlip.bomDirty && selfFlip.arcDirty

        let idFlip = M.dirtyVerdict(
            cached: recorded, structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: UUID(), hasReadyFilter: false, hasPbr: false)
        out["idFlipArcOnly"] = !idFlip.bomDirty && idFlip.arcDirty

        // Unversioned inputs in play are always dirty
        // (BoM side only), even when tokens match.
        let unversionedReady = M.dirtyVerdict(
            cached: recorded, structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, hasReadyFilter: true, hasPbr: false)
        out["unversionedReadyBomDirty"] =
            unversionedReady.bomDirty && !unversionedReady.arcDirty
        let unversionedMaterial = M.dirtyVerdict(
            cached: recorded, structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, hasReadyFilter: false, hasPbr: true)
        out["unversionedMaterialBomDirty"] =
            unversionedMaterial.bomDirty && !unversionedMaterial.arcDirty

        // Versioned ready/material: matching tokens clean,
        // moved tokens BoM-dirty.
        let versioned = M.dirtyVerdict(
            cached: fresh, structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, hasReadyFilter: true,
            readyAttachmentsVersion: 11, hasPbr: true,
            materialVersion: 13)
        let recordedV = M.recordedTokens(
            visualParams: Data(), structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, verdict: versioned)
        let steadyV = M.dirtyVerdict(
            cached: recordedV, structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, hasReadyFilter: true,
            readyAttachmentsVersion: 11, hasPbr: true,
            materialVersion: 13)
        out["versionedSteadyClean"] =
            !steadyV.bomDirty && !steadyV.arcDirty
        let readyMoved = M.dirtyVerdict(
            cached: recordedV, structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, hasReadyFilter: true,
            readyAttachmentsVersion: 12, hasPbr: true,
            materialVersion: 13)
        out["readyMovedBomOnly"] =
            readyMoved.bomDirty && !readyMoved.arcDirty
        let materialMoved = M.dirtyVerdict(
            cached: recordedV, structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, hasReadyFilter: true,
            readyAttachmentsVersion: 11, hasPbr: true,
            materialVersion: 14)
        out["materialMovedBomOnly"] =
            materialMoved.bomDirty && !materialMoved.arcDirty

        // Filter/resolver appearing or vanishing dirties
        // BoM via the sentinel fold.
        let filterGone = M.dirtyVerdict(
            cached: recordedV, structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, hasReadyFilter: false, hasPbr: true,
            materialVersion: 13)
        out["filterGoneBomDirty"] = filterGone.bomDirty
        let pbrGone = M.dirtyVerdict(
            cached: recordedV, structuralVersion: 5,
            complexitySettingsVersion: 2, isSelf: true,
            fullId: me, hasReadyFilter: true,
            readyAttachmentsVersion: 11, hasPbr: false)
        out["pbrGoneBomDirty"] = pbrGone.bomDirty

        return out
    }
}
