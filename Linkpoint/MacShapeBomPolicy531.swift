import Foundation

// MARK: - Unified shape editor + reactive PBR BoM (cycle 531)
//
// Android PR #379 "Unify shape editor state, wearable load
// safety, and reactive PBR BoM layers" (merge 531c9dc7,
// head 6a5890a4, base 5486102b, 15 files +1069/-298), read
// exactly via PAT gh.py (GH_LIMIT=1000000, STATUS 200).
//
// Semantics (diff, not PR body):
// - WearableLoadState per slot: Loading / Loaded(wearable) /
//   LoadFailed(reason). Failed grid fetch no longer falls
//   back to LLWearable.createDefault; banner + Retry,
//   in-place Save disabled, dirty draft retained.
// - Shared editor state: per-slot saved/draft wearables,
//   dirtySlots, syncPending, isMale, hasAnyDirty. Clean
//   editors rehydrate on appearanceRevision; dirty editors
//   are never overwritten. Dirty clears only on
//   AppearanceSyncState.Succeeded for an in-flight sync;
//   Uploading/Baking show progress, Failed keeps edits.
// - Slider derivation keyed by (slot, category, query,
//   isMale): sex filter ("male"->male only, "female"->
//   female only, else both), query searches label/category
//   across the slot, Shape filters by category, other slots
//   show all. Fixes stale list switching back to Shape.
// - VisualParams: PARAM_ID_HOVER 11001, IDX_HOVER 248,
//   IDX_MALE 31 (id 80, weight >= 0.5 male), hoverHeightZ
//   byte 127/128 -> 0 else -2 + byte/255*4 clamped +-2;
//   preview hover recomputed only for Hover edit or reset,
//   unrelated edits preserve previous hover vector.
// - Reactive revisions: SceneStore.structuralRevision and
//   CapabilityAssetCache/MaterialFetcher.completionRevision
//   bump on attachment/override/material completion, never
//   on pure motion; BoM card recomposes from both.
// - BoM hidden classic slots resolve glTF PBR BASE_COLOR
//   (override texture wins over materialId peek) plus
//   hasPbrOverrides; worn chips carry itemId and take-off
//   is per item, so stacked tattoos/alphas remove singly.
// - Stray slice: SharedTextureCacheCoordinator clockNs
//   injection into upload budget — already mirrored macOS
//   cycle 524 (MacTextureUploadBudget524); credited, not
//   duplicated here.
//
// Prior mac credit, untouched: MacShapeEditorPolicy487
// (categorized sliders/editor), MacShapeSaveBakePolicy479,
// MacAppearanceWirePolicy488, MacWearableCodecPolicy530
// (v22 codec + bounds), MacTextureUploadBudget524. No
// load-state machine, sex/hover derivation, revision
// contract, or BoM resolver existed — that is the gap.
// Base untouched (U-67; slider table/session verbs base).
//
// macOS translation, never an Android/iOS copy: one shared
// editor state drives the Appearance window, a detached
// Shape inspector, and menu-bar items across windows;
// sidebar slot/category list with counts, search field
// (Cmd-F), slider + numeric stepper pairs, Cmd-S in-place
// save, Cmd-Shift-S save-as, Cmd-R retry in the load-error
// banner, document-edited dot per window, VoiceOver
// polite status for the banner. Mouse + keyboard,
// multi-window; no bottom sheet, touch targets, or
// safe-area copy. Policy only; no SwiftUI wiring faked.
//
// Defects in the origin, recorded not copied:
// 1. onWearableSaved sets baseline = all current params,
//    so another slot's unsaved edits enter the revert
//    baseline. Here saving a slot never moves baseline
//    while other slots stay dirty.
// 2. onWearableDiscarded replaces all params from one
//    slot's saved wearable, losing other dirty slots'
//    edits. Here discard is refused while other slots
//    are dirty (host restores per-slot snapshots).
// 3. onWearableLoaded clobbers a dirty slot's draft.
//    Here a dirty slot keeps its draft; only saved and
//    load state update.
// 4. PR body claims Save As Copy stays enabled on load
//    failure, but the button also requires an active
//    wearable (absent after a clean failure, non-Shape).
//    Here canSaveAsCopy makes the real gate explicit.
// 5. structuralVersion++ is non-atomic beside the flow
//    update, and completionRevision assigns after
//    increment, so concurrent bumps can desync/regress.
//    Here one counter value is returned per bump and
//    revisions only move forward (max-assign).
// 6. hoverHeightZ is discontinuous at the neutral bytes
//    (126 -> -0.024, 127/128 -> 0, 129 -> +0.024). Kept
//    exactly — wire compatibility — and pinned.

