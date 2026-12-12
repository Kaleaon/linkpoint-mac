import Foundation

// MARK: - AISv3 inventory mutations and item actions (PR #15)
//
// The macOS shell-side piece of Android PR #15 ("feat(inventory):
// wire AISv3 inventory mutations and item actions in InventoryScreen"),
// merged on Linkpoint-Android main as e2a91ee2 (parents 03109733 +
// 8c7f03f7, merged 2026-12-03T01:27:39Z; 20 files, +2961/−418 — the
// file list was verified against the merge diff e2a91ee2 vs first
// parent 03109733, never from the PR summary alone; durable trunk
// copies at ref e2a91ee2 in hidden_files/c83-ref-android/).
//
// PR #15's CORE half lives mostly in the ANDROID TRUNK core, not in
// linkpoint-base commonMain — and, unlike PR #5, the base ALREADY
// has most of it (verified read-only in base-seed; base-seed is
// NOT written this cycle — U-67 in flight, Session 2 flag blocks
// base-seed ops). What this file does NOT transliterate, because
// the base already exposes it and the adapter calls it directly:
//   * Caps WANTED already lists "InventoryAPIv3" (base Caps.kt:35).
//   * `Http.request(method:url:body:contentType:headers:timeoutMs:)`
//     already exists (base net/Http.kt:71, U-22) with GET/POST
//     default routing; the platform actuals override it. On macOS
//     the NSURLSession actual (base appleMain
//     HttpNSURLSession.kt) sets `HTTPMethod = method` verbatim,
//     so PATCH / MOVE / COPY work natively — no raw-socket
//     fallback is needed on this platform (the trunk's
//     UrlConnectionHttp raw-socket path exists only because
//     HttpURLConnection rejects those verbs; see D83-4).
//   * `HttpAisTransport` already maps 405/501 to
//     `AisCapabilityUnavailableException` and other non-2xx to
//     `AisHttpException` (base inventory/AisClient.kt:154-192),
//     with the same message the trunk's new transport carries,
//     and maps `UnsupportedOperationException` from a platform
//     Http to 501 — the verb is unavailable on that platform.
//   * `InventoryRepository` already routes AIS-first with UDP
//     fallback (`routed` / `routedIdempotent`, base
//     inventory/InventoryRepository.kt:48-70), with
//     renameItem/renameFolder via generic PATCH
//     (`updateItem`/`updateCategory`), moveItem/moveFolder always
//     UDP (rule 4), and copyCategory via AIS COPY.
//   * `UdpInventoryDataSource` already dispatches real packets
//     (base inventory/UdpInventoryDataSource.kt:31-160).
//   * `ViewerSession` already exposes the mutation verbs the
//     adapter calls (base ViewerSession.kt — pins in
//     MacInventorySessionAdapter.swift).
// What the trunk adds that the base does NOT have is recorded as
// base follow-ups in docs/INVENTORY-MUTATIONS-ACTIONS-MACOS.md
// (F83-B1–F83-B6), and the shell-local translations in this file
// are the parts the trunk puts in its SHELL (InventoryActionLogic)
// or in trunk-core models the base never carried (the
// InventoryState helpers). Nothing here re-implements base wire
// behaviour in Swift: shared behaviour travels via linkpoint-base.
//
// macOS parameters (DIFFERENT PARAMETERS RULE, Joe Nov 30): the
// inventory workspace is a desktop window, not phone tabs — a
// resizable window with a folder source list and a contents
// detail list, keyboard-first (⌘F search, Return to open,
// Delete moves to Trash, ⌘N new folder, Escape dismisses),
// right-click context menus instead of a bottom sheet, dialogs
// instead of sheets for rename / move / create, and a menu-bar
// Window entry. Nothing here is copied from the iOS leg; iOS
// work goes only to Kaleaon/Linkpoint-Apple.
//
// FIRST XCODE BUILD: this file is pure Foundation (no
// LinkpointBase import) and has no Xcode-only surface. The adapter
// (`MacInventorySessionAdapter.swift`) carries the framework
// pins. No live inventory leg exists from this code (needs a live
// session + a grid that offers InventoryAPIv3 or UDP inventory —
// Joe-gated); the vectors file checks the pure logic against the
// trunk's InventoryActionLogicTest + NotecardParserTest contracts.

// MARK: - Capability + verb pins (trunk Caps.kt / Http.kt, merge e2a91ee2)

/// The capability the session negotiates for AISv3 (trunk Caps.kt
/// WANTED, merge e2a91ee2 — base Caps.kt:35 already lists it, so
/// the shell never negotiates it itself; the pin is the record).
public let macInventoryApiV3CapName = "InventoryAPIv3"

/// The WebDAV verbs AISv3 speaks (trunk Http.kt `request` +
/// OkHttpViewerHttp.kt, merge e2a91ee2). On macOS the NSURLSession
/// actual sends all five natively (D83-4); the list is the
/// contract the adapter's verb checks pin against.
public let macAisWebDavVerbs: [String] = ["POST", "DELETE", "PATCH", "MOVE", "COPY"]

/// The AIS3 HTTP timeout the base uses (llaisapi.cpp's
/// HTTP_TIMEOUT — base inventory/AisClient.kt:151). The shell
/// never sets its own timeout for AIS calls.
public let macAisHttpTimeoutMs = 180_000

// MARK: - Folder type defaults + name rule (trunk Models.kt / ViewerSession.kt)

/// Trash system folder (`FT_TRASH = 14`, trunk Models.kt).
public let macTrashTypeDefault = 14

/// Lost and Found system folder (`FT_LOST_AND_FOUND = 16`).
/// The trunk's purge allows emptying Trash (14) and Lost and
/// Found (16) even though both are protected system folders
/// (ViewerSession.kt `purgeInventoryFolderAsync`).
public let macLostAndFoundTypeDefault = 16

/// Maximum inventory name length the trunk enforces on create /
/// rename / move-with-rename (ViewerSession.kt: `take(63)`).
public let macInventoryNameMaxLength = 63

/// The name the trunk substitutes for a blank folder name
/// (ViewerSession.kt `createInventoryFolderAsync`).
public let macInventoryBlankFolderName = "New Folder"

// MARK: - Asset types (trunk InventoryActionLogic.kt:16-21)

/// Second Life asset types the inventory workspace labels
/// (trunk `InventoryActionLogic` constants, merge e2a91ee2).
public enum MacInventoryAssetType {
    public static let texture = 0
    public static let sound = 1
    public static let callingCard = 2
    public static let landmark = 3
    public static let clothing = 5
    public static let object = 6
    public static let notecard = 7
    public static let script = 10
    public static let bodyPart = 13
    public static let animation = 20
    public static let gesture = 21
    /// Inventory link (`AT_LINK = 24`, cycle 420).
    public static let link = 24
    /// Inventory folder link (`AT_LINK_FOLDER = 25`, cycle 420).
    public static let linkFolder = 25
    public static let mesh = 49
    public static let settings = 56
    /// Material (LLAssetType `AT_MATERIAL = 57` — the PBR
    /// material asset; the pc slice's TEXTURES tab family is
    /// texture (0) + material (57)).
    public static let material = 57
}

/// The viewer asset-type label for an inventory asset type
/// (trunk `InventoryActionLogic.assetTypeLabel`, merge e2a91ee2).
/// Verbatim table — the shell never invents a label.
///
/// D83-1: the trunk carries TWO label tables that disagree on
/// capitalisation — this one ("Calling card", "Body part") and
/// the offers table ("Calling Card", "Body Part", trunk
/// Models.kt:201, ported in MacGroupChat.swift as
/// `macAssetTypeLabelFor`). Inventory rows use THIS table; the
/// offers table stays the offers table. Do not "fix" either by
/// unifying them — the trunk's own tests pin both spellings.
public func macInventoryAssetTypeLabel(_ type: Int) -> String {
    switch type {
    case 0: return "Texture"
    case 1: return "Sound"
    case 2: return "Calling card"
    case MacInventoryAssetType.landmark: return "Landmark"
    case MacInventoryAssetType.clothing: return "Clothing"
    case MacInventoryAssetType.object: return "Object"
    case MacInventoryAssetType.notecard: return "Notecard"
    case 10: return "Script"
    case MacInventoryAssetType.bodyPart: return "Body part"
    case 20: return "Animation"
    case MacInventoryAssetType.gesture: return "Gesture"
    case MacInventoryAssetType.link: return "Link"
    case MacInventoryAssetType.linkFolder: return "Folder link"
    case 49: return "Mesh"
    case 56: return "Settings"
    case MacInventoryAssetType.material: return "Material"
    default: return "Item (\(type))"
    }
}

// MARK: - Shell-local inventory models (base shapes, shell ids)
//
// The base exports `InventoryFolder` / `InventoryItem` /
// `InventoryState` (base model/InventoryFolder.kt,
// model/Models.kt:114-145) with `Uuid` ids. The shell keeps its
// own value types keyed by canonical UUID strings (the
// group-chat precedent: ids are strings, the adapter maps
// `LinkpointBase.Uuid` via `.description` and parses back with
// `Uuid.parse(text:)`). The adapter is the only place that
// touches the base types.

/// One inventory folder, as the shell presents it (base
/// `InventoryFolder`: id, parentId, name, typeDefault, version).
public struct MacInventoryFolder: Equatable, Hashable, Identifiable {
    public let id: String
    public let parentId: String?
    public let name: String
    public let typeDefault: Int
    public let version: Int

    public init(id: String, parentId: String?, name: String, typeDefault: Int, version: Int) {
        self.id = id
        self.parentId = parentId
        self.name = name
        self.typeDefault = typeDefault
        self.version = version
    }

    /// System root and default-typed folders (`typeDefault != -1`)
    /// cannot be renamed, moved, or deleted (trunk Models.kt
    /// `InventoryFolder.isProtectedDefault`, merge e2a91ee2).
    public var isProtectedDefault: Bool { typeDefault != -1 }
}

/// One inventory item, as the shell presents it (base
/// `InventoryItem`, model/Models.kt:114 — id, parentId, name,
/// assetType, invType, description, assetId).
public struct MacInventoryItem: Equatable, Hashable, Identifiable {
    public let id: String
    public let parentId: String
    public let name: String
    public let assetType: Int
    public let invType: Int
    public let description: String
    public let assetId: String?
    /// Inventory flags; low byte is the wearable slot for
    /// clothing (5) / body part (13) (Android `flags`, cycle
    /// 420). Defaults 0 until the base item exposes flags.
    public let flags: Int
    // Mirror cycle 461 (Android PR #117A, c99b1162): authentic
    // inventory metadata. Defaults are Android's exactly, so
    // every pre-461 constructor call keeps its meaning.
    public let creatorId: String
    public let ownerId: String
    public let lastOwnerId: String
    public let groupId: String
    public let groupOwned: Bool
    public let baseMask: UInt32
    public let ownerMask: UInt32
    public let groupMask: UInt32
    public let everyoneMask: UInt32
    public let nextOwnerMask: UInt32
    public let saleType: Int
    public let salePrice: Int
    public let creationDate: Int32
    public let crc32: UInt32

    public static let nullUuid = "00000000-0000-0000-0000-000000000000"

    public init(id: String, parentId: String, name: String, assetType: Int, invType: Int, description: String, assetId: String?, flags: Int = 0,
                creatorId: String = MacInventoryItem.nullUuid,
                ownerId: String = MacInventoryItem.nullUuid,
                lastOwnerId: String = MacInventoryItem.nullUuid,
                groupId: String = MacInventoryItem.nullUuid,
                groupOwned: Bool = false,
                baseMask: UInt32 = 0x7FFFFFFF,
                ownerMask: UInt32 = 0x7FFFFFFF,
                groupMask: UInt32 = 0,
                everyoneMask: UInt32 = 0,
                nextOwnerMask: UInt32 = 0x7FFFFFFF,
                saleType: Int = 0, salePrice: Int = 0,
                creationDate: Int32 = 0, crc32: UInt32 = 0) {
        self.id = id
        self.parentId = parentId
        self.name = name
        self.assetType = assetType
        self.invType = invType
        self.description = description
        self.assetId = assetId
        self.flags = flags
        self.creatorId = creatorId
        self.ownerId = ownerId
        self.lastOwnerId = lastOwnerId
        self.groupId = groupId
        self.groupOwned = groupOwned
        self.baseMask = baseMask
        self.ownerMask = ownerMask
        self.groupMask = groupMask
        self.everyoneMask = everyoneMask
        self.nextOwnerMask = nextOwnerMask
        self.saleType = saleType
        self.salePrice = salePrice
        self.creationDate = creationDate
        self.crc32 = crc32
    }

    /// True for `AT_LINK` (24) or `AT_LINK_FOLDER` (25).
    public var isLink: Bool { assetType == 24 || assetType == 25 }

    /// Authentic CRC32 for UDP messages (`RezObject` /
    /// `UpdateCreateInventoryItem`), computed per
    /// `LLInventoryItem::getCRC32()` when `crc32` is 0
    /// (Android `effectiveCrc32`).
    public var effectiveCrc32: UInt32 {
        crc32 != 0 ? crc32 : computeCrc32()
    }

    public func computeCrc32() -> UInt32 {
        MacInventoryItem.computeCrc32(
            itemId: id, parentId: parentId, creatorId: creatorId,
            ownerId: ownerId, lastOwnerId: lastOwnerId,
            groupId: groupId, baseMask: baseMask,
            ownerMask: ownerMask, everyoneMask: everyoneMask,
            groupMask: groupMask, nextOwnerMask: nextOwnerMask,
            assetId: assetId ?? MacInventoryItem.nullUuid,
            assetType: assetType, invType: invType, flags: flags,
            salePrice: salePrice, saleType: saleType,
            creationDate: creationDate)
    }

    /// `LLUUID::getCRC32()`: sum of the four little-endian U32
    /// words of the 16-byte big-endian UUID array. Shell ids
    /// are canonical UUID strings; a non-canonical string
    /// contributes 0 (Android's typed UUID cannot be invalid).
    static func uuidCrc32(_ id: String) -> UInt32 {
        let hex = id.filter { $0 != "-" }
        guard hex.count == 32 else { return 0 }
        var bytes: [UInt8] = []
        var idx = hex.startIndex
        while idx < hex.endIndex {
            let next = hex.index(idx, offsetBy: 2)
            guard let byte = UInt8(hex[idx..<next], radix: 16)
            else { return 0 }
            bytes.append(byte)
            idx = next
        }
        var sum: UInt32 = 0
        for word in 0..<4 {
            var value: UInt32 = 0
            for i in 0..<4 {
                value |= UInt32(bytes[word * 4 + i]) << (i * 8)
            }
            sum = sum &+ value
        }
        return sum
    }

    /// Pure implementation of `LLInventoryItem::getCRC32()`
    /// (`llinventory.cpp`), Android PR #117A verbatim —
    /// including everyoneMask summed before groupMask and the
    /// saleType multiplier 0x07073096 on the low byte only.
    public static func computeCrc32(
        itemId: String, parentId: String, creatorId: String,
        ownerId: String, lastOwnerId: String, groupId: String,
        baseMask: UInt32, ownerMask: UInt32,
        everyoneMask: UInt32, groupMask: UInt32,
        nextOwnerMask: UInt32, assetId: String,
        assetType: Int, invType: Int, flags: Int,
        salePrice: Int, saleType: Int,
        creationDate: Int32
    ) -> UInt32 {
        var crc: UInt32 = 0
        for id in [itemId, parentId, creatorId, ownerId,
                   lastOwnerId, groupId] {
            crc = crc &+ uuidCrc32(id)
        }
        crc = crc &+ baseMask
        crc = crc &+ ownerMask
        crc = crc &+ everyoneMask
        crc = crc &+ groupMask
        crc = crc &+ nextOwnerMask
        crc = crc &+ uuidCrc32(assetId)
        crc = crc &+ UInt32(bitPattern: Int32(truncatingIfNeeded: assetType))
        crc = crc &+ UInt32(bitPattern: Int32(truncatingIfNeeded: invType))
        crc = crc &+ UInt32(bitPattern: Int32(truncatingIfNeeded: flags))
        crc = crc &+ UInt32(bitPattern: Int32(truncatingIfNeeded: salePrice))
        crc = crc &+ (UInt32(saleType & 0xFF) &* 0x07073096)
        crc = crc &+ UInt32(bitPattern: creationDate)
        return crc
    }

    /// Wearable slot from `flags & 0xFF` for clothing/body part.
    public var wearableType: MacWearableType? {
        (assetType == 5 || assetType == 13) ? MacWearableType.fromCode(flags & 0xFF) : nil
    }
}

/// The resident's inventory as far as it has been fetched (base
/// `InventoryState`, model/Models.kt:137 — rootId, folders,
/// items, loaded). The trunk's PR #15 helpers live here as
/// methods; the base's `InventoryState` carries only `children`
/// (F83-B1 asks the base to carry the rest).
public struct MacInventoryState: Equatable {
    public let rootId: String?
    public let folders: [String: MacInventoryFolder]
    public let items: [String: [MacInventoryItem]]
    public let loaded: Set<String>

    public init(rootId: String? = nil, folders: [String: MacInventoryFolder] = [:], items: [String: [MacInventoryItem]] = [:], loaded: Set<String> = []) {
        self.rootId = rootId
        self.folders = folders
        self.items = items
        self.loaded = loaded
    }

