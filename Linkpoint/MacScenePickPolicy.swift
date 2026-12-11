import Foundation

// MARK: - macOS scene/pick/mesh policy (mirror cycle 448, D residual)
//
// Android 5959400e1f409846bf418f3b11eb1c38b9743f84 sub-chunk D
// RESIDUAL only: Models.kt (WornWearable + TeleportHistoryState
// .recentLocations ONLY — TeleportHistory entry/filter and the
// InventoryState link resolution were credited in cycle 447),
// Hud.kt, LlMesh.kt, SceneStore.kt, WorldPicker.kt,
// WorldRenderer.kt + GlesWorldRenderer.kt (twin logic landed
// ONCE here), HudRenderer.kt, GlesShaderLibrary.kt skinning.
// Sub-chunks A (445) / B (446) / C (447) credited, not redone.
//
// macOS translation — NOT a copy of Android/iOS shell code.
// Mouse + keyboard picking in a resizable multi-window shell:
// the same ray/OBB/triangle decisions feed a click (or ⌘-click)
// in whichever window owns the world view; HUD picks resolve in
// the overlay of that window; menu-bar surfaces never pick.
// Filament runs on Metal here, so the GLES skinning rule is
// re-expressed as the equivalent MSL fragment (below) plus the
// CPU weight rule both backends share. No live scene renderer /
// mesh decoder / HUD renderer exists in the mac shell yet
// (base U-67), so these are exact contracts + vectors, live
// only where a surface exists: MacTeleportHistoryState gains
// recentLocations (preserved by every transition) and
// MacWornWearable already carries the Android triple.
// Apple proof pending — no Xcode on this VM.

struct MacVec3_448: Equatable {
    var x: Float; var y: Float; var z: Float
    static let zero = MacVec3_448(x: 0, y: 0, z: 0)
    static let one = MacVec3_448(x: 1, y: 1, z: 1)
    static func + (a: MacVec3_448, b: MacVec3_448) -> MacVec3_448 {
        MacVec3_448(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z)
    }
    static func - (a: MacVec3_448, b: MacVec3_448) -> MacVec3_448 {
        MacVec3_448(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z)
    }
    static func * (a: MacVec3_448, s: Float) -> MacVec3_448 {
        MacVec3_448(x: a.x * s, y: a.y * s, z: a.z * s)
    }
    func dot(_ b: MacVec3_448) -> Float { x * b.x + y * b.y + z * b.z }
    func cross(_ b: MacVec3_448) -> MacVec3_448 {
        MacVec3_448(x: y * b.z - z * b.y, y: z * b.x - x * b.z, z: x * b.y - y * b.x)
    }
}

// MARK: - Models.kt residual

enum MacModels448 {
    /// Android WornWearable(itemId, assetId, wearableType): the
    /// mac record (MacWornWearable, cycles 420-423) already
    /// carries exactly this triple plus a display name; identity
    /// for the D contract is the triple, name excluded.
    static func wornTriple(_ w: MacWornWearable) -> String {
        "\(w.itemId)|\(w.assetId)|\(w.wearableType.rawValue)"
    }
    static func sameWorn(_ a: MacWornWearable, _ b: MacWornWearable) -> Bool {
        wornTriple(a) == wornTriple(b)
    }
    /// TeleportHistoryState.recentLocations defaults empty and
    /// is independent of back/forward stacks (live-wired in
    /// MacTeleportHistoryState this cycle).
    static let recentLocationsDefaultCount = 0
}

// MARK: - Hud.kt pick

enum MacHudPick448 {
    /// Signed scale clamp: |s| < 1e-4 becomes ±1e-4 keeping the
    /// sign (zero counts as positive), so division never blows
    /// up and mirroring is preserved.
    static func clampedScale(_ s: Float) -> Float {
        if abs(s) < 1e-4 { return s < 0 ? -1e-4 : 1e-4 }
        return s
    }
    static func clampedScale(_ s: MacVec3_448) -> MacVec3_448 {
        MacVec3_448(x: clampedScale(s.x), y: clampedScale(s.y), z: clampedScale(s.z))
    }

