import Foundation

// Mirror cycle 487 pinned vectors: shape editor + categorized
// visual params (Android PR #192). Pure Foundation; verified on
// this VM by the python mirror in docs/MIRROR-CYCLE-487.md
// (no Xcode — UNVERIFIED-ON-APPLE).

enum MacShapeEditorPolicy487TestVectors {
    static func pinnedVectors487() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias P = MacShapeEditorPolicy487

        func spec(_ id: Int, _ idx: Int, _ cat: String = "Body",
                   min vMin: Double = 0, max vMax: Double = 1,
                   def: Double = 0.5) -> MacShapeSliderSpec487 {
            MacShapeSliderSpec487(id: id, paramIndex: idx, label: "S\(id)",
                                  category: cat, defaultNormalized: def,
                                  valueMin: vMin, valueMax: vMax)
        }

        // Categories: 9 pinned, alias order exact; unknown -> nil
        // key (Android fell back to Body — not copied).
        out["categories"] = P.categories.count == 9
            && P.categories.first == "Body"
            && P.categories.last == "Chin"
            && P.categoryLabelKey("Torso")
                == "appearance.shape.category.torso"
            && P.categoryLabelKey("Arms") == nil
            && P.categoryLabelKey("Extremities") == nil
            && P.idxEggHead == 102 && P.eggHeadParamId == 646

        // wearableParamId defaults to id; explicit wins.
        out["wearableParamIdDefault"] = spec(646, 102).wearableParamId == 646
            && MacShapeSliderSpec487(
                id: 1, paramIndex: 0, label: "x", category: "Body",
                defaultNormalized: 0, wearableParamId: 999)
                .wearableParamId == 999

        // Category filter is exact-match.
        let table = [spec(1, 0), spec(2, 1, "Head"), spec(3, 2)]
        out["slidersForCategory"] =
            P.slidersForCategory("Body", in: table).map(\.id) == [1, 3]
            && P.slidersForCategory("body", in: table).isEmpty

        // Table invariants: floor, dupes, range, category.
        out["tableIssues"] = P.sliderTableIssues(table)
                .contains("countBelowFloor")
            && P.sliderTableIssues([spec(1, 0), spec(1, 0)])
                .contains("duplicateId")
            && P.sliderTableIssues([spec(1, 249)])
                .contains("paramIndexOutOfRange:1")
            && P.sliderTableIssues([spec(1, 0, min: 1, max: 1)])
                .contains("emptyRange:1")
            && P.sliderTableIssues([spec(1, 0, "Arms")])
                .contains("unknownCategory:1")

        // Float conversion: clamp, negative range, degenerate.
        let neg = spec(9, 9, min: -2, max: 2)
        out["floatConversion"] =
            P.normalizedToWearableFloat(neg, normalized: 0.75) == 1.0
            && P.normalizedToWearableFloat(neg, normalized: 2) == 2.0
            && P.normalizedToWearableFloat(neg, normalized: -1) == -2.0
            && P.wearableFloatToNormalized(neg, value: 1.0) == 0.75
            && P.wearableFloatToNormalized(neg, value: 99) == 1.0
            && P.wearableFloatToNormalized(spec(1, 0, min: 1, max: 1),
                                           value: 1) == 0.5
            && P.wearableFloatToNormalized(neg, value: .nan) == 0.5

        // Dirty: editable bytes only, OOB = -1 both sides.
        out["dirty"] = P.hasUnsavedChanges(
                current: [10, 20], savedBaseline: [10, 21],
                sliders: [spec(2, 1)])
            && !P.hasUnsavedChanges(
                current: [10, 20], savedBaseline: [99, 20],
                sliders: [spec(2, 1)])
            && P.hasUnsavedChanges(
                current: [10], savedBaseline: [10, 20],
                sliders: [spec(2, 1)])
            && !P.hasUnsavedChanges(
                current: [10], savedBaseline: [10],
                sliders: [spec(2, 1)])

        // Save / highlight truth tables (exact Android logic).
        out["saveHighlight"] = P.canSaveInPlace(
                hasUnsavedChanges: true, canModifyWornShape: true,
                saving: false)
            && !P.canSaveInPlace(hasUnsavedChanges: true,
                                 canModifyWornShape: true, saving: true)
            && !P.canSaveInPlace(hasUnsavedChanges: false,
                                 canModifyWornShape: true, saving: false)
            && P.shouldHighlightSaveAs(canModifyWornShape: false,
                                       hasUnsavedChanges: true)
            && P.shouldHighlightSaveAs(canModifyWornShape: true,
                                       hasUnsavedChanges: false)
            && !P.shouldHighlightSaveAs(canModifyWornShape: true,
                                        hasUnsavedChanges: true)

