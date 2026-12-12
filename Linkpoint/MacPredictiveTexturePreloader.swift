import Foundation
import simd

// MARK: - Predictive texture preloading (mirror cycle 120)
//
// Swift mirror of the trunk's
// `PredictiveTexturePreloader` (core/scene/
// PredictiveTexturePreloader.kt at Android trunk
// `6bb511b5`) plus the two-tier progressive texture
// surface it drives (the trunk's `TextureFetcher`
// `requestMip` / `peekMip` / `peekBest` half —
// core/image/TextureData.kt at the same commit).
//
// The preloader discovers objects & avatars in the
// player's immediate outer frustum (expanded peripheral
// cone + camera velocity/pan look-ahead + close-range
// 360° proximity halo) and preloads lower-resolution
// JPEG 2000 mipmaps (32–128 px) BEFORE those objects
// fully enter the active viewport.
//
// DIVERGENCES (recorded, not resolved — D-UPL-* in
// `docs/ASSET-UPLOAD-MACOS.md`):
// - D-UPL-16 the scene surface is the local
//   `MacPredictiveScene` protocol over lightweight
//   `MacSceneObject` values: the macOS shell has no
//   `SceneStore` / `SimObject` / `TextureEntry` /
//   `AvatarAppearanceState` types yet, so the preloader
//   cannot take the trunk's scene types. The live binding
//   to the real macOS scene store is O-UPL-3. The
//   geometry (frustum math, scoring, target dims) is the
//   trunk's exactly — the vectors drive it with stub
//   scenes and check the trunk's test goldens.
// - D-UPL-17 `tick()` returns an empty list when disabled
//   (trunk behaviour, carried deliberately — do NOT port
//   it as always-on) and updates only the telemetry's
//   enabled flag + decoded/upgraded counters.
// - D-UPL-18 the two-tier texture surface is a pure
//   state model (`MacProgressiveTextureStore`): it tracks
//   which ids hold a preview mip, which hold the full
//   texture, and the in-memory raw-J2K ring (max 32) that
//   lets a preview promote to full with zero duplicate
//   HTTP fetches. The actual J2K decode + fetch bind to
//   `AssetStreaming` (O-UPL-4) — the store never opens a
//   socket itself.
// - `MacAvatarTextureResolver` (BoM sentinel resolution)
//   lives in this file because the preloader and the
//   background prefetcher are its only callers. It moves
//   to the avatar-rig file when that lands (O-UPL-2);
//   the fitted-mesh / pelvis / merge rules from the same
//   trunk commit have no avatar target yet and are
//   recorded in the parity spec instead of in code.

// MARK: - Vector math (trunk Vec3 / CameraPose)

/// A 3D vector in region space, Z-up (trunk `Vec3`).
public struct MacVec3: Equatable {
    public var x: Float
    public var y: Float
    public var z: Float

    public init(_ x: Float, _ y: Float, _ z: Float) {
        self.x = x; self.y = y; self.z = z
    }

    public static let zero = MacVec3(0, 0, 0)

    public static func + (a: MacVec3, b: MacVec3) -> MacVec3 {
        MacVec3(a.x + b.x, a.y + b.y, a.z + b.z)
    }

    public static func - (a: MacVec3, b: MacVec3) -> MacVec3 {
        MacVec3(a.x - b.x, a.y - b.y, a.z - b.z)
    }

    public static func * (v: MacVec3, s: Float) -> MacVec3 {
        MacVec3(v.x * s, v.y * s, v.z * s)
    }

    public func dot(_ other: MacVec3) -> Float {
        x * other.x + y * other.y + z * other.z
    }

    public func cross(_ other: MacVec3) -> MacVec3 {
        MacVec3(
            y * other.z - z * other.y,
            z * other.x - x * other.z,
            x * other.y - y * other.x)
    }

    public var length: Float { sqrt(x * x + y * y + z * z) }

    public func normalized() -> MacVec3 {
        let l = length
        return l > 1e-6 ? MacVec3(x / l, y / l, z / l) : MacVec3(1, 0, 0)
    }

    public func distanceSquared(to other: MacVec3) -> Float {
        let d = self - other
        return d.x * d.x + d.y * d.y + d.z * d.z
    }
}

/// A camera pose in region space (trunk `CameraPose`:
/// eye, center, up = +Z by default, 60° vertical FOV by
/// default).
public struct MacCameraPose: Equatable {
    public var eye: MacVec3
    public var center: MacVec3
    public var up: MacVec3
    public var fovYDegrees: Float

    public init(eye: MacVec3, center: MacVec3, up: MacVec3 = MacVec3(0, 0, 1), fovYDegrees: Float = 60) {
        self.eye = eye
        self.center = center
        self.up = up
        self.fovYDegrees = fovYDegrees
    }

    public func withEye(_ eye: MacVec3) -> MacCameraPose {
        MacCameraPose(eye: eye, center: center, up: up, fovYDegrees: fovYDegrees)
    }

    public func withEyeCenter(_ eye: MacVec3, _ center: MacVec3) -> MacCameraPose {
        MacCameraPose(eye: eye, center: center, up: up, fovYDegrees: fovYDegrees)
    }

    public func withFov(_ fovYDegrees: Float) -> MacCameraPose {
        MacCameraPose(eye: eye, center: center, up: up, fovYDegrees: fovYDegrees)
    }
}

// MARK: - Frustum culler (trunk FrustumCuller)

/// Lightweight 6-plane perspective view frustum culler
/// in region space, Z-up (trunk `FrustumCuller`,
/// unchanged). Plane equation `nx*x + ny*y + nz*z + d
/// >= 0` means inside the frustum.
public struct MacFrustumCuller {
    private struct Plane {
        var nx: Float, ny: Float, nz: Float, d: Float
        func signedDistance(_ p: MacVec3) -> Float {
            nx * p.x + ny * p.y + nz * p.z + d
        }
        func signedDistance(_ p: simd_float3) -> Float {
            nx * p.x + ny * p.y + nz * p.z + d
        }
    }

    private var planes: [Plane]
    /// Cycle 435: flat [nx,ny,nz,d] x6 (trunk planeData).
    private var planeData: [Float]

    private init(planes: [Plane]) {
        self.planes = planes
        var data: [Float] = []
        data.reserveCapacity(24)
        for p in planes { data.append(contentsOf: [p.nx, p.ny, p.nz, p.d]) }
        self.planeData = data
    }

    public func intersectsSphere(cx: Float, cy: Float, cz: Float, radius: Float) -> Bool {
        let negR = -max(radius, 0)
        var i = 0
        while i < planeData.count {
            if planeData[i] * cx + planeData[i + 1] * cy + planeData[i + 2] * cz + planeData[i + 3] < negR { return false }
            i += 4
        }
        return true
    }

    /// True when the sphere `(center, radius)`
    /// intersects or lies inside the view frustum.
    public func intersectsSphere(_ center: MacVec3, radius: Float) -> Bool {
        let r = max(radius, 0)
        for plane in planes {
            if plane.signedDistance(center) < -r { return false }
        }
        return true
    }

    /// True when the sphere `(center, radius)`
    /// intersects or lies inside the view frustum —
    /// `simd_float3` form for the pipeline files, which
    /// never name `MacVec3` (D177-6).
    public func intersectsSphere(_ center: simd_float3, radius: Float) -> Bool {
        let r = max(radius, 0)
        for plane in planes {
            if plane.signedDistance(center) < -r { return false }
        }
        return true
    }

