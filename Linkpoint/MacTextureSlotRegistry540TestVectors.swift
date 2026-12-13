// Mirror cycle 540 pinned vectors —
// MacTextureSlotRegistry540. Android PR #329 registry /
// baking semantics pinned on macOS parameters (inspector
// sidebar, search, arrow keys, Avatar menu status).
// UNVERIFIED-ON-APPLE until the first Xcode run.

import Foundation

enum MacTextureSlotRegistry540Vectors {
    static func pinnedVectors540() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias R = MacTextureSlotRegistry540
        typealias P = MacBomBakePlanner540
        typealias UI = MacTextureSlotPresentation540

        // Registry completeness: 34 + 11 = 45, no gaps.
        check("counts", R.wearableSlots.count == 34
            && R.channels.count == 11
            && R.numIndices == 45
            && R.allTextureIndices == Set(0...44)
            && Set(R.wearableSlots.map(\.teIndex)).count == 34
            && Set(R.bakedIndexToSlot).count == 11)
        check("bakedMap", R.bakedIndexToSlot
            == [8, 9, 10, 11, 19, 20, 40, 41, 42, 43, 44]
            && R.bakedSlot(forBakedIndex: 0) == 8
            && R.bakedSlot(forBakedIndex: 10) == 44
            && R.bakedSlot(forBakedIndex: 11) == nil
            && R.bakedSlot(forBakedIndex: -1) == nil
            && R.channel(forBakeIndex: 11) == nil)
        check("bomOnly", R.channels.filter(\.isBomOnly)
            .map(\.bakeIndex) == [6, 7, 8, 9, 10]
            && R.channels.allSatisfy {
                $0.contributing.contains(.universal)
                    && $0.textureEntrySlot
                        == R.bakedSlot(forBakedIndex: $0.bakeIndex)
            })

        // Shifted-index fixes pinned exactly.
        check("editorSocksJacket",
            R.editorSlots(for: .socks).map(\.teIndex) == [12]
            && R.editorSlots(for: .jacket).map(\.teIndex)
                == [13, 14]
            && R.editorSlots(for: .gloves).map(\.teIndex) == [15]
            && R.editorSlots(for: .undershirt).map(\.teIndex)
                == [16]
            && R.editorSlots(for: .underpants).map(\.teIndex)
                == [17]
            && R.editorSlots(for: .skirt).map(\.teIndex) == [18])
        check("editorAlphaTattooUniversal",
            R.editorSlots(for: .alpha).map(\.teIndex)
                == [23, 22, 21, 24, 25]
            && R.editorSlots(for: .alpha)
                .allSatisfy(\.isAlphaMask)
            && R.editorSlots(for: .tattoo).map(\.teIndex)
                == [26, 27, 28]
            && R.editorSlots(for: .universal).map(\.teIndex)
                == Array(29...39)
            && R.editorSlots(for: .skin).map(\.teIndex)
                == [0, 5, 6])
        check("editorCoversAll",
            MacWearableKind540.allCases.count == 15
            && MacWearableKind540.allCases
                .flatMap { R.editorSlots(for: $0) }.count == 34)
        check("slotByIndex", R.slot(byTeIndex: 12)?.wearable
                == .socks
            && R.slot(byTeIndex: 39)?.bakedIndex == 10
            && R.slot(byTeIndex: 8) == nil
            && R.slot(byTeIndex: 44) == nil
            && R.slot(byTeIndex: 45) == nil)

        // Derived per-channel TE slots, contributing order.
        func slots(_ baked: Int) -> [Int] {
            R.channel(forBakeIndex: baked)
                .map { R.textureSlots(for: $0) } ?? []
        }
        check("channelSlots",
            slots(0) == [0, 26, 29, 23]
            && slots(1) == [5, 27, 30, 16, 15, 1, 13, 22]
            && slots(2) == [6, 28, 31, 17, 12, 7, 2, 14, 21]
            && slots(3) == [3, 34, 24]
            && slots(4) == [18, 32]
            && slots(5) == [4, 33, 25]
            && slots(6) == [35] && slots(7) == [36]
            && slots(8) == [37] && slots(9) == [38]
            && slots(10) == [39])
        // Defect 1 pinned: head/hair scoped slots empty,
        // contributing order (hash input) unchanged.
        check("headHairDeadEntry",
            R.slots(bakedIndex: 0, wearable: .hair).isEmpty
            && R.channel(forBakeIndex: 0)?.contributing
                == [.skin, .hair, .tattoo, .universal, .alpha]
            && R.hashVersionPrefix
                == "linkpoint-legacy-bake-v2")

        // Texture-id classification.
        check("idClasses", R.isUnset(R.nullId)
            && R.isUnset(R.imgDefaultAvatar.uppercased())
            && !R.isUnset(R.imgInvisible)
            && R.isInvisible(R.imgInvisible)
            && R.isInvisible(R.imgTransparent)
            && !R.isInvisible(nil)
            && !R.isValidBakeTexture(R.imgInvisible)
            && !R.isValidBakeTexture(R.imgDefaultAvatar)
            && !R.isValidBakeTexture(nil)
            && R.isValidBakeTexture(
                "11111111-2222-3333-4444-555555555555"))

