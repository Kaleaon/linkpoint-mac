import Foundation

// Mirror cycle 475 (macOS) — pinned vectors for PR #306
// Build Studio picker / batch PBR policy. Pure values; the
// future XCTest target asserts these on a Mac.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacBuildStudioPickerPolicy475TestVectors {
    static func pinnedVectors475() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias F = MacFaceCount475
        typealias P = MacInventoryAssetPicker475
        typealias B = MacBatchMaterialCommit475
        let nilId = MacInventoryItem.nullUuid

        // Face-count precedence.
        check("mesh-decoded-wins",
              F.resolvedFaceCount(meshFaceCount: 12, sculptKind: .sculpt) == 12)
        check("mesh-nonpositive-ignored",
              F.resolvedFaceCount(meshFaceCount: 0, sculptKind: .sculpt) == 1)
        check("sculpt-one",
              F.resolvedFaceCount(sculptKind: .sculpt) == 1)
        check("mesh-inferred-materials",
              F.resolvedFaceCount(sculptKind: .mesh, materialIdCount: 5) == 5)
        check("mesh-inferred-explicit",
              F.resolvedFaceCount(sculptKind: .mesh, materialIdCount: 2,
                                  explicitTextureFaces: [0, 6]) == 7)
        check("mesh-unknown-default-8",
              F.resolvedFaceCount(sculptKind: .mesh) == 8)
        check("parametric-exact",
              F.resolvedFaceCount(sculptKind: .parametric,
                                  parametricFaceCount: 6) == 6)
        check("parametric-clamp-1",
              F.resolvedFaceCount(sculptKind: .parametric,
                                  parametricFaceCount: 0) == 1)

        // Target / inspection faces.
        check("target-all", F.resolveTargetFaces(faceIndex: -1, faceCount: 3) == [0, 1, 2])
        check("target-single", F.resolveTargetFaces(faceIndex: 2, faceCount: 3) == [2])
        check("target-clamp", F.resolveTargetFaces(faceIndex: 9, faceCount: 3) == [2])
        check("target-count-floor", F.resolveTargetFaces(faceIndex: -1, faceCount: 0) == [0])
        check("inspect-first-assigned",
              F.resolveInspectionFaceIndex(faceIndex: -1,
                  materialIds: [nilId, "aa", "bb"], faceCount: 8) == 1)
        check("inspect-none-zero",
              F.resolveInspectionFaceIndex(faceIndex: -1,
                  materialIds: [nilId, nilId], faceCount: 8) == 0)
        check("inspect-beyond-count-zero",
              F.resolveInspectionFaceIndex(faceIndex: -1,
                  materialIds: [nilId, nilId, "aa"], faceCount: 2) == 0)
        check("inspect-explicit-clamp",
              F.resolveInspectionFaceIndex(faceIndex: 7,
                  materialIds: [], faceCount: 3) == 2)
        check("label-all-count", F.formatTargetFaceLabel(faceIndex: -1, faceCount: 1) == "All Faces (1 face)")
        check("label-all-plural", F.formatTargetFaceLabel(faceIndex: -1, faceCount: 8) == "All Faces (8 faces)")
        check("label-all-bare", F.formatTargetFaceLabel(faceIndex: -1) == "All Faces")
        check("label-face", F.formatTargetFaceLabel(faceIndex: 3) == "Face F3")

        // Picker over a small loaded inventory.
        func folder(_ id: String, _ parent: String?, _ name: String,
                    _ type: Int = -1) -> MacInventoryFolder {
            MacInventoryFolder(id: id, parentId: parent, name: name,
                               typeDefault: type, version: 1)
        }
        func item(_ id: String, _ parent: String, _ name: String,
                  _ type: Int, assetId: String?,
                  desc: String = "") -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: parent, name: name,
                             assetType: type, invType: type,
                             description: desc, assetId: assetId)
        }
        let texA = "11111111-1111-1111-1111-111111111111"
        let matA = "22222222-2222-2222-2222-222222222222"
        let folders = [
            folder("root", nil, "My Inventory", 8),
            folder("textures", "root", "Textures", 0),
            folder("materials", "root", "Materials", 57),
            folder("mine", "root", "Mine"),
        ]
        let wood = item("wood", "textures", "Wood", 0, assetId: texA, desc: "oak grain")
        let stone = item("stone", "mine", "Stone", 0, assetId: "33333333-3333-3333-3333-333333333333")
        let pbr = item("pbr", "materials", "Shiny", 57, assetId: matA)
        let broken = item("broken", "textures", "Broken", 0, assetId: nilId)
        let link = item("link", "mine", "Wood link", 24, assetId: "wood")
        let deadLink = item("dead", "mine", "Dead link", 24, assetId: "missing")
        let state = MacInventoryState(
            rootId: "root",
            folders: Dictionary(uniqueKeysWithValues: folders.map { ($0.id, $0) }),
            items: ["textures": [wood, broken], "materials": [pbr],
                    "mine": [stone, link, deadLink]],
            loaded: ["root", "textures", "materials", "mine"])

        check("default-textures", P.defaultFolderId(state: state, assetType: 0) == "textures")
        check("default-materials", P.defaultFolderId(state: state, assetType: 57) == "materials")
        check("default-fallback-root", P.defaultFolderId(state: state, assetType: 7) == "root")
        check("resolve-direct", P.resolvePickerAssetId(state: state, item: wood) == texA)
        check("resolve-link-unwrap", P.resolvePickerAssetId(state: state, item: link) == texA)
        check("resolve-dead-link-nil", P.resolvePickerAssetId(state: state, item: deadLink) == nil)
        check("resolve-nil-asset", P.resolvePickerAssetId(state: state, item: broken) == nil)

        let browse = P.filterPickerEntries(state: state,
            currentFolderId: "textures", assetType: 0, query: "  ")
        check("browse-not-global", !browse.isGlobalSearch)
        check("browse-items-filtered", browse.items.map(\.id) == ["wood"])
        let search = P.filterPickerEntries(state: state,
            currentFolderId: "textures", assetType: 0, query: "OAK")
        check("search-global", search.isGlobalSearch && search.folders.isEmpty)
        check("search-desc-match", search.items.map(\.id) == ["wood"])
        let searchAll = P.filterPickerEntries(state: state,
            currentFolderId: "root", assetType: 0, query: "o")
        check("search-sorted", searchAll.items.map(\.id) == ["stone", "wood", "link"])
        check("display-name", P.resolveAssetDisplayName(state: state, assetId: texA) == "Wood")
        check("display-blank", P.resolveAssetDisplayName(state: state, assetId: P.blankTextureId) == "Blank Texture")
        check("display-nil", P.resolveAssetDisplayName(state: state, assetId: nil) == nil)
        check("breadcrumb", P.breadcrumbFolderIds(state: state, folderId: "mine") == ["mine"])

        // Batch commit planning + rollback.
        check("batch-inflight", B.plan(sides: [0, 1], inFlight: true) == .blockedInFlight)
        check("batch-empty", B.plan(sides: [], inFlight: false) == .noValidSides)
        check("batch-all-negative", B.plan(sides: [-1, -2], inFlight: false) == .noValidSides)
        check("batch-distinct-order",
              B.plan(sides: [2, 0, 2, -1, 0], inFlight: false) == .ready(sides: [2, 0]))
        check("flush-none-queued", !B.shouldFlush(queuedSides: []))
        check("flush-queued", B.shouldFlush(queuedSides: [0]))
        check("rollback-failure",
              B.resolveOutcome(previous: "prev", next: "next", succeeded: false) == "prev")
        check("rollback-success",
              B.resolveOutcome(previous: "prev", next: "next", succeeded: true) == "next")
        check("cap-name", B.modifyMaterialParamsCap == "ModifyMaterialParams")

        // Typed status + strict UUID.
        check("status-default", !MacBuildStudioStatus475(message: "ok").isError)
        check("status-error", MacBuildStudioStatus475(message: "bad", isError: true).isError)
        check("uuid-ok", MacRequiredUuid475.parse("  \(texA.uppercased()) ") == texA)
        check("uuid-blank", MacRequiredUuid475.parse("   ") == nil)
        check("uuid-malformed", MacRequiredUuid475.parse("not-a-uuid") == nil)

        return failures
    }
}