    /// Möller–Trumbore ray/triangle: (t, bu, bv) or nil.
    static func rayTriangle(origin o: MacVec3_448, dir d: MacVec3_448,
                            _ v0: MacVec3_448, _ v1: MacVec3_448, _ v2: MacVec3_448)
        -> (t: Float, bu: Float, bv: Float)? {
        let e1 = v1 - v0; let e2 = v2 - v0
        let p = d.cross(e2); let det = e1.dot(p)
        if abs(det) < 1e-9 { return nil }
        let inv = 1 / det; let tv = o - v0
        let bu = tv.dot(p) * inv
        if bu < 0 || bu > 1 { return nil }
        let q = tv.cross(e1); let bv = d.dot(q) * inv
        if bv < 0 || bu + bv > 1 { return nil }
        let t = e2.dot(q) * inv
        if t < 0 { return nil }
        return (t, bu, bv)
    }

    struct Face {
        var faceIndex: Int
        var positions: [Float]   // xyz triples, unit-cube space
        var uvs: [Float]         // uv pairs, may be short/absent
        var indices: [Int]
    }
    struct Pick: Equatable {
        var localId: Int64; var faceIndex: Int
        var u: Float; var v: Float; var depth: Float
        var hudX: Float; var hudY: Float; var hudZ: Float
    }

    /// One HUD prim's mesh pick. `localOrigin`/`localDir` are the
    /// ray already rotated into prim space (Android lo/ld);
    /// division by the signed-clamped scale, bounds-checked
    /// indices, barycentric UV with bu/bv clamp fallback when
    /// the UV array is short, depth = hudPos.x - origin.x (the
    /// ray runs along +x in HUD space). Rotation of the local
    /// hit back to HUD space is the caller's quat; here the
    /// axis-aligned form is pinned (identity rotation), which
    /// is what the vectors exercise.
    static func pickPrim(localId: Int64, scale: MacVec3_448,
                         placement: MacVec3_448,
                         origin: MacVec3_448,
                         localOrigin lo: MacVec3_448, localDir ld: MacVec3_448,
                         faces: [Face]) -> Pick? {
        let s = clampedScale(scale)
        let o = MacVec3_448(x: lo.x / s.x, y: lo.y / s.y, z: lo.z / s.z)
        let d = MacVec3_448(x: ld.x / s.x, y: ld.y / s.y, z: ld.z / s.z)
        var best: Pick? = nil
        for face in faces {
            let pos = face.positions; let uv = face.uvs; let idx = face.indices
            var i = 0
            while i + 2 < idx.count {
                let i0 = idx[i]; let i1 = idx[i + 1]; let i2 = idx[i + 2]
                let a = i0 * 3; let b = i1 * 3; let c = i2 * 3
                if a >= 0 && b >= 0 && c >= 0
                    && a + 2 < pos.count && b + 2 < pos.count && c + 2 < pos.count {
                    let v0 = MacVec3_448(x: pos[a], y: pos[a + 1], z: pos[a + 2])
                    let v1 = MacVec3_448(x: pos[b], y: pos[b + 1], z: pos[b + 2])
                    let v2 = MacVec3_448(x: pos[c], y: pos[c + 1], z: pos[c + 2])
                    if let hit = rayTriangle(origin: o, dir: d, v0, v1, v2) {
                        let w0 = 1 - hit.bu - hit.bv
                        let uv0 = i0 * 2; let uv1 = i1 * 2; let uv2 = i2 * 2
                        let u: Float; let v: Float
                        if uv0 >= 0 && uv1 >= 0 && uv2 >= 0
                            && uv0 + 1 < uv.count && uv1 + 1 < uv.count && uv2 + 1 < uv.count {
                            u = w0 * uv[uv0] + hit.bu * uv[uv1] + hit.bv * uv[uv2]
                            v = w0 * uv[uv0 + 1] + hit.bu * uv[uv1 + 1] + hit.bv * uv[uv2 + 1]
                        } else {
                            u = min(max(hit.bu, 0), 1)
                            v = min(max(hit.bv, 0), 1)
                        }
                        let local = o + d * hit.t
                        let hudPos = placement + MacVec3_448(
                            x: local.x * s.x, y: local.y * s.y, z: local.z * s.z)
                        let depth = hudPos.x - origin.x
                        if best == nil || depth < best!.depth {
                            best = Pick(localId: localId, faceIndex: face.faceIndex,
                                        u: u, v: v, depth: depth,
                                        hudX: hudPos.x, hudY: hudPos.y, hudZ: hudPos.z)
                        }
                    }
                }
                i += 3
            }
        }
        return best
    }
}

// MARK: - LlMesh.kt

