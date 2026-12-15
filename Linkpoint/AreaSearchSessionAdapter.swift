import Foundation
import Observation
import SwiftUI

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides the floater view) that
// touches the generated framework for Area Search. It is
// written against the standard Kotlin/Native Obj-C export
// shapes for the base symbols named in
// docs/AREA-SEARCH-MACOS.md — it has NOT been compiled
// against a built framework (no Xcode on this VM; base Apple
// targets UNVERIFIED), and no live `ViewerSession` exists in
// the shell yet, so no live session exists to construct this
// adapter with. The adapter takes the session as an attach
// parameter on purpose: it cannot be used before a session
// exists, and it never opens a UDP circuit or a login on its
// own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the
// module name itself is the first thing to confirm: Kotlin/Native
// derives it from the base project name `linkpoint-base`, so it
// may arrive as `LinkpointBase` or `linkpoint_base`) and
// correct, in this file only:
//   * the `import` below and every `LinkpointBase.`
//     qualification;
//   * `AreaQuery(...)` — the data-class constructor
//     (`AreaSearch.kt:22`); Kotlin defaults do NOT cross into
//     Swift, so all nine parameters are passed explicitly
//     here, in declaration order (name, ownerId, ownerName,
//     description, minDistance, maxDistance, includeAvatars,
//     includeAttachments, rootOnly). Confirm `Float?` for the
//     distances, `Uuid?` for ownerId, and the generated
//     parameter labels;
//   * `ViewerSession.searchArea(query:)` (`ViewerSession.kt:
//     2128`) — a `suspend fun` returning `List<AreaHit>`;
//     confirm the `await` call, the `List` → NSArray
//     bridging, and that `AreaHit.obj` / `.properties` /
//     `.distance` / `.ownerName` surface with the spellings
//     used here (`ObjectProperties.name` / `.description`,
//     `SimObject.fullId` / `.position`, `Vec3.x/y/z`);
//   * `AreaSearchKt.candidateAssets(obj:)` — the top-level
//     `fun candidateAssets` (`AreaSearch.kt:261`); the
//     `AreaSearchKt` file-facade shape is the analogy with
//     `ShellScopeKt.linkpointMainScope()`, already used in
//     MacViewerSession.swift — it is still UNCONFIRMED until
//     the header is read. Confirm the `List<Uuid>` → NSArray
//     bridging;
//   * `ViewerSession.derender(fullId:)` / `.underender` /
//     `.isDerendered` (`ViewerSession.kt:2149-2155`),
//     `.blacklistAsset` / `.unblacklistAsset` /
//     `.isBlacklisted` (`:2163-2169`), `.isHidden(obj:)`
//     (`:2179`), `.loadAssetBlacklist(text:)` (`:2183`),
//     `.assetBlacklistText()` (`:2188`), `.blacklistedAssets()`
//     (`:2191`) — confirm the generated parameter labels;
//   * `ViewerSession.requestObjectProperties(ids:
//     requestFlags:)` (`ViewerSession.kt:2085`) — a `suspend
//     fun` returning `Map<Uuid, ObjectProperties>`; Kotlin
//     default arguments do NOT cross into Swift, so
//     `requestFlags: 0` is passed explicitly. Confirm the
//     `Map` → NSDictionary bridging with `Uuid` keys;
//   * `ViewerSession.region.value` — a public `val` of type
//     `StateFlow<RegionInfo?>` (`ViewerSession.kt:116`); the
//     `.value` read is the Omnifilter adapter precedent
//     (`session.filterLog.value`); confirm `RegionInfo.name`
//     surfaces as `String?`;
//   * `ViewerSession.teleport(regionName:x:y:z:)`
//     (`ViewerSession.kt:5058`) — a `suspend fun` that throws
//     when the region is unknown; Kotlin defaults do NOT
//     cross into Swift, so all three coordinates are passed
//     explicitly. Confirm the `Float` mapping and the
//     generated parameter labels.
// Do NOT work around a mismatch by re-implementing the
// query, the properties fetch, the derender set, or the
// blacklist set in Swift: shared behaviour travels via
// linkpoint-base, always. The shell reads the core's
// results and hands the core the actions.

// MARK: - The adapter

