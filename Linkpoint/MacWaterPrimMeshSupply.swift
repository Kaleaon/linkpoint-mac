import Foundation

// MARK: - Mesh/sculpt prim supply (cycle 104)
//
// Swift mirror of the trunk's LlMesh→PrimMesh supply
// (Android `3b0b7c70`, parent `1e778827`, tree `53e2d24d`,
// committed 2026-12-03T14:15:41Z = 08:15:41 CST —
// `WorldRenderer.syncWaterPrims` + `cpuFacesForPick`,
// `PrimVolume.triangulated()`, `WaterPrimRender.planFor`),
// translated to macOS parameters: no iOS code; the supply
// has no UI surface of its own (a Settings-window pane or
// menu-bar surface shows the water-prim state, never this
// class); keyboard-first Tab/Enter/Esc reach it only through
// that surface. The supply is per-session, not per-window
// (one supply per session, shared by every world-view window
// of that session — the same single-set shape as the
// `MacWaterPrimSessionAdapter` plan cache).
//
// The trunk's shape, kept verbatim:
//   * a mesh prim (sculpt type 5) resolves through the cached,
//     request-once `MeshFetcher` at the distance-appropriate
//     LOD (`MeshLod.selectLodName`); the fetched asset's faces
//     are triangulated so the plan's per-face surface test
//     works per triangle — one LlMesh submesh face spans the
//     whole shape.
//   * a sculpt-map prim (sculpt types 1–4) resolves through
//     the cached, request-once `SculptFetcher`: the fetched
//     image is built once (`Sculpt.build`) into the single
//     grid face and cached under `"assetId:type"`; the grid
//     face spans the whole shape even more so, so it is
//     triangulated the same way.
//   * while the asset is still downloading the supply returns
//     nil and the prim is planned on a later sync (the
//     fetchers request each asset once); the caller re-invokes
//     on the object-sync cadence, exactly like the trunk's
//     `syncWaterPrims` re-running every sync.
//   * sculpt/mesh displacers resolve through the SAME supply
//     (their cut is bounds-based — `displacerCut` reads the
//     mesh bounds — so the triangulated mesh works for them
//     too); the adapter's `displacerCut(for:mesh:...)` takes
//     the triangulated mesh the same way `plan(for:...)` does.
//
// The macOS seams (honest gaps, not fakes): the shell has no
// `LlMesh` decode yet (the base `LlMesh` export is the open
// item — `MacMeshFetcher`'s `MacDecodedMesh` carries lod +
// faceCount only, no vertex data) and no `SculptFetcher`
// (`AssetStreaming.swift`: TextureFetcher / SculptFetcher
// unwired, K-U69-1), so the two decode steps are injected
// closures (`MeshFacesProvider` / `SculptFaceProvider`) the
// session cycle plugs the base decode / `Sculpt.build` into
// when they land — the same injected-Decoder precedent
// `MacMeshFetcher` already uses. This class owns only the
// request-once guard, the LOD selection, the sculpt-face
// cache, and the triangulation — never the download or the
// decode itself. FIRST XCODE BUILD must confirm the plugged
// providers return the prim's local-frame faces (the same
// bridge the cycle-85 `planFor` note names).
//
// Threading: a plain final class guarded by one `NSLock`
// for the sculpt-face cache (the `MacMeshFetcher`
// precedent) — `triangulatedMesh(for:distance:)` may be
// called from the world view's frame callback, and the
// providers complete on the downloader's thread; neither is
// the main actor, so a lock (not `@MainActor`) is the honest
// shape here.
//
// No Xcode compile exists on this VM — Apple proof pending.

/// The mesh/sculpt asset supply for water-prim planning:
/// cached, request-once mesh/sculpt faces, triangulated.
final class MacWaterPrimMeshSupply {
    /// The decoded faces of one mesh asset at one LOD
    /// (the base `LlMesh` decode plug — `MacDecodedMesh`
    /// carries no faces yet, so the session cycle supplies
    /// the decode here when the base export lands). Nil
    /// while the asset is still downloading (the fetcher
    /// was asked once; the bytes have not landed).
    /// `lod` is the `MacMeshLod` header key for the
    /// distance-appropriate detail.
    typealias MeshFacesProvider = (UUID, String) -> [MacWaterPrimMeshFace]?

    /// The single grid face `Sculpt.build` makes from a
    /// sculpt-map image (the base `Sculpt.build` plug —
    /// `SculptFetcher` is unwired, K-U69-1, so the session
    /// cycle supplies the fetch + build here when it lands).
    /// Nil while the image is still downloading.
    typealias SculptFaceProvider = (UUID, Int) -> MacWaterPrimMeshFace?

