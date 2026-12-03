import Foundation

// MARK: - Killer Frost water prims, render decision (cycle 85)
//
// A framework-free Swift mirror of the Android trunk's
// `WaterPrimRender.kt` (landed remote main `0fb524a8`, commit
// `0fb524a8f02df3c08520afb84b7bda44a147d68b`, parent `474f28cf`,
// tree `2e574e9c`; `WaterPrimRenderTest` 13/13), grounded in the
// format doc `~/workspace/user/files/water-prims-format.md` §4.
// The marker/parser half it consumes is `MacWaterPrim.swift`
// (trunk `WaterPrim.kt`, `d24b2cb3`).
//
// The app renderer consumes `MacWaterPrimPlan.water`: it hides
// the marked prim's own faces, draws water on the surface faces
// at `waterLevel`, and — for an untortured yaw-only box
// (`isFiniteBox`) — draws the finite water box with visible side
// walls down to the prim's bottom. The prim itself stays in the
// scene graph for picking (touch/edit/right-click still hit it);
// only its faces are hidden. The displacer cuts landed in cycle
// 89 (`displacerCut` + `cutsForLevel` below + the slot packing in
// `MacWaterPrimRenderer.swift`, mirroring trunk `dedb0723`):
// a displacer prim cuts the region water and other prim water
// inside its world-XY footprint, with the wake strength rippling
// the edge — the displacer prim's own faces stay drawn and it
// stays pickable. The reflections cubemap bind landed in cycle
// 91 (`0985e441`, design §6 W-3): the pure resolver is
// `MacEnvironmentMapBind.swift`, the renderer seam is
// `MacWaterPrimRenderer.bindEnvironmentMap(_:)`, and the session
// state is `MacWaterPrimSessionAdapter.currentEnvironmentMap`.
// The underwater variant landed in cycle 92 (`84017d51`):
// `isEyeInsideVolume` below, the per-prim swap in
// `MacWaterPrimRenderer.swift`, and the plan-time seam in
// `MacWaterPrimSessionAdapter.isEyeInsideVolume(for:)` — O87-2
// is now closed on the trunk side: all four follow-ups (walls,
// displacer cuts, cubemap bind, underwater variant) are done.
// The reflections cubemap SOURCE landed in cycle 93
// (`84017d51`, same trunk commit — the source half of the
// cycle-91 bind): `MacDynamicCubemap.swift` generates the
// cubemap, `MacReflectionsManager.swift` owns the texture +
// skybox, `MacEnvironmentRenderer.swift` is the region-water
// bind counterpart, and `MacWaterPrimSessionAdapter.
// syncEnvironmentMaps` drives both binds (D91-3 closed).
// Nothing on screen changes from this file alone until the
// Filament world view lands (O85-1).
//
// The mesh handed in is the prim's local-frame geometry
// (`PrimVolume.build` for parametric prims on the trunk, the
// triangulated LlMesh/Sculpt supply for mesh/sculpt prims
// since cycle 104 — trunk `3b0b7c70`: `PrimMesh.
// triangulated()` — one LlMesh submesh face, and
// `Sculpt.build`'s single grid face even more so, spans the
// whole shape, so the surface test only means something per
// triangle; the triangulated mesh's face indices are triangle
// ids, not SL face numbers). Sculpt prims were `.notWater`
// since cycle 87 (trunk `7e523fd1`) — the cycle-104 supply
// lifts that: the surface/level math here is shape-agnostic
// once the mesh arrives. FIRST XCODE BUILD must confirm the
// bridge that supplies the mesh (base `PrimMesh` faces →
// `MacWaterPrimMesh`) and the face-0 colour
// (`MacWaterPrim.faceZeroRgb`).
//
// "Scaled normal" (format §4) is the face normal transformed by
// the inverse-transpose of the prim's (diagonal) scale — the
// geometrically correct normal transform for non-uniform scale —
// then normalised; a face is a surface face when that z exceeds
// 0.5 (`MacWaterPrim.isSurfaceFace`). For uniform scale this
// reduces to the raw local normal. The water level is the top
// (max world Z) of the surface faces' vertices.
//
// "Camera inside" (spec §4, best-effort) is
// `isEyeInsideVolume` below (cycle 92, trunk `84017d51`): the
// eye is in the prim's water when it is inside the closed mesh
// (ray parity) and below the water level. The app renderer swaps
// that prim's surface to the underwater variant (underwater.mat
// with the prim's own fog) while the eye is inside, unless the
// description sets `U0`.
//
// No Xcode compile exists on this VM — Apple proof pending.

// MARK: - Mesh + object inputs

/// One face of a prim's local-frame mesh. Mirrors core `MeshFace`
/// (`PrimVolume.kt:12-20`): `faceIndex`, flat `positions` /
/// `normals` (3 floats per vertex), `uvs`, `indices`.
/// Only positions + normals feed the render decision; `indices`
/// feeds the draw half (`surfaceFootprint`, cycle 87) — empty
/// means "vertex order", exactly like the trunk's fallback.
struct MacWaterPrimMeshFace {
    var faceIndex: Int
    var positions: [Float]
    var normals: [Float]
    var indices: [Int] = []

    var vertexCount: Int { positions.count / 3 }
}

/// A prim's local-frame mesh. Mirrors core `PrimMesh`
/// (`PrimVolume.kt:23-34`): `bounds()` is the axis-aligned
/// bounds as (minX, minY, minZ, maxX, maxY, maxZ), or nil when
/// the mesh has no vertices.
struct MacWaterPrimMesh {
    var faces: [MacWaterPrimMeshFace]

    func bounds() -> [Float]? {
        var any = false
        var b: [Float] = [.greatestFiniteMagnitude, .greatestFiniteMagnitude, .greatestFiniteMagnitude,
                          -.greatestFiniteMagnitude, -.greatestFiniteMagnitude, -.greatestFiniteMagnitude]
        for f in faces {
            for i in 0..<f.vertexCount {
                any = true
                for a in 0..<3 {
                    let v = f.positions[i * 3 + a]
                    if v < b[a] { b[a] = v }
                    if v > b[a + 3] { b[a + 3] = v }
                }
            }
        }
        return any ? b : nil
    }

