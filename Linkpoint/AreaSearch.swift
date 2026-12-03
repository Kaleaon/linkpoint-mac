import Foundation

// MARK: - Area Search shell model (design §14 U-51, mirror cycle 50)
//
// The macOS shell half of Firestorm's Area Search: the search
// floater + the Asset Blacklist manager. The core owns the query,
// the properties fetch, the derender set, and the blacklist set
// (`scene/AreaSearch.kt`, base remote f251ca87 — read, not
// assumed); this file owns only the shell's query shape, the
// display hit, the sort, and the per-account blacklist file.
//
// macOS parameters: mouse + keyboard input, multi-window
// resizable desktop UI, menu bar, macOS entitlements/sandbox
// and file-access conventions. Keyboard-first: Return submits
// the search, Escape dismisses the floater, the result list is
// navigable by keyboard (see AreaSearchView.swift). No iOS
// code, no touch assumptions.
//
// Hiding is TWO mechanisms, never one (F289.1): session-only
// temporary derender, keyed by object instance UUID and held
// in memory in the core's DerenderStore, plus the permanent
// Asset Blacklist, keyed by asset UUID and persisted in the
// per-account file below. Never swap the keys: derender takes
// an object UUID, the blacklist takes an asset UUID.
//
// What is NOT in this file: the search itself (the adapter
// calls the core's `ViewerSession.searchArea`), the properties
// fetch (the core's `requestObjectProperties`), the draw-loop
// enforcement (`ViewerSession.isHidden` is the Pass-1
// predicate — the shell's world view, when it lands, skips
// listed ids; this chunk builds no draw list).

// MARK: - The shell query

/// The Area Search query as the floater edits it — the shell's
/// mirror of the core's `AreaQuery` (`AreaSearch.kt:22`).
/// Every filter is ANDed by the core; an empty field is no
/// filter, never a match-everything or match-nothing.
/// Defaults are the core's defaults: roots only, no avatars,
/// no attachments.
struct MacAreaQuery: Equatable {
    /// Case-insensitive substring of the object's name.
    var name: String = ""
    /// Exact owner id, as a UUID string. Blank = no filter.
    /// An unparseable string is refused by the adapter before
    /// any search — the core never sees it.
    var ownerId: String = ""
    /// Case-insensitive substring of the owner's resolved name.
    var ownerName: String = ""
    /// Case-insensitive substring of the object's description.
    var description: String = ""
    /// Closest distance in metres. Nil = no near bound.
    var minDistance: Double?
    /// Farthest distance in metres. Nil = no far bound.
    var maxDistance: Double?

    /// Include avatars in the results. Default false:
    /// Firestorm's Area Search does not list avatars
    /// ("Avatars are spechiel objects that don't have normal
    /// properties" — fsareasearch.cpp, isSearchableObject),
    /// because the simulator sends no ObjectPropertiesFamily
    /// for them. Turning this on lists avatar roots with
    /// null properties and only a resolved name.
    var includeAvatars: Bool = false
    /// Include attachments (objects parented to an avatar).
    /// Only reachable with rootOnly false — attachments are
    /// children.
    var includeAttachments: Bool = false
    /// Roots only (parentId == 0). Default true, as
    /// Firestorm's "exclude child prims" default: a search
    /// lists whole objects, and children are reachable
    /// through their root's parentId.
    var rootOnly: Bool = true

    /// True when no filter is set at all: the search lists
    /// the region's structural candidates in snapshot order.
    /// A search with no property filter does NOT fetch
    /// properties for the whole region (the core's rule —
    /// that would be a burst of hundreds of requests for a
    /// list the user may never scroll), so its hits carry
    /// null properties and the view offers a per-row fetch.
    var hasNoFilter: Bool {
        name.trimmingCharacters(in: .whitespaces).isEmpty
            && ownerId.trimmingCharacters(in: .whitespaces).isEmpty
            && ownerName.trimmingCharacters(in: .whitespaces).isEmpty
            && description.trimmingCharacters(in: .whitespaces).isEmpty
            && minDistance == nil
            && maxDistance == nil
            && !includeAvatars
            && !includeAttachments
            && rootOnly
    }
}

// MARK: - The display hit

