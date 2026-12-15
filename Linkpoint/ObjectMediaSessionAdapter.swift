import Foundation
import LinkpointBase
import Observation

// MARK: - Per-face media (MoaP) session adapter (design §6, Phase 5
// shell; mirror cycle 63; Android trunk sessions 265/266, remote
// main `c36b5ac6`, local `a7c818b`)
//
// The session half of the ObjectMedia producer: the version table,
// the pending cache, the batch selection, and the cap fetch —
// mirroring the trunk's `ViewerSession.checkObjectMedia` /
// `fetchObjectMedia` (`ViewerSession.kt:205-242`, `:582-583`) and
// `SceneStore.applyObjectMedia` + pending cache
// (`SceneStore.kt:31-55`, `:86-92`). The pure parse/decode half
// lives in `ObjectMedia.swift`; this file owns the state machine
// around it.
//
// The split, and what is real here:
//   * REAL, local, no session needed: the version table
//     (`noteFullUpdate`), the pending cache (`applyObjectMedia`
//     for an object not yet known), the apply rule (faces keep
//     their viewer-local ids across re-fetches), the batch
//     selection (cap 8, newer-only, skip in-flight, skip the
//     30 s failure cooldown), and the region-change clear.
//   * SEAM, needs the session cycle: the cap fetch itself
//     (`fetchNextBatch`) reads the `ObjectMedia` cap URL from the
//     attached session's capabilities and POSTs through a
//     `MacObjectMediaTransport`. Until `attach(session:transport:)`
//     is called the adapter tracks versions and applies pending
//     entries, but fetches nothing — and says so in `lastError`
//     rather than pretending a fetch happened.
//
// FIRST XCODE BUILD / BASE FOLLOW-UP 1 — the version string does
// not reach the shell yet: base `SimObject` (linkpoint-base
// remote `f251ca87`) has NO `mediaVersion` field, and base
// `ObjectDecoder.kt:149` SKIPS the compressed MediaURL cstring
// (`if (flags and 0x200 != 0L) c.cstring()`) instead of
// capturing it. So `noteFullUpdate(fullId:mediaVersion:)` — the
// call the session cycle makes when a Full update arrives —
// takes the version string as a parameter, and the session cycle
// cannot supply it until base decodes + exports it (base
// follow-up 1, recorded in `docs/OBJECT-MEDIA-MACOS.md`). The
// full-path decode reads the same `MediaURL` field; the
// compressed-path flag is `0x200`. Never re-implement the
// ObjectDecoder in Swift: shared behaviour travels via
// linkpoint-base, always.
//
// FIRST XCODE BUILD / BASE FOLLOW-UP 2 — the cap fetch: base
// `Caps.WANTED` (remote `f251ca87`, 29 entries) has NO
// `ObjectMedia`, and base `ViewerSession` has NO
// `fetchObjectMedia` / `checkObjectMedia`. The transport's
// base-backed implementation — POST `{object_id, media_version}`
// as LLSD XML via the core's `Llsd.toXml`, parse the response
// with `MacObjectMedia.parseResponse` — lands once base exports
// the cap verb (base follow-up 2). The `MacObjectMediaTransport`
// protocol below is that implementation's contract; until it
// exists no adapter can be attached with a transport, so a fetch
// can never silently go nowhere.
//
// FIRST XCODE BUILD pins — confirm in the generated header
// (`LinkpointBase.framework/Headers/LinkpointBase-Swift.h`) and
// correct ONLY in this file:
//   * `session.capabilities.value` — the core's
//     `StateFlow<Map<String, String>>` (`ViewerSession.kt`);
//     a Kotlin `Map` surfaces as `NSDictionary` through the
//     framework header (the `renderSettings.value` precedent in
//     `RenderModeSessionAdapter.swift` is a data class; a map
//     is the one shape this adapter reads that no earlier
//     adapter did). If the header surfaces it as anything else,
//     fix the read in `fetchNextBatch` only.
//   * `LinkpointBase.ViewerSession` — the session type itself
//     (the `MacViewerSession.swift` construction site is the
//     authority on its spelling).
//
// macOS parameters (translation, never an iOS copy):
// - The adapter is per-SESSION, not per-window: one version
//   table per session, shared by every window of that session
//   (the same single-set shape as the amblit / glow / camera /
//   render-mode adapters). A second window's session gets its
//   own adapter with its own table — one window's region change
//   must never clear another window's media.
// - The adapter holds no UI: media prims are discovered from
//   object updates, never tapped. The session screen shows the
//   one-line read-out (`statusLine`); the per-face ids feed the
//   renderer cycle's s195 override seam, not a pane.
// - Selection is first-seen order (the adapter keeps its own
//   insertion-ordered id list): the trunk iterates a
//   `ConcurrentHashMap` snapshot with no order guarantee, so the
//   shell's deterministic order is a shell choice, not a trunk
//   deviation — the cap-8 cut is what matters, and it is the
//   same 8 either way.
//
// Threading: the caller owns the thread (the session cycle
// decides whether the world loop drives this on the main actor
// or a background queue). This adapter adds no thread of its
// own. The in-flight set is guarded by the same single-threaded
// shape as the trunk's `mediaFetchJobs` (a `var` on the session,
// no lock); `fetchNextBatch` launches one Swift `Task` per object
// in the batch, mirroring the trunk's per-object `scope.launch`.

