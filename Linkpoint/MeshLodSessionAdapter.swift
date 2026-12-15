import Foundation
import Observation
import simd
import SwiftUI

// MARK: - FIRST XCODE BUILD / OPEN BASE ITEM: the live object feed
//
// This adapter is written against the session's OBJECT UPDATES as
// plain-Swift values on purpose: the live feed does not exist yet
// in the macOS shell (no `ViewerSession` is constructed here —
// `ViewerSession.connect` is the session cycle's work, and the
// base Apple targets are UNVERIFIED). On the first Xcode build /
// the session cycle, confirm in this file only:
//   * the base `ViewerSession` object-update feed spelling —
//     how the shell learns an object's mesh asset id, scale and
//     position per update (Android trunk: `SimObject` —
//     `sculpt.assetId` / `scale` / position; the mesh LOD half
//     reads `sculpt?.kind == SculptKind.MESH`);
//   * the base `LlMesh` decode export — the `MacMeshFetcher`
//     `Decoder` closure is the seam the base decode plugs into
//     (`MacMeshFetcher.swift`); until it lands, `meshFetcher`
//     stays nil and selection still works, the fetch half just
//     returns nil.
//   * the Filament mesh-upload seam — the world view reads
//     `drawSignature(for:cameraPosition:)` + `decodedMesh(for:lodName:)`
//     and uploads the decoded LOD into its own mesh cache keyed
//     by (asset, LOD); the Filament switch itself is the next
//     chunk, not this one.
//
// macOS parameters: selection is mouse-driven (click in a world
// view), not touch; the adapter is per-SESSION, not per-window —
// one scene's LOD selection is shared by every world-view window
// of that session, and the build floater's selection feeds from
// whichever window owns it. The LOD factor is one value per
// session (the viewer's `RenderVolumeLODFactor` is a global
// setting); a per-window factor would contradict the viewer.
// The diagnostics surface in the session window and in the
// menu bar's GPU menu — never silently.

/// One scene object as the mesh-LOD adapter sees it: the
/// identity, last decoded position and scale, and the mesh asset
/// when the object is a mesh. Populated from the session's object
/// updates once the base export above lands; until then it is
/// constructed by the test vectors and by the session cycle's
/// feed shim.
struct MacSceneMeshObject: Equatable, Identifiable {
    var id: Int64 { localId }
    var localId: Int64
    var position: SIMD3<Float>
    var scale: SIMD3<Float>
    /// The mesh asset id when the object is a mesh sculpt
    /// (Android `SimObject.sculpt.assetId`); nil for prims and
    /// for non-mesh sculpts.
    var assetId: UUID?
    /// True when the object is a mesh sculpt (Android
    /// `sculpt?.kind == SculptKind.MESH`). Only mesh objects
    /// get an LOD; prims and sculpt-mapped objects draw at
    /// full detail through the prim/sculpt caches.
    var isMesh: Bool = false
    /// Avatars never reach LOD selection — they draw as prims
    /// (Android `WorldRenderer.meshRadius`: "Avatars never
    /// reach here").
    var isAvatar: Bool = false
}

/// The draw signature of a mesh object: the identity, the asset
/// and the LOD selected this frame. The world view rebuilds the
/// drawn object when the signature changes — approach rebuilds
/// at a higher LOD and retreat drops it again — and keeps it
/// when the signature is unchanged.
///
/// Deliberate deviation from the trunk: Android folds the
/// signature into one `Int` (`WorldRenderer.signature`, a
/// 31-multiplier `hashCode` fold over params / asset / LOD /
/// textures / overrides). Swift's `Hasher` is randomised per
/// process, so a folded `hashValue` is not stable across runs
/// and not comparable in vectors; the shell keeps the
/// structured triple instead and compares it with `==`. The
/// rebuild semantics are identical — only the comparison form
/// differs.
struct MacMeshDrawSignature: Equatable {
    var localId: Int64
    var assetId: UUID?
    /// The LOD header key selected this frame, or nil for a
    /// non-mesh object (no LOD applies).
    var lodName: String?
}

