import Foundation

// MARK: - SSA shape save / live bake status (mirror cycle 479)
//
// Android PR #304 (merge 259a70ea, feature ba4a1e32; HEAD form at
// 5bdff57c — later ViewerSession/Models touches are the COF-batch
// and inventory bursts, not this contract) persists Body Shape
// Studio edits to SSA grids: Caps.WANTED gains
// UpdateAgentInventory, LLWearable parsing preserves
// version/permissions/sale_info, a serializer writes editable
// sliders into a version-22 Shape (type 0) asset, no-modify worn
// Shapes are never overwritten (Save as New instead), upload goes
// UpdateAgentInventory in place or NewFileAgentInventory create +
// wear + COF link, then requestServerSideBake() is awaited before
// success; non-SSA grids keep AgentSetAppearance. Live status is
// AppearanceSyncState, also fed by the bake coordinator and by
// rebake; the BoM card's worn chips open a quick-action sheet.
//
// macOS translation: same contract, desktop parameters — no
// ModalBottomSheet / 48dp / CrystalLoader copy; the quick-action
// surface is a popover/inspector in a resizable window, Return
// confirms the Save-as-New dialog, Escape cancels, menu-bar and
// keyboard paths share the one state. The session/base verbs
// (caps negotiation, ViewerAsset fetch, upload POSTs, COF sync,
// bake request) are base-owned (U-67); this file is the shell
// policy those verbs must satisfy, plus the pure LLWearable
// codec, which needs no session. Editable-slider values arrive
// as [paramId: value] — the EDITABLE_SLIDERS table itself is
// base VisualParams (249-byte payload, byte/255), not re-invented
// here. Credited prior macOS: cycle 461 inventory metadata
// (ownerMask et al.), 473 effectiveAllowedMask/sharing guards,
// 420 wearable resolution, 469 transport security (uploader URLs
// still pass that gate before any POST).
//
// Defects in the Android delta, recorded not copied:
//  * Save-as-new reuses the existing asset's permissions/sale
//    blocks verbatim, so a copy of a no-modify Shape inherits
//    the no-modify block it exists to escape. mac drops the
//    preserved blocks when saveAsNew (fresh modifiable defaults,
//    creator = saver); in-place saves keep them.
//  * A failed ViewerAsset fetch silently serializes from
//    scratch, dropping unedited parameters and textures. mac
//    plan carries fetchFailed so the host can warn/refuse.
//  * Missing UpdateAgentInventory silently falls back to
//    creating + wearing a duplicate even when saveAsNew is
//    false. mac plan names that route explicitly
//    (.createWearDuplicate) instead of hiding it.
//  * Coordinator onBakeState can overwrite Uploading/Succeeded
//    with a late Baking/Failed; mac reducer ignores bake events
//    while uploading and after a terminal state for the same
//    operation (host resets to idle first).
//  * Missing "state" in the upload reply is accepted as
//    success; mac requires state == "complete" when a reply map
//    is present at all (empty map still yields nil asset, as
//    Android). Name truncation is 63 Characters, not bytes —
//    kept, noted. UI tests assert source strings; mac pins
//    behaviour vectors instead.

/// Live shape-upload / bake status (Android `AppearanceSyncState`).
enum MacAppearanceSyncState: Equatable {
    case idle
    case uploading(message: String)
    case baking(message: String)
    case succeeded(message: String)
    case failed(message: String, requiresSaveAsNew: Bool, retryable: Bool)

    static let uploadingDefault =
        MacAppearanceSyncState.uploading(message: "Uploading Shape wearable…")
    static let bakingDefault =
        MacAppearanceSyncState.baking(message: "Requesting grid bake…")
    static let succeededDefault =
        MacAppearanceSyncState.succeeded(message: "Appearance synced to grid")
    /// Every disconnected entry point (save / sync / rebake)
    /// emits this instead of throwing (Android PR #304).
    static let disconnected = MacAppearanceSyncState.failed(
        message: "Not connected to a grid.",
        requiresSaveAsNew: false, retryable: true)
    static let noModify = MacAppearanceSyncState.failed(
        message: "Worn Shape is no-modify. Use Save as New Shape to create an editable copy.",
        requiresSaveAsNew: true, retryable: false)

    var isActive: Bool {
        switch self {
        case .uploading, .baking: return true
        case .idle, .succeeded, .failed: return false
        }
    }

    /// `clearAppearanceSyncStatus`: only a settled state clears.
    var cleared: MacAppearanceSyncState { isActive ? self : .idle }

    /// Bake-coordinator events must not clobber an upload in
    /// flight or a terminal result (defect note above); the host
    /// moves idle -> uploading/baking explicitly.
    func applyingBakeEvent(_ event: MacAppearanceSyncState) -> MacAppearanceSyncState {
        switch self {
        case .uploading, .succeeded, .failed: return self
        case .idle, .baking: return event
        }
    }
}