        // Names: default 56+" Copy", sanitize 63/blank-nil.
        out["names"] = P.defaultSaveAsName(nil) == "Custom Shape"
            && P.defaultSaveAsName("  ") == "Custom Shape"
            && P.defaultSaveAsName(" Hero ") == "Hero Copy"
            && P.defaultSaveAsName(String(repeating: "a", count: 60))
                == String(repeating: "a", count: 56) + " Copy"
            && P.sanitizeSaveAsName("  x ") == "x"
            && P.sanitizeSaveAsName("   ") == nil
            && P.sanitizeSaveAsName(String(repeating: "b", count: 70))
                == String(repeating: "b", count: 63)

        // Tab prompt + pending leave resolution.
        out["tabPrompt"] = P.shouldPromptOnTabSwitch(
                currentTab: 1, targetTab: 2, bodyShapeTabIndex: 1,
                hasUnsavedChanges: true)
            && !P.shouldPromptOnTabSwitch(
                currentTab: 1, targetTab: 1, bodyShapeTabIndex: 1,
                hasUnsavedChanges: true)
            && !P.shouldPromptOnTabSwitch(
                currentTab: 0, targetTab: 2, bodyShapeTabIndex: 1,
                hasUnsavedChanges: true)
            && P.resolvePendingLeave(.switchTab(targetTab: 2),
                                     saveSucceeded: true)
                == .switchTab(targetTab: 2)
            && P.resolvePendingLeave(.switchTab(targetTab: 2),
                                     saveSucceeded: false) == nil
            && P.resolvePendingLeave(.resetNeutral,
                                     saveSucceeded: false) == .resetNeutral
            && P.resolvePendingLeave(nil, saveSucceeded: true) == nil

        // Gate order: RLVa triple first, worn, modify; save-as
        // folder. Exact reason strings.
        let mod: Int64 = 0x4000
        out["gateOrder"] = P.saveGateVerdict(
                saveAs: false, rlvaCanModifyOutfit: true,
                rlvaCanAddShape: false, rlvaCanRemoveShape: true,
                hasWornShapeItem: false, ownerMask: 0, baseMask: 0,
                hasBodyPartsFolder: false)
            == .blockedByRlva(reason: P.rlvaBlockedReason)
            && P.saveGateVerdict(
                saveAs: false, rlvaCanModifyOutfit: true,
                rlvaCanAddShape: true, rlvaCanRemoveShape: true,
                hasWornShapeItem: false, ownerMask: mod, baseMask: mod,
                hasBodyPartsFolder: true)
            == .error(reason: P.noWornShapeReason)
            && P.saveGateVerdict(
                saveAs: false, rlvaCanModifyOutfit: true,
                rlvaCanAddShape: true, rlvaCanRemoveShape: true,
                hasWornShapeItem: true, ownerMask: mod, baseMask: 0,
                hasBodyPartsFolder: true)
            == .notModifiable(reason: P.notModifiableReason)
            && P.saveGateVerdict(
                saveAs: false, rlvaCanModifyOutfit: true,
                rlvaCanAddShape: true, rlvaCanRemoveShape: true,
                hasWornShapeItem: true, ownerMask: mod, baseMask: mod,
                hasBodyPartsFolder: false) == nil
            && P.saveGateVerdict(
                saveAs: true, rlvaCanModifyOutfit: true,
                rlvaCanAddShape: true, rlvaCanRemoveShape: true,
                hasWornShapeItem: false, ownerMask: 0, baseMask: 0,
                hasBodyPartsFolder: false)
            == .error(reason: P.noBodyPartsFolderReason)
            && P.canModifyWornShape(ownerMask: mod, baseMask: mod)
            && !P.canModifyWornShape(ownerMask: mod, baseMask: 0)

        // Save-as normalization + step order.
        let nd = P.saveAsNameAndDescription(
            name: "  ", description: String(repeating: "d", count: 200))
        out["saveAsPlan"] = nd.name == "Custom Shape"
            && nd.description.count == 127
            && P.saveAsSteps == ["createBodypart", "upload", "equip",
                                 "cofReplace", "appearanceSync"]
            && P.bodyPartsFolderTypeDefault == 13

        // Upload routes + cache key + ViewerAsset URL.
        out["uploadRoutes"] = P.uploadRoute(capPresent: true,
                                            connected: false)
                == .updateAgentInventoryCap
            && P.uploadRoute(capPresent: false, connected: true)
                == .udpFallback(request: 333, complete: 334,
                                updateItem: 266)
            && P.uploadRoute(capPresent: false, connected: false)
                == .notConnected
            && P.wearableCacheKey(assetId: "abc") == "wearable_abc"
            && P.viewerAssetShapeURL(cap: "https://x/va", assetId: "a1")
                == "https://x/va?bodypart_id=a1"
            && P.viewerAssetShapeURL(cap: "https://x/va?z=1", assetId: "a1")
                == "https://x/va?z=1&bodypart_id=a1"
            && P.viewerAssetShapeURL(cap: "  ", assetId: "a1") == nil

        // Navigation registry renumbering.
        out["subViews"] = P.outfitsSubViews.count == 4
            && P.outfitsSubViews[2].id == "appearance"
            && P.outfitsSubViews[2].code == "03"
            && P.outfitsSubViews[3].id == "studio"
            && P.outfitsSubViews[3].code == "04"

        return out
    }
}
