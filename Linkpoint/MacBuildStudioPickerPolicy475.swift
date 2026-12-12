import Foundation

// Mirror cycle 475 (macOS) — Android PR #306 merge 4fba852f
// "Build Studio inventory asset picker and transactional
// batch PBR commits" (8 files +1501/-175), as ONE bounded
// contract/policy chunk: the pure logic only. Credited
// existing mac code (not duplicated): MacInventoryState
// children/resolveItem/effectiveAssetType/navigationPathTo
// + MacInventoryVisibleEntries (cycle 420), MacMaterialEditor
// state/face-state/blank-material sentinel, IMG_BLANK
// (MacPredictiveTexturePreloader), inventory tabs policy
// (cycle 473). This file adds only the PR #306 gap:
// resolved face count, face-target/inspection resolution,
// picker default-folder/filter/asset resolution, batch
// commit planning, commit-outcome rollback, typed status,
// strict required-UUID parsing.
//
// macOS translation (DIFFERENT PARAMETERS RULE): the picker
// is a resizable desktop sheet / auxiliary window with a
// sidebar folder tree, breadcrumb path control, search
// field (Cmd-F), Up (Cmd-Up) / Refresh (Cmd-R) menu-bar +
// toolbar intents, keyboard selection (arrows/Return/Escape)
// — never Android's ModalBottomSheet or 48dp touch targets.
// Face selection is a pop-up button / segmented control in
// a multi-window Build Studio inspector. No wire behaviour
// is invented: the batch plan stops at the shell boundary;
// the single ModifyMaterialParams POST is base/session-owed.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

// MARK: - Typed status (Android BuildStudioStatus)

public struct MacBuildStudioStatus475: Equatable {
    public let message: String
    public let isError: Bool
    public init(message: String, isError: Bool = false) {
        self.message = message
        self.isError = isError
    }
}

// MARK: - Face-count resolution (Android SimObject.resolvedFaceCount)

public enum MacSculptKind475: Equatable {
    case sculpt
    case mesh
    case parametric
}

public enum MacFaceCount475 {
    /// Android `SimObject.DEFAULT_MAX_FACES`.
    public static let defaultMaxFaces = 8

    /// Exact Android precedence: positive decoded mesh count
    /// wins; sculpt = 1; mesh without geometry infers from
    /// material-id count / highest explicit texture face,
    /// else 8; parametric uses the host prim-volume face
    /// count (Android `PrimVolume.build(params, detail: 4)`),
    /// clamped to at least 1.
    public static func resolvedFaceCount(
        meshFaceCount: Int? = nil,
        sculptKind: MacSculptKind475,
        materialIdCount: Int = 0,
        explicitTextureFaces: [Int] = [],
        parametricFaceCount: Int = 0
    ) -> Int {
        if let meshFaceCount, meshFaceCount > 0 { return meshFaceCount }
        switch sculptKind {
        case .sculpt:
            return 1
        case .mesh:
            let explicitMax = (explicitTextureFaces.max() ?? -1) + 1
            let inferred = max(materialIdCount, explicitMax)
            return inferred > 0 ? inferred : defaultMaxFaces
        case .parametric:
            return max(parametricFaceCount, 1)
        }
    }

    /// Android `resolveTargetFaces`: negative = all faces in
    /// `0..<count`; otherwise the single face clamped into
    /// range. (Clamp-not-reject is Android's exact behaviour,
    /// kept for parity and flagged in the cycle doc.)
    public static func resolveTargetFaces(
        faceIndex: Int, faceCount: Int = defaultMaxFaces
    ) -> [Int] {
        let count = max(faceCount, 1)
        if faceIndex < 0 { return Array(0..<count) }
        return [min(max(faceIndex, 0), count - 1)]
    }

    /// Android `resolveInspectionFaceIndex`: explicit face
    /// clamped; "all faces" prefers the first face with a
    /// non-nil material id inside the resolved count, else 0.
    public static func resolveInspectionFaceIndex(
        faceIndex: Int, materialIds: [String],
        faceCount: Int = defaultMaxFaces
    ) -> Int {
        let count = max(faceCount, 1)
        if faceIndex >= 0 { return min(max(faceIndex, 0), count - 1) }
        let nilId = MacInventoryItem.nullUuid
        if let first = materialIds.firstIndex(where: {
            $0.lowercased() != nilId
        }), first < count {
            return first
        }
        return 0
    }

    /// Android `formatTargetFaceLabel`.
    public static func formatTargetFaceLabel(
        faceIndex: Int, faceCount: Int? = nil
    ) -> String {
        if faceIndex >= 0 { return "Face F\(faceIndex)" }
        if let faceCount, faceCount > 0 {
            return "All Faces (\(faceCount) \(faceCount == 1 ? "face" : "faces"))"
        }
        return "All Faces"
    }
}

// MARK: - Inventory asset picker (Android BuildStudioTextureLogic)

public enum MacInventoryAssetPicker475 {
    /// Android `InventoryActionLogic.ASSET_TEXTURE` /
    /// `ASSET_MATERIAL` / `ASSET_LINK`.
    public static let assetTexture = 0
    public static let assetMaterial = 57
    public static let assetLink = 24
    /// Official IMG_BLANK (Android `FaceAppearance.BLANK_ID`).
    public static let blankTextureId =
        "5748decc-f629-461c-9a36-a35a221fe21f"

