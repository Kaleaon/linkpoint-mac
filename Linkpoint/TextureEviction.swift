import Foundation
import Observation
import SwiftUI
import AppKit

// MARK: - GPU texture memory eviction (design §6, mirror cycle 8)
//
// Swift mirror of the Android trunk policy landed in
// Kaleaon/Linkpoint-Android remote main `158606e0` (local
// `1186656`, tree `7ac424b7`; Android sessions 231/232/233,
// COMPLETE ~20:35 CST Nov 30, 2026): `TextureEviction.kt`
// (`DEFAULT_BUDGET_BYTES` 256 MiB trunk default, `selectVictims`
// oldest-first never-used-this-frame, `gpuBytes` exact mip-chain
// sum) + the `GpuTextures` integration (frame counter,
// lastUsed/bytes accounting, `evictFor` on upload,
// `textureCount`/`textureBytesUsed` diagnostics).
//
// Design §6 treatment (NEW-VERSION-DESIGN.md §6, spec-capture
// browser-task:e1b3487a, pinned official viewer `cf58687`):
// the viewer does NOT evict whole textures under pressure — it
// raises discard levels (mip shedding via `scaleDown()`, driven
// by virtual size / on-screen state / discard bias;
// `llviewertexture.cpp:3035`, `llviewertexturelist.cpp:901`).
// The trunk uploads each texture as one immutable Filament
// texture with its full RGBA8 mip chain, so it has no
// re-upload-at-lower-discard path — whole-texture eviction under
// a byte budget is the trunk's translation, a DELIBERATE trunk
// deviation recorded in the design, not a parity miss to chase
// silently. Byte accounting is exact: a texture's GPU bytes are
// the sum of its mip-level byte sizes (the trunk's
// `TextureData.levels` are RGBA8, so this IS the viewer's
// `getMipBytes` sum).
//
// TRAPS NOT COPIED (recorded, not implemented):
//   * Do NOT implement the viewer's discard-level mip shedding
//     as if it were whole-texture eviction — the two mechanisms
//     differ, and this file is the whole-texture one.
//   * `llviewertexturemanager.cpp` does NOT exist at cf58687
//     (`LLViewerTextureManager` is a static-only interface in
//     `llviewertexture.h:619`); `setCachedRawImage` does not
//     exist at cf58687 — the discard path is `scaleDown()`.
//   * No generic object-count cap (the viewer has none).
//   * Rigged volumes are NOT excluded from culling (dynamic
//     LastAnimExtents bounds instead) — recorded in §6; not
//     this chunk's concern, and not a reason to exempt any
//     texture from eviction here.
//
// macOS parameters: mouse + keyboard, multi-window resizable
// desktop UI, menu bar — no iOS code, no touch assumptions.
// The macOS addition over the Android trunk: a memory-pressure
// trigger. macOS posts a memory warning when the system is under
// pressure; the cache treats it as an emergency purge of every
// texture not used this frame (the viewer's emergency-purge
// shape: `gTextureList.updateImageDecodePriority(image, false)`
// for off-screen textures when system-low or `over_pct > 2`).
// Diagnostics surface in the session window
// (`TextureEvictionDiagnosticsView`) and in the menu bar's GPU
// menu (LinkpointApp) — never silently.
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending):
//   * `NSApplication.didReceiveMemoryWarningNotification` —
//     confirm the AppKit symbol name; if the header names it
//     differently, correct the observer registration here.
//   * `@MainActor` on `GpuTextureCache` — confirm the world
//     view's frame callback can call `beginFrame()` /
//     `noteUsed(_:)` / `admit(id:bytes:)` from the main actor
//     (a hop is expected; if the render thread must stay
//     off-main, move the cache off `@MainActor` and protect
//     the maps with a lock instead).
//   * `onEvict` — wire it to the Filament scene's
//     `engine.destroyTexture` once the world view lands; until
//     then it is nil and eviction only drops the accounting.
//   * `TextureEvictionDiagnosticsView` in the session window
//     reads the cache live; confirm the `@StateObject` in
//     LinkpointApp survives window close/reopen the way the
//     voice/text-mode models do.