/// The per-session mesh-LOD adapter: owns the LOD factor, the
/// per-frame LOD selection, the draw-signature change tracking
/// and the mesh fetcher seam. Mirrors the Android trunk's
/// `WorldRenderer` LOD half (`WorldRenderer.kt:264-265, 330-336,
/// 343-352`): the LOD is selected from the camera distance +
/// radius `0.5·|scale|`, the mesh cache is keyed by
/// (asset, LOD), and the selected LOD rides in the draw
/// signature so approach rebuilds and retreat drops it — no
/// hysteresis, viewer-faithful.
@Observable
final class MacMeshLodAdapter {
    /// `RenderVolumeLODFactor` (viewer default 1.0); Prefs
    /// wiring is a follow-up, not this chunk. One value per
    /// session — see the header note.
    var lodFactor: Float = MacMeshLod.defaultLodFactor

    /// The mesh fetcher, injected by the session cycle once the
    /// base `LlMesh` decode lands. Nil until then: selection
    /// still works, the fetch half just returns nil — never a
    /// faked decode.
    @ObservationIgnored var meshFetcher: MacMeshFetcher?

    /// The live diagnostics the session window and GPU menu
    /// read. Updated on every selection change.
    private(set) var diagnostics = MacMeshLodDiagnostics()

    /// Last draw signature per object, for rebuild detection.
    @ObservationIgnored private var lastSignatureByLocalId: [Int64: MacMeshDrawSignature] = [:]
    @ObservationIgnored private var selectionChangesTotal = 0

    /// True once the world view has produced a frame — the
    /// histogram's "—" vs zeros rule (spec §4.3): before the
    /// first frame the strip shows "—", not zeros. Set by
    /// `markFrameProduced()` (the world view's per-frame call)
    /// and by `selectionChanged` (a signature implies a frame).
    @ObservationIgnored private var hasProducedFrame = false

    /// The live diagnostics the session window and GPU menu
    /// read. Updated on every selection change.
    var trackedObjectCount: Int { lastSignatureByLocalId.count }

    /// Bounding-sphere radius of an object for LOD selection:
    /// half the length of its scale vector. Trunk choice
    /// (design §6, session 235) — the viewer's radius is
    /// `getVolume()->mLODScaleBias.scaledVec(getScale()).length()`
    /// (`llvovolume.cpp:calcLOD`), whose `mLODScaleBias` the
    /// trunk does not model; 0.5·|scale| is the bounding sphere
    /// of the scaled unit prim.
    func meshRadius(scale: SIMD3<Float>) -> Float {
        0.5 * length(scale)
    }

    /// The distance from `cameraPosition` to `object`, in
    /// metres. The trunk reads the drawable's
    /// `mDistanceWRTCamera`; the shell computes it from the
    /// last decoded position — the same number, once the feed
    /// lands.
    func distance(to object: MacSceneMeshObject, from cameraPosition: SIMD3<Float>) -> Float {
        simd.distance(object.position, cameraPosition)
    }

    /// The LOD header key for `object` at this frame, or nil
    /// for a non-mesh object, an avatar, or an object with no
    /// mesh asset. The one-call selection: distance + radius
    /// through `MacMeshLod.selectLodName` at the session's
    /// `lodFactor`.
    func lodName(for object: MacSceneMeshObject, cameraPosition: SIMD3<Float>) -> String? {
        guard object.isMesh, !object.isAvatar, object.assetId != nil else { return nil }
        return MacMeshLod.selectLodName(
            distance: distance(to: object, from: cameraPosition),
            radius: meshRadius(scale: object.scale),
            lodFactor: lodFactor)
    }

    /// The draw signature for `object` at this frame — the
    /// identity, asset and selected LOD. Nil for a non-mesh
    /// object (the caller draws it through the prim/sculpt
    /// caches, which carry no LOD).
    func drawSignature(for object: MacSceneMeshObject, cameraPosition: SIMD3<Float>) -> MacMeshDrawSignature? {
        guard object.isMesh, !object.isAvatar else { return nil }
        return MacMeshDrawSignature(
            localId: object.localId,
            assetId: object.assetId,
            lodName: lodName(for: object, cameraPosition: cameraPosition))
    }