    /// True when the axis-aligned bounding box
    /// `[min..max]` intersects or lies inside the view
    /// frustum (positive p-vertex testing against all 6
    /// planes). The trunk's `FrustumCuller.intersectsAabb`,
    /// added by Android `c6c98df0` for the octree's node
    /// pruning (mirror cycle 185).
    public func intersectsAabb(min: MacVec3, max: MacVec3) -> Bool {
        for p in planes {
            let px: Float = p.nx >= 0 ? max.x : min.x
            let py: Float = p.ny >= 0 ? max.y : min.y
            let pz: Float = p.nz >= 0 ? max.z : min.z
            if p.nx * px + p.ny * py + p.nz * pz + p.d < 0 { return false }
        }
        return true
    }

    /// `simd_float3` form of `intersectsAabb` for the
    /// pipeline files (D177-6).
    public func intersectsAabb(min: simd_float3, max: simd_float3) -> Bool {
        for p in planes {
            let px: Float = p.nx >= 0 ? max.x : min.x
            let py: Float = p.ny >= 0 ? max.y : min.y
            let pz: Float = p.nz >= 0 ? max.z : min.z
            if p.nx * px + p.ny * py + p.nz * pz + p.d < 0 { return false }
        }
        return true
    }

    /// Construct the 6 frustum planes directly from a
    /// `MacCameraPose`, viewport aspect ratio, and
    /// near/far clip distances (meters).
    public static func fromCamera(
        pose: MacCameraPose,
        aspect: Float,
        near: Float = 0.1,
        far: Float = 256
    ) -> MacFrustumCuller {
        let fwd = (pose.center - pose.eye).normalized()
        let right = fwd.cross(pose.up).normalized()
        let up = right.cross(fwd).normalized()

        let halfV = far * tan(Float((Double(pose.fovYDegrees) * 0.5).clamped(to: 5...85)) * Float.pi / 180)
        let halfH = halfV * max(aspect, 0.2)
        let frontFar = fwd * far

        let nearCenter = pose.eye + fwd * near
        let farCenter = pose.eye + frontFar

        func planeFromPointNormal(_ point: MacVec3, _ normal: MacVec3) -> Plane {
            let n = normal.normalized()
            return Plane(nx: n.x, ny: n.y, nz: n.z, d: -(n.x * point.x + n.y * point.y + n.z * point.z))
        }

        let nearP = planeFromPointNormal(nearCenter, fwd)
        let farP = planeFromPointNormal(farCenter, MacVec3(-fwd.x, -fwd.y, -fwd.z))
        let rightP = planeFromPointNormal(pose.eye, (up.cross(frontFar + right * halfH)).normalized())
        let leftP = planeFromPointNormal(pose.eye, ((frontFar - right * halfH).cross(up)).normalized())
        let topP = planeFromPointNormal(pose.eye, ((frontFar + up * halfV).cross(right)).normalized())
        let bottomP = planeFromPointNormal(pose.eye, (right.cross(frontFar - up * halfV)).normalized())

        return MacFrustumCuller(planes: [nearP, farP, leftP, rightP, topP, bottomP])
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

// MARK: - Avatar texture slots + BoM resolver (trunk AvatarTextureSlots / AvatarAppearanceResolver)

/// Avatar texture slot indices and sentinel UUIDs
/// (trunk `AvatarTextureSlots` in
/// core/scene/AvatarAppearance.kt, unchanged). Face
/// indices and sentinels follow the official viewer's
/// `LLAvatarAppearanceDefines`.
public enum MacAvatarTextureSlots {
    // Classic layer slots (fallbacks when a simulator
    // sends unbaked textures).
    // s1126: canonical LLAvatarAppearanceDefines order —
    // shirt/pants are 1/2, bodypaint 5/6 (was swapped).
    public static let headBodypaint: Int = 0
    public static let upperShirt: Int = 1
    public static let lowerPants: Int = 2
    public static let eyesIris: Int = 3
    public static let hair: Int = 4
    public static let upperBodypaint: Int = 5
    public static let lowerBodypaint: Int = 6
    public static let skirt: Int = 18

    // Server-side baked / Bakes on Mesh slots.
    public static let headBaked: Int = 8
    public static let upperBaked: Int = 9
    public static let lowerBaked: Int = 10
    public static let eyesBaked: Int = 11
    // Cycle 489: canonical LLAvatarAppearanceDefines
    // ETextureIndex values (Android f9413493
    // AvatarTextureSlots) — skirt/hair baked sit after the
    // classic clothing slots (18 skirt), BoM left-arm/leg
    // and aux slots were appended at 40...44.
    public static let skirtBaked: Int = 19
    public static let hairBaked: Int = 20
    public static let leftArmBaked: Int = 40
    public static let leftLegBaked: Int = 41
    public static let aux1Baked: Int = 42
    public static let aux2Baked: Int = 43
    public static let aux3Baked: Int = 44

    /// The zero UUID (trunk `FaceAppearance.NULL_ID`).
    public static let nullId = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    /// Official `IMG_BLANK` (trunk
    /// `FaceAppearance.BLANK_ID`).
    public static let blankId = UUID(uuidString: "5748decc-f629-461c-9a36-a35a221fe21f")!
    /// Official `IMG_INVISIBLE` (trunk
    /// `AvatarTextureSlots.IMG_INVISIBLE`).
    public static let imgInvisible = UUID(uuidString: "38b86f85-2575-52a9-a531-23108d8da837")!
    /// Official `IMG_DEFAULT_AVATAR` (trunk
    /// `AvatarTextureSlots.IMG_DEFAULT_AVATAR`).
    public static let imgDefaultAvatar = UUID(uuidString: "c228d1cf-4b5d-4ba8-84f4-899a0796aa97")!

    /// Official Bakes on Mesh (`IMG_USE_BAKED_*`)
    /// sentinel UUIDs mapped to their avatar TE slot
    /// (trunk `BOM_UUID_TO_SLOT`, unchanged).
    public static let bomUuidToSlot: [UUID: Int] = [
        UUID(uuidString: "5a9f4a74-30f2-821c-b88d-70499d3e7a83")!: headBaked,
        UUID(uuidString: "ae2de45c-d252-50b8-5c6e-19f39ce79317")!: upperBaked,
        UUID(uuidString: "24daea5f-0539-cfcf-047f-fbc40b2786ba")!: lowerBaked,
        UUID(uuidString: "52cc6bb6-2ee5-e632-d3ad-50197b1dcb8a")!: eyesBaked,
        UUID(uuidString: "43529ce8-7faa-ad92-165a-bc4078371687")!: skirtBaked,
        UUID(uuidString: "09aac1fb-6bce-0bee-7d44-caac6dbb6c63")!: hairBaked,
        UUID(uuidString: "ff62763f-d60a-9855-890b-0c96f8f8cd98")!: leftArmBaked,
        UUID(uuidString: "8e915e25-31d1-cc95-ae08-d58a47489fd0")!: leftLegBaked,
        UUID(uuidString: "9742065b-19b5-297c-858a-29711d539043")!: aux1Baked,
        UUID(uuidString: "03642e83-2bd1-4eb9-34b4-4c47ed586d2d")!: aux2Baked,
        UUID(uuidString: "edd51b77-fc10-ce7a-4b3d-011dfc349e4f")!: aux3Baked,
    ]

    /// Classic fallback slot order when a baked slot has
    /// not landed yet on legacy sims (trunk
    /// `FALLBACK_SLOTS`, unchanged).
    public static let fallbackSlots: [Int: [Int]] = [
        headBaked: [headBodypaint],
        upperBaked: [upperShirt, upperBodypaint],
        lowerBaked: [lowerPants, lowerBodypaint],
        eyesBaked: [eyesIris],
        hairBaked: [hair],
        skirtBaked: [skirt],
    ]

    /// True for the unset placeholders (`NULL_ID` /
    /// `IMG_DEFAULT_AVATAR`) that must never wipe a known
    /// baked texture (trunk `isUnsetTexture`, unchanged).
    public static func isUnsetTexture(_ id: UUID) -> Bool {
        id == nullId || id == imgDefaultAvatar
    }
}

/// One resolved avatar texture (trunk
/// `AvatarAppearanceResolver.ResolvedAvatarTexture`).
public struct MacResolvedAvatarTexture: Equatable {
    public var textureId: UUID?
    public var isBom: Bool
    public var isInvisible: Bool
    public var bomSlot: Int?

    public init(textureId: UUID?, isBom: Bool, isInvisible: Bool, bomSlot: Int? = nil) {
        self.textureId = textureId
        self.isBom = isBom
        self.isInvisible = isInvisible
        self.bomSlot = bomSlot
    }
}

/// Bakes on Mesh texture resolution (trunk
/// `AvatarAppearanceResolver.bakedTextureFor` /
/// `resolveTexture`, unchanged). The resolver reads the
/// appearance snapshot (the `AvatarAppearance` Low 158
/// textures) first, then the avatar object's own texture
/// entry, then the classic fallback slots.
public enum MacAvatarTextureResolver {
    /// The baked texture for one slot: primary baked slot
    /// from the appearance, then the avatar object's
    /// texture entry, then the classic fallback slots.
    public static func bakedTextureFor(
        _ slot: Int,
        appearance: MacAvatarAppearanceSnapshot?,
        objectTextures: MacSceneTextureEntry?
    ) -> UUID? {
        func lookup(_ textures: [Int: UUID]?, _ faceIndex: Int) -> UUID? {
            guard let id = textures?[faceIndex] else { return nil }
            return MacAvatarTextureSlots.isUnsetTexture(id) ? nil : id
        }
        if let found = lookup(appearance?.bakedTextures, slot) { return found }
        if let found = lookup(objectTextures?.faceTextures, slot) { return found }
        for fallback in MacAvatarTextureSlots.fallbackSlots[slot] ?? [] {
            if let found = lookup(appearance?.classicTextures, fallback) { return found }
            if let found = lookup(objectTextures?.faceTextures, fallback) { return found }
        }
        return nil
    }

    /// Resolve any texture UUID on an avatar or body
    /// attachment, substituting Bakes on Mesh sentinels
    /// (`IMG_USE_BAKED_*`) with the owning avatar's real
    /// baked texture UUID and flagging `IMG_INVISIBLE`.
    public static func resolveTexture(
        _ id: UUID?,
        appearance: MacAvatarAppearanceSnapshot?,
        objectTextures: MacSceneTextureEntry?
    ) -> MacResolvedAvatarTexture {
        guard let id,
              id != MacAvatarTextureSlots.nullId,
              id != MacAvatarTextureSlots.blankId else {
            return MacResolvedAvatarTexture(textureId: nil, isBom: false, isInvisible: false)
        }
        if id == MacAvatarTextureSlots.imgInvisible {
            return MacResolvedAvatarTexture(textureId: nil, isBom: false, isInvisible: true)
        }
        guard let slot = MacAvatarTextureSlots.bomUuidToSlot[id] else {
            return MacResolvedAvatarTexture(textureId: id, isBom: false, isInvisible: false)
        }
        let baked = bakedTextureFor(slot, appearance: appearance, objectTextures: objectTextures)
        if baked == MacAvatarTextureSlots.imgInvisible {
            return MacResolvedAvatarTexture(textureId: nil, isBom: true, isInvisible: true, bomSlot: slot)
        }
        let usable = baked.flatMap { $0 == MacAvatarTextureSlots.blankId || MacAvatarTextureSlots.isUnsetTexture($0) ? nil : $0 }
        return MacResolvedAvatarTexture(textureId: usable, isBom: true, isInvisible: false, bomSlot: slot)
    }
}

// MARK: - Scene surface (D-UPL-16 — minimal protocol; live binding is O-UPL-3)

/// One object's texture entry (the trunk's `TextureEntry`
/// reduced to what the preloader reads: the default face
/// plus the explicit per-face map).
public struct MacSceneTextureEntry: Equatable {
    public var defaultTextureId: UUID
    public var faceTextures: [Int: UUID]

    public init(defaultTextureId: UUID, faceTextures: [Int: UUID] = [:]) {
        self.defaultTextureId = defaultTextureId
        self.faceTextures = faceTextures
    }

    public var defaultHasTexture: Bool {
        defaultTextureId != MacAvatarTextureSlots.nullId
            && defaultTextureId != MacAvatarTextureSlots.blankId
    }

    public func faceHasTexture(_ faceIndex: Int) -> Bool {
        guard let id = faceTextures[faceIndex] else { return false }
        return id != MacAvatarTextureSlots.nullId && id != MacAvatarTextureSlots.blankId
    }
}

/// One avatar's appearance snapshot (the trunk's
/// `AvatarAppearanceState` reduced to what the
/// preloader/prefetcher read: active `.anim` tracks and
/// the baked + classic texture maps).
public struct MacAvatarAppearanceSnapshot: Equatable {
    public var animations: [UUID]
    public var bakedTextures: [Int: UUID]
    public var classicTextures: [Int: UUID]

    public init(animations: [UUID] = [], bakedTextures: [Int: UUID] = [:], classicTextures: [Int: UUID] = [:]) {
        self.animations = animations
        self.bakedTextures = bakedTextures
        self.classicTextures = classicTextures
    }
}

/// One light a prim carries (the trunk's
/// `SimObject.light`: `LightParams` reduced to what the
/// scene index and the light budgeter read — radius and
/// intensity). Added mirror cycle 185 for the pipeline's
/// light bucket; nil when the object carries no light.
public struct MacSceneLight: Equatable {
    public var radius: Float
    public var intensity: Float

    public init(radius: Float, intensity: Float) {
        self.radius = radius
        self.intensity = intensity
    }
}

/// One scene object (the trunk's `SimObject` reduced to
/// what the preloader/prefetcher read).
public struct MacSceneObject: Equatable {
    public var localId: Int64
    public var fullId: UUID
    public var isAvatar: Bool
    public var parentId: Int64?
    /// The attachment point id of the root object this
    /// object is attached to (nil when not attached).
    public var attachmentPointId: Int?
    /// True when the attachment root is a HUD point (the
    /// trunk's `AttachmentPoint.isHud` — resolved by
    /// whoever builds the snapshot; HUD attachments are
    /// skipped by both engines).
    public var attachmentPointIsHud: Bool
    public var position: MacVec3
    /// Local rotation (trunk `SimObject.rotation`).
    /// `simd_quatf` — not the shell's `MacQuat`, which is
    /// defined twice (CameraPresets.swift:101,
    /// Poser.swift:54 — the pre-existing break, D177-6).
    /// Identity by default; the scene index composes it
    /// up the parent chain (added mirror cycle 185).
    public var rotation: simd_quatf
    public var scale: MacVec3
    public var textureEntry: MacSceneTextureEntry?
    public var materialIds: [UUID]
    public var sculptAssetId: UUID?
    /// True when the sculpt is a mesh sculpt (the trunk's
    /// `SculptKind.MESH`); false for sculpt-map sculpts.
    public var sculptIsMesh: Bool
    public var appearance: MacAvatarAppearanceSnapshot?
    /// The light this object carries, if any (added
    /// mirror cycle 185 for the pipeline's light bucket).
    public var light: MacSceneLight?
    /// True when the object is a particle emitter (trunk
    /// `SimObject.particles != null`; added mirror cycle
    /// 185 for the pipeline's particle bucket).
    public var hasParticles: Bool
    /// True when the object is Animesh (trunk
    /// `SimObject.isAnimesh`; added mirror cycle 185 for
    /// the pipeline's Animesh bucket — the bucket holds
    /// mesh-sculpt Animesh only).
    public var isAnimesh: Bool
    /// ObjectMedia version string (trunk `SimObject.mediaVersion`;
    /// added mirror cycle 443 for dirty-media scans).
    public var mediaVersion: String?
    /// Floating text (trunk `SimObject.text`; water-prim marker
    /// source, added mirror cycle 443 for dirty-water scans).
    public var text: String?

    public init(
        localId: Int64,
        fullId: UUID,
        isAvatar: Bool,
        parentId: Int64? = nil,
        attachmentPointId: Int? = nil,
        attachmentPointIsHud: Bool = false,
        position: MacVec3,
        rotation: simd_quatf = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1),
        scale: MacVec3 = MacVec3(1, 1, 1),
        textureEntry: MacSceneTextureEntry? = nil,
        materialIds: [UUID] = [],
        sculptAssetId: UUID? = nil,
        sculptIsMesh: Bool = false,
        appearance: MacAvatarAppearanceSnapshot? = nil,
        light: MacSceneLight? = nil,
        hasParticles: Bool = false,
        isAnimesh: Bool = false,
        mediaVersion: String? = nil,
        text: String? = nil
    ) {
        self.localId = localId
        self.fullId = fullId
        self.isAvatar = isAvatar
        self.parentId = parentId
        self.attachmentPointId = attachmentPointId
        self.attachmentPointIsHud = attachmentPointIsHud
        self.position = position
        self.rotation = rotation
        self.scale = scale
        self.textureEntry = textureEntry
        self.materialIds = materialIds
        self.sculptAssetId = sculptAssetId
        self.sculptIsMesh = sculptIsMesh
        self.appearance = appearance
        self.light = light
        self.hasParticles = hasParticles
        self.isAnimesh = isAnimesh
        self.mediaVersion = mediaVersion
        self.text = text
    }
}

/// The minimal scene surface both predictive engines
/// read (D-UPL-16). `worldTransform` returns the object's
/// world position (the trunk returns a position/rotation
/// pair; neither engine reads the rotation).
public protocol MacPredictiveScene: AnyObject {
    func snapshot() -> [MacSceneObject]
    /// The attachment root of an attached object (nil
    /// when the object is not attached).
    func attachmentRoot(for object: MacSceneObject) -> MacSceneObject?
    func object(localId: Int64) -> MacSceneObject?
    func worldTransform(for object: MacSceneObject) -> MacVec3?
    func avatarAppearance(for avatarId: UUID) -> MacAvatarAppearanceSnapshot?
    /// Monotonic scene version (the prefetcher polls it).
    var version: Int64 { get }
    /// Structural version (cycle 443, Android PR66): bumps only
    /// on topology/appearance/media/override/texture-bearing
    /// updates, not texture-free motion. Default = `version`
    /// so existing conformances compile unchanged.
    var structuralVersion: Int64 { get }
}

/// Iterate live scene objects without allocating a
/// snapshot list copy (trunk `SceneStore.forEachObject`,
/// cycle 136, Android `a3349b9a` — the allocation the
/// trunk removed from the `checkObjectMedia` /
/// `checkWaterPrimMarkers` hot paths, and the same class
/// of allocation behind Joe's OOM bug report in that
/// commit: `ViewerSession.pruneMediaImpls` built a
/// `HashSet` over the scene snapshot on a 201 MB heap).
/// The default implementation iterates the snapshot, so
/// existing conformances compile unchanged — a scene
/// that can walk its live objects without a copy
/// overrides this and the copy disappears.
extension MacPredictiveScene {
    var structuralVersion: Int64 { version }
    func forEachObject(_ action: (MacSceneObject) -> Void) {
        for object in snapshot() { action(object) }
    }
    // Cycle 435 (Android PR77): indexed candidate surface.
    // Nil = no index; planner falls back to snapshot scan.
    func predictiveAvatars() -> [MacSceneObject]? { nil }
    func predictiveBodyAttachments(avatarLocalId: Int64) -> [MacSceneObject]? { nil }
    func predictiveWorldObjects(eye: MacVec3, maxDistanceMeters: Float, culler: MacFrustumCuller?) -> [MacSceneObject]? { nil }
}

// MARK: - Requests + telemetry

/// One predictive low-resolution mipmap preload decision
/// (trunk `PredictiveTextureRequest`, unchanged).
public struct MacPredictiveTextureRequest: Equatable {
    public var textureId: UUID
    public var targetMaxDimension: Int
    public var priorityScore: Float
    public var isAvatarAsset: Bool
    public var inOuterFrustumZone: Bool

