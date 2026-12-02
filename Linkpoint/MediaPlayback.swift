import Foundation

// MARK: - Object-media (MoaP) playback — the pure state machine +
// resolvers (design §6, Phase 5 shell; mirror cycle 67; Android
// trunk sessions 267/268/269, remote main `5c7f4e60`, local
// `36ff396`, tree `62bbec66`)
//
// A pure-Swift mirror of the trunk's `core/scene/MediaPlayback.kt`
// (blob `bfef0841…` at remote `5c7f4e60`) — the same constants, the
// same resolvers, the same impl state machine, in Swift. The
// viewer behaviour is pinned at official viewer `cf58687`
// (`llviewermedia.cpp`, `llvovolume.cpp`, `llmediaentry.h/.cpp`,
// `llpluginclassmedia.cpp`, `llviewertexture.cpp`, `lltoolpie.cpp`,
// `mime_types.xml`) — the trunk's header comment carries the
// per-rule pins, and this file keeps them:
//
// - One impl per (object, face): `LLViewerMedia::newMediaImpl`
//   (`llviewermedia.cpp:274`) creates it, `addMediaImpl`
//   (`llvovolume.cpp:3008`) attaches it to the face; a navigate
//   reuses the existing impl, it is NOT removed and the texture
//   is NOT cleared.
// - Frames arrive on the idle tick (`onIdle` `:634` → `updateMedia`
//   `:640` → every impl's `update()` `:2925`); uploads are
//   DIRTY-RECT only (`preMediaTexUpdate` `:3057` →
//   `doMediaTexUpdate` `:3107`, plugin shared memory, no copy).
//   The texture is created empty, then cleared to the background
//   colour on the first valid update (`updateMediaImage` `:3150`);
//   the face is only switched to the media texture by
//   `setPlaying(true)` — before the first frame it shows its own
//   diffuse texture (`switchTexture`,
//   `llviewertexture.cpp:3571`).
// - `play` (`:2058`) inits the source if null, loads the URI and
//   starts; `stop` (`:2078`) stops the plugin only (the source is
//   kept); `pause`/`start`/`seek` (`:2088/:2101/:2114`) save the
//   previous state/time when there is no source yet, and `loadURI`
//   resumes it.
// - Auto-play is a three-way AND (`isAutoPlayable` `:4091–4096`):
//   the entry's auto_play AND `ParcelMediaAutoPlayEnable != 0`
//   AND `MediaTentativeAutoPlay != 0` (settings.xml defaults:
//   both 1).
// - Texture size: entry w/h are U16, MAX 2048
//   (`llmediaentry.h:187–188`) enforced by REJECTION, not
//   clamping (`setWidthPixels` `:570–576`); the GL texture is
//   always power-of-two (`getTextureWidth/Height` return
//   nextPowerOf2, `llpluginclassmedia.cpp:297/:302`); LOW/SLIDESHOW
//   priority halves until ≤ 256; the texture is re-created only
//   when mNeedsNewTexture is set or the plugin's used size changed
//   (`updateMediaImage` `:3150`).
// - Navigation posts to the ObjectMediaNavigate cap with exactly
//   `{object_id, current_url, texture_index}` — NO verb field
//   (`llmediadataclient.cpp:1049`); it is blocked when the URL
//   fails the whitelist or the actor lacks MEDIA_PERM_INTERACT
//   (`mediaNavigated`, `llvovolume.cpp:2835`), and a blocked
//   navigation bounces back to the current URL, else the home URL,
//   else fails + unloads.
// - One plugin API for everything: `LLPluginClassMedia`;
//   text/html → media_plugin_cef, video/audio (glob) →
//   media_plugin_libvlc (`mime_types.xml`); there is NO separate
//   video-only path.
//
// The decoder itself (WebView for text/html, a video player for
// video (glob)) is device-gated and NOT built here: frames arrive
// at the seam as `MacMediaFrame` (RGBA + dirty rect) through the
// playback adapter's `submitMediaFrame`, and the impl state below
// is what the future decoder polls. Nothing here draws or talks
// to the network. The session half — the impl registry, the frame
// queue, the controls, the navigate post — lives in
// `MediaPlaybackSessionAdapter.swift`; the media-texture registry
// semantics live in `MediaTextureRegistry.swift`.
//
// Swift notes (transliteration, not trunk deviation):
// - Kotlin `Int` is 32-bit; the background colour is held as
//   `UInt32` here so the bit pattern is identical (`0xFFFFFFFF`
//   is the viewer's white default, `updateMediaImage` `:3150`).
// - `MediaFrame.rgba` is `Data` (Kotlin `ByteArray`); equality
//   compares the bytes, as the trunk's `contentEquals` does.
// - The dirty rect's V orientation (whether dirtyY counts from
//   the top, as the plugin reports it, or the bottom) is NOT
//   pinned at cf58687 — the trunk passes the rect through
//   unchanged and so does this; a device run must confirm which
//   edge is up.
// - The trunk's default texture size (1024) is the trunk's
//   choice, not the viewer's: the viewer's default size value
//   was NOT pinned at cf58687 (`setSizeInternal`: "if no size was
//   requested it uses the natural size, else the default" — the
//   default itself was not captured). Flagged here, not presented
//   as the viewer's.

