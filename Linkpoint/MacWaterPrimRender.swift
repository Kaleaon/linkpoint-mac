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
// only its faces are hidden. That renderer draw is the NEXT
// chunk, not this one — nothing on screen changes from this file
// alone (O85-2).
//
// The mesh handed in is the prim's local-frame geometry
// (`PrimVolume.build` for parametric prims on the trunk). Mesh /
// sculpt prims are `.notWater` for now: the format says any shape
// works, but supplying a mesh as a `PrimMesh` needs the
// LlMesh→PrimMesh conversion, which is a follow-up — the
// surface/level math here is shape-agnostic once the mesh
// arrives. FIRST XCODE BUILD must confirm the bridge that
// supplies the mesh (base `PrimMesh` faces → `MacWaterPrimMesh`)
// and the face-0 colour (`MacWaterPrim.faceZeroRgb`).
//
// "Scaled normal" (format §4) is the face normal transformed by
// the inverse-transpose of the prim's (diagonal) scale — the
// geometrically correct normal transform for non-uniform scale —
// then normalised; a face is a surface face when that z exceeds
// 0.5 (`MacWaterPrim.isSurfaceFace`). For uniform scale this
// reduces to the raw local normal. The water level is the top
// (max world Z) of the surface faces' vertices.
//
// "Camera inside" (ray parity against the mesh) is NOT computed
// here: the trunk has no per-prim underwater path yet, and the
// format marks it best-effort. It belongs with the underwater
// renderer work (`MacWaterUnderwater`), not this decision module.
//
// No Xcode compile exists on this VM — Apple proof pending.

// MARK: - Mesh + object inputs

/// One face of a prim's local-frame mesh. Mirrors core `MeshFace`
/// (`PrimVolume.kt:12-20`): `faceIndex`, flat `positions` /
/// `normals` (3 floats per vertex), `uvs`, `indices`.
/// Only positions + normals feed the render decision.
struct MacWaterPrimMeshFace {
    var faceIndex: Int
    var positions: [Float]
    var normals: [Float]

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
            return MacWaterPrimMeshFace(faceIndex: index, positions: positions, normals: normals)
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
            return MacWaterPrimMeshFace(faceIndex: index, positions: positions, normals: normals)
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
/// kind (as `isMesh`: trunk `SculptInfo.kind == .MESH`, i.e.
/// sculpt type 5, `Objects.kt:21-26`), `hasFlexible`.
struct MacWaterPrimObject {
    var fullId: UUID? = nil
    var scale: MacWaterVec3 = MacWaterVec3(x: 0.5, y: 0.5, z: 0.5)
    var position: MacWaterVec3 = .zero
    var rotation: MacWaterQuat = .identity
    var params: MacWaterPrimParams = MacWaterPrimParams()
    var faceZeroColor: [Float]? = nil
    var isMesh: Bool = false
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
/// `WaterPrimRender.Plan`.
enum MacWaterPrimPlan {
    /// Not a water prim (unmarked, mesh/sculpt, or no surface faces).
    case notWater
    /// A displacer, not water: it cuts region water / water prims.
    case displacer(cut: MacDisplacerCut, wakeStrength: Float?)
    case water(
        objectId: UUID?,
        /// Face indices whose scaled normal z > 0.5 (local frame).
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
/// face 0 (format §2). The renderer-specific keys (R/D/P/W/O/
/// T/S/C/V/Y/U) pass through as-is; the trunk water.mat does not
/// consume them yet — they are recorded here so the renderer can
/// grow into them without a second parse.
/// Trunk `WaterPrimRender.ResolvedWaterParams`.
struct MacResolvedWaterParams: Equatable {
    var colour: MacWaterRgb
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

    /// The render plan for a marked prim. `worldPosition` /
    /// `worldRotation` are the prim's region-space transform —
    /// for a root prim they are the object's own position /
    /// rotation; for a child prim the caller must resolve the
    /// linkset chain first, because the object fields are
    /// parent-relative.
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
        // Mesh/sculpt prims: the surface math is shape-agnostic,
        // but this module only receives parametric-prim meshes
        // today. NOTE (F85-3): the trunk comment says
        // "Mesh/sculpt", but the code gates only `SculptKind.MESH`
        // (sculpt type 5); a sculpt-map prim (types 1–4) proceeds
        // to the surface math. This mirror follows the code.
        if object.isMesh { return .notWater }
        let surface = surfaceFaceIndices(mesh: mesh, scale: object.scale)
        if surface.isEmpty { return .notWater }
        let level = waterLevel(mesh: mesh, surfaceFaces: surface, scale: object.scale,
                               worldPosition: pos, worldRotation: rot)
        let finiteBox = isUntorturedBox(object.params) && isYawOnly(rot)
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
}