/// One Area Search hit, as the floater shows it — the shell's
/// mirror of the core's `AreaHit` (`AreaSearch.kt:58`).
/// `name` / `ownerName` / `description` are nil when the
/// properties never arrived (a no-filter search, or an object
/// the simulator did not answer for) — the view says so
/// instead of inventing a name.
struct MacAreaHit: Equatable, Identifiable {
    /// The object instance UUID string — the derender key.
    /// Empty when the object has no full id yet (a terse
    /// update before its full one); such a hit cannot be
    /// derendered or teleported to, and the view says so.
    var id: String
    /// The object's region-relative position in metres
    /// (roots) — nil when the core could not place it.
    /// Teleport-to uses this position in the current region.
    var position: (x: Double, y: Double, z: Double)?
    var name: String?
    var ownerName: String?
    /// The object's owner UUID string from fetched properties
    /// (ObjectPropertiesFamily `OwnerID`), or nil when the
    /// properties never arrived. The zero UUID
    /// ("00000000-0000-0000-0000-000000000000") means
    /// group-owned — the owner slot is the group id instead
    /// (see `groupId`; mirror cycle 86, PR #18).
    var ownerId: String? = nil
    /// The object's group UUID string from fetched properties
    /// (ObjectPropertiesFamily `GroupID`), or nil when the
    /// properties never arrived or the object is not
    /// group-owned.
    var groupId: String? = nil
    var description: String?
    /// Metres from the self position, or nil when the self
    /// position (or the object's world position) is unknown.
    var distance: Double?
    /// True when this object instance is temporarily
    /// derendered this session (the core's DerenderStore).
    var isDerendered: Bool
    /// True when the core's Pass-1 predicate
    /// (`ViewerSession.isHidden`) says to skip this object:
    /// derendered, or any of its assets blacklisted.
    var isHidden: Bool
    /// The assets this object is made of, in the core's
    /// pick order (`candidateAssets`, `AreaSearch.kt:261`):
    /// sculpt/mesh first, then textures, then PBR materials;
    /// deduped; sound is NOT a candidate. These are the
    /// choices the Blacklist menu offers — the core cannot
    /// choose for the user, and the shell never blacklists
    /// the whole object on a guess.
    var candidateAssetIds: [String]

    static func == (lhs: MacAreaHit, rhs: MacAreaHit) -> Bool {
        lhs.id == rhs.id
            && lhs.position?.x == rhs.position?.x
            && lhs.position?.y == rhs.position?.y
            && lhs.position?.z == rhs.position?.z
            && lhs.name == rhs.name
            && lhs.ownerName == rhs.ownerName
            && lhs.ownerId == rhs.ownerId
            && lhs.groupId == rhs.groupId
            && lhs.description == rhs.description
            && lhs.distance == rhs.distance
            && lhs.isDerendered == rhs.isDerendered
            && lhs.isHidden == rhs.isHidden
            && lhs.candidateAssetIds == rhs.candidateAssetIds
    }

    /// The fetched owner id as a UUID, or nil when absent or
    /// unparseable. May be the zero UUID for a group-owned
    /// object — callers must run it through
    /// `MacGroupOwnerResolution.resolvedOwnerId`, never use it raw.
    var ownerIdUUID: UUID? { ownerId.flatMap { UUID(uuidString: $0) } }

    /// The fetched group id as a UUID, or nil when absent or
    /// unparseable.
    var groupIdUUID: UUID? { groupId.flatMap { UUID(uuidString: $0) } }

    /// True when the fetched properties say group-owned: a
    /// (non-zero) group id is present and the owner id is
    /// absent or zero (the trunk's ObjectProperties arm: no
    /// valid owner, valid group — PR #18).
    var isGroupOwned: Bool {
        guard let groupIdUUID, groupIdUUID != MacGroupOwnerResolution.nilUuid else { return false }
        return ownerIdUUID == nil || ownerIdUUID == MacGroupOwnerResolution.nilUuid
    }

    /// The row's title: the name when the properties arrived,
    /// the honest placeholder when they did not.
    var displayName: String {
        guard let name, !name.isEmpty else { return "Unnamed object — properties not fetched" }
        return name
    }

    /// The row's subtitle: owner + distance, each only when
    /// known. Never a fabricated distance.
    var displaySubtitle: String {
        var parts: [String] = []
        if let ownerName, !ownerName.isEmpty {
            parts.append("by \(ownerName)")
        }
        if let distance {
            parts.append(macAreaSearchDistanceText(distance))
        }
        if isDerendered {
            parts.append("derendered this session")
        } else if isHidden {
            parts.append("hidden (blacklisted asset)")
        }
        return parts.joined(separator: " · ")
    }
}

/// How the result list is ordered. The core returns hits in
/// snapshot order; the shell sorts for display (`AreaSearch.kt`
/// searchArea doc: "the shell sorts (by name, owner,
/// distance) for display").
enum MacAreaSearchSort: String, CaseIterable {
    case name = "Name"
    case distance = "Distance"
    case owner = "Owner"
}

/// Sort hits for display. Unknown distances sort last under
/// distance (they are not zero — zero would claim the object
/// is at the avatar's feet).
func macAreaSearchSort(_ hits: [MacAreaHit], by sort: MacAreaSearchSort) -> [MacAreaHit] {
    switch sort {
    case .name:
        return hits.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    case .distance:
        return hits.sorted {
            switch ($0.distance, $1.distance) {
            case let (a?, b?): return a < b
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
            }
        }
    case .owner:
        return hits.sorted {
            ($0.ownerName ?? "").localizedCaseInsensitiveCompare($1.ownerName ?? "") == .orderedAscending
        }
    }
}