    public func children(_ folder: String) -> [MacInventoryFolder] {
        folders.values.filter { $0.parentId == folder }.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    /// Returns the Trash system folder (`FT_TRASH = 14`), if
    /// present in the folder skeleton (trunk Models.kt).
    public func trashFolderId() -> String? {
        folders.values.first { $0.typeDefault == macTrashTypeDefault }?.id
    }

    /// True when [folderId] is the root folder or carries a
    /// protected system `typeDefault != -1` (trunk Models.kt).
    public func isProtectedFolder(_ folderId: String) -> Bool {
        if folderId == rootId { return true }
        guard let folder = folders[folderId] else { return false }
        return folder.isProtectedDefault
    }

    /// Cycle-safe check returning true when [folderOrAncestorId]
    /// equals [ancestorId] or lies inside [ancestorId]'s subtree
    /// (trunk Models.kt).
    public func isInSubtree(_ folderOrAncestorId: String, _ ancestorId: String) -> Bool {
        var cur: String? = folderOrAncestorId
        var visited = Set<String>()
        while let c = cur, visited.insert(c).inserted {
            if c == ancestorId { return true }
            cur = folders[c]?.parentId
        }
        return false
    }

    /// True when [item] resides directly in Trash or inside a
    /// subfolder under Trash (trunk Models.kt).
    public func isItemInTrash(_ item: MacInventoryItem) -> Bool {
        guard let trash = trashFolderId() else { return false }
        return isInSubtree(item.parentId, trash)
    }

    /// True when [folderId] is inside Trash (strictly below the
    /// Trash root itself) (trunk Models.kt).
    public func isFolderInTrash(_ folderId: String) -> Bool {
        guard let trash = trashFolderId() else { return false }
        return folderId != trash && isInSubtree(folderId, trash)
    }

    /// Collects [folderId] and all loaded/known descendant folder
    /// ids recursively (trunk Models.kt).
    public func subtreeFolderIds(_ folderId: String) -> Set<String> {
        var result = Set<String>()
        var queue = [folderId]
        while !queue.isEmpty {
            let current = queue.removeFirst()
            if !result.insert(current).inserted { continue }
            for f in folders.values where f.parentId == current && !result.contains(f.id) {
                queue.append(f.id)
            }
        }
        return result
    }

    /// True when [folderId] itself or any folder below it holds a
    /// loaded item matching [predicate] (the folder-survival test
    /// for the filter tabs: a folder shows under a tab only when
    /// something matchable sits on its path — the pc tree rule,
    /// `filterInventoryTreeByTab`, flattened for the shell's
    /// folder + item lists).
    public func subtreeHasItem(_ folderId: String, where predicate: (MacInventoryItem) -> Bool) -> Bool {
        var queue = [folderId]
        var visited = Set<String>()
        while !queue.isEmpty {
            let current = queue.removeFirst()
            if !visited.insert(current).inserted { continue }
            if (items[current] ?? []).contains(where: predicate) { return true }
            for f in folders.values where f.parentId == current && !visited.contains(f.id) {
                queue.append(f.id)
            }
        }
        return false
    }

    /// Human-readable `/` path for [folderId] (e.g. `My Inventory
    /// / Notecards`) (trunk Models.kt).
    public func folderBreadcrumb(_ folderId: String) -> String {
        var segments: [String] = []
        var cur: String? = folderId
        var visited = Set<String>()
        while let c = cur, visited.insert(c).inserted {
            guard let f = folders[c] else { break }
            segments.append(f.name.isEmpty ? "Folder" : f.name)
            if c == rootId { break }
            cur = f.parentId
        }
        if segments.isEmpty { return "—" }
        return segments.reversed().joined(separator: " / ")
    }

    /// Navigation path from immediately below [rootId] down to
    /// [folderId], suitable for UI `path` state (trunk Models.kt).
    public func navigationPathTo(_ folderId: String) -> [String] {
        if folderId == rootId { return [] }
        var chain: [String] = []
        var cur: String? = folderId
        var visited = Set<String>()
        while let c = cur, c != rootId, visited.insert(c).inserted {
            guard let f = folders[c] else { break }
            chain.append(f.id)
            cur = f.parentId
        }
        return chain.reversed()
    }

    /// Searches across all known folders (excluding [rootId]
    /// itself) matching [query] case-insensitively (trunk
    /// Models.kt).
    public func searchFolders(_ query: String) -> [MacInventoryFolder] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return [] }
        return folders.values
            .filter { $0.id != rootId && $0.name.range(of: q, options: .caseInsensitive) != nil }
            .sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    /// Searches across all loaded items in all loaded folders
    /// matching [query] by name or description (trunk Models.kt).
    public func searchItems(_ query: String) -> [MacInventoryItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return [] }
        var seen = Set<String>()
        var matches: [MacInventoryItem] = []
        for folderItems in items.values {
            for item in folderItems {
                let hit = item.name.range(of: q, options: .caseInsensitive) != nil
                    || item.description.range(of: q, options: .caseInsensitive) != nil
                if hit && seen.insert(item.id).inserted {
                    matches.append(item)
                }
            }
        }
        return matches.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    /// Eligible destination folders when moving an item or folder:
    /// excludes Trash and its descendants (use "Move to Trash"
    /// explicitly for trashing), and when moving [movingFolderId],
    /// excludes that folder and its descendants to prevent cycles
    /// (trunk Models.kt).
    public func eligibleMoveTargets(movingFolderId: String? = nil) -> [MacInventoryFolder] {
        let trash = trashFolderId()
        return folders.values
            .filter { candidate in
                let notTrash = trash == nil || !isInSubtree(candidate.id, trash!)
                let notSelfOrDescendant = movingFolderId == nil || !isInSubtree(candidate.id, movingFolderId!)
                return notTrash && notSelfOrDescendant
            }
            .sorted {
                let aRoot = $0.id == rootId ? 0 : 1
                let bRoot = $1.id == rootId ? 0 : 1
                if aRoot != bRoot { return aRoot < bRoot }
                return folderBreadcrumb($0.id).lowercased() < folderBreadcrumb($1.id).lowercased()
            }
    }
}

// MARK: - Inventory consistency — Android PR #22 (cycle 179)
//
// Mirror of Android PR #22 ("Fix inventory consistency and
// mutations", b8257bad + merge e70ddb41, v2.0.0.96 LIVE), the
// fetch-filing half, translated to the shell's own inventory
// state model. The trunk's rules live in trunk core
// (ViewerSession.kt fetchInventoryFolder / createInventoryFolder,
// UdpInventoryDataSource.kt, AisClient.kt); the base has NOT
// landed them (base-seed read, HEAD c7a163f — see the spec
// doc): base ViewerSession.fetchInventoryFolder still parses
// leniently (mapNotNull skips) and never purges stale
// descendants, base AisClient.createFolder throws on a missing
// id but never checks it against the parent, and base
// UdpInventoryDataSource has no copyFolder verb at all. So the
// shell pins the rules on its own state here — the pure
// transition a refresh files, the Aurora-style type-name tables
// the trunk's strict parser uses, and the strict-UUID gate —
// and the adapter enforces the two rules it can check at its
// own layer (createFolder's returned id != parent; fetch
// failures surface instead of vanishing). The live leg (base
// landing F179-B1/B2, then the adapter's refresh path filing
// through this function) is a base follow-up, not this cycle's
// work — U-67 is in flight and base-seed is read-only here.
// Nothing here re-implements base wire behaviour: shared
// behaviour travels via linkpoint-base.
//
// RESIDUAL (s462 audit finding 1, NOT copied): the trunk's
// UdpInventoryDataSource.createFolder still returns a fabricated
// "udp-folder-<name>-<parentId>" string when packetSender ==
// null. The base has no such path (its createFolder generates a
// real random Uuid — the UDP contract, client-generated id on
// the wire) and the shell never fabricates an id anywhere: no
// caller may treat a locally-made string as server-assigned.

/// The ways a folder-refresh reply can fail the shell's strict
/// filing (trunk ViewerSession.kt fetchInventoryFolder throws
/// IOException on each of these; the shell throws the matching
/// case instead of silently skipping the record).
public enum MacInventoryRefreshError: Error, Equatable {
    case invalidFolderId(String)
    case invalidItemId(String)
    case childUnderWrongParent(childId: String, parentId: String)
    case missingRequestedFolder(String)
}

/// Parses an inventory type value the way the trunk's strict
/// parser does (ViewerSession.kt `parseInventoryType`,
/// e70ddb41): a number passes through, a string parses as a
/// number first and then as an Aurora-style type name, anything
/// else is -1.
public func macParseInventoryTypeValue(_ value: Any?, nameToType: (String) -> Int) -> Int {
    switch value {
    case let n as Int:
        return n
    case let s as String:
        let trimmed = s.trimmingCharacters(in: .whitespaces)
        if let n = Int(trimmed) { return n }
        return nameToType(trimmed.lowercased())
    default:
        return -1
    }
}

/// The trunk's Aurora-style asset-type name table
/// (ViewerSession.kt `inventoryAssetType`, e70ddb41).
public func macInventoryAssetType(named name: String) -> Int {
    switch name {
    case "texture": return 0
    case "sound": return 1
    case "callcard": return 2
    case "landmark": return 3
    case "clothing": return 5
    case "object": return 6
    case "notecard": return 7
    case "category": return 8
    case "lsltext": return 10
    case "lslbyte": return 11
    case "txtr_tga": return 12
    case "bodypart": return 13
    case "snapshot": return 15
    case "jpeg": return 19
    case "animatn": return 20
    case "gesture": return 21
    case "simstate": return 22
    case "link": return 24
    case "link_f": return 25
    case "mesh": return 49
    case "settings": return 56
    case "material": return 57
    default: return -1
    }
}

/// The trunk's Aurora-style inventory-type name table
/// (ViewerSession.kt `inventoryType`, e70ddb41).
public func macInventoryType(named name: String) -> Int {
    switch name {
    case "texture": return 0
    case "sound": return 1
    case "callcard": return 2
    case "landmark": return 3
    case "object": return 6
    case "notecard": return 7
    case "category": return 8
    case "root": return 9
    case "script": return 10
    case "snapshot": return 15
    case "attach": return 17
    case "wearable": return 18
    case "animation": return 19
    case "gesture": return 20
    case "mesh": return 22
    case "settings": return 25
    case "material": return 26
    default: return -1
    }
}

/// The trunk's fallback from an asset type to its inventory
/// type when the reply carries no usable `inv_type`
/// (ViewerSession.kt `defaultInventoryType`, e70ddb41).
public func macDefaultInventoryType(assetType: Int) -> Int {
    switch assetType {
    case 0, 12: return 0
    case 1, 17: return 1
    case 2, 3, 6, 7: return assetType
    case 4, 10, 11: return 10
    case 5, 13: return 18
    case 8...16: return 8
    case 20: return 19
    case 21: return 20
    case 40: return 23
    case 45: return 24
    case 49: return 22
    case 56: return 25
    case 57: return 26
    case 58: return 27
    case 59: return 28
    default: return -1
    }
}

extension MacInventoryState {
    /// Files a folder-refresh reply the way the trunk's strict
    /// fetch does (ViewerSession.kt `fetchInventoryFolder`,
    /// e70ddb41), as a pure transition on the shell's own state.
    /// [folders] are the server's child folders of [folderId]
    /// and [items] its items; every record is validated BEFORE
    /// any state changes, so a malformed reply fails the whole
    /// refresh instead of filing a partial listing (the trunk's
    /// deliberate tradeoff — a region with a quirky-but-tolerable
    /// response shape now reads as a hard inventory failure,
    /// mitigated by the retry UI in the adapter + view).
    ///
    /// - A folder id, item id, or [folderId] itself that does
    ///   not parse as a UUID throws (strict validation, no
    ///   silent skip; the trunk's `parseUuid` throws
    ///   IllegalArgumentException with the bad value).
    /// - A child folder or item whose parent is not [folderId]
    ///   throws (the trunk's wrong-parent IOException; a nil
    ///   child-folder parent defaults to [folderId], the trunk's
    ///   `(cm["parent_id"] as? UUID) ?: fid`).
    /// - Refreshing a folder the state does not know throws
    ///   `.missingRequestedFolder` (the trunk's "did not return
    ///   the requested folder" IOException — the shell only
    ///   refreshes folders from its skeleton).
    /// - Stale descendants are purged: local folders directly
    ///   under [folderId] that the server did not return go with
    ///   their whole subtree (`subtreeFolderIds`) — cached items
    ///   and `loaded` entries go too. Previously the folder's
    ///   contents were replaced wholesale but stale child
    ///   folders survived.
    /// - A known system folder keeps its `typeDefault` when the
    ///   reply omits it or reports -1 (the trunk's skeleton
    ///   preservation).
    public func refreshingFolder(_ folderId: String, folders: [MacInventoryFolder], items: [MacInventoryItem]) throws -> MacInventoryState {
        guard UUID(uuidString: folderId) != nil else { throw MacInventoryRefreshError.invalidFolderId(folderId) }
        guard self.folders[folderId] != nil else { throw MacInventoryRefreshError.missingRequestedFolder(folderId) }
        var validatedFolders: [MacInventoryFolder] = []
        for folder in folders {
            guard UUID(uuidString: folder.id) != nil else { throw MacInventoryRefreshError.invalidFolderId(folder.id) }
            let parent = folder.parentId ?? folderId
            guard parent == folderId else { throw MacInventoryRefreshError.childUnderWrongParent(childId: folder.id, parentId: parent) }
            validatedFolders.append(MacInventoryFolder(id: folder.id, parentId: parent, name: folder.name, typeDefault: folder.typeDefault, version: folder.version))
        }
        for item in items {
            guard UUID(uuidString: item.id) != nil else { throw MacInventoryRefreshError.invalidItemId(item.id) }
            guard item.parentId == folderId else { throw MacInventoryRefreshError.childUnderWrongParent(childId: item.id, parentId: item.parentId) }
        }
        let returnedIds = Set(validatedFolders.map { $0.id })
        var removed = Set<String>()
        for local in self.folders.values where local.parentId == folderId && !returnedIds.contains(local.id) {
            removed.formUnion(subtreeFolderIds(local.id))
        }
        var nextFolders = self.folders
        for id in removed { nextFolders.removeValue(forKey: id) }
        for folder in validatedFolders {
            let prior = nextFolders[folder.id]
            let effectiveType = folder.typeDefault != -1 ? folder.typeDefault : (prior?.typeDefault ?? -1)
            nextFolders[folder.id] = MacInventoryFolder(id: folder.id, parentId: folder.parentId, name: folder.name, typeDefault: effectiveType, version: folder.version)
        }
        var nextItems = self.items
        for id in removed { nextItems.removeValue(forKey: id) }
        nextItems[folderId] = items.sorted { $0.name.lowercased() < $1.name.lowercased() }
        var nextLoaded = self.loaded
        for id in removed { nextLoaded.remove(id) }
        nextLoaded.insert(folderId)
        return MacInventoryState(rootId: rootId, folders: nextFolders, items: nextItems, loaded: nextLoaded)
    }
}

// MARK: - Inventory targets + action logic (trunk InventoryActionLogic.kt)

/*
 Pure, testable UI rules for the inventory workspace: search,
 primary item taps, and organization actions. Verbatim port of
 trunk `InventoryActionLogic` (merge e2a91ee2); the vectors file
 checks it against the trunk's InventoryActionLogicTest contract
 (sample state, all five tests).
 */

/// A folder or an item an organization action targets (trunk
/// `InventoryTarget`, merge e2a91ee2).
public enum MacInventoryTarget: Equatable {
    case folder(MacInventoryFolder)
    case item(MacInventoryItem)

    public var id: String {
        switch self {
        case .folder(let f): return f.id
        case .item(let i): return i.id
        }
    }

    public var name: String {
        switch self {
        case .folder(let f): return f.name
        case .item(let i): return i.name
        }
    }
}

extension MacInventoryTarget: Identifiable {}

/// What a primary single-tap on an item does (trunk
/// `InventoryPrimaryTapDecision`, merge e2a91ee2).
public enum MacInventoryPrimaryTapDecision: Equatable {
    case openLandmarkTeleportConfirm
    case openNotecardReader
    case openTexturePreview
    case openActionSheet
}

/// Which organization actions are permitted for a target (trunk
/// `InventoryActionCapabilities`, merge e2a91ee2).
public struct MacInventoryActionCapabilities: Equatable {
    public let isProtectedSystemFolder: Bool
    public let isTrashRootFolder: Bool
    public let canCreateSubfolder: Bool
    public let canRename: Bool
    public let canMove: Bool
    public let canMoveToTrash: Bool
    public let canDeletePermanentlyWithConfirm: Bool
    public let canEmptyTrashWithConfirm: Bool

    public init(isProtectedSystemFolder: Bool, isTrashRootFolder: Bool, canCreateSubfolder: Bool, canRename: Bool, canMove: Bool, canMoveToTrash: Bool, canDeletePermanentlyWithConfirm: Bool, canEmptyTrashWithConfirm: Bool) {
        self.isProtectedSystemFolder = isProtectedSystemFolder
        self.isTrashRootFolder = isTrashRootFolder
        self.canCreateSubfolder = canCreateSubfolder
        self.canRename = canRename
        self.canMove = canMove
        self.canMoveToTrash = canMoveToTrash
        self.canDeletePermanentlyWithConfirm = canDeletePermanentlyWithConfirm
        self.canEmptyTrashWithConfirm = canEmptyTrashWithConfirm
    }
}

/// The folders + items a search or a folder view shows (trunk
/// `InventoryVisibleEntries`, merge e2a91ee2).
public struct MacInventoryVisibleEntries: Equatable {
    public let isGlobalSearch: Bool
    public let folders: [MacInventoryFolder]
    public let items: [MacInventoryItem]

    public init(isGlobalSearch: Bool, folders: [MacInventoryFolder], items: [MacInventoryItem]) {
        self.isGlobalSearch = isGlobalSearch
        self.folders = folders
        self.items = items
    }
}

public enum MacInventoryActionLogic {

    /// Resolves visible folders and items: blank query shows
    /// the direct children and items of [currentFolderId];
    /// non-blank query searches across ALL loaded folders and
    /// items in [state] (trunk `resolveVisibleEntries`).
    public static func resolveVisibleEntries(state: MacInventoryState, currentFolderId: String, query: String) -> MacInventoryVisibleEntries {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            return MacInventoryVisibleEntries(
                isGlobalSearch: false,
                folders: state.children(currentFolderId),
                items: state.items[currentFolderId] ?? [])
        }
        return MacInventoryVisibleEntries(
            isGlobalSearch: true,
            folders: state.searchFolders(trimmed),
            items: state.searchItems(trimmed))
    }

    /// Primary single-tap behavior on an item (trunk
    /// `primaryTapDecision`): landmarks ask before teleporting,
    /// notecards open the reader, textures open the zoomable
    /// preview (cycle 342, trunk `OPEN_TEXTURE_PREVIEW`),
    /// everything else opens the action menu.
    public static func primaryTapDecision(item: MacInventoryItem) -> MacInventoryPrimaryTapDecision {
        switch item.assetType {
        case MacInventoryAssetType.landmark: return .openLandmarkTeleportConfirm
        case MacInventoryAssetType.notecard: return .openNotecardReader
        case MacInventoryAssetType.texture: return .openTexturePreview
        default: return .openActionSheet
        }
    }

    /// Computes which organization actions are permitted for
    /// [target] (trunk `capabilitiesFor`):
    /// - Protected system folders (`typeDefault != -1` or
    ///   `rootId`) can NEVER be renamed, moved, or deleted.
    /// - Deleting user folders or items moves them to Trash
    ///   first when Trash exists and they are not already in
    ///   Trash; permanent deletion is only offered (with
    ///   confirmation) once in Trash or when the grid has no
    ///   Trash folder.
    public static func capabilitiesFor(state: MacInventoryState, target: MacInventoryTarget) -> MacInventoryActionCapabilities {
        let trashId = state.trashFolderId()
        switch target {
        case .folder(let folder):
            let protected = state.isProtectedFolder(folder.id)
            let isTrashRoot = folder.typeDefault == macTrashTypeDefault || (trashId != nil && folder.id == trashId)
            let inTrash = state.isFolderInTrash(folder.id)
            return MacInventoryActionCapabilities(
                isProtectedSystemFolder: protected,
                isTrashRootFolder: isTrashRoot,
                canCreateSubfolder: !isTrashRoot,
                canRename: !protected,
                canMove: !protected,
                canMoveToTrash: !protected && trashId != nil && !inTrash && !isTrashRoot,
                canDeletePermanentlyWithConfirm: !protected && (inTrash || trashId == nil),
                canEmptyTrashWithConfirm: isTrashRoot)
        case .item(let item):
            let inTrash = state.isItemInTrash(item)
            return MacInventoryActionCapabilities(
                isProtectedSystemFolder: false,
                isTrashRootFolder: false,
                canCreateSubfolder: trashId == nil || !state.isInSubtree(item.parentId, trashId!),
                canRename: true,
                canMove: true,
                canMoveToTrash: trashId != nil && !inTrash,
                canDeletePermanentlyWithConfirm: inTrash || trashId == nil,
                canEmptyTrashWithConfirm: false)
        }
    }
}

// MARK: - Notecard parsing (trunk inventory/NotecardParser.kt)
//
// Decodes Second Life / OpenSim notecard assets (`AT_NOTECARD =
// 7`). Official `LLNotecard::importStream` wire format
// (`llnotecard.cpp`): `Linden text version 2 { LLEmbeddedItems
// version 1 { count 0 } Text length <byte_count> <byte_count
// UTF-8 bytes> }`. `Text length` specifies the UTF-8 *byte*
// length of the body, not UTF-16 code units. If the asset is raw
// UTF-8 text without a `Linden text version` header (e.g. a custom
// OpenSim text asset), the full UTF-8 string is returned directly.
//
// The base has NO NotecardParser anywhere (F83-B3) — the trunk
// moved the old tools parser here and rewrote it byte-accurate
// (the old regex-on-String version miscounted multi-byte UTF-8).
// This is a byte-level port: it works on [UInt8] and never
// converts the whole asset to String first, so multi-byte UTF-8
// inside embedded item names or body text never skews offsets.