    /// The cached, request-once mesh-asset fetcher (the
    /// download-once guard for mesh assets; the decode is
    /// the `meshFaces` plug above).
    private let meshFetcher: MacMeshFetcher
    private let meshFaces: MeshFacesProvider
    private let sculptFace: SculptFaceProvider
    /// `RenderVolumeLODFactor` (viewer default 1.0); Prefs
    /// wiring is a follow-up, not this chunk (the trunk's
    /// `WorldRenderer.lodFactor` note, same words).
    private let lodFactor: Float
    private let lock = NSLock()
    /// Built sculpt grid faces, keyed `"assetId:type"`
    /// (the trunk's `sculptFaceCache` key, verbatim).
    private var sculptCache: [String: [MacWaterPrimMeshFace]] = [:]
    /// Insertion order for the cap eviction below.
    private var sculptCacheOrder: [String] = []
    /// The trunk's `sculptFaceCache` cap (64, LRU); the
    /// macOS eviction is insertion-ordered, not LRU — a
    /// sculpt face is re-built cheaply from its cached
    /// image, so recency buys nothing here.
    private static let sculptCacheCapacity = 64

    init(
        meshFetcher: MacMeshFetcher,
        meshFaces: @escaping MeshFacesProvider,
        sculptFace: @escaping SculptFaceProvider,
        lodFactor: Float = MacMeshLod.defaultLodFactor
    ) {
        self.meshFetcher = meshFetcher
        self.meshFaces = meshFaces
        self.sculptFace = sculptFace
        self.lodFactor = lodFactor
    }

    /// The triangulated mesh for a sculpt/mesh prim, or nil
    /// while the asset is still downloading — the caller
    /// plans the prim on a later sync (the fetchers request
    /// each asset once; the caller re-invokes on the
    /// object-sync cadence). Nil also when the object is not
    /// a sculpt prim at all (parametric prims never reach
    /// the supply — the caller hands `planFor` the
    /// `PrimVolume.build` mesh for those, exactly like the
    /// trunk's `syncWaterPrims` branch) or when it carries
    /// no sculpt asset id / type to resolve.
    ///
    /// Mesh prims (type 5) take the LOD for `distance` and
    /// the fetcher's request-once download; sculpt-map prims
    /// (types 1–4) take the cached grid face. Both paths
    /// triangulate: one source face spans the whole shape,
    /// so the plan's per-face surface test only means
    /// something per triangle (trunk `3b0b7c70`).
    func triangulatedMesh(for object: MacWaterPrimObject, distance: Float) -> MacWaterPrimMesh? {
        guard object.hasSculpt,
              let assetId = object.sculptAssetId,
              let type = object.sculptType else { return nil }
        if type == 5 {
            // Mesh: the fetched asset's faces at the
            // distance-appropriate LOD. The trunk ignores
            // `request`'s return here and lets `peek` decide
            // (sculpt below checks it) — mirrored: the
            // request is the once-per-id guard, the provider
            // returning nil is "still downloading".
            _ = meshFetcher.request(id: assetId)
            let lod = MacMeshLod.selectLodName(
                distance: distance,
                radius: Self.meshRadius(scale: object.scale),
                lodFactor: lodFactor)
            guard let faces = meshFaces(assetId, lod) else { return nil }
            return MacWaterPrimMesh(faces: faces).triangulated()
        }
        // Sculpt map: one cached grid face per asset + type.
        let key = "\(assetId.uuidString):\(type)"
        lock.lock()
        if let cached = sculptCache[key] {
            lock.unlock()
            return MacWaterPrimMesh(faces: cached).triangulated()
        }
        lock.unlock()
        guard let face = sculptFace(assetId, type) else { return nil }
        let built = [face]
        lock.lock()
        if sculptCache[key] == nil {
            if sculptCache.count >= Self.sculptCacheCapacity,
               let oldest = sculptCacheOrder.first {
                sculptCache.removeValue(forKey: oldest)
                sculptCacheOrder.removeFirst()
            }
            sculptCacheOrder.append(key)
        }
        sculptCache[key] = built
        lock.unlock()
        return MacWaterPrimMesh(faces: built).triangulated()
    }

    /// The bounding-sphere radius the LOD selection needs.
    /// Trunk `WorldRenderer.meshRadius` (`WorldRenderer.kt:
    /// 1536`), verbatim: half the scale vector's length.
    static func meshRadius(scale: MacWaterVec3) -> Float {
        0.5 * scale.length()
    }

    /// Cached sculpt grid faces currently held.
    var sculptCacheCount: Int {
        lock.lock(); defer { lock.unlock() }
        return sculptCache.count
    }

    /// Drop the sculpt-face cache — logout / session
    /// teardown. The mesh fetcher's own cache is the
    /// session's job (`MacMeshFetcher.clear()`); this
    /// drops only the faces this supply built.
    func clear() {
        lock.lock(); defer { lock.unlock() }
        sculptCache.removeAll()
        sculptCacheOrder.removeAll()
    }
}
