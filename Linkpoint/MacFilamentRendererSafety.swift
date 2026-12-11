import Foundation

// MARK: - Mirror cycle 441 (macOS): Filament renderer crash safety
// Android PR70 merge 3e699e623f843035ee60ad4f77f5d713dfa8388f
// (Materials / WorldRenderer / HudRenderer /
// FilamentRendererSafetyTest, 4 files +555/-88).
//
// Translation, not copy: no live Filament Metal world view
// exists in the mac shell yet, so this is the exact PR70
// policy as a pure Swift contract the Metal renderer wires
// into when it lands — honestly dormant until then. It does
// NOT re-mirror the cycle-427 e258-B delta (refused-destroy
// retry / camera-inside-alpha / VRAM budget in
// MacRendererSafety427); PR70 is the earlier, distinct
// batch-retirement + texture-rebind + cascade-clamp layer
// underneath it. macOS parameters: one session-level
// renderer shared by all windows, so the active-handle scan
// must union every window's drawn set plus HUD and beacon
// before reclaiming; no menu-bar/Settings surface; mouse +
// keyboard input untouched. Apple proof pending (no Xcode).

enum MacFilamentRendererSafety441 {

    // MARK: Safe native handles (Materials.kt)

    /// Native pointer for a material instance, or 0 when the
    /// wrapper is absent or already destroyed. Filament's
    /// getMaterialInstanceAt allocates a fresh wrapper around
    /// the same native handle per call, so active-set
    /// membership compares handles (Int64), never identity.
    static func safeMaterialNativeObject(
        present: Bool, handle: Int64, destroyed: Bool
    ) -> Int64 {
        if !present || destroyed { return 0 }
        return handle
    }

    /// Native pointer for a texture, or 0 when absent/destroyed.
    static func safeTextureNativeObject(
        present: Bool, handle: Int64, destroyed: Bool
    ) -> Int64 {
        if !present || destroyed { return 0 }
        return handle
    }

    /// A texture handle is usable only when present and its
    /// safe native object is non-zero; dead textures resolve
    /// to nil everywhere Android applies
    /// `takeIf { safeTextureNativeObject(it) != 0L }`
    /// (face / lit / lit-masked / lit-skinned slots and
    /// reproject). Cache keys embed this safe handle, so a
    /// dead texture keys as 0, never a stale address (ABA).
    static func validTextureHandle(_ handle: Int64?) -> Int64? {
        guard let handle, handle != 0 else { return nil }
        return handle
    }

    /// Per-slot resolution for the four PBR texture slots
    /// (base / normal / MR / emissive): dead slots become
    /// nil, bind the white placeholder, and clear their
    /// use-flag; live slots keep handle and flag 1.
    struct TextureSlotResolution: Equatable {
        var validHandles: [Int64?]
        var useFlags: [Float]
        var cacheKeyHandles: [Int64]
    }

    static func resolveTextureSlots(
        _ handles: [Int64?]
    ) -> TextureSlotResolution {
        let valid = handles.map(validTextureHandle)
        return TextureSlotResolution(
            validHandles: valid,
            useFlags: valid.map { $0 != nil ? 1 : 0 },
            cacheKeyHandles: valid.map { $0 ?? 0 })
    }

    /// reproject() is active only with both a projector and
    /// a still-valid texture; otherwise both clear.
    static func reprojectActive(
        hasProjector: Bool, textureHandle: Int64?
    ) -> Bool {
        hasProjector && validTextureHandle(textureHandle) != nil
    }

    /// destroy-all guard: only instances whose safe handle
    /// is non-zero reach destroyMaterialInstance.
    static func destroyableHandles(_ handles: [Int64]) -> [Int64] {
        handles.filter { $0 != 0 }
    }

    // MARK: Active-handle collection (World/HudRenderer)

    /// One renderable's primitive material handles. The
    /// caller MUST size `primitiveHandles` by the renderable
    /// manager's primitive count, never by face count —
    /// PR70's core fix (issues #53/#48): a retired instance
    /// bound at a primitive index beyond the face list was
    /// destroyed while still bound.
    struct RenderablePrimitives: Equatable {
        var instanceExists: Bool
        var primitiveHandles: [Int64]
    }