public enum MacNotecardParser {
    private static let headerPrefix: [UInt8] = Array("Linden text version ".utf8)
    private static let textLengthMarker: [UInt8] = Array("Text length ".utf8)

    public static func extractBodyText(_ assetBytes: [UInt8]) -> String {
        if assetBytes.isEmpty { return "" }
        let startOffset = skipUtf8Bom(assetBytes)
        let headerStart = skipHorizontalWhitespace(assetBytes, from: startOffset, to: assetBytes.count)
        if !startsWithAt(assetBytes, offset: headerStart, prefix: headerPrefix) {
            return decodeCleanUtf8(assetBytes, offset: startOffset, length: assetBytes.count - startOffset)
        }

        // Scan line-by-line in raw bytes for the outer `Text
        // length <N>` header so multi-byte UTF-8 inside embedded
        // item names or body text never skews byte offsets.
        var cursor = startOffset
        var braceDepth = 0
        while cursor < assetBytes.count {
            let lineEnd = indexOfByte(assetBytes, 0x0A, from: cursor)
            let contentEnd: Int
            if lineEnd == -1 {
                contentEnd = assetBytes.count
            } else if lineEnd > cursor && assetBytes[lineEnd - 1] == 0x0D {
                contentEnd = lineEnd - 1
            } else {
                contentEnd = lineEnd
            }
            let trimmedStart = skipHorizontalWhitespace(assetBytes, from: cursor, to: contentEnd)
            // Outer notecard block is braceDepth == 1 (`Linden
            // text version N` followed by `{`). Embedded items
            // live at braceDepth >= 2, so checking braceDepth == 1
            // avoids mistaking an embedded item's description for
            // the outer `Text length` header.
            if braceDepth <= 1 && startsWithAt(assetBytes, offset: trimmedStart, prefix: textLengthMarker, limit: contentEnd) {
                let lengthBytes = Array(assetBytes[(trimmedStart + textLengthMarker.count)..<contentEnd])
                let lengthStr = String(decoding: lengthBytes, as: UTF8.self).trimmingCharacters(in: .whitespaces)
                if let byteLength = Int(lengthStr), lineEnd != -1 {
                    let bodyStart = lineEnd + 1
                    let safeLen = max(0, byteLength).clamped(to: 0...(assetBytes.count - bodyStart))
                    return decodeCleanUtf8(assetBytes, offset: bodyStart, length: safeLen)
                }
            }

            // Track `{` and `}` depth on header lines prior to `Text length`.
            for i in trimmedStart..<contentEnd {
                if assetBytes[i] == 0x7B { braceDepth += 1 }
                if assetBytes[i] == 0x7D && braceDepth > 0 { braceDepth -= 1 }
            }
            if lineEnd == -1 { break }
            cursor = lineEnd + 1
        }

        return decodeCleanUtf8(assetBytes, offset: startOffset, length: assetBytes.count - startOffset)
    }

    /// Encodes a plain UTF-8 string into a standard `Linden text
    /// version 2` notecard payload (trunk `encodeLindenNotecard`).
    public static func encodeLindenNotecard(_ bodyText: String) -> [UInt8] {
        let utf8Body = Array(bodyText.utf8)
        let header = "Linden text version 2\n{\nLLEmbeddedItems version 1\n{\ncount 0\n}\nText length \(utf8Body.count)\n"
        var out: [UInt8] = Array(header.utf8)
        out += utf8Body
        out += Array("\n}\n".utf8)
        return out
    }

    private static func decodeCleanUtf8(_ bytes: [UInt8], offset: Int, length: Int) -> String {
        if length <= 0 { return "" }
        // Strip trailing NUL terminator if present in legacy assets.
        var actualLen = length
        while actualLen > 0 && bytes[offset + actualLen - 1] == 0 {
            actualLen -= 1
        }
        let text = String(decoding: bytes[offset..<(offset + actualLen)], as: UTF8.self)
        return text.replacingOccurrences(of: "\r\n", with: "\n")
    }

    private static func skipUtf8Bom(_ bytes: [UInt8]) -> Int {
        if bytes.count >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF { return 3 }
        return 0
    }

    private static func skipHorizontalWhitespace(_ bytes: [UInt8], from: Int, to: Int) -> Int {
        var i = from
        while i < to && (bytes[i] == 0x20 || bytes[i] == 0x09) { i += 1 }
        return i
    }

    private static func indexOfByte(_ bytes: [UInt8], _ target: UInt8, from: Int) -> Int {
        for i in from..<bytes.count {
            if bytes[i] == target { return i }
        }
        return -1
    }

    private static func startsWithAt(_ bytes: [UInt8], offset: Int, prefix: [UInt8], limit: Int? = nil) -> Bool {
        let lim = limit ?? bytes.count
        if offset < 0 || offset + prefix.count > lim { return false }
        for i in prefix.indices {
            if bytes[offset + i] != prefix[i] { return false }
        }
        return true
    }
}

// MARK: - SLurl extraction from notecard text (trunk tools/NotecardParser.kt)

/*
 The trunk's notecard reader extracts the SLurl destinations
 embedded in the body with the tools parser's regex
 (`extractSlurls`): `secondlife://…`, `hop://…`, or
 `https?://maps.secondlife.com/secondlife/…`. The base has no
 such function; the shell already has `MacSlurlParser.parse`
 for one URL (docs/SLURL-MACOS.md), so this scanner finds the
 candidate URLs with the trunk's regex verbatim and parses each
 through it, deduped in first-seen order.
 */

/// The distinct SLurl destinations embedded in [text], in
/// first-seen order (trunk `ToolsNotecardParser.extractSlurls`
/// contract: the regex below, deduped).
public func macSlurls(in text: String) -> [MacSlurlDestination] {
    // Regular (not raw) string literal: the vectors balance scanner strips
    // "..." strings and cannot see through a raw #"..."# containing quotes.
    let pattern = "(?:secondlife://[^\\s<>\"']+|hop://[^\\s<>\"']+|https?://maps\\.secondlife\\.com/secondlife/[^\\s<>\"']+)"
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
    let range = NSRange(text.startIndex..<text.endIndex, in: text)
    var seen = Set<String>()
    var out: [MacSlurlDestination] = []
    for match in regex.matches(in: text, options: [], range: range) {
        guard let r = Range(match.range, in: text) else { continue }
        let candidate = String(text[r])
        guard seen.insert(candidate).inserted else { continue }
        if let dest = MacSlurlParser.parse(candidate) {
            out.append(dest)
        }
    }
    return out
}

private extension Int {
    /// Clamps an integer to a closed range (used for the
    /// notecard body slice so a lying `Text length` can never
    /// read past the asset).
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

// MARK: - Inventory filter tabs + favourites (pc be19cf5b slice 3)
//
// Mirror cycle 140. The pc slice is Firestorm's custom filter
// tabs + the official viewer's Favourites, in one row, over the
// pc's `Inventory.kt` (`PcInventoryFilterTab`,
// `inventoryItemMatchesTab`, `filterInventoryTreeByTab`,
// `PcInventoryFavourites`, `SelfTest.runPass2Checks` V-P2
// inventory vectors). The asset-family table is verbatim from
// the pc slice; the tree filter is flattened for the shell's
// folder + item lists (see `subtreeHasItem` above); the
// favourites file format is byte-compatible with the pc's
// (`# linkpoint-inventory-favourites v1`, one UUID per line,
// sorted) so a resident switching platforms keeps their stars.
//
// macOS parameters (DIFFERENT PARAMETERS RULE, Joe Nov 30):
// the tab row is a segmented control under the search field
// (keyboard navigable, arrow keys move between segments —
// the pc's row of toggle buttons, translated, not copied);
// starring is a row in the item's action menu / context menu,
// not a bottom action bar; favourites persist per install
// under Application Support (the macOS convention — the pc
// writes beside `user.dir`), never in the keychain and never
// as grid state (bridge-local by design, per the pc comment).

/// One inventory filter tab (pc `PcInventoryFilterTab`,
/// verbatim labels — the star is part of the Favourites label
/// on every platform).
public enum MacInventoryFilterTab: String, CaseIterable, Equatable {
    case all = "All"
    case favourites = "★ Favourites"
    case textures = "Textures"
    case objects = "Objects"
    case wearables = "Wearables"
    case media = "Sound & Anim"
    case scripts = "Scripts"
    case other = "Other"

    public var label: String { rawValue }
}

/// True when [item] belongs to [tab]'s family (pc
/// `inventoryItemMatchesTab`, verbatim — ALL always true;
/// FAVOURITES is handled by the caller, which also applies
/// the favourites set). Asset types are the Second Life
/// `LLAssetType` numbers: texture 0 / material 57, object 6 /
/// mesh 49, clothing 5 / body part 13, sound 1 / animation 20 /
/// gesture 21, script 10.
public func macInventoryItemMatchesTab(_ item: MacInventoryItem, tab: MacInventoryFilterTab) -> Bool {
    macInventoryItemMatchesTab(effectiveAssetType: item.assetType, tab: tab)
}

/// Cycle 420 overload matching on a link-resolved effective
/// asset type (see `MacInventoryState.effectiveAssetType`).
public func macInventoryItemMatchesTab(effectiveAssetType: Int, tab: MacInventoryFilterTab) -> Bool {
    switch tab {
    case .all, .favourites:
        return true
    case .textures:
        return effectiveAssetType == MacInventoryAssetType.texture
            || effectiveAssetType == MacInventoryAssetType.material
    case .objects:
        return effectiveAssetType == MacInventoryAssetType.object
            || effectiveAssetType == MacInventoryAssetType.mesh
    case .wearables:
        return effectiveAssetType == MacInventoryAssetType.clothing
            || effectiveAssetType == MacInventoryAssetType.bodyPart
    case .media:
        return effectiveAssetType == MacInventoryAssetType.sound
            || effectiveAssetType == MacInventoryAssetType.animation
            || effectiveAssetType == MacInventoryAssetType.gesture
    case .scripts:
        return effectiveAssetType == MacInventoryAssetType.script
    case .other:
        return ![MacInventoryAssetType.texture,
                 MacInventoryAssetType.material,
                 MacInventoryAssetType.object,
                 MacInventoryAssetType.mesh,
                 MacInventoryAssetType.clothing,
                 MacInventoryAssetType.bodyPart,
                 MacInventoryAssetType.sound,
                 MacInventoryAssetType.animation,
                 MacInventoryAssetType.gesture,
                 MacInventoryAssetType.script].contains(effectiveAssetType)
    }
}

/// Inventory favourites (pc `PcInventoryFavourites`, verbatim
/// serial form): a per-install set of item ids, starred from
/// the Inventory panel. Persisted as one id per line under
/// `~/Library/Application Support/Linkpoint/`; fail-open load —
/// a corrupt or missing file means no favourites, never a
/// broken panel. Bridge-local by design: favourites are a
/// viewer convenience, not grid state.
public enum MacInventoryFavourites {
    public static let fileName = "linkpoint-inventory-favourites.txt"
    public static let fileHeader = "# linkpoint-inventory-favourites v1"

    public static func fileURL() -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent(fileName)
    }

    public static func serialize(ids: Set<String>) -> String {
        var out = fileHeader + "\n"
        for id in ids.sorted() { out += id + "\n" }
        return out
    }

    /// Parses the serial form; blank lines, `#` comments, and
    /// lines that are not UUIDs are skipped (the pc's
    /// `Uuid.parse` junk-line rule, via `UUID(uuidString:)`).
    public static func parse(_ text: String?) -> Set<String> {
        guard let text, !text.isEmpty else { return [] }
        var out = Set<String>()
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if UUID(uuidString: line) != nil { out.insert(line) }
        }
        return out
    }

    public static func toggle(ids: Set<String>, itemId: String) -> Set<String> {
        if ids.contains(itemId) { return ids.subtracting([itemId]) }
        return ids.union([itemId])
    }

    public static func load() -> Set<String> {
        guard let text = try? String(contentsOf: fileURL(), encoding: .utf8) else { return [] }
        return parse(text)
    }

    /// Atomic write (`.atomic` — a crash mid-save never leaves
    /// a half-written favourites file). Creates the
    /// `Linkpoint` support folder on first save. Returns false
    /// on failure; the in-memory set stays authoritative.
    @discardableResult
    public static func save(_ ids: Set<String>) -> Bool {
        let url = fileURL()
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try serialize(ids: ids).write(
                to: url, atomically: true, encoding: .utf8)
            return true
        } catch {
            return false
        }
    }
}

extension MacInventoryActionLogic {
    /// Keeps only the entries matching [tab] (and, for
    /// FAVOURITES, only [favouriteIds]) — the pc's
    /// `filterInventoryTreeByTab` applied after the text query
    /// (the view composes it after `resolveVisibleEntries`).
    /// ALL returns the entries untouched. Folders survive only
    /// when their subtree holds a kept item (the pc rule that
    /// folders survive only on a kept item's path).
    public static func filterVisibleEntriesByTab(
        state: MacInventoryState,
        entries: MacInventoryVisibleEntries,
        tab: MacInventoryFilterTab,
        favouriteIds: Set<String>
    ) -> MacInventoryVisibleEntries {
        if tab == .all { return entries }
        func keep(_ item: MacInventoryItem) -> Bool {
            // Cycle 420: match on the effective (link-resolved)
            // asset type so COF/outfit links file under their
            // target's family (e.g. Wearables), not as links.
            macInventoryItemMatchesTab(effectiveAssetType: state.effectiveAssetType(item), tab: tab)
                && (tab != .favourites || favouriteIds.contains(item.id))
        }
        let keptItems = entries.items.filter(keep)
        let keptFolders = entries.folders.filter { folder in
            state.subtreeHasItem(folder.id, where: keep)
        }
        return MacInventoryVisibleEntries(
            isGlobalSearch: entries.isGlobalSearch,
            folders: keptFolders,
            items: keptItems)
    }
}

// MARK: - Wearable type/slot resolution — Android d9639795 (cycle 420)
//
// Mirror of Android d9639795 "improve wearable resolution and
// texture uploads" (parent 5959400e; core ViewerSession.kt
// +174/-46 — texture-upload half NOT this cycle, teleport-history
// hunks out of scope). Exact order/fallbacks below; the state
// helpers (resolveItem/linkTargetId/effectiveAssetType/
// resolveWearableType) and WearableType table are Android
// Models.kt at that commit, which the new ViewerSession logic
// builds on. macOS translation: pure policy on the shell's
// inventory model, consumed by the desktop inventory window
// (filter tabs live-wired above; context-menu/menu-bar outfit
// actions call these decisions when the base wear verbs land —
// no iOS copy, no live session faked here).

/// Standard SL/OpenSim wearable slots 0...16 (Android
/// `WearableType`, verbatim codes/labels; 0-3 body parts).
public enum MacWearableType: Int, CaseIterable, Equatable {
    case shape = 0, skin = 1, hair = 2, eyes = 3
    case shirt = 4, pants = 5, shoes = 6, socks = 7
    case jacket = 8, gloves = 9, undershirt = 10, underpants = 11
    case skirt = 12, alpha = 13, tattoo = 14, physics = 15
    case universal = 16

    public var code: Int { rawValue }
    public var label: String {
        switch self {
        case .shape: return "Shape"
        case .skin: return "Skin"
        case .hair: return "Hair"
        case .eyes: return "Eyes"
        case .shirt: return "Shirt"
        case .pants: return "Pants"
        case .shoes: return "Shoes"
        case .socks: return "Socks"
        case .jacket: return "Jacket"
        case .gloves: return "Gloves"
        case .undershirt: return "Undershirt"
        case .underpants: return "Underpants"
        case .skirt: return "Skirt"
        case .alpha: return "Alpha Mask"
        case .tattoo: return "Tattoo"
        case .physics: return "Physics"
        case .universal: return "Universal BoM"
        }
    }
    /// Mandatory base body parts: SHAPE/SKIN/HAIR/EYES (0-3).
    public var isBodyPart: Bool { rawValue <= 3 }
    /// PR #69: mandatory slots cannot be removed without a
    /// replacement — SHAPE/SKIN/HAIR/EYES (same set as body
    /// parts today, named separately in Android Models.kt).
    public var isMandatoryBodyPart: Bool {
        self == .shape || self == .skin || self == .hair || self == .eyes
    }
    /// PR #69: lowercase RLVa slot name for
    /// `@addoutfit:<slot>` / `@remoutfit:<slot>` (enum name
    /// lowercased — alpha/tattoo/universal, not display label).
    public var rlvaName: String {
        switch self {
        case .shape: return "shape"
        case .skin: return "skin"
        case .hair: return "hair"
        case .eyes: return "eyes"
        case .shirt: return "shirt"
        case .pants: return "pants"
        case .shoes: return "shoes"
        case .socks: return "socks"
        case .jacket: return "jacket"
        case .gloves: return "gloves"
        case .undershirt: return "undershirt"
        case .underpants: return "underpants"
        case .skirt: return "skirt"
        case .alpha: return "alpha"
        case .tattoo: return "tattoo"
        case .physics: return "physics"
        case .universal: return "universal"
        }
    }
    /// BoM layers: ALPHA/TATTOO/UNIVERSAL (not PHYSICS).
    public var isBomLayer: Bool { self == .alpha || self == .tattoo || self == .universal }
    public static func fromCode(_ code: Int) -> MacWearableType? { MacWearableType(rawValue: code) }
}

/// A slot currently worn (Android `WornWearable`).
public struct MacWornWearable: Equatable {
    public let wearableType: MacWearableType
    public let itemId: String
    public let assetId: String
    public let name: String
    public init(wearableType: MacWearableType, itemId: String, assetId: String = "00000000-0000-0000-0000-000000000000", name: String = "") {
        self.wearableType = wearableType
        self.itemId = itemId
        self.assetId = assetId
        self.name = name
    }
    /// PR #69 alias for `wearableType` (Android `type`).
    public var type: MacWearableType { wearableType }
    public var isMandatoryBodyPart: Bool { wearableType.isMandatoryBodyPart }
}

/// Inventory-type for wearable links (Android literal 18).
public let macWearableInvType = 18
/// Attachment point for outfit attachments (d9639795: 0 -> 0x80).
public let macOutfitAttachmentPoint = 0x80
/// Null UUID (Android `Messages.NULL_UUID`).
public let macNullUuid = "00000000-0000-0000-0000-000000000000"

extension MacInventoryState {
    /// Find an item anywhere in loaded folders.
    public func findItem(_ itemId: String) -> MacInventoryItem? {
        for list in items.values {
            for item in list where item.id == itemId { return item }
        }
        return nil
    }

    /// Follow AT_LINK (24) targets while loaded; cycle-safe;
    /// returns original/last when target unloaded or assetId nil.
    public func resolveItem(_ item: MacInventoryItem) -> MacInventoryItem {
        var cur = item
        var visited = Set<String>()
        while cur.assetType == 24 && visited.insert(cur.id).inserted {
            guard let targetId = cur.assetId, let next = findItem(targetId) else { break }
            cur = next
        }
        return cur
    }

    /// Target id for AT_LINK, else item.id; unloaded target id
    /// is returned (not the link id) — Android verbatim.
    public func linkTargetId(_ item: MacInventoryItem) -> String {
        var cur = item
        var visited = Set<String>()
        while cur.assetType == 24 && visited.insert(cur.id).inserted {
            guard let targetId = cur.assetId else { break }
            guard let next = findItem(targetId) else { return targetId }
            cur = next
        }
        return cur.id
    }