    /// True when `signature` differs from the last signature
    /// recorded for its object — the world view must rebuild
    /// the drawn object (approach: higher LOD; retreat: lower
    /// LOD). False when unchanged: the drawn object stands.
    /// Records the signature either way, so the next frame
    /// compares against this one. No hysteresis: the same
    /// thresholds apply both directions, so a selection change
    /// in either direction rebuilds at once.
    @discardableResult
    func selectionChanged(_ signature: MacMeshDrawSignature) -> Bool {
        let changed = lastSignatureByLocalId[signature.localId] != signature
        if changed { selectionChangesTotal += 1 }
        lastSignatureByLocalId[signature.localId] = signature
        hasProducedFrame = true
        refreshDiagnostics()
        return changed
    }

    /// The world view calls this once per frame it draws — the
    /// histogram's first-frame marker. Without it, a scene with
    /// zero mesh objects would show "—" forever: a frame with
    /// no mesh objects is a real measurement (all zeros), not
    /// the absence of one.
    func markFrameProduced() {
        hasProducedFrame = true
    }

    /// The live histogram of DRAWN mesh objects by detail —
    /// nil before the first frame (the strip shows "—", spec
    /// §4.3). Counts the last recorded signature per tracked
    /// object; a signature with no LOD (never recorded by
    /// `drawSignature`, only hand-built) is not a drawn mesh
    /// object at an LOD and is not counted.
    func lodHistogram() -> MacLodHistogram? {
        guard hasProducedFrame else { return nil }
        var histogram = MacLodHistogram()
        for signature in lastSignatureByLocalId.values {
            guard let lodName = signature.lodName,
                  let detail = MacMeshLod.lodNames.firstIndex(of: lodName) else { continue }
            switch detail {
            case 0: histogram.lowest += 1
            case 1: histogram.low += 1
            case 2: histogram.medium += 1
            default: histogram.highLod += 1
            }
        }
        return histogram
    }

    /// The selected object's LOD readout as the renderer
    /// reports it — the resolved detail plus the inputs that
    /// produced it. Nil for a non-mesh object, an avatar, or
    /// an object with no mesh asset (no LOD applies — the
    /// overlay shows "No selection"). The displayed tan is the
    /// RAW tan (lodFactor × radius / distance), not the
    /// 0.01-rounded tan the threshold test uses (spec T11);
    /// with a degenerate distance (≤ 0 / NaN) there is no tan
    /// to report, so it is nil and the row shows "—" instead
    /// of an infinity — the distance itself is still shown
    /// as-is (spec §5.5). This is the renderer's own
    /// computation, reported to the overlay — the overlay never
    /// recomputes it (K-LOD-3).
    func selectedReadout(for object: MacSceneMeshObject, cameraPosition: SIMD3<Float>) -> MacLodSelectedReadout? {
        guard object.isMesh, !object.isAvatar, object.assetId != nil else { return nil }
        let distance = distance(to: object, from: cameraPosition)
        let radius = meshRadius(scale: object.scale)
        let detail = MacMeshLod.selectDetail(distance: distance, radius: radius, lodFactor: lodFactor)
        let tan: Float? = (distance <= 0 || distance.isNaN) ? nil : (max(lodFactor, MacMeshLod.minimumLodFactor) * radius / distance)
        return MacLodSelectedReadout(
            detail: detail,
            distance: distance,
            radius: radius,
            tan: tan,
            lodFactor: lodFactor)
    }

    /// One LOD snapshot as the renderer reports it — the
    /// payload the overlay displays, assembled here (the
    /// renderer half) so the world view only has to pass it to
    /// `LodDebugOverlayView`. `selectedObject` is the world
    /// view's current selection, or nil; `drawDistance` and
    /// `showLodDebug` come from the LOD settings store. The
    /// snapshot is session state, never persisted.
    func snapshot(selectedObject: MacSceneMeshObject?, cameraPosition: SIMD3<Float>, drawDistance: Int, showLodDebug: Bool) -> MacLodSnapshot {
        MacLodSnapshot(
            lodFactor: lodFactor,
            drawDistance: drawDistance,
            showLodDebug: showLodDebug,
            histogram: lodHistogram(),
            selected: selectedObject.flatMap { selectedReadout(for: $0, cameraPosition: cameraPosition) })
    }

