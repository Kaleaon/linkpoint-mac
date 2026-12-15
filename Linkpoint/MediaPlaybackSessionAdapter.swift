import Foundation
import Observation
import LinkpointBase

// MARK: - Object-media (MoaP) playback session adapter (design §6,
// Phase 5 shell; mirror cycle 67; Android trunk sessions
// 267/268/269, remote main `5c7f4e60`, local `36ff396`, tree
// `62bbec66`)
//
// The session half of ObjectMedia playback: the impl registry, the
// frame queue, the play/pause/stop/seek/navigate controls, the
// plugin-reported location change (bounce-back / Allowed / Failed),
// the ObjectMediaNavigate cap post, and the start/prune/clear
// rules — mirroring the trunk's `ViewerSession` playback surface
// (`ViewerSession.kt`, blob `3233294b…` at remote `5c7f4e60`):
// `mediaImpls` `:287`, `mediaFrameQueue` `:289`,
// `mediaImplFor` `:292`, `mediaImplsSnapshot` `:295`,
// `submitMediaFrame` `:304-315`, `drainMediaFrames` `:317-321`,
// `markMediaTextureCreated` `:324-327`, `play/pause/stop/seek`
// `:330-340`, `navigateObjectMedia` `:349-354`,
// `onMediaLocationChanged` `:367-380`, `MediaNavigateResult`
// `:383-387`, `postMediaNavigate` `:389-410`,
// `startObjectMedia` `:417-430`, `pruneMediaImpls` `:433-435`,
// the connect clear `:481`, the region-switch clear `:756`.
// The pure state machine lives in `MediaPlayback.swift`; the
// media-texture registry semantics live in
// `MediaTextureRegistry.swift`; this file owns the state around
// them.
//
// The split, and what is real here:
//   * REAL, local, no session needed: the impl registry
//     (`startObjectMedia` from the producer's applied entries),
//     the frame queue (bounded 256, drop-oldest, the trunk's
//     `MAX_MEDIA_FRAMES_QUEUED`, `ViewerSession.kt:66`), the
//     controls (play/pause/stop/seek/navigate on one face), the
//     bounce-back rule, the prune rule, and the connect /
//     region-switch clear. The auto-play settings the trunk's
//     `ViewerSession` constructor takes (`parcelMediaAutoPlayEnabled`
//     / `tentativeAutoPlay`, `ViewerSession.kt:109-110`) are read
//     from the adapter's own stored settings (`applySettings`)
//     instead — base `ViewerSession` (remote `f251ca87`) has NO
//     such constructor params, so the shell cannot pass them at
//     construction yet (base follow-up 4, recorded in
//     `docs/OBJECT-MEDIA-PLAYBACK-MACOS.md`). The wiring is
//     adapter-side, not constructor-side, until base lands them.
//   * SEAM, needs the session cycle: the ObjectMediaNavigate cap
//     POST (`postMediaNavigate`) reads the cap URL from the
//     attached session's capabilities and POSTs through a
//     `MacMediaNavigateTransport`. Until `attach(session:
//     navigateTransport:)` is called the adapter tracks impls and
//     answers location changes, but posts nothing — and says so
//     in `lastNote` rather than pretending a post happened.
//     The post applies the returned entry like a fetch, through
//     the producer adapter's strictly-newer guard.
//   * SEAM, needs the producer: the entries and the per-face
//     media texture ids come from the cycle-63 producer adapter
//     (`MacObjectMediaSessionAdapter.appliedEntries(for:)` /
//     `mediaTextureIds(for:)`), fed by its `onEntriesApplied`
//     hook — the playback adapter never fetches entries itself.
//     Until the producer applies entries for an object, that
//     object has no impls here, exactly like the trunk (impls
//     exist only for faces with media).
//
// FIRST XCODE BUILD pins — confirm in the generated header
// (`LinkpointBase.framework/Headers/LinkpointBase-Swift.h`) and
// correct ONLY in this file:
//   * `session.capabilities.value` — the core's
//     `StateFlow<Map<String, String>>` (`ViewerSession.kt`); a
//     Kotlin `Map` surfaces as `NSDictionary` through the
//     framework header (the same read as the cycle-63 adapter's
//     `objectMediaCapUrl`). If the header surfaces it as anything
//     else, fix the read in `objectMediaNavigateCapUrl` only.
//   * `LinkpointBase.ViewerSession` — the session type itself
//     (the `MacViewerSession.swift` construction site is the
//     authority on its spelling).
//   * The navigate POST's base-backed implementation — POST
//     `{object_id, current_url, texture_index}` as LLSD XML via
//     the core's `Llsd.toXml`, parse the response with
//     `MacObjectMedia.parseResponse` — lands once base exports
//     the cap verb (base follow-up 2, recorded in
//     `docs/OBJECT-MEDIA-MACOS.md`). The
//     `MacMediaNavigateTransport` protocol below is that
//     implementation's contract; until it exists no adapter can
//     be attached with a transport, so a navigate can never
//     silently go nowhere.
//
// macOS parameters (translation, never an iOS copy):
// - The adapter is per-SESSION, not per-window: one impl registry
//   per session, shared by every window of that session (the same
//   single-set shape as the amblit / glow / camera / render-mode
//   adapters). A second window's session gets its own adapter;
//   one window's region change never clears another window's
//   media.
// - The adapter holds no UI: media prims are discovered from
//   object updates, never tapped. The session screen shows the
//   one-line read-out (`statusLine`); playback controls are
//   keyboard-first — the picking UI (mouse click on a media face)
//   calls `playObjectMedia` / `pauseObjectMedia` /
//   `navigateObjectMedia`, and the menu bar carries the same
//   verbs when the world view lands. No touch targets, no safe
//   areas, no sheets.
// - The frame queue is drained once per frame by the renderer
//   cycle (the trunk's `WorldRenderer` drains after `beginFrame`,
//   `WorldRenderer.kt:345-350`): the renderer calls
//   `drainMediaFrames()`, looks the impl up, uploads the dirty
//   rect through `textureRegistry`, and reports back with
//   `markMediaTextureCreated`. Until the renderer cycle lands,
//   frames queue up to 256 and drop oldest — and say so in
//   `statusLine`.
//
// Threading: the caller owns the thread (the session cycle
// decides whether the world loop drives this on the main actor
// or a background queue). This adapter adds no thread of its own.
// The frame queue is a plain array, like the trunk's queue is
// drained by one thread — the decoder seam (`submitMediaFrame`)
// must be called from the session thread, and the future decoder
// keeps that contract.