/// One ObjectMedia cap fetch result: the per-face entries the cap
/// returned (one per face, null where the face has no media) plus
/// the response's media version, if it carried one. The transport
/// parses the raw cap body with `MacObjectMedia.parseResponse`;
/// the adapter applies the strictly-newer guard.
struct MacObjectMediaFetchResult {
    var entries: [MacMediaEntry?]
    var version: MacMediaVersion?
}

/// The far end of an ObjectMedia cap fetch: POST `{object_id,
/// media_version}` to the cap URL and return the parsed per-face
/// entries + response version. The trunk's
/// `ViewerSession.fetchObjectMedia` is the contract
/// (`ViewerSession.kt:221-242`); the base-backed implementation
/// lands with base follow-up 2 (see the banner above). Until then
/// no implementation exists — the adapter cannot be attached with
/// a transport, so a fetch can never silently go nowhere.
protocol MacObjectMediaTransport {
    /// POST the ObjectMedia cap for `objectId` at `mediaVersion`
    /// (the raw `x-mv:` string) and return the parsed response.
    /// Throws on any transport failure (HTTP error, unparsable
    /// body) — the adapter cools the object down for 30 s.
    func fetchObjectMedia(capUrl: String, objectId: UUID, mediaVersion: String) async throws -> MacObjectMediaFetchResult
}

/// The per-face media half of the session, behind a class the
/// session cycle drives once a session is connected. It owns the
/// media-version table for the current region — the trigger the
/// ObjectMedia cap fetch runs on.
@Observable
final class MacObjectMediaSessionAdapter {
    /// ObjectMedia cap fetches launched per object batch; the
    /// next batch picks up the rest (the trunk's
    /// `MAX_MEDIA_FETCHES_PER_SYNC`, `ViewerSession.kt:54`).
    static let maxFetchesPerBatch = 8

    /// Cooldown after a failed ObjectMedia cap fetch, so a dead
    /// cap does not retry on every object batch (the trunk's
    /// `MEDIA_FETCH_COOLDOWN_MS`, `ViewerSession.kt:57`).
    static let fetchCooldown: TimeInterval = 30

    /// True once `attach(session:transport:)` has supplied a
    /// session and a transport. Tracking (`noteFullUpdate` /
    /// `applyObjectMedia`) works before attach — it is pure local
    /// state, like the trunk's `SceneStore` — but no fetch can
    /// run until both halves are attached.
    private(set) var isConnected = false

    /// The last fetch failure, if any. Never shows a stack
    /// trace; cleared on the next successful fetch.
    private(set) var lastError: String?

    /// The live session, once attached. Held for the session's
    /// life; never a session that does not exist yet.
    @ObservationIgnored private var session: LinkpointBase.ViewerSession?

    /// The transport that performs the cap POST. Set at attach
    /// by the session cycle (the base-backed implementation,
    /// once base follow-up 2 lands).
    @ObservationIgnored private var transport: MacObjectMediaTransport?

    /// The media-version string per object, by full id — the
    /// trigger table (`SimObject.mediaVersion` in the trunk,
    /// captured from the ObjectUpdate full + compressed MediaURL
    /// field). An object leaves the table when its Full update
    /// carries no media version at all.
    private var versions: [UUID: String] = [:]