/// The eviction policy, as pure functions — no Filament, no
/// session, no I/O. Direct mirror of Android
/// `TextureEviction` (`TextureEviction.kt`, session 231).
enum TextureEviction {
    /// Trunk default budget, 256 MiB. NOT a viewer value: the
    /// viewer's autodetect formula is `budget = max(1024,
    /// VRAM / 2)` MB with a 768 MB floor
    /// (`llviewertexture.cpp:483`), and the trunk has no GPU
    /// VRAM detection to feed it. Recorded as tunable (a
    /// `Prefs` key), not hard-wired as parity.
    static let defaultBudgetBytes: Int64 = 256 * 1024 * 1024

    /// The viewer's minimum VRAM budget, 768 MB
    /// (`MIN_VRAM_BUDGET`, `llviewertexture.cpp:483`).
    static let viewerMinimumBudgetMB: Int64 = 768

    /// One uploaded texture as the policy sees it. Direct
    /// mirror of Android `TextureEviction.Entry`.
    struct Entry: Equatable, Hashable {
        var id: UUID
        var bytes: Int64
        var lastUsedFrame: Int64
    }

    /// Victims to evict, oldest-used first, so that admitting
    /// `incomingBytes` keeps the total at or under
    /// `budgetBytes`. Entries in `usedThisFrame` are never
    /// returned. Returns an empty list when the projected total
    /// is already within budget. When the incoming texture alone
    /// exceeds the budget, every eligible entry is returned and
    /// the texture is still admitted (the viewer likewise never
    /// refuses a texture — it only sheds mips).
    ///
    /// Swift's `sorted(by:)` is a stable sort: equal
    /// `lastUsedFrame` keeps insertion order, so the choice is
    /// deterministic — the same guarantee Android's
    /// `sortedBy` gives the trunk.
    static func selectVictims(
        entries: [Entry],
        incomingBytes: Int64,
        budgetBytes: Int64,
        usedThisFrame: Set<UUID>
    ) -> [UUID] {
        var over = entries.reduce(0) { $0 + $1.bytes } + incomingBytes - budgetBytes
        guard over > 0 else { return [] }
        var victims: [UUID] = []
        for entry in entries.sorted(by: { $0.lastUsedFrame < $1.lastUsedFrame }) {
            if over <= 0 { break }
            if usedThisFrame.contains(entry.id) { continue }
            victims.append(entry.id)
            over -= entry.bytes
        }
        return victims
    }

    /// Exact GPU bytes of an uploaded texture: the sum of its
    /// RGBA8 mip levels. Direct mirror of Android
    /// `TextureEviction.gpuBytes` (`TextureData.levels` sizes).
    static func gpuBytes(levelByteCounts: [Int]) -> Int64 {
        levelByteCounts.reduce(0) { $0 + Int64($1) }
    }

    /// Exact GPU bytes of an uploaded `MacTextureData`
    /// (trunk `TextureEviction.gpuBytes(data:)` as changed
    /// by Android `c6c98df0`): the sum of its mip levels
    /// when provided on CPU, or the computed RGBA8
    /// hardware mipmap pyramid down to 1x1 when generated
    /// on GPU. (The level-list overload above is the same
    /// rule's first half; this overload is the whole rule.)
    static func gpuBytes(_ data: MacTextureData) -> Int64 {
        data.gpuBytes
    }

    /// RGBA8 byte counts of the full mip chain for a texture of
    /// the given size, level 0 first, down to 1x1 — the sizes
    /// Android's `TextureOps.mipChain` produces
    /// (`TextureData.kt`). Each level is
    /// `max(1, width >> level) * max(1, height >> level) * 4`.
    static func mipChainByteCounts(width: Int, height: Int) -> [Int] {
        var counts: [Int] = []
        var w = width
        var h = height
        while true {
            counts.append(w * h * 4)
            if w <= 1 && h <= 1 { break }
            w = max(1, w / 2)
            h = max(1, h / 2)
        }
        return counts
    }