/// One (object, face) key into the impl registry (the trunk's
/// `Pair<UUID, Int>` key in `mediaImpls`,
/// `ViewerSession.kt:287`).
struct MacMediaImplKey: Hashable {
    var objectId: UUID
    var faceIndex: Int
}

/// The outcome of a plugin-reported navigation (the trunk's
/// `MediaNavigateResult`, `ViewerSession.kt:383-387`).
enum MacMediaNavigateResult {
    /// The navigation was allowed; the navigate cap was posted
    /// when a cap and a transport were attached.
    case allowed
    /// The navigation was blocked; the decoder must navigate back
    /// to this URL.
    case bounceBack(String)
    /// The navigation failed outright: no impl, no entry, or
    /// nothing to bounce back to.
    case failed
}

/// The far end of an ObjectMediaNavigate cap POST: POST
/// `{object_id, current_url, texture_index}` to the cap URL and
/// return the parsed per-face entries + response version. The
/// trunk's `ViewerSession.postMediaNavigate` is the contract
/// (`ViewerSession.kt:389-410`); the base-backed implementation
/// lands with base follow-up 2 (see the banner above). Until then
/// no implementation exists — the adapter cannot be attached with
/// a transport, so a navigate can never silently go nowhere.
protocol MacMediaNavigateTransport {
    /// POST the ObjectMediaNavigate cap for `objectId` face
    /// `faceIndex` at `currentUrl` and return the parsed response.
    /// Throws on any transport failure (HTTP error, unparsable
    /// body) — the adapter keeps the current entry on a failed
    /// navigate, exactly like the trunk's `postMediaNavigate`
    /// catch arm.
    func postNavigate(capUrl: String, objectId: UUID, faceIndex: Int, currentUrl: String) async throws -> MacObjectMediaFetchResult
}

