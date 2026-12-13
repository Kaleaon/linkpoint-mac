import Foundation

// Mirror cycle 540 (macOS) — Android PR #329 "Unify avatar
// texture slot registry with on-demand BoM legacy baking"
// (merge 7041e78b, head f06b32f0, base 9173f6b6, 6 files
// +639/-95), read exactly via PAT gh.py (GH_LIMIT=1000000).
//
// Android slice: all 45 official ETextureIndex slots
// (0...44) in one registry — 34 wearable slots across the
// 15 textured wearable types plus the 11 baked slots —
// wearable editor catalog derived from the registry
// (fixing shifted SOCKS/JACKET/GLOVES/UNDERSHIRT/
// UNDERPANTS/ALPHA/TATTOO/UNIVERSAL indices), legacy
// baking expanded 6 -> 11 channels (BoM-only LEFTARM/
// LEFTLEG/AUX1/AUX2/AUX3, UNIVERSAL on every channel),
// scoped slot resolution per (baked channel, wearable
// type) with per-slot alpha-mask flag, on-demand BoM
// composite/upload only when a worn UNIVERSAL supplies a
// valid texture (empty BoM channels resolve to
// IMG_INVISIBLE with no encode/upload), skirt presence
// counting a valid universal skirt texture, missing
// BoM/skirt faces defaulting to IMG_INVISIBLE, and the
// legacy bake hash prefix bumped v1 -> v2.
//
// Credited prior macOS work, not duplicated: cycle 531
// MacShapeBomPolicy531 (shape editor + reactive BoM PBR
// resolver), cycle 536 MacAppearanceBakeCas536 (bake
// debounce/serializer/CAS gate; its forced-index clamp
// already assumes EBakedTextureIndex 0...10), cycle 538
// BoM/bake work, cycle 530 wearable codec, cycle 488
// appearance wire policy. No slot registry, derived
// editor catalog, scoped input plan, or on-demand BoM
// decision existed on macOS — that is the gap. Base
// untouched (U-67; registry is a shared-core candidate).
//
// macOS translation, never an Android/iOS copy: one
// immutable registry shared by every window; the
// Appearance window and a detached Texture Slots
// inspector show the same sidebar grouped by baked
// channel, with a search field (Cmd-F), arrow-key row
// navigation, and VoiceOver row labels naming slot,
// wearable, and bake channel; the Avatar menu / menu-bar
// item report how many BoM channels are active and gate
// Rebake on connection + a valid BoM texture. Mouse +
// keyboard, multi-window resizable; no touch targets,
// bottom sheet, or safe-area copy. No file IO and no
// entitlement/sandbox change. Policy only; no SwiftUI
// wiring faked. UNVERIFIED-ON-APPLE (no Xcode here).
//
// Origin defects recorded, not copied:
// 1. HEAD lists HAIR as contributing but no hair slot
//    maps to the head bake, so the entry is dead. Kept
//    in contributing order (the v2 hash iterates it, so
//    dropping it would fork cache hashes from Android)
//    and pinned: scoped resolution yields no head/hair
//    slots, exactly as Android's collect step skips it.
// 2. Android's collect step fetches/decodes known-
//    transparent textures (IMG_INVISIBLE/IMG_TRANSPARENT)
//    as composite inputs for ordinary slots. The scoped
//    plan here drops invisible non-alpha inputs; alpha-
//    mask entries are kept (mask semantics differ).
// 3. hasValidTextureForLayer re-scans (and can trigger
//    wearable fetches) per channel and again for skirt.
//    Here validity is one pure pass over already-parsed
//    texture maps; fetching stays with the host.

/// The 15 textured wearable types (Android WearableType
/// subset that owns texture slots).
enum MacWearableKind540: String, Equatable, CaseIterable {
    case skin, hair, eyes, shirt, pants, shoes, socks
    case jacket, gloves, undershirt, underpants, skirt
    case tattoo, alpha, universal
}

