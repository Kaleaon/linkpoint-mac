import Foundation

// Mirror cycle 531 (macOS): Android PR #379 unified
// shape editor / wearable load safety / reactive PBR
// BoM, translated to MacShapeBomPolicy531. Vectors pin
// sex filter, hover mapping, slider derivation, load
// states, sync lifecycle, save gates, revisions, BoM
// precedence, per-item take-off, and defects not copied.
// UNVERIFIED-ON-APPLE (no Xcode).

enum MacShapeBomPolicy531TestVectors {

    static func pinnedVectors531() -> [String: Bool] {
        typealias P = MacShapeBomPolicy531
        var out: [String: Bool] = [:]

        let sliders = [
            MacShapeSlider531(id: 33, paramIndex: 0,
                              label: "Height",
                              category: "Body"),
            MacShapeSlider531(id: 105, paramIndex: 35,
                              label: "Breast Size",
                              category: "Torso",
                              sex: "female"),
            MacShapeSlider531(id: 678, paramIndex: 90,
                              label: "Pectorals",
                              category: "Torso", sex: "male"),
            MacShapeSlider531(id: 11001, paramIndex: 248,
                              label: "Hover",
                              category: "Body"),
        ]
        let femaleIds = P.filterSlidersForSex(
            sliders, isMale: false).map(\.id)
        let maleIds = P.filterSlidersForSex(
            sliders, isMale: true).map(\.id)
        out["sexFilter"] = femaleIds == [33, 105, 11001]
            && maleIds == [33, 678, 11001]
        out["unknownSexBoth"] =
            P.matchesSex("other", isMale: true)
            && P.matchesSex(nil, isMale: false)

        var params = [UInt8](repeating: 128, count: 249)
        out["femaleDefault"] = !P.isMaleAvatar(params: params)
        params[P.idxMale] = 255
        out["maleDetected"] = P.isMaleAvatar(params: params)
        out["maleWeightEdge"] = P.isMaleAvatar(maleWeight: 0.5)
            && !P.isMaleAvatar(maleWeight: 0.49)
        out["shortParamsFemale"] =
            !P.isMaleAvatar(params: [255])

        params[P.idxHover] = 128
        out["hoverNeutral"] = P.hoverHeightZ(params: params) == 0
        params[P.idxHover] = 255
        out["hoverMax"] = P.hoverHeightZ(params: params) == 2.0
        params[P.idxHover] = 0
        out["hoverMin"] = P.hoverHeightZ(params: params) == -2.0
        params[P.idxHover] = 126
        let below = P.hoverHeightZ(params: params)
        out["hoverNeutralStep"] = below < 0 && below > -0.03
        out["hoverMissing"] = P.hoverHeightZ(params: []) == 0

        params[P.idxHover] = 191
        let raised = P.hoverHeightZ(params: params)
        out["hoverRaised"] = raised > 0.5
        out["hoverPreservedUnrelated"] =
            P.resolvePreviewHoverZ(edited: sliders[0],
                                   params: params,
                                   previousZ: 0.35) == 0.35
        out["hoverRecomputedOnHover"] =
            P.resolvePreviewHoverZ(edited: sliders[3],
                                   params: params,
                                   previousZ: 0.35) == raised
        out["hoverRecomputedOnReset"] =
            P.resolvePreviewHoverZ(edited: nil,
                                   params: params,
                                   previousZ: 0.35) == raised

        out["visibleShapeCategory"] = P.visibleSliders(
            slot: "shape", slotSliders: sliders,
            selectedCategory: "Torso", query: "",
            isMale: false).map(\.id) == [105]
        out["visibleQuerySearchesSlot"] = P.visibleSliders(
            slot: "shape", slotSliders: sliders,
            selectedCategory: "Body", query: " breast ",
            isMale: false).map(\.id) == [105]
        out["visibleOtherSlotAll"] = P.visibleSliders(
            slot: "skin", slotSliders: sliders,
            selectedCategory: "Body", query: "",
            isMale: true).map(\.id) == [33, 678, 11001]
        out["visibleBackToShapeNotStale"] = P.visibleSliders(
            slot: "shape", slotSliders: sliders,
            selectedCategory: "Body", query: "",
            isMale: true).map(\.id) == [33, 11001]
        let grouped = P.visibleGroupedSliders(
            slot: "skin", slotSliders: sliders,
            selectedCategory: "Body", query: "",
            isMale: false)
        out["groupedOrder"] = grouped.map(\.category)
            == ["Body", "Torso"]
        out["groupedEmptyCategory"] = P.visibleGroupedSliders(
            slot: "shape", slotSliders: sliders,
            selectedCategory: "Chin", query: "",
            isMale: false).isEmpty
        out["sexCaption"] =
            P.sexFilterCaptionKey(isMale: true)
            != P.sexFilterCaptionKey(isMale: false)

        // Editor state lifecycle.
        var state = MacShapeEditorState531(
            params: [UInt8](repeating: 128, count: 249))
        state.onAppearanceUpdate(
            params: [UInt8](repeating: 100, count: 249),
            revision: 1)
        out["hydrate"] = state.hydrated
            && state.params.first == 100 && state.canRevert == false
        state.onWearableLoading(slot: "shape")
        out["loadingState"] =
            state.loadState(for: "shape") == .loading
        state.onWearableLoadFailed(slot: "shape",
                                   reason: "404")
        out["loadFailedNoDefault"] =
            state.activeWearable(for: "shape") == nil
        out["saveInPlaceBlockedOnFailure"] =
            !P.canSaveWearableInPlace(
                loadState: state.loadState(for: "shape"),
                isSlotDirty: true, canModify: true,
                hasRequiredCap: true, saving: false,
                syncActive: false)
        out["saveAsGateExplicit"] =
            !P.canSaveAsCopy(slot: "skin",
                             activeWearable: nil,
                             loading: false, saving: false,
                             syncActive: false)
            && P.canSaveAsCopy(slot: "shape",
                               activeWearable: nil,
                               loading: false, saving: false,
                               syncActive: false)

        state.onWearableLoaded(
            slot: "shape", wearable: "shape-v1",
            syncedParams: [UInt8](repeating: 100, count: 249))
        state.onWearableEdited(
            slot: "shape", wearable: "shape-draft",
            params: [UInt8](repeating: 110, count: 249))
        out["dirtyAfterEdit"] = state.hasAnyDirty
            && state.isSlotDirty("shape")
        state.onAppearanceUpdate(
            params: [UInt8](repeating: 90, count: 249),
            revision: 2)
        out["dirtyNotOverwritten"] = state.params.first == 110
        // Defect 3: reload keeps the dirty draft.
        state.onWearableLoaded(
            slot: "shape", wearable: "shape-v2",
            syncedParams: [UInt8](repeating: 100, count: 249))
        out["dirtyDraftSurvivesLoad"] =
            state.draftWearables["shape"] == "shape-draft"
            && state.savedWearables["shape"] == "shape-v2"

        // Sync clears dirty only on Succeeded in flight.
        state.onSyncStateChanged(.succeeded)
        out["succeededWithoutPendingNoop"] = state.dirty
        state.onSyncStarted()
        state.onSyncStateChanged(.uploading)
        out["uploadingKeepsDirty"] = state.dirty
            && state.syncPending
        state.onSyncStateChanged(.failed(message: "bake"))
        out["failedKeepsEdits"] = state.dirty
            && !state.syncPending
        state.onSyncStarted()
        state.onSyncStateChanged(.succeeded)
        out["succeededClearsDirty"] = !state.dirty
            && state.baselineParams?.first == 110

        // Defects 1+2: multi-slot save/discard safety.
        var multi = MacShapeEditorState531(
            params: [UInt8](repeating: 100, count: 249))
        multi.onAppearanceUpdate(
            params: [UInt8](repeating: 100, count: 249),
            revision: 1)
        multi.onWearableEdited(
            slot: "shape", wearable: "s1",
            params: [UInt8](repeating: 111, count: 249))
        multi.onWearableEdited(
            slot: "skin", wearable: "k1",
            params: [UInt8](repeating: 112, count: 249))
        multi.onWearableSaved(slot: "shape", wearable: "s1")
        out["saveKeepsBaselineWhileOtherDirty"] =
            multi.baselineParams?.first == 100 && multi.dirty
        out["discardRefusedWhileOtherDirty"] =
            !multi.onWearableDiscarded(
                slot: "skin",
                restoredParams: [UInt8](
                    repeating: 100, count: 249))
            && multi.params.first == 112

        out["canSaveInPlaceLoaded"] =
            P.canSaveWearableInPlace(
                loadState: .loaded(wearable: "w"),
                isSlotDirty: true, canModify: true,
                hasRequiredCap: true, saving: false,
                syncActive: false)
            && !P.canSaveWearableInPlace(
                loadState: .loaded(wearable: "w"),
                isSlotDirty: true, canModify: true,
                hasRequiredCap: true, saving: false,
                syncActive: true)
            && !P.canSaveWearableInPlace(
                loadState: nil, isSlotDirty: true,
                canModify: true, hasRequiredCap: true,
                saving: false, syncActive: false)

        // Revisions: monotonic, no regression, motion
        // alone (no bump call) never recomputes BoM.
        var rev = P.Revision531()
        out["revisionBumps"] = rev.bump() == 1
            && rev.bump() == 2
        rev.observe(1)
        out["revisionNoRegress"] = rev.value == 2
        out["bomRecompute"] =
            P.bomNeedsRecompute(structural: 2, material: 0,
                                lastStructural: 1,
                                lastMaterial: 0)
            && P.bomNeedsRecompute(structural: 2, material: 3,
                                   lastStructural: 2,
                                   lastMaterial: 2)
            && !P.bomNeedsRecompute(structural: 2, material: 3,
                                    lastStructural: 2,
                                    lastMaterial: 3)

        // BoM precedence + hidden slots.
        let faces = [
            P.BomFace531(overrideBaseColor: "ovr",
                         materialBaseColor: "mat",
                         classicSlot: 1),
            P.BomFace531(materialBaseColor: "mat",
                         classicSlot: 2),
            P.BomFace531(hasPbrOverride: true,
                         classicSlot: 3),
            P.BomFace531(classicSlot: 4),
            P.BomFace531(overrideBaseColor: "x"),
        ]
        out["overrideWins"] =
            faces[0].resolvedBaseColor == "ovr"
        out["hiddenClassicSlots"] =
            P.hiddenClassicSlots(faces: faces) == [1, 2, 3]

        // Stacked layers: distinct items, dedupe by id,
        // take-off targets one item only.
        let chips = [
            P.WornChip531(itemId: "tat-1", slot: "tattoo",
                          name: "Tattoo A"),
            P.WornChip531(itemId: "tat-2", slot: "tattoo",
                          name: "Tattoo B"),
            P.WornChip531(itemId: "tat-1", slot: "tattoo",
                          name: "Tattoo A dup"),
        ]
        let deduped = P.dedupeChips(chips)
        out["stackedChipsKept"] = deduped.count == 2
            && deduped[1].itemId == "tat-2"
        out["takeOffPerItem"] =
            P.takeOffTarget(chip: deduped[1]) == "tat-2"

        return out
    }
}