    /// Effective asset type: resolved type, or for an unresolved
    /// link the invType fallback table (Android verbatim).
    /// invType 18: body-part slot (incl. SHAPE code 0, cycle
    /// 476 / Android PR #144) -> 13, else 5.
    public func effectiveAssetType(_ item: MacInventoryItem) -> Int {
        let resolved = resolveItem(item)
        if resolved.assetType != 24 { return resolved.assetType }
        switch resolved.invType {
        case 0, 15: return 0
        case 1: return 1
        case 2: return 2
        case 3: return 3
        case 6, 17: return 6
        case 7: return 7
        case 10: return 10
        case 18:
            let code = resolved.flags & 0xFF
            let wt = MacWearableType.fromCode(code)
            return wt?.isBodyPart == true ? 13 : 5
        case 19: return 20
        case 20: return 21
        case 22: return 49
        case 25: return 56
        case 26: return 57
        default: return resolved.assetType
        }
    }

    /// State-level slot (cycle 476, Android PR #144
    /// `InventoryState.resolveWearableType`): resolved body
    /// part (13) takes a body-part code else SHAPE; clothing
    /// (5) takes a non-body-part code else SHIRT (flags 0
    /// never overwrites SHAPE); unresolved wearable link
    /// (24, invType 18) takes code 0...16 — code 0 IS Shape.
    public func resolveWearableType(_ item: MacInventoryItem) -> MacWearableType? {
        let resolved = resolveItem(item)
        switch resolved.assetType {
        case 13:
            if let wt = MacWearableType.fromCode(resolved.flags & 0xFF), wt.isBodyPart { return wt }
            return .shape
        case 5:
            if let wt = MacWearableType.fromCode(resolved.flags & 0xFF), !wt.isBodyPart { return wt }
            return .shirt
        case 24:
            guard resolved.invType == 18 else { return nil }
            let code = resolved.flags & 0xFF
            return (0...16).contains(code) ? MacWearableType.fromCode(code) : nil
        default:
            return nil
        }
    }

    /// Session resolver (cycle 476: Android
    /// `ViewerSession.resolveWearableType` now delegates to
    /// `resolveWearableSlot` — live worn match on item id OR
    /// link target first, then the state resolver above).
    public func resolveWearableTypeSession(_ item: MacInventoryItem, worn: [MacWornWearable]) -> MacWearableType? {
        resolveWearableSlot(item, worn: worn)
    }

    /// Session slot resolution (cycle 476 form): (1) live
    /// worn list matching item.id OR link target id, (2)
    /// state `resolveWearableType`.
    public func resolveWearableSlot(_ item: MacInventoryItem, worn: [MacWornWearable]) -> MacWearableType? {
        let targetId = linkTargetId(item)
        if let hit = worn.first(where: { $0.itemId == item.id || $0.itemId == targetId }) {
            return hit.wearableType
        }
        return resolveWearableType(item)
    }

    /// d9639795 `isWearableItem`: effective 5/13, else worn match.
    public func isWearableItem(_ item: MacInventoryItem, worn: [MacWornWearable]) -> Bool {
        let eff = effectiveAssetType(item)
        if eff == 5 || eff == 13 { return true }
        let targetId = linkTargetId(item)
        return worn.contains { $0.itemId == item.id || $0.itemId == targetId }
    }

    /// `isBodyPartItem`: effective 13 OR state-resolved slot
    /// is a body part, else worn body-part match. Cycle 476:
    /// clothing with flags 0 / a body-part code resolves
    /// SHIRT (guarded), so it is NOT a body-part item; an
    /// unloaded Shape link (code 0) IS.
    public func isBodyPartItem(_ item: MacInventoryItem, worn: [MacWornWearable]) -> Bool {
        if effectiveAssetType(item) == 13 || resolveWearableType(item)?.isBodyPart == true { return true }
        let targetId = linkTargetId(item)
        return worn.contains {
            ($0.itemId == item.id || $0.itemId == targetId) && $0.wearableType.isBodyPart
        }
    }
}

/// Pure outfit/COF decisions from d9639795, for the desktop
/// outfit window/menu actions once base wear verbs land.
public enum MacWearableResolution {
    /// Link invType when linking into COF/saved outfit:
    /// effective clothing/body-part -> 18, else resolved invType.
    public static func linkInvType(state: MacInventoryState, item: MacInventoryItem) -> Int {
        let eff = state.effectiveAssetType(item)
        return (eff == 5 || eff == 13) ? 18 : state.resolveItem(item).invType
    }

    /// Already-linked check against COF entries by target id.
    public static func alreadyLinked(cof: [MacInventoryItem], targetId: String) -> Bool {
        cof.contains { $0.id == targetId || ($0.assetType == 24 && $0.assetId == targetId) }
    }

    public enum OutfitFolderClass: Equatable {
        case wearable(MacWearableType)
        case attachment
        case ignored
    }

    /// Wear-outfit-folder classification: slot first, else
    /// effective object (6)/mesh (49) is an attachment.
    public static func classifyOutfitItem(state: MacInventoryState, item: MacInventoryItem, worn: [MacWornWearable]) -> OutfitFolderClass {
        if let slot = state.resolveWearableSlot(item, worn: worn) { return .wearable(slot) }
        let eff = state.effectiveAssetType(item)
        if eff == 6 || eff == 49 { return .attachment }
        return .ignored
    }

    public enum CofReplaceDecision: Equatable {
        case staleLink
        case keepBodyPart
        case keepCarriedOver
        case detachAndStale(targetId: String)
        case keep
    }

    /// Replace-outfit COF sweep, Android order: folder-link ->
    /// stale; body part -> keep (never strip without explicit
    /// replacement); incoming target -> keep link intact;
    /// slot or effective clothing -> stale; effective object/
    /// mesh -> detach target + stale; else keep.
    public static func cofReplaceDecision(state: MacInventoryState, entry: MacInventoryItem, worn: [MacWornWearable], incomingTargetIds: Set<String>) -> CofReplaceDecision {
        if entry.assetType == 25 { return .staleLink }
        if state.isBodyPartItem(entry, worn: worn) { return .keepBodyPart }
        let targetId = state.linkTargetId(entry)
        if incomingTargetIds.contains(targetId) { return .keepCarriedOver }
        if state.resolveWearableSlot(entry, worn: worn) != nil || state.effectiveAssetType(entry) == 5 {
            return .staleLink
        }
        let eff = state.effectiveAssetType(entry)
        if eff == 6 || eff == 49 { return .detachAndStale(targetId: targetId) }
        return .keep
    }

    public enum TakeOffDecision: Equatable {
        /// Try take-off by each id in order until one succeeds
        /// (d5c1e82b: target id, then item id only if different —
        /// never a double attempt on the same id).
        case takeOff(attemptIds: [String])
        case refuseBodyPart(message: String)
        case detach(targetId: String)
    }

    /// `takeOffOrDetachItem` (d5c1e82b): mandatory-body-part
    /// PRE-refusal before anything (exact Android notice, label
    /// from `resolveWearableSlot`); wearable -> take-off attempts
    /// target-then-item-if-different; else detach link target.
    public static func takeOffOrDetachDecision(state: MacInventoryState, item: MacInventoryItem, worn: [MacWornWearable]) -> TakeOffDecision {
        if state.isBodyPartItem(item, worn: worn) {
            let slot = state.resolveWearableSlot(item, worn: worn)
            return .refuseBodyPart(message: "Cannot remove required body part (\(slot?.label ?? "Body part")) without a replacement")
        }
        let targetId = state.linkTargetId(item)
        if state.isWearableItem(item, worn: worn) {
            return .takeOff(attemptIds: item.id != targetId ? [targetId, item.id] : [targetId])
        }
        return .detach(targetId: targetId)
    }

    /// Applied worn record (d5c1e82b): itemId = link target,
    /// assetId = resolved asset, but a still-unresolved AT_LINK
    /// always records NULL_UUID (never the link's target id);
    /// name = resolved name, blank -> slot label.
    public static func appliedWornRecord(state: MacInventoryState, item: MacInventoryItem, slot: MacWearableType) -> MacWornWearable {
        let resolved = state.resolveItem(item)
        return MacWornWearable(
            wearableType: slot,
            itemId: state.linkTargetId(item),
            assetId: resolved.assetType == 24 ? macNullUuid : (resolved.assetId ?? macNullUuid),
            name: resolved.name.isEmpty ? slot.label : resolved.name)
    }

    /// COF replace sweep over ONE inventory snapshot (d5c1e82b:
    /// existing COF read from the same `inv` snapshot as the
    /// rest of the operation, not re-read live). Every entry is
    /// decided against the passed state; caller supplies the
    /// snapshot's COF items.
    public static func cofReplaceSweep(state: MacInventoryState, cofItems: [MacInventoryItem], worn: [MacWornWearable], incomingTargetIds: Set<String>) -> [(entryId: String, decision: CofReplaceDecision)] {
        cofItems.map { (entryId: $0.id, decision: cofReplaceDecision(state: state, entry: $0, worn: worn, incomingTargetIds: incomingTargetIds)) }
    }

    /// Saved-outfit link plan (d9639795): skip folder links,
    /// dedupe by target id (first wins), name falls back to
    /// link name when resolved blank; then worn slots not yet
    /// linked (skip null UUID) link with invType 18, name =
    /// worn name else resolved name else slot label.
    public static func savedOutfitLinkPlan(state: MacInventoryState, cofItems: [MacInventoryItem], worn: [MacWornWearable]) -> [(targetId: String, invType: Int, name: String, description: String)] {
        var seen = Set<String>()
        var plan: [(targetId: String, invType: Int, name: String, description: String)] = []
        for item in cofItems {
            if item.assetType == 25 { continue }
            let targetId = state.linkTargetId(item)
            if !seen.insert(targetId).inserted { continue }
            let resolved = state.resolveItem(item)
            plan.append((targetId: targetId,
                         invType: linkInvType(state: state, item: item),
                         name: resolved.name.isEmpty ? item.name : resolved.name,
                         description: resolved.description))
        }
        for entry in worn {
            if entry.itemId == "00000000-0000-0000-0000-000000000000" { continue }
            if !seen.insert(entry.itemId).inserted { continue }
            let resolved = state.findItem(entry.itemId)
            let label = entry.name.isEmpty ? (resolved?.name ?? entry.wearableType.label) : entry.name
            plan.append((targetId: entry.itemId, invType: 18, name: label,
                         description: resolved?.description ?? ""))
        }
        return plan
    }
}

/// Pinned vectors (not executed — no Xcode; Apple proof pending).
public enum MacWearableResolution420TestVectors {
    public static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) { if !ok { failures.append(name) } }
        func item(_ id: String, _ asset: Int, inv: Int = 18, flags: Int = 0, assetId: String? = nil, name: String = "x") -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: "f", name: name, assetType: asset, invType: inv, description: "", assetId: assetId, flags: flags)
        }
        let shape = item("shape", 13, flags: 0)
        let shirt = item("shirt", 5, flags: 4)
        let badCloth = item("badcloth", 5, flags: 1)
        let badBody = item("badbody", 13, flags: 9)
        let linkShirt = item("linkshirt", 24, flags: 4, assetId: "shirt")
        let linkGoneSkin = item("linkskin", 24, flags: 1, assetId: "gone")
        let linkGoneShape = item("linkshape", 24, flags: 0, assetId: "gone2")
        let linkObj = item("linkobj", 24, inv: 17, assetId: "gone3")
        let state = MacInventoryState(items: ["f": [shape, shirt, badCloth, badBody, linkShirt]])
        check("codes", MacWearableType.allCases.count == 17 && MacWearableType.fromCode(17) == nil && MacWearableType.fromCode(-1) == nil)
        check("labels", MacWearableType.alpha.label == "Alpha Mask" && MacWearableType.universal.label == "Universal BoM")
        check("bom", MacWearableType.tattoo.isBomLayer && !MacWearableType.physics.isBomLayer)
        check("slotDirect", state.resolveWearableSlot(shirt, worn: []) == .shirt)
        check("slotShape", state.resolveWearableSlot(shape, worn: []) == .shape)
        check("slotBadClothFallsShirt", state.resolveWearableSlot(badCloth, worn: []) == .shirt)
        check("slotBadBodyFallsShape", state.resolveWearableSlot(badBody, worn: []) == .shape)
        check("slotLinkLoaded", state.resolveWearableSlot(linkShirt, worn: []) == .shirt && state.linkTargetId(linkShirt) == "shirt")
        check("slotLinkGoneSkin", state.resolveWearableSlot(linkGoneSkin, worn: []) == .skin && state.effectiveAssetType(linkGoneSkin) == 13)
        check("slotLinkGoneShape476", state.resolveWearableType(linkGoneShape) == .shape && state.effectiveAssetType(linkGoneShape) == 13 && state.resolveWearableSlot(linkGoneShape, worn: []) == .shape)
        check("effLinkObj", state.effectiveAssetType(linkObj) == 6)
        let worn = [MacWornWearable(wearableType: .skin, itemId: "shirt", name: "Worn")]
        check("wornWins", state.resolveWearableSlot(linkShirt, worn: worn) == .skin)
        check("isWearable", state.isWearableItem(linkGoneSkin, worn: []) && !state.isWearableItem(linkObj, worn: []))
        check("isBodyPart", state.isBodyPartItem(shape, worn: []) && state.isBodyPartItem(linkShirt, worn: worn))
        check("classifyAttach", MacWearableResolution.classifyOutfitItem(state: state, item: linkObj, worn: []) == .attachment)
        check("attachPoint", macOutfitAttachmentPoint == 0x80)
        check("cofKeepBody", MacWearableResolution.cofReplaceDecision(state: state, entry: shape, worn: [], incomingTargetIds: []) == .keepBodyPart)
        check("cofStaleCloth", MacWearableResolution.cofReplaceDecision(state: state, entry: shirt, worn: [], incomingTargetIds: []) == .staleLink)
        check("takeOffRefuse", MacWearableResolution.takeOffOrDetachDecision(state: state, item: shape, worn: []) == .refuseBodyPart(message: "Cannot remove required body part (Shape) without a replacement"))
        check("detachTarget", MacWearableResolution.takeOffOrDetachDecision(state: state, item: linkObj, worn: []) == .detach(targetId: "gone3"))
        let plan = MacWearableResolution.savedOutfitLinkPlan(state: state, cofItems: [linkShirt, shirt], worn: worn)
        check("savePlanDedupe", plan.count == 1 && plan.first?.targetId == "shirt" && plan.first?.invType == 18)
        return failures
    }
}

/// Pinned cycle-421 vectors (d5c1e82b delta; not executed —
/// no Xcode; Apple proof pending).
public enum MacWearableResolution421TestVectors {
    public static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) { if !ok { failures.append(name) } }
        func item(_ id: String, _ asset: Int, inv: Int = 18, flags: Int = 0, assetId: String? = nil, name: String = "x") -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: "f", name: name, assetType: asset, invType: inv, description: "", assetId: assetId, flags: flags)
        }
        let cloth0 = item("cloth0", 5, flags: 0)
        let clothSkin = item("clothskin", 5, flags: 1)
        let shirt = item("shirt", 5, flags: 4, assetId: "asset-shirt")
        let bodyBad = item("bodybad", 13, flags: 9)
        let linkShirt = item("linkshirt", 24, flags: 4, assetId: "shirt")
        let linkCloth0 = item("linkcloth0", 24, flags: 0, assetId: "cloth0")
        let linkBodyBad = item("linkbodybad", 24, flags: 9, assetId: "bodybad")
        let linkGoneSkin = item("linkskin", 24, flags: 1, assetId: "gone")
        let linkGoneShape = item("linkshape", 24, flags: 0, assetId: "gone2")
        let linkGoneObj = item("linkobj", 24, inv: 17, flags: 0, assetId: "gone3", name: "")
        let state = MacInventoryState(items: ["f": [cloth0, clothSkin, shirt, bodyBad, linkShirt, linkCloth0, linkBodyBad]])
        // Session resolver AT_LINK branch (d5c).
        check("sessLinkGoneSkin", state.resolveWearableTypeSession(linkGoneSkin, worn: []) == .skin)
        check("sessLinkGoneShape476", state.resolveWearableTypeSession(linkGoneShape, worn: []) == .shape)
        check("sessLinkGoneWornByTarget", state.resolveWearableTypeSession(linkGoneObj, worn: [MacWornWearable(wearableType: .pants, itemId: "gone3")]) == .pants)
        check("sessLinkGoneWornByLinkId476", state.resolveWearableTypeSession(linkGoneObj, worn: [MacWornWearable(wearableType: .pants, itemId: "linkobj")]) == .pants)
        check("sessLoadedCloth0Shirt", state.resolveWearableTypeSession(linkCloth0, worn: []) == .shirt)
        check("sessLoadedBodyBadShape", state.resolveWearableTypeSession(linkBodyBad, worn: []) == .shape)
        check("sessDirectClothSkinShirt", state.resolveWearableTypeSession(clothSkin, worn: []) == .shirt)
        // isBodyPartItem state clause (d5c quirk).
        check("bodyCloth0_476", !state.isBodyPartItem(cloth0, worn: []))
        check("bodyClothSkinCode476", !state.isBodyPartItem(clothSkin, worn: []))
        check("bodyShirtNo", !state.isBodyPartItem(shirt, worn: []))
        // takeOff pre-refusal + no double attempt (d5c).
        check("takeOffCloth0_476", MacWearableResolution.takeOffOrDetachDecision(state: state, item: cloth0, worn: []) == .takeOff(attemptIds: ["cloth0"]))
        check("takeOffDirectSingle", MacWearableResolution.takeOffOrDetachDecision(state: state, item: shirt, worn: []) == .takeOff(attemptIds: ["shirt"]))
        check("takeOffLinkTargetThenItem", MacWearableResolution.takeOffOrDetachDecision(state: state, item: linkShirt, worn: []) == .takeOff(attemptIds: ["shirt", "linkshirt"]))
        check("detachObj", MacWearableResolution.takeOffOrDetachDecision(state: state, item: linkGoneObj, worn: []) == .detach(targetId: "gone3"))
        // Applied worn: unresolved link assetId NULL_UUID (d5c).
        let recGone = MacWearableResolution.appliedWornRecord(state: state, item: linkGoneObj, slot: .pants)
        check("appliedGoneNullAsset", recGone.itemId == "gone3" && recGone.assetId == macNullUuid && recGone.name == "Pants")
        let recLoaded = MacWearableResolution.appliedWornRecord(state: state, item: linkShirt, slot: .shirt)
        check("appliedLoadedAsset", recLoaded.itemId == "shirt" && recLoaded.assetId == "asset-shirt" && recLoaded.name == "x")
        // COF sweep against one snapshot.
        let sweep = MacWearableResolution.cofReplaceSweep(state: state, cofItems: [cloth0, shirt, linkGoneObj], worn: [], incomingTargetIds: [])
        check("cofSweepSnapshot476", sweep.count == 3 && sweep[0].decision == .staleLink && sweep[1].decision == .staleLink && sweep[2].decision == .detachAndStale(targetId: "gone3"))
        return failures
    }
}