    /// First-seen order of the version table's ids — the batch
    /// selection order (see the banner: deterministic here, the
    /// trunk iterates an unordered snapshot).
    @ObservationIgnored private var knownOrder: [UUID] = []

    /// The applied per-face media texture ids per object, by
    /// full id — the shell-side `SimObject.mediaTextureIds`
    /// (base `SimObject` carries the field; the base store does
    /// not populate it yet, so this table is the shell's copy
    /// until base follow-up 1 lands the producer there too).
    private var appliedIds: [UUID: [UUID]] = [:]

    /// The applied per-face media entries per object, by full id
    /// — the shell-side `SimObject.mediaEntries` (the trunk's
    /// `SceneStore.applyObjectMedia` stores them parallel to the
    /// ids, `SceneStore.kt:53-54`). The playback adapter reads
    /// these for `startObjectMedia` and for the
    /// `onMediaLocationChanged` entry lookup; the producer never
    /// plays them itself.
    @ObservationIgnored private var appliedEntries: [UUID: [MacMediaEntry?]] = [:]

    /// Called whenever entries are applied for an object (the
    /// apply arm and the pending arm alike): the playback adapter
    /// installs this hook at attach so freshly applied entries
    /// start impls (`startObjectMedia`). Nil until the playback
    /// adapter attaches — the producer works the same without it.
    @ObservationIgnored var onEntriesApplied: ((UUID, [MacMediaEntry?]) -> Void)?

    /// Per-face media for objects not yet known — applied when
    /// the Full update arrives, like the material overrides
    /// (the trunk's `SceneStore.pendingMedia`,
    /// `SceneStore.kt:27-33`).
    private var pending: [UUID: MacPendingMedia] = [:]

    /// Last ObjectMedia version fetched per object (full id);
    /// the viewer applies a response only when its version is
    /// strictly newer (the trunk's `lastFetchedMediaVersion`,
    /// `ViewerSession.kt:261`).
    @ObservationIgnored private var lastFetched: [UUID: MacMediaVersion] = [:]

    /// In-flight ObjectMedia fetches, by full id, so one object
    /// is never fetched twice at once (the trunk's
    /// `mediaFetchJobs`, `ViewerSession.kt:263`). The Task
    /// handles let a region change cancel them, where the trunk
    /// cancels the jobs.
    @ObservationIgnored private var inFlight: [UUID: Task<Void, Never>] = [:]

    /// Failed-fetch cooldown per object, so a dead cap does not
    /// retry on every object batch (the trunk's
    /// `mediaFetchCooldownUntil`, `ViewerSession.kt:265`).
    @ObservationIgnored private var cooldownUntil: [UUID: Date] = [:]


    // MARK: - Equality-suppressed tracked writes

    private func setConnected(_ value: Bool) {
        if isConnected != value { isConnected = value }
    }
    private func noteError(_ value: String?) {
        if lastError != value { lastError = value }
    }

    // MARK: - Session cycle

    /// Attach the live session and the transport that performs
    /// the cap POST. The session cycle calls this once a
    /// `ViewerSession` exists and the base-backed transport is
    /// built — attach supplies nothing else, so the adapter
    /// holds no fetch capability until both halves arrive.
    func attach(session: LinkpointBase.ViewerSession, transport: MacObjectMediaTransport) {
        self.session = session
        self.transport = transport
        setConnected(true)
        noteError(nil)
    }

    /// Detach on logout / teardown. The version table, the
    /// applied ids, the pending cache, the last-fetched map, the
    /// cooldowns, and the in-flight fetches all clear with the
    /// session — a notice for a torn-down region must never fire
    /// after relog, and a fetch for its objects must never land
    /// in the next region's table.
    func detach() {
        session = nil
        transport = nil
        setConnected(false)
        resetMediaState()
        noteError(nil)
    }

    /// Alias the session window's Log Out path uses, matching the
    /// other adapters' `resetOnDisconnected` spelling.
    func resetOnDisconnected() {
        detach()
    }

    /// Clear the media state for a region change — the trunk's
    /// region-switch clear (`ViewerSession.kt:582-583`: the scene
    /// clears, `lastFetchedMediaVersion` clears, the media jobs
    /// are cancelled, the cooldowns clear; `SceneStore.clear`
    /// also clears the pending cache). The session stays
    /// attached: the new region's objects re-populate the table
    /// as their Full updates arrive.
    func resetOnRegionChange() {
        resetMediaState()
    }