    public init(textureId: UUID, targetMaxDimension: Int, priorityScore: Float, isAvatarAsset: Bool, inOuterFrustumZone: Bool) {
        self.textureId = textureId
        self.targetMaxDimension = targetMaxDimension
        self.priorityScore = priorityScore
        self.isAvatarAsset = isAvatarAsset
        self.inOuterFrustumZone = inOuterFrustumZone
    }
}

/// Live diagnostics emitted by the preloader for
/// Settings UI and world HUD (trunk
/// `PredictivePreloadTelemetry`, unchanged).
public struct MacPredictivePreloadTelemetry: Equatable {
    public var enabled: Bool = true
    public var outerZoneObjects: Int = 0
    public var queuedThisPass: Int = 0
    public var totalMipsQueued: Int64 = 0
    public var totalMipsDecoded: Int64 = 0
    public var totalMipsUpgraded: Int64 = 0
    public var lastPassTimestampMs: Int64 = 0
}

/// The PBR channel texture map a `peekMaterial` call
/// returns (the trunk's `GltfMaterial.textures`, reduced
/// to the slot -> UUID map the engines read).
public struct MacGltfMaterialLite: Equatable {
    public var textures: [MacGltfTextureSlot: UUID]

    public init(textures: [MacGltfTextureSlot: UUID] = [:]) {
        self.textures = textures
    }
}

// MARK: - The preloader

/// Predictive texture preloading engine (trunk
/// `PredictiveTexturePreloader`, unchanged — see
/// D-UPL-17: `tick()` returns an empty list when
/// disabled, and is throttled to 240 ms, halved on a
/// significant move).
public final class MacPredictiveTexturePreloader {
    public static let defaultMinIntervalMs: Int64 = 240
    public static let defaultMaxRequestsPerPass: Int = 12
    public static let batterySaverMaxRequestsPerPass: Int = 5
    public static let outerFovMarginDegrees: Float = 32
    public static let outerRangeMultiplier: Float = 1.18
    public static let outerRangeExtraMeters: Float = 36
    public static let nearHaloRadiusMeters: Float = 18
    public static let batterySaverNearHaloMeters: Float = 10
    public static let peripheralPullbackMeters: Float = 2.5
    public static let lookaheadSeconds: Float = 0.65
    public static let maxPredictedSpeedMps: Float = 24
    public static let avatarBoundsRadius: Float = 2.2