        // Scoped inputs: order, unset/invisible handling.
        let texA = "aaaaaaaa-0000-0000-0000-000000000001"
        let texB = "bbbbbbbb-0000-0000-0000-000000000002"
        let worn: [MacWornTextures540] = [
            .init(wearable: .alpha,
                  textures: [23: R.imgInvisible, 22: texB]),
            .init(wearable: .universal,
                  textures: [29: texA, 35: texB,
                             32: R.imgTransparent]),
            .init(wearable: .skin,
                  textures: [0: texB, 5: R.imgDefaultAvatar]),
            .init(wearable: .tattoo, textures: [26: R.nullId]),
        ]
        let head = R.channel(forBakeIndex: 0)!
        let headInputs = P.scopedInputs(channel: head, worn: worn)
        check("scopedHead",
            headInputs.map(\.teIndex) == [0, 29, 23]
            && headInputs.map(\.isAlphaMask)
                == [false, false, true]
            && headInputs[1].textureId == texA)
        let upper = R.channel(forBakeIndex: 1)!
        // Universal upper (30) has no texture in `worn`,
        // skin upper (5) is default-avatar unset: only
        // the alpha mask (22) remains.
        check("scopedUpperExact",
            P.scopedInputs(channel: upper, worn: worn)
                .map(\.teIndex) == [22])

        // On-demand BoM decisions.
        let leftArm = R.channel(forBakeIndex: 6)!
        let aux1 = R.channel(forBakeIndex: 8)!
        check("bomValid", P.hasValidUniversal(
                channel: leftArm, worn: worn)
            && !P.hasValidUniversal(channel: aux1, worn: worn)
            && P.activeBomChannels(worn: worn) == [6])
        check("bomDecision",
            P.decision(channel: leftArm, worn: worn,
                       inputsEmpty: false, hashUnchanged: false,
                       lastBaked: nil) == .compositeUpload
            && P.decision(channel: aux1, worn: worn,
                          inputsEmpty: false,
                          hashUnchanged: false,
                          lastBaked: nil) == .invisibleNoUpload
            && P.decision(channel: leftArm, worn: worn,
                          inputsEmpty: true,
                          hashUnchanged: false,
                          lastBaked: nil) == .invisibleNoUpload
            && P.decision(channel: head, worn: [],
                          inputsEmpty: true,
                          hashUnchanged: false,
                          lastBaked: nil) == .compositeUpload
            && P.decision(channel: aux1, worn: worn,
                          inputsEmpty: false,
                          hashUnchanged: true,
                          lastBaked: texA) == .reuseLast(texA))

        // Skirt presence + missing-face defaults.
        check("skirt", !P.hasSkirt(worn: worn)
            && P.hasSkirt(worn: worn + [
                .init(wearable: .skirt, textures: [:])])
            && P.hasSkirt(worn: [
                .init(wearable: .universal,
                      textures: [32: texA])]))
        check("faceDefaults",
            P.faceTexture(channel: aux1, bakedByIndex: [:],
                          hasSkirt: false) == R.imgInvisible
            && P.faceTexture(
                channel: R.channel(forBakeIndex: 4)!,
                bakedByIndex: [:], hasSkirt: false)
                == R.imgInvisible
            && P.faceTexture(
                channel: R.channel(forBakeIndex: 4)!,
                bakedByIndex: [:], hasSkirt: true) == nil
            && P.faceTexture(channel: head, bakedByIndex: [:],
                             hasSkirt: false) == nil
            && P.faceTexture(channel: head,
                             bakedByIndex: [0: R.nullId],
                             hasSkirt: false) == nil
            && P.faceTexture(channel: head,
                             bakedByIndex: [0: texA],
                             hasSkirt: false) == texA)

        // macOS presentation.
        check("rowLabels",
            R.slot(byTeIndex: 0).map(UI.rowLabel)
                == "Head Texture, slot 0, Head bake"
            && R.slot(byTeIndex: 23).map(UI.rowLabel)
                == "Head Alpha, slot 23, Head bake, alpha mask"
            && R.slot(byTeIndex: 39).map(UI.rowLabel)
                == "Aux 3 Universal, slot 39, Aux 3 bake")
        check("sidebar", UI.sidebarGroups().count == 11
            && UI.sidebarGroups().map(\.slots.count)
                == [4, 8, 9, 3, 2, 3, 1, 1, 1, 1, 1])
        check("search", UI.search("").count == 34
            && UI.search("universal").count == 11
            && UI.search("SOCKS").map(\.teIndex) == [12]
            && UI.search("aux 3").map(\.teIndex) == [39]
            && UI.search("no-such-slot").isEmpty)
        check("arrowKeys",
            UI.movedSelection(current: 0, delta: 1, count: 34)
                == 1
            && UI.movedSelection(current: 0, delta: -1,
                                 count: 34) == 0
            && UI.movedSelection(current: 33, delta: 1,
                                 count: 34) == 33
            && UI.movedSelection(current: 0, delta: 1,
                                 count: 0) == nil)
        check("menuStatus",
            UI.bomStatus(worn: worn) == "BoM active: Left Arm"
            && UI.bomStatus(worn: [])
                == "BoM: no auxiliary channels"
            && UI.rebakeEnabled(connected: true, worn: worn)
            && !UI.rebakeEnabled(connected: false, worn: worn)
            && !UI.rebakeEnabled(connected: true, worn: []))

        return failures
    }
}