/// The Area Search half of the base session, behind a class
/// the Area Search floater drives once a session is
/// connected. Attached with the live `ViewerSession` — never
/// before one exists.
///
/// Threading: the core owns the query, the properties fetch,
/// the derender set, and the blacklist set; this adapter adds
/// no thread of its own. `searchArea` and
/// `requestObjectProperties` are suspend calls, awaited from
/// the main actor (this class is `@MainActor` — it drives a
/// window). The blacklist file is written on the main actor
/// too: one save per change, atomic, from the core's own
/// `assetBlacklistText()`.
///
/// Account: the adapter follows the login like the waypoint
/// store — a new account loads that account's blacklist file
/// into the core (`loadAssetBlacklist` replaces the set
/// whole); a logout clears the live results but never the
/// file, and never clears the core's set itself (the core
/// never clears the blacklist on connect, by design — the
/// next login loads its own file over it).
@MainActor
@Observable
final class MacAreaSearchSessionAdapter {

    /// The results of the last search, in the chosen sort
    /// order. Empty before the first search, and cleared on
    /// logout — results belong to the session that produced
    /// them, never to the next login.
    private(set) var results: [MacAreaHit] = []
    /// True while a search is in flight. A second Search
    /// while one runs is refused by the view (one search at
    /// a time — the core's in-flight cap is 762 properties,
    /// and the shell never stacks searches).
    private(set) var isSearching: Bool = false
    /// The last search or action failure, in plain words,
    /// or nil when the last action succeeded. The floater
    /// shows this; it never shows a stack trace.
    private(set) var lastError: String?
    /// The blacklisted asset UUIDs, newest-first by UUID
    /// string (the file is sorted; the manager lists in
    /// file order). Empty when no session is attached and
    /// no file exists — an empty blacklist, never an error.
    private(set) var blacklistedAssetIds: [String] = []
    /// True while a live session is attached. The floater
    /// reads "Not connected" until the session cycle
    /// attaches one.
    private(set) var isConnected: Bool = false
    /// How the results are ordered. The core returns hits
    /// in snapshot order; the shell sorts for display.
    var sort: MacAreaSearchSort = .name {
        didSet {
            guard sort != oldValue else { return }
            let sorted = macAreaSearchSort(results, by: sort)
            if results != sorted { results = sorted }
        }
    }

    /// The account the blacklist file belongs to, or nil
    /// when signed out. Set by the app on login change.
    private(set) var account: String?

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?

    // MARK: - Session cycle