enum MacLlMesh448 {
    /// alt_inverse_bind_matrix: keep only well-formed 16-float
    /// matrices (mapNotNull — a bad entry no longer poisons the
    /// whole list), then accept only when the surviving count
    /// equals the joint-name count; otherwise nil (no alt).
    static func altInverseBindMatrix(_ entries: [[Float]?], namesCount: Int) -> [[Float]]? {
        let valid = entries.compactMap { e -> [Float]? in
            guard let e = e, e.count == 16 else { return nil }
            return e
        }
        return valid.count == namesCount ? valid : nil
    }
    /// A LOD with zero positions is skipped entirely.
    static func lodSkipped(positionByteCount: Int) -> Bool {
        positionByteCount / 6 <= 0
    }
    /// u16 triangle validation: whole triangles only — a
    /// triangle with any index >= vertexCount is dropped as a
    /// unit (indices never shift across triangle boundaries);
    /// a trailing partial triangle is ignored.
    static func validTriangles(u16Indices: [Int], vertexCount n: Int) -> [Int] {
        var out: [Int] = []
        var t = 0
        while t + 2 < u16Indices.count {
            let i0 = u16Indices[t]; let i1 = u16Indices[t + 1]; let i2 = u16Indices[t + 2]
            if i0 < n && i1 < n && i2 < n { out += [i0, i1, i2] }
            t += 3
        }
        return out
    }
    /// u16 normal decode: v/65535*2-1 per component, then
    /// renormalize; near-zero length (<= 1e-6) falls back to
    /// +Z (0,0,1) instead of NaN.
    static func decodeNormal(_ nx16: Int, _ ny16: Int, _ nz16: Int) -> MacVec3_448 {
        let nx = Float(nx16) / 65535 * 2 - 1
        let ny = Float(ny16) / 65535 * 2 - 1
        let nz = Float(nz16) / 65535 * 2 - 1
        let len = (nx * nx + ny * ny + nz * nz).squareRoot()
        if len > 1e-6 { return MacVec3_448(x: nx / len, y: ny / len, z: nz / len) }
        return MacVec3_448(x: 0, y: 0, z: 1)
    }
    /// Encoded normals are used only when the byte block covers
    /// n*6 bytes; otherwise normals are computed from faces.
    static func useEncodedNormals(byteCount: Int?, vertexCount n: Int) -> Bool {
        guard let byteCount = byteCount else { return false }
        return byteCount >= n * 6
    }
}

// MARK: - SceneStore.kt visited-set traversal

enum MacSceneStore448 {
    /// collectLinksetSubtree: BFS with a visited set — cycles
    /// and shared children are emitted once; the root itself
    /// is visited first (re-collecting a seen root is empty in
    /// the Android form where the set is fresh per call, so a
    /// root always emits; children already seen are skipped).
    static func collectSubtree(root: Int64, childrenByParent: [Int64: [Int64]],
                               existing: Set<Int64>) -> [Int64] {
        var visited = Set<Int64>()
        if !visited.insert(root).inserted { return [] }
        var out: [Int64] = [root]
        var frontier: [Int64] = [root]
        var depth = 0
        while !frontier.isEmpty && depth <= 8 {
            depth += 1
            var next: [Int64] = []
            for pid in frontier {
                for cid in childrenByParent[pid] ?? [] {
                    if !visited.insert(cid).inserted { continue }
                    if !existing.contains(cid) { continue }
                    out.append(cid)
                    next.append(cid)
                }
            }
            frontier = next
        }
        return out
    }
    /// Removal orphan cleanup: walk ALL descendants (not just
    /// direct children) removing each from the spatial index
    /// and animesh set, visited-guarded, depth-capped exactly
    /// as Android (`depth++ <= 8` admits nine frontier levels).
    /// Returns ids in removal order.
    static func removalDescendants(removed: Int64,
                                   childrenByParent: [Int64: [Int64]]) -> [Int64] {
        let initial = childrenByParent[removed] ?? []
        if initial.isEmpty { return [] }
        var visited = Set<Int64>()
        var out: [Int64] = []
        var frontier = initial
        var depth = 0
        while !frontier.isEmpty && depth <= 8 {
            depth += 1
            var next: [Int64] = []
            for cid in frontier {
                if !visited.insert(cid).inserted { continue }
                out.append(cid)
                next += childrenByParent[cid] ?? []
            }
            frontier = next
        }
        return out
    }
}

// MARK: - WorldPicker.kt

