import Foundation

// MARK: - macOS sub-chunk E test policy (mirror cycle 449)
//
// Android 5959400e1f409846bf418f3b11eb1c38b9743f84 sub-chunk E
// ONLY: the 11 test files (+1076/-0). Sub-chunks A-D (cycles
// 445-448) credited, not re-mirrored. The Android tests are the
// specification here; this file adds only the pure decisions
// the E assertions exercise that the mac shell did not already
// compose, and MacMirrorTestPolicy449TestVectors pins every
// non-socket assertion against the contracts landed in
// 420-448. SessionTest (+2) and SocialTest (+5) additions are
// real-socket (FakeSim DatagramSocket) — EXCLUDED, pending a
// live-session surface, never faked with a local socket.
//
// macOS translation: outfit wear/take-off decisions feed the
// desktop outfit window/menu actions once base wear verbs land
// (U-67); HUD/world picks are mouse clicks in the owning
// window; the .mat scan guards the Filament-Metal material
// bundle at authoring time (matc cross-compiles GLSL to Metal,
// so GLSL ES reserved words still bite). Nothing auto-starts.
// Apple proof pending — no Xcode on this VM.

// MARK: - OutfitWearablesAndAttachmentTest (session part)

/// Pure composition of the d5c1e82b decisions (MacInventory)
/// into the wear-outfit session outcome the E test asserts:
/// COF attachment links detach by unwrapped target id (never
/// the link id, never for wearables), outfit attachment links
/// rez by target id with the 0x80 add-to-point bit, and
/// AgentIsNowWearing preserves mandatory body parts, drops
/// replaced non-body-part clothing, and adds outfit wearables
/// by target id. Links whose targets are not loaded still
/// classify via invType/flags (the E fixture's shape).
enum MacOutfitSession449 {
    struct RezAttachment: Equatable {
        var itemId: String
        var attachPoint: Int
    }

    struct Plan: Equatable {
        var applied: Bool
        var detachIds: [String]
        var rezAttachments: [RezAttachment]
        /// AgentIsNowWearing payload as slot code -> item id.
        var wearingByCode: [Int: String]
    }

    static func wearOutfit(state: MacInventoryState,
                           cofItems: [MacInventoryItem],
                           outfitItems: [MacInventoryItem],
                           worn: [MacWornWearable],
                           replace: Bool) -> Plan {
        let incomingTargets = Set(outfitItems.map { state.linkTargetId($0) })
        var detachIds: [String] = []
        if replace {
            for entry in cofItems {
                let decision = MacWearableResolution.cofReplaceDecision(
                    state: state, entry: entry, worn: worn,
                    incomingTargetIds: incomingTargets)
                if case .detachAndStale(let targetId) = decision {
                    detachIds.append(targetId)
                }
            }
        }
        var wearing: [Int: String] = [:]
        for entry in worn where !replace || entry.wearableType.isMandatoryBodyPart {
            wearing[entry.wearableType.code] = entry.itemId
        }
        var rez: [RezAttachment] = []
        for item in outfitItems {
            switch MacWearableResolution.classifyOutfitItem(
                state: state, item: item, worn: worn) {
            case .wearable(let slot):
                wearing[slot.code] = state.linkTargetId(item)
            case .attachment:
                rez.append(RezAttachment(
                    itemId: state.linkTargetId(item),
                    attachPoint: macOutfitAttachmentPoint))
            case .ignored:
                break
            }
        }
        return Plan(applied: true, detachIds: detachIds,
                    rezAttachments: rez, wearingByCode: wearing)
    }

    /// Wearing payload after taking one slot off (the E test's
    /// linked-Tattoo take-off leaves Shape + Skin codes).
    static func wearingAfterTakeOff(worn: [MacWornWearable],
                                    slot: MacWearableType) -> [Int: String] {
        var wearing: [Int: String] = [:]
        for entry in worn where entry.wearableType != slot {
            wearing[entry.wearableType.code] = entry.itemId
        }
        return wearing
    }
}

// MARK: - HudLayout.pick (zero scale / malformed indices)