    /// Union of live native handles across world drawn set,
    /// HUD prims, and the beacon renderable, plus the beacon
    /// material itself when it is not the custom filamat.
    /// Zero handles and missing instances contribute nothing.
    /// macOS: `world` is the union over all open windows.
    static func collectActiveNativeObjects(
        world: [RenderablePrimitives],
        hud: [RenderablePrimitives],
        hudDestroyed: Bool,
        beacon: RenderablePrimitives?,
        beaconMaterialHandle: Int64?,
        beaconUsesCustomFilamat: Bool
    ) -> Set<Int64> {
        var active: Set<Int64> = []
        func absorb(_ renderables: [RenderablePrimitives]) {
            for r in renderables where r.instanceExists {
                for h in r.primitiveHandles where h != 0 {
                    active.insert(h)
                }
            }
        }
        absorb(world)
        if !hudDestroyed { absorb(hud) }
        if let beacon { absorb([beacon]) }
        if !beaconUsesCustomFilamat,
           let h = beaconMaterialHandle, h != 0 {
            active.insert(h)
        }
        return active
    }

    // MARK: Material retirement (MaterialRetirementLogic)

    /// PR70 batch reclamation: retired items whose handle is
    /// 0 are purged from tracking without double-destroy;
    /// unbound items are removed and batch-destroyed; items
    /// still bound to any live primitive stay retired.
    /// onBatchDestroy fires when anything was purged or
    /// destroyed (with an empty batch for stale-only), so
    /// the caller can drop texture-binding tracking for the
    /// whole purged set before destroying. Returns the
    /// number actually destroyed. Distinct from cycle 427's
    /// refused-destroy retry, which layers on top.
    @discardableResult
    static func reclaimUnused<T>(
        retired: inout [T],
        activeNativeObjects: Set<Int64>,
        nativeObjectOf: (T) -> Int64,
        onRemoveRetired: (T) -> Void = { _ in },
        onBatchDestroy: ([T]) -> Void
    ) -> Int {
        if retired.isEmpty { return 0 }
        var toDestroy: [T] = []
        var staleDestroyed: [T] = []
        var kept: [T] = []
        for item in retired {
            let handle = nativeObjectOf(item)
            if handle == 0 {
                onRemoveRetired(item)
                staleDestroyed.append(item)
            } else if !activeNativeObjects.contains(handle) {
                onRemoveRetired(item)
                toDestroy.append(item)
            } else {
                kept.append(item)
            }
        }
        retired = kept
        if !toDestroy.isEmpty || !staleDestroyed.isEmpty {
            onBatchDestroy(toDestroy)
        }
        return toDestroy.count
    }

    // MARK: Texture rebind (TextureRebindLogic)

    /// Rebind every live slot bound to a dying texture
    /// before destroyTexture, so no live or retired instance
    /// retains a destroyed handle at commit. Dead instances
    /// are skipped untouched. Order per slot: rebind, track
    /// replacement (only when one exists), retire stale
    /// cache key. Returns the rebound count.
    @discardableResult
    static func rebindSlots<Slot>(
        slots: [Slot]?,
        hasReplacement: Bool,
        instanceHandleOf: (Slot) -> Int64,
        rebindSlot: (Slot) -> Void,
        trackReplacement: (Slot) -> Void,
        retireSlot: (Slot) -> Void
    ) -> Int {
        guard let slots, !slots.isEmpty else { return 0 }
        var rebound = 0
        for slot in slots {
            if instanceHandleOf(slot) == 0 { continue }
            rebindSlot(slot)
            if hasReplacement { trackReplacement(slot) }
            retireSlot(slot)
            rebound += 1
        }
        return rebound
    }

    /// onBeforeDestroyTexture decision plan: an invalid
    /// (destroyed) replacement is treated as no replacement
    /// — slots rebind to white, use-flags clear, nothing is
    /// tracked; a valid replacement is tracked unless it is
    /// the white / white-cubemap placeholder. Projector:
    /// only live lit instances rebind uProjMap, uUseProjector
    /// clears with no valid replacement, the current
    /// projector texture becomes the valid replacement, and
    /// lastAppliedProjector clears when it becomes nil.
    struct BeforeDestroyTexturePlan: Equatable {
        var validReplacement: Int64?
        var bindsWhitePlaceholder: Bool
        var clearUseFlags: Bool
        var trackReplacement: Bool
        var clearUseProjector: Bool
        var clearLastAppliedProjector: Bool
    }