/// The playback half of the session, behind a class the session
/// cycle drives once a session is connected. It owns the playback
/// impls for the current region — one per (object, face) with
/// media — plus the decoded-frame queue the renderer drains.
@Observable
final class MacMediaPlaybackSessionAdapter {
    /// Decoded media frames queued for the render thread; the
    /// oldest are dropped past this (the trunk's
    /// `MAX_MEDIA_FRAMES_QUEUED`, `ViewerSession.kt:66` — like
    /// soundEvents' 256).
    static let maxMediaFramesQueued = 256

    /// True once `attach(session:navigateTransport:)` has supplied
    /// a session and a transport. Impl tracking
    /// (`startObjectMedia`) works before attach — it is pure local
    /// state, like the trunk's impl registry — but no navigate
    /// post can run until both halves are attached.
    private(set) var isConnected = false

    /// The last navigate-post failure, if any. Never shows a stack
    /// trace; cleared on the next successful post. A failed
    /// navigate keeps the current entry — the post failure never
    /// unloads an impl.
    private(set) var lastError: String?

    /// The last honest note about a navigate that did not post
    /// (cap or transport missing). Cleared on the next posted
    /// navigate.
    private(set) var lastNote: String?

    /// The live session, once attached. Held for the session's
    /// life; never a session that does not exist yet.
    @ObservationIgnored private var session: LinkpointBase.ViewerSession?

    /// The transport that performs the navigate cap POST. Set at
    /// attach by the session cycle (the base-backed
    /// implementation, once base follow-up 2 lands).
    @ObservationIgnored private var navigateTransport: MacMediaNavigateTransport?

    /// The cycle-63 producer adapter this playback adapter reads
    /// entries and media texture ids from. Weak: the app owns the
    /// producer, and the producer's `onEntriesApplied` hook
    /// captures this adapter weakly the other way.
    @ObservationIgnored private weak var producer: MacObjectMediaSessionAdapter?

    /// The auto-play settings, as last applied (`applySettings`).
    /// The viewer defaults (both on) until the app applies the
    /// stored settings — so a session that starts before the store
    /// loads behaves the same either way.
    @ObservationIgnored private var settings = MacMediaPlaybackSettings.viewerDefaults

    /// Playback impls, one per (object full id, face index) with
    /// media (the trunk's `mediaImpls`, `ViewerSession.kt:287`).
    @ObservationIgnored private var mediaImpls: [MacMediaImplKey: MacMediaPlayback.MediaImplState] = [:]

    /// Decoded media frames waiting for the render thread to
    /// upload (the trunk's `mediaFrameQueue`,
    /// `ViewerSession.kt:289`). Bounded, drop-oldest.
    @ObservationIgnored private var mediaFrameQueue: [MacMediaPlayback.MediaFrameEvent] = []

    /// In-flight navigate cap POSTs, by (object, face), so a
    /// region change can cancel them (the trunk cancels the media
    /// jobs on a region switch and on teardown).
    @ObservationIgnored private var inFlightNavigate: [MacMediaImplKey: Task<Void, Never>] = [:]

    /// The media-texture registry: which viewer-local media ids
    /// have a texture, at what size, how many bytes, last used
    /// when. Owned here so the renderer cycle has one place to
    /// ask; the registry itself never touches Metal.
    let textureRegistry = MacMediaTextureRegistry()

    // MARK: - Session cycle

    /// Attach the producer adapter: installs the
    /// `onEntriesApplied` hook so freshly applied entries start
    /// impls, and keeps the weak reference the adapter reads
    /// entries, media texture ids, and the known-object set from.
    /// The app calls this once, when it creates the adapters.
    func attachProducer(_ producer: MacObjectMediaSessionAdapter) {
        self.producer = producer
        producer.onEntriesApplied = { [weak self] fullId, entries in
            self?.startObjectMedia(fullId: fullId, entries: entries)
        }
    }