    /// The viewer's budget formula (`LLViewerTexture::updateClass`,
    /// `llviewertexture.cpp:483`): `budget = (setting == 0 ?
    /// max(1024, VRAM / 2) : setting)` MB;
    /// `target = max(min(budget - 512, budget * 0.8), 768)` MB.
    /// `RenderTextureVRAMDivisor`'s code fallback is 2
    /// (`:500`); its settings.xml value was NOT pinned, so the
    /// divisor here is the pinned fallback. Integer math:
    /// `budget * 4 / 5` truncates the same way the viewer's
    /// float `budget * 0.8f` floors for every budget in the
    /// vectors (V13–V16). This is a test-vector / diagnostics
    /// helper — the trunk budget stays 256 MiB until a `Prefs`
    /// key and VRAM detection land.
    static func viewerBudget(vramMB: Int64, settingMB: Int64) -> (budgetMB: Int64, targetMB: Int64) {
        let budgetMB = settingMB == 0 ? max(1024, vramMB / 2) : settingMB
        let targetMB = max(min(budgetMB - 512, budgetMB * 4 / 5), viewerMinimumBudgetMB)
        return (budgetMB, targetMB)
    }
}

/// The cache's diagnostics as a value — what the session window
/// and the menu bar's GPU menu read. Never invents a number:
/// every field comes from the cache's accounting.
struct TextureEvictionDiagnostics: Equatable {
    var textureCount: Int = 0
    var textureBytesUsed: Int64 = 0
    var budgetBytes: Int64 = TextureEviction.defaultBudgetBytes
    var evictionsTotal: Int = 0
    var lastEvictionCount: Int = 0
    var lastEvictionFrame: Int64 = 0
    var pressureEvictionsTotal: Int = 0

    /// Fraction of the budget currently held (0 when the budget
    /// is 0; over 1.0 while an oversize texture is admitted).
    var usageFraction: Double {
        guard budgetBytes > 0 else { return 0 }
        return Double(textureBytesUsed) / Double(budgetBytes)
    }

    /// "GPU textures: 12 · 48.2 MiB of 256 MiB (19%) · 3 evicted"
    var summaryLine: String {
        let usedMiB = Double(textureBytesUsed) / Double(1024 * 1024)
        let budgetMiB = Double(budgetBytes) / Double(1024 * 1024)
        let percent = Int((usageFraction * 100).rounded())
        return "GPU textures: \(textureCount) · \(String(format: "%.1f", usedMiB)) MiB of \(String(format: "%.0f", budgetMiB)) MiB (\(percent)%) · \(evictionsTotal) evicted"
    }

    /// "Last eviction: 2 textures on frame 1041 · 1 memory-pressure purge"
    var detailLine: String {
        if evictionsTotal == 0 && pressureEvictionsTotal == 0 {
            return "No evictions yet."
        }
        var parts: [String] = []
        if evictionsTotal > 0 {
            parts.append("Last eviction: \(lastEvictionCount) texture\(lastEvictionCount == 1 ? "" : "s") on frame \(lastEvictionFrame)")
        }
        if pressureEvictionsTotal > 0 {
            parts.append("\(pressureEvictionsTotal) memory-pressure purge\(pressureEvictionsTotal == 1 ? "" : "s")")
        }
        return parts.joined(separator: " · ")
    }
}