/// Layout-level HUD pick: every prim is mesh-picked with the
/// signed-clamped scale (cycle 448) and the nearest depth
/// wins, so a zero-scale prim cannot shadow a valid one and
/// corrupt triangles are skipped inside the prim pick.
/// Identity placement rotation is pinned (the E fixture);
/// the live HUD overlay supplies the quat-rotated local ray.
enum MacHudLayout449 {
    struct Prim {
        var localId: Int64
        var scale: MacVec3_448
        var placement: MacVec3_448
        var faces: [MacHudPick448.Face]
    }

    static func pick(origin: MacVec3_448, dir: MacVec3_448,
                     prims: [Prim]) -> MacHudPick448.Pick? {
        var best: MacHudPick448.Pick? = nil
        for prim in prims {
            let hit = MacHudPick448.pickPrim(
                localId: prim.localId, scale: prim.scale,
                placement: prim.placement, origin: origin,
                localOrigin: origin - prim.placement,
                localDir: dir, faces: prim.faces)
            if let hit, best == nil || hit.depth < best!.depth {
                best = hit
            }
        }
        return best
    }
}

// MARK: - WorldPicker ignore rule

enum MacWorldPick449 {
    /// Mouselook (ignoreLocalId == own avatar) skips the
    /// avatar and its attachments; third-person picking
    /// (ignoreLocalId nil) picks posed attachments.
    static func shouldSkipCandidate(ignoreLocalId: Int64?,
                                    candidateLocalId: Int64,
                                    candidateParentId: Int64) -> Bool {
        guard let ignoreLocalId else { return false }
        return candidateLocalId == ignoreLocalId
            || candidateParentId == ignoreLocalId
    }
}

// MARK: - FilamentAtmosphereMaterialsTest (.mat scans)

/// The E test generalises the cycle-438 weather_precip guard
/// to every .mat file: vertex stages must not call
/// fragment-only Filament helpers, and neither stage may use
/// a GLSL ES reserved keyword as an identifier. Comments are
/// stripped before scanning. On macOS the same scan guards
/// the material bundle matc cross-compiles to Metal.
enum MacMatScan449 {
    static let fragmentOnlyHelpers = [
        "getUV0", "getUV1", "getColor", "getWorldPosition",
        "getWorldTangentFrame", "getWorldViewVector",
        "getWorldNormalVector", "getNormalizedViewportCoord",
    ]

    /// Exact reserved-word list from the Android test.
    static let reservedKeywords = [
        "active", "input", "output", "filter", "common",
        "partition", "resource", "superp", "sample",
        "subroutine", "patch", "fixed", "half", "sizeof",
        "cast", "namespace", "using", "asm", "class", "union",
        "enum", "typedef", "template", "this", "packed",
        "inline", "noinline", "public", "static", "extern",
        "external", "interface", "long", "short", "double",
        "unsigned", "goto", "volatile", "hvec2", "hvec3",
        "hvec4", "dvec2", "dvec3", "dvec4", "fvec2", "fvec3",
        "fvec4",
    ]

    static func stripComments(_ code: String) -> String {
        var out = code
        for pattern in ["//.*", "/\\*[\\s\\S]*?\\*/"] {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                out = regex.stringByReplacingMatches(
                    in: out, range: NSRange(out.startIndex..., in: out),
                    withTemplate: "")
            }
        }
        return out
    }

    private static func firstMatch(_ pattern: String,
                                   in code: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                in: code, range: NSRange(code.startIndex..., in: code)),
              let range = Range(match.range, in: code) else { return nil }
        return String(code[range])
    }

    /// First fragment-only helper call in a vertex stage
    /// (comments stripped), or nil when clean.
    static func firstFragmentOnlyHelper(inVertexCode code: String) -> String? {
        let stripped = stripComments(code)
        let pattern = "\\b(" + fragmentOnlyHelpers.joined(separator: "|")
            + ")\\s*\\("
        return firstMatch(pattern, in: stripped)
    }

    /// First reserved keyword in either stage (comments
    /// stripped; dropActive does not match bare `active`).
    static func firstReservedKeyword(inCode code: String) -> String? {
        let stripped = stripComments(code)
        let pattern = "\\b(" + reservedKeywords.joined(separator: "|") + ")\\b"
        return firstMatch(pattern, in: stripped)
    }
}