    /// Attach the live session and the transport that performs
    /// the navigate cap POST. The session cycle calls this once a
    /// `ViewerSession` exists and the base-backed transport is
    /// built — attach supplies nothing else, so the adapter holds
    /// no post capability until both halves arrive.
    func attach(session: LinkpointBase.ViewerSession, navigateTransport: MacMediaNavigateTransport) {
        self.session = session
        self.navigateTransport = navigateTransport
        if isConnected != true { isConnected = true }
        if lastError != nil { lastError = nil }
        if lastNote != nil { lastNote = nil }
    }

    /// Detach on logout / teardown. The impl registry, the frame
    /// queue, the texture registry, and the in-flight navigate
    /// posts all clear with the session — a frame for a torn-down
    /// region must never land in the next region's texture, and a
    /// navigate post for its objects must never apply there.
    func detach() {
        session = nil
        navigateTransport = nil
        if isConnected != false { isConnected = false }
        resetPlaybackState()
        if lastError != nil { lastError = nil }
        if lastNote != nil { lastNote = nil }
    }

    /// Alias the session window's Log Out path uses, matching the
    /// other adapters' `resetOnDisconnected` spelling.
    func resetOnDisconnected() {
        detach()
    }

    /// Clear the playback state for a region change — the trunk's
    /// region-switch clear (`ViewerSession.kt:756`: the scene
    /// clears, the media jobs are cancelled, the impls and the
    /// frame queue clear). The session stays attached: the new
    /// region's objects re-populate the impls as their entries
    /// arrive. The producer adapter clears its own half; this
    /// clears the playback half.
    func resetOnRegionChange() {
        resetPlaybackState()
    }

    /// The shared clear behind `detach` and
    /// `resetOnRegionChange`: the in-flight navigate posts are
    /// cancelled first (the trunk cancels the media jobs on a
    /// region switch and on teardown), then the impls, the frame
    /// queue, and the texture registry's bookkeeping (the
    /// renderer destroys the Metal textures for the returned ids
    /// — here there are none to destroy yet, so the ids are
    /// dropped with the registry).
    private func resetPlaybackState() {
        inFlightNavigate.values.forEach { $0.cancel() }
        inFlightNavigate.removeAll()
        mediaImpls.removeAll()
        mediaFrameQueue.removeAll()
        _ = textureRegistry.removeAll()
    }

    /// Apply the stored auto-play settings (the trunk's
    /// `ViewerSession` constructor params, `ViewerSession.kt:
    /// 109-110`, read adapter-side until base lands them — see
    /// the banner). The app calls this on change and on attach;
    /// impls started after the apply use the new values, and an
    /// impl already started keeps the settings it started with
    /// until its next entry arrives, like the trunk (the
    /// constructor params are read at entry-arrival time).
    func applySettings(_ settings: MacMediaPlaybackSettings) {
        self.settings = settings
    }

    // MARK: - Read-outs (the session screen's one line)

    /// Playback impls currently held, one per media face.
    var implCount: Int { mediaImpls.count }

    /// Impls currently playing (a frame arrived or `play` was
    /// called on them).
    var playingCount: Int { mediaImpls.values.filter { $0.state == .playing }.count }

    /// Decoded frames queued for the renderer, not yet drained.
    var queuedFrameCount: Int { mediaFrameQueue.count }

    /// One honest line for the session screen: how many media
    /// faces have impls, how many are playing, how many frames
    /// wait for the renderer — or that no session is attached.
    /// Never claims a frame was drawn: the renderer cycle owns
    /// the drain, and no decoder exists yet.
    var statusLine: String {
        guard isConnected else {
            return "Object-media playback: no session connected — impls are not tracked."
        }
        guard !mediaImpls.isEmpty else {
            return "Object-media playback: no media faces in this region."
        }
        var line = "Object-media playback: \(mediaImpls.count) impl(s), \(playingCount) playing"
        if !mediaFrameQueue.isEmpty {
            line += ", \(mediaFrameQueue.count) frame(s) queued for the renderer"
        }
        line += ", \(textureRegistry.mediaTextureCount) media texture(s)."
        return line
    }

    // MARK: - Impl registry (the ViewerSession half)