extension MacInventoryItem {
    /// Android `InventoryItem.PERM_MODIFY` / `canModify`
    /// (Models.kt at HEAD: ownerMask & 0x4000).
    static var permModify: UInt32 { 0x0000_4000 }
    var canModify: Bool { ownerMask & MacInventoryItem.permModify != 0 }
}

/// Parsed `LLWearable` asset (Android `ParsedWearableAsset`,
/// PR #304 fields version/permissionsBlock/saleInfoBlock added).
struct MacParsedWearableAsset: Equatable {
    var name: String
    var wearableTypeCode: Int
    var parameters: [Int: Float]
    var textures: [Int: String]
    var version: Int = 22
    var permissionsBlock: String? = nil
    var saleInfoBlock: String? = nil
}

enum MacWearableAssetPolicy {
    static let shapeTypeCode = 0
    static let defaultVersion = 22
    static let maxNameLength = 63
    static let nullUuid = "00000000-0000-0000-0000-000000000000"

    /// Android `WearableAssetParser.parse`, semantics verbatim:
    /// trimmed non-empty lines, LLWearable header (version
    /// defaults 22), name is line 2, permissions/sale_info blocks
    /// re-indented with tabs, counted parameter/texture pairs,
    /// null-UUID textures dropped.
    static func parse(_ text: String) -> MacParsedWearableAsset? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard let first = lines.first,
              first.lowercased().hasPrefix("llwearable") else { return nil }
        var version = defaultVersion
        if let range = first.lowercased().range(of: "version") {
            let rest = first[range.upperBound...]
                .drop(while: { $0 == " " || $0 == "\t" })
            let digits = rest.prefix(while: { $0.isNumber })
            if let parsed = Int(digits) { version = parsed }
        }
        let name = lines.count > 1 ? lines[1] : ""
        var typeCode = -1
        var params: [Int: Float] = [:]
        var textures: [Int: String] = [:]
        var permissionsBlock: String? = nil
        var saleInfoBlock: String? = nil
        var i = 2
        func readBlock(_ header: String) -> String {
            var block = header
            i += 1
            if i < lines.count && lines[i] == "{" {
                block += "\n\t{"
                i += 1
                while i < lines.count && lines[i] != "}" {
                    block += "\n\t\t" + lines[i]
                    i += 1
                }
                if i < lines.count && lines[i] == "}" {
                    block += "\n\t}"
                    i += 1
                }
            }
            return block
        }
        while i < lines.count {
            let line = lines[i]
            if line.hasPrefix("permissions") {
                permissionsBlock = readBlock(line)
            } else if line.hasPrefix("sale_info") {
                saleInfoBlock = readBlock(line)
            } else if line.hasPrefix("type ") {
                typeCode = Int(line.dropFirst(5).trimmingCharacters(in: .whitespaces)) ?? -1
                i += 1
            } else if line.hasPrefix("parameters ") || line.hasPrefix("textures ") {
                let isParams = line.hasPrefix("parameters ")
                let count = Int(line.split(separator: " ").last ?? "") ?? 0
                i += 1
                var read = 0
                while i < lines.count && read < count {
                    let parts = lines[i].split(whereSeparator: { $0 == " " || $0 == "\t" })
                    if parts.count >= 2, let id = Int(parts[0]) {
                        if isParams {
                            if let value = Float(parts[1]) { params[id] = value }
                        } else if UUID(uuidString: String(parts[1])) != nil,
                                  String(parts[1]).lowercased() != nullUuid {
                            textures[id] = String(parts[1])
                        }
                    }
                    i += 1
                    read += 1
                }
            } else {
                i += 1
            }
        }
        return MacParsedWearableAsset(
            name: name, wearableTypeCode: typeCode, parameters: params,
            textures: textures, version: version,
            permissionsBlock: permissionsBlock, saleInfoBlock: saleInfoBlock)
    }

    static func sanitizedName(_ raw: String) -> String {
        String(raw.replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
            .prefix(maxNameLength))
    }

    /// Android `WearableAssetSerializer.serializeShapeToString`:
    /// existing parameters/textures preserved, editable sliders
    /// overwritten, both sorted by id, `%.4f` US-locale values,
    /// default permissions (base/owner 7fffffff, next-owner
    /// 00082000) and sale_info (not / 10) when none preserved.
    /// saveAsNew drops preserved blocks (defect note above).
    static func serializeShape(
        sliderValues: [Int: Float],
        name: String? = nil,
        existing: MacParsedWearableAsset? = nil,
        ownerId: String = nullUuid,
        creatorId: String = nullUuid,
        saveAsNew: Bool = false
    ) -> String {
        let version = existing?.version ?? defaultVersion
        let picked = [name, existing?.name]
            .compactMap { $0 }
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? "My Shape"
        let effectiveName = sanitizedName(picked)
        var merged = existing?.parameters ?? [:]
        for (id, value) in sliderValues { merged[id] = value }
        let permissions = (!saveAsNew ? existing?.permissionsBlock : nil) ?? """
        \tpermissions 0
        \t{
        \t\tbase_mask\t7fffffff
        \t\towner_mask\t7fffffff
        \t\tgroup_mask\t00000000
        \t\teveryone_mask\t00000000
        \t\tnext_owner_mask\t00082000
        \t\tcreator_id\t\(creatorId)
        \t\towner_id\t\(ownerId)
        \t\tlast_owner_id\t\(nullUuid)
        \t\tgroup_id\t\(nullUuid)
        \t}
        """
        let saleInfo = (!saveAsNew ? existing?.saleInfoBlock : nil) ?? """
        \tsale_info\t0
        \t{
        \t\tsale_type\tnot
        \t\tsale_price\t10
        \t}
        """
        var out = "LLWearable version \(version)\n\(effectiveName)\n\n"
        out += permissions + "\n" + saleInfo + "\n"
        out += "type \(shapeTypeCode)\nparameters \(merged.count)\n"
        for id in merged.keys.sorted() {
            out += "\(id) \(String(format: "%.4f", merged[id] ?? 0))\n"
        }
        let textures = existing?.textures ?? [:]
        out += "textures \(textures.count)\n"
        for id in textures.keys.sorted() {
            out += "\(id) \(textures[id] ?? nullUuid)\n"
        }
        return out
    }
}