/// One wearable texture slot (Android WearableSlotEntry).
struct MacWearableSlot540: Equatable {
    let teIndex: Int
    let wearable: MacWearableKind540
    let bakedIndex: Int
    let isAlphaMask: Bool
    let label: String
    init(_ teIndex: Int, _ wearable: MacWearableKind540,
         _ bakedIndex: Int, alpha: Bool = false,
         _ label: String) {
        self.teIndex = teIndex
        self.wearable = wearable
        self.bakedIndex = bakedIndex
        self.isAlphaMask = alpha
        self.label = label
    }
}

/// One baked channel (Android BakedTextureLayer).
struct MacBakedChannel540: Equatable {
    let bakeIndex: Int
    let textureEntrySlot: Int
    let name: String
    let contributing: [MacWearableKind540]
    let baseRGBA: [Int]
    /// BoM-only channels 6...10 bake on demand only.
    var isBomOnly: Bool { bakeIndex >= 6 }
}

enum MacTextureSlotRegistry540 {
    static let numIndices = 45
    static let hashVersionPrefix = "linkpoint-legacy-bake-v2"
    static let imgInvisible =
        "38b86f85-2575-52a9-a531-23108d8da837"
    static let imgTransparent =
        "8dcd4a48-2d37-4909-9f78-f7a9eb4ef903"
    static let imgDefaultAvatar =
        "c228d1cf-4b5d-4ba8-84f4-899a0796aa97"
    static let nullId = "00000000-0000-0000-0000-000000000000"

    /// EBakedTextureIndex 0...10 -> baked TE slot.
    static let bakedIndexToSlot: [Int] =
        [8, 9, 10, 11, 19, 20, 40, 41, 42, 43, 44]

    static func bakedSlot(forBakedIndex index: Int) -> Int? {
        bakedIndexToSlot.indices.contains(index)
            ? bakedIndexToSlot[index] : nil
    }

    /// All 34 wearable slots, Android registry order.
    static let wearableSlots: [MacWearableSlot540] = [
        .init(0, .skin, 0, "Head Texture"),
        .init(5, .skin, 1, "Upper Body Texture"),
        .init(6, .skin, 2, "Lower Body Texture"),
        .init(4, .hair, 5, "Hair Texture"),
        .init(3, .eyes, 3, "Iris Texture"),
        .init(1, .shirt, 1, "Shirt Fabric"),
        .init(2, .pants, 2, "Pants Fabric"),
        .init(7, .shoes, 2, "Shoes Fabric"),
        .init(12, .socks, 2, "Socks Fabric"),
        .init(13, .jacket, 1, "Upper Jacket Fabric"),
        .init(14, .jacket, 2, "Lower Jacket Fabric"),
        .init(15, .gloves, 1, "Gloves Fabric"),
        .init(16, .undershirt, 1, "Undershirt Fabric"),
        .init(17, .underpants, 2, "Underpants Fabric"),
        .init(18, .skirt, 4, "Skirt Fabric"),
        .init(26, .tattoo, 0, "Head Tattoo"),
        .init(27, .tattoo, 1, "Upper Body Tattoo"),
        .init(28, .tattoo, 2, "Lower Body Tattoo"),
        .init(23, .alpha, 0, alpha: true, "Head Alpha"),
        .init(22, .alpha, 1, alpha: true, "Upper Body Alpha"),
        .init(21, .alpha, 2, alpha: true, "Lower Body Alpha"),
        .init(24, .alpha, 3, alpha: true, "Eye Alpha"),
        .init(25, .alpha, 5, alpha: true, "Hair Alpha"),
        .init(29, .universal, 0, "Head Universal"),
        .init(30, .universal, 1, "Upper Body Universal"),
        .init(31, .universal, 2, "Lower Body Universal"),
        .init(32, .universal, 4, "Skirt Universal"),
        .init(33, .universal, 5, "Hair Universal"),
        .init(34, .universal, 3, "Eyes Universal"),
        .init(35, .universal, 6, "Left Arm Universal"),
        .init(36, .universal, 7, "Left Leg Universal"),
        .init(37, .universal, 8, "Aux 1 Universal"),
        .init(38, .universal, 9, "Aux 2 Universal"),
        .init(39, .universal, 10, "Aux 3 Universal"),
    ]