    /// The playback impl for one media face, or nil when that
    /// face has no media (the trunk's `mediaImplFor`,
    /// `ViewerSession.kt:292`).
    func mediaImplFor(objectId: UUID, faceIndex: Int) -> MacMediaPlayback.MediaImplState? {
        mediaImpls[MacMediaImplKey(objectId: objectId, faceIndex: faceIndex)]
    }

    /// Snapshot of the playback impls, for the future decoder to
    /// poll (the trunk's `mediaImplsSnapshot`,
    /// `ViewerSession.kt:295`).
    func mediaImplsSnapshot() -> [MacMediaPlayback.MediaImplState] {
        Array(mediaImpls.values)
    }

    /// Hand a decoded frame to the render thread (the trunk's
    /// `submitMediaFrame`, `ViewerSession.kt:304-315`): the
    /// decoder calls this on the session thread; the renderer
    /// drains the queue once per frame and uploads the dirty rect
    /// into the media texture. Returns false (frame dropped) when
    /// there is no impl for the face, the frame is invalid, or the
    /// impl is not loading or playing.
    @discardableResult
    func submitMediaFrame(objectId: UUID, faceIndex: Int, frame: MacMediaPlayback.MediaFrame) -> Bool {
        let key = MacMediaImplKey(objectId: objectId, faceIndex: faceIndex)
        guard let impl = mediaImpls[key] else { return false }
        guard frame.isValid else { return false }
        guard impl.state == .loading || impl.state == .playing else { return false }
        mediaImpls[key] = MacMediaPlayback.onFrameArrived(impl)
        while mediaFrameQueue.count >= Self.maxMediaFramesQueued {
            mediaFrameQueue.removeFirst()
        }
        mediaFrameQueue.append(MacMediaPlayback.MediaFrameEvent(objectId: objectId, faceIndex: faceIndex, frame: frame))
        return true
    }

    /// Drain the queued media frames (render thread, once per
    /// frame — the trunk's `drainMediaFrames`,
    /// `ViewerSession.kt:317-321`). The renderer uploads each
    /// frame's dirty rect through `textureRegistry` and reports
    /// back with `markMediaTextureCreated`.
    func drainMediaFrames() -> [MacMediaPlayback.MediaFrameEvent] {
        let out = mediaFrameQueue
        mediaFrameQueue.removeAll()
        return out
    }

    /// The renderer reports a media texture (re)created, so the
    /// impl stops asking for one (the trunk's
    /// `markMediaTextureCreated`, `ViewerSession.kt:324-327`).
    func markMediaTextureCreated(objectId: UUID, faceIndex: Int) {
        let key = MacMediaImplKey(objectId: objectId, faceIndex: faceIndex)
        if let impl = mediaImpls[key] {
            mediaImpls[key] = MacMediaPlayback.onTextureCreated(impl)
        }
    }

    // MARK: - Controls (the LLViewerMediaImpl verbs)

    /// Play / pause / stop / seek on one media face (the
    /// `LLViewerMediaImpl` controls, design §6 — the trunk's
    /// `playObjectMedia` / `pauseObjectMedia` /
    /// `stopObjectMedia` / `seekObjectMedia`,
    /// `ViewerSession.kt:330-340`). A face with no impl ignores
    /// the verb, exactly like the trunk's no-op on a missing impl.
    func playObjectMedia(objectId: UUID, faceIndex: Int) {
        updateMediaImpl(objectId: objectId, faceIndex: faceIndex, MacMediaPlayback.play)
    }

    func pauseObjectMedia(objectId: UUID, faceIndex: Int) {
        updateMediaImpl(objectId: objectId, faceIndex: faceIndex, MacMediaPlayback.pause)
    }

    func stopObjectMedia(objectId: UUID, faceIndex: Int) {
        updateMediaImpl(objectId: objectId, faceIndex: faceIndex, MacMediaPlayback.stop)
    }

    func seekObjectMedia(objectId: UUID, faceIndex: Int, time: Float) {
        let key = MacMediaImplKey(objectId: objectId, faceIndex: faceIndex)
        if let impl = mediaImpls[key] {
            mediaImpls[key] = MacMediaPlayback.seek(impl, time: time)
        }
    }