/// The pure ObjectMedia playback surface (the trunk's `object
/// ObjectMediaPlayback`, `MediaPlayback.kt`): constants, resolvers,
/// the impl state machine, and the frame type. Every function is a
/// transliteration of the trunk function of the same name — the
/// vectors script (`cycle67-macos-objectmedia-playback-vectors.py`,
/// T2) runs the trunk's `MediaPlaybackTest` 27/27 against these
/// semantics in Python.
enum MacMediaPlayback {
    /// Entry w/h ceiling, `LLMediaEntry::MAX_WIDTH_PIXELS` /
    /// `MAX_HEIGHT_PIXELS`.
    static let maxTextureSize = 2048
    /// LOW/SLIDESHOW priority halves the texture until it fits
    /// this size.
    static let lowPriorityMaxSize = 256
    /// Media textures idle this long are dropped
    /// (`MAX_INACTIVE_TIME` = 30 s).
    static let maxInactiveMs: Int64 = 30_000
    /// Trunk default texture size when neither the entry nor the
    /// decoder reports a natural size — the trunk's choice, not
    /// the viewer's (see the header note).
    static let defaultTextureSize = 1024

    /// `LLMediaEntry` permission bits (`llmediaentry.h:326–336`).
    static let permNone = 0x0
    static let permOwner = 0x1
    static let permGroup = 0x2
    static let permAnyone = 0x4
    static let permAll = 0x7

    /// Which plugin binary plays this media (the `mime_types.xml`
    /// mapping).
    enum MediaPlugin {
        case web
        case video
        case unknown
    }

    /// Playback state of one media impl (the viewer's `MEDIA_*`
    /// states).
    enum MediaPlaybackState {
        case idle
        case loading
        case playing
        case paused
        case stopped
    }

    /// Smallest power of two >= n (n <= 1 gives 1).
    static func nextPowerOfTwo(_ n: Int) -> Int {
        if n <= 1 { return 1 }
        var p = 1
        while p < n { p <<= 1 }
        return p
    }

    /// The entry's w/h are valid to ingest: 0 means unset,
    /// anything over 2048 is REJECTED by the viewer
    /// (`setWidthPixels` returns LSL_STATUS_BOUNDS_ERROR and the
    /// entry keeps its previous value) — the trunk keeps the
    /// previous entry on such a value, it never clamps.
    static func isValidEntrySize(widthPx: Int, heightPx: Int) -> Bool {
        (0...maxTextureSize).contains(widthPx) && (0...maxTextureSize).contains(heightPx)
    }

