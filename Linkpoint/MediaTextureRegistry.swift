import Foundation

// MARK: - Media-texture registry semantics (design §6, Phase 5
// playback; mirror cycle 67; Android trunk sessions 267/268/269,
// remote main `5c7f4e60`, local `36ff396`, tree `62bbec66`)
//
// A pure-Swift mirror of the media half of the trunk's
// `app/.../world/GpuTextures.kt` (blob `35f52243…` at remote
// `5c7f4e60`): the registry that holds the media textures, the
// dirty-rect upload decision, and the 30 s idle prune —
// `updateMediaFrame` (`:93-113`), `createMediaTexture`
// (`:115-130`), `pruneMediaTextures` (`:134-143`), the
// media-first `get` (`:65-66`), and the destroy half
// (`:171-172`). The trunk's class comment carries the rule this
// registry exists for:
//
//   Media textures live apart: their ids are viewer-local
//   (`LLMediaEntry::getMediaID`), never asset ids, so the fetcher
//   can never resolve them — before this registry a media face sat
//   in "still downloading" forever. A media texture is registered
//   on the first frame, filled with the background colour (the
//   viewer's `updateMediaImage` clear), and updated dirty-rect by
//   dirty-rect; it is pruned after 30 s idle (the viewer's
//   `MAX_INACTIVE_TIME`). Media textures are not LRU-evicted with
//   the asset textures — the impl registry bounds them instead —
//   and they carry no mip chain (levels = 1, like the viewer's
//   per-update recreated texture).
//
// What is real here, and what is the renderer cycle's:
//   * REAL, pure, no Filament: the registry bookkeeping (which
//     media ids are registered, at what size, how many bytes, last
//     used when), the (re)create-vs-dirty-rect decision, the
//     background-colour fill description, the 30 s prune selection,
//     and the media-first lookup rule.
//   * RENDERER CYCLE (Filament on Metal, M3): the actual
//     `MTLTexture` creation, the background-colour fill upload,
//     the dirty-rect `replace(region:…)` upload, and the texture
//     destruction. This file hands the renderer a
//     `MacMediaFrameUpload` describing exactly what to do —
//     `needsNewTexture` + the fill colour when the texture must be
//     (re)created, the dirty rect otherwise — and the renderer
//     reports the result back through `noteUploaded` /
//     `noteDestroyed`. The registry never touches Metal itself,
//     so this file compiles without the Filament framework, like
//     the other pure mirrors.
//   * Unlike the viewer, the trunk does NOT recreate the GL
//     texture on every update (the viewer does so only to dodge a
//     Windows/Nvidia GL blocking quirk) — the registry follows
//     the trunk: recreate only when there is no texture yet, the
//     frame's size changed, or `clearFirst` is set (plugin
//     change).
//
// macOS parameters (translation, never an iOS copy): the registry
// is per-SESSION, not per-window — one registry per playback
// adapter, shared by every window of that session (the same
// single-set shape as the amblit / glow / camera / render-mode
// adapters). The bytes are exact GPU bytes (width × height × 4,
// no mip chain), for the diagnostics the renderer cycle reports.

/// What the renderer must do for one decoded media frame: the
/// trunk's `GpuTextures.updateMediaFrame` decision, as data. When
/// `needsNewTexture` is true the renderer (re)creates the texture
/// at `textureWidth` × `textureHeight`, fills it with
/// `backgroundColorArgb` (the viewer's `updateMediaImage` clear),
/// then uploads the dirty rect; otherwise it uploads only the
/// dirty rect into the existing texture. The dirty rect's V
/// orientation is passed through unchanged — whether dirtyY counts
/// from the top is not pinned at cf58687 and a device run must
/// confirm which edge is up.
struct MacMediaFrameUpload: Equatable {
    var mediaId: UUID
    var needsNewTexture: Bool
    var textureWidth: Int
    var textureHeight: Int
    var backgroundColorArgb: UInt32
    var dirtyX: Int
    var dirtyY: Int
    var dirtyWidth: Int
    var dirtyHeight: Int
    /// The frame's RGBA8 pixels for the dirty rect only
    /// (dirtyWidth*dirtyHeight*4 bytes).
    var rgba: Data
}

/// The media-texture registry: which viewer-local media ids have
/// a texture, at what size, how many bytes, and when each was last
/// used. Pure bookkeeping — the renderer owns the Metal textures
/// and reports uploads and destructions back here.
final class MacMediaTextureRegistry {
    /// Registered media texture sizes, by viewer-local media id.
    private var sizes: [UUID: (width: Int, height: Int)] = [:]
    /// Exact GPU bytes per registered media texture (w × h × 4,
    /// no mip chain).
    private var bytes: [UUID: Int64] = [:]
    /// Last use, wall-clock milliseconds, per media id — the
    /// 30 s idle prune reads this.
    private var lastUsedMs: [UUID: Int64] = [:]
    /// Exact GPU bytes currently held by media textures.
    private(set) var bytesUsed: Int64 = 0

    /// Media textures currently held, for diagnostics.
    var mediaTextureCount: Int { sizes.count }

    /// True when `id` has a registered media texture (the
    /// renderer created it and has not destroyed it).
    func contains(_ id: UUID) -> Bool { sizes[id] != nil }