/// One editable slider (Android ShapeSliderSpec subset).
struct MacShapeSlider531: Equatable {
    let id: Int
    let paramIndex: Int
    let label: String
    let category: String
    let sex: String?
    init(id: Int, paramIndex: Int, label: String,
         category: String, sex: String? = nil) {
        self.id = id
        self.paramIndex = paramIndex
        self.label = label
        self.category = category
        self.sex = sex
    }
}

/// Per-slot wearable load lifecycle (Android
/// WearableLoadState). Wearable identity is an opaque
/// token; the v22 codec is MacWearableCodecPolicy530.
enum MacWearableLoadState531: Equatable {
    case loading
    case loaded(wearable: String)
    case loadFailed(reason: String?)
}

/// Grid sync progress (Android AppearanceSyncState).
enum MacAppearanceSync531: Equatable {
    case idle, uploading, baking, succeeded
    case failed(message: String)
}

struct MacShapeEditorState531: Equatable {
    var hydrated = false
    var dirty = false
    var baselineParams: [UInt8]?
    var params: [UInt8]
    var lastAppearanceRevision: Int64 = -1
    var loadStates: [String: MacWearableLoadState531] = [:]
    var savedWearables: [String: String] = [:]
    var draftWearables: [String: String] = [:]
    var dirtySlots: Set<String> = []
    var syncPending = false

    init(params: [UInt8]) { self.params = params }

    var isMale: Bool {
        MacShapeBomPolicy531.isMaleAvatar(params: params)
    }
    var hasAnyDirty: Bool { dirty || !dirtySlots.isEmpty }
    var canRevert: Bool {
        hydrated && baselineParams != nil
            && params != baselineParams
    }
    func loadState(for slot: String)
        -> MacWearableLoadState531? { loadStates[slot] }
    func activeWearable(for slot: String) -> String? {
        draftWearables[slot] ?? savedWearables[slot]
    }
    func isSlotDirty(_ slot: String) -> Bool {
        dirtySlots.contains(slot)
    }

    /// Clean editors follow incoming appearance; dirty
    /// editors keep edits (Android onAppearanceUpdate).
    mutating func onAppearanceUpdate(
        params incoming: [UInt8]?, revision: Int64
    ) {
        guard let incoming, !incoming.isEmpty else { return }
        if !hydrated {
            hydrated = true
            baselineParams = incoming
            params = incoming
            lastAppearanceRevision = revision
        } else if !hasAnyDirty,
                  revision != lastAppearanceRevision {
            baselineParams = incoming
            params = incoming
            lastAppearanceRevision = revision
        }
    }

    mutating func onSyncStarted() { syncPending = true }

    /// Dirty clears only on Succeeded for an in-flight
    /// sync; Failed keeps edits (Android exact).
    mutating func onSyncStateChanged(
        _ state: MacAppearanceSync531
    ) {
        switch state {
        case .succeeded where syncPending:
            baselineParams = params
            dirty = false
            syncPending = false
        case .failed where syncPending:
            syncPending = false
        default:
            break
        }
    }

    mutating func onWearableLoading(slot: String) {
        loadStates[slot] = .loading
    }

    /// Defect 3 fix: a dirty slot's draft survives a load.
    mutating func onWearableLoaded(
        slot: String, wearable: String,
        syncedParams: [UInt8]
    ) {
        hydrated = true
        baselineParams = syncedParams
        if !hasAnyDirty { params = syncedParams }
        loadStates[slot] = .loaded(wearable: wearable)
        savedWearables[slot] = wearable
        if !isSlotDirty(slot) {
            draftWearables[slot] = wearable
        }
    }

    /// Failure never fabricates a default wearable; a
    /// dirty draft is retained, a clean draft is dropped.
    mutating func onWearableLoadFailed(
        slot: String, reason: String? = nil
    ) {
        loadStates[slot] = .loadFailed(reason: reason)
        savedWearables[slot] = nil
        if !isSlotDirty(slot) { draftWearables[slot] = nil }
    }