    /// All 11 baked channels, Android contributing order
    /// (the v2 hash iterates this order — do not sort).
    static let channels: [MacBakedChannel540] = [
        .init(bakeIndex: 0, textureEntrySlot: 8, name: "Head",
              contributing: [.skin, .hair, .tattoo,
                             .universal, .alpha],
              baseRGBA: [224, 184, 152, 255]),
        .init(bakeIndex: 1, textureEntrySlot: 9, name: "Upper",
              contributing: [.skin, .tattoo, .universal,
                             .undershirt, .gloves, .shirt,
                             .jacket, .alpha],
              baseRGBA: [224, 184, 152, 255]),
        .init(bakeIndex: 2, textureEntrySlot: 10, name: "Lower",
              contributing: [.skin, .tattoo, .universal,
                             .underpants, .socks, .shoes,
                             .pants, .jacket, .alpha],
              baseRGBA: [224, 184, 152, 255]),
        .init(bakeIndex: 3, textureEntrySlot: 11, name: "Eyes",
              contributing: [.eyes, .universal, .alpha],
              baseRGBA: [120, 150, 180, 255]),
        .init(bakeIndex: 4, textureEntrySlot: 19, name: "Skirt",
              contributing: [.skirt, .universal],
              baseRGBA: [0, 0, 0, 0]),
        .init(bakeIndex: 5, textureEntrySlot: 20, name: "Hair",
              contributing: [.hair, .universal, .alpha],
              baseRGBA: [96, 72, 52, 255]),
        .init(bakeIndex: 6, textureEntrySlot: 40,
              name: "Left Arm", contributing: [.universal],
              baseRGBA: [0, 0, 0, 0]),
        .init(bakeIndex: 7, textureEntrySlot: 41,
              name: "Left Leg", contributing: [.universal],
              baseRGBA: [0, 0, 0, 0]),
        .init(bakeIndex: 8, textureEntrySlot: 42, name: "Aux 1",
              contributing: [.universal],
              baseRGBA: [0, 0, 0, 0]),
        .init(bakeIndex: 9, textureEntrySlot: 43, name: "Aux 2",
              contributing: [.universal],
              baseRGBA: [0, 0, 0, 0]),
        .init(bakeIndex: 10, textureEntrySlot: 44,
              name: "Aux 3", contributing: [.universal],
              baseRGBA: [0, 0, 0, 0]),
    ]

    static func channel(forBakeIndex index: Int)
        -> MacBakedChannel540? {
        channels.first { $0.bakeIndex == index }
    }

    static func slot(byTeIndex teIndex: Int)
        -> MacWearableSlot540? {
        wearableSlots.first { $0.teIndex == teIndex }
    }

    /// Derived editor catalog (Android
    /// TEXTURE_SLOTS_BY_WEARABLE): registry order kept.
    static func editorSlots(for wearable: MacWearableKind540)
        -> [MacWearableSlot540] {
        wearableSlots.filter { $0.wearable == wearable }
    }

    static func slots(forBakedIndex bakedIndex: Int)
        -> [MacWearableSlot540] {
        wearableSlots.filter { $0.bakedIndex == bakedIndex }
    }

    /// Scoped resolution: only slots belonging to both
    /// this baked channel and this wearable type.
    static func slots(bakedIndex: Int,
                      wearable: MacWearableKind540)
        -> [MacWearableSlot540] {
        wearableSlots.filter {
            $0.bakedIndex == bakedIndex && $0.wearable == wearable
        }
    }

    /// Ordered TE slots compositing onto a channel,
    /// derived via contributing order (Android
    /// BakedTextureLayer.textureSlots).
    static func textureSlots(for channel: MacBakedChannel540)
        -> [Int] {
        channel.contributing.flatMap {
            slots(bakedIndex: channel.bakeIndex, wearable: $0)
                .map(\.teIndex)
        }
    }