    /// One face per triangle, each with a fresh sequential
    /// faceIndex and indices (0, 1, 2). Trunk
    /// `PrimMesh.triangulated()` (`PrimVolume.kt`, cycle 104,
    /// `3b0b7c70`), verbatim except the uvs:
    /// `MacWaterPrimMeshFace` carries no uvs (cycle 85 —
    /// nothing in the decision or draw half reads a face's
    /// uvs: `surfaceFootprint` walks positions + indices,
    /// `wallGeometry` computes its own uvs), so the
    /// triangulated faces drop them; positions + normals are
    /// copied per triangle exactly as the trunk copies them.
    /// The sequential indices are triangle ids, NOT the source
    /// SL face numbers — the surface test treats them as the
    /// surface units, and nothing downstream reads them as SL
    /// faces (face-0 colour comes from the TextureEntry,
    /// hiding is by localId). Skin joints/weights are dropped:
    /// a water plan is computed on the bind pose, and rigged
    /// water is out of scope (the macOS face has no skin
    /// fields at all). Triangles with an out-of-range index
    /// are dropped (the decoders already filter; defence in
    /// depth); degenerate (zero-area) triangles are kept —
    /// they contribute no area to a footprint and their
    /// vertices are real mesh vertices.
    func triangulated() -> MacWaterPrimMesh {
        var out: [MacWaterPrimMeshFace] = []
        var next = 0
        for face in faces {
            let idx = face.indices.isEmpty ? Array(0..<face.vertexCount) : face.indices
            var i = 0
            while i + 2 < idx.count {
                let a = idx[i]; let b = idx[i + 1]; let c = idx[i + 2]
                if (0..<face.vertexCount).contains(a)
                    && (0..<face.vertexCount).contains(b)
                    && (0..<face.vertexCount).contains(c) {
                    var positions: [Float] = []
                    var normals: [Float] = []
                    for v in [a, b, c] {
                        positions += [face.positions[v * 3], face.positions[v * 3 + 1],
                                      face.positions[v * 3 + 2]]
                        normals += [face.normals[v * 3], face.normals[v * 3 + 1],
                                    face.normals[v * 3 + 2]]
                    }
                    out.append(MacWaterPrimMeshFace(
                        faceIndex: next, positions: positions, normals: normals,
                        indices: [0, 1, 2]))
                    next += 1
                }
                i += 3
            }
        }
        return MacWaterPrimMesh(faces: out)
    }

    /// A unit box centred on the origin (half-extent 0.5), with
    /// the trunk's test contract: face 0 is the top cap (mean
    /// normal +Z, vertices at local z +0.5), face 1 the bottom
    /// cap, faces 2–5 the sides. The trunk's
    /// `boxSurfaceIsTopFaceOnly` pins surface == [0] and the
    /// top at local z +0.5 for this layout; the side/bottom
    /// winding here only has to fail the z > 0.5 test the same
    /// way the trunk's faces do.
    static func box() -> MacWaterPrimMesh {
        func face(_ index: Int, normal: MacWaterVec3, verts: [MacWaterVec3]) -> MacWaterPrimMeshFace {
            var positions: [Float] = []
            var normals: [Float] = []
            for v in verts {
                positions += [v.x, v.y, v.z]
                normals += [normal.x, normal.y, normal.z]
            }
            // Every face here is a quad: two triangles, [0,1,2, 0,2,3].
            // The draw half (`surfaceFootprint`) walks these indices;
            // without them a quad face would emit 4 vertices, which is
            // not a triangle soup (cycle 87).
            return MacWaterPrimMeshFace(faceIndex: index, positions: positions, normals: normals,
                                        indices: [0, 1, 2, 0, 2, 3])
        }
        let h: Float = 0.5
        return MacWaterPrimMesh(faces: [
            // 0: top cap, +Z.
            face(0, normal: MacWaterVec3(x: 0, y: 0, z: 1), verts: [
                MacWaterVec3(x: -h, y: -h, z: h), MacWaterVec3(x: h, y: -h, z: h),
                MacWaterVec3(x: h, y: h, z: h), MacWaterVec3(x: -h, y: h, z: h)]),
            // 1: bottom cap, −Z.
            face(1, normal: MacWaterVec3(x: 0, y: 0, z: -1), verts: [
                MacWaterVec3(x: -h, y: -h, z: -h), MacWaterVec3(x: -h, y: h, z: -h),
                MacWaterVec3(x: h, y: h, z: -h), MacWaterVec3(x: h, y: -h, z: -h)]),
            // 2: +X side. 3: −X side. 4: +Y side. 5: −Y side.
            face(2, normal: MacWaterVec3(x: 1, y: 0, z: 0), verts: [
                MacWaterVec3(x: h, y: -h, z: -h), MacWaterVec3(x: h, y: h, z: -h),
                MacWaterVec3(x: h, y: h, z: h), MacWaterVec3(x: h, y: -h, z: h)]),
            face(3, normal: MacWaterVec3(x: -1, y: 0, z: 0), verts: [
                MacWaterVec3(x: -h, y: -h, z: -h), MacWaterVec3(x: -h, y: -h, z: h),
                MacWaterVec3(x: -h, y: h, z: h), MacWaterVec3(x: -h, y: h, z: -h)]),
            face(4, normal: MacWaterVec3(x: 0, y: 1, z: 0), verts: [
                MacWaterVec3(x: -h, y: h, z: -h), MacWaterVec3(x: -h, y: h, z: h),
                MacWaterVec3(x: h, y: h, z: h), MacWaterVec3(x: h, y: h, z: -h)]),
            face(5, normal: MacWaterVec3(x: 0, y: -1, z: 0), verts: [
                MacWaterVec3(x: -h, y: -h, z: -h), MacWaterVec3(x: h, y: -h, z: -h),
                MacWaterVec3(x: h, y: -h, z: h), MacWaterVec3(x: -h, y: -h, z: h)]),
        ])
    }