    private func updateMediaImpl(
        objectId: UUID, faceIndex: Int,
        _ f: (MacMediaPlayback.MediaImplState) -> MacMediaPlayback.MediaImplState
    ) {
        let key = MacMediaImplKey(objectId: objectId, faceIndex: faceIndex)
        if let impl = mediaImpls[key] {
            mediaImpls[key] = f(impl)
        }
    }

    /// Navigate one media face to `url` (the trunk's
    /// `navigateObjectMedia`, `ViewerSession.kt:349-354`): the
    /// impl loads the URL; the plugin is resolved from
    /// `contentType` when the HEAD probe has already run (nil
    /// while undiscovered). The ObjectMediaNavigate cap is NOT
    /// posted here — it is posted when the plugin reports a
    /// location change (`onMediaLocationChanged`), which is when
    /// the viewer posts it.
    func navigateObjectMedia(objectId: UUID, faceIndex: Int, url: String, contentType: String? = nil) {
        let key = MacMediaImplKey(objectId: objectId, faceIndex: faceIndex)
        guard let impl = mediaImpls[key] else { return }
        let plugin = MacMediaPlayback.resolvePlugin(url: url, contentType: contentType)
        mediaImpls[key] = MacMediaPlayback.navigateTo(impl, url: url, plugin: plugin)
    }

    /// The plugin reports the media navigated to `newUrl` (the
    /// trunk's `onMediaLocationChanged`,
    /// `ViewerSession.kt:367-380`; the viewer's `mediaNavigated`,
    /// `llvovolume.cpp:2835`): a blocked navigation (whitelist or
    /// perms) bounces back — the result carries the URL to
    /// navigate back to, or Failed when there is nothing to bounce
    /// to. An allowed navigation posts to the ObjectMediaNavigate
    /// cap; the server is expected to reply with the (possibly
    /// changed) entry, applied via the normal ObjectMedia path.
    /// `isOwner` / `isGroupMember` describe the viewer user's
    /// relation to the object; the picking UI supplies them
    /// (the scene carries no owner id yet).
    @discardableResult
    func onMediaLocationChanged(objectId: UUID, faceIndex: Int, newUrl: String, isOwner: Bool, isGroupMember: Bool) -> MacMediaNavigateResult {
        let key = MacMediaImplKey(objectId: objectId, faceIndex: faceIndex)
        guard let impl = mediaImpls[key] else { return .failed }
        guard let entry = producer?.appliedEntries(for: objectId)?[safe: faceIndex] ?? nil else { return .failed }
        guard MacMediaPlayback.isNavigationAllowed(entry: entry, candidateUrl: newUrl, isOwner: isOwner, isGroupMember: isGroupMember) else {
            let (next, back) = MacMediaPlayback.bounceBack(impl)
            mediaImpls[key] = next
            if let back {
                return .bounceBack(back)
            }
            return .failed
        }
        var next = impl
        next.currentUrl = newUrl
        mediaImpls[key] = next
        if let session, let transport = navigateTransport,
           let cap = Self.objectMediaNavigateCapUrl(session: session) {
            if lastNote != nil { lastNote = nil }
            let task = Task {
                await self.postMediaNavigate(capUrl: cap, transport: transport, objectId: objectId, faceIndex: faceIndex, newUrl: newUrl)
            }
            inFlightNavigate[key] = task
        } else if session != nil && navigateTransport == nil {
            if lastNote != "ObjectMediaNavigate cap not posted for \(objectId.uuidString): no navigate transport attached — the base-backed implementation lands with base follow-up 2." { lastNote = "ObjectMediaNavigate cap not posted for \(objectId.uuidString): no navigate transport attached — the base-backed implementation lands with base follow-up 2." }
        }
        return .allowed
    }