    mutating func onWearableEdited(
        slot: String, wearable: String?,
        params nextParams: [UInt8]
    ) {
        params = nextParams
        dirty = true
        dirtySlots.insert(slot)
        if let wearable { draftWearables[slot] = wearable }
    }

    /// Defect 1 fix: baseline moves only when no other
    /// slot remains dirty.
    mutating func onWearableSaved(
        slot: String, wearable: String?
    ) {
        dirtySlots.remove(slot)
        dirty = !dirtySlots.isEmpty
        if dirtySlots.isEmpty { baselineParams = params }
        if let wearable {
            loadStates[slot] = .loaded(wearable: wearable)
            savedWearables[slot] = wearable
            draftWearables[slot] = wearable
        }
    }

    /// Defect 2 fix: refuse discard while other slots
    /// are dirty. Returns false when refused.
    @discardableResult
    mutating func onWearableDiscarded(
        slot: String, restoredParams: [UInt8]
    ) -> Bool {
        guard dirtySlots.subtracting([slot]).isEmpty
        else { return false }
        params = restoredParams
        dirtySlots.remove(slot)
        dirty = false
        if let saved = savedWearables[slot] {
            draftWearables[slot] = saved
        } else {
            draftWearables[slot] = nil
        }
        return true
    }
}

enum MacShapeBomPolicy531 {
    static let idxMale = 31          // param id 80
    static let idxHover = 248        // param id 11001
    static let paramIdHover = 11001
    static let shapeSlot = "shape"

    // MARK: Sex + hover (VisualParams #379)

    static func matchesSex(_ sex: String?,
                           isMale: Bool) -> Bool {
        switch sex {
        case "male": return isMale
        case "female": return !isMale
        default: return true
        }
    }

    /// Male weight >= 0.5; missing param reads female,
    /// matching Android's null maleParam -> 0.
    static func isMaleAvatar(maleWeight: Double) -> Bool {
        maleWeight >= 0.5
    }

    static func isMaleAvatar(params: [UInt8]) -> Bool {
        guard idxMale < params.count else { return false }
        return isMaleAvatar(
            maleWeight: Double(params[idxMale]) / 255.0)
    }

    static func filterSlidersForSex(
        _ sliders: [MacShapeSlider531], isMale: Bool
    ) -> [MacShapeSlider531] {
        sliders.filter { matchesSex($0.sex, isMale: isMale) }
    }

    /// Exact Android mapping incl. neutral-byte step.
    static func hoverHeightZ(params: [UInt8]) -> Double {
        guard idxHover < params.count else { return 0 }
        let raw = Int(params[idxHover])
        if raw == 127 || raw == 128 { return 0 }
        let z = -2.0 + Double(raw) / 255.0 * 4.0
        return min(2.0, max(-2.0, z))
    }

    /// Hover edit or reset (nil) recomputes Z; any other
    /// slider preserves the previous hover vector.
    static func resolvePreviewHoverZ(
        edited: MacShapeSlider531?, params: [UInt8],
        previousZ: Double
    ) -> Double {
        if let edited, edited.paramIndex != idxHover,
           edited.id != paramIdHover {
            return previousZ
        }
        return hoverHeightZ(params: params)
    }

    // MARK: Slider derivation (BodyShapeEditorLogic)

    static func visibleSliders(
        slot: String, slotSliders: [MacShapeSlider531],
        selectedCategory: String, query: String,
        isMale: Bool
    ) -> [MacShapeSlider531] {
        let filtered = filterSlidersForSex(
            slotSliders, isMale: isMale)
        let trimmed = query.trimmingCharacters(
            in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return filtered.filter {
                $0.label.range(of: trimmed,
                               options: .caseInsensitive)
                    != nil
                    || $0.category.range(
                        of: trimmed,
                        options: .caseInsensitive) != nil
            }
        }
        if slot == shapeSlot {
            return filtered.filter {
                $0.category == selectedCategory
            }
        }
        return filtered
    }