    /// The decoded mesh for `object` at the selected LOD, if
    /// the fetcher has it — nil while the fetcher is unwired,
    /// the download is pending, or the decode failed (use
    /// `meshFetcher?.failure(id:)` to tell pending from
    /// failed). The world view uploads the returned LOD into
    /// its own mesh cache keyed by (asset, LOD); the Filament
    /// switch itself is the next chunk.
    func decodedMesh(for object: MacSceneMeshObject, lodName: String) -> MacDecodedMesh? {
        guard let assetId = object.assetId else { return nil }
        return meshFetcher?.peek(id: assetId, preferredLod: lodName)
    }

    /// Forget one object's recorded signature — object left
    /// the region / was deleted. Its drawn geometry is the
    /// world view's to destroy; this only drops the tracking.
    func forgetObject(localId: Int64) {
        lastSignatureByLocalId.removeValue(forKey: localId)
        refreshDiagnostics()
    }

    /// Drop all tracking — logout / session teardown. Mirrors
    /// the trunk's cache clears on `destroy`; the fetcher's
    /// own `clear()` is the session cycle's call.
    func reset() {
        lastSignatureByLocalId.removeAll()
        selectionChangesTotal = 0
        hasProducedFrame = false
        refreshDiagnostics()
    }

    private func refreshDiagnostics() {
        let refreshed = MacMeshLodDiagnostics(
            lodFactor: lodFactor,
            trackedObjectCount: lastSignatureByLocalId.count,
            selectionChangesTotal: selectionChangesTotal,
            downloadsStarted: meshFetcher?.downloadStartCount ?? 0,
            fetcherWired: meshFetcher != nil)
        if diagnostics != refreshed { diagnostics = refreshed }
    }
}

/// The LOD diagnostics as a value — what the session window and
/// the menu bar's GPU menu read. Never invents a number: every
/// field comes from the adapter's tracking.
struct MacMeshLodDiagnostics: Equatable {
    var lodFactor: Float = MacMeshLod.defaultLodFactor
    var trackedObjectCount: Int = 0
    var selectionChangesTotal: Int = 0
    var downloadsStarted: Int = 0
    var fetcherWired: Bool = false

    /// "LOD factor 1.0 · 3 objects tracked · 5 selection changes · mesh fetcher not wired"
    var summaryLine: String {
        let factor = String(format: "%.2f", lodFactor)
        let fetcher = fetcherWired ? "\(downloadsStarted) mesh download\(downloadsStarted == 1 ? "" : "s") started" : "mesh fetcher not wired"
        return "LOD factor \(factor) · \(trackedObjectCount) object\(trackedObjectCount == 1 ? "" : "s") tracked · \(selectionChangesTotal) selection change\(selectionChangesTotal == 1 ? "" : "s") · \(fetcher)"
    }

    /// "No mesh objects tracked yet — the world view is not wired in this build, so selection is idle until the first mesh object arrives."
    var detailLine: String {
        if trackedObjectCount == 0 {
            return "No mesh objects tracked yet — the world view is not wired in this build, so selection is idle until the first mesh object arrives."
        }
        if !fetcherWired {
            return "Selection is live; the mesh fetcher is not wired yet, so no LOD is decoded — the base LlMesh export is the open item."
        }
        return "Selection is live and the mesh fetcher is wired."
    }
}

/// The session window's mesh-LOD readout: factor, tracked
/// objects, selection changes, fetcher state. Honest while the
/// Filament world view is unwired: with no mesh objects it says
/// so instead of showing a live-looking zero.
struct MeshLodDiagnosticsView: View {
    var adapter: MacMeshLodAdapter

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(adapter.diagnostics.summaryLine)
                .font(.body.monospaced())
            Text(adapter.diagnostics.detailLine)
                .foregroundStyle(.secondary)
        }
    }
}