enum MacWorldPicker448 {
    /// OBB half extents: avatar torso box with height clamped
    /// 0.6...4.0; rigged mesh posed envelope (1.5, 1.5, 1.8);
    /// rigid prim scale * pad (0.65 when shear/radiusOffset
    /// exceed 1e-4, else 0.5), floored at 0.025 per axis.
    static func halfExtents(isAvatar: Bool, isRigged: Bool, scale: MacVec3_448,
                            shearX: Float, shearY: Float, radiusOffset: Float) -> MacVec3_448 {
        if isAvatar {
            let h = min(max(scale.z, 0.6), 4.0)
            return MacVec3_448(x: 0.32, y: 0.38, z: h * 0.5)
        }
        if isRigged { return MacVec3_448(x: 1.5, y: 1.5, z: 1.8) }
        let pad: Float = (abs(shearX) > 1e-4 || abs(shearY) > 1e-4
            || abs(radiusOffset) > 1e-4) ? 0.65 : 0.5
        return MacVec3_448(
            x: max(abs(scale.x) * pad, 0.025),
            y: max(abs(scale.y) * pad, 0.025),
            z: max(abs(scale.z) * pad, 0.025))
    }
    /// Rigged triangle intersection runs in unscaled (posed)
    /// space: triScale = (1,1,1); rigid uses object scale.
    /// Note Android asks the provider again here without the
    /// avatar exclusion — preserved.
    static func triScale(providerSaysRigged: Bool, scale: MacVec3_448) -> MacVec3_448 {
        providerSaysRigged ? .one : scale
    }
    /// isRigged for extents excludes avatars even if the
    /// provider would say rigged.
    static func extentIsRigged(isAvatar: Bool, providerSaysRigged: Bool) -> Bool {
        !isAvatar && providerSaysRigged
    }
    /// Transform resolution chain (Android Elvis): provider
    /// result, else scene world transform, else skip candidate.
    /// A provider returning nil therefore falls back to the
    /// world transform — pinned as-is.
    enum TransformSource: Equatable { case provider, world, skip }
    static func transformSource(hasProvider: Bool, providerHit: Bool,
                                worldHit: Bool) -> TransformSource {
        if hasProvider && providerHit { return .provider }
        if worldHit { return .world }
        return .skip
    }
}

// MARK: - WorldRenderer / GlesWorldRenderer twins (once)

