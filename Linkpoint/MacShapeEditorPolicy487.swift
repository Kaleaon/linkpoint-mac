import Foundation

// MARK: - Shape editor + categorized visual params (mirror 487)
//
// Android PR #192 (merge 48c5234575c85df9d58439e7ae7fe68b035681f6,
// head d1c79096, base 16132805, 14 files +2301/-13): LLWearable
// v22 shape persistence, categorized visual params, Body Shape
// editor. Linux landed it cycle 486; this is the macOS leg.
//
// Credited prior macOS, not duplicated: cycle 479
// MacShapeSaveBakePolicy (PR #304 — v22 codec, SSA route decision,
// two-step UpdateAgentInventory, bake status), 456 RLVa engine,
// 422 COF sync, 420 wearable resolution, 461/473 inventory
// metadata + permission guards. This file is the #192 residual:
// categorized slider contract, editor decision logic, RLVa shape
// gating, UDP-fallback plan, ShapeSaveResult. Base untouched
// (U-67 in flight; slider table + session verbs are base-owned).
//
// macOS translation, never an Android/iOS copy: Appearance is a
// resizable window / inspector with a category sidebar (counts),
// slider + numeric stepper pairs, search field, Cmd-S save,
// Cmd-Shift-S save-as, menu-bar items sharing the one state,
// unsaved-changes sheet (Return = Save, Escape = Cancel),
// VoiceOver labels from the localization catalog, window
// document-edited dot. Mouse + keyboard, multi-window shared
// state; no bottom sheet, no touch targets, no safe-area copy.
//
// Defects in the origin, recorded not copied:
//  * PR body claims 70 sliders / 11 categories (incl. Arms,
//    Extremities); tests pin 9 categories and >=80 sliders
//    (comment: 83). Body is wrong; mac pins the test form.
//  * shouldHighlightSaveAs (!canModify || !dirty) vs the screen
//    highlighting on !canModifyShape only. Mac pins the logic
//    function and flags the screen divergence for the host.
//  * Unknown category label falls back to Body. Mac returns nil
//    (no key) so a bad category is visible, not mislabelled.
//  * Triple RLVa gate also blocks Save-As. Kept (exact
//    semantics) but named, so the host can explain it.
//  * Synthetic worn item when inventory lookup misses. Mac
//    verdict requires a real item; no fabricated parent.
//  * Missing new_asset -> old/random UUID fabricated on success.
//    Mac upload plan errors instead of inventing an asset id.
//  * FIFO upload-waiter matching + tx-id asset fallback. Mac
//    keys by transaction and errors on a null asset id.
//  * Fetch failure -> fresh default asset silently discards
//    unedited params/permissions. Mac requires explicit
//    confirmation (cf. cycle 479 fetchFailed).

/// One categorized shape slider (Android `ShapeSliderSpec` #192
/// additions: wearableParamId / valueMin / valueMax).
struct MacShapeSliderSpec487: Equatable {
    let id: Int
    let paramIndex: Int
    let label: String
    let category: String
    let defaultNormalized: Double
    let sex: String?
    /// avatar_lad.xml parameter ID persisted in LLWearable v22.
    /// Android default: `wearableParamId = id`.
    let wearableParamId: Int
    /// avatar_lad.xml float range; missing wire param -> 0/1.
    let valueMin: Double
    let valueMax: Double

    init(id: Int, paramIndex: Int, label: String, category: String,
         defaultNormalized: Double, sex: String? = nil,
         wearableParamId: Int? = nil,
         valueMin: Double = 0, valueMax: Double = 1) {
        self.id = id
        self.paramIndex = paramIndex
        self.label = label
        self.category = category
        self.defaultNormalized = defaultNormalized
        self.sex = sex
        self.wearableParamId = wearableParamId ?? id
        self.valueMin = valueMin
        self.valueMax = valueMax
    }
}

/// Pending navigation/reset paused by the unsaved-changes sheet
/// (Android `PendingShapeLeaveAction`).
enum MacPendingShapeLeaveAction487: Equatable {
    case switchTab(targetTab: Int)
    case resetNeutral
}