// MARK: - AgentWearablesUpdate / COF sync — Android 16c129fb (cycle 422)
//
// Mirror of Android PR #69 merge 16c129fbc5417c03ff814d7e8562abf64309d16b
// "Wire AgentWearablesUpdate and Current Outfit Folder sync"
// (ViewerSession +110/-50, AisClient +38, InventoryRepository
// +13, UdpInventoryDataSource +30, Models +11/-1, Messages
// +3/-2; ThemedToolChrome disabled-chip colour hunk is UI
// chrome, not this contract). PR #59 carried the same title
// and merged earlier (46ea14d6); PR #69 is a distinct later
// delta on top, not a duplicate — this cycle mirrors the
// #69 delta only. macOS translation: pure policy for the
// desktop outfit window / menu-bar actions; live session,
// AIS transport and UDP sender are base verbs (catch-up),
// nothing faked live here. Filter tabs remain the live
// consumer (cycle 420).

extension MacInventoryState {
    /// PR #69 `resolveLinkedItem`: non-link returns itself;
    /// link with no target id returns itself; loaded target
    /// returns the target; UNLOADED target synthesizes an
    /// unwrapped item — id = target id, assetType inferred
    /// (invType 18: body-part slot code -> 13 else 5, so a
    /// SHAPE code-0 link reads 13 here, unlike
    /// `effectiveAssetType`; invType 6 -> 6; else the link's
    /// own assetType), assetId = worn entry matching the
    /// target id, else nil. Other fields copy the link.
    public func resolveLinkedItemSession(_ item: MacInventoryItem, worn: [MacWornWearable]) -> MacInventoryItem {
        if item.assetType != 24 { return item }
        guard let targetId = item.assetId else { return item }
        if let loaded = findItem(targetId) { return loaded }
        let inferred: Int
        switch item.invType {
        case 18:
            inferred = MacWearableType.fromCode(item.flags & 0xFF)?.isBodyPart == true ? 13 : 5
        case 6:
            inferred = 6
        default:
            inferred = item.assetType
        }
        return MacInventoryItem(
            id: targetId, parentId: item.parentId, name: item.name,
            assetType: inferred, invType: item.invType,
            description: item.description,
            assetId: worn.first(where: { $0.itemId == targetId })?.assetId,
            flags: item.flags,
            creatorId: item.creatorId, ownerId: item.ownerId,
            lastOwnerId: item.lastOwnerId, groupId: item.groupId,
            groupOwned: item.groupOwned, baseMask: item.baseMask,
            ownerMask: item.ownerMask, groupMask: item.groupMask,
            everyoneMask: item.everyoneMask,
            nextOwnerMask: item.nextOwnerMask,
            saleType: item.saleType, salePrice: item.salePrice,
            creationDate: item.creationDate, crc32: item.crc32)
    }
}

public enum MacAgentWearablesCofSync {
    /// PR #69: wearable serial resets to 1 on login-state
    /// reset and on logout/disconnect teardown.
    public static let wearableSerialAfterReset: Int64 = 1

    /// PR #69 `AgentWearablesUpdate` parse guards: missing
    /// count byte -> 0 entries; each entry needs 33 bytes
    /// (item UUID + asset UUID + type byte), truncated tail
    /// stops the loop (entries before it still parse).
    public static func agentWearablesEntryCount(hasCountByte: Bool, declaredCount: Int, bytesAfterCount: Int) -> Int {
        if !hasCountByte { return 0 }
        return min(max(declaredCount, 0), max(bytesAfterCount, 0) / 33)
    }

    /// PR #69 `removeWearable(type)` is an alias for
    /// `takeOffWearable(type)` — same mandatory/RLVa guards.
    public static func removeWearableSlot(_ slot: MacWearableType) -> MacWearableType { slot }

    // MARK: COF sync serialization (PR #69 cofSyncMutex)

    public enum CofSyncOperation: Equatable {
        case removeLinks(linkCount: Int)
        case syncLinks
        case takeOffStaleRemoval
        case detachStaleRemoval(linkCount: Int)
    }

    public struct CofSyncPlan: Equatable {
        public let acquiresMutex: Bool
        /// Stale-link set is (re)computed after acquiring —
        /// take-off does this; detach computes before calling
        /// the locked remove; sync reads COF inside the lock.
        public let computesStaleInsideLock: Bool
    }

    /// All COF link mutation is serialized on one mutex;
    /// empty remove returns before locking (PR #69).
    public static func cofSyncPlan(_ op: CofSyncOperation) -> CofSyncPlan {
        switch op {
        case .removeLinks(let n):
            return CofSyncPlan(acquiresMutex: n > 0, computesStaleInsideLock: false)
        case .syncLinks, .takeOffStaleRemoval:
            return CofSyncPlan(acquiresMutex: true, computesStaleInsideLock: true)
        case .detachStaleRemoval(let n):
            return CofSyncPlan(acquiresMutex: n > 0, computesStaleInsideLock: false)
        }
    }

    /// Stale COF links for a removed worn item: entry id is
    /// the item, or an AT_LINK pointing at it.
    public static func staleCofLinkIds(cofItems: [MacInventoryItem], removedItemId: String) -> [String] {
        cofItems.filter { $0.id == removedItemId || ($0.assetType == 24 && $0.assetId == removedItemId) }.map { $0.id }
    }

    // MARK: createLink (AIS-first, UDP fallback — PR #69)

    /// Link creation plan: repository tries AISv3
    /// `POST category/<folderId>` with
    /// `{"links":[{linked_id,type,inv_type,name,desc}]}`
    /// (name/desc untruncated in PR #69), falls back to UDP
    /// `LinkInventoryItem`; UDP path returns the target id.
    /// Defaults: assetType 24 (AT_LINK), invType 18.
    public struct CreateLinkPlan: Equatable {
        public let folderId: String
        public let targetId: String
        public let assetType: Int
        public let invType: Int
        public let name: String
        public let description: String
        public var aisPath: String { "category/\(folderId)" }
        public var udpLogLine: String {
            "UDP:LinkInventoryItem(folderId=\(folderId), targetId=\(targetId), assetType=\(assetType), invType=\(invType), name=\(name))"
        }
        public var udpReturnedId: String { targetId }
    }

    public static func createLinkPlan(folderId: String, targetId: String, assetType: Int = 24, invType: Int = 18, name: String, description: String = "") -> CreateLinkPlan {
        CreateLinkPlan(folderId: folderId, targetId: targetId, assetType: assetType, invType: invType, name: name, description: description)
    }

    /// Session return: parse the repository's returned id as
    /// a UUID; unparseable/absent -> fresh random UUID
    /// (caller supplies it; policy only).
    public static func createLinkReturnedId(returned: String?, randomId: String) -> String {
        if let returned, UUID(uuidString: returned) != nil { return returned }
        return randomId
    }

    // MARK: detach routing (PR #69 detachInventoryItem)

    public enum DetachDecision: Equatable {
        /// Item is a worn wearable (directly, or via its COF
        /// link target): route to take-off for that slot,
        /// inheriting mandatory-body-part and RLVa
        /// `@remoutfit` guards.
        case takeOffWearable(slot: MacWearableType)
        case refuseRlva(message: String)
        /// Detach the COF link's target (or the item itself),
        /// then remove stale COF links under the COF mutex.
        case detach(targetId: String, staleCofLinkIds: [String])
    }

    public static func detachDecision(itemId: String, cofItems: [MacInventoryItem], worn: [MacWornWearable], canDetach: Bool) -> DetachDecision {
        if let direct = worn.first(where: { $0.itemId == itemId }) {
            return .takeOffWearable(slot: direct.wearableType)
        }
        if let cofLink = cofItems.first(where: { $0.id == itemId }),
           let targetId = cofLink.assetId,
           let viaCof = worn.first(where: { $0.itemId == targetId }) {
            return .takeOffWearable(slot: viaCof.wearableType)
        }
        if !canDetach {
            return .refuseRlva(message: "Detaching is restricted by RLVa")
        }
        let targetId = cofItems.first(where: { $0.id == itemId && $0.assetType == 24 })?.assetId ?? itemId
        let stale = cofItems.filter {
            $0.id == itemId || $0.id == targetId || ($0.assetType == 24 && $0.assetId == targetId)
        }.map { $0.id }
        return .detach(targetId: targetId, staleCofLinkIds: stale)
    }

    /// PR #69 saved-outfit addition: worn wearables not yet
    /// linked into the new outfit folder get AT_LINK links
    /// (invType 18, name = worn name else slot label, empty
    /// description); null-UUID worn entries skipped; dedupe
    /// against already-linked target ids, first wins.
    public static func savedOutfitWornLinkPlan(worn: [MacWornWearable], alreadyLinkedTargetIds: Set<String>) -> [(targetId: String, assetType: Int, invType: Int, name: String, description: String)] {
        var seen = alreadyLinkedTargetIds
        var plan: [(targetId: String, assetType: Int, invType: Int, name: String, description: String)] = []
        for entry in worn {
            if entry.itemId == macNullUuid { continue }
            if !seen.insert(entry.itemId).inserted { continue }
            plan.append((targetId: entry.itemId, assetType: 24, invType: 18,
                         name: entry.name.isEmpty ? entry.wearableType.label : entry.name,
                         description: ""))
        }
        return plan
    }
}

/// Pinned cycle-422 vectors (16c129fb delta; not executed —
/// no Xcode; Apple proof pending).
public enum MacAgentWearablesCofSync422TestVectors {
    public static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) { if !ok { failures.append(name) } }
        func item(_ id: String, _ asset: Int, inv: Int = 18, flags: Int = 0, assetId: String? = nil, name: String = "x") -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: "f", name: name, assetType: asset, invType: inv, description: "", assetId: assetId, flags: flags)
        }
        // Mandatory set + RLVa names + type alias (Models).
        check("mandatory", MacWearableType.shape.isMandatoryBodyPart && MacWearableType.eyes.isMandatoryBodyPart
            && !MacWearableType.shirt.isMandatoryBodyPart && !MacWearableType.tattoo.isMandatoryBodyPart
            && !MacWearableType.universal.isMandatoryBodyPart)
        check("rlvaNames", MacWearableType.alpha.rlvaName == "alpha" && MacWearableType.universal.rlvaName == "universal"
            && MacWearableType.jacket.rlvaName == "jacket")
        let wornShirt = MacWornWearable(wearableType: .shirt, itemId: "shirt", assetId: "asset-shirt", name: "Shirt")
        check("wornTypeAlias", wornShirt.type == .shirt && !wornShirt.isMandatoryBodyPart)
        // Serial reset + parse guards.
        check("serialReset", MacAgentWearablesCofSync.wearableSerialAfterReset == 1)
        check("parseNoCount", MacAgentWearablesCofSync.agentWearablesEntryCount(hasCountByte: false, declaredCount: 5, bytesAfterCount: 200) == 0)
        check("parseTruncated", MacAgentWearablesCofSync.agentWearablesEntryCount(hasCountByte: true, declaredCount: 3, bytesAfterCount: 70) == 2)
        check("parseExact", MacAgentWearablesCofSync.agentWearablesEntryCount(hasCountByte: true, declaredCount: 2, bytesAfterCount: 66) == 2)
        // resolveLinkedItem synthesis.
        let shirt = item("shirt", 5, flags: 4, assetId: "asset-shirt")
        let state = MacInventoryState(items: ["f": [shirt]])
        let linkLoaded = item("l1", 24, flags: 4, assetId: "shirt")
        check("resolveLoaded", state.resolveLinkedItemSession(linkLoaded, worn: []).id == "shirt")
        let linkShapeGone = item("l2", 24, flags: 0, assetId: "gone-shape")
        let synthShape = state.resolveLinkedItemSession(linkShapeGone, worn: [MacWornWearable(wearableType: .shape, itemId: "gone-shape", assetId: "asset-shape")])
        check("resolveSynthShape13", synthShape.id == "gone-shape" && synthShape.assetType == 13 && synthShape.assetId == "asset-shape")
        let linkShirtGone = item("l3", 24, flags: 4, assetId: "gone-shirt")
        check("resolveSynthCloth5", state.resolveLinkedItemSession(linkShirtGone, worn: []).assetType == 5
            && state.resolveLinkedItemSession(linkShirtGone, worn: []).assetId == nil)
        let linkObjGone = item("l4", 24, inv: 6, assetId: "gone-obj")
        check("resolveSynthObj6", state.resolveLinkedItemSession(linkObjGone, worn: []).assetType == 6)
        let linkOtherGone = item("l5", 24, inv: 7, assetId: "gone-note")
        check("resolveSynthOtherKeeps24", state.resolveLinkedItemSession(linkOtherGone, worn: []).assetType == 24)
        check("resolveNoTargetSelf", state.resolveLinkedItemSession(item("l6", 24), worn: []).id == "l6")
        check("resolveNonLinkSelf", state.resolveLinkedItemSession(shirt, worn: []).id == "shirt")
        // COF mutex plan + stale ids.
        check("cofEmptyNoLock", !MacAgentWearablesCofSync.cofSyncPlan(.removeLinks(linkCount: 0)).acquiresMutex)
        check("cofSyncLocked", MacAgentWearablesCofSync.cofSyncPlan(.syncLinks).acquiresMutex
            && MacAgentWearablesCofSync.cofSyncPlan(.syncLinks).computesStaleInsideLock)
        check("cofTakeOffInside", MacAgentWearablesCofSync.cofSyncPlan(.takeOffStaleRemoval).computesStaleInsideLock)
        let cof = [item("shirt", 5, flags: 4), item("cl1", 24, flags: 4, assetId: "shirt"), item("cl2", 24, flags: 8, assetId: "jacket")]
        check("staleIds", MacAgentWearablesCofSync.staleCofLinkIds(cofItems: cof, removedItemId: "shirt") == ["shirt", "cl1"])
        // createLink plan.
        let plan = MacAgentWearablesCofSync.createLinkPlan(folderId: "cof", targetId: "shirt", name: "Shirt")
        check("createLinkDefaults", plan.assetType == 24 && plan.invType == 18 && plan.aisPath == "category/cof" && plan.udpReturnedId == "shirt")
        check("createLinkLog", plan.udpLogLine == "UDP:LinkInventoryItem(folderId=cof, targetId=shirt, assetType=24, invType=18, name=Shirt)")
        check("createLinkReturned", MacAgentWearablesCofSync.createLinkReturnedId(returned: "11111111-0000-4000-8000-000000000001", randomId: "rand") == "11111111-0000-4000-8000-000000000001"
            && MacAgentWearablesCofSync.createLinkReturnedId(returned: "junk", randomId: "rand") == "rand"
            && MacAgentWearablesCofSync.createLinkReturnedId(returned: nil, randomId: "rand") == "rand")
        // Detach routing.
        check("detachWornDirect", MacAgentWearablesCofSync.detachDecision(itemId: "shirt", cofItems: cof, worn: [wornShirt], canDetach: true) == .takeOffWearable(slot: .shirt))
        check("detachWornViaCof", MacAgentWearablesCofSync.detachDecision(itemId: "cl1", cofItems: cof, worn: [wornShirt], canDetach: true) == .takeOffWearable(slot: .shirt))
        check("detachRlva", MacAgentWearablesCofSync.detachDecision(itemId: "obj", cofItems: cof, worn: [], canDetach: false) == .refuseRlva(message: "Detaching is restricted by RLVa"))
        check("detachCofTarget", MacAgentWearablesCofSync.detachDecision(itemId: "cl2", cofItems: cof, worn: [], canDetach: true) == .detach(targetId: "jacket", staleCofLinkIds: ["cl2"]))
        check("detachPlain", MacAgentWearablesCofSync.detachDecision(itemId: "obj", cofItems: cof, worn: [], canDetach: true) == .detach(targetId: "obj", staleCofLinkIds: []))
        check("removeAlias", MacAgentWearablesCofSync.removeWearableSlot(.jacket) == .jacket)
        // Saved-outfit worn links.
        let wornPlan = MacAgentWearablesCofSync.savedOutfitWornLinkPlan(
            worn: [wornShirt, MacWornWearable(wearableType: .shape, itemId: macNullUuid),
                   MacWornWearable(wearableType: .jacket, itemId: "jacket")],
            alreadyLinkedTargetIds: ["shirt"])
        check("savedWornPlan", wornPlan.count == 1 && wornPlan.first?.targetId == "jacket"
            && wornPlan.first?.assetType == 24 && wornPlan.first?.invType == 18
            && wornPlan.first?.name == "Jacket" && wornPlan.first?.description == "")
        return failures
    }
}

// MARK: - AgentWearablesUpdate / COF foundation — Android 46ea14d6 (cycle 423)
//
// Mirror of Android PR #59 merge 46ea14d6dba81f3f0d77d3616222c9c693d20d64
// "Wire AgentWearablesUpdate and Current Outfit Folder sync"
// (+1346/-100: ViewerSession +480/-41, Messages +45, Wire +1,
// Models +11, RlvaEngine +5/-1, UI +188/-51, tests +603;
// ThemedToolChrome hunk is Android UI chrome, out of scope).
// This is the distinct foundation PR #69 (cycle 422) built on:
// wire codec, worn-map state, wear/take-off/outfit plans and
// COF add-items sync that cycles 420-422 did not carry. Where
// PR #69 later changed behaviour (serial reset, parse guards,
// link synthesis, mutex, untruncated createLink returning the
// target id), the 422 policy above governs; foundation quirks
// that differ are named as such below, not silently unified.
// macOS translation: pure policy for the desktop outfit window
// / inventory context menus / menu-bar actions (mouse+keyboard,
// multi-window); live session, AIS transport and UDP sender are
// base verbs (catch-up), nothing faked live here.

public enum MacAgentWearablesFoundation {
    /// `FT_CURRENT_OUTFIT = 46`, `AT_LINK = 24`,
    /// `AT_LINK_FOLDER = 25` (ViewerSession companion, PR #59).
    public static let ftCurrentOutfit = 46
    public static let atLink = 24
    public static let atLinkFolder = 25
    /// Low message numbers: AgentWearablesRequest 381,
    /// AgentWearablesUpdate 382 (added PR #59), AgentIsNowWearing 383.
    public static let msgAgentWearablesRequestLow = 381
    public static let msgAgentWearablesUpdateLow = 382
    public static let msgAgentIsNowWearingLow = 383

    /// COF folder: first folder with `typeDefault == 46`.
    public static func currentOutfitFolderId(state: MacInventoryState) -> String? {
        state.folders.values.first(where: { $0.typeDefault == ftCurrentOutfit })?.id
    }

    // MARK: Wire codec (Messages.kt / Wire.kt, PR #59)

    public struct WireEntry: Equatable {
        public let itemId: String
        public let assetId: String
        public let typeCode: Int
        public init(itemId: String, assetId: String, typeCode: Int) {
            self.itemId = itemId; self.assetId = assetId; self.typeCode = typeCode
        }
    }

    public struct EncodePlan: Equatable {
        public let serialNum: Int64
        public let entries: [WireEntry]
        public var count: Int { entries.count }
    }

    /// Outbound AgentWearablesUpdate (Low 382, zerocoded):
    /// agent/session UUIDs, u32 serial, u8 count, then per
    /// entry item UUID + asset UUID + u8 slot code. The list
    /// is truncated to the first 255 entries, order as given
    /// (sorting is the transmit step's job, below).
    public static func encodePlan(serialNum: Int64, wearables: [MacWornWearable]) -> EncodePlan {
        EncodePlan(serialNum: serialNum, entries: wearables.prefix(255).map {
            WireEntry(itemId: $0.itemId, assetId: $0.assetId, typeCode: $0.wearableType.code & 0xFF)
        })
    }

    /// Inbound parse (PR #59 form; PR #69 guards are cycle
    /// 422): entries with an unknown slot code are skipped,
    /// the rest keep wire order with blank names.
    public static func decodeEntries(_ entries: [WireEntry]) -> [MacWornWearable] {
        entries.compactMap { entry in
            guard let slot = MacWearableType.fromCode(entry.typeCode) else { return nil }
            return MacWornWearable(wearableType: slot, itemId: entry.itemId, assetId: entry.assetId)
        }
    }