enum MacRendererPick448 {
    /// isRiggedMeshObject: non-avatar PRIM, mesh sculpt, body
    /// attachment (non-HUD root) or Animesh, decoded skin
    /// present and at least one rigged face.
    static func isRiggedMeshObject(isAvatar: Bool, isPrim: Bool, isMeshSculpt: Bool,
                                   hasAttachRoot: Bool, attachIsHud: Bool,
                                   isAnimesh: Bool, decoded: Bool,
                                   hasSkin: Bool, anyRiggedFace: Bool) -> Bool {
        if isAvatar || !isPrim { return false }
        if !isMeshSculpt { return false }
        let isBodyAttach = hasAttachRoot && !attachIsHud
        if !isBodyAttach && !isAnimesh { return false }
        if !decoded { return false }
        return hasSkin && anyRiggedFace
    }
    enum PickTransform: Equatable {
        case world            // no attach root, or owner not avatar
        case skipHud          // HUD attachment root -> nil
        case avatar           // rigged: owner avatar transform
        case boneAnchored     // rigid attachment on a bone
        case skipNoAvatarTransform
        case skipNoRelative
    }
    static func pickTransform(hasAttachRoot: Bool, attachIsHud: Bool,
                              ownerIsAvatar: Bool, avatarTransformHit: Bool,
                              isRigged: Bool, isRootItself: Bool,
                              relativeHit: Bool) -> PickTransform {
        if !hasAttachRoot { return .world }
        if attachIsHud { return .skipHud }
        if !ownerIsAvatar { return .world }
        if !avatarTransformHit { return .skipNoAvatarTransform }
        if isRigged { return .avatar }
        if !isRootItself && !relativeHit { return .skipNoRelative }
        return .boneAnchored
    }
    /// cpuFacesForPick skinning: decoded rigged mesh with a
    /// non-HUD avatar owner, or Animesh, is CPU-skinned with
    /// the pose palette; height = owner scale.z, else object
    /// scale.z clamped 0.5...3 for Animesh.
    static func skinPickFaces(hasSkin: Bool, anyRiggedFace: Bool,
                              ownerIsAvatar: Bool, isAnimesh: Bool) -> Bool {
        hasSkin && anyRiggedFace && (ownerIsAvatar || isAnimesh)
    }
    static func poseHeight(ownerScaleZ: Float?, objectScaleZ: Float) -> Float {
        ownerScaleZ ?? min(max(objectScaleZ, 0.5), 3)
    }
    /// mediaTextureIds is indexed by faceIndex, not by draw
    /// order i; NULL_ID entries are dropped.
    static func mediaTextureId(ids: [String], faceIndex: Int, nullId: String) -> String? {
        guard faceIndex >= 0 && faceIndex < ids.count else { return nil }
        let id = ids[faceIndex]
        return id == nullId ? nil : id
    }
    /// prim_blend priority is recomputed over ALL applied
    /// faces after each face update (not set-once): any blend
    /// face -> transparent priority, else back to opaque;
    /// HUD draws never touch priority.
    static func priority(hud: Bool, appliedShaderPaths: [String?]) -> Int? {
        if hud { return nil }
        let hasBlend = appliedShaderPaths.contains { $0 == "prim_blend" }
        return hasBlend ? MacFilamentRenderPolicy.priorityTransparentAndParticles
                        : MacFilamentRenderPolicy.priorityOpaqueWorld
    }
    /// FACE_TO_BAKED_SLOT is indexed by faceIndex; out-of-range
    /// faces fall back to UPPER_BAKED.
    static func bakedSlot(faceToBakedSlot: [Int], faceIndex: Int) -> Int {
        if faceIndex >= 0 && faceIndex < faceToBakedSlot.count {
            return faceToBakedSlot[faceIndex]
        }
        return MacAvatarTextureSlots.upperBaked
    }
    /// GLES signature hash gains the gpuSkinningEnabled term
    /// (h = h*31 + flag) so toggling GPU skinning rebuilds.
    static func signatureStep(_ h: Int, gpuSkinningEnabled: Bool) -> Int {
        h &* 31 &+ (gpuSkinningEnabled ? 1 : 0)
    }
}

// MARK: - HudRenderer.kt

enum MacHudRenderer448 {
    /// Missing faces mark the HUD incomplete (retry next sync)
    /// only when the asset has not permanently failed: mesh
    /// sculpts consult the mesh failure table, other sculpts
    /// the sculpt table; no sculpt -> incomplete.
    static func marksIncomplete(hasSculpt: Bool, isMesh: Bool,
                                meshFailed: Bool, sculptFailed: Bool) -> Bool {
        if !hasSculpt { return true }
        let failed = isMesh ? meshFailed : sculptFailed
        return !failed
    }
    /// appearancesFor: sized max(faceIndex,0)+1, negative or
    /// out-of-range face indices are skipped, empty -> empty.
    static func appearanceSlots(faceIndices: [Int]) -> [Int?] {
        if faceIndices.isEmpty { return [] }
        let maxIdx = max(faceIndices.max() ?? 0, 0)
        var apps = [Int?](repeating: nil, count: maxIdx + 1)
        for fi in faceIndices where fi >= 0 && fi < apps.count {
            apps[fi] = fi
        }
        return apps
    }
}

// MARK: - GlesShaderLibrary skinning -> Metal

enum MacSkinning448 {
    /// Weight rule shared by ES2/ES3 (and the Metal port):
    /// normalize by wSum when wSum > 1e-5, else identity —
    /// zero-weight vertices stay put instead of collapsing.
    static func normalizedWeights(_ w: (Float, Float, Float, Float))
        -> (Float, Float, Float, Float)? {
        let wSum = w.0 + w.1 + w.2 + w.3
        if wSum > 1e-5 { return (w.0 / wSum, w.1 / wSum, w.2 / wSum, w.3 / wSum) }
        return nil // identity matrix
    }
    /// MSL equivalent of the Android GLSL skinMat expression,
    /// for the Filament-Metal material path.
    static let metalSkinMatSnippet = """
        float wSum = aWeights.x + aWeights.y + aWeights.z + aWeights.w;
        float4x4 skinMat = wSum > 1e-5
            ? (uBones[j0] * aWeights.x + uBones[j1] * aWeights.y
               + uBones[j2] * aWeights.z + uBones[j3] * aWeights.w) / wSum
            : float4x4(1.0);
        """
}