    /// A cylinder with a flat top cap: face 0 is the top cap
    /// (mean normal +Z, vertices at local z +0.5), the rest are
    /// side faces. The trunk's `cylinderSurfaceIsTopFaceOnly`
    /// pins the same contract (surface == [0], level 30.5);
    /// the side count here is a stand-in for the trunk's
    /// detail-24 wall — only face 0 feeds the decision.
    static func cylinder() -> MacWaterPrimMesh {
        var faces: [MacWaterPrimMeshFace] = []
        let h: Float = 0.5
        func face(_ index: Int, normal: MacWaterVec3, verts: [MacWaterVec3]) -> MacWaterPrimMeshFace {
            var positions: [Float] = []
            var normals: [Float] = []
            for v in verts {
                positions += [v.x, v.y, v.z]
                normals += [normal.x, normal.y, normal.z]
            }
            // Quad faces: two triangles, [0,1,2, 0,2,3] (cycle 87 —
            // see `box()`).
            return MacWaterPrimMeshFace(faceIndex: index, positions: positions, normals: normals,
                                        indices: [0, 1, 2, 0, 2, 3])
        }
        faces.append(face(0, normal: MacWaterVec3(x: 0, y: 0, z: 1), verts: [
            MacWaterVec3(x: -h, y: -h, z: h), MacWaterVec3(x: h, y: -h, z: h),
            MacWaterVec3(x: h, y: h, z: h), MacWaterVec3(x: -h, y: h, z: h)]))
        for k in 0..<4 {
            let a = Float(k) * .pi / 2
            let b = Float(k + 1) * .pi / 2
            let n = MacWaterVec3(x: cos((a + b) / 2), y: sin((a + b) / 2), z: 0)
            faces.append(face(k + 1, normal: n, verts: [
                MacWaterVec3(x: h * cos(a), y: h * sin(a), z: -h),
                MacWaterVec3(x: h * cos(b), y: h * sin(b), z: -h),
                MacWaterVec3(x: h * cos(b), y: h * sin(b), z: h),
                MacWaterVec3(x: h * cos(a), y: h * sin(a), z: h)]))
        }
        return MacWaterPrimMesh(faces: faces)
    }
}

/// The per-prim inputs `planFor` needs, in shell-neutral form.
/// Mirrors the `SimObject` fields the trunk reads
/// (`Objects.kt:54-122`): `fullId`, `scale` (trunk default
/// (0.5, 0.5, 0.5)), `position` (region-relative for a root prim;
/// for a child prim the caller must resolve the linkset chain
/// first — see `planFor`), `rotation`, `params`, `textures`
/// (as the face-0 RGBA array — see `MacWaterPrim`), `sculpt`
/// kind — `hasSculpt` is true for ANY sculpt (map or mesh,
/// trunk `SculptInfo != null`, sculpt types 1–5,
/// `Objects.kt:21-26`); `isMesh` is the cycle-85 shorthand for
/// sculpt type 5 only (`SculptKind.MESH`), kept so the cycle-85
/// test contract still reads — new code sets `hasSculpt` —
/// `hasFlexible`.
struct MacWaterPrimObject {
    var fullId: UUID? = nil
    var scale: MacWaterVec3 = MacWaterVec3(x: 0.5, y: 0.5, z: 0.5)
    var position: MacWaterVec3 = .zero
    var rotation: MacWaterQuat = .identity
    var params: MacWaterPrimParams = MacWaterPrimParams()
    var faceZeroColor: [Float]? = nil
    var isMesh: Bool = false
    var hasSculpt: Bool = false
    /// The sculpt asset id + sculpt type (trunk `SculptInfo`,
    /// `Objects.kt:21-26`): type 5 is MESH, types 1–5 are any
    /// sculpt. Nil for a parametric prim. The mesh/sculpt
    /// supply (cycle 104, `MacWaterPrimMeshSupply`) resolves
    /// the asset through these; `hasSculpt` / `isMesh` stay
    /// the decision's shorthand for the same fact.
    var sculptAssetId: UUID? = nil
    var sculptType: Int? = nil
    var hasFlexible: Bool = false
}

// MARK: - EEP water

/// Region/parcel EEP water. Mirrors core `Water`
/// (`Environment.kt:60-68`) with the field order of the trunk
/// constructor. `defaultWater` is `Env.DEFAULT_WATER`
/// (`Environment.kt:135-144`) verbatim, including the
/// LLSettingsWater normal-scale note (plain (1.75, 1.75, 1.75),
/// not cubed) and the default normal-map / transparent-texture
/// UUIDs.
struct MacEepWater {
    var fogColor: [Double]
    var fogDensity: Double
    var fogMod: Double
    var fresnelOffset: Double
    var fresnelScale: Double
    var blurMultiplier: Double
    var normalScale: [Double]
    var scaleAbove: Double
    var scaleBelow: Double
    var wave1Direction: [Double]
    var wave2Direction: [Double]
    var normalMap: UUID
    var transparentTexture: UUID

    static let defaultWater = MacEepWater(
        fogColor: [0.0156, 0.149, 0.2509],
        fogDensity: 2.0,
        fogMod: 0.25,
        fresnelOffset: 0.5,
        fresnelScale: 0.3999,
        blurMultiplier: 0.04,
        normalScale: [1.75, 1.75, 1.75],
        scaleAbove: 0.0299,
        scaleBelow: 0.2,
        wave1Direction: [1.04999, -0.42],
        wave2Direction: [1.10999, -1.16],
        normalMap: UUID(uuidString: "822ded49-9a6c-f61c-cb89-6df54f42cdf4")!,
        transparentTexture: UUID(uuidString: "2bfd3884-7e27-69b9-ba3a-3e673f680004")!
    )
}

// MARK: - Plan + resolved params