    /// The GL texture size for an impl. Entry size wins when set,
    /// else the decoder's natural size, else
    /// `defaultTextureSize`; LOW/SLIDESHOW priority halves both
    /// dimensions together until the larger fits
    /// `lowPriorityMaxSize`; the result is always power-of-two
    /// (the viewer's GL texture is, per `getTextureWidth/Height`)
    /// and clamped to `maxTextureSize`. Note `auto_scale` does NOT
    /// appear here: it rounds the *plugin's* requested size, while
    /// the trunk's GL texture is PoT regardless — the decoder
    /// reads the entry's `autoScale` itself.
    static func resolveTextureSize(
        entryWidth: Int, entryHeight: Int,
        naturalWidth: Int, naturalHeight: Int,
        lowPriority: Bool
    ) -> (Int, Int) {
        var w = entryWidth > 0 ? entryWidth : (naturalWidth > 0 ? naturalWidth : defaultTextureSize)
        var h = entryHeight > 0 ? entryHeight : (naturalHeight > 0 ? naturalHeight : defaultTextureSize)
        if lowPriority {
            while max(w, h) > lowPriorityMaxSize {
                w = max(w / 2, 1)
                h = max(h / 2, 1)
            }
        }
        return (min(nextPowerOfTwo(w), maxTextureSize), min(nextPowerOfTwo(h), maxTextureSize))
    }

    /// The viewer's `isAutoPlayable`
    /// (`llviewermedia.cpp:4091–4096`): the entry's auto_play AND
    /// the parcel auto-play setting AND the tentative auto-play
    /// flag. The entry's flag alone never starts playback.
    static func isAutoPlayable(
        entry: MacMediaEntry,
        parcelMediaAutoPlayEnabled: Bool,
        tentativeAutoPlay: Bool
    ) -> Bool {
        entry.autoPlay && parcelMediaAutoPlayEnabled && tentativeAutoPlay
    }

    /// The `updateMediaImpl` rule (`llviewermedia.cpp:300`): on
    /// entry arrival the impl navigates when the URL is set and
    /// (it is a new impl and auto-playable, or it was already
    /// loaded and the URL changed) — never when the update came
    /// from this viewer itself (`updateFromSelf`). An empty URL
    /// unloads instead; that is the caller's branch, not this one.
    static func shouldNavigateOnEntry(
        entry: MacMediaEntry,
        previousUrl: String,
        wasLoaded: Bool,
        updateFromSelf: Bool,
        parcelMediaAutoPlayEnabled: Bool,
        tentativeAutoPlay: Bool
    ) -> Bool {
        if updateFromSelf { return false }
        if entry.currentUrl.isEmpty && entry.homeUrl.isEmpty { return false }
        if !wasLoaded { return isAutoPlayable(entry: entry, parcelMediaAutoPlayEnabled: parcelMediaAutoPlayEnabled, tentativeAutoPlay: tentativeAutoPlay) }
        return effectiveUrl(entry) != previousUrl
    }

    /// The URL an impl navigates to: the current URL, else the
    /// home URL.
    static func effectiveUrl(_ entry: MacMediaEntry) -> String {
        entry.currentUrl.isEmpty ? entry.homeUrl : entry.currentUrl
    }

    /// Which plugin plays `url`, given the Content-Type when the
    /// HEAD probe has already run (nil while undiscovered).
    /// http/https with no type is UNKNOWN — the decoder must
    /// HEAD-probe first (`navigateInternal`); data:/file:/about:
    /// are text/html; any other scheme is its own MIME type, and
    /// only the "libvlc" scheme maps to video here. The "image"
    /// widgetset's impl is NOT pinned at cf58687, so image (glob)
    /// is UNKNOWN, not guessed.
    static func resolvePlugin(url: String, contentType: String?) -> MediaPlugin {
        if let contentType {
            let type = contentType.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
            if type == "text/html" { return .web }
            if type.hasPrefix("video/") || type.hasPrefix("audio/") { return .video }
            return .unknown
        }
        switch url.split(separator: ":").first.map({ String($0).lowercased() }) ?? "" {
        case "", "http", "https": return .unknown
        case "data", "file", "about": return .web
        case "libvlc": return .video
        default: return .unknown
        }
    }