    // MARK: Worn-map state (ViewerSession, PR #59)

    public struct ServerUpdateResult: Equatable {
        public let accepted: Bool
        /// Worn slots after the update, sorted by slot code
        /// for the desktop outfit window list.
        public let worn: [MacWornWearable]
        public let nextSerial: Int64
    }

    /// Apply a server AgentWearablesUpdate: ignored unless the
    /// agent id matches self or is the null UUID; serial
    /// advances to max(current, incoming + 1) and never goes
    /// backwards; null-item entries skipped; a duplicate slot
    /// keeps the LAST entry; the map is replaced wholesale.
    /// Name: entry name, else loaded inventory item name, else
    /// the previous worn name for the same slot+item, else the
    /// slot label.
    public static func applyServerUpdate(
        messageAgentId: String, selfAgentId: String, serialNum: Int64,
        entries: [MacWornWearable], existing: [MacWornWearable],
        state: MacInventoryState, currentSerial: Int64
    ) -> ServerUpdateResult {
        guard messageAgentId == selfAgentId || messageAgentId == macNullUuid else {
            return ServerUpdateResult(accepted: false, worn: existing, nextSerial: currentSerial)
        }
        var bySlot: [MacWearableType: MacWornWearable] = [:]
        for entry in entries where entry.itemId != macNullUuid {
            let name: String
            if !entry.name.isEmpty {
                name = entry.name
            } else if let loaded = state.findItem(entry.itemId) {
                name = loaded.name
            } else if let prev = existing.first(where: { $0.wearableType == entry.wearableType && $0.itemId == entry.itemId }), !prev.name.isEmpty {
                name = prev.name
            } else {
                name = entry.wearableType.label
            }
            bySlot[entry.wearableType] = MacWornWearable(
                wearableType: entry.wearableType, itemId: entry.itemId,
                assetId: entry.assetId, name: name)
        }
        return ServerUpdateResult(
            accepted: true,
            worn: bySlot.values.sorted { $0.wearableType.code < $1.wearableType.code },
            nextSerial: max(currentSerial, serialNum + 1))
    }

    public struct RequestOncePlan: Equatable {
        public let sendRequest: Bool
        public let syncedFromServer: Bool
    }

    /// On connect, request wearables once: only while
    /// connected and not yet synced; the synced flag is set
    /// BEFORE the send, so a missing circuit still consumes
    /// the one request (PR #59 quirk, mirrored).
    public static func requestOncePlan(connected: Bool, syncedFromServer: Bool) -> RequestOncePlan {
        if connected && !syncedFromServer {
            return RequestOncePlan(sendRequest: true, syncedFromServer: true)
        }
        return RequestOncePlan(sendRequest: false, syncedFromServer: syncedFromServer)
    }

    /// Login-state reset / teardown (PR #59): worn map emptied
    /// and synced flag cleared. The serial is NOT reset here;
    /// that reset arrived with PR #69 (cycle 422).
    public static func resetPlan() -> (worn: [MacWornWearable], syncedFromServer: Bool) {
        (worn: [], syncedFromServer: false)
    }

    public struct TransmitPlan: Equatable {
        public let serialNum: Int64
        public let nextSerial: Int64
        /// AgentWearablesUpdate entries, sorted by slot code.
        public let entries: [WireEntry]
        /// AgentIsNowWearing pairs (itemId, slot code), same order.
        public let nowWearingItemIds: [String]
        public let nowWearingCodes: [Int]
    }

    /// Transmit worn wearables: sort by slot code, send
    /// AgentWearablesUpdate with the current serial (then
    /// increment), then AgentIsNowWearing with the same list.
    public static func transmitPlan(worn: [MacWornWearable], currentSerial: Int64) -> TransmitPlan {
        let sorted = worn.sorted { $0.wearableType.code < $1.wearableType.code }
        return TransmitPlan(
            serialNum: currentSerial, nextSerial: currentSerial + 1,
            entries: sorted.map { WireEntry(itemId: $0.itemId, assetId: $0.assetId, typeCode: $0.wearableType.code) },
            nowWearingItemIds: sorted.map { $0.itemId },
            nowWearingCodes: sorted.map { $0.wearableType.code })
    }

    // MARK: Link + slot resolution (PR #59 forms)

    /// PR #59 `resolveLinkedItem`: SINGLE step — a non-link
    /// returns itself, a link with no target id returns
    /// itself, a loaded target returns the target, an unloaded
    /// target returns the link itself. (Cycle 420 follows the
    /// chain; cycle 422 synthesizes. All three are kept,
    /// named by the Android form they mirror.)
    public static func resolveLinkedItemFoundation(state: MacInventoryState, item: MacInventoryItem) -> MacInventoryItem {
        if item.assetType != atLink { return item }
        guard let targetId = item.assetId else { return item }
        return state.findItem(targetId) ?? item
    }

    /// PR #59 `resolveWearableType`: resolve one link step,
    /// then clothing (5) takes a non-body-part code else
    /// SHIRT (flags 0 never overwrites SHAPE), body part (13)
    /// takes a body-part code else SHAPE, anything else —
    /// including a still-unresolved link — is nil.
    public static func resolveWearableTypeFoundation(state: MacInventoryState, item: MacInventoryItem) -> MacWearableType? {
        let resolved = resolveLinkedItemFoundation(state: state, item: item)
        switch resolved.assetType {
        case 13:
            if let slot = MacWearableType.fromCode(resolved.flags & 0xFF), slot.isBodyPart { return slot }
            return .shape
        case 5:
            if let slot = MacWearableType.fromCode(resolved.flags & 0xFF), !slot.isBodyPart { return slot }
            return .shirt
        default:
            return nil
        }
    }

    // MARK: RLVa outfit guards (RlvaEngine, PR #59)

    /// Layer-specific `@addoutfit` / `@remoutfit` checks:
    /// a blanket restriction blocks every layer; a
    /// layer-named restriction blocks only that layer.
    /// `canModifyOutfit` is the blanket add AND remove check.
    public static func canAddOutfit(restrictions: Set<String>, layerName: String = "") -> Bool {
        !restrictions.contains("addoutfit")
            && (layerName.isEmpty || !restrictions.contains("addoutfit:\(layerName)"))
    }
    public static func canRemoveOutfit(restrictions: Set<String>, layerName: String = "") -> Bool {
        !restrictions.contains("remoutfit")
            && (layerName.isEmpty || !restrictions.contains("remoutfit:\(layerName)"))
    }
    public static func canModifyOutfit(restrictions: Set<String>) -> Bool {
        canAddOutfit(restrictions: restrictions) && canRemoveOutfit(restrictions: restrictions)
    }

    // MARK: Wear / take-off decisions (ViewerSession, PR #59)

    public enum WearDecision: Equatable {
        case wear(slot: MacWearableType, record: MacWornWearable, replacedItemId: String?)
        /// Object/mesh (6/49) routes to attach at point 0.
        case attach(itemId: String)
        case refuseRlva(message: String)
        case unsupported
    }

    /// `wearItem`: resolve one link step; a wearable slot
    /// needs `@addoutfit:<layer>` and, when replacing,
    /// `@remoutfit:<layer>`; the worn record takes the
    /// resolved id/asset (null UUID when absent) and name
    /// (slot label when blank); a replaced different item is
    /// reported for COF stale-link removal. Non-wearable
    /// object/mesh attaches; anything else is refused.
    public static func wearDecision(
        state: MacInventoryState, item: MacInventoryItem,
        worn: [MacWornWearable], restrictions: Set<String>
    ) -> WearDecision {
        let resolved = resolveLinkedItemFoundation(state: state, item: item)
        guard let slot = resolveWearableTypeFoundation(state: state, item: item) else {
            if resolved.assetType == 6 || resolved.assetType == 49 {
                return .attach(itemId: resolved.id)
            }
            return .unsupported
        }
        let existing = worn.first(where: { $0.wearableType == slot })
        if !canAddOutfit(restrictions: restrictions, layerName: slot.rlvaName)
            || (existing != nil && !canRemoveOutfit(restrictions: restrictions, layerName: slot.rlvaName)) {
            return .refuseRlva(message: "Outfit changes are restricted by RLVa")
        }
        let record = MacWornWearable(
            wearableType: slot, itemId: resolved.id,
            assetId: resolved.assetId ?? macNullUuid,
            name: resolved.name.isEmpty ? slot.label : resolved.name)
        let replaced = existing.flatMap { $0.itemId != resolved.id ? $0.itemId : nil }
        return .wear(slot: slot, record: record, replacedItemId: replaced)
    }

    public enum TakeOffDecision423: Equatable {
        case takeOff(slot: MacWearableType, removedItemId: String, staleCofLinkIds: [String])
        case refuseMandatory(message: String)
        case refuseRlva(message: String)
        case notWorn
    }

    /// `takeOffWearable(slot)`: mandatory body parts refuse
    /// first (exact Android notice), then the layer
    /// `@remoutfit` guard, then an unworn slot is a no-op;
    /// stale COF links are the entry itself or an AT_LINK to it.
    public static func takeOffDecision(
        slot: MacWearableType, worn: [MacWornWearable],
        cofItems: [MacInventoryItem], restrictions: Set<String>
    ) -> TakeOffDecision423 {
        if slot.isBodyPart {
            return .refuseMandatory(message: "Cannot remove required body part (\(slot.label)) without a replacement")
        }
        if !canRemoveOutfit(restrictions: restrictions, layerName: slot.rlvaName) {
            return .refuseRlva(message: "Removing \(slot.label) is restricted by RLVa")
        }
        guard let existing = worn.first(where: { $0.wearableType == slot }) else { return .notWorn }
        return .takeOff(slot: slot, removedItemId: existing.itemId,
                         staleCofLinkIds: MacAgentWearablesCofSync.staleCofLinkIds(cofItems: cofItems, removedItemId: existing.itemId))
    }

    public enum TakeOffItemDecision: Equatable {
        case takeOffSlot(MacWearableType)
        /// Not in the worn map but linked in COF: remove just
        /// that COF entry and re-sync appearance.
        case removeCofEntry(entryId: String)
        case refuseMandatory(message: String)
        case refuseRlva(message: String)
        case notFound
    }

    /// `takeOffWearableItem(itemId)`: worn-map hit delegates
    /// to the slot take-off; else a COF entry matching by id
    /// or AT_LINK target resolves to a slot — mandatory and
    /// RLVa guards still apply — and only that entry is
    /// removed; a COF entry with no slot, or no match, fails.
    public static func takeOffItemDecision(
        state: MacInventoryState, itemId: String, worn: [MacWornWearable],
        cofItems: [MacInventoryItem], restrictions: Set<String>
    ) -> TakeOffItemDecision {
        if let hit = worn.first(where: { $0.itemId == itemId }) {
            return .takeOffSlot(hit.wearableType)
        }
        guard let cofItem = cofItems.first(where: { $0.id == itemId || ($0.assetType == atLink && $0.assetId == itemId) }),
              let slot = resolveWearableTypeFoundation(state: state, item: cofItem) else {
            return .notFound
        }
        if slot.isBodyPart {
            return .refuseMandatory(message: "Cannot remove required body part (\(slot.label)) without a replacement")
        }
        if !canRemoveOutfit(restrictions: restrictions, layerName: slot.rlvaName) {
            return .refuseRlva(message: "Removing \(slot.label) is restricted by RLVa")
        }
        return .removeCofEntry(entryId: cofItem.id)
    }

    /// `attachInventoryItem` routing: clothing/body part
    /// routes to wear; otherwise the blanket `@addoutfit`
    /// guard gates the rez (point 0 = default).
    public enum AttachDecision: Equatable {
        case wearItem(itemId: String)
        case rez(itemId: String, attachmentPoint: Int)
        case refuseRlva(message: String)
    }
    public static func attachDecision(
        state: MacInventoryState, item: MacInventoryItem,
        attachmentPoint: Int = 0, restrictions: Set<String>
    ) -> AttachDecision {
        let resolved = resolveLinkedItemFoundation(state: state, item: item)
        if resolved.assetType == 5 || resolved.assetType == 13 {
            return .wearItem(itemId: resolved.id)
        }
        if !canAddOutfit(restrictions: restrictions) {
            return .refuseRlva(message: "Outfit changes are restricted by RLVa")
        }
        return .rez(itemId: resolved.id, attachmentPoint: attachmentPoint)
    }

    // MARK: COF add-items sync (ViewerSession, PR #59)

    public struct CofLinkPlan: Equatable {
        public let targetId: String
        public let assetType: Int
        public let invType: Int
        public let name: String
        public let description: String
    }

    public struct CofAddPlan: Equatable {
        /// Stale links for replaced items, removed first.
        public let staleLinkIds: [String]
        /// New AT_LINK entries to create (already-linked skipped).
        public let links: [CofLinkPlan]
        /// Old AT_LINK_FOLDER entries removed when a base
        /// outfit folder link replaces them.
        public let oldFolderLinkIds: [String]
        public let folderLink: CofLinkPlan?
    }

    /// `syncCofAddItems`: replaced items' stale COF links go
    /// first; each item resolves one link step, skips when
    /// already linked (entry id or AT_LINK target), and links
    /// with invType 18 for clothing/body part else its own
    /// invType; a base outfit folder removes old folder links
    /// and adds one AT_LINK_FOLDER (invType 8, empty desc).
    /// Note the already-linked check reads the COF snapshot
    /// taken AFTER stale removal — callers pass that snapshot.
    public static func cofAddPlan(
        state: MacInventoryState, cofItemsAfterStaleRemoval: [MacInventoryItem],
        itemsToLink: [MacInventoryItem], replacedItemIds: Set<String>,
        baseOutfitFolder: MacInventoryFolder?
    ) -> CofAddPlan {
        let stale = cofItemsAfterStaleRemoval.filter {
            replacedItemIds.contains($0.id)
                || ($0.assetType == atLink && $0.assetId.map { replacedItemIds.contains($0) } == true)
        }.map { $0.id }
        var links: [CofLinkPlan] = []
        for raw in itemsToLink {
            let target = resolveLinkedItemFoundation(state: state, item: raw)
            let already = cofItemsAfterStaleRemoval.contains {
                $0.id == target.id || ($0.assetType == atLink && $0.assetId == target.id)
            }
            if already { continue }
            links.append(CofLinkPlan(
                targetId: target.id, assetType: atLink,
                invType: (target.assetType == 5 || target.assetType == 13) ? 18 : target.invType,
                name: target.name, description: target.description))
        }
        var oldFolder: [String] = []
        var folderLink: CofLinkPlan? = nil
        if let folder = baseOutfitFolder {
            oldFolder = cofItemsAfterStaleRemoval.filter { $0.assetType == atLinkFolder }.map { $0.id }
            folderLink = CofLinkPlan(targetId: folder.id, assetType: atLinkFolder,
                                     invType: 8, name: folder.name, description: "")
        }
        return CofAddPlan(staleLinkIds: stale, links: links,
                          oldFolderLinkIds: oldFolder, folderLink: folderLink)
    }

    /// PR #59 `createInventoryLink` foundation form: AISv3
    /// `category/<folderId>` payload truncates name/desc to
    /// 254 characters (PR #69 dropped the truncation — cycle
    /// 422 plan); ANY AIS failure (capability, HTTP, other)
    /// falls through to UDP LinkInventoryItem; the UDP path
    /// returns a fresh random UUID, not the target id
    /// (PR #69 changed that too).
    public struct CreateLinkFoundationPlan: Equatable {
        public let aisPath: String
        public let name: String
        public let description: String
        public let fallsBackToUdpOnAnyAisFailure: Bool
        public let udpReturnsRandomId: Bool
    }
    public static func createLinkFoundationPlan(folderId: String, name: String, description: String = "") -> CreateLinkFoundationPlan {
        CreateLinkFoundationPlan(
            aisPath: "category/\(folderId)",
            name: String(name.prefix(254)),
            description: String(description.prefix(254)),
            fallsBackToUdpOnAnyAisFailure: true,
            udpReturnsRandomId: true)
    }

    // MARK: Outfit-folder wear plans (ViewerSession, PR #59)

    public struct OutfitFolderPlan: Equatable {
        public let refusedRlva: Bool
        /// Slots applied, in folder order (RLVa-skipped omitted).
        public let appliedSlots: [MacWearableType]
        public let attachmentItemIds: [String]
        /// Worn item ids displaced (replace sweep + per-slot).
        public let removedItemIds: [String]
        /// COF entries to stale-remove in replace mode.
        public let staleCofLinkIds: [String]
        /// COF attachment targets to detach in replace mode.
        public let detachItemIds: [String]
        public let transmitWearables: Bool
        public let baseFolderLink: Bool
    }

    /// `wearOutfitFolder(replace)`: replace needs blanket
    /// modify, add-only needs blanket add; folder items
    /// resolve one link step and split wearable vs
    /// object/mesh (6/49) attachment, the rest ignored.
    /// Replace preserves mandatory body parts unless replaced,
    /// stale-removes COF folder links and non-body-part
    /// wearable links, detaches COF attachments; per-slot
    /// RLVa guards skip individual layers. Transmit only when
    /// something applied or was removed; the base-folder COF
    /// link is written only in replace mode.
    public static func outfitFolderPlan(
        state: MacInventoryState, folderItems: [MacInventoryItem],
        worn: [MacWornWearable], cofItems: [MacInventoryItem],
        replace: Bool, restrictions: Set<String>
    ) -> OutfitFolderPlan {
        let allowed = replace ? canModifyOutfit(restrictions: restrictions)
                              : canAddOutfit(restrictions: restrictions)
        guard allowed else {
            return OutfitFolderPlan(refusedRlva: true, appliedSlots: [], attachmentItemIds: [],
                                    removedItemIds: [], staleCofLinkIds: [], detachItemIds: [],
                                    transmitWearables: false, baseFolderLink: false)
        }
        var wearableItems: [(MacWearableType, MacInventoryItem)] = []
        var attachments: [MacInventoryItem] = []
        for raw in folderItems {
            let item = resolveLinkedItemFoundation(state: state, item: raw)
            if let slot = resolveWearableTypeFoundation(state: state, item: raw) {
                wearableItems.append((slot, item))
            } else if item.assetType == 6 || item.assetType == 49 {
                attachments.append(item)
            }
        }
        var updated: [MacWearableType: MacWornWearable] = [:]
        var removed: [String] = []
        var stale: [String] = []
        var detach: [String] = []
        if replace {
            for entry in worn {
                if entry.wearableType.isBodyPart {
                    updated[entry.wearableType] = entry
                } else {
                    removed.append(entry.itemId)
                }
            }
            for entry in cofItems {
                let resolved = resolveLinkedItemFoundation(state: state, item: entry)
                let slot = resolveWearableTypeFoundation(state: state, item: entry)
                if entry.assetType == atLinkFolder {
                    stale.append(entry.id)
                } else if let slot, !slot.isBodyPart {
                    stale.append(entry.id)
                } else if resolved.assetType == 6 || resolved.assetType == 49 {
                    detach.append(resolved.id)
                    stale.append(entry.id)
                }
            }
        } else {
            for entry in worn { updated[entry.wearableType] = entry }
        }
        var applied: [MacWearableType] = []
        for (slot, item) in wearableItems {
            let prev = updated[slot]
            if !canAddOutfit(restrictions: restrictions, layerName: slot.rlvaName)
                || (prev != nil && !canRemoveOutfit(restrictions: restrictions, layerName: slot.rlvaName)) {
                continue
            }
            if let prev, prev.itemId != item.id { removed.append(prev.itemId) }
            updated[slot] = MacWornWearable(wearableType: slot, itemId: item.id,
                                            assetId: item.assetId ?? macNullUuid,
                                            name: item.name.isEmpty ? slot.label : item.name)
            applied.append(slot)
        }
        return OutfitFolderPlan(
            refusedRlva: false, appliedSlots: applied,
            attachmentItemIds: attachments.map { $0.id },
            removedItemIds: removed, staleCofLinkIds: stale,
            detachItemIds: detach,
            transmitWearables: !applied.isEmpty || !removed.isEmpty,
            baseFolderLink: replace)
    }