/// One distance for display: metres, one decimal. Never a
/// fake precision — the core's distance is a Float.
func macAreaSearchDistanceText(_ metres: Double) -> String {
    String(format: "%.1f m", metres)
}

// MARK: - The Asset Blacklist file (per-account, shell-owned)
//
// The core owns the set and its line format
// (`AssetBlacklist.serialize` / `.deserialize`,
// `AreaSearch.kt:217-256`); the shell owns the per-account
// file. The format is pinned here so the writer and the
// reader agree: a `# linkpoint-asset-blacklist v1` header,
// then one asset UUID per line, sorted. Names, types, and
// dates are NOT in the file — the core has no source for an
// arbitrary asset's name or type. The adapter saves the
// core's own `assetBlacklistText()` (the core serializes);
// this file layer only reads/writes the text and offers the
// tolerant parse the manager list uses when no session is
// attached — the same tolerant rules as the core's
// deserialize (blank lines, `#` comments, and malformed
// lines skipped; a foreign file yields an empty set, never
// an error).

/// The versioned per-account Asset Blacklist file.
enum MacAssetBlacklistFile {

    /// The header line the core's serializer writes first.
    static let headerLine = "# linkpoint-asset-blacklist v1"

    /// `~/Library/Application Support/Linkpoint/AssetBlacklist/
    /// <account>/asset-blacklist-v1.txt` — the same Application
    /// Support + per-account directory convention as the
    /// waypoint file (`Linkpoint/Waypoints/<account>/`) and
    /// the camera presets (`Linkpoint/Cameras/<account>/`),
    /// and the same account sanitiser (strip path separators
    /// + control characters, trim, empty → `unknown-account`)
    /// — the stores must agree, so an account maps to the
    /// same directory name in all of them.
    static func fileURL(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("AssetBlacklist")
            .appendingPathComponent(sanitizedAccount(account))
            .appendingPathComponent("asset-blacklist-v1.txt")
    }

    static func sanitizedAccount(_ account: String) -> String {
        var name = ""
        name.reserveCapacity(account.count)
        for scalar in account.unicodeScalars {
            if scalar == "/" || scalar == "\\" || scalar.value < 0x20 {
                name.append("-")
            } else {
                name.unicodeScalars.append(scalar)
            }
        }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "unknown-account" : name
    }

    /// The persisted form for a set of asset UUID strings:
    /// the header, then one UUID per line, sorted so the
    /// file is stable across saves. Mirrors the core's
    /// `serialize()` exactly — the adapter saves the core's
    /// own text; this is the shell-side spelling for the
    /// no-session path and the vector test.
    static func serializeIds(_ ids: [String]) -> String {
        var out = headerLine + "\n"
        for id in ids.sorted() {
            out += id + "\n"
        }
        return out
    }

    /// Tolerant parse of the persisted form: blank lines,
    /// `#` comments, and malformed lines are skipped; a
    /// foreign file (a Firestorm file dropped in by mistake,
    /// whose lines are not bare UUIDs) yields an empty set
    /// rather than an error. Mirrors the core's
    /// `deserialize()` rules — the adapter loads through
    /// the core (`loadAssetBlacklist`) when a session is
    /// attached; this is the manager list's read when no
    /// session is attached.
    static func parseIds(_ text: String) -> [String] {
        var ids: [String] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard macAssetBlacklistIsUUID(line) else { continue }
            if !ids.contains(line) {
                ids.append(line)
            }
        }
        return ids.sorted()
    }

    /// Load the file's text, or nil when there is none. A
    /// missing file is an empty blacklist, never an error.
    static func loadText(for account: String) -> String? {
        try? String(contentsOf: fileURL(for: account), encoding: .utf8)
    }

    /// Atomic write (a half-written blacklist must never
    /// parse as a half list).
    static func saveText(_ text: String, for account: String) {
        let url = fileURL(for: account)
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Delete the file (the manager's Clear-all path writes
    /// the header-only text instead — a deleted file and an
    /// empty file both mean an empty set; delete is for
    /// account removal).
    static func delete(for account: String) {
        try? FileManager.default.removeItem(at: fileURL(for: account))
    }
}

/// Whether [text] is a bare UUID (`8-4-4-4-12` hex, either
/// case). The file layer's only shape check — the core's
/// `Uuid.fromString` is the authority when the text is
/// loaded into a session; this keeps a malformed line from
/// ever reaching the manager list.
func macAssetBlacklistIsUUID(_ text: String) -> Bool {
    let parts = text.split(separator: "-")
    guard parts.count == 5 else { return false }
    let lengths = [8, 4, 4, 4, 12]
    for (part, length) in zip(parts, lengths) {
        guard part.count == length else { return false }
        guard part.allSatisfy({ $0.isHexDigit }) else { return false }
    }
    return true
}