    /// The ObjectMediaNavigate cap payload
    /// (`LLObjectMediaNavigateClient::navigate`,
    /// `llmediadataclient.cpp:1049`): exactly `{object_id,
    /// current_url, texture_index}` — NO verb field.
    static func navigatePayload(objectId: UUID, faceIndex: Int, currentUrl: String) -> [String: Any] {
        ["object_id": objectId, "current_url": currentUrl, "texture_index": faceIndex]
    }

    /// The PERM_INTERACT check: the actor may interact when any
    /// bit matches their relation to the object.
    static func permitsInteract(permsInteract: Int, isOwner: Bool, isGroupMember: Bool) -> Bool {
        (permsInteract & permAnyone) != 0 ||
            (isOwner && (permsInteract & permOwner) != 0) ||
            (isGroupMember && (permsInteract & permGroup) != 0)
    }

    /// The whitelist check (`LLMediaEntry::checkCandidateUrl`):
    /// the URL passes when whitelisting is off or when it matches
    /// an entry. The viewer's exact match rule (prefix vs host vs
    /// glob) is NOT pinned at cf58687 — the trunk treats entries
    /// as prefixes, flagged here rather than presented as the
    /// viewer's rule.
    static func passesWhitelist(entry: MacMediaEntry, candidateUrl: String) -> Bool {
        if !entry.whitelistEnable { return true }
        return entry.whitelist.contains { candidateUrl.hasPrefix($0) }
    }

    /// A navigation is allowed when it passes the whitelist AND
    /// the actor may interact.
    static func isNavigationAllowed(entry: MacMediaEntry, candidateUrl: String, isOwner: Bool, isGroupMember: Bool) -> Bool {
        passesWhitelist(entry: entry, candidateUrl: candidateUrl) &&
            permitsInteract(permsInteract: entry.permsInteract, isOwner: isOwner, isGroupMember: isGroupMember)
    }

    /// First-click delivery (`LLToolPie::
    /// shouldAllowFirstMediaInteraction`, `lltoolpie.cpp:1505`,
    /// via `handleMediaClick` `:1675`): a focused face gets the
    /// mouseDown straight through; an unfocused face's first click
    /// only focuses it, and delivers the mouseDown only when the
    /// entry's first-click flag AND the shell's setting/
    /// relationship verdict (`settingAllows`, which already
    /// excludes the moap flag) both allow it.
    ///
    /// macOS parameters: the click is a mouse click (not a touch
    /// tap) — the picking UI supplies `focused` from the face the
    /// mouse is over, and `settingAllows` from the same
    /// settings/relationship verdict the trunk's setting carries.
    /// The first click on an unfocused face focuses it; a second
    /// click interacts. No touch target, no safe area.
    static func firstClickShouldInteract(focused: Bool, firstClickInteract: Bool, settingAllows: Bool) -> Bool {
        focused || (firstClickInteract && settingAllows)
    }

    /// One media impl: the playback state of one (object, face).
    struct MediaImplState: Equatable {
        var objectId: UUID
        var faceIndex: Int
        /// The viewer-local media texture id
        /// (`LLMediaEntry::getMediaID`).
        var mediaTextureId: UUID
        var homeUrl: String
        /// The URL the impl is on (empty before the first
        /// navigate).
        var currentUrl: String
        var state: MediaPlaybackState
        /// Saved by pause/start/seek while there is no source
        /// yet; resumed by loadURI.
        var previousState: MediaPlaybackState?
        var previousTime: Float = 0
        var autoLoop: Bool
        var widthPx: Int
        var heightPx: Int
        /// Resolved power-of-two GL texture size.
        var textureWidth: Int
        var textureHeight: Int
        var plugin: MediaPlugin = .unknown
        /// True while no decoder source exists for this impl.
        var hasSource: Bool = false
        /// The texture must be (re)created, cleared to the
        /// background colour, on the next frame.
        var needsNewTexture: Bool = true
        /// First-click focus: set by the first click on this face.
        var focused: Bool = false
        /// Set when a navigation failed outright and there was
        /// nothing to bounce back to.
        var failed: Bool = false
        /// Background colour (ARGB) the texture is cleared to;
        /// the viewer's default is white.
        var backgroundColorArgb: UInt32 = 0xFFFFFFFF
    }