/// Outcome of save / save-as (Android `ShapeSaveResult`).
enum MacShapeSaveResult487: Equatable {
    case success(itemId: String, assetId: String, usedUdpFallback: Bool)
    case blockedByRlva(reason: String)
    case notModifiable(reason: String)
    case error(reason: String)
}

enum MacShapeEditorPolicy487 {
    // MARK: Categories + sliders

    /// Ordered categories (Android SHAPE_CATEGORIES; SLIDER_
    /// CATEGORIES is an alias). 9, per tests — not the PR body's 11.
    static let categories = ["Body", "Torso", "Legs", "Head",
                             "Eyes", "Ears", "Nose", "Mouth", "Chin"]
    /// Comment-pinned slider count; tests assert >= 80.
    static let editableSliderCountComment = 83
    static let editableSliderCountFloor = 80
    /// 249-byte visual-param payload (base VisualParams).
    static let standardParamCount = 249
    /// IDX_EGG_HEAD (id 646), added by #192.
    static let idxEggHead = 102
    static let eggHeadParamId = 646

    /// Exact-match category filter (Android slidersForCategory).
    static func slidersForCategory(
        _ category: String,
        in sliders: [MacShapeSliderSpec487]
    ) -> [MacShapeSliderSpec487] {
        sliders.filter { $0.category == category }
    }

    /// Table invariants the Android tests pin. Returns issues;
    /// empty = clean.
    static func sliderTableIssues(
        _ sliders: [MacShapeSliderSpec487]
    ) -> [String] {
        var issues: [String] = []
        if sliders.count < editableSliderCountFloor {
            issues.append("countBelowFloor")
        }
        if Set(sliders.map(\.id)).count != sliders.count {
            issues.append("duplicateId")
        }
        if Set(sliders.map(\.paramIndex)).count != sliders.count {
            issues.append("duplicateParamIndex")
        }
        for s in sliders {
            if !(0..<standardParamCount).contains(s.paramIndex) {
                issues.append("paramIndexOutOfRange:\(s.id)")
            }
            if !(s.valueMax > s.valueMin) {
                issues.append("emptyRange:\(s.id)")
            }
            if !categories.contains(s.category) {
                issues.append("unknownCategory:\(s.id)")
            }
        }
        return issues
    }

    /// Localization key for a category. Android falls back to
    /// Body for unknown (incl. its own Arms/Extremities arms);
    /// mac returns nil instead (defect not copied).
    static func categoryLabelKey(_ category: String) -> String? {
        guard categories.contains(category) else { return nil }
        return "appearance.shape.category.\(category.lowercased())"
    }

    // MARK: Float conversion

    /// Normalized 0...1 -> avatar_lad.xml float. Clamps [0,1];
    /// negative ranges preserved (valueMin may be < 0).
    static func normalizedToWearableFloat(
        _ spec: MacShapeSliderSpec487, normalized: Double
    ) -> Double {
        let clamped = normalized.isFinite
            ? min(1, max(0, normalized)) : spec.defaultNormalized
        return spec.valueMin + clamped * (spec.valueMax - spec.valueMin)
    }

    /// avatar_lad.xml float -> normalized. Span <= 0 or
    /// non-finite value returns defaultNormalized; else clamps.
    static func wearableFloatToNormalized(
        _ spec: MacShapeSliderSpec487, value: Double
    ) -> Double {
        let span = spec.valueMax - spec.valueMin
        if span <= 0 || !value.isFinite { return spec.defaultNormalized }
        return min(1, max(0, (value - spec.valueMin) / span))
    }

    // MARK: Editor decision logic (BodyShapeEditorLogic)

    /// Dirty = editable-slider bytes only; out-of-bounds reads
    /// count as -1 on either side.
    static func hasUnsavedChanges(
        current: [UInt8], savedBaseline: [UInt8],
        sliders: [MacShapeSliderSpec487]
    ) -> Bool {
        for spec in sliders {
            let idx = spec.paramIndex
            let cur = current.indices.contains(idx) ? Int(current[idx]) : -1
            let base = savedBaseline.indices.contains(idx)
                ? Int(savedBaseline[idx]) : -1
            if cur != base { return true }
        }
        return false
    }