/// The render plan for a marked prim. Trunk
/// `WaterPrimRender.Plan`. Equatable since cycle 87: the draw
/// half's `MacWaterPrimRendererEntry` compares entries, and
/// every payload already conforms.
enum MacWaterPrimPlan: Equatable {
    /// Not a water prim (unmarked, or no surface faces).
    case notWater
    /// A displacer, not water: it cuts region water / water prims.
    case displacer(cut: MacDisplacerCut, wakeStrength: Float?)
    case water(
        objectId: UUID?,
        /// Face indices whose scaled normal z > 0.5 (local frame) — SL face
        /// numbers for parametric prims, per-triangle ids for the
        /// triangulated mesh/sculpt supply (cycle 104).
        surfaceFaceIndices: [Int],
        /// World Z of the top of the surface faces.
        waterLevel: Float,
        params: MacResolvedWaterParams,
        /// Untortured box rotated only around the vertical axis.
        isFiniteBox: Bool,
        /// World-space AABB (minX, minY, minZ, maxX, maxY, maxZ);
        /// only for a finite box.
        boxBounds: [Float]?,
        /// The prim flexes; the level is from the undeformed mesh
        /// until the flexi deform lands.
        isFlexible: Bool
    )
}

/// Effective water parameters for one prim: the description
/// tokens win where present, everything else falls back to the
/// region/parcel EEP water. Colour and clarity always come from
/// face 0 (format §2). S/W/O are consumed by
/// `MacWaterPrimRenderer` via `MacWaterPrimWind` (time scale
/// on uTime, wind speed/rotation on the wave directions;
/// cycle 94, trunk `1e424b26`); T is consumed as uTurbulence
/// (cycle 96) and Y as uDynamicWaves (cycle 105) and C as
/// uCaustics (cycle 109, trunk `73c9bdb6` — the surface
/// caustics on the refracted colour, `MacWaterCausticsContract`);
/// V is consumed as uVolumetric (cycle 111, trunk `09a2beda` —
/// the sun-direction brightening of the underwater fog in
/// underwater.mat, `MacWaterVolumetricContract` — the surface
/// does not consume V); R/D/P/a/b are resolved by
/// `MacWaterRefractionContract` into the refraction plan the
/// screen-sample pass will consume (cycle 112, trunk
/// `d7fb4747` — RESOLVED, not consumed: water.mat has no
/// consumer for them yet, no screen sample on macOS either),
/// and they are recorded here so the renderer can grow into
/// them without a second parse.
/// Trunk `WaterPrimRender.ResolvedWaterParams`.
struct MacResolvedWaterParams: Equatable {
    var colour: MacWaterRgb
    /// Face 0 alpha (format §2): the wall colour's alpha — the
    /// plain prim's own side faces, as other viewers see them.
    /// Trunk `WaterPrimRender.ResolvedWaterParams.wallAlpha`
    /// (cycle 88, `b8e4fb27`).
    var wallAlpha: Float
    var clarity: Float
    var fogDensity: Float
    var fogModifier: Float
    var waveletNormalScale: [Float]
    var largeWaveDirection: [Float]
    var smallWaveDirection: [Float]
    var fresnelScale: Float
    var fresnelOffset: Float
    var refractionAbove: Float
    var refractionBelow: Float
    var blurMultiplier: Float
    var normalMapId: UUID
    var refractionMode: MacRefractionMode?
    var refractionDepth: Float?
    var dispersion: Float?
    var windSpeed: Float?
    var windRotation: Float?
    var turbulence: Float?
    var timeScale: Float?
    var caustics: Float?
    var volumetricLighting: Bool?
    var dynamicWaves: Bool?
    var underwaterEffect: Bool?
}

// MARK: - Render decision

/// Killer Frost water prims, rendering rules (format §4; Phase 5
/// track, step (c)+(d)): the pure render decision for a marked
/// prim, computed from the object, its parsed
/// `MacWaterPrimSettings`, and the region/parcel EEP water the
/// settings fall back to. Trunk `WaterPrimRender`.
enum MacWaterPrimRender {
    private static let eps: Float = 1e-4

    /// The render plan for a marked prim. `mesh` is the prim's
    /// local-frame geometry: `PrimVolume.build` for parametric
    /// prims, the triangulated LlMesh/Sculpt supply for
    /// mesh/sculpt prims (the caller resolves the asset first;
    /// a mesh whose asset has not arrived yet is planned on a
    /// later sync, not here — cycle 104, trunk `3b0b7c70`).
    /// `worldPosition` / `worldRotation` are the prim's
    /// region-space transform — for a root prim they are the
    /// object's own position / rotation; for a child prim the
    /// caller must resolve the linkset chain first, because
    /// the object fields are parent-relative.
    static func planFor(
        object: MacWaterPrimObject,
        settings: MacWaterPrimSettings,
        mesh: MacWaterPrimMesh,
        eep: MacEepWater,
        worldPosition: MacWaterVec3? = nil,
        worldRotation: MacWaterQuat? = nil
    ) -> MacWaterPrimPlan {
        let pos = worldPosition ?? object.position
        let rot = worldRotation ?? object.rotation
        if settings.isDisplacer {
            return .displacer(cut: settings.displacerCut, wakeStrength: settings.wakeStrength)
        }
        // Mesh/sculpt prims reach here with the triangulated
        // supply (the caller hands in `triangulated()` of the
        // LlMesh faces / sculpt-map grid face), so the surface
        // math below applies to them exactly as to parametric
        // prims. Only the finite-box rule stays parametric: a
        // mesh/sculpt prim's params are defaults, which would
        // false-positive as an untortured box, and its shape is
        // the asset, not the parametric volume. Cycle 104
        // (trunk `3b0b7c70`) drops the cycle-87 sculpt guard
        // (`7e523fd1`); `hasSculpt` subsumes `isMesh`, so the
        // one check covers both.
        let surface = surfaceFaceIndices(mesh: mesh, scale: object.scale)
        if surface.isEmpty { return .notWater }
        let level = waterLevel(mesh: mesh, surfaceFaces: surface, scale: object.scale,
                               worldPosition: pos, worldRotation: rot)
        let finiteBox = !object.hasSculpt && isUntorturedBox(object.params) && isYawOnly(rot)
        let bounds = finiteBox
            ? worldBounds(mesh: mesh, scale: object.scale, worldPosition: pos, worldRotation: rot)
            : nil
        return .water(
            objectId: object.fullId,
            surfaceFaceIndices: surface,
            waterLevel: level,
            params: resolveParams(settings: settings, eep: eep, faceZeroColor: object.faceZeroColor),
            isFiniteBox: finiteBox,
            boxBounds: bounds,
            isFlexible: object.hasFlexible
        )
    }