    /// The shared clear behind `detach` and
    /// `resetOnRegionChange`: the in-flight fetches are
    /// cancelled first (the trunk cancels the media jobs on a
    /// region switch and on teardown), then every per-object
    /// map, the insertion order, and the in-flight handles.
    private func resetMediaState() {
        inFlight.values.forEach { $0.cancel() }
        if !versions.isEmpty { versions.removeAll() }
        knownOrder.removeAll()
        if !appliedIds.isEmpty { appliedIds.removeAll() }
        appliedEntries.removeAll()
        if !pending.isEmpty { pending.removeAll() }
        lastFetched.removeAll()
        cooldownUntil.removeAll()
        inFlight.removeAll()
    }

    // MARK: - Read-outs (the session screen's one line)

    /// Objects in this region carrying a media version string.
    var mediaObjectCount: Int { versions.count }

    /// The full ids the version table knows — the shell's scene
    /// snapshot for the playback adapter's prune rule (the trunk
    /// prunes impls against `scene.snapshot()`,
    /// `ViewerSession.kt:434`; the shell's snapshot is this
    /// table, since base `SimObject` carries no `mediaVersion`
    /// yet).
    var knownObjectIds: Set<UUID> { Set(versions.keys) }

    /// The applied per-face media entries for `fullId`, in face
    /// order — the shell-side `SimObject.mediaEntries`. Nil until
    /// a cap response has been applied for the object. The
    /// playback adapter reads these for `startObjectMedia` and
    /// for the `onMediaLocationChanged` entry lookup.
    func appliedEntries(for fullId: UUID) -> [MacMediaEntry?]? {
        appliedEntries[fullId]
    }

    /// Objects with applied per-face media texture ids.
    var fetchedCount: Int { appliedIds.count }

    /// Cap responses cached for objects not yet known.
    var pendingCount: Int { pending.count }

    /// One honest line for the session screen: how many objects
    /// in this region carry media, how many have fetched entries,
    /// how many responses wait for their object — or that no
    /// session is attached. Never claims a fetch the adapter has
    /// not performed; playback has its own line (the playback
    /// adapter's `statusLine`, mirror cycle 67).
    var statusLine: String {
        guard isConnected else {
            return "Object media: no session connected — media versions are not tracked."
        }
        guard !versions.isEmpty else {
            return "Object media: no media prims seen in this region."
        }
        var line = "Object media: \(versions.count) object(s) with media, \(appliedIds.count) fetched"
        if !pending.isEmpty {
            line += ", \(pending.count) response(s) waiting for their object"
        }
        line += "."
        return line
    }

    // MARK: - Version table (the Full-update half)

    /// Record the media version a Full update carried for
    /// `fullId` — the trunk's `SceneStore.process` Full arm
    /// (`SceneStore.kt:86-92`): the version string is the fetch
    /// trigger, and a cap response that arrived before the object
    /// did is applied only when its version matches the one the
    /// Full update carries. A Full update with NO media version
    /// drops any pending response for the object (the trunk's
    /// `pendingMediaIsDroppedWhenTheObjectHasNoMediaVersion`
    /// vector) and removes the object from the trigger table.
    func noteFullUpdate(fullId: UUID, mediaVersion: String?) {
        guard let mediaVersion else {
            versions.removeValue(forKey: fullId)
            knownOrder.removeAll { $0 == fullId }
            appliedIds.removeValue(forKey: fullId)
            appliedEntries.removeValue(forKey: fullId)
            pending.removeValue(forKey: fullId)
            return
        }
        if versions[fullId] == nil {
            knownOrder.append(fullId)
        }
        versions[fullId] = mediaVersion
        guard let pendingEntry = pending.removeValue(forKey: fullId) else { return }
        guard pendingEntry.version == mediaVersion else { return }
        applyMediaTo(fullId: fullId, entries: pendingEntry.entries, version: pendingEntry.version)
    }

    /// The per-face media texture ids for `fullId`, in face
    /// order — the shell-side `SimObject.mediaTextureIds`. Empty
    /// until a cap response has been applied for the object.
    func mediaTextureIds(for fullId: UUID) -> [UUID] {
        appliedIds[fullId] ?? []
    }