    /// Wearable + baked slots cover 0...44 exactly.
    static var allTextureIndices: Set<Int> {
        Set(wearableSlots.map(\.teIndex) + bakedIndexToSlot)
    }

    static func isUnset(_ id: String) -> Bool {
        let v = id.lowercased()
        return v == nullId || v == imgDefaultAvatar
    }

    static func isInvisible(_ id: String?) -> Bool {
        guard let id else { return false }
        let v = id.lowercased()
        return v == imgInvisible || v == imgTransparent
    }

    /// A texture counts toward on-demand baking only
    /// when set and not known-transparent.
    static func isValidBakeTexture(_ id: String?) -> Bool {
        guard let id else { return false }
        return !isUnset(id) && !isInvisible(id)
    }
}

/// One worn wearable's parsed textures (TE index -> id),
/// in worn order. Parsing/fetching stays with the host.
struct MacWornTextures540: Equatable {
    let wearable: MacWearableKind540
    let textures: [Int: String]
}

/// One planned composite input, scoped and ordered.
struct MacBakeInput540: Equatable {
    let teIndex: Int
    let wearable: MacWearableKind540
    let textureId: String
    let isAlphaMask: Bool
}

enum MacBomBakeDecision540: Equatable {
    /// Hash unchanged: keep the last baked texture.
    case reuseLast(String)
    /// Empty BoM channel: IMG_INVISIBLE, no encode/upload.
    case invisibleNoUpload
    /// Composite the scoped inputs and upload.
    case compositeUpload
}

enum MacBomBakePlanner540 {
    typealias Registry = MacTextureSlotRegistry540

    /// Scoped inputs in Android collect order:
    /// contributing type, then worn order, then slot.
    /// Unset textures skipped; invisible non-alpha
    /// inputs dropped (defect 2); alpha masks kept.
    static func scopedInputs(
        channel: MacBakedChannel540,
        worn: [MacWornTextures540]) -> [MacBakeInput540] {
        var inputs: [MacBakeInput540] = []
        for kind in channel.contributing {
            let scoped = Registry.slots(
                bakedIndex: channel.bakeIndex, wearable: kind)
            if scoped.isEmpty { continue }
            for item in worn where item.wearable == kind {
                for entry in scoped {
                    guard let id = item.textures[entry.teIndex],
                          !Registry.isUnset(id) else { continue }
                    if Registry.isInvisible(id)
                        && !entry.isAlphaMask { continue }
                    inputs.append(MacBakeInput540(
                        teIndex: entry.teIndex, wearable: kind,
                        textureId: id.lowercased(),
                        isAlphaMask: entry.isAlphaMask))
                }
            }
        }
        return inputs
    }

    /// True when any worn UNIVERSAL supplies a valid
    /// texture for this channel (one pure pass).
    static func hasValidUniversal(
        channel: MacBakedChannel540,
        worn: [MacWornTextures540]) -> Bool {
        let scoped = Registry.slots(
            bakedIndex: channel.bakeIndex, wearable: .universal)
        if scoped.isEmpty { return false }
        for item in worn where item.wearable == .universal {
            for entry in scoped
            where Registry.isValidBakeTexture(
                item.textures[entry.teIndex]) {
                return true
            }
        }
        return false
    }

    /// Skirt presence: a worn skirt, or a valid universal
    /// skirt texture (Android hasSkirt after PR #329).
    static func hasSkirt(worn: [MacWornTextures540]) -> Bool {
        if worn.contains(where: { $0.wearable == .skirt }) {
            return true
        }
        guard let skirt = Registry.channel(forBakeIndex: 4)
        else { return false }
        return hasValidUniversal(channel: skirt, worn: worn)
    }

    /// On-demand decision in Android's order: unchanged
    /// hash reuses; empty BoM-only channel resolves
    /// invisible without upload (both the pre-check and
    /// the empty-inputs second guard); else composite.
    static func decision(
        channel: MacBakedChannel540,
        worn: [MacWornTextures540],
        inputsEmpty: Bool,
        hashUnchanged: Bool,
        lastBaked: String?) -> MacBomBakeDecision540 {
        if hashUnchanged, let lastBaked {
            return .reuseLast(lastBaked.lowercased())
        }
        if channel.isBomOnly
            && !hasValidUniversal(channel: channel, worn: worn) {
            return .invisibleNoUpload
        }
        if channel.isBomOnly && inputsEmpty {
            return .invisibleNoUpload
        }
        return .compositeUpload
    }