    /// Untortured box: square profile (low nibble 1, no hole),
    /// line path, everything else at default.
    static func isUntorturedBox(_ p: MacWaterPrimParams) -> Bool {
        p.pathCurve == 0x10 && p.profileCurve == 1 &&
            p.pathBegin == 0 && p.pathEnd == 1 &&
            p.pathScaleX == 1 && p.pathScaleY == 1 &&
            p.shearX == 0 && p.shearY == 0 &&
            p.twist == 0 && p.twistBegin == 0 &&
            p.radiusOffset == 0 &&
            p.taperX == 0 && p.taperY == 0 &&
            p.revolutions == 1 && p.skew == 0 &&
            p.profileBegin == 0 && p.profileEnd == 1 && p.profileHollow == 0
    }

    /// True when the rotation is about the vertical (Z) axis only.
    static func isYawOnly(_ q: MacWaterQuat) -> Bool {
        abs(q.x) < eps && abs(q.y) < eps
    }

    /// Face indices whose scaled (inverse-transpose) mean normal
    /// has z > 0.5.
    static func surfaceFaceIndices(mesh: MacWaterPrimMesh, scale: MacWaterVec3) -> [Int] {
        var out: [Int] = []
        for face in mesh.faces {
            guard let n = meanNormal(face) else { continue }
            let scaled = scaledNormal(n, scale: scale)
            if MacWaterPrim.isSurfaceFace(scaled.z) { out.append(face.faceIndex) }
        }
        return out
    }

    /// Max world Z over the vertices of the given faces.
    static func waterLevel(
        mesh: MacWaterPrimMesh,
        surfaceFaces: [Int],
        scale: MacWaterVec3,
        worldPosition: MacWaterVec3,
        worldRotation: MacWaterQuat
    ) -> Float {
        let wanted = Set(surfaceFaces)
        var top: Float = -.infinity
        for face in mesh.faces {
            guard wanted.contains(face.faceIndex) else { continue }
            for i in 0..<face.vertexCount {
                let local = MacWaterVec3(x: face.positions[i * 3], y: face.positions[i * 3 + 1],
                                         z: face.positions[i * 3 + 2])
                let world = worldPosition + worldRotation.rotate(scaled(local, scale: scale))
                if world.z > top { top = world.z }
            }
        }
        return top
    }

    /// World-space XY footprint of the water surface, as a
    /// de-indexed triangle soup at z = 0. Trunk
    /// `WaterPrimRender.SurfaceGeometry` (cycle 87, `7e523fd1`).
    /// `positions` is flat XYZ (3 floats per vertex);
    /// `indexCount` is the vertex count (positions.count / 3).
    struct MacWaterPrimSurfaceGeometry: Equatable {
        var positions: [Float]
        var indexCount: Int
    }

    /// The surface faces' triangles in world space, projected to
    /// the XY plane at z = 0: the water material's vertex stage
    /// lifts every vertex to the plan's `waterLevel`, so the mesh
    /// carries world XY only and the entity transform stays
    /// identity (the region water quad works the same way). A
    /// tilted top face projects to its footprint — the water
    /// surface is flat at the plan's level by the spec's rule,
    /// whatever the prim's tilt; overlapping projected triangles
    /// blend like the region water's single quad. Empty indices
    /// fall back to the face's vertex order. Trunk
    /// `WaterPrimRender.surfaceFootprint` (cycle 87, `7e523fd1`),
    /// verbatim.
    static func surfaceFootprint(
        plan: MacWaterPrimPlan,
        mesh: MacWaterPrimMesh,
        worldPosition: MacWaterVec3,
        worldRotation: MacWaterQuat,
        scale: MacWaterVec3
    ) -> MacWaterPrimSurfaceGeometry? {
        guard case let .water(_, surfaceFaceIndices, _, _, _, _, _) = plan else { return nil }
        let wanted = Set(surfaceFaceIndices)
        var positions: [Float] = []
        for face in mesh.faces {
            guard wanted.contains(face.faceIndex) else { continue }
            let idx = face.indices.isEmpty ? Array(0..<face.vertexCount) : face.indices
            for vi in idx {
                let local = MacWaterVec3(x: face.positions[vi * 3], y: face.positions[vi * 3 + 1],
                                         z: face.positions[vi * 3 + 2])
                let world = worldPosition + worldRotation.rotate(scaled(local, scale: scale))
                positions += [world.x, world.y, 0]
            }
        }
        return MacWaterPrimSurfaceGeometry(positions: positions, indexCount: positions.count / 3)
    }

    /// The four side walls of a finite water box, as a de-indexed
    /// triangle soup in world space. Trunk
    /// `WaterPrimRender.WallGeometry` (cycle 88, `b8e4fb27`).
    /// `positions` / `normals` are flat XYZ (3 floats per
    /// vertex), `uvs` flat UV (2 per vertex); `indexCount` is
    /// the vertex count (positions.count / 3) — T87-4: a vertex
    /// count, not an index count, like
    /// `MacWaterPrimSurfaceGeometry`.
    struct MacWaterPrimWallGeometry: Equatable {
        var positions: [Float] = []
        var normals: [Float] = []
        var uvs: [Float] = []
        var indexCount: Int = 0
    }