    // MARK: - Apply (the cap-response half)

    /// Apply one ObjectMedia cap response (the trunk's
    /// `SceneStore.applyObjectMedia`, `SceneStore.kt:44-48`):
    /// the object's per-face media texture ids are rebuilt from
    /// `entries` — faces with media keep their viewer-local id,
    /// faces gaining media get a fresh one, faces with no media
    /// get the null id — and the object's media version is set
    /// to `version`. When the object is not yet known the
    /// response is cached in the pending map and applied when
    /// its Full update arrives.
    func applyObjectMedia(fullId: UUID, entries: [MacMediaEntry?], version: String) {
        guard versions[fullId] != nil else {
            pending[fullId] = MacPendingMedia(entries: entries, version: version)
            return
        }
        applyMediaTo(fullId: fullId, entries: entries, version: version)
    }

    /// The shared apply behind `applyObjectMedia` and the
    /// pending arm of `noteFullUpdate`: rebuild the ids from the
    /// entries against the ids already held, store the entries
    /// parallel to them (the trunk's `SimObject.mediaEntries`,
    /// `SceneStore.kt:53-54`), record the version the entries
    /// belong to, and tell the playback adapter (if attached) so
    /// it can start the impls.
    private func applyMediaTo(fullId: UUID, entries: [MacMediaEntry?], version: String) {
        appliedIds[fullId] = MacObjectMedia.mediaTextureIdsFor(
            entries: entries, previous: appliedIds[fullId] ?? [])
        appliedEntries[fullId] = entries
        versions[fullId] = version
        onEntriesApplied?(fullId, entries)
    }

    /// Apply one ObjectMediaNavigate cap response (the trunk's
    /// `postMediaNavigate`, `ViewerSession.kt:389-410`): the
    /// response's version must be strictly newer than the last
    /// one fetched for the object — otherwise the response is a
    /// re-delivery and is dropped. On success the entries apply
    /// through the normal path (so the playback adapter's hook
    /// fires and the impls re-sync) and the last-fetched version
    /// advances. Returns false when there is no version to apply
    /// against (the object left the table) or the response is not
    /// newer — the caller keeps the current entry either way.
    @discardableResult
    func applyNavigateResponse(fullId: UUID, entries: [MacMediaEntry?], version: MacMediaVersion?) -> Bool {
        guard let versionRaw = versions[fullId] else { return false }
        let fetched = version ?? MacObjectMedia.parseMediaVersion(versionRaw)
        guard let fetched else { return false }
        guard MacObjectMedia.isNewerVersion(fetched: fetched, lastFetched: lastFetched[fullId]) else { return false }
        lastFetched[fullId] = fetched
        applyObjectMedia(fullId: fullId, entries: entries, version: versionRaw)
        return true
    }

    /// Drop per-object media state for killed objects O(k)
    /// without scanning the scene (cycle 443, Android PR66
    /// `pruneKilledMediaImpls`).
    func pruneKilled(_ killed: Set<UUID>) {
        if killed.isEmpty { return }
        for id in killed {
            versions.removeValue(forKey: id)
            appliedIds.removeValue(forKey: id)
            appliedEntries.removeValue(forKey: id)
            pending.removeValue(forKey: id)
            lastFetched.removeValue(forKey: id)
            cooldownUntil.removeValue(forKey: id)
            inFlight.removeValue(forKey: id)?.cancel()
        }
        knownOrder.removeAll { killed.contains($0) }
    }

    // MARK: - Batch selection + fetch (the ViewerSession half)

    /// Select the next batch to fetch (the trunk's
    /// `checkObjectMedia`, `ViewerSession.kt:205-219`): every
    /// object whose media version is newer than the last one
    /// fetched, skipping objects with a fetch in flight and
    /// objects inside the 30 s failure cooldown, capped at 8 —
    /// the next batch picks up the rest. Pure selection: it
    /// launches nothing and touches no network. The caller
    /// passes `now` so the cooldown rule is testable without a
    /// clock.
    func checkObjectMedia(now: Date) -> [UUID] {
        var batch: [UUID] = []
        for fullId in knownOrder {
            guard batch.count < Self.maxFetchesPerBatch else { break }
            guard let raw = versions[fullId] else { continue }
            guard let version = MacObjectMedia.parseMediaVersion(raw) else { continue }
            guard MacObjectMedia.isNewerVersion(fetched: version, lastFetched: lastFetched[fullId]) else { continue }
            guard inFlight[fullId] == nil else { continue }
            if let until = cooldownUntil[fullId], now < until { continue }
            batch.append(fullId)
        }
        return batch
    }