/// The macOS shell-side texture cache: the `GpuTextures`
/// accounting shape from the Android trunk, translated to
/// macOS parameters. It owns the frame counter, the
/// lastUsed/bytes accounting, the evict-on-upload hook and the
/// diagnostics — but NOT the Filament textures themselves:
/// there is no Filament scene in the shell yet, so the actual
/// upload / destroy calls are the world view's work. `onEvict`
/// is the seam: the world view sets it to destroy the Filament
/// texture for each evicted id, and until it does, eviction
/// drops the accounting only (recorded, never hidden). It also
/// remembers each held texture's decoded width (`widthsById`)
/// — the spot-projector pass needs it for `PROJECTOR_LOD`
/// (design §6, E-3 material pass; see
/// `projectionTextureWidth(for:)`). The fetcher releases
/// decoded pixels after upload, so the width is remembered
/// here, at admit time, exactly as Android `GpuTexture`
/// remembers it alongside the uploaded texture.
///
/// Threading: `@MainActor` — the session cycle drives
/// `beginFrame()` / `noteUsed(_:)` / `admit(id:bytes:)` from the
/// world view's frame callback on the main actor. See the
/// first-Xcode-build items at the top of this file.
@Observable
@MainActor
final class GpuTextureCache {
    /// The byte budget this cache enforces. The trunk default
    /// (256 MiB); a `Prefs` key replaces it later, not this
    /// chunk.
    @ObservationIgnored let budgetBytes: Int64

    /// Called for every evicted texture id, in victim order —
    /// the world view's hook to destroy the Filament texture.
    /// Nil until the Filament scene lands.
    @ObservationIgnored var onEvict: ((UUID) -> Void)?

    /// The live diagnostics the session window and GPU menu
    /// read. Updated on every mutation.
    private(set) var diagnostics = TextureEvictionDiagnostics()

    // Cycle 435 (PR77): thread-safe resident-full set,
    // readable from the background preload worker.
    @ObservationIgnored private let residentLock = NSLock()
    @ObservationIgnored private var residentFullIds: Set<UUID> = []
    nonisolated func isResidentFull(_ id: UUID) -> Bool {
        residentLock.lock(); defer { residentLock.unlock() }
        return residentFullIds.contains(id)
    }
    nonisolated func markResidentFull(_ id: UUID, isPreviewMip: Bool) {
        residentLock.lock(); defer { residentLock.unlock() }
        if isPreviewMip { residentFullIds.remove(id) } else { residentFullIds.insert(id) }
    }
    @ObservationIgnored private var bytesById: [UUID: Int64] = [:]
    @ObservationIgnored private var lastUsedById: [UUID: Int64] = [:]
    @ObservationIgnored private var usedThisFrame: Set<UUID> = []
    /// Decoded width per held texture id (pixels) — the
    /// spot-projector `PROJECTOR_LOD` = log2(width). Remembered
    /// at admit time (the fetcher releases decoded pixels after
    /// upload); absent when the width was never supplied — the
    /// width is never guessed, and a missing width means no
    /// projector binds for that texture (see
    /// `projectionTextureWidth(for:)`). Dropped with the
    /// texture on every removal path (`remove` / `evict` /
    /// `reset`) so a stale width can never outlive its texture.
    @ObservationIgnored private var widthsById: [UUID: Int] = [:]
    @ObservationIgnored private var frame: Int64 = 0
    @ObservationIgnored private var evictionsTotal = 0
    @ObservationIgnored private var pressureEvictionsTotal = 0
    @ObservationIgnored private var lastEvictionCount = 0
    @ObservationIgnored private var lastEvictionFrame: Int64 = 0
    @ObservationIgnored private var memoryPressureObserver: NSObjectProtocol?