    /// `wearFolderOutfitItems`: blanket `@addoutfit` gate
    /// (count 0 when refused); same split and per-slot guards
    /// over the current worn map; returns the dispatched
    /// count (applied wearables + attachments).
    public static func wearFolderCount(
        state: MacInventoryState, folderItems: [MacInventoryItem],
        worn: [MacWornWearable], restrictions: Set<String>
    ) -> (count: Int, appliedSlots: [MacWearableType], attachmentItemIds: [String], replacedItemIds: [String]) {
        guard canAddOutfit(restrictions: restrictions) else { return (0, [], [], []) }
        var updated: [MacWearableType: MacWornWearable] = [:]
        for entry in worn { updated[entry.wearableType] = entry }
        var applied: [MacWearableType] = []
        var attachments: [String] = []
        var replaced: [String] = []
        for raw in folderItems {
            let item = resolveLinkedItemFoundation(state: state, item: raw)
            if let slot = resolveWearableTypeFoundation(state: state, item: raw) {
                let prev = updated[slot]
                if !canAddOutfit(restrictions: restrictions, layerName: slot.rlvaName)
                    || (prev != nil && !canRemoveOutfit(restrictions: restrictions, layerName: slot.rlvaName)) {
                    continue
                }
                if let prev, prev.itemId != item.id { replaced.append(prev.itemId) }
                updated[slot] = MacWornWearable(wearableType: slot, itemId: item.id,
                                                assetId: item.assetId ?? macNullUuid,
                                                name: item.name.isEmpty ? slot.label : item.name)
                applied.append(slot)
            } else if item.assetType == 6 || item.assetType == 49 {
                attachments.append(item.id)
            }
        }
        return (applied.count + attachments.count, applied, attachments, replaced)
    }

    // MARK: Outfit window display (UI, PR #59)

    public struct WornDisplayEntry: Equatable {
        public let slotLabel: String
        public let itemName: String
        public let isBomLayer: Bool
        public let takeOffEnabled: Bool
    }

    /// Currently-worn list for the desktop outfit window:
    /// sorted by slot code, name falls back to the slot
    /// label, mandatory body parts show take-off disabled
    /// ("Required body part" in Android; the context menu
    /// disables the item the same way).
    public static func wornDisplayEntries(worn: [MacWornWearable]) -> [WornDisplayEntry] {
        worn.sorted { $0.wearableType.code < $1.wearableType.code }.map {
            WornDisplayEntry(
                slotLabel: $0.wearableType.label,
                itemName: $0.name.isEmpty ? $0.wearableType.label : $0.name,
                isBomLayer: $0.wearableType.isBomLayer,
                takeOffEnabled: !$0.wearableType.isBodyPart)
        }
    }

    /// Worn attachments are the COF items that are neither a
    /// worn wearable nor a link to one (OutfitsAppearanceScreen).
    public static func wornAttachmentIds(cofItems: [MacInventoryItem], worn: [MacWornWearable]) -> [String] {
        let wornIds = Set(worn.map { $0.itemId })
        return cofItems.filter {
            !wornIds.contains($0.id) && !($0.assetId.map { wornIds.contains($0) } ?? false)
        }.map { $0.id }
    }
}

/// Pinned cycle-423 vectors (46ea14d6 foundation; not
/// executed — no Xcode; Apple proof pending).
public enum MacAgentWearablesFoundation423TestVectors {
    public static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) { if !ok { failures.append(name) } }
        func item(_ id: String, _ asset: Int, inv: Int = 18, flags: Int = 0, assetId: String? = nil, name: String = "x", desc: String = "") -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: "f", name: name, assetType: asset, invType: inv, description: desc, assetId: assetId, flags: flags)
        }
        typealias F = MacAgentWearablesFoundation
        // Constants + COF lookup.
        check("constants", F.ftCurrentOutfit == 46 && F.atLink == 24 && F.atLinkFolder == 25
            && F.msgAgentWearablesRequestLow == 381 && F.msgAgentWearablesUpdateLow == 382
            && F.msgAgentIsNowWearingLow == 383)
        let cofFolder = MacInventoryFolder(id: "cof", parentId: nil, name: "Current Outfit", typeDefault: 46, version: 1)
        let shirt = item("shirt", 5, flags: 4, assetId: "asset-shirt", name: "Blue Shirt")
        let jacket = item("jacket", 5, flags: 8, assetId: "asset-jacket", name: "Jacket")
        let shape = item("shape", 13, flags: 0, assetId: "asset-shape", name: "Shape")
        let obj = item("obj", 6, inv: 6, name: "Hat")
        let state = MacInventoryState(folders: ["cof": cofFolder], items: ["f": [shirt, jacket, shape, obj]])
        check("cofLookup", F.currentOutfitFolderId(state: state) == "cof"
            && F.currentOutfitFolderId(state: MacInventoryState()) == nil)
        // Wire codec.
        let wornShirt = MacWornWearable(wearableType: .shirt, itemId: "shirt", assetId: "asset-shirt", name: "Blue Shirt")
        let wornShape = MacWornWearable(wearableType: .shape, itemId: "shape", assetId: "asset-shape", name: "Shape")
        let enc = F.encodePlan(serialNum: 7, wearables: [wornShirt, wornShape])
        check("encodeOrderAsGiven", enc.count == 2 && enc.entries.map { $0.typeCode } == [4, 0] && enc.serialNum == 7)
        let many = (0..<300).map { MacWornWearable(wearableType: .shirt, itemId: "i\($0)") }
        check("encodeTake255", F.encodePlan(serialNum: 1, wearables: many).count == 255)
        let dec = F.decodeEntries([
            F.WireEntry(itemId: "shirt", assetId: "a", typeCode: 4),
            F.WireEntry(itemId: "junk", assetId: "b", typeCode: 99),
            F.WireEntry(itemId: "shape", assetId: "c", typeCode: 0)])
        check("decodeSkipsUnknown", dec.map { $0.itemId } == ["shirt", "shape"] && dec.allSatisfy { $0.name.isEmpty })
        // Server update apply.
        let applied = F.applyServerUpdate(
            messageAgentId: "me", selfAgentId: "me", serialNum: 10,
            entries: [MacWornWearable(wearableType: .shirt, itemId: "shirt", assetId: "asset-shirt"),
                      MacWornWearable(wearableType: .jacket, itemId: macNullUuid),
                      MacWornWearable(wearableType: .shirt, itemId: "shirt2", assetId: "a2", name: "Second")],
            existing: [wornShape], state: state, currentSerial: 3)
        check("applyAccepted", applied.accepted && applied.nextSerial == 11)
        check("applyDupLastWinsNullSkipped", applied.worn.count == 1 && applied.worn.first?.itemId == "shirt2"
            && applied.worn.first?.name == "Second")
        let named = F.applyServerUpdate(
            messageAgentId: macNullUuid, selfAgentId: "me", serialNum: 1,
            entries: [MacWornWearable(wearableType: .shirt, itemId: "shirt", assetId: "asset-shirt"),
                      MacWornWearable(wearableType: .pants, itemId: "gone-pants", assetId: "ap")],
            existing: [], state: state, currentSerial: 50)
        check("applyNamesAndSerialFloor", named.worn.map { $0.name } == ["Blue Shirt", "Pants"] && named.nextSerial == 50)
        let rejected = F.applyServerUpdate(
            messageAgentId: "other", selfAgentId: "me", serialNum: 99,
            entries: [], existing: [wornShirt], state: state, currentSerial: 3)
        check("applyRejectsOtherAgent", !rejected.accepted && rejected.worn == [wornShirt] && rejected.nextSerial == 3)
        // Request-once + reset + transmit.
        check("requestOnce", F.requestOncePlan(connected: true, syncedFromServer: false).sendRequest
            && F.requestOncePlan(connected: true, syncedFromServer: false).syncedFromServer
            && !F.requestOncePlan(connected: true, syncedFromServer: true).sendRequest
            && !F.requestOncePlan(connected: false, syncedFromServer: false).sendRequest)
        check("reset", F.resetPlan().worn.isEmpty && !F.resetPlan().syncedFromServer)
        let tx = F.transmitPlan(worn: [wornShirt, wornShape], currentSerial: 5)
        check("transmitSorted", tx.serialNum == 5 && tx.nextSerial == 6
            && tx.nowWearingCodes == [0, 4] && tx.nowWearingItemIds == ["shape", "shirt"])
        // Foundation resolution (single step, unresolved -> nil).
        let linkShirt = item("l1", 24, flags: 4, assetId: "shirt")
        let linkGone = item("l2", 24, flags: 4, assetId: "gone")
        check("resolveSingleStep", F.resolveLinkedItemFoundation(state: state, item: linkShirt).id == "shirt"
            && F.resolveLinkedItemFoundation(state: state, item: linkGone).id == "l2"
            && F.resolveLinkedItemFoundation(state: state, item: shirt).id == "shirt")
        check("slotFoundation", F.resolveWearableTypeFoundation(state: state, item: item("c0", 5, flags: 0)) == .shirt
            && F.resolveWearableTypeFoundation(state: state, item: item("c1", 5, flags: 1)) == .shirt
            && F.resolveWearableTypeFoundation(state: state, item: item("b9", 13, flags: 9)) == .shape
            && F.resolveWearableTypeFoundation(state: state, item: linkGone) == nil
            && F.resolveWearableTypeFoundation(state: state, item: obj) == nil)
        // RLVa layer guards.
        check("rlvaLayers", !F.canAddOutfit(restrictions: ["addoutfit"], layerName: "shirt")
            && !F.canAddOutfit(restrictions: ["addoutfit:shirt"], layerName: "shirt")
            && F.canAddOutfit(restrictions: ["addoutfit:shirt"], layerName: "jacket")
            && F.canAddOutfit(restrictions: ["addoutfit:shirt"])
            && !F.canRemoveOutfit(restrictions: ["remoutfit:shirt"], layerName: "shirt")
            && F.canModifyOutfit(restrictions: ["addoutfit:shirt"])
            && !F.canModifyOutfit(restrictions: ["remoutfit"]))
        // Wear / take-off / attach decisions.
        check("wearOk", F.wearDecision(state: state, item: jacket, worn: [wornShirt], restrictions: [])
            == .wear(slot: .jacket,
                     record: MacWornWearable(wearableType: .jacket, itemId: "jacket", assetId: "asset-jacket", name: "Jacket"),
                     replacedItemId: nil))
        let wornJacketOld = MacWornWearable(wearableType: .jacket, itemId: "old-jacket", name: "Old")
        if case .wear(_, _, let replaced) = F.wearDecision(state: state, item: jacket, worn: [wornJacketOld], restrictions: []) {
            check("wearReplaced", replaced == "old-jacket")
        } else { check("wearReplaced", false) }
        check("wearRlva", F.wearDecision(state: state, item: jacket, worn: [], restrictions: ["addoutfit:jacket"])
            == .refuseRlva(message: "Outfit changes are restricted by RLVa"))
        check("wearAttachRoute", F.wearDecision(state: state, item: obj, worn: [], restrictions: []) == .attach(itemId: "obj")
            && F.wearDecision(state: state, item: item("note", 7, inv: 7), worn: [], restrictions: []) == .unsupported)
        let cof = [item("cl1", 24, flags: 4, assetId: "shirt"), item("cl2", 24, flags: 8, assetId: "jacket")]
        check("takeOffOk", F.takeOffDecision(slot: .shirt, worn: [wornShirt], cofItems: cof, restrictions: [])
            == .takeOff(slot: .shirt, removedItemId: "shirt", staleCofLinkIds: ["cl1"]))
        check("takeOffMandatory", F.takeOffDecision(slot: .shape, worn: [wornShape], cofItems: cof, restrictions: [])
            == .refuseMandatory(message: "Cannot remove required body part (Shape) without a replacement"))
        check("takeOffRlvaAndNotWorn", F.takeOffDecision(slot: .shirt, worn: [wornShirt], cofItems: cof, restrictions: ["remoutfit:shirt"])
            == .refuseRlva(message: "Removing Shirt is restricted by RLVa")
            && F.takeOffDecision(slot: .pants, worn: [wornShirt], cofItems: cof, restrictions: []) == .notWorn)
        check("takeOffItem", F.takeOffItemDecision(state: state, itemId: "shirt", worn: [wornShirt], cofItems: cof, restrictions: []) == .takeOffSlot(.shirt)
            && F.takeOffItemDecision(state: state, itemId: "jacket", worn: [], cofItems: cof, restrictions: []) == .removeCofEntry(entryId: "cl2")
            && F.takeOffItemDecision(state: state, itemId: "nope", worn: [], cofItems: cof, restrictions: []) == .notFound)
        check("attachRouting", F.attachDecision(state: state, item: shirt, restrictions: []) == .wearItem(itemId: "shirt")
            && F.attachDecision(state: state, item: obj, restrictions: []) == .rez(itemId: "obj", attachmentPoint: 0)
            && F.attachDecision(state: state, item: obj, restrictions: ["addoutfit"]) == .refuseRlva(message: "Outfit changes are restricted by RLVa"))
        // COF add plan + create-link foundation quirks.
        let cofPlan = F.cofAddPlan(
            state: state,
            cofItemsAfterStaleRemoval: [item("old", 24, flags: 4, assetId: "old-shirt"),
                                        item("cl1", 24, flags: 4, assetId: "shirt"),
                                        item("fl1", 25, inv: 8, assetId: "old-outfit")],
            itemsToLink: [shirt, jacket, obj],
            replacedItemIds: ["old-shirt"],
            baseOutfitFolder: MacInventoryFolder(id: "outfit1", parentId: nil, name: "Party", typeDefault: -1, version: 1))
        check("cofAddPlan", cofPlan.staleLinkIds == ["old"]
            && cofPlan.links.map { $0.targetId } == ["jacket", "obj"]
            && cofPlan.links.map { $0.invType } == [18, 6]
            && cofPlan.oldFolderLinkIds == ["fl1"]
            && cofPlan.folderLink?.assetType == 25 && cofPlan.folderLink?.invType == 8
            && cofPlan.folderLink?.description == "")
        let longName = String(repeating: "n", count: 300)
        let linkPlan = F.createLinkFoundationPlan(folderId: "cof", name: longName, description: longName)
        check("createLinkFoundation", linkPlan.aisPath == "category/cof"
            && linkPlan.name.count == 254 && linkPlan.description.count == 254
            && linkPlan.fallsBackToUdpOnAnyAisFailure && linkPlan.udpReturnsRandomId)
        // Outfit folder plans.
        let replacePlan = F.outfitFolderPlan(
            state: state, folderItems: [jacket, obj, item("note", 7, inv: 7)],
            worn: [wornShape, wornShirt],
            cofItems: [item("fl1", 25, inv: 8, assetId: "old-outfit"),
                       item("cl1", 24, flags: 4, assetId: "shirt"),
                       item("cl3", 24, inv: 6, assetId: "obj")],
            replace: true, restrictions: [])
        check("outfitReplace", !replacePlan.refusedRlva
            && replacePlan.appliedSlots == [.jacket]
            && replacePlan.attachmentItemIds == ["obj"]
            && replacePlan.removedItemIds == ["shirt"]
            && replacePlan.staleCofLinkIds == ["fl1", "cl1", "cl3"]
            && replacePlan.detachItemIds == ["obj"]
            && replacePlan.transmitWearables && replacePlan.baseFolderLink)
        check("outfitRefused", F.outfitFolderPlan(state: state, folderItems: [jacket], worn: [], cofItems: [], replace: true, restrictions: ["remoutfit"]).refusedRlva
            && !F.outfitFolderPlan(state: state, folderItems: [jacket], worn: [], cofItems: [], replace: false, restrictions: ["remoutfit"]).refusedRlva)
        let folderCount = F.wearFolderCount(state: state, folderItems: [shirt, obj], worn: [], restrictions: [])
        check("wearFolderCount", folderCount.count == 2 && folderCount.appliedSlots == [.shirt]
            && folderCount.attachmentItemIds == ["obj"]
            && F.wearFolderCount(state: state, folderItems: [shirt], worn: [], restrictions: ["addoutfit"]).count == 0)
        // Display entries + worn attachments.
        let display = F.wornDisplayEntries(worn: [wornShirt, wornShape,
            MacWornWearable(wearableType: .alpha, itemId: "alpha")])
        check("display", display.map { $0.slotLabel } == ["Shape", "Shirt", "Alpha Mask"]
            && display[0].takeOffEnabled == false && display[1].takeOffEnabled
            && display[2].itemName == "Alpha Mask" && display[2].isBomLayer)
        check("wornAttachments", F.wornAttachmentIds(
            cofItems: [item("cl1", 24, flags: 4, assetId: "shirt"), item("cl9", 24, inv: 6, assetId: "obj"), shirt],
            worn: [wornShirt]) == ["cl9"])
        return failures
    }
}

// MARK: - ID-less inventory records skipped — Android 4c662201 (cycle 432)
//
// Android `4c662201f22ef8ec7eb7eeae84860309bdd7b9d6`
// fix(inventory): skip ID-less inventory records instead of failing
// the fetch (parent d51a1c19, 3 files +101/-17, read exactly via PAT
// gh.py GH_LIMIT=1000000). One malformed FetchInventoryDescendents2
// record used to throw IOException out of the whole folder load
// (2.0.36 fatal, fingerprint 5f65089e). Now bad records are skipped
// and counted; good folders/items still land. Only a response with
// no usable requested folder stays an error. The same commit also
// normalizes the active-error bug-report title to code+category.
//
// Wiring level (honest): the mac shell has NO live
// FetchInventoryDescendents2 parser — that parse lives in the base
// ViewerSession, which this cycle must not touch (U-67 in flight).
// This is the shell-side contract + pinned vectors the base parse
// must satisfy, expressed for macOS parameters: a skipped record
// never blanks the desktop inventory window, never raises a modal,
// and surfaces only as telemetry (menu-bar status stays clean).
// Nothing live is faked; live wiring is base-gated catch-up.

/// Pure contract for Android 4c662201's descendents parse.
public enum MacInventoryRecordSkip432 {

    /// Raw child-folder record as decoded from LLSD: `isMap` false =
    /// not a map; nil id = missing or not a UUID; nil parent =
    /// missing or not a UUID (Android defaults it to the folder id).
    public struct RawCategory432: Equatable {
        public var isMap: Bool
        public var categoryId: String?
        public var parentId: String?
        public var name: String
        public init(isMap: Bool = true, categoryId: String?,
                    parentId: String?, name: String = "") {
            self.isMap = isMap; self.categoryId = categoryId
            self.parentId = parentId; self.name = name
        }
    }

    /// Raw item record; same nil rules as `RawCategory432`.
    public struct RawItem432: Equatable {
        public var isMap: Bool
        public var itemId: String?
        public var parentId: String?
        public var name: String
        public init(isMap: Bool = true, itemId: String?,
                    parentId: String?, name: String = "") {
            self.isMap = isMap; self.itemId = itemId
            self.parentId = parentId; self.name = name
        }
    }