    /// Fetch the next batch (the trunk's `fetchObjectMedia`,
    /// `ViewerSession.kt:221-242`, driven by the batch rule
    /// above): POST `{object_id, media_version}` per object,
    /// apply the per-face entries with the strictly-newer guard,
    /// cool a failed object down for 30 s. Returns the number of
    /// fetches launched (0 when no session or transport is
    /// attached, or no object is due). A failed fetch sets
    /// `lastError`; a successful one clears it.
    @discardableResult
    func fetchNextBatch(now: Date) async -> Int {
        guard let session, let transport else {
            noteError("No session or ObjectMedia transport attached — the cap fetch is the session cycle's work once base lands the verb.")
            return 0
        }
        guard let capUrl = Self.objectMediaCapUrl(session: session) else {
            noteError("No ObjectMedia capability in this region — the simulator did not offer one.")
            return 0
        }
        let batch = checkObjectMedia(now: now)
        guard !batch.isEmpty else { return 0 }
        await withTaskGroup(of: Void.self) { group in
            for fullId in batch {
                guard let raw = versions[fullId] else { continue }
                let task = Task {
                    await self.fetchOne(capUrl: capUrl, transport: transport, fullId: fullId, versionRaw: raw, now: now)
                }
                inFlight[fullId] = task
                group.addTask { await task.value }
            }
        }
        return batch.count
    }

    /// One ObjectMedia cap fetch: POST, parse, apply only when
    /// the fetched version is strictly newer than the last one
    /// fetched, cool down for 30 s on any failure. The fetch
    /// removes its in-flight mark when it finishes, however it
    /// finishes (the trunk's `finally { mediaFetchJobs.remove }`).
    /// A cancelled fetch cools nothing down and sets no error —
    /// the trunk rethrows `CancellationException` past the
    /// cooldown arm, and so does this.
    private func fetchOne(capUrl: String, transport: MacObjectMediaTransport, fullId: UUID, versionRaw: String, now: Date) async {
        defer { inFlight.removeValue(forKey: fullId) }
        do {
            let result = try await transport.fetchObjectMedia(capUrl: capUrl, objectId: fullId, mediaVersion: versionRaw)
            let fetched = result.version ?? MacObjectMedia.parseMediaVersion(versionRaw)
            guard let fetched else { return }
            guard MacObjectMedia.isNewerVersion(fetched: fetched, lastFetched: lastFetched[fullId]) else { return }
            lastFetched[fullId] = fetched
            applyObjectMedia(fullId: fullId, entries: result.entries, version: versionRaw)
            noteError(nil)
        } catch is CancellationError {
            return
        } catch {
            cooldownUntil[fullId] = now.addingTimeInterval(Self.fetchCooldown)
            noteError("ObjectMedia fetch failed for \(fullId.uuidString): \(error.localizedDescription)")
        }
    }

    /// The `ObjectMedia` cap URL from the attached session's
    /// capabilities (the trunk reads
    /// `_capabilities.value["ObjectMedia"]`,
    /// `ViewerSession.kt:206`). Nil when the region did not
    /// offer the cap. FIRST XCODE BUILD: confirm the
    /// `NSDictionary` shape in the generated header (see the
    /// banner) — fix this read only, nowhere else.
    private static func objectMediaCapUrl(session: LinkpointBase.ViewerSession) -> String? {
        guard let caps = session.capabilities.value as? NSDictionary,
              let url = caps["ObjectMedia"] as? String, !url.isEmpty else {
            return nil
        }
        return url
    }
}

/// A cap response cached for an object not yet known (the trunk's
/// `SceneStore.PendingMedia`, `SceneStore.kt:33`): the per-face
/// entries plus the version string they belong to. Applied when
/// the object's Full update arrives — only when its version
/// matches, and dropped otherwise.
struct MacPendingMedia {
    var entries: [MacMediaEntry?]
    var version: String
}