    /// A fresh impl for a face gaining media (`newMediaImpl`,
    /// `:274`).
    static func newImpl(objectId: UUID, faceIndex: Int, mediaTextureId: UUID, entry: MacMediaEntry) -> MediaImplState {
        let (w, h) = resolveTextureSize(entryWidth: entry.widthPx, entryHeight: entry.heightPx, naturalWidth: 0, naturalHeight: 0, lowPriority: false)
        return MediaImplState(
            objectId: objectId,
            faceIndex: faceIndex,
            mediaTextureId: mediaTextureId,
            homeUrl: entry.homeUrl,
            currentUrl: "",
            state: .idle,
            autoLoop: entry.autoLoop,
            widthPx: entry.widthPx,
            heightPx: entry.heightPx,
            textureWidth: w,
            textureHeight: h)
    }

    /// Apply a newly arrived entry to an impl (the
    /// `updateMediaImpl` `:300` sync). Returns nil when the entry
    /// has no URL at all — the impl unloads. Otherwise refreshes
    /// the entry fields, re-resolves the texture size (a size
    /// change needs a new texture), and navigates when
    /// `shouldNavigateOnEntry` says so.
    static func onEntryArrived(
        state: MediaImplState,
        entry: MacMediaEntry,
        wasLoaded: Bool,
        updateFromSelf: Bool,
        parcelMediaAutoPlayEnabled: Bool,
        tentativeAutoPlay: Bool
    ) -> MediaImplState? {
        if entry.currentUrl.isEmpty && entry.homeUrl.isEmpty { return nil }
        let (w, h) = resolveTextureSize(entryWidth: entry.widthPx, entryHeight: entry.heightPx, naturalWidth: 0, naturalHeight: 0, lowPriority: false)
        let navigate = shouldNavigateOnEntry(
            entry: entry, previousUrl: state.currentUrl, wasLoaded: wasLoaded,
            updateFromSelf: updateFromSelf, parcelMediaAutoPlayEnabled: parcelMediaAutoPlayEnabled,
            tentativeAutoPlay: tentativeAutoPlay)
        var next = state
        next.homeUrl = entry.homeUrl
        next.currentUrl = navigate ? effectiveUrl(entry) : state.currentUrl
        next.state = navigate ? .loading : state.state
        next.previousState = navigate ? nil : state.previousState
        next.autoLoop = entry.autoLoop
        next.widthPx = entry.widthPx
        next.heightPx = entry.heightPx
        next.textureWidth = w
        next.textureHeight = h
        next.needsNewTexture = state.needsNewTexture || w != state.textureWidth || h != state.textureHeight
        return next
    }

    /// `play` (`:2058`): init + load + start, unconditionally.
    static func play(_ state: MediaImplState) -> MediaImplState {
        var next = state
        next.state = .playing
        next.previousState = nil
        next.hasSource = true
        return next
    }

    /// `pause` (`:2088`): with a source it pauses; without one
    /// it only remembers to pause.
    static func pause(_ state: MediaImplState) -> MediaImplState {
        var next = state
        if state.hasSource {
            next.state = .paused
        } else {
            next.previousState = .paused
        }
        return next
    }

    /// `start` (`:2101`): with a source it plays; without one it
    /// only remembers to play.
    static func start(_ state: MediaImplState) -> MediaImplState {
        var next = state
        if state.hasSource {
            next.state = .playing
        } else {
            next.previousState = .playing
        }
        return next
    }

    /// `stop` (`:2078`): stops the plugin only — the source is
    /// kept.
    static func stop(_ state: MediaImplState) -> MediaImplState {
        var next = state
        next.state = .stopped
        return next
    }