    static func beforeDestroyTexturePlan(
        replacementHandle: Int64?,
        whiteHandle: Int64,
        whiteCubemapHandle: Int64
    ) -> BeforeDestroyTexturePlan {
        let valid = validTextureHandle(replacementHandle)
        return BeforeDestroyTexturePlan(
            validReplacement: valid,
            bindsWhitePlaceholder: valid == nil,
            clearUseFlags: valid == nil,
            trackReplacement: valid != nil
                && valid != whiteHandle
                && valid != whiteCubemapHandle,
            clearUseProjector: valid == nil,
            clearLastAppliedProjector: valid == nil)
    }

    // MARK: Resident re-resolution (WorldRenderer)

    /// After all four PBR slots are fetched, re-resolve each
    /// resident texture so an intra-frame preview-mip
    /// promotion on a shared UUID cannot leave a destroyed
    /// handle. Exact Android semantics per slot: no id keeps
    /// the fetched texture; an id whose resident peek hits
    /// wins; a peek miss falls back to the fetched texture.
    static func reResolveResident(
        fetched: Int64?, hasId: Bool, residentPeek: Int64?
    ) -> Int64? {
        if !hasId { return fetched }
        return residentPeek ?? fetched
    }

    static func reResolveResidentSlots(
        fetched: [Int64?], hasIds: [Bool], residentPeeks: [Int64?]
    ) -> [Int64?] {
        zip(fetched.indices, fetched).map { i, f in
            reResolveResident(
                fetched: f,
                hasId: i < hasIds.count ? hasIds[i] : false,
                residentPeek: i < residentPeeks.count
                    ? residentPeeks[i] : nil)
        }
    }

    // MARK: Shadow cascades (syncSunShadows, issue #49)

    /// Filament's setCascadeSplitPositions always reads
    /// indices 0...2, so the split array is always length 3.
    static let filamentCascadeSplitArrayLength = 3

    static func clampedCascades(_ cascades: Int) -> Int {
        min(max(cascades, 1), 4)
    }

    /// Exact FilamentRenderPolicy.selectCascadeSplitPositions
    /// (referenced by PR70's test): defaults 0.08/0.25/0.55
    /// for missing/non-finite, strictly increasing clamps,
    /// 2- and 3-cascade trailing pads.
    static func selectCascadeSplitPositions(
        fullFourCascadeSplits: [Float], cascades: Int
    ) -> [Float] {
        func raw(_ i: Int, _ fallback: Float) -> Float {
            guard i < fullFourCascadeSplits.count,
                  fullFourCascadeSplits[i].isFinite
            else { return fallback }
            return fullFourCascadeSplits[i]
        }
        func clamp(_ v: Float, _ lo: Float, _ hi: Float) -> Float {
            min(max(v, lo), hi)
        }
        let s0 = clamp(raw(0, 0.08), 0.01, 0.90)
        let s1 = clamp(raw(1, 0.25), s0 + 0.01, 0.94)
        let s2 = clamp(raw(2, 0.55), s1 + 0.01, 0.97)
        switch clampedCascades(cascades) {
        case 2:
            let pad1 = clamp(s2, s1 + 0.01, 0.98)
            let pad2 = clamp((pad1 + 1) * 0.5, pad1 + 0.005, 0.995)
            return [s1, pad1, pad2]
        case 3:
            let pad2 = clamp((s2 + 1) * 0.5, s2 + 0.005, 0.995)
            return [s0, s2, pad2]
        default:
            return [s0, s1, s2]
        }
    }

    /// syncSunShadows plan: cascades clamped 1...4 first,
    /// map size clamped 512...max, split positions set only
    /// when clamped cascades > 1 (from the clamped count),
    /// stable always true.
    struct SunShadowSyncPlan: Equatable {
        var mapSize: Int
        var shadowCascades: Int
        var cascadeSplitPositions: [Float]?
        var stable: Bool
    }

    static func sunShadowSyncPlan(
        cascades: Int, mapSize: Int, maxMapSize: Int,
        splitFractions: [Float]
    ) -> SunShadowSyncPlan {
        let clamped = clampedCascades(cascades)
        return SunShadowSyncPlan(
            mapSize: min(max(mapSize, 512), maxMapSize),
            shadowCascades: clamped,
            cascadeSplitPositions: clamped > 1
                ? selectCascadeSplitPositions(
                    fullFourCascadeSplits: splitFractions,
                    cascades: clamped)
                : nil,
            stable: true)
    }
}