    /// One ObjectMediaNavigate cap POST, applying the returned
    /// entry like a fetch (the trunk's `postMediaNavigate`,
    /// `ViewerSession.kt:389-410`). A failed post keeps the
    /// current entry; a cancelled post cools nothing down and
    /// sets no error — the trunk rethrows `CancellationError`
    /// past the catch arm, and so does this.
    private func postMediaNavigate(capUrl: String, transport: MacMediaNavigateTransport, objectId: UUID, faceIndex: Int, newUrl: String) async {
        let key = MacMediaImplKey(objectId: objectId, faceIndex: faceIndex)
        defer { inFlightNavigate.removeValue(forKey: key) }
        do {
            let result = try await transport.postNavigate(capUrl: capUrl, objectId: objectId, faceIndex: faceIndex, currentUrl: newUrl)
            guard let producer else { return }
            let applied = producer.applyNavigateResponse(fullId: objectId, entries: result.entries, version: result.version)
            if applied {
                if lastError != nil { lastError = nil }
            }
        } catch is CancellationError {
            return
        } catch {
            if lastError != "ObjectMediaNavigate post failed for \(objectId.uuidString): \(error.localizedDescription)" { lastError = "ObjectMediaNavigate post failed for \(objectId.uuidString): \(error.localizedDescription)" }
        }
    }

    /// The `ObjectMediaNavigate` cap URL from the attached
    /// session's capabilities (the trunk reads
    /// `_capabilities.value["ObjectMediaNavigate"]`,
    /// `ViewerSession.kt:377`). Nil when the region did not offer
    /// the cap. FIRST XCODE BUILD: confirm the `NSDictionary`
    /// shape in the generated header (see the banner) — fix this
    /// read only, nowhere else.
    private static func objectMediaNavigateCapUrl(session: LinkpointBase.ViewerSession) -> String? {
        guard let caps = session.capabilities.value as? NSDictionary,
              let url = caps["ObjectMediaNavigate"] as? String, !url.isEmpty else {
            return nil
        }
        return url
    }

    // MARK: - Start / prune (the updateMediaImpl sync)

    /// Start the impls for one object's freshly applied entries
    /// (the trunk's `startObjectMedia`, `ViewerSession.kt:417-430`;
    /// the viewer's `updateMediaImpl` sync): faces with media get
    /// or keep an impl and navigate when the arrival rule says so;
    /// faces whose entry went empty lose their impl. Impls for
    /// objects that left the region are pruned. Called by the
    /// producer adapter's `onEntriesApplied` hook — never called
    /// directly by the session cycle.
    func startObjectMedia(fullId: UUID, entries: [MacMediaEntry?]) {
        guard let producer else { return }
        let ids = producer.mediaTextureIds(for: fullId)
        for (faceIndex, entry) in entries.enumerated() {
            let key = MacMediaImplKey(objectId: fullId, faceIndex: faceIndex)
            guard let entry else {
                mediaImpls.removeValue(forKey: key)
                continue
            }
            guard faceIndex < ids.count else { continue }
            let mediaTextureId = ids[faceIndex]
            let previous = mediaImpls[key]
            let base = previous ?? MacMediaPlayback.newImpl(objectId: fullId, faceIndex: faceIndex, mediaTextureId: mediaTextureId, entry: entry)
            guard let next = MacMediaPlayback.onEntryArrived(
                state: base, entry: entry, wasLoaded: previous != nil,
                updateFromSelf: false,
                parcelMediaAutoPlayEnabled: settings.mediaAutoPlayEnable,
                tentativeAutoPlay: settings.mediaTentativeAutoPlay)
            else {
                mediaImpls.removeValue(forKey: key)
                continue
            }
            mediaImpls[key] = next
        }
        pruneMediaImpls()
    }

    /// Drop impls for objects that left the region (the viewer's
    /// `cleanUpMediaImpls`, `ViewerSession.kt:433-435`). The known
    /// set comes from the producer's version table; with no
    /// producer attached there is nothing to prune against, so
    /// nothing is dropped — the trunk prunes against the scene
    /// snapshot, and the shell's snapshot is the producer's table.
    private func pruneMediaImpls() {
        guard let known = producer?.knownObjectIds else { return }
        mediaImpls.keys
            .filter { !known.contains($0.objectId) }
            .forEach { mediaImpls.removeValue(forKey: $0) }
    }
}

/// Safe indexed access: nil past the end, so a face index beyond
/// the applied entries reads as "no entry for that face" instead
/// of trapping — the trunk's `getOrNull(faceIndex)` in
/// `onMediaLocationChanged` (`ViewerSession.kt:370`).
private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