    /// The 6 baked slots the preloader warms per avatar
    /// (trunk `BAKED_SLOTS` — the preloader's six, not
    /// the prefetcher's eleven).
    public static let bakedSlots: [Int] = [
        MacAvatarTextureSlots.headBaked,
        MacAvatarTextureSlots.upperBaked,
        MacAvatarTextureSlots.lowerBaked,
        MacAvatarTextureSlots.eyesBaked,
        MacAvatarTextureSlots.hairBaked,
        MacAvatarTextureSlots.skirtBaked,
    ]

    // Cycle 435 (PR77): tick now runs off the UI/main
    // thread; all mutable state is stateLock-guarded.
    private let stateLock = NSLock()
    private var telemetryValue = MacPredictivePreloadTelemetry()
    public var telemetry: MacPredictivePreloadTelemetry {
        stateLock.lock(); defer { stateLock.unlock() }
        return telemetryValue
    }
    private var enabledValue: Bool = true
    public var enabled: Bool {
        get { stateLock.lock(); defer { stateLock.unlock() }; return enabledValue }
        set { stateLock.lock(); enabledValue = newValue; telemetryValue.enabled = newValue; stateLock.unlock() }
    }

    private let minIntervalMs: Int64
    private var lastPassMs: Int64 = 0
    private var prevEye: MacVec3?
    private var prevForward: MacVec3?
    private var prevPoseMs: Int64 = 0
    private var totalMipsQueued: Int64 = 0

