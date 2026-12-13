// Mirror cycle 529 — temporary/permanent derender + Asset Blacklist, macOS leg.
// Origin: Android PR #388 "Add temporary and permanent object/avatar
// derender with Asset Blacklist manager" (merge 2969e570, head 3efaaac5,
// base 5486102b, 19 files +1518/-36): core AssetBlacklistStore (typed
// Object/Avatar/Texture/Sound entries, temp session vs permanent persisted,
// self-avatar protection, parent-chain derender check to depth 8, JSON codec
// capped at 5000), WorldPicker/SharedSceneCuller skipping, per-account/grid
// Prefs persistence, temp cleared on logout/disconnect/region change,
// manager screen with scope/type/search filters and Restore.
// Existing macOS coverage credited: AreaSearch derender flag +
// MacAssetBlacklistFile (UUID-only Application Support text file) +
// AreaSearchSessionAdapter load/save — no typed entries, no temp/permanent
// split, no metadata, no manager filter model. This policy adds that slice.
// macOS parameters: mouse+keyboard context menus and menu bar, resizable
// multi-window manager, Application Support file conventions. Value-type
// store (an @MainActor observable wrapper is live wiring, catch-up).
// Policy only. UNVERIFIED-ON-APPLE.

import Foundation

enum MacAssetBlacklistKind529: String, CaseIterable, Equatable {
    case object
    case avatar
    case texture
    case sound

    var label: String {
        switch self {
        case .object: return "Object"
        case .avatar: return "Avatar"
        case .texture: return "Texture"
        case .sound: return "Sound"
        }
    }

    /// Wire-key parse: trimmed, case-insensitive, accepts the enum name.
    /// Unknown keys return nil — origin silently defaults them to OBJECT,
    /// which would derender a mistyped texture entry as an object; not copied.
    static func parse(wireKey: String?) -> MacAssetBlacklistKind529? {
        guard let key = wireKey?.trimmingCharacters(in: .whitespacesAndNewlines),
              !key.isEmpty else { return nil }
        let lower = key.lowercased()
        return allCases.first { $0.rawValue == lower }
    }
}

struct MacAssetBlacklistEntry529: Equatable {
    static let zeroId = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    static let maxNameLength = 160
    static let maxRegionLength = 120

    let id: UUID
    let name: String
    let kind: MacAssetBlacklistKind529
    let regionName: String
    let timestampMs: Int64

    init(id: UUID, name: String, kind: MacAssetBlacklistKind529,
         regionName: String, timestampMs: Int64) {
        self.id = id
        self.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(Self.maxNameLength))
        self.kind = kind
        self.regionName = String(regionName.trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(Self.maxRegionLength))
        self.timestampMs = max(0, timestampMs)
    }
}

struct MacAssetBlacklistSnapshot529: Equatable {
    let temporaryEntries: [MacAssetBlacklistEntry529]
    let permanentEntries: [MacAssetBlacklistEntry529]

    init(temporary: [MacAssetBlacklistEntry529] = [],
         permanent: [MacAssetBlacklistEntry529] = []) {
        temporaryEntries = Self.sorted(temporary)
        permanentEntries = Self.sorted(permanent)
    }