/// What `saveAndSyncShape` should do, decided purely so the
/// desktop host and vectors share one truth.
enum MacShapeSavePlan: Equatable {
    case disconnected
    /// Non-SSA grid: AgentSetAppearance, Baking("Syncing body
    /// shape to grid…") -> Succeeded("Synced body shape to grid").
    case legacyAgentSetAppearance
    /// No-modify worn Shape, in-place requested: Failed
    /// requiresSaveAsNew, retryable false, nothing uploaded.
    case refuseNoModify
    /// UpdateAgentInventory two-step on the worn item, then bake.
    case updateInPlace(itemId: String, targetName: String)
    /// NewFileAgentInventory create (bodypart/wearable, asset 13,
    /// inv 18, folder type 13, "Edited in Linkpoint Body Shape
    /// Studio"), wear it, COF-link replacing the old Shape, bake.
    /// `duplicateOfInPlace` marks Android's silent fallback when
    /// UpdateAgentInventory is unadvertised (named, not hidden).
    case createWearAndLink(targetName: String, duplicateOfInPlace: Bool)
    case missingCapability(message: String)
}

enum MacShapeSaveBakePolicy {
    /// Caps.WANTED addition (Android Caps.kt PR #304).
    static let wantedCapability = "UpdateAgentInventory"
    static let viewerAssetFetchTimeoutMs = 15_000
    static let updateStepTimeoutMs = 30_000
    static let uploadStepTimeoutMs = 45_000
    static let newShapeDescription = "Edited in Linkpoint Body Shape Studio"

    static func plan(
        connected: Bool,
        hasSsaCap: Bool,
        saveAsNew: Bool,
        newShapeName: String?,
        wornShapeName: String?,
        wornShapeItemId: String?,
        wornShapeCanModify: Bool?,
        hasUpdateCap: Bool,
        hasNewFileCap: Bool
    ) -> MacShapeSavePlan {
        guard connected else { return .disconnected }
        guard hasSsaCap else { return .legacyAgentSetAppearance }
        if !saveAsNew, let canModify = wornShapeCanModify, !canModify {
            return .refuseNoModify
        }
        let baseName = wornShapeName.flatMap {
            $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0
        } ?? "My Shape"
        let targetName: String
        if saveAsNew {
            let requested = newShapeName?.trimmingCharacters(in: .whitespaces)
            targetName = String(((requested?.isEmpty == false) ? requested! : "\(baseName) (Edited)")
                .prefix(MacWearableAssetPolicy.maxNameLength))
        } else {
            targetName = String(baseName.prefix(MacWearableAssetPolicy.maxNameLength))
        }
        if !saveAsNew, let itemId = wornShapeItemId,
           itemId != MacWearableAssetPolicy.nullUuid, hasUpdateCap {
            return .updateInPlace(itemId: itemId, targetName: targetName)
        }
        guard hasNewFileCap else {
            return .missingCapability(message: saveAsNew
                ? "This region does not advertise NewFileAgentInventory to save a new Shape."
                : "This region does not advertise UpdateAgentInventory or NewFileAgentInventory.")
        }
        return .createWearAndLink(
            targetName: targetName, duplicateOfInPlace: !saveAsNew)
    }