    public init(minIntervalMs: Int64 = defaultMinIntervalMs) {
        self.minIntervalMs = minIntervalMs
    }

    /// Run a throttled predictive preload pass from the 3D
    /// render/sync loop. Returns the list of newly queued
    /// predictive mipmap requests (empty when throttled or
    /// disabled).
    @discardableResult
    public func tick(
        pose: MacCameraPose,
        aspect: Float,
        viewportFovDegrees: Float,
        drawDistanceMeters: Float,
        scene: any MacPredictiveScene,
        selfId: UUID?,
        nowMs: Int64,
        peekMaterial: (UUID) -> MacGltfMaterialLite? = { _ in nil },
        isTextureAlreadyReadyOrQueued: (UUID) -> Bool = { _ in false },
        requestMip: (UUID, Int) -> Bool,
        decodedMipsCount: () -> Int64 = { 0 },
        upgradedMipsCount: () -> Int64 = { 0 },
        batterySaver: Bool = false,
        maxRequestsPerPass: Int? = nil
    ) -> [MacPredictiveTextureRequest] {
        if !enabled {
            let decoded = decodedMipsCount()
            let upgraded = upgradedMipsCount()
            stateLock.lock()
            telemetryValue.enabled = false
            telemetryValue.queuedThisPass = 0
            telemetryValue.totalMipsDecoded = decoded
            telemetryValue.totalMipsUpgraded = upgraded
            stateLock.unlock()
            return []
        }
        stateLock.lock()
        let motion = updateCameraMotionLocked(pose: pose, nowMs: nowMs)
        let significantMove = motion.speedMetersPerSec >= 1.5 || motion.angularTurnDot < 0.992
        let effectiveInterval = significantMove ? minIntervalMs / 2 : minIntervalMs
        if lastPassMs != 0 && nowMs - lastPassMs < effectiveInterval {
            stateLock.unlock()
            return []
        }
        lastPassMs = nowMs
        stateLock.unlock()

        let maxRequests = maxRequestsPerPass
            ?? (batterySaver ? Self.batterySaverMaxRequestsPerPass : Self.defaultMaxRequestsPerPass)
        let (outerCount, plan) = planPreloads(
            pose: pose,
            aspect: aspect,
            viewportFovDegrees: viewportFovDegrees,
            drawDistanceMeters: drawDistanceMeters,
            scene: scene,
            selfId: selfId,
            motion: motion,
            peekMaterial: peekMaterial,
            isTextureAlreadyReadyOrQueued: isTextureAlreadyReadyOrQueued,
            batterySaver: batterySaver,
            maxRequests: maxRequests)

        var queued: [MacPredictiveTextureRequest] = []
        for req in plan {
            if requestMip(req.textureId, req.targetMaxDimension) {
                queued.append(req)
            }
        }
        let decoded = decodedMipsCount()
        let upgraded = upgradedMipsCount()
        stateLock.lock()
        totalMipsQueued += Int64(queued.count)
        telemetryValue = MacPredictivePreloadTelemetry(
            enabled: true,
            outerZoneObjects: outerCount,
            queuedThisPass: queued.count,
            totalMipsQueued: totalMipsQueued,
            totalMipsDecoded: decoded,
            totalMipsUpgraded: upgraded,
            lastPassTimestampMs: nowMs)
        stateLock.unlock()
        return queued
    }

    /// Reset motion history (e.g., on region change or
    /// teleport).
    public func resetMotion() {
        stateLock.lock(); defer { stateLock.unlock() }
        prevEye = nil
        prevForward = nil
        prevPoseMs = 0
        lastPassMs = 0
    }

    struct CameraMotion {
        var forward: MacVec3
        var velocity: MacVec3
        var turnDirection: MacVec3
        var speedMetersPerSec: Float
        var angularTurnDot: Float
    }

    private func updateCameraMotionLocked(pose: MacCameraPose, nowMs: Int64) -> CameraMotion {
        let fwd = (pose.center - pose.eye).normalized()
        let prevEyeValue = prevEye
        let prevForwardValue = prevForward
        let dtSec: Float = prevPoseMs > 0
            ? min(max(Float(nowMs - prevPoseMs) / 1000, 0.016), 2.0) : 0

        var vel = MacVec3.zero
        var speed: Float = 0
        var turnDir = MacVec3.zero
        var turnDot: Float = 1

        if let pe = prevEyeValue, let pf = prevForwardValue, dtSec > 0 {
            let dx = pose.eye.x - pe.x
            let dy = pose.eye.y - pe.y
            let dz = pose.eye.z - pe.z
            let distMoved = sqrt(dx * dx + dy * dy + dz * dz)
            // Ignore sudden teleports (> 30m jump in a
            // single interval).
            if distMoved <= 30 {
                let rawSpeed = min(distMoved / dtSec, Self.maxPredictedSpeedMps)
                if distMoved > 1e-4 {
                    let inv = rawSpeed / distMoved
                    vel = MacVec3(dx * inv, dy * inv, dz * inv)
                    speed = rawSpeed
                }
            }
            turnDot = min(max(fwd.x * pf.x + fwd.y * pf.y + fwd.z * pf.z, -1), 1)
            let tx = fwd.x - pf.x
            let ty = fwd.y - pf.y
            let tz = fwd.z - pf.z
            let tLen = sqrt(tx * tx + ty * ty + tz * tz)
            if tLen > 0.005 {
                turnDir = MacVec3(tx / tLen, ty / tLen, tz / tLen)
            }
        }

        prevEye = pose.eye
        prevForward = fwd
        prevPoseMs = nowMs
        return CameraMotion(forward: fwd, velocity: vel, turnDirection: turnDir, speedMetersPerSec: speed, angularTurnDot: turnDot)
    }