    /// Face texture for a channel when building the
    /// baked TextureEntry: missing BoM-only (and skirt
    /// with no skirt) defaults to IMG_INVISIBLE; a null
    /// baked id yields no face.
    static func faceTexture(
        channel: MacBakedChannel540,
        bakedByIndex: [Int: String],
        hasSkirt: Bool) -> String? {
        if let id = bakedByIndex[channel.bakeIndex] {
            return id.lowercased() == Registry.nullId
                ? nil : id.lowercased()
        }
        if channel.isBomOnly
            || (channel.bakeIndex == 4 && !hasSkirt) {
            return Registry.imgInvisible
        }
        return nil
    }

    /// BoM channels (6...10) with a valid universal
    /// texture — menu-bar / Avatar menu status count.
    static func activeBomChannels(
        worn: [MacWornTextures540]) -> [Int] {
        Registry.channels.filter {
            $0.isBomOnly
                && hasValidUniversal(channel: $0, worn: worn)
        }.map(\.bakeIndex)
    }
}

// MARK: - macOS presentation (inspector / menus)

enum MacTextureSlotPresentation540 {
    typealias Registry = MacTextureSlotRegistry540

    /// VoiceOver / row label: label, slot, bake channel.
    static func rowLabel(_ slot: MacWearableSlot540) -> String {
        let channel = Registry.channel(
            forBakeIndex: slot.bakedIndex)?.name ?? "Unknown"
        let mask = slot.isAlphaMask ? ", alpha mask" : ""
        return "\(slot.label), slot \(slot.teIndex), "
            + "\(channel) bake\(mask)"
    }

    /// Sidebar groups in bake order; empty groups omitted
    /// (none are empty in the canonical registry).
    static func sidebarGroups()
        -> [(channel: MacBakedChannel540,
             slots: [MacWearableSlot540])] {
        Registry.channels.compactMap { channel in
            let slots = Registry.slots(
                forBakedIndex: channel.bakeIndex)
            return slots.isEmpty ? nil : (channel, slots)
        }
    }

    /// Search-field filter over label, wearable, channel.
    static func search(_ query: String)
        -> [MacWearableSlot540] {
        let q = query.trimmingCharacters(in: .whitespaces)
            .lowercased()
        if q.isEmpty { return Registry.wearableSlots }
        return Registry.wearableSlots.filter { slot in
            slot.label.lowercased().contains(q)
                || slot.wearable.rawValue.contains(q)
                || (Registry.channel(
                        forBakeIndex: slot.bakedIndex)?
                        .name.lowercased().contains(q) ?? false)
        }
    }

    /// Arrow-key navigation over a visible row list:
    /// clamped at both ends (macOS list convention),
    /// nil when the list is empty.
    static func movedSelection(current: Int, delta: Int,
                               count: Int) -> Int? {
        guard count > 0 else { return nil }
        return min(max(current + delta, 0), count - 1)
    }

    /// Avatar menu / menu-bar status line.
    static func bomStatus(worn: [MacWornTextures540]) -> String {
        let active = MacBomBakePlanner540
            .activeBomChannels(worn: worn)
        if active.isEmpty { return "BoM: no auxiliary channels" }
        let names = active.compactMap {
            Registry.channel(forBakeIndex: $0)?.name
        }
        return "BoM active: " + names.joined(separator: ", ")
    }

    /// Rebake menu enablement: connected, and at least
    /// one BoM channel would actually composite.
    static func rebakeEnabled(connected: Bool,
                              worn: [MacWornTextures540])
        -> Bool {
        connected && !MacBomBakePlanner540
            .activeBomChannels(worn: worn).isEmpty
    }
}