    /// Attach the live session. The session cycle calls this
    /// once a `ViewerSession` exists; until then the adapter
    /// holds no results and the floater never searches.
    /// Attaching with an account already set loads that
    /// account's blacklist file into the core.
    func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        isConnected = true
        if let account, let text = MacAssetBlacklistFile.loadText(for: account) {
            session.loadAssetBlacklist(text: text)
        }
        refreshBlacklist()
    }

    /// Detach on logout / teardown. The results clear with
    /// the session — the core clears its own properties and
    /// derender stores on connect, and the shell holds no
    /// hit past the session that produced it. The blacklist
    /// file is untouched, and the core's set is left as-is:
    /// the next login loads its own file over it.
    func detach() {
        session = nil
        if isConnected { isConnected = false }
        if !results.isEmpty { results = [] }
        if lastError != nil { lastError = nil }
        if isSearching { isSearching = false }
        refreshBlacklist()
    }

    /// Alias the session window's Log Out path uses, matching
    /// the other adapters' `resetOnDisconnected` spelling.
    func resetOnDisconnected() {
        detach()
    }

    // MARK: - Account

    /// Point the adapter at an account (called when the login
    /// changes): loads that account's saved blacklist into
    /// the core when a session is attached, or into the
    /// manager list from the file alone when none is. A
    /// logout (nil) clears the live results; the saved
    /// blacklist stays in its file and reloads on the next
    /// login.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        if !results.isEmpty { results = [] }
        if lastError != nil { lastError = nil }
        if let account, let text = MacAssetBlacklistFile.loadText(for: account) {
            session?.loadAssetBlacklist(text: text)
        }
        refreshBlacklist()
    }

    // MARK: - Search

    /// Run an Area Search against the core and publish the
    /// hits in the chosen sort order. The query's owner id,
    /// when set, must be a bare UUID — an unparseable string
    /// is refused here, before any search, and the core
    /// never sees it. A search with no property filter does
    /// NOT fetch properties for the whole region (the core's
    /// rule); its hits carry null properties, and the view
    /// offers a per-row fetch (`fetchProperties(for:)`).
    func search(query: MacAreaQuery) async {
        guard let session else {
            lastError = "Not connected — sign in before searching."
            return
        }
        guard !isSearching else { return }
        let ownerId: LinkpointBase.Uuid?
        let trimmedOwner = query.ownerId.trimmingCharacters(in: .whitespaces)
        if trimmedOwner.isEmpty {
            ownerId = nil
        } else if let parsed = LinkpointBase.Uuid.fromString(trimmedOwner) {
            ownerId = parsed
        } else {
            lastError = "Owner id is not a UUID — check it and search again."
            return
        }
        isSearching = true
        lastError = nil
        defer { isSearching = false }
        let baseQuery = LinkpointBase.AreaQuery(
            name: query.name.trimmingCharacters(in: .whitespaces).isEmpty ? nil : query.name,
            ownerId: ownerId,
            ownerName: query.ownerName.trimmingCharacters(in: .whitespaces).isEmpty ? nil : query.ownerName,
            description: query.description.trimmingCharacters(in: .whitespaces).isEmpty ? nil : query.description,
            minDistance: query.minDistance.map { Float($0) },
            maxDistance: query.maxDistance.map { Float($0) },
            includeAvatars: query.includeAvatars,
            includeAttachments: query.includeAttachments,
            rootOnly: query.rootOnly)
        do {
            let raw = try await session.searchArea(query: baseQuery)
            let hits = (raw as? NSArray) ?? []
            results = macAreaSearchSort(
                hits.compactMap { $0 as? LinkpointBase.AreaHit }.map { mapHit($0, session: session) },
                by: sort)
        } catch {
            lastError = "Search failed: \(error.localizedDescription)"
        }
    }

    /// Fetch properties for one hit (a no-filter search's
    /// rows carry null properties) and refresh that row from
    /// the answer. The core fetches on demand — one object,
    /// not the region — as Firestorm fetches on demand.
    /// A hit with no full id has nothing to fetch for.
    func fetchProperties(for hit: MacAreaHit) async {
        guard let session else { return }
        guard let fullId = LinkpointBase.Uuid.fromString(hit.id) else { return }
        do {
            let returned = try await session.requestObjectProperties(ids: [fullId], requestFlags: 0)
            guard let props = (returned as? NSDictionary)?[fullId] as? LinkpointBase.ObjectProperties else { return }
            guard let index = results.firstIndex(where: { $0.id == hit.id }) else { return }
            var updated = results[index]
            updated.name = props.name
            updated.description = props.description
            // Owner + group ids (mirror cycle 86, PR #18): the
            // pay path needs them — a zero owner id with a group
            // id means group-owned, and the Pay button resolves
            // the owner slot from these two. Stored verbatim
            // (including a zero owner id); the resolver treats
            // zero as "no owner", never as a real id. First-
            // Xcode-build item: confirm `ObjectProperties.ownerId`
            // / `.groupId` export as `LinkpointBase.Uuid` with a
            // `.description` string (the `selfId` precedent).
            updated.ownerId = props.ownerId.description
            updated.groupId = props.groupId.description
            results[index] = updated
            results = macAreaSearchSort(results, by: sort)
        } catch {
            lastError = "Properties fetch failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Actions on a hit

    /// Teleport to a hit: the current region, at the hit's
    /// position. The core's `teleport(regionName:x:y:z:)`
    /// looks the region up on the grid map first and throws
    /// when it is unknown — the error is shown, never
    /// swallowed. A hit with no position, or in no region,
    /// cannot be teleported to, and the view never offers
    /// the button for it.
    func teleportTo(_ hit: MacAreaHit) async {
        guard let session else {
            lastError = "Not connected — sign in before teleporting."
            return
        }
        guard let position = hit.position else {
            lastError = "This object has no position to teleport to."
            return
        }
        guard let regionName = (session.region.value as? LinkpointBase.RegionInfo)?.name,
              !regionName.isEmpty else {
            lastError = "No current region — teleport needs a region name."
            return
        }
        do {
            try await session.teleport(
                regionName: regionName,
                x: Float(position.x), y: Float(position.y), z: Float(position.z))
            lastError = nil
        } catch {
            lastError = "Teleport failed: \(error.localizedDescription)"
        }
    }

    /// Hide this object instance for the rest of the session
    /// (temporary derender, F289.1). Keyed by the object
    /// UUID — never by an asset UUID.
    func derender(_ hit: MacAreaHit) {
        guard let session else { return }
        guard let fullId = LinkpointBase.Uuid.fromString(hit.id) else { return }
        session.derender(fullId: fullId)
        refreshHit(hit.id, session: session)
        lastError = nil
    }

    /// Show a temporarily derendered object again.
    func underender(_ hit: MacAreaHit) {
        guard let session else { return }
        guard let fullId = LinkpointBase.Uuid.fromString(hit.id) else { return }
        session.underender(fullId: fullId)
        refreshHit(hit.id, session: session)
        lastError = nil
    }

    /// Blacklist one of a hit's assets permanently (F289.1):
    /// the asset stays hidden everywhere it appears, across
    /// relogs, until removed. Keyed by the asset UUID — never
    /// by the object UUID. The file is saved from the core's
    /// own text on every change.
    func blacklistAsset(_ assetId: String, from hit: MacAreaHit) {
        guard let session else { return }
        guard let assetUuid = LinkpointBase.Uuid.fromString(assetId) else { return }
        session.blacklistAsset(assetId: assetUuid)
        saveBlacklist()
        refreshHit(hit.id, session: session)
        lastError = nil
    }

    /// Remove an asset from the permanent blacklist. The
    /// file is saved from the core's own text on every
    /// change. Objects made of that asset become visible
    /// again (unless derendered this session).
    func unblacklistAsset(_ assetId: String) {
        guard let session else { return }
        guard let assetUuid = LinkpointBase.Uuid.fromString(assetId) else { return }
        session.unblacklistAsset(assetId: assetUuid)
        saveBlacklist()
        lastError = nil
    }

    // MARK: - Mapping: base hit -> shell hit

    private func mapHit(_ base: LinkpointBase.AreaHit, session: LinkpointBase.ViewerSession) -> MacAreaHit {
        let obj = base.obj
        let objectId = obj.fullId?.description ?? ""
        let candidates = ((LinkpointBase.AreaSearchKt.candidateAssets(obj: obj) as? NSArray) ?? [])
            .compactMap { ($0 as? LinkpointBase.Uuid)?.description }
        let isDerendered: Bool
        if let fullId = obj.fullId {
            isDerendered = session.isDerendered(fullId: fullId)
        } else {
            isDerendered = false
        }
        return MacAreaHit(
            id: objectId,
            position: (x: Double(obj.position.x), y: Double(obj.position.y), z: Double(obj.position.z)),
            name: base.properties?.name,
            ownerName: base.ownerName,
            description: base.properties?.description,
            distance: base.distance.map { Double($0) },
            isDerendered: isDerendered,
            isHidden: session.isHidden(obj: obj),
            candidateAssetIds: candidates)
    }

    /// Re-read one row's hidden state after a derender /
    /// blacklist change. The row's name and distance do not
    /// change — only the derendered / hidden flags do — so
    /// the row is refreshed in place, not re-searched (a
    /// re-search would re-fetch properties for the region).
    private func refreshHit(_ objectId: String, session: LinkpointBase.ViewerSession) {
        guard let index = results.firstIndex(where: { $0.id == objectId }) else { return }
        guard let fullId = LinkpointBase.Uuid.fromString(objectId) else { return }
        var updated = results[index]
        updated.isDerendered = session.isDerendered(fullId: fullId)
        results[index] = updated
    }

    // MARK: - Blacklist persistence

    /// Re-read the blacklisted ids: from the core while a
    /// session is attached, from the account's file when
    /// none is (the manager lists the file then, tolerantly
    /// parsed — a foreign file reads as empty).
    private func refreshBlacklist() {
        let next: [String]
        if let session {
            next = ((session.blacklistedAssets() as? NSArray) ?? [])
                .compactMap { ($0 as? LinkpointBase.Uuid)?.description }
                .sorted()
        } else if let account, let text = MacAssetBlacklistFile.loadText(for: account) {
            next = MacAssetBlacklistFile.parseIds(text)
        } else {
            next = []
        }
        if blacklistedAssetIds != next {
            blacklistedAssetIds = next
        }
    }

    /// Save the core's blacklist to the account's file, from
    /// the core's own serialized text. No account, no save —
    /// the core's set is never persisted against the wrong
    /// account.
    private func saveBlacklist() {
        guard let session, let account else { return }
        MacAssetBlacklistFile.saveText(session.assetBlacklistText(), for: account)
        refreshBlacklist()
    }
}