    /// Pure, deterministic planner evaluating every scene
    /// object against the viewport frustum, expanded
    /// peripheral predictive frustum, motion/turn
    /// look-ahead frustum, and near halo. Returns
    /// `(outerZoneObjectCount, prioritizedTextureRequests)`.
    public func planPreloads(
        pose: MacCameraPose,
        aspect: Float,
        viewportFovDegrees: Float,
        drawDistanceMeters: Float,
        scene: any MacPredictiveScene,
        selfId: UUID?,
        motion: CameraMotion? = nil,
        peekMaterial: (UUID) -> MacGltfMaterialLite? = { _ in nil },
        isTextureAlreadyReadyOrQueued: (UUID) -> Bool = { _ in false },
        batterySaver: Bool = false,
        maxRequests: Int = defaultMaxRequestsPerPass
    ) -> (Int, [MacPredictiveTextureRequest]) {
        guard maxRequests > 0 else { return (0, []) }
        let indexedAvatars = scene.predictiveAvatars()

        let motionValue = motion ?? CameraMotion(
            forward: (pose.center - pose.eye).normalized(),
            velocity: MacVec3.zero,
            turnDirection: MacVec3.zero,
            speedMetersPerSec: 0,
            angularTurnDot: 1)

        let safeAspect = max(aspect, 0.2)
        let clampedDraw = max(drawDistanceMeters, 16)
        let outerFar: Float = batterySaver
            ? min(clampedDraw * 1.08, clampedDraw + 16)
            : min(clampedDraw * Self.outerRangeMultiplier, clampedDraw + Self.outerRangeExtraMeters)
        let outerFarSq = outerFar * outerFar
        let nearHaloRadius: Float = batterySaver ? Self.batterySaverNearHaloMeters : Self.nearHaloRadiusMeters
        let nearHaloSq = nearHaloRadius * nearHaloRadius

        let viewportFrustum = MacFrustumCuller.fromCamera(
            pose: pose.withFov(min(max(viewportFovDegrees, 20), 120)),
            aspect: safeAspect,
            near: 0.1,
            far: clampedDraw)

        // Expanded peripheral frustum: widens FOV margin
        // and pulls origin slightly back so objects sitting
        // just beyond the screen edges are captured early.
        let outerFovMargin: Float = batterySaver ? 18 : Self.outerFovMarginDegrees
        let pulledBackEye = MacVec3(
            pose.eye.x - motionValue.forward.x * Self.peripheralPullbackMeters,
            pose.eye.y - motionValue.forward.y * Self.peripheralPullbackMeters,
            pose.eye.z - motionValue.forward.z * Self.peripheralPullbackMeters)
        let outerFrustum = MacFrustumCuller.fromCamera(
            pose: pose.withEyeCenter(pulledBackEye, pulledBackEye + motionValue.forward)
                .withFov(min(viewportFovDegrees + outerFovMargin, 142)),
            aspect: safeAspect,
            near: 0.1,
            far: outerFar + Self.peripheralPullbackMeters)

        // Motion / angular pan look-ahead frustum
        // projecting where the camera is heading in ~0.65s.
        let hasMotion = motionValue.speedMetersPerSec >= 0.4 || motionValue.angularTurnDot < 0.997
        let lookAheadFrustum: MacFrustumCuller?
        if hasMotion {
            let leadEye = MacVec3(
                pose.eye.x + motionValue.velocity.x * Self.lookaheadSeconds,
                pose.eye.y + motionValue.velocity.y * Self.lookaheadSeconds,
                pose.eye.z + motionValue.velocity.z * Self.lookaheadSeconds)
            let leadFwd = MacVec3(
                motionValue.forward.x + motionValue.turnDirection.x * 0.45,
                motionValue.forward.y + motionValue.turnDirection.y * 0.45,
                motionValue.forward.z + motionValue.turnDirection.z * 0.45).normalized()
            lookAheadFrustum = MacFrustumCuller.fromCamera(
                pose: pose.withEyeCenter(leadEye, leadEye + leadFwd)
                    .withFov(min(viewportFovDegrees + 18, 135)),
                aspect: safeAspect,
                near: 0.1,
                far: outerFar)
        } else {
            lookAheadFrustum = nil
        }

        var bestByTexture: [UUID: MacPredictiveTextureRequest] = [:]
        bestByTexture.reserveCapacity(maxRequests * 4)
        var outerZoneObjects = 0
        // Cycle 435 top-K cutoff: once maxRequests distinct
        // textures are held, distant MIN-dim candidates
        // scoring worse than the current K-th best are
        // dropped without HashMap/sort work (trunk PR77).
        var topScores: [Float] = []
        var cutoffScore: Float = .infinity
        func noteScore(_ score: Float) {
            if topScores.count < maxRequests {
                topScores.append(score)
            } else if let worst = topScores.max(), score < worst, let idx = topScores.firstIndex(of: worst) {
                topScores[idx] = score
            }
            if topScores.count >= maxRequests { cutoffScore = topScores.max() ?? .infinity }
        }

        func considerTexture(
            _ texId: UUID?,
            targetDim: Int,
            score: Float,
            isAvatar: Bool,
            inOuterZone: Bool
        ) {
            guard let texId,
                  texId != MacAvatarTextureSlots.nullId,
                  texId != MacAvatarTextureSlots.blankId,
                  texId != MacAvatarTextureSlots.imgInvisible,
                  texId != MacAvatarTextureSlots.imgDefaultAvatar else { return }
            guard !isTextureAlreadyReadyOrQueued(texId) else { return }
            if bestByTexture[texId] == nil, topScores.count >= maxRequests,
               score > cutoffScore, targetDim == MacProgressiveTextureStore.minPreloadMipDim { return }
            if let existing = bestByTexture[texId] {
                bestByTexture[texId] = MacPredictiveTextureRequest(
                    textureId: texId,
                    targetMaxDimension: max(existing.targetMaxDimension, targetDim),
                    priorityScore: min(existing.priorityScore, score),
                    isAvatarAsset: existing.isAvatarAsset || isAvatar,
                    inOuterFrustumZone: existing.inOuterFrustumZone || inOuterZone)
                noteScore(min(existing.priorityScore, score))
            } else {
                bestByTexture[texId] = MacPredictiveTextureRequest(
                    textureId: texId,
                    targetMaxDimension: targetDim,
                    priorityScore: score,
                    isAvatarAsset: isAvatar,
                    inOuterFrustumZone: inOuterZone)
                noteScore(score)
            }
        }

        // Pre-index body attachments by owner avatar
        // localId so each avatar's position is inspected
        // once.
        var bodyAttachmentsByOwner: [Int64: [MacSceneObject]] = [:]
        var avatars: [MacSceneObject] = []
        var worldObjects: [MacSceneObject] = []
        if let indexedAvatars,
           let near = scene.predictiveWorldObjects(eye: pose.eye, maxDistanceMeters: nearHaloRadius, culler: nil),
           let outer = scene.predictiveWorldObjects(eye: pose.eye, maxDistanceMeters: outerFar, culler: outerFrustum) {
            // Spatially indexed path (PR77): avatars bucket +
            // octree near-halo/outer/look-ahead union, deduped.
            avatars = indexedAvatars
            var seen = Set<Int64>()
            seen.reserveCapacity(near.count + outer.count)
            for o in near where seen.insert(o.localId).inserted { worldObjects.append(o) }
            for o in outer where seen.insert(o.localId).inserted { worldObjects.append(o) }
            if let lookAheadFrustum,
               let ahead = scene.predictiveWorldObjects(eye: pose.eye, maxDistanceMeters: outerFar, culler: lookAheadFrustum) {
                for o in ahead where seen.insert(o.localId).inserted { worldObjects.append(o) }
            }
            for avatar in avatars {
                if let atts = scene.predictiveBodyAttachments(avatarLocalId: avatar.localId) {
                    bodyAttachmentsByOwner[avatar.localId] = atts
                }
            }
        } else {
            for object in scene.snapshot() {
                if object.isAvatar {
                    avatars.append(object)
                } else if let root = scene.attachmentRoot(for: object) {
                    if root.attachmentPointIsHud { continue }
                    guard let owner = root.parentId.flatMap({ scene.object(localId: $0) }),
                          owner.isAvatar else { continue }
                    bodyAttachmentsByOwner[owner.localId, default: []].append(object)
                } else {
                    worldObjects.append(object)
                }
            }
        }
        if avatars.isEmpty && worldObjects.isEmpty { return (0, []) }

        func approachBonus(dirX: Float, dirY: Float, dirZ: Float, invDist: Float) -> Float {
            let nx = dirX * invDist, ny = dirY * invDist, nz = dirZ * invDist
            var bonus: Float = 0
            if motionValue.speedMetersPerSec >= 0.4 {
                let velNorm = motionValue.velocity.normalized()
                let dot = max(nx * velNorm.x + ny * velNorm.y + nz * velNorm.z, 0)
                bonus += dot * 18
            }
            if motionValue.angularTurnDot < 0.997 {
                let dot = max(nx * motionValue.turnDirection.x + ny * motionValue.turnDirection.y + nz * motionValue.turnDirection.z, 0)
                bonus += dot * 22
            }
            return bonus
        }

        func collectObjectTextures(
            _ obj: MacSceneObject,
            ownerAppearance: MacAvatarAppearanceSnapshot?,
            ownerTextures: MacSceneTextureEntry?,
            peekMaterial: (UUID) -> MacGltfMaterialLite?,
            emit: (UUID) -> Void
        ) {
            if let te = obj.textureEntry {
                if te.defaultHasTexture {
                    resolveAndEmit(te.defaultTextureId, ownerAppearance: ownerAppearance, ownerTextures: ownerTextures, emit: emit)
                }
                for faceIdx in te.faceTextures.keys.sorted() {
                    if let faceId = te.faceTextures[faceIdx],
                       faceId != MacAvatarTextureSlots.nullId,
                       faceId != MacAvatarTextureSlots.blankId {
                        resolveAndEmit(faceId, ownerAppearance: ownerAppearance, ownerTextures: ownerTextures, emit: emit)
                    }
                }
            }
            for matId in obj.materialIds {
                guard matId != MacAvatarTextureSlots.nullId else { continue }
                guard let mat = peekMaterial(matId) else { continue }
                // Prioritize baseColor first, then secondary
                // PBR channels.
                if let base = mat.textures[.baseColor] {
                    resolveAndEmit(base, ownerAppearance: ownerAppearance, ownerTextures: ownerTextures, emit: emit)
                }
                for (slot, texId) in mat.textures where slot != .baseColor {
                    resolveAndEmit(texId, ownerAppearance: ownerAppearance, ownerTextures: ownerTextures, emit: emit)
                }
            }
        }

        func resolveAndEmit(
            _ rawId: UUID,
            ownerAppearance: MacAvatarAppearanceSnapshot?,
            ownerTextures: MacSceneTextureEntry?,
            emit: (UUID) -> Void
        ) {
            if ownerAppearance != nil || ownerTextures != nil {
                let resolved = MacAvatarTextureResolver.resolveTexture(
                    rawId, appearance: ownerAppearance, objectTextures: ownerTextures)
                if !resolved.isInvisible, let textureId = resolved.textureId {
                    emit(textureId)
                }
            } else {
                emit(rawId)
            }
        }

        // 1. Avatars + their body attachments (highest
        // visual impact when entering viewport).
        for avatar in avatars {
            guard let pos = scene.worldTransform(for: avatar) else { continue }
            let dx = pos.x - pose.eye.x
            let dy = pos.y - pose.eye.y
            let dz = pos.z - pose.eye.z
            let d2 = dx * dx + dy * dy + dz * dz
            guard d2 <= outerFarSq else { continue }

            let isSelf = selfId != nil && avatar.fullId == selfId
            let inViewport = isSelf || viewportFrustum.intersectsSphere(pos, radius: Self.avatarBoundsRadius)
            let inPredictive = inViewport
                || d2 <= nearHaloSq
                || outerFrustum.intersectsSphere(pos, radius: Self.avatarBoundsRadius)
                || (lookAheadFrustum?.intersectsSphere(pos, radius: Self.avatarBoundsRadius) == true)
            guard inPredictive else { continue }

            let inOuterOnly = !inViewport
            if inOuterOnly { outerZoneObjects += 1 }

            let dist = sqrt(d2)
            let invDist: Float = dist > 1e-4 ? 1 / dist : 0
            let targetDim = Self.selectTargetMipDimension(
                distanceMeters: dist,
                radiusMeters: Self.avatarBoundsRadius,
                isAvatar: true,
                batterySaver: batterySaver)
            let baseScore: Float
            if isSelf {
                baseScore = 0
            } else if inOuterOnly {
                baseScore = 10 + dist * 0.6 - approachBonus(dirX: dx, dirY: dy, dirZ: dz, invDist: invDist)
            } else {
                baseScore = 40 + dist * 0.8
            }

            let appearance = scene.avatarAppearance(for: avatar.fullId)
            for slot in Self.bakedSlots {
                let baked = MacAvatarTextureResolver.bakedTextureFor(
                    slot, appearance: appearance, objectTextures: avatar.textureEntry)
                considerTexture(baked, targetDim: targetDim, score: baseScore, isAvatar: true, inOuterZone: inOuterOnly)
            }

            for attachment in bodyAttachmentsByOwner[avatar.localId] ?? [] {
                collectObjectTextures(
                    attachment,
                    ownerAppearance: appearance,
                    ownerTextures: avatar.textureEntry,
                    peekMaterial: peekMaterial
                ) { texId in
                    considerTexture(texId, targetDim: targetDim, score: baseScore + 2, isAvatar: true, inOuterZone: inOuterOnly)
                }
            }
        }

        // 2. World prims & meshes in the immediate
        // predictive frustum / near halo.
        for obj in worldObjects {
            guard obj.textureEntry != nil || !obj.materialIds.isEmpty else { continue }
            guard let pos = scene.worldTransform(for: obj) else { continue }
            let dx = pos.x - pose.eye.x
            let dy = pos.y - pose.eye.y
            let dz = pos.z - pose.eye.z
            let d2 = dx * dx + dy * dy + dz * dz
            guard d2 <= outerFarSq else { continue }

            let radius = Self.boundingRadius(obj)
            let inViewport = viewportFrustum.intersectsSphere(pos, radius: radius)
            // Viewport objects already get full-res
            // priority in syncObjects; the preload budget
            // focuses on imminent arrivals.
            let inPredictive: Bool
            if inViewport {
                inPredictive = false
            } else {
                inPredictive = d2 <= nearHaloSq
                    || outerFrustum.intersectsSphere(pos, radius: radius)
                    || (lookAheadFrustum?.intersectsSphere(pos, radius: radius) == true)
            }
            guard inPredictive else { continue }

            outerZoneObjects += 1
            let dist = sqrt(d2)
            let invDist: Float = dist > 1e-4 ? 1 / dist : 0
            let targetDim = Self.selectTargetMipDimension(
                distanceMeters: dist,
                radiusMeters: radius,
                isAvatar: false,
                batterySaver: batterySaver)
            // Favor larger, closer objects moving toward
            // the viewport center.
            let sizeBonus = min(radius * 2, 12)
            let score = 100 + dist - sizeBonus - approachBonus(dirX: dx, dirY: dy, dirZ: dz, invDist: invDist)

            collectObjectTextures(
                obj,
                ownerAppearance: nil,
                ownerTextures: nil,
                peekMaterial: peekMaterial
            ) { texId in
                considerTexture(texId, targetDim: targetDim, score: score, isAvatar: false, inOuterZone: true)
            }
        }

        let sorted = bestByTexture.values
            .sorted { $0.priorityScore < $1.priorityScore }
            .prefix(maxRequests)
        return (outerZoneObjects, Array(sorted))
    }