    /// Uploading banner text for a plan (Android verbatim).
    static func uploadingMessage(saveAsNew: Bool) -> String {
        saveAsNew ? "Saving new Shape wearable…" : "Uploading Shape wearable…"
    }

    /// Terminal state after the awaited bake (Android verbatim).
    static func afterBake(baked: Bool, saveAsNew: Bool, targetName: String) -> MacAppearanceSyncState {
        baked
            ? .succeeded(message: saveAsNew
                ? "Saved \"\(targetName)\" and baked on grid"
                : "Saved and synced Shape to grid")
            : .failed(
                message: "Shape uploaded, but the grid bake request failed. Tap Retry to rebake.",
                requiresSaveAsNew: false, retryable: true)
    }

    /// Bake-coordinator terminal mapping (AppearanceBakeCoordinator
    /// onBakeState, PR #304): every failure is retryable; HTTP and
    /// blank-message fallbacks verbatim.
    static func bakeFailure(httpStatus: Int? = nil, message: String? = nil) -> MacAppearanceSyncState {
        if let httpStatus {
            return .failed(
                message: "Grid bake request failed (HTTP \(httpStatus)). Please try again.",
                requiresSaveAsNew: false, retryable: true)
        }
        let trimmed = message?.trimmingCharacters(in: .whitespacesAndNewlines)
        return .failed(
            message: (trimmed?.isEmpty == false) ? message! : "Grid bake request failed. Please try again.",
            requiresSaveAsNew: false, retryable: true)
    }
    static let bakeSucceeded = MacAppearanceSyncState.succeeded(
        message: "Appearance baked on grid")

    /// ViewerAsset fetch URL for the existing wearable
    /// (bodypart_id for body parts, clothing_id otherwise).
    static func viewerAssetUrl(cap: String, assetId: String, isBodyPart: Bool) -> String? {
        guard !cap.isEmpty, assetId != MacWearableAssetPolicy.nullUuid else { return nil }
        let sep = cap.contains("?") ? "&" : "?"
        return "\(cap)\(sep)\(isBodyPart ? "bodypart_id" : "clothing_id")=\(assetId)"
    }
}

/// Desktop presentation of the sync state + worn-chip actions.
/// Android tags/banners map to inspector banners; duplicate-tap
/// protection is `isActive` disabling Save/Rebake (keyboard
/// shortcuts included — Return must not re-fire while active).
enum MacShapeSaveUiPolicy {
    enum Banner: Equatable {
        case none, progress, success, error(retry: Bool, saveAsNew: Bool), disconnected
    }

    static func banner(for state: MacAppearanceSyncState, connected: Bool) -> Banner {
        switch state {
        case .idle: return connected ? .none : .disconnected
        case .uploading, .baking: return .progress
        case .succeeded: return .success
        case .failed(_, let requiresSaveAsNew, let retryable):
            return .error(retry: retryable, saveAsNew: requiresSaveAsNew)
        }
    }

    static func saveEnabled(state: MacAppearanceSyncState, connected: Bool) -> Bool {
        connected && !state.isActive
    }
    /// Rebake button: disabled with inline progress while baking.
    static func rebakeLabel(state: MacAppearanceSyncState) -> String {
        if case .baking = state { return "Rebaking…" }
        return "Rebake"
    }

    /// Worn-chip quick actions (Android sheet -> mac popover):
    /// Edit in Body Shape Studio only for Shape; Take Off only
    /// for non-mandatory slots; required body parts explain
    /// themselves instead of offering removal.
    struct ChipActions: Equatable {
        var slotLine: String
        var bomBadge: Bool
        var permissionLine: String
        var requiredBodyPartLine: String?
        var canEditInShapeStudio: Bool
        var canTakeOff: Bool
    }

    static func chipActions(
        slotLabel: String, isShape: Bool, isMandatory: Bool,
        isBomLayer: Bool, canModify: Bool
    ) -> ChipActions {
        ChipActions(
            slotLine: "Slot: \(slotLabel)",
            bomBadge: isBomLayer,
            permissionLine: canModify ? "Modifiable" : "No-modify permission",
            requiredBodyPartLine: isMandatory
                ? "Required body part — wear a replacement to change this slot." : nil,
            canEditInShapeStudio: isShape,
            canTakeOff: !isMandatory)
    }

    // Save-as-New dialog copy (strings_settings.xml PR #304);
    // mac: Return = Save & Wear, Escape = Close.
    static let saveAsNewTitle = "Save as New Shape"
    static let saveAsNewDescription =
        "Creates a new modifiable Shape wearable in Body Parts, wears it, and requests a Server-Side Appearance bake."
    static let saveAsNewConfirm = "Save & Wear"
}