    /// The side walls of a finite water box (format §4: "visible
    /// side walls"): the four vertical faces of the box, from its
    /// bottom to the water level, in world space. Only
    /// `.water` plans with `isFiniteBox` have walls — any other
    /// plan returns an empty geometry (indexCount 0).
    ///
    /// The walls are built from the mesh's local bounds, NOT the
    /// plan's world AABB: a yaw-rotated box's AABB is wider than
    /// the box itself, so AABB walls would float outside the
    /// prim. Each wall is two triangles (6 vertices, 24 total);
    /// the top edge sits at the plan's water level and the bottom
    /// edge at the box's world-space bottom; uvs run 0..1 across
    /// each wall and 0 at the bottom to 1 at the top.
    ///
    /// Normals point outward from the box centre, so the lighting
    /// stays right under a mirrored (negative-scale) box too.
    /// Walls whose width or height is ~0 are skipped — they are
    /// invisible anyway — and a box whose bottom is at or above
    /// its water level (a mirrored box) has no walls at all.
    /// Trunk `WaterPrimRender.wallGeometry` (cycle 88,
    /// `b8e4fb27`), verbatim.
    static func wallGeometry(
        plan: MacWaterPrimPlan,
        mesh: MacWaterPrimMesh,
        worldPosition: MacWaterVec3,
        worldRotation: MacWaterQuat,
        scale: MacWaterVec3
    ) -> MacWaterPrimWallGeometry {
        guard case let .water(_, _, waterLevel, _, isFiniteBox, _, _) = plan,
              isFiniteBox else { return MacWaterPrimWallGeometry() }
        guard let b = mesh.bounds() else { return MacWaterPrimWallGeometry() }
        let topZ = waterLevel
        let bottomZ = worldPosition.z + b[2] * scale.z
        guard bottomZ < topZ else { return MacWaterPrimWallGeometry() }
        // Footprint corners in world space (yaw-only rotation leaves z
        // alone, so the corners are computed at local z = 0 and take their
        // z from bottomZ/topZ): (minX,minY), (maxX,minY), (maxX,maxY),
        // (minX,maxY).
        var footprint: [MacWaterVec3] = []
        for i in 0..<4 {
            let lx: Float = (i == 0 || i == 3) ? b[0] : b[3]
            let ly: Float = (i == 0 || i == 1) ? b[1] : b[4]
            let w = worldPosition + worldRotation.rotate(
                MacWaterVec3(x: lx * scale.x, y: ly * scale.y, z: 0))
            footprint.append(MacWaterVec3(x: w.x, y: w.y, z: 0))
        }
        let cx = footprint.reduce(Float(0)) { $0 + $1.x } / 4
        let cy = footprint.reduce(Float(0)) { $0 + $1.y } / 4
        // Walls as (from, to) footprint pairs for the bottom edge, ordered
        // so the quad is CCW seen from outside: y=min (fp0→fp1), y=max
        // (fp2→fp3), x=max (fp1→fp2), x=min (fp3→fp0). Each wall's four
        // vertices are (from,bottom), (to,bottom), (to,top), (from,top).
        let walls = [(0, 1), (2, 3), (1, 2), (3, 0)]
        var positions: [Float] = []
        var normals: [Float] = []
        var uvs: [Float] = []
        for (from, to) in walls {
            let c0 = footprint[from]
            let c1 = footprint[to]
            // Skip a degenerate wall (zero width): it has no visible area
            // and its outward normal would be undefined.
            let wdx = c1.x - c0.x
            let wdy = c1.y - c0.y
            if wdx * wdx + wdy * wdy < 1e-12 { continue }
            let midX = (c0.x + c1.x) / 2
            let midY = (c0.y + c1.y) / 2
            var nx = midX - cx
            var ny = midY - cy
            let len = (nx * nx + ny * ny).squareRoot()
            if len < 1e-6 { continue }
            nx /= len
            ny /= len
            // (bottom-left, bottom-right, top-right, top-left) as
            // (bl, br, tr, tl); triangles (bl, br, tr) + (bl, tr, tl).
            let verts: [(Float, Float, Float)] = [
                (c0.x, c0.y, bottomZ), (c1.x, c1.y, bottomZ),
                (c1.x, c1.y, topZ), (c0.x, c0.y, topZ),
            ]
            let vertUvs: [(Float, Float)] = [(0, 0), (1, 0), (1, 1), (0, 1)]
            for vi in [0, 1, 2, 0, 2, 3] {
                let v = verts[vi]
                positions += [v.0, v.1, v.2]
                normals += [nx, ny, 0]
                uvs += [vertUvs[vi].0, vertUvs[vi].1]
            }
        }
        return MacWaterPrimWallGeometry(
            positions: positions, normals: normals, uvs: uvs,
            indexCount: positions.count / 3)
    }

    /// World-space AABB of the mesh: the 8 corners of the local
    /// bounds, scaled, rotated, translated.
    static func worldBounds(
        mesh: MacWaterPrimMesh,
        scale: MacWaterVec3,
        worldPosition: MacWaterVec3,
        worldRotation: MacWaterQuat
    ) -> [Float]? {
        guard let b = mesh.bounds() else { return nil }
        var minX: Float = .greatestFiniteMagnitude
        var minY: Float = .greatestFiniteMagnitude
        var minZ: Float = .greatestFiniteMagnitude
        var maxX: Float = -.greatestFiniteMagnitude
        var maxY: Float = -.greatestFiniteMagnitude
        var maxZ: Float = -.greatestFiniteMagnitude
        for cx in 0...1 {
            for cy in 0...1 {
                for cz in 0...1 {
                    let local = MacWaterVec3(
                        x: cx == 0 ? b[0] : b[3],
                        y: cy == 0 ? b[1] : b[4],
                        z: cz == 0 ? b[2] : b[5])
                    let w = worldPosition + worldRotation.rotate(scaled(local, scale: scale))
                    if w.x < minX { minX = w.x }
                    if w.y < minY { minY = w.y }
                    if w.z < minZ { minZ = w.z }
                    if w.x > maxX { maxX = w.x }
                    if w.y > maxY { maxY = w.y }
                    if w.z > maxZ { maxZ = w.z }
                }
            }
        }
        return [minX, minY, minZ, maxX, maxY, maxZ]
    }