    /// Select the target low-resolution mipmap max
    /// dimension (32, 64, or 128 px) for an object
    /// entering the immediate predictive frustum (trunk
    /// `selectTargetMipDimension`, unchanged).
    public static func selectTargetMipDimension(
        distanceMeters: Float,
        radiusMeters: Float,
        isAvatar: Bool,
        batterySaver: Bool = false
    ) -> Int {
        let raw: Int
        if isAvatar {
            raw = distanceMeters <= 28
                ? MacProgressiveTextureStore.avatarPreloadMipDim
                : MacProgressiveTextureStore.defaultPreloadMipDim
        } else if distanceMeters <= 24 || (radiusMeters / max(distanceMeters, 1)) >= 0.14 {
            raw = MacProgressiveTextureStore.defaultPreloadMipDim
        } else {
            raw = MacProgressiveTextureStore.minPreloadMipDim
        }
        if batterySaver {
            return min(raw, isAvatar
                ? MacProgressiveTextureStore.defaultPreloadMipDim
                : MacProgressiveTextureStore.minPreloadMipDim)
        }
        return raw
    }

    private static func boundingRadius(_ object: MacSceneObject) -> Float {
        let sx = abs(object.scale.x), sy = abs(object.scale.y), sz = abs(object.scale.z)
        return max(0.5 * sqrt(sx * sx + sy * sy + sz * sz), 1.0)
    }
}

// MARK: - Two-tier progressive texture store (trunk TextureFetcher requestMip half)

/// The two-tier progressive texture state (trunk
/// `TextureFetcher`, the `requestMip` / `peekMip` /
/// `peekBest` half — D-UPL-18): a low-resolution preview
/// mipmap (`isPreviewMip`) decoded first, then promoted
/// to full resolution from the cached raw J2K bytes with
/// zero duplicate HTTP fetches. The store tracks state
/// only; the J2K decode + fetch bind to `AssetStreaming`
/// (O-UPL-4).
public final class MacProgressiveTextureStore {
    public static let minPreloadMipDim: Int = 32
    public static let defaultPreloadMipDim: Int = 64
    public static let avatarPreloadMipDim: Int = 128
    public static let maxInMemoryRawPromotion: Int = 32