    static func canSaveInPlace(hasUnsavedChanges: Bool,
                               canModifyWornShape: Bool,
                               saving: Bool) -> Bool {
        hasUnsavedChanges && canModifyWornShape && !saving
    }

    /// Exact Android logic; note the screen itself highlighted
    /// on !canModifyShape only (divergence flagged for host).
    static func shouldHighlightSaveAs(canModifyWornShape: Bool,
                                      hasUnsavedChanges: Bool) -> Bool {
        !canModifyWornShape || !hasUnsavedChanges
    }

    /// Trim; blank -> "Custom Shape"; else first 56 + " Copy".
    static func defaultSaveAsName(_ currentShapeName: String?) -> String {
        let clean = (currentShapeName ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return "Custom Shape" }
        return "\(String(clean.prefix(56))) Copy"
    }

    /// Trim, cap 63, blank -> nil.
    static func sanitizeSaveAsName(_ raw: String) -> String? {
        let clean = String(raw.trimmingCharacters(
            in: .whitespacesAndNewlines).prefix(63))
        return clean.isEmpty ? nil : clean
    }

    /// Prompt only when leaving the shape tab while dirty.
    static func shouldPromptOnTabSwitch(currentTab: Int, targetTab: Int,
                                        bodyShapeTabIndex: Int,
                                        hasUnsavedChanges: Bool) -> Bool {
        currentTab == bodyShapeTabIndex
            && targetTab != bodyShapeTabIndex && hasUnsavedChanges
    }

    /// Pending leave action: completes on save success; a
    /// pending tab switch cancels on failure. Reset-neutral is
    /// itself the discard path and survives either outcome.
    static func resolvePendingLeave(
        _ pending: MacPendingShapeLeaveAction487?,
        saveSucceeded: Bool
    ) -> MacPendingShapeLeaveAction487? {
        guard let pending else { return nil }
        if saveSucceeded { return pending }
        switch pending {
        case .switchTab: return nil
        case .resetNeutral: return pending
        }
    }

    // MARK: Gating (ViewerSession #192)

    static let permModify: Int64 = 0x0000_4000
    /// Body Parts folder typeDefault.
    static let bodyPartsFolderTypeDefault = 13

    static let rlvaBlockedReason = "Shape changes are restricted by RLVa"
    static let noWornShapeReason =
        "No worn shape found to update. Use Save As to create a new shape."
    static let notModifiableReason =
        "The currently worn shape is no-modify. Use Save As to create an editable copy."
    static let noBodyPartsFolderReason =
        "Body Parts inventory folder is not available yet."

    /// canModify = PERM_MODIFY in BOTH ownerMask and baseMask.
    static func canModifyWornShape(ownerMask: Int64,
                                   baseMask: Int64) -> Bool {
        (ownerMask & permModify) != 0 && (baseMask & permModify) != 0
    }

    /// Gate order, exact: RLVa triple gate first
    /// (canModifyOutfit && canAddOutfit("shape") &&
    /// canRemoveOutfit("shape")), then worn item, then modify
    /// bit. Returns nil when the save may proceed. Save-As runs
    /// the same RLVa gate (named, not hidden) but skips the
    /// worn/modify checks and instead needs the Body Parts
    /// folder.
    static func saveGateVerdict(
        saveAs: Bool,
        rlvaCanModifyOutfit: Bool,
        rlvaCanAddShape: Bool,
        rlvaCanRemoveShape: Bool,
        hasWornShapeItem: Bool,
        ownerMask: Int64, baseMask: Int64,
        hasBodyPartsFolder: Bool
    ) -> MacShapeSaveResult487? {
        if !rlvaCanModifyOutfit || !rlvaCanAddShape || !rlvaCanRemoveShape {
            return .blockedByRlva(reason: rlvaBlockedReason)
        }
        if saveAs {
            return hasBodyPartsFolder
                ? nil : .error(reason: noBodyPartsFolderReason)
        }
        if !hasWornShapeItem {
            return .error(reason: noWornShapeReason)
        }
        if !canModifyWornShape(ownerMask: ownerMask, baseMask: baseMask) {
            return .notModifiable(reason: notModifiableReason)
        }
        return nil
    }