    /// `seek` (`:2114`): the time is remembered whether or not a
    /// source exists yet.
    static func seek(_ state: MediaImplState, time: Float) -> MediaImplState {
        var next = state
        next.previousTime = time
        return next
    }

    /// `navigateTo` (`:2584`): the impl loads `url`; a plugin
    /// change needs a new texture (the old frame is cleared to
    /// the background colour on the next update, `updateMediaImage`
    /// `:3150`).
    static func navigateTo(_ state: MediaImplState, url: String, plugin: MediaPlugin) -> MediaImplState {
        let pluginChanged = plugin != .unknown && plugin != state.plugin
        var next = state
        next.currentUrl = url
        next.state = .loading
        next.previousState = nil
        next.previousTime = 0
        if plugin != .unknown { next.plugin = plugin }
        next.needsNewTexture = state.needsNewTexture || pluginChanged
        return next
    }

    /// The first frame arrived: a loading impl is now playing.
    static func onFrameArrived(_ state: MediaImplState) -> MediaImplState {
        var next = state
        if state.state == .loading { next.state = .playing }
        return next
    }

    /// The texture was (re)created: the next frame uploads into
    /// it directly.
    static func onTextureCreated(_ state: MediaImplState) -> MediaImplState {
        var next = state
        next.needsNewTexture = false
        return next
    }

    /// `unload`: the source is gone and the URLs are cleared.
    static func unload(_ state: MediaImplState) -> MediaImplState {
        var next = state
        next.state = .idle
        next.currentUrl = ""
        next.hasSource = false
        next.previousState = nil
        next.previousTime = 0
        return next
    }

    /// The plugin exited (`destroyMediaSource`): no source, new
    /// texture on the next update.
    static func onPluginExited(_ state: MediaImplState) -> MediaImplState {
        var next = state
        next.hasSource = false
        next.needsNewTexture = true
        next.state = .idle
        return next
    }

    /// Bounce-back (`mediaNavigateBounceBack`): returns the impl
    /// state plus the URL the decoder must navigate back to —
    /// the current URL, else the home URL, else nil, in which case
    /// the impl fails and unloads (`setMediaFailed` + `unload()`).
    static func bounceBack(_ state: MediaImplState) -> (MediaImplState, String?) {
        let back = state.currentUrl.isEmpty ? (state.homeUrl.isEmpty ? nil : state.homeUrl) : state.currentUrl
        guard let back else {
            var next = state
            next.state = .idle
            next.failed = true
            return (next, nil)
        }
        var next = state
        next.currentUrl = back
        next.state = .loading
        return (next, back)
    }

    /// A decoded frame for one media face: RGBA8 pixels for the
    /// dirty rect only.
    struct MediaFrame: Equatable {
        /// Full GL texture size the rect sits in.
        var textureWidth: Int
        var textureHeight: Int
        var dirtyX: Int
        var dirtyY: Int
        var dirtyWidth: Int
        var dirtyHeight: Int
        /// dirtyWidth*dirtyHeight*4 bytes, row-major RGBA8,
        /// top-left origin.
        var rgba: Data

        /// The rect sits inside the texture and the byte count
        /// matches it. The V orientation of the rect (whether
        /// dirtyY counts from the top, as the plugin reports it,
        /// or the bottom) is NOT pinned at cf58687 and stays
        /// flagged: the trunk passes the rect through unchanged
        /// and a device run must confirm which edge is up.
        var isValid: Bool {
            textureWidth > 0 && textureHeight > 0 &&
                dirtyWidth > 0 && dirtyHeight > 0 &&
                dirtyX >= 0 && dirtyY >= 0 &&
                dirtyX + dirtyWidth <= textureWidth &&
                dirtyY + dirtyHeight <= textureHeight &&
                rgba.count == dirtyWidth * dirtyHeight * 4
        }
    }

    /// One frame event, queued for the render thread to upload.
    struct MediaFrameEvent: Equatable {
        var objectId: UUID
        var faceIndex: Int
        var frame: MediaFrame
    }
}