    /// Grouped form; empty Shape category -> no groups,
    /// query groups by category, other slots group all.
    static func visibleGroupedSliders(
        slot: String, slotSliders: [MacShapeSlider531],
        selectedCategory: String, query: String,
        isMale: Bool
    ) -> [(category: String,
           sliders: [MacShapeSlider531])] {
        let visible = visibleSliders(
            slot: slot, slotSliders: slotSliders,
            selectedCategory: selectedCategory,
            query: query, isMale: isMale)
        var order: [String] = []
        var groups: [String: [MacShapeSlider531]] = [:]
        for slider in visible {
            if groups[slider.category] == nil {
                order.append(slider.category)
            }
            groups[slider.category, default: []].append(slider)
        }
        return order.map { (category: $0, sliders: groups[$0] ?? []) }
    }

    static func sexFilterCaptionKey(isMale: Bool) -> String {
        isMale ? "appearance.showingMaleSliders"
            : "appearance.showingFemaleSliders"
    }

    // MARK: Save gates

    /// In-place Save: Loaded only — a load failure can
    /// never overwrite the worn asset (Android exact).
    static func canSaveWearableInPlace(
        loadState: MacWearableLoadState531?,
        isSlotDirty: Bool, canModify: Bool,
        hasRequiredCap: Bool, saving: Bool,
        syncActive: Bool
    ) -> Bool {
        guard case .loaded? = loadState else { return false }
        return isSlotDirty && canModify && hasRequiredCap
            && !saving && !syncActive
    }

    /// Defect 4: the real Save-As gate, explicit.
    static func canSaveAsCopy(
        slot: String, activeWearable: String?,
        loading: Bool, saving: Bool, syncActive: Bool
    ) -> Bool {
        !saving && !syncActive && !loading
            && (slot == shapeSlot || activeWearable != nil)
    }

    // MARK: Reactive revisions

    /// Monotonic revision; bump returns the one value
    /// observers see. Pure motion never bumps (host
    /// calls bump only on structural/material change).
    struct Revision531: Equatable {
        private(set) var value: Int64 = 0
        @discardableResult
        mutating func bump() -> Int64 {
            value += 1
            return value
        }
        /// Defect 5 fix: a late/out-of-order completion
        /// can never move the revision backwards.
        mutating func observe(_ candidate: Int64) {
            value = max(value, candidate)
        }
    }

    /// BoM card recomposes when either revision moves.
    static func bomNeedsRecompute(
        structural: Int64, material: Int64,
        lastStructural: Int64, lastMaterial: Int64
    ) -> Bool {
        structural != lastStructural
            || material != lastMaterial
    }

    // MARK: BoM hidden slots + per-item take-off

    /// One attachment face's BoM inputs. Override
    /// BASE_COLOR wins over the materialId peek.
    struct BomFace531: Equatable {
        var overrideBaseColor: String?
        var materialBaseColor: String?
        var hasPbrOverride: Bool
        var classicSlot: Int?
        init(overrideBaseColor: String? = nil,
             materialBaseColor: String? = nil,
             hasPbrOverride: Bool = false,
             classicSlot: Int? = nil) {
            self.overrideBaseColor = overrideBaseColor
            self.materialBaseColor = materialBaseColor
            self.hasPbrOverride = hasPbrOverride
            self.classicSlot = classicSlot
        }
        var resolvedBaseColor: String? {
            overrideBaseColor ?? materialBaseColor
        }
    }

    /// Hidden classic slots: a face hides its classic
    /// slot when a PBR base color resolves or any PBR
    /// override is present (host supplies slot mapping
    /// from the base resolver; policy pins precedence).
    static func hiddenClassicSlots(
        faces: [BomFace531]
    ) -> Set<Int> {
        var hidden: Set<Int> = []
        for face in faces {
            guard let slot = face.classicSlot else { continue }
            if face.resolvedBaseColor != nil
                || face.hasPbrOverride {
                hidden.insert(slot)
            }
        }
        return hidden
    }

    struct WornChip531: Equatable {
        let itemId: String
        let slot: String
        let name: String
    }

    /// Dedupe by itemId, first wins (Android seenIds);
    /// stacked layers keep distinct itemIds.
    static func dedupeChips(
        _ chips: [WornChip531]
    ) -> [WornChip531] {
        var seen: Set<String> = []
        return chips.filter { seen.insert($0.itemId).inserted }
    }

    /// Take-off targets exactly one item, never a slot.
    static func takeOffTarget(
        chip: WornChip531
    ) -> String { chip.itemId }
}