    init(budgetBytes: Int64 = TextureEviction.defaultBudgetBytes) {
        self.budgetBytes = budgetBytes
        diagnostics.budgetBytes = budgetBytes
        // macOS memory-pressure trigger (see the header): the
        // system posts this when memory is tight; the cache
        // answers with an emergency purge of everything not
        // used this frame. The observer is registered here so
        // no caller has to remember it; `handleMemoryPressure()`
        // stays public so the app can also call it from any
        // other pressure source.
        memoryPressureObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleMemoryPressure() }
        }
    }

    deinit {
        if let observer = memoryPressureObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// Uploaded textures currently held, for diagnostics.
    var textureCount: Int { bytesById.count }
    /// Exact GPU bytes currently held (sum of the uploaded mip
    /// chains).
    var textureBytesUsed: Int64 { bytesById.values.reduce(0, +) }

    /// Called once per frame so a burst of arrivals does not
    /// stall one frame. Mirrors Android `GpuTextures.beginFrame`.
    func beginFrame() {
        usedThisFrame.removeAll()
        frame += 1
        refreshDiagnostics()
    }

    /// Mark a held texture used this frame — it is on screen
    /// now and can never be evicted this frame. Mirrors the
    /// `lastUsed[id] = frame; usedThisFrame += id` half of
    /// Android `GpuTextures.get`.
    func noteUsed(_ id: UUID) {
        guard bytesById[id] != nil else { return }
        lastUsedById[id] = frame
        usedThisFrame.insert(id)
        refreshDiagnostics()
    }

    /// The decoded width of a held texture (pixels), or nil
    /// when the texture is not held or its width was never
    /// supplied at admit time. This is the `MacProjectionTextureSource`
    /// half the world view's source implementation reads (from
    /// the main actor, which owns this cache): the bound-
    /// projector selection needs the fetched width for
    /// `PROJECTOR_LOD`, and a nil here means still downloading
    /// / decoding / failed — the caller retries on the next
    /// sync and never binds a projector on a guessed width.
    /// FIRST XCODE BUILD pin: confirm the world view's upload
    /// path passes the real decoded width into `admit` (the
    /// Filament `Texture` itself carries no decoded-pixel
    /// width once uploaded — the width must come from the
    /// decode, before the pixels are released).
    func projectionTextureWidth(for id: UUID) -> Int? {
        widthsById[id]
    }

    /// Admit an uploaded texture of `bytes` GPU bytes,
    /// evicting least-recently-used textures not used this
    /// frame until the projected total fits the budget first.
    /// Returns the evicted ids, oldest first. A single texture
    /// larger than the whole budget is still admitted, after
    /// evicting everything else eligible — the viewer likewise
    /// never refuses a texture. Mirrors Android
    /// `GpuTextures.get`'s upload path (`evictFor` + record).
    /// `width` is the texture's decoded width in pixels
    /// (remembered for `PROJECTOR_LOD` — see
    /// `projectionTextureWidth(for:)`); nil when the caller
    /// does not know it, in which case any previously
    /// remembered width for this id is DROPPED — a re-admit
    /// without a width must not keep serving a stale one.
    @discardableResult
    func admit(id: UUID, bytes: Int64, width: Int? = nil, isPreviewMip: Bool = false) -> [UUID] {
        let evicted = evictFor(incomingBytes: bytes)
        bytesById[id] = bytes
        markResidentFull(id, isPreviewMip: isPreviewMip)
        lastUsedById[id] = frame
        usedThisFrame.insert(id)
        if let width {
            widthsById[id] = width
        } else {
            widthsById.removeValue(forKey: id)
        }
        refreshDiagnostics()
        return evicted
    }

    /// Evict least-recently-used textures not used this frame
    /// until admitting `incomingBytes` fits the budget.
    /// Mirrors Android `GpuTextures.evictFor`.
    @discardableResult
    func evictFor(incomingBytes: Int64) -> [UUID] {
        let entries = bytesById.map { (id, bytes) in
            TextureEviction.Entry(id: id, bytes: bytes, lastUsedFrame: lastUsedById[id] ?? 0)
        }
        let victims = TextureEviction.selectVictims(
            entries: entries,
            incomingBytes: incomingBytes,
            budgetBytes: budgetBytes,
            usedThisFrame: usedThisFrame)
        evict(victims)
        return victims
    }

    /// Evict every held texture not used this frame, oldest
    /// first — the pressure path. Used by
    /// `handleMemoryPressure()` and by the session window's
    /// "Free unused textures" button.
    @discardableResult
    func evictUnused() -> [UUID] {
        let victims = bytesById.keys
            .filter { !usedThisFrame.contains($0) }
            .sorted(by: { (lastUsedById[$0] ?? 0) < (lastUsedById[$1] ?? 0) })
        evict(victims)
        return victims
    }

    /// macOS memory-pressure answer: purge every texture not
    /// used this frame. The evicted textures join the total
    /// eviction count, and the purge itself is counted
    /// separately (`pressureEvictionsTotal`), so a pressure
    /// event stays visible as one instead of dissolving into
    /// the upload eviction count.
    func handleMemoryPressure() {
        let purged = evictUnused()
        if !purged.isEmpty {
            pressureEvictionsTotal += 1
            refreshDiagnostics()
        }
    }

    /// Drop one texture from the accounting (and fire `onEvict`
    /// so the renderer can destroy it). No-op for unknown ids.
    /// The remembered width goes with it — a stale width must
    /// never outlive its texture.
    func remove(_ id: UUID) {
        guard bytesById.removeValue(forKey: id) != nil else { return }
        markResidentFull(id, isPreviewMip: true)
        lastUsedById.removeValue(forKey: id)
        usedThisFrame.remove(id)
        widthsById.removeValue(forKey: id)
        onEvict?(id)
        refreshDiagnostics()
    }

    /// Drop everything — logout / session teardown. Mirrors
    /// Android `GpuTextures.destroy` minus the engine calls
    /// (the world view destroys its Filament textures through
    /// `onEvict`).
    func reset() {
        let ids = Array(bytesById.keys)
        bytesById.removeAll()
        residentLock.lock(); residentFullIds.removeAll(); residentLock.unlock()
        lastUsedById.removeAll()
        usedThisFrame.removeAll()
        widthsById.removeAll()
        for id in ids { onEvict?(id) }
        refreshDiagnostics()
    }

    private func evict(_ victims: [UUID]) {
        guard !victims.isEmpty else { return }
        for victim in victims {
            bytesById.removeValue(forKey: victim)
            markResidentFull(victim, isPreviewMip: true)
            lastUsedById.removeValue(forKey: victim)
            widthsById.removeValue(forKey: victim)
            onEvict?(victim)
        }
        evictionsTotal += victims.count
        lastEvictionCount = victims.count
        lastEvictionFrame = frame
        refreshDiagnostics()
    }

    private func refreshDiagnostics() {
        // c639: called every frame; an equal assignment still
        // invalidates the GPU menu / session readout.
        let next = TextureEvictionDiagnostics(
            textureCount: bytesById.count,
            textureBytesUsed: bytesById.values.reduce(0, +),
            budgetBytes: budgetBytes,
            evictionsTotal: evictionsTotal,
            lastEvictionCount: lastEvictionCount,
            lastEvictionFrame: lastEvictionFrame,
            pressureEvictionsTotal: pressureEvictionsTotal)
        if next != diagnostics { diagnostics = next }
    }
}

/// The session window's GPU texture readout: count, bytes
/// against the budget, eviction totals, and a manual
/// "Free unused textures" button (the same purge the
/// memory-pressure trigger runs automatically). Honest while
/// the Filament world view is unwired: with no uploads yet it
/// says so instead of showing a live-looking zero.
struct TextureEvictionDiagnosticsView: View {
    var cache: GpuTextureCache

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(cache.diagnostics.summaryLine)
                .font(.body.monospaced())
            Text(cache.diagnostics.detailLine)
                .foregroundStyle(.secondary)
            if cache.diagnostics.textureCount == 0 {
                Text("No textures uploaded yet — the Filament world view is not wired in this build, so the cache is empty until the first upload.")
                    .foregroundStyle(.secondary)
            }
            Button("Free unused textures") {
                cache.evictUnused()
            }
            .disabled(cache.diagnostics.textureCount == 0)
            .help("Evict every uploaded texture not used this frame — the same purge macOS memory pressure triggers automatically.")
        }
    }
}