    /// Android `defaultFolderIdForAssetType`: system folder
    /// whose typeDefault matches, else root.
    public static func defaultFolderId(
        state: MacInventoryState, assetType: Int
    ) -> String? {
        state.folders.values.first { $0.typeDefault == assetType }?.id
            ?? state.rootId
    }

    /// Android `resolvePickerAssetId`: unwrap AT_LINK via the
    /// credited resolveItem; unresolved link or nil asset = nil.
    public static func resolvePickerAssetId(
        state: MacInventoryState, item: MacInventoryItem
    ) -> String? {
        let resolved = state.resolveItem(item)
        if resolved.assetType == assetLink { return nil }
        guard let assetId = resolved.assetId,
              assetId.lowercased() != MacInventoryItem.nullUuid
        else { return nil }
        return assetId
    }

    /// Android `filterPickerEntries`: blank query = direct
    /// child folders + matching items in the current folder;
    /// non-blank = global loaded-inventory search by name or
    /// description, no folders. Items must match the asset
    /// type (effective, link-aware) and resolve to a real
    /// asset id; sorted by lowercased name. One deliberate
    /// divergence: results are deduped by item id (Android's
    /// flatten can repeat an item listed under two folders).
    public static func filterPickerEntries(
        state: MacInventoryState, currentFolderId: String,
        assetType: Int, query: String
    ) -> MacInventoryVisibleEntries {
        func matches(_ item: MacInventoryItem) -> Bool {
            state.effectiveAssetType(item) == assetType
                && resolvePickerAssetId(state: state, item: item) != nil
        }
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            return MacInventoryVisibleEntries(
                isGlobalSearch: false,
                folders: state.children(currentFolderId),
                items: (state.items[currentFolderId] ?? [])
                    .filter(matches)
                    .sorted { $0.name.lowercased() < $1.name.lowercased() })
        }
        let needle = trimmed.lowercased()
        var seen = Set<String>()
        let items = state.items.values.flatMap { $0 }
            .filter(matches)
            .filter {
                $0.name.lowercased().contains(needle)
                    || $0.description.lowercased().contains(needle)
            }
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.name.lowercased() < $1.name.lowercased() }
        return MacInventoryVisibleEntries(
            isGlobalSearch: true, folders: [], items: items)
    }

    /// Android `resolveAssetDisplayName`.
    public static func resolveAssetDisplayName(
        state: MacInventoryState, assetId: String?
    ) -> String? {
        guard let assetId,
              assetId.lowercased() != MacInventoryItem.nullUuid
        else { return nil }
        if assetId.lowercased() == blankTextureId {
            return "Blank Texture"
        }
        for list in state.items.values {
            for item in list
            where resolvePickerAssetId(state: state, item: item)?
                .lowercased() == assetId.lowercased() {
                return item.name.isEmpty ? nil : item.name
            }
        }
        return nil
    }

    /// Breadcrumb folder ids root-to-current, cycle-safe —
    /// credited navigationPathTo (root excluded, as Android's
    /// breadcrumb path); host renders names from folders.
    public static func breadcrumbFolderIds(
        state: MacInventoryState, folderId: String
    ) -> [String] {
        state.navigationPathTo(folderId)
    }
}

// MARK: - Batch PBR commit (Android commitFacesMaterialEdit)

public enum MacBatchMaterialCommit475 {
    /// Android cap name, unchanged on the wire.
    public static let modifyMaterialParamsCap = "ModifyMaterialParams"

    public enum Plan: Equatable {
        /// Another commit is in flight (Android returns false).
        case blockedInFlight
        /// No distinct non-negative sides (Android false).
        case noValidSides
        /// Queue these sides, then exactly ONE flush POST.
        case ready(sides: [Int])
    }

    /// Exact Android side filtering: non-negative, distinct,
    /// first-seen order; in-flight blocks before filtering.
    /// Host then queues each side into the material writer
    /// and flushes once; if nothing queued, Android returns
    /// false without flushing — `resolveQueued` pins that.
    public static func plan(sides: [Int], inFlight: Bool) -> Plan {
        if inFlight { return .blockedInFlight }
        var seen = Set<Int>()
        let valid = sides.filter { $0 >= 0 && seen.insert($0).inserted }
        return valid.isEmpty ? .noValidSides : .ready(sides: valid)
    }

    /// True only when at least one side actually queued —
    /// the single flush happens iff this is true.
    public static func shouldFlush(queuedSides: [Int]) -> Bool {
        !queuedSides.isEmpty
    }

    /// Android `resolvePbrCommitOutcome`: optimistic next
    /// state kept on simulator confirmation, previous state
    /// restored (rollback) on failure. Generic over the
    /// host editor-state type.
    public static func resolveOutcome<State>(
        previous: State, next: State, succeeded: Bool
    ) -> State {
        succeeded ? next : previous
    }
}

// MARK: - Strict required UUID (Android parseRequiredUuid)

public enum MacRequiredUuid475 {
    /// Trim; blank or malformed = nil. Used for Legacy
    /// texture UUID and base-material UUID fields alike
    /// (PR #306 extended it to the Legacy field).
    public static func parse(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty,
              UUID(uuidString: trimmed) != nil else { return nil }
        return trimmed.lowercased()
    }
}