    /// Water.mat carries this many displacer slots
    /// (`uDisplacerRect0..3`, format §3 `d`/`x`/`k`).
    /// Trunk `WaterPrimRender.MAX_DISPLACERS` (cycle 89,
    /// `dedb0723`).
    static let maxDisplacers = 4

    /// One displacer cut, resolved to world space: the prim's
    /// world-space XY footprint as an AABB (minX, minY, maxX,
    /// maxY), its world Z range, what it cuts, and its wake
    /// strength (format §3, `d`/`x`/`k`).
    ///
    /// The footprint is the world AABB of the prim's mesh
    /// bounds — for a yaw-rotated box that is wider than the
    /// box itself, so the cut covers a slightly larger
    /// rectangle than the prim (same caveat as a water plan's
    /// `boxBounds`; the walls in `wallGeometry` are built
    /// from the true corners instead). The cut applies to a
    /// water surface at level L only when the prim's Z range
    /// straddles L (zMin < L < zMax): a hull sitting in the
    /// water cuts it, a prim floating above it or sunk below
    /// it does not. The displacer prim's own faces stay drawn
    /// — it is a normal prim, not water — and it stays
    /// pickable. Trunk `WaterPrimRender.DisplacerCutGeometry`
    /// (cycle 89, `dedb0723`).
    struct MacWaterDisplacerCutGeometry: Equatable {
        /// World XY footprint: minX, minY, maxX, maxY.
        var rect: [Float]
        var zMin: Float
        var zMax: Float
        var cut: MacDisplacerCut
        /// Wake strength `k` (format §3, 0..10); 0 when the
        /// description has no `k`.
        var wakeStrength: Float

        /// Footprint area, for the largest-first ordering in
        /// `cutsForLevel`.
        var area: Float { (rect[2] - rect[0]) * (rect[3] - rect[1]) }
    }

    /// World-space cut geometry for a displacer prim, or nil
    /// when the prim has no usable bounds. Trunk
    /// `WaterPrimRender.displacerCut` (cycle 89, `dedb0723`),
    /// verbatim: the rect is the world AABB's XY, the Z range
    /// is the AABB's Z, the cut is the description's `x`, the
    /// wake is the description's `k` (0 when absent).
    static func displacerCut(
        object: MacWaterPrimObject,
        settings: MacWaterPrimSettings,
        mesh: MacWaterPrimMesh,
        worldPosition: MacWaterVec3? = nil,
        worldRotation: MacWaterQuat? = nil,
        scale: MacWaterVec3? = nil
    ) -> MacWaterDisplacerCutGeometry? {
        let pos = worldPosition ?? object.position
        let rot = worldRotation ?? object.rotation
        let sc = scale ?? object.scale
        guard let b = worldBounds(mesh: mesh, scale: sc, worldPosition: pos, worldRotation: rot)
        else { return nil }
        return MacWaterDisplacerCutGeometry(
            rect: [b[0], b[1], b[3], b[4]],
            zMin: b[2], zMax: b[5],
            cut: settings.displacerCut,
            wakeStrength: settings.wakeStrength ?? 0)
    }

    /// The displacers that cut the water surface at
    /// `waterLevel`, most significant first (largest footprint
    /// area), capped at `max` (`maxDisplacers` — the water.mat
    /// uniform slots). `want` is the water kind: `.region`
    /// takes cuts of `.region`/`.both`, `.prims` takes
    /// `.prims`/`.both` (`.both` and `.none` are not valid
    /// `want` values and match nothing). A displacer counts
    /// only when its Z range straddles the level — strictly:
    /// a level exactly at zMin or zMax does not straddle.
    /// Trunk `WaterPrimRender.cutsForLevel` (cycle 89,
    /// `dedb0723`), verbatim.
    static func cutsForLevel(
        _ cuts: [MacWaterDisplacerCutGeometry],
        waterLevel: Float,
        want: MacDisplacerCut,
        max: Int
    ) -> [MacWaterDisplacerCutGeometry] {
        Array(cuts.filter { c in
            (want == .region && (c.cut == .region || c.cut == .both)) ||
            (want == .prims && (c.cut == .prims || c.cut == .both))
        }.filter { $0.zMin < waterLevel && $0.zMax > waterLevel }
            .sorted { $0.area > $1.area }
            .prefix(max))
    }

    /// Description tokens over EEP water; colour/clarity from
    /// face 0 (format §2–§3).
    static func resolveParams(
        settings: MacWaterPrimSettings,
        eep: MacEepWater,
        faceZeroColor: [Float]?
    ) -> MacResolvedWaterParams {
        let clarity = MacWaterPrim.clarityFromEntry(faceZeroColor)
        return MacResolvedWaterParams(
            colour: MacWaterPrim.faceZeroRgb(faceZeroColor),
            wallAlpha: MacWaterPrim.faceZeroAlpha(faceZeroColor),
            clarity: clarity,
            fogDensity: MacWaterPrim.fogDensityFromClarity(clarity),
            fogModifier: Float(settings.underwaterFogModifier ?? Float(eep.fogMod)),
            waveletNormalScale: settings.waveletNormalScale ?? eep.normalScale.map { Float($0) },
            largeWaveDirection: settings.largeWaveDirection ?? eep.wave1Direction.map { Float($0) },
            smallWaveDirection: settings.smallWaveDirection ?? eep.wave2Direction.map { Float($0) },
            fresnelScale: Float(settings.fresnel?.indices.contains(0) == true ? settings.fresnel![0] : Float(eep.fresnelScale)),
            fresnelOffset: Float(settings.fresnel?.indices.contains(1) == true ? settings.fresnel![1] : Float(eep.fresnelOffset)),
            refractionAbove: Float(settings.refractionAbove ?? Float(eep.scaleAbove)),
            refractionBelow: Float(settings.refractionBelow ?? Float(eep.scaleBelow)),
            blurMultiplier: Float(settings.blurMultiplier ?? Float(eep.blurMultiplier)),
            normalMapId: settings.normalMapId ?? eep.normalMap,
            refractionMode: settings.refractionMode,
            refractionDepth: settings.refractionDepth,
            dispersion: settings.dispersion,
            windSpeed: settings.windSpeed,
            windRotation: settings.windRotation,
            turbulence: settings.turbulence,
            timeScale: settings.timeScale,
            caustics: settings.caustics,
            volumetricLighting: settings.volumetricLighting,
            dynamicWaves: settings.dynamicWaves,
            underwaterEffect: settings.underwaterEffect
        )
    }