    /// The registered size for `id`, or nil when there is no
    /// media texture for it.
    func size(for id: UUID) -> (width: Int, height: Int)? { sizes[id] }

    /// The media-first lookup rule (the trunk's `GpuTextures.get`
    /// `:65-66`): a registered media id answers at once and its
    /// last-used time is refreshed — the asset fetcher is never
    /// consulted for a media id. The renderer calls this before
    /// its asset-texture lookup; nil means "no media texture",
    /// and the caller falls through to the asset path, exactly
    /// like the trunk's `get` falls through to the fetcher.
    /// A face shows its diffuse texture until its first frame
    /// lands, because this returns nil until the texture is
    /// registered — the viewer's `setPlaying` gate.
    @discardableResult
    func lookup(_ id: UUID, nowMs: Int64) -> Bool {
        guard sizes[id] != nil else { return false }
        lastUsedMs[id] = nowMs
        return true
    }

    /// Decide the upload for one decoded media frame (the trunk's
    /// `updateMediaFrame`, `GpuTextures.kt:93-113`): the texture
    /// is (re)created — filled with `backgroundColorArgb`, the
    /// viewer's `updateMediaImage` clear — when there is none yet,
    /// when the frame's size changed, or when `clearFirst` is set
    /// (plugin change); otherwise only the frame's dirty rect is
    /// uploaded. Returns nil when the frame is invalid (the
    /// trunk returns false; nothing is registered and nothing is
    /// uploaded). The returned upload is what the renderer
    /// executes; the registry books the (re)creation only after
    /// the renderer reports it back via `noteUploaded`.
    func updateMediaFrame(
        id: UUID,
        frame: MacMediaPlayback.MediaFrame,
        backgroundColorArgb: UInt32,
        clearFirst: Bool
    ) -> MacMediaFrameUpload? {
        guard frame.isValid else { return nil }
        let size = sizes[id]
        let needsNew = size == nil ||
            size?.width != frame.textureWidth ||
            size?.height != frame.textureHeight ||
            clearFirst
        return MacMediaFrameUpload(
            mediaId: id,
            needsNewTexture: needsNew,
            textureWidth: frame.textureWidth,
            textureHeight: frame.textureHeight,
            backgroundColorArgb: backgroundColorArgb,
            dirtyX: frame.dirtyX,
            dirtyY: frame.dirtyY,
            dirtyWidth: frame.dirtyWidth,
            dirtyHeight: frame.dirtyHeight,
            rgba: frame.rgba)
    }

    /// Book a completed upload (the renderer calls this after it
    /// executes an `updateMediaFrame` upload): a (re)creation
    /// replaces the old size and byte count, a dirty-rect upload
    /// keeps them; either way the last-used time refreshes. The
    /// byte count is width × height × 4 — no mip chain, like the
    /// trunk's `mediaBytes` (`GpuTextures.kt:103`).
    func noteUploaded(_ upload: MacMediaFrameUpload, nowMs: Int64) {
        if upload.needsNewTexture {
            bytesUsed -= bytes.removeValue(forKey: upload.mediaId) ?? 0
            sizes[upload.mediaId] = (upload.textureWidth, upload.textureHeight)
            let byteCount = Int64(upload.textureWidth) * Int64(upload.textureHeight) * 4
            bytes[upload.mediaId] = byteCount
            bytesUsed += byteCount
        }
        lastUsedMs[upload.mediaId] = nowMs
    }

    /// Drop media textures idle longer than
    /// `MacMediaPlayback.maxInactiveMs` (the viewer's 30 s rule,
    /// `GpuTextures.kt:134-143`): returns the pruned ids so the
    /// renderer can destroy their Metal textures. The registry
    /// drops only its own bookkeeping — the renderer owns the
    /// destruction, and reports it back via `noteDestroyed` when
    /// it has run (or the ids are simply gone with the registry).
    @discardableResult
    func pruneMediaTextures(nowMs: Int64) -> [UUID] {
        let stale = lastUsedMs
            .filter { nowMs - $0.value > MacMediaPlayback.maxInactiveMs }
            .map { $0.key }
        for id in stale {
            sizes.removeValue(forKey: id)
            bytesUsed -= bytes.removeValue(forKey: id) ?? 0
            lastUsedMs.removeValue(forKey: id)
        }
        return stale
    }

    /// Drop one media texture's bookkeeping after the renderer
    /// destroyed it (the destroy half, `GpuTextures.kt:171-172`).
    func noteDestroyed(_ id: UUID) {
        sizes.removeValue(forKey: id)
        bytesUsed -= bytes.removeValue(forKey: id) ?? 0
        lastUsedMs.removeValue(forKey: id)
    }

    /// Drop every media texture's bookkeeping (teardown /
    /// region switch): returns the ids so the renderer can
    /// destroy their Metal textures first. The trunk's `destroy`
    /// destroys the textures itself; here the renderer does,
    /// and this is the bookkeeping half.
    @discardableResult
    func removeAll() -> [UUID] {
        let ids = Array(sizes.keys)
        sizes.removeAll()
        bytes.removeAll()
        lastUsedMs.removeAll()
        bytesUsed = 0
        return ids
    }
}