    /// Save-As normalization: name trim/blank->"Custom Shape"/
    /// cap 63, description trim/cap 127.
    static func saveAsNameAndDescription(
        name: String, description: String
    ) -> (name: String, description: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = String(
            (trimmed.isEmpty ? "Custom Shape" : trimmed).prefix(63))
        let cleanDesc = String(description.trimmingCharacters(
            in: .whitespacesAndNewlines).prefix(127))
        return (cleanName, cleanDesc)
    }

    /// Save-As step order: create AT_BODYPART in Body Parts ->
    /// upload -> equip -> COF replace -> appearance sync.
    static let saveAsSteps = ["createBodypart", "upload", "equip",
                              "cofReplace", "appearanceSync"]

    // MARK: Upload routes

    /// Caps.WANTED gains UpdateAgentInventory (#192; cycle 479
    /// already carries it for SSA — same cap, one entry).
    static let updateAgentInventoryCap = "UpdateAgentInventory"
    /// Legacy UDP fallback message numbers.
    static let assetUploadRequestLow = 333
    static let assetUploadCompleteLow = 334
    static let updateInventoryItemLow = 266

    enum MacShapeUploadRoute487: Equatable {
        /// Two-step cap: item_id LLSD -> uploader -> payload.
        case updateAgentInventoryCap
        /// AssetUploadRequest 333 / Complete 334 /
        /// UpdateInventoryItem 266, keyed by transaction.
        case udpFallback(request: Int, complete: Int, updateItem: Int)
        case notConnected
    }

    static func uploadRoute(capPresent: Bool,
                            connected: Bool) -> MacShapeUploadRoute487 {
        if capPresent { return .updateAgentInventoryCap }
        if connected {
            return .udpFallback(request: assetUploadRequestLow,
                                complete: assetUploadCompleteLow,
                                updateItem: updateInventoryItemLow)
        }
        return .notConnected
    }

    /// Disk-cache key for a fetched/uploaded wearable asset.
    static func wearableCacheKey(assetId: String) -> String {
        "wearable_\(assetId)"
    }

    /// ViewerAsset fetch URL: bodypart_id query, separator
    /// chosen by whether the cap already carries a query.
    static func viewerAssetShapeURL(cap: String,
                                    assetId: String) -> String? {
        let trimmed = cap.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let sep = trimmed.contains("?") ? "&" : "?"
        return "\(trimmed)\(sep)bodypart_id=\(assetId)"
    }

    // MARK: Navigation registry (#192 ViewerHost delta)

    /// Outfits sub-views after #192: Appearance inserted at 03,
    /// Shape Studio renumbered 03 -> 04.
    static let outfitsSubViews: [(id: String, label: String,
                                  shortLabel: String, code: String)] = [
        ("outfits", "Outfits", "WORN", "01"),
        ("shape", "Body Shape", "SHP", "02"),
        ("appearance", "Appearance", "APP", "03"),
        ("studio", "Shape Studio", "STD", "04"),
    ]

    // MARK: macOS surface parameters

    /// Desktop bindings sharing the one editor state.
    static let macKeyBindings = ["save": "Cmd-S",
                                 "saveAs": "Cmd-Shift-S",
                                 "confirmSheet": "Return",
                                 "cancelSheet": "Escape",
                                 "search": "Cmd-F"]
    /// Status copy (Android strings_settings, mac wording where
    /// the surface differs: no "Tap").
    static let readonlyHint =
        "This worn shape is no-modify. Use Save As to save a new editable copy."
    static let unsavedTitle = "Unsaved Shape Changes"
    static let unsavedMessage =
        "You have unsaved body shape edits. Save them before continuing or discard your changes?"
}