    /// Mean of the face's vertex normals, or nil when the face
    /// has no vertices.
    private static func meanNormal(_ face: MacWaterPrimMeshFace) -> MacWaterVec3? {
        guard face.vertexCount > 0 else { return nil }
        var x: Float = 0
        var y: Float = 0
        var z: Float = 0
        for i in 0..<face.vertexCount {
            x += face.normals[i * 3]
            y += face.normals[i * 3 + 1]
            z += face.normals[i * 3 + 2]
        }
        return MacWaterVec3(x: x, y: y, z: z).normalized()
    }

    /// Inverse-transpose normal transform for a diagonal scale
    /// (guarded against a zero axis).
    private static func scaledNormal(_ n: MacWaterVec3, scale: MacWaterVec3) -> MacWaterVec3 {
        let sx: Float = abs(scale.x) < 1e-6 ? 1e-6 : scale.x
        let sy: Float = abs(scale.y) < 1e-6 ? 1e-6 : scale.y
        let sz: Float = abs(scale.z) < 1e-6 ? 1e-6 : scale.z
        return MacWaterVec3(x: n.x / sx, y: n.y / sy, z: n.z / sz).normalized()
    }

    private static func scaled(_ v: MacWaterVec3, scale: MacWaterVec3) -> MacWaterVec3 {
        MacWaterVec3(x: v.x * scale.x, y: v.y * scale.y, z: v.z * scale.z)
    }

    /// Best-effort "camera inside" test (spec §4): is the eye
    /// inside this prim's water volume — inside the closed mesh
    /// (ray parity) and below the water level? The ray is cast
    /// from the eye along one fixed tilted direction and the
    /// triangle crossings counted (Möller–Trumbore); an odd
    /// count means inside. The tilt keeps the ray off the
    /// axis-aligned face planes and away from shared edges,
    /// where a ray through an edge would count twice and flip
    /// the parity — the spec marks the whole test best-effort,
    /// and a hollow prim's core correctly reads as outside
    /// (the ray crosses the inner wall and the outer wall).
    /// The eye at or above the level is never inside, whatever
    /// the mesh says — the water only fills up to the level.
    /// Trunk `WaterPrimRender.isEyeInsideVolume` (cycle 92,
    /// `84017d51`), verbatim.
    static func isEyeInsideVolume(
        mesh: MacWaterPrimMesh,
        eye: MacWaterVec3,
        waterLevel: Float,
        worldPosition: MacWaterVec3,
        worldRotation: MacWaterQuat,
        scale: MacWaterVec3
    ) -> Bool {
        if eye.z >= waterLevel { return false }
        let dir = MacWaterVec3(x: 1, y: 0.317, z: 0.113).normalized()
        var crossings = 0
        for face in mesh.faces {
            let idx = face.indices.isEmpty ? Array(0..<face.vertexCount) : face.indices
            var i = 0
            while i + 2 < idx.count {
                let a = worldVertex(face: face, vi: idx[i], scale: scale,
                                    worldPosition: worldPosition, worldRotation: worldRotation)
                let b = worldVertex(face: face, vi: idx[i + 1], scale: scale,
                                    worldPosition: worldPosition, worldRotation: worldRotation)
                let c = worldVertex(face: face, vi: idx[i + 2], scale: scale,
                                    worldPosition: worldPosition, worldRotation: worldRotation)
                if rayHitsTriangle(origin: eye, dir: dir, a: a, b: b, c: c) { crossings += 1 }
                i += 3
            }
        }
        return crossings % 2 == 1
    }

    /// Möller–Trumbore: does the ray from `origin` along `dir`
    /// hit the triangle `a`/`b`/`c` ahead of the origin?
    /// Trunk `WaterPrimRender.rayHitsTriangle` (cycle 92,
    /// `84017d51`), verbatim.
    private static func rayHitsTriangle(
        origin: MacWaterVec3, dir: MacWaterVec3,
        a: MacWaterVec3, b: MacWaterVec3, c: MacWaterVec3
    ) -> Bool {
        let e1 = b - a
        let e2 = c - a
        let p = dir.cross(e2)
        let det = e1.dot(p)
        if abs(det) < 1e-8 { return false }
        let invDet = 1 / det
        let t = origin - a
        let u = t.dot(p) * invDet
        if u < 0 || u > 1 { return false }
        let q = t.cross(e1)
        let v = dir.dot(q) * invDet
        if v < 0 || u + v > 1 { return false }
        return e2.dot(q) * invDet > 1e-4
    }

    /// One mesh vertex in world space (local → scaled →
    /// rotated → translated). Trunk
    /// `WaterPrimRender.worldVertex` (cycle 92, `84017d51`),
    /// verbatim — the same transform the footprint, level, and
    /// bounds math inlines elsewhere in this file.
    private static func worldVertex(
        face: MacWaterPrimMeshFace, vi: Int,
        scale: MacWaterVec3,
        worldPosition: MacWaterVec3, worldRotation: MacWaterQuat
    ) -> MacWaterVec3 {
        let local = MacWaterVec3(x: face.positions[vi * 3], y: face.positions[vi * 3 + 1],
                                 z: face.positions[vi * 3 + 2])
        return worldPosition + worldRotation.rotate(scaled(local, scale: scale))
    }
}