    private struct Entry {
        var hasMip: Bool = false
        var isPreviewMip: Bool = false
        var hasFull: Bool = false
        /// The source was already at or below the target
        /// dimension, so the mip promoted directly.
        var promotedDirectly: Bool = false
    }

    private let lock = NSLock()
    /// In-memory raw J2K ring, most-recent last (max 32
    /// — the trunk's `MAX_IN_MEMORY_RAW_PROMOTION`).
    private var rawRing: [UUID: Data] = [:]
    private var rawOrder: [UUID] = []
    private var entries: [UUID: Entry] = [:]

    public private(set) var preloadedMipCount: Int64 = 0
    public private(set) var upgradedToFullCount: Int64 = 0

    public init() {}

    /// Predictively preload a lower-resolution JPEG 2000
    /// mipmap (bounded by `targetMaxDimension`) for an
    /// object approaching the viewport. Never duplicates
    /// an active full-resolution fetch or an
    /// already-queued preview mip. Returns true when a
    /// new predictive mip preload was queued.
    ///
    /// The caller supplies the source dimensions so the
    /// store can apply the trunk's direct-promotion rule:
    /// a source already at or below the target dimension
    /// promotes directly to full (`isPreviewMip` false)
    /// instead of queueing a preview.
    public func requestMip(
        _ id: UUID,
        targetMaxDimension: Int = defaultPreloadMipDim,
        sourceMaxDimension: Int? = nil
    ) -> Bool {
        lock.lock(); defer { lock.unlock() }
        var entry = entries[id] ?? Entry()
        guard !entry.hasFull, !entry.hasMip else { return false }
        let clampedTarget = min(max(targetMaxDimension, Self.minPreloadMipDim), Int.max)
        if let sourceMaxDimension, sourceMaxDimension <= clampedTarget {
            // Source texture is already <= target: promote
            // directly to full so entering the viewport
            // never triggers a redundant second decode.
            entry.hasFull = true
            entry.promotedDirectly = true
            entries[id] = entry
            preloadedMipCount += 1
            return true
        }
        entry.hasMip = true
        entry.isPreviewMip = true
        entries[id] = entry
        preloadedMipCount += 1
        return true
    }

    /// The preview mipmap for `id`, if one is queued or
    /// decoded (the trunk's `peekMip`).
    public func peekMip(_ id: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return entries[id]?.hasMip == true
    }

    /// True when the entry holds a preview mip (the
    /// trunk's `TextureData.isPreviewMip`).
    public func isPreviewMip(_ id: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return entries[id]?.isPreviewMip == true
    }

    /// The full-resolution texture for `id`, if present
    /// (the trunk's `peek`).
    public func peek(_ id: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return entries[id]?.hasFull == true
    }

    /// Full else mip (the trunk's `peekBest`).
    public func peekBest(_ id: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let entry = entries[id] else { return false }
        return entry.hasFull || entry.hasMip
    }

    /// True when any tier is present (the trunk's
    /// `hasAny`).
    public func hasAny(_ id: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let entry = entries[id] else { return false }
        return entry.hasFull || entry.hasMip
    }

    /// Promote a preview mip to full resolution from the
    /// cached raw J2K bytes (the trunk's promotion path):
    /// zero duplicate HTTP fetches, `upgradedToFullCount`
    /// increments once. Returns false when there is no
    /// preview to promote.
    @discardableResult
    public func promoteToFull(_ id: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard var entry = entries[id], entry.hasMip, !entry.hasFull else { return false }
        entry.hasFull = true
        entry.hasMip = false
        entry.isPreviewMip = false
        entries[id] = entry
        upgradedToFullCount += 1
        return true
    }

    /// Note the raw J2K bytes for `id` in the promotion
    /// ring (the trunk's in-memory raw cache): the oldest
    /// entry drops when the ring exceeds 32.
    public func noteRawBytes(_ id: UUID, bytes: Data) {
        lock.lock(); defer { lock.unlock() }
        rawRing[id] = bytes
        rawOrder.removeAll { $0 == id }
        rawOrder.append(id)
        while rawOrder.count > Self.maxInMemoryRawPromotion, let oldest = rawOrder.first {
            rawOrder.removeFirst()
            rawRing.removeValue(forKey: oldest)
        }
    }

    /// The cached raw J2K bytes for `id`, if the ring
    /// still holds them.
    public func rawBytes(for id: UUID) -> Data? {
        lock.lock(); defer { lock.unlock() }
        return rawRing[id]
    }

    /// Drop the preview mip (the trunk's `releaseMip`).
    public func releaseMip(_ id: UUID) {
        lock.lock(); defer { lock.unlock() }
        entries[id]?.hasMip = false
        entries[id]?.isPreviewMip = false
    }

    /// Drop completed preview mipmap entries + the
    /// raw-J2K promotion ring under OS memory pressure
    /// (trunk `TextureFetcher.trimMemory`, cycle 136,
    /// Android `a3349b9a` — the mip half + the raw-ring
    /// clear). Raw J2K codestreams stay in the disk
    /// cache, so any visible texture still needed
    /// re-decodes without hitting the network. Full
    /// entries are NOT dropped here: this store tracks
    /// only state flags, not decoded pixels — the
    /// pixels live in the fetcher, and the uploaded full
    /// textures live in `GpuTextureCache` (released by
    /// `handleMemoryPressure`). Returns the counts
    /// dropped, so the pressure diagnostics can say
    /// what a trim actually freed.
    @discardableResult
    public func trimMemory() -> (mipsDropped: Int, rawEntriesDropped: Int) {
        lock.lock(); defer { lock.unlock() }
        var mips = 0
        for id in entries.keys {
            if entries[id]?.hasMip == true {
                entries[id]?.hasMip = false
                entries[id]?.isPreviewMip = false
                mips += 1
            }
        }
        let raw = rawRing.count
        rawRing.removeAll()
        rawOrder.removeAll()
        return (mips, raw)
    }

    /// Drop every tier (the trunk's `release`).
    public func release(_ id: UUID) {
        lock.lock(); defer { lock.unlock() }
        entries.removeValue(forKey: id)
        rawRing.removeValue(forKey: id)
        rawOrder.removeAll { $0 == id }
    }

    public func clear() {
        lock.lock(); defer { lock.unlock() }
        entries.removeAll()
        rawRing.removeAll()
        rawOrder.removeAll()
    }
}