    /// Raw folder record. Nil `categories`/`items` = missing or not
    /// a list: Android 4c662201 treats both as empty (`orEmpty()`),
    /// where it previously threw "incomplete folder listing".
    public struct RawFolder432: Equatable {
        public var isMap: Bool
        public var folderId: String?
        public var categories: [RawCategory432]?
        public var items: [RawItem432]?
        public init(isMap: Bool = true, folderId: String?,
                    categories: [RawCategory432]?,
                    items: [RawItem432]?) {
            self.isMap = isMap; self.folderId = folderId
            self.categories = categories; self.items = items
        }
    }

    public struct ParseResult432: Equatable {
        /// Child-folder ids that landed, in response order.
        public var folderUpdateIds: [String] = []
        /// Item names per folder id, sorted by lowercased name
        /// (Android sorts items `sortedBy { it.name.lowercase() }`).
        public var itemNamesByFolder: [String: [String]] = [:]
        public var skippedRecords: Int = 0
        /// Non-nil only when skippedRecords > 0.
        public var telemetry: (category: String, code: String,
                               message: String)?
        /// Non-nil only when the requested folder never landed.
        public var error: String?

        public static func == (a: ParseResult432,
                               b: ParseResult432) -> Bool {
            a.folderUpdateIds == b.folderUpdateIds
                && a.itemNamesByFolder == b.itemNamesByFolder
                && a.skippedRecords == b.skippedRecords
                && a.telemetry?.category == b.telemetry?.category
                && a.telemetry?.code == b.telemetry?.code
                && a.telemetry?.message == b.telemetry?.message
                && a.error == b.error
        }
    }

    public static let telemetryCategory = "inventory"
    public static let telemetryCode = "INVENTORY_RECORD_SKIPPED"
    public static let requestedFolderMissingError =
        "Inventory service did not return the requested folder."

    public static func telemetryMessage(skipped: Int) -> String {
        "Skipped \(skipped) malformed inventory record(s) "
            + "without a usable ID/parent"
    }

    /// Android 4c662201 parse, exactly: skip+count a folder record
    /// that is not a map or has no folder_id; skip+count a category
    /// that is not a map, has no category_id, or whose parent
    /// (defaulting to the containing folder) is not that folder;
    /// same for items. Missing/non-list categories/items are empty.
    /// Telemetry fires once, after the loop, iff skipped > 0. The
    /// only remaining throw: requested folder absent from the
    /// landed folders. Mirrored as-is (flagged, not fixed): a
    /// duplicate folder record overwrites the earlier item list,
    /// and a requested folder present but list-less loads empty.
    /// Still fatal on Android (unchanged by 4c662201, base-owned):
    /// no FetchInventoryDescendents2 cap, HTTP error, non-map
    /// response, `folders` absent, requested folder absent from
    /// the parsed set (throw before any store update — siblings
    /// parsed in the same response do NOT land). Merge semantics
    /// (base-owned, pinned here): items replace the folder list,
    /// folder marked loaded, unreturned known children pruned —
    /// so a skipped known child is removed, and missing/non-list
    /// categories/items silently clear/prune (gap, mirrored).
    /// No dedupe: duplicate category last-wins, duplicate items
    /// both kept. Zero UUID is NOT rejected as a folder/category/
    /// item id (gap, mirrored); a zero parent_id is a valid UUID
    /// != enclosing folder, so it skips as wrong-parent. Partial
    /// defaults unchanged; missing/zero asset id => null, item
    /// kept. Telemetry: one call iff count > 0, before the
    /// requested-folder check; no UI notice; silent if the
    /// recovery manager is null. Android's own test
    /// (malformedInventoryRecordsAreSkippedNotFatal) does not
    /// assert the true skip count (4); the vectors below do.
    public static func parse(requestedFolderId: String,
                             records: [RawFolder432])
        -> ParseResult432 {
        var result = ParseResult432()
        for record in records {
            guard record.isMap, let fid = record.folderId else {
                result.skippedRecords += 1
                continue
            }
            for category in record.categories ?? [] {
                guard category.isMap,
                      let categoryId = category.categoryId else {
                    result.skippedRecords += 1
                    continue
                }
                if (category.parentId ?? fid) != fid {
                    result.skippedRecords += 1
                    continue
                }
                result.folderUpdateIds.append(categoryId)
            }
            var names: [String] = []
            for item in record.items ?? [] {
                guard item.isMap, let _ = item.itemId else {
                    result.skippedRecords += 1
                    continue
                }
                if (item.parentId ?? fid) != fid {
                    result.skippedRecords += 1
                    continue
                }
                names.append(item.name)
            }
            result.itemNamesByFolder[fid] =
                names.sorted { $0.lowercased() < $1.lowercased() }
        }
        if result.skippedRecords > 0 {
            result.telemetry = (telemetryCategory, telemetryCode,
                                telemetryMessage(
                                    skipped: result.skippedRecords))
        }
        if result.itemNamesByFolder[requestedFolderId] == nil {
            result.error = requestedFolderMissingError
        }
        return result
    }

    /// ViewerHost half of 4c662201: active-error bug-report title is
    /// code+category only — the old ": <message prefix>" suffix
    /// split one failure into two fingerprints. Message itself is
    /// still carried in the report body, unchanged.
    public static func activeErrorBugTitle(code: String,
                                           category: String) -> String {
        "[\(code)] \(category)"
    }

    /// Pinned vectors, incl. Android's SessionRobustnessTest
    /// scenario verbatim. Returns failure names; empty = pass.
    public static func vectors432() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias F = RawFolder432
        typealias C = RawCategory432
        typealias I = RawItem432

        // Android test: good folder+item land; no-ID category,
        // no-ID item, wrong-parent item, ID-less folder record
        // are skipped (4); telemetry fires; no throw.
        let root = "00000000-0000-4000-8000-000000000001"
        let android = parse(requestedFolderId: root, records: [
            F(folderId: root,
              categories: [
                C(categoryId: "00000000-0000-4000-8000-0000000000aa",
                  parentId: root, name: "Good Folder"),
                C(categoryId: nil, parentId: root,
                  name: "No ID Folder"),
              ],
              items: [
                I(itemId: "10000000-0000-4000-8000-000000000001",
                  parentId: root, name: "Good Item"),
                I(itemId: nil, parentId: root, name: "No ID Item"),
                I(itemId: "wrong", parentId: "elsewhere",
                  name: "Wrong Parent Item"),
              ]),
            F(folderId: nil, categories: [], items: []),
        ])
        check("androidGoodItemLands",
              android.itemNamesByFolder[root] == ["Good Item"])
        check("androidGoodFolderLands",
              android.folderUpdateIds
                == ["00000000-0000-4000-8000-0000000000aa"])
        check("androidSkippedCount", android.skippedRecords == 4)
        check("androidTelemetry",
              android.telemetry?.category == "inventory"
                && android.telemetry?.code
                    == "INVENTORY_RECORD_SKIPPED"
                && android.telemetry?.message
                    == "Skipped 4 malformed inventory record(s) "
                        + "without a usable ID/parent")
        check("androidNoError", android.error == nil)

        // Clean response: nothing skipped, no telemetry.
        let clean = parse(requestedFolderId: "r", records: [
            F(folderId: "r", categories: [],
              items: [I(itemId: "i1", parentId: "r", name: "A")]),
        ])
        check("cleanNoSkipNoTelemetry",
              clean.skippedRecords == 0 && clean.telemetry == nil
                && clean.error == nil)

        // Non-map records at every level skip, never throw.
        let nonMap = parse(requestedFolderId: "r", records: [
            F(isMap: false, folderId: "x", categories: [], items: []),
            F(folderId: "r",
              categories: [C(isMap: false, categoryId: "c",
                             parentId: "r")],
              items: [I(isMap: false, itemId: "i", parentId: "r")]),
        ])
        check("nonMapSkipped",
              nonMap.skippedRecords == 3 && nonMap.error == nil
                && nonMap.itemNamesByFolder["r"] == [])

        // Missing parent defaults to containing folder (kept);
        // wrong-parent category skips like a wrong-parent item.
        let parents = parse(requestedFolderId: "r", records: [
            F(folderId: "r",
              categories: [
                C(categoryId: "c1", parentId: nil),
                C(categoryId: "c2", parentId: "other"),
              ],
              items: [I(itemId: "i1", parentId: nil, name: "Kept")]),
        ])
        check("parentDefaultsAndWrongParent",
              parents.folderUpdateIds == ["c1"]
                && parents.itemNamesByFolder["r"] == ["Kept"]
                && parents.skippedRecords == 1)

        // Missing/non-list categories+items load empty, no error
        // (previously "incomplete folder listing" throw).
        let listless = parse(requestedFolderId: "r", records: [
            F(folderId: "r", categories: nil, items: nil),
        ])
        check("listlessFolderLoadsEmpty",
              listless.error == nil && listless.skippedRecords == 0
                && listless.itemNamesByFolder["r"] == [])

        // Only remaining error: requested folder absent — incl.
        // when its sole record was ID-less and skipped.
        let absent = parse(requestedFolderId: "r", records: [
            F(folderId: "other", categories: [], items: []),
        ])
        check("requestedAbsentErrors",
              absent.error == requestedFolderMissingError)
        let idlessOnly = parse(requestedFolderId: "r", records: [
            F(folderId: nil, categories: [], items: []),
        ])
        check("requestedIdlessOnlyErrors",
              idlessOnly.error == requestedFolderMissingError
                && idlessOnly.skippedRecords == 1
                && idlessOnly.telemetry != nil)
        let empty = parse(requestedFolderId: "r", records: [])
        check("emptyResponseErrors",
              empty.error == requestedFolderMissingError
                && empty.telemetry == nil)

        // Items sorted by lowercased name; duplicate folder record
        // overwrites earlier items (Android as-is, flagged).
        let sorted = parse(requestedFolderId: "r", records: [
            F(folderId: "r", categories: [], items: [
                I(itemId: "1", parentId: "r", name: "banana"),
                I(itemId: "2", parentId: "r", name: "Apple"),
            ]),
        ])
        check("itemsSortedLowercased",
              sorted.itemNamesByFolder["r"] == ["Apple", "banana"])
        let dup = parse(requestedFolderId: "r", records: [
            F(folderId: "r", categories: [],
              items: [I(itemId: "1", parentId: "r", name: "First")]),
            F(folderId: "r", categories: [],
              items: [I(itemId: "2", parentId: "r", name: "Second")]),
        ])
        check("duplicateFolderOverwrites",
              dup.itemNamesByFolder["r"] == ["Second"])

        // Zero UUID id kept (gap mirrored); zero parent_id skips;
        // duplicate items both kept (no dedupe).
        let zero = "00000000-0000-0000-0000-000000000000"
        let zeros = parse(requestedFolderId: zero, records: [
            F(folderId: zero, categories: [], items: [
                I(itemId: zero, parentId: zero, name: "ZeroKept"),
                I(itemId: "i2", parentId: zero, name: "ZeroKept"),
                I(itemId: "i3", parentId: "r", name: "WrongParent"),
            ]),
        ])
        check("zeroUuidKeptDupItemsKept",
              zeros.itemNamesByFolder[zero]
                == ["ZeroKept", "ZeroKept"]
                && zeros.skippedRecords == 1 && zeros.error == nil)

        // Bug-report title: code+category only, no message suffix.
        check("bugTitleCodeCategoryOnly",
              activeErrorBugTitle(code: "CAPS_FETCH",
                                  category: "caps")
                == "[CAPS_FETCH] caps")
        return failures
    }
}

// MARK: - Shape code zero + unloaded link-target fetch — cycle 476
//
// Android PR #144 merge 51d0368108122e6f014a9bba17e584c373c2b446
// (core 1ffb9fe2 "resolve shape code zero and fetch unloaded
// link targets via FetchInventory2"), read via PAT gh.py
// GH_LIMIT=10000000 compare b1aaaf5a...e8b0e834 (ahead 123,
// 118 files: PRs #144/#174/#212/#245/#131/#261/#292 — ONE
// bounded sub-chunk here, rest queued in the cycle doc).
// Classification half is in MacInventoryState above; this is
// the pure fetch-gate half for the desktop outfit window /
// menu Wear action (mouse+keyboard, multi-window): the live
// FetchInventory2 POST + async re-wear stay session/base-owed
// (U-67), never faked here.
public enum MacWearableLinkFetch476 {
    /// Android `hasItemFetchCapability`: FetchInventory2 or
    /// InventoryAPIv3 present and non-blank.
    public static func hasItemFetchCapability(capabilities: [String: String]) -> Bool {
        func present(_ key: String) -> Bool {
            guard let v = capabilities[key] else { return false }
            return !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return present("FetchInventory2") || present("InventoryAPIv3")
    }

    /// Android `needsLinkTargetFetch`: an AT_LINK whose target
    /// is non-null, not loaded, not an object link (invType
    /// 6/17), and not already worn with a real asset id.
    public static func needsLinkTargetFetch(
        state: MacInventoryState, item: MacInventoryItem, worn: [MacWornWearable]
    ) -> Bool {
        guard item.assetType == 24, let targetId = item.assetId,
              targetId != macNullUuid else { return false }
        if state.findItem(targetId) != nil { return false }
        if item.invType == 6 || item.invType == 17 { return false }
        return !worn.contains { $0.itemId == targetId && $0.assetId != macNullUuid }
    }

    public enum WearGate: Equatable {
        /// No fetch needed; wear the resolved item now.
        case wearNow
        /// Fetch the target, then re-resolve and wear; on
        /// still-unresolved, error + AgentWearablesRequest.
        case fetchThenWear(targetId: String)
        /// No fetch capability: exact Android notice, then
        /// AgentWearablesRequest, wear refused.
        case couldNotLoad(message: String)
        /// Blanket RLVa @addoutfit blocks before any fetch.
        case refuseRlva(message: String)
    }

    /// Android `wearItem` fetch gate, in order: fetch-needed
    /// check, blanket RLVa, capability, else could-not-load.
    public static func wearGate(
        state: MacInventoryState, item: MacInventoryItem,
        worn: [MacWornWearable], capabilities: [String: String],
        restrictions: Set<String>
    ) -> WearGate {
        guard needsLinkTargetFetch(state: state, item: item, worn: worn) else {
            return .wearNow
        }
        if restrictions.contains("addoutfit") {
            return .refuseRlva(message: "Outfit changes are restricted by RLVa")
        }
        if hasItemFetchCapability(capabilities: capabilities), let targetId = item.assetId {
            return .fetchThenWear(targetId: targetId)
        }
        return .couldNotLoad(message: "Could not load linked item \"\(item.name)\"")
    }

    /// One FetchInventory2 request batch (Android
    /// `ensureLinkTargetsLoaded`: batches of 50, top-level
    /// `agent_id`, each item `item_id` + `owner_id`=agent).
    public struct FetchRequest: Equatable {
        public let agentId: String
        public let itemIds: [String]
        public var ownerIds: [String] { itemIds.map { _ in agentId } }
    }

    public static func fetchRequests(agentId: String, targetIds: [String]) -> [FetchRequest] {
        stride(from: 0, to: targetIds.count, by: 50).map { start in
            FetchRequest(agentId: agentId,
                         itemIds: Array(targetIds[start..<min(start + 50, targetIds.count)]))
        }
    }
}

/// Pinned cycle-476 vectors (not executed — no Xcode;
/// UNVERIFIED-ON-APPLE).
public enum MacWearableLinkFetch476TestVectors {
    public static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) { if !ok { failures.append(name) } }
        func item(_ id: String, _ asset: Int, inv: Int = 18, flags: Int = 0,
                  assetId: String? = nil, name: String = "x") -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: "f", name: name, assetType: asset,
                             invType: inv, description: "", assetId: assetId, flags: flags)
        }
        let shapeLink = item("linkshape", 24, flags: 0, assetId: "gone-shape", name: "Classic Shape")
        let shirt0 = item("shirt0", 5, flags: 0)
        let shape = item("shape", 13, flags: 0)
        let objLink = item("linkobj", 24, inv: 17, assetId: "gone-obj")
        let loaded = item("shirt", 5, flags: 4, assetId: "asset-shirt")
        let loadedLink = item("linkshirt", 24, flags: 4, assetId: "shirt")
        let state = MacInventoryState(items: ["f": [loaded]])
        // Shape code zero consistency (Android test trio).
        check("shapeLinkEff13", state.effectiveAssetType(shapeLink) == 13)
        check("shapeLinkSlot", state.resolveWearableType(shapeLink) == .shape
              && state.resolveWearableSlot(shapeLink, worn: []) == .shape
              && state.isBodyPartItem(shapeLink, worn: []))
        check("shirt0Shirt", state.effectiveAssetType(shirt0) == 5
              && state.resolveWearableType(shirt0) == .shirt
              && !state.isBodyPartItem(shirt0, worn: []))
        check("directShape", state.resolveWearableType(shape) == .shape)
        check("code17Nil", state.resolveWearableType(item("l17", 24, flags: 17, assetId: "g")) == nil)
        // Fetch gate.
        check("needsFetch", MacWearableLinkFetch476.needsLinkTargetFetch(state: state, item: shapeLink, worn: []))
        check("noFetchLoaded", !MacWearableLinkFetch476.needsLinkTargetFetch(state: state, item: loadedLink, worn: []))
        check("noFetchObjLink", !MacWearableLinkFetch476.needsLinkTargetFetch(state: state, item: objLink, worn: []))
        check("noFetchWornRealAsset", !MacWearableLinkFetch476.needsLinkTargetFetch(
            state: state, item: shapeLink,
            worn: [MacWornWearable(wearableType: .shape, itemId: "gone-shape", assetId: "a1")]))
        check("fetchWornNullAsset", MacWearableLinkFetch476.needsLinkTargetFetch(
            state: state, item: shapeLink,
            worn: [MacWornWearable(wearableType: .shape, itemId: "gone-shape", assetId: macNullUuid)]))
        check("capability", MacWearableLinkFetch476.hasItemFetchCapability(capabilities: ["FetchInventory2": "https://x"])
              && MacWearableLinkFetch476.hasItemFetchCapability(capabilities: ["InventoryAPIv3": "https://x"])
              && !MacWearableLinkFetch476.hasItemFetchCapability(capabilities: ["FetchInventory2": "  "])
              && !MacWearableLinkFetch476.hasItemFetchCapability(capabilities: [:]))
        check("gateFetch", MacWearableLinkFetch476.wearGate(
            state: state, item: shapeLink, worn: [],
            capabilities: ["FetchInventory2": "https://x"], restrictions: [])
              == .fetchThenWear(targetId: "gone-shape"))
        check("gateNoCap", MacWearableLinkFetch476.wearGate(
            state: state, item: shapeLink, worn: [], capabilities: [], restrictions: [])
              == .couldNotLoad(message: "Could not load linked item \"Classic Shape\""))
        check("gateRlvaFirst", MacWearableLinkFetch476.wearGate(
            state: state, item: shapeLink, worn: [],
            capabilities: ["FetchInventory2": "https://x"], restrictions: ["addoutfit"])
              == .refuseRlva(message: "Outfit changes are restricted by RLVa"))
        check("gateWearNow", MacWearableLinkFetch476.wearGate(
            state: state, item: loadedLink, worn: [], capabilities: [], restrictions: [])
              == .wearNow)
        let batches = MacWearableLinkFetch476.fetchRequests(
            agentId: "me", targetIds: (0..<51).map { "t\($0)" })
        check("batches50", batches.count == 2 && batches[0].itemIds.count == 50
              && batches[1].itemIds == ["t50"] && batches[1].ownerIds == ["me"]
              && MacWearableLinkFetch476.fetchRequests(agentId: "me", targetIds: []).isEmpty)
        return failures
    }
}
