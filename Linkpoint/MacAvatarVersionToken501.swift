import Foundation

// Mirror cycle 501 (macOS) — newest Android delta
// 9173f6b6..bfc2a50d is CI/tooling only (PRs #311/#312/
// #313: workflow artifact names, OpenSim CI cache,
// shared read-only JUnit reporter; 12 files, all
// .github/tools/docs — no viewer semantics), so this
// leg falls through to burst PR #292 "Cache avatar BoM,
// ARC, and VisualParams with monotonic version tokens"
// (merge e8b0e834, core commit 8a922cda on 7639031e,
// 10 files +868/-78), read exactly via PAT gh_compare /
// gh_commit / gh_file (GH_LIMIT=1000000).
//
// Origin semantics mirrored here as pure macOS policy
// (mouse+keyboard desktop shell; the Filament/Metal
// renderer consumes these verdicts, it does not own
// them):
//  - CapabilityAssetCache.completionVersion: monotonic
//    counter, +1 after each asset completes
//    successfully, +1 when an evict actually removes an
//    entry, +1 once for a bulk evict that removed any,
//    +1 for clear() of a non-empty cache. Failures,
//    cancellations, no-op evicts and empty clears do
//    not bump. AssetFetcher.completionVersion forwards
//    the material cache's counter.
//  - resolveBaseColorTexture(base, override): override
//    BASE_COLOR slot wins, else base BASE_COLOR, else
//    nil — zero-allocation, matching
//    ResolvedPbr.resolve(...).textures[BASE_COLOR].
//  - hiddenClassicSlots PBR scan gating: baseColor
//    resolver preferred over the allocating pbr
//    resolver (nil result falls back to the face
//    TextureEntry id); the 8-face scan is skipped when
//    the attachment has no materialIds and
//    hasPbrOverrides reports false (absent predicate
//    defaults to scanning).
//  - SharedAvatarPoseCoordinator per-avatar cache
//    tokens: cached VisualParams bytes plus BoM/ARC
//    structural versions, complexity-settings version,
//    material version, ready-attachments version and
//    isSelf, all initialised to Int64.min (never
//    equal to a live token). Sentinels: UNVERSIONED
//    -1 (caller supplied no version — always dirty
//    when that input is in play), NO_READY_FILTER -2
//    (no ready-attachment filter), NO_PBR -3 (no PBR
//    resolver). bomDirty = structural changed OR
//    readyDirty OR materialDirty; arcDirty =
//    structural OR settings OR isSelf OR fullId
//    changed. Complexity-settings counter bumps only
//    when maxAvatarComplexity / avatarOverrides
//    actually change value.
// Credited, not duplicated: MacSceneIndex
// structuralVersion (the structural token source),
// MacBackgroundAssetCache / MacSceneDirtyScans
// consumers. Defects not copied: none identified in
// PR #292 core; note the origin's UNVERSIONED path
// recomputes every frame by design (recorded, kept).
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacAvatarVersionToken501 {
    static let unversioned: Int64 = -1
    static let noReadyFilterVersion: Int64 = -2
    static let noPbrVersion: Int64 = -3
    static let neverCached: Int64 = Int64.min

    // MARK: Completion counter (CapabilityAssetCache)

    struct CompletionCounter: Equatable {
        private(set) var version: Int64 = 0

        mutating func assetCompleted(success: Bool) {
            if success { version += 1 }
        }

        mutating func evicted(removedEntry: Bool) {
            if removedEntry { version += 1 }
        }

        mutating func bulkEvicted(removedAny: Bool) {
            if removedAny { version += 1 }
        }

        mutating func cleared(hadEntries: Bool) {
            if hadEntries { version += 1 }
        }
    }

    // MARK: Base-colour resolution (GltfMaterial)

    /// Override slot wins; a nil override slot falls
    /// through to the base material (origin getOrNull
    /// semantics — an out-of-range slot list is nil).
    static func resolveBaseColorTexture(
        baseBaseColor: UUID?,
        overrideSlots: [UUID?]?
    ) -> UUID? {
        if let slots = overrideSlots, let first = slots.first,
           let overrideId = first {
            return overrideId
        }
        return baseBaseColor
    }

    // MARK: Hidden-slot PBR scan gating

    static func needsPbrScan(
        hasBaseColorResolver: Bool,
        hasPbrResolver: Bool,
        materialIdCount: Int,
        hasPbrOverrides: Bool?
    ) -> Bool {
        let usePbr = hasBaseColorResolver || hasPbrResolver
        return usePbr
            && (materialIdCount > 0 || (hasPbrOverrides ?? true))
    }

    /// Effective face texture: base-colour resolver
    /// result when present, else the TextureEntry id.
    /// (The allocating pbr-resolver path is the host's;
    /// this pins the preference order.)
    static func effectiveFaceTexture(
        faceTextureId: UUID?,
        baseColorResolverResult: UUID?,
        hasBaseColorResolver: Bool
    ) -> UUID? {
        if hasBaseColorResolver {
            return baseColorResolverResult ?? faceTextureId
        }
        return faceTextureId
    }

    // MARK: Complexity-settings counter

    struct ComplexitySettings: Equatable {
        private(set) var version: Int64 = 0
        private(set) var maxAvatarComplexity: Int
        private(set) var overridesToken: Int64

        init(maxAvatarComplexity: Int, overridesToken: Int64) {
            self.maxAvatarComplexity = maxAvatarComplexity
            self.overridesToken = overridesToken
        }

        mutating func setMaxAvatarComplexity(_ value: Int) {
            if value != maxAvatarComplexity {
                maxAvatarComplexity = value
                version += 1
            }
        }

        mutating func setOverridesToken(_ value: Int64) {
            if value != overridesToken {
                overridesToken = value
                version += 1
            }
        }
    }

    // MARK: Per-avatar BoM/ARC cache tokens

    struct AvatarCacheTokens: Equatable {
        var visualParams: Data? = nil
        var bomStructuralVersion: Int64 = neverCached
        var arcStructuralVersion: Int64 = neverCached
        var complexitySettingsVersion: Int64 = neverCached
        var materialVersion: Int64 = neverCached
        var readyAttachmentsVersion: Int64 = neverCached
        var isSelf: Bool = false
        var fullId: UUID? = nil
    }

    struct DirtyVerdict: Equatable {
        var bomDirty: Bool
        var arcDirty: Bool
        var effectiveReadyVersion: Int64
        var effectiveMaterialVersion: Int64
    }

    static func dirtyVerdict(
        cached: AvatarCacheTokens,
        structuralVersion: Int64,
        complexitySettingsVersion: Int64,
        isSelf: Bool,
        fullId: UUID?,
        hasReadyFilter: Bool,
        readyAttachmentsVersion: Int64 = unversioned,
        hasPbr: Bool,
        materialVersion: Int64 = unversioned
    ) -> DirtyVerdict {
        let effectiveReady = hasReadyFilter
            ? readyAttachmentsVersion : noReadyFilterVersion
        let effectiveMaterial = hasPbr
            ? materialVersion : noPbrVersion
        let readyDirty = (hasReadyFilter && readyAttachmentsVersion < 0)
            || effectiveReady != cached.readyAttachmentsVersion
        let materialDirty = (hasPbr && materialVersion < 0)
            || effectiveMaterial != cached.materialVersion
        let bomDirty = structuralVersion != cached.bomStructuralVersion
            || readyDirty || materialDirty
        let arcDirty = structuralVersion != cached.arcStructuralVersion
            || complexitySettingsVersion
                != cached.complexitySettingsVersion
            || isSelf != cached.isSelf
            || fullId != cached.fullId
        return DirtyVerdict(
            bomDirty: bomDirty,
            arcDirty: arcDirty,
            effectiveReadyVersion: effectiveReady,
            effectiveMaterialVersion: effectiveMaterial)
    }

    /// Token set recorded after a recompute (origin
    /// stores effective, sentinel-folded versions).
    static func recordedTokens(
        visualParams: Data,
        structuralVersion: Int64,
        complexitySettingsVersion: Int64,
        isSelf: Bool,
        fullId: UUID?,
        verdict: DirtyVerdict
    ) -> AvatarCacheTokens {
        AvatarCacheTokens(
            visualParams: visualParams,
            bomStructuralVersion: structuralVersion,
            arcStructuralVersion: structuralVersion,
            complexitySettingsVersion: complexitySettingsVersion,
            materialVersion: verdict.effectiveMaterialVersion,
            readyAttachmentsVersion: verdict.effectiveReadyVersion,
            isSelf: isSelf,
            fullId: fullId)
    }
}