    /// Newest first; name/id tie-breaks keep equal timestamps deterministic
    /// (origin sorts by timestamp only, leaving ties to map order).
    static func sorted(_ entries: [MacAssetBlacklistEntry529])
        -> [MacAssetBlacklistEntry529] {
        entries.sorted {
            if $0.timestampMs != $1.timestampMs { return $0.timestampMs > $1.timestampMs }
            if $0.name != $1.name { return $0.name < $1.name }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    var temporaryIds: Set<UUID> { Set(temporaryEntries.map { $0.id }) }
    var permanentIds: Set<UUID> { Set(permanentEntries.map { $0.id }) }
    var allIds: Set<UUID> { temporaryIds.union(permanentIds) }
    var allEntries: [MacAssetBlacklistEntry529] { temporaryEntries + permanentEntries }
    var isEmpty: Bool { temporaryEntries.isEmpty && permanentEntries.isEmpty }

    /// Scene culling / picking / particle emitters.
    var objectAndAvatarIds: Set<UUID> {
        Set(allEntries.filter { $0.kind == .object || $0.kind == .avatar }.map { $0.id })
    }
    var textureIds: Set<UUID> {
        Set(allEntries.filter { $0.kind == .texture }.map { $0.id })
    }
    var soundIds: Set<UUID> {
        Set(allEntries.filter { $0.kind == .sound }.map { $0.id })
    }

    func contains(_ id: UUID) -> Bool { allIds.contains(id) }
    func isTemporary(_ id: UUID) -> Bool { temporaryIds.contains(id) }
    func isPermanent(_ id: UUID) -> Bool { permanentIds.contains(id) }
}

/// Value-type store. `version` bumps only on an actual change (origin
/// publishes/bumps even for duplicate overwrites and no-op reloads, forcing
/// renderer cache invalidation for nothing; not copied).
struct MacAssetBlacklistStore529 {
    static let maxEntries = 5000

    private var temporary: [UUID: MacAssetBlacklistEntry529] = [:]
    private var permanent: [UUID: MacAssetBlacklistEntry529] = [:]
    private(set) var version: Int64 = 0

    init(initialPermanent: [MacAssetBlacklistEntry529] = [],
         selfAvatarId: UUID? = nil) {
        for entry in initialPermanent.prefix(Self.maxEntries)
        where Self.isValidTarget(entry.id, selfAvatarId: selfAvatarId) {
            permanent[entry.id] = entry
        }
    }

    var snapshot: MacAssetBlacklistSnapshot529 {
        MacAssetBlacklistSnapshot529(temporary: Array(temporary.values),
                                     permanent: Array(permanent.values))
    }

    static func isValidTarget(_ id: UUID?, selfAvatarId: UUID? = nil) -> Bool {
        guard let id else { return false }
        return id != MacAssetBlacklistEntry529.zeroId && id != selfAvatarId
    }

    /// Session-only derender. Rejected for self/zero, and when the entry is
    /// already permanent (origin rule: permanent wins, no temp shadow).
    mutating func addTemporary(_ entry: MacAssetBlacklistEntry529,
                               selfAvatarId: UUID? = nil) -> Bool {
        guard Self.isValidTarget(entry.id, selfAvatarId: selfAvatarId),
              permanent[entry.id] == nil else { return false }
        if temporary[entry.id] == entry { return true }
        if temporary[entry.id] == nil,
           temporary.count + permanent.count >= Self.maxEntries { return false }
        temporary[entry.id] = entry
        version += 1
        return true
    }

    /// Add or promote temp -> permanent (host persists the snapshot).
    mutating func addPermanent(_ entry: MacAssetBlacklistEntry529,
                               selfAvatarId: UUID? = nil) -> Bool {
        guard Self.isValidTarget(entry.id, selfAvatarId: selfAvatarId) else { return false }
        let wasTemporary = temporary.removeValue(forKey: entry.id) != nil
        if permanent[entry.id] == entry && !wasTemporary { return true }
        if permanent[entry.id] == nil && !wasTemporary,
           temporary.count + permanent.count >= Self.maxEntries { return false }
        permanent[entry.id] = entry
        version += 1
        return true
    }

    /// Restore: removes from both scopes so visibility returns immediately.
    mutating func remove(_ id: UUID) -> Bool {
        let removedTemp = temporary.removeValue(forKey: id) != nil
        let removedPerm = permanent.removeValue(forKey: id) != nil
        if removedTemp || removedPerm { version += 1 }
        return removedTemp || removedPerm
    }

    mutating func clearTemporary() -> Bool {
        if temporary.isEmpty { return false }
        temporary.removeAll()
        version += 1
        return true
    }

    /// Account/grid switch: replace permanent, optionally clear temp;
    /// temp duplicates of newly permanent entries never survive.
    mutating func loadPermanent(_ entries: [MacAssetBlacklistEntry529],
                                clearTemporary: Bool = false,
                                selfAvatarId: UUID? = nil) {
        var next: [UUID: MacAssetBlacklistEntry529] = [:]
        for entry in entries.prefix(Self.maxEntries)
        where Self.isValidTarget(entry.id, selfAvatarId: selfAvatarId) {
            next[entry.id] = entry
        }
        var nextTemporary = clearTemporary ? [:] : temporary
        for id in next.keys { nextTemporary.removeValue(forKey: id) }
        if next == permanent && nextTemporary == temporary { return }
        permanent = next
        temporary = nextTemporary
        version += 1
    }

    mutating func clearAll() -> Bool {
        if temporary.isEmpty && permanent.isEmpty { return false }
        temporary.removeAll()
        permanent.removeAll()
        version += 1
        return true
    }

    func isBlacklisted(_ id: UUID?) -> Bool {
        guard let id else { return false }
        return snapshot.contains(id)
    }
}

// MARK: - Persistence codec (permanent entries only)

struct MacAssetBlacklistDecode529: Equatable {
    let entries: [MacAssetBlacklistEntry529]
    /// Rows dropped (bad/zero/duplicate id, unknown kind, over cap).
    let droppedCount: Int
    /// Whole payload unparseable — origin silently returns empty here,
    /// which a later save would persist as a wiped blacklist; the host
    /// must surface this instead of overwriting. Not copied.
    let malformed: Bool
}

enum MacAssetBlacklistCodec529 {
    static func encode(_ entries: [MacAssetBlacklistEntry529]) -> String {
        let rows: [[String: Any]] = entries.prefix(MacAssetBlacklistStore529.maxEntries).map {
            ["id": $0.id.uuidString.lowercased(),
             "name": $0.name,
             "type": $0.kind.rawValue,
             "regionName": $0.regionName,
             "timestampMs": Int($0.timestampMs)]
        }
        guard let data = try? JSONSerialization.data(
                withJSONObject: rows, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    static func decode(_ raw: String?) -> MacAssetBlacklistDecode529 {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return MacAssetBlacklistDecode529(entries: [], droppedCount: 0, malformed: false) }
        guard let data = raw.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data),
              let rows = parsed as? [[String: Any]]
        else { return MacAssetBlacklistDecode529(entries: [], droppedCount: 0, malformed: true) }
        var seen: Set<UUID> = []
        var out: [MacAssetBlacklistEntry529] = []
        var dropped = 0
        for row in rows {
            if out.count >= MacAssetBlacklistStore529.maxEntries { dropped += 1; continue }
            guard let idText = row["id"] as? String,
                  let id = UUID(uuidString: idText.trimmingCharacters(in: .whitespaces)),
                  id != MacAssetBlacklistEntry529.zeroId,
                  !seen.contains(id),
                  let kind = MacAssetBlacklistKind529.parse(wireKey: row["type"] as? String ?? "object")
            else { dropped += 1; continue }
            seen.insert(id)
            let ts = (row["timestampMs"] as? NSNumber)?.int64Value ?? 0
            out.append(MacAssetBlacklistEntry529(
                id: id,
                name: row["name"] as? String ?? "",
                kind: kind,
                regionName: row["regionName"] as? String ?? "",
                timestampMs: ts))
        }
        return MacAssetBlacklistDecode529(entries: out, droppedCount: dropped, malformed: false)
    }

    /// macOS Application Support file stem per account/grid (existing
    /// MacAssetBlacklistFile directory); unsafe characters fold to "_".
    static func accountFileStem(accountKey: String) -> String {
        let safe = accountKey.unicodeScalars.map { scalar -> Character in
            if CharacterSet.alphanumerics.contains(scalar)
                || scalar == "_" || scalar == "-" || scalar == "." {
                return Character(scalar)
            }
            return "_"
        }
        let stem = String(safe).trimmingCharacters(in: CharacterSet(charactersIn: "._"))
        return "asset_blacklist_v1_" + (stem.isEmpty ? "default" : stem)
    }
}

// MARK: - Parent-chain derender check (culling + picking)

struct MacAssetBlacklistNode529: Equatable {
    let localId: Int64
    let fullId: UUID?
    let isAvatar: Bool
    let parentLocalId: Int64
}

enum MacAssetBlacklistDerender529 {
    static let maxParentDepth = 8

    /// True when the node or any ancestor (linkset root, wearing avatar)
    /// within 8 parent hops is derendered. The resident's own avatar is
    /// never derendered; a self ancestor is skipped but the walk continues
    /// above it (origin semantics). Cycles terminate via the visited set
    /// (origin relies on the depth cap alone).
    static func isDerendered(node: MacAssetBlacklistNode529,
                             lookup: [Int64: MacAssetBlacklistNode529],
                             derenderedIds: Set<UUID>,
                             selfAvatarId: UUID? = nil) -> Bool {
        if derenderedIds.isEmpty { return false }
        if node.isAvatar, let selfAvatarId, node.fullId == selfAvatarId { return false }
        if let fullId = node.fullId, fullId != selfAvatarId,
           derenderedIds.contains(fullId) { return true }
        var visited: Set<Int64> = [node.localId]
        var current = node
        var depth = 0
        while current.parentLocalId != 0 && depth < maxParentDepth {
            depth += 1
            guard let parent = lookup[current.parentLocalId],
                  !visited.contains(parent.localId) else { break }
            visited.insert(parent.localId)
            if let parentFullId = parent.fullId, parentFullId != selfAvatarId,
               derenderedIds.contains(parentFullId) { return true }
            current = parent
        }
        return false
    }
}

// MARK: - Manager filter + lifecycle + context-menu decisions

enum MacAssetBlacklistScope529: Equatable {
    case all
    case temporary
    case permanent
}

struct MacAssetBlacklistRow529: Equatable {
    let entry: MacAssetBlacklistEntry529
    let isPermanent: Bool
}

enum MacAssetBlacklistManager529 {
    /// Manager window rows: newest first, scope + kind + free-text filter
    /// over name / UUID / region / kind label (origin manager semantics).
    static func rows(snapshot: MacAssetBlacklistSnapshot529,
                     scope: MacAssetBlacklistScope529 = .all,
                     kind: MacAssetBlacklistKind529? = nil,
                     query: String = "") -> [MacAssetBlacklistRow529] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let all = snapshot.temporaryEntries.map {
                MacAssetBlacklistRow529(entry: $0, isPermanent: false) }
            + snapshot.permanentEntries.map {
                MacAssetBlacklistRow529(entry: $0, isPermanent: true) }
        return all.filter { row in
            let scopeOk: Bool
            switch scope {
            case .all: scopeOk = true
            case .temporary: scopeOk = !row.isPermanent
            case .permanent: scopeOk = row.isPermanent
            }
            let kindOk = kind == nil || row.entry.kind == kind
            let queryOk = q.isEmpty
                || row.entry.name.lowercased().contains(q)
                || row.entry.id.uuidString.lowercased().contains(q)
                || row.entry.regionName.lowercased().contains(q)
                || row.entry.kind.label.lowercased().contains(q)
            return scopeOk && kindOk && queryOk
        }.sorted {
            if $0.entry.timestampMs != $1.entry.timestampMs {
                return $0.entry.timestampMs > $1.entry.timestampMs
            }
            return $0.entry.id.uuidString < $1.entry.id.uuidString
        }
    }

    /// Right-click / menu-bar actions for a picked object or avatar.
    /// Self and zero targets get none; permanent entries offer Restore
    /// only (a temp shadow would be rejected by the store anyway).
    static func contextActions(isSelf: Bool, isTemporary: Bool,
                               isPermanent: Bool) -> [String] {
        if isSelf { return [] }
        if isPermanent { return ["Restore"] }
        if isTemporary { return ["Derender (Perm)", "Restore"] }
        return ["Derender (Temp)", "Derender (Perm)"]
    }
}

struct MacAssetBlacklistLifecycle529: Equatable {
    let clearTemporary: Bool
    let reloadPermanent: Bool
}

enum MacAssetBlacklistLifecycleEvent529: Equatable {
    case connected
    case logout
    case disconnected
    case regionChanged(oldHandle: UInt64?, newHandle: UInt64?)
}

enum MacAssetBlacklistLifecyclePolicy529 {
    /// Origin lifecycle: CONNECTED reloads permanent per account/grid and
    /// clears temp; logout / DISCONNECTED clear temp; a region-handle
    /// change (both known, different) clears temp. First region sighting
    /// and handle loss do not.
    static func decision(for event: MacAssetBlacklistLifecycleEvent529)
        -> MacAssetBlacklistLifecycle529 {
        switch event {
        case .connected:
            return MacAssetBlacklistLifecycle529(clearTemporary: true, reloadPermanent: true)
        case .logout, .disconnected:
            return MacAssetBlacklistLifecycle529(clearTemporary: true, reloadPermanent: false)
        case .regionChanged(let old, let new):
            let changed = old != nil && new != nil && old != new
            return MacAssetBlacklistLifecycle529(clearTemporary: changed, reloadPermanent: false)
        }
    }
}
