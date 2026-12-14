import Foundation

// Mirror cycle 592 (macOS): SurfaceInfo wire order,
// UV/ST mapping, and touch normals.
// Origin: Android PR #815 "Fix SurfaceInfo wire order,
// UV/ST mapping, and touch normals" (merge 8390a447,
// head e5033484, base 65dcc304, 17 files +597/-160).
// Android: one shared WireWriter.surfaceInfo emits the
// official 64-byte block UVCoord, STCoord, FaceIndex,
// Position, Normal, Binormal for ObjectGrab (Low 117),
// ObjectGrabUpdate and ObjectDeGrab (Low 119), with
// normal/binormal parameters instead of hardcoded
// zeros; uv is the TextureEntry-transformed coordinate
// (llDetectedTouchUV) and st the raw surface coordinate
// (llDetectedTouchST) in HudLayout.pick, WorldPicker
// (triangle, OBB slab and default-centre hits) and the
// HUD coordinators; computeTriangleSurfaceFrame
// interpolates vertex normals (inverse-scale, geometric
// fallback) and derives the binormal from the UV
// gradient dP/dv orthogonalised against the normal
// (tangent-plane fallback, zero on degenerate
// triangles); ViewerSession stores normal/binormal on
// the active grab so a replaced grab de-grabs with its
// own frame, and begin/update/end/touch forward both.
//
// macOS audit at d84544a3 (1001 paths): no SurfaceInfo,
// ObjectGrab or picker-frame contract exists in this
// repo at all. This file is that contract, pure and
// session-bridge-facing; the base circuit owns the
// actual message framing around the 64-byte block.
//
// Defects in the Android origin, not copied:
// - Caller-supplied normal/binormal go to the wire
//   unchecked: NaN, infinity or a non-unit vector is
//   serialised verbatim. Here the frame is sanitised
//   (non-finite/degenerate -> zero, otherwise unit,
//   binormal orthogonalised) and a non-finite
//   position/uv/st fails closed to no bytes at all.
// - computeTriangleSurfaceFrame divides by the prim
//   scale unchecked; a zero or non-finite scale yields
//   inf/NaN normals. Here invalid scale, positions or
//   barycentric weights yield the zero frame.
// - uv/st are both bare Vec3, which is exactly how the
//   pre-#815 swap happened. Here they are distinct
//   wrapper types, so a swap does not compile.
// - endTouchObject clears the grab only when the
//   localId matches but still sends ObjectDeGrab for a
//   grab that is not active. Here ending a non-owned
//   grab sends nothing.
//
// macOS parameters (translation, never an iOS copy):
// mouse + keyboard, resizable multi-window, menu bar.
// A grab is started by a mouse click/drag (or the
// object context menu's Touch item) in the key window
// only; the session holds ONE active grab, owned by
// the window that started it, so a click in a sibling
// window first de-grabs the previous object with its
// stored frame. Escape during a drag, or closing the
// owning window, ends the grab (de-grab sent, local
// state cleared even when disconnected). No touch
// gestures, no safe-area/notch parameters. Sandbox /
// entitlements unchanged: no new entitlement, no file
// access; the existing network.client covers the base
// circuit carrying ObjectGrab/ObjectDeGrab.
//
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

struct MacVec3_592: Equatable, Sendable {
    var x: Float
    var y: Float
    var z: Float

    static let zero = MacVec3_592(x: 0, y: 0, z: 0)

    var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }
    var lengthSquared: Float { x * x + y * y + z * z }

    func dot(_ other: MacVec3_592) -> Float {
        x * other.x + y * other.y + z * other.z
    }

    func cross(_ other: MacVec3_592) -> MacVec3_592 {
        MacVec3_592(x: y * other.z - z * other.y,
                    y: z * other.x - x * other.z,
                    z: x * other.y - y * other.x)
    }

    static func + (a: MacVec3_592, b: MacVec3_592) -> MacVec3_592 {
        MacVec3_592(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z)
    }

    static func - (a: MacVec3_592, b: MacVec3_592) -> MacVec3_592 {
        MacVec3_592(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z)
    }

    static func * (a: MacVec3_592, s: Float) -> MacVec3_592 {
        MacVec3_592(x: a.x * s, y: a.y * s, z: a.z * s)
    }

    /// Unit vector, or `.zero` when degenerate/non-finite
    /// (Android `normalized(1e-6f, Vec3.ZERO)`).
    func normalizedOrZero() -> MacVec3_592 {
        guard isFinite else { return .zero }
        let length = lengthSquared.squareRoot()
        guard length > 1e-6, length.isFinite else { return .zero }
        return self * (1 / length)
    }
}

/// Raw surface coordinates, before the face's
/// TextureEntry transform (llDetectedTouchST).
struct MacRawST592: Equatable, Sendable {
    var value: MacVec3_592
}

/// TextureEntry-transformed coordinates
/// (llDetectedTouchUV).
struct MacTransformedUV592: Equatable, Sendable {
    var value: MacVec3_592
}

struct MacSurfaceInfo592: Equatable, Sendable {
    var faceIndex: Int32
    var position: MacVec3_592
    var uv: MacTransformedUV592
    var st: MacRawST592
    var normal: MacVec3_592
    var binormal: MacVec3_592

    init(faceIndex: Int32,
         position: MacVec3_592,
         uv: MacTransformedUV592,
         st: MacRawST592,
         normal: MacVec3_592 = .zero,
         binormal: MacVec3_592 = .zero) {
        self.faceIndex = faceIndex
        self.position = position
        self.uv = uv
        self.st = st
        let frame = MacSurfaceInfo592.sanitizedFrame(
            normal: normal, binormal: binormal)
        self.normal = frame.normal
        self.binormal = frame.binormal
    }

    /// Default-centre hit (Android `defaultTouchHit`):
    /// raw st is the face centre; uv is the same centre
    /// after the TE transform, supplied by the caller
    /// (identity for avatars). No frame is known, so
    /// normal/binormal stay zero rather than invented.
    static func defaultCentre(
        faceIndex: Int32,
        position: MacVec3_592,
        transformedCentreUV: MacTransformedUV592
    ) -> MacSurfaceInfo592 {
        MacSurfaceInfo592(
            faceIndex: faceIndex,
            position: position,
            uv: transformedCentreUV,
            st: MacRawST592(
                value: MacVec3_592(x: 0.5, y: 0.5, z: 0)))
    }

    /// Non-finite/degenerate normal -> zero pair member;
    /// otherwise unit normal, binormal orthogonalised
    /// against it (tangent-plane fallback when the
    /// supplied binormal is parallel or degenerate).
    static func sanitizedFrame(
        normal: MacVec3_592, binormal: MacVec3_592
    ) -> (normal: MacVec3_592, binormal: MacVec3_592) {
        let unitNormal = normal.normalizedOrZero()
        guard unitNormal != .zero else {
            return (.zero, binormal.normalizedOrZero())
        }
        var unitBinormal = (binormal
            - unitNormal * binormal.dot(unitNormal))
            .normalizedOrZero()
        if unitBinormal == .zero {
            let ref = abs(unitNormal.z) < 0.9
                ? MacVec3_592(x: 0, y: 0, z: 1)
                : MacVec3_592(x: 0, y: 1, z: 0)
            unitBinormal = (ref
                - unitNormal * ref.dot(unitNormal))
                .normalizedOrZero()
        }
        return (unitNormal, unitBinormal)
    }

    /// The official 64-byte SurfaceInfo block, simulator
    /// template order: UVCoord, STCoord, FaceIndex,
    /// Position, Normal, Binormal; little-endian.
    /// Nil (fail closed) when position/uv/st is
    /// non-finite — never serialise NaN to the grid.
    func wireBytes() -> [UInt8]? {
        guard position.isFinite, uv.value.isFinite,
              st.value.isFinite else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(64)
        func appendVec(_ v: MacVec3_592) {
            for component in [v.x, v.y, v.z] {
                let bits = component.bitPattern
                bytes.append(UInt8(bits & 0xFF))
                bytes.append(UInt8((bits >> 8) & 0xFF))
                bytes.append(UInt8((bits >> 16) & 0xFF))
                bytes.append(UInt8((bits >> 24) & 0xFF))
            }
        }
        appendVec(uv.value)
        appendVec(st.value)
        let faceBits = UInt32(bitPattern: faceIndex)
        bytes.append(UInt8(faceBits & 0xFF))
        bytes.append(UInt8((faceBits >> 8) & 0xFF))
        bytes.append(UInt8((faceBits >> 16) & 0xFF))
        bytes.append(UInt8((faceBits >> 24) & 0xFF))
        appendVec(position)
        appendVec(normal)
        appendVec(binormal)
        return bytes
    }

    /// Count-prefixed block as it appears inside
    /// ObjectGrab/ObjectGrabUpdate/ObjectDeGrab:
    /// one SurfaceInfo, so a leading 1, then 64 bytes.
    func countedWireBytes() -> [UInt8]? {
        guard let block = wireBytes() else { return nil }
        return [1] + block
    }
}

enum MacSurfaceFrame592 {
    /// Triangle surface frame in scaled local space,
    /// Android `computeTriangleSurfaceFrame` semantics:
    /// interpolated vertex normals transformed by
    /// inverse scale, geometric `e1 x e2` fallback;
    /// binormal from the UV gradient dP/dv
    /// orthogonalised against the normal, tangent-plane
    /// fallback; zero pair on a degenerate triangle.
    /// Invalid scale/positions/weights -> zero pair.
    static func triangleFrame(
        positions: [MacVec3_592],
        normals: [MacVec3_592]?,
        uvs: [(u: Float, v: Float)]?,
        weights: (w0: Float, bu: Float, bv: Float),
        scale: MacVec3_592
    ) -> (normal: MacVec3_592, binormal: MacVec3_592) {
        guard positions.count == 3,
              positions.allSatisfy({ $0.isFinite }),
              scale.isFinite,
              scale.x != 0, scale.y != 0, scale.z != 0,
              weights.w0.isFinite, weights.bu.isFinite,
              weights.bv.isFinite
        else { return (.zero, .zero) }

        func scaled(_ v: MacVec3_592) -> MacVec3_592 {
            MacVec3_592(x: v.x * scale.x,
                        y: v.y * scale.y,
                        z: v.z * scale.z)
        }
        let e1 = scaled(positions[1] - positions[0])
        let e2 = scaled(positions[2] - positions[0])

        var normal = MacVec3_592.zero
        if let normals, normals.count == 3,
           normals.allSatisfy({ $0.isFinite }) {
            let interp = MacVec3_592(
                x: (weights.w0 * normals[0].x
                    + weights.bu * normals[1].x
                    + weights.bv * normals[2].x) / scale.x,
                y: (weights.w0 * normals[0].y
                    + weights.bu * normals[1].y
                    + weights.bv * normals[2].y) / scale.y,
                z: (weights.w0 * normals[0].z
                    + weights.bu * normals[1].z
                    + weights.bv * normals[2].z) / scale.z)
            normal = interp.normalizedOrZero()
        }
        if normal == .zero {
            normal = e1.cross(e2).normalizedOrZero()
        }
        guard normal != .zero else { return (.zero, .zero) }

        var binormal = MacVec3_592.zero
        if let uvs, uvs.count == 3,
           uvs.allSatisfy({ $0.u.isFinite && $0.v.isFinite }) {
            let du1 = uvs[1].u - uvs[0].u
            let dv1 = uvs[1].v - uvs[0].v
            let du2 = uvs[2].u - uvs[0].u
            let dv2 = uvs[2].v - uvs[0].v
            let det = du1 * dv2 - du2 * dv1
            if abs(det) > 1e-8 {
                let invDet = 1 / det
                let raw = MacVec3_592(
                    x: (du1 * e2.x - du2 * e1.x) * invDet,
                    y: (du1 * e2.y - du2 * e1.y) * invDet,
                    z: (du1 * e2.z - du2 * e1.z) * invDet)
                binormal = (raw - normal * raw.dot(normal))
                    .normalizedOrZero()
            }
        }
        if binormal == .zero {
            let ref = abs(normal.z) < 0.9
                ? MacVec3_592(x: 0, y: 0, z: 1)
                : MacVec3_592(x: 0, y: 1, z: 0)
            binormal = (ref - normal * ref.dot(normal))
                .normalizedOrZero()
        }
        return (normal, binormal)
    }

    /// OBB slab-hit frame, Android `intersectBox` table:
    /// axis 2 -> normal (0,0,sign), binormal (0,1,0);
    /// axis 0 -> (sign,0,0), (0,0,1);
    /// axis 1 -> (0,sign,0), (0,0,1).
    /// An out-of-range axis or sign fails closed to zero.
    static func slabFrame(
        axis: Int, sign: Int
    ) -> (normal: MacVec3_592, binormal: MacVec3_592) {
        guard sign == 1 || sign == -1 else {
            return (.zero, .zero)
        }
        let s = Float(sign)
        switch axis {
        case 2:
            return (MacVec3_592(x: 0, y: 0, z: s),
                    MacVec3_592(x: 0, y: 1, z: 0))
        case 0:
            return (MacVec3_592(x: s, y: 0, z: 0),
                    MacVec3_592(x: 0, y: 0, z: 1))
        case 1:
            return (MacVec3_592(x: 0, y: s, z: 0),
                    MacVec3_592(x: 0, y: 0, z: 1))
        default:
            return (.zero, .zero)
        }
    }
}

enum MacTouchMessage592: Equatable, Sendable {
    case objectGrab(localId: UInt32, info: MacSurfaceInfo592)
    case objectGrabUpdate(objectId: String,
                          info: MacSurfaceInfo592,
                          timeSinceLastMs: UInt32)
    case objectDeGrab(localId: UInt32, info: MacSurfaceInfo592)
}

struct MacActiveTouchGrab592: Equatable, Sendable {
    var localId: UInt32
    var objectId: String
    var info: MacSurfaceInfo592
    /// Window that started the grab (multi-window
    /// ownership); only it, Escape in it, or its close
    /// ends the grab.
    var ownerWindowId: String
}

struct MacTouchGrabPlan592: Equatable, Sendable {
    var messages: [MacTouchMessage592]
    var activeAfter: MacActiveTouchGrab592?
    var accepted: Bool
}

enum MacTouchGrab592 {
    /// Mouse click/drag start in the key window. A
    /// previous active grab (any window) is de-grabbed
    /// first with its OWN stored SurfaceInfo/frame.
    static func begin(
        active: MacActiveTouchGrab592?,
        localId: UInt32,
        objectId: String,
        info: MacSurfaceInfo592,
        windowId: String,
        isKeyWindow: Bool,
        connected: Bool
    ) -> MacTouchGrabPlan592 {
        guard isKeyWindow, connected,
              info.wireBytes() != nil else {
            return MacTouchGrabPlan592(
                messages: [], activeAfter: active,
                accepted: false)
        }
        var messages: [MacTouchMessage592] = []
        if let active {
            messages.append(.objectDeGrab(
                localId: active.localId, info: active.info))
        }
        messages.append(.objectGrab(
            localId: localId, info: info))
        return MacTouchGrabPlan592(
            messages: messages,
            activeAfter: MacActiveTouchGrab592(
                localId: localId, objectId: objectId,
                info: info, ownerWindowId: windowId),
            accepted: true)
    }

    /// Drag update: only the owning window, only the
    /// active object; elapsed time never negative.
    static func update(
        active: MacActiveTouchGrab592?,
        info: MacSurfaceInfo592,
        windowId: String,
        connected: Bool,
        elapsedMs: Int64
    ) -> MacTouchGrabPlan592 {
        guard let active, connected,
              active.ownerWindowId == windowId,
              info.wireBytes() != nil else {
            return MacTouchGrabPlan592(
                messages: [], activeAfter: active,
                accepted: false)
        }
        var updated = active
        updated.info = info
        return MacTouchGrabPlan592(
            messages: [.objectGrabUpdate(
                objectId: active.objectId, info: info,
                timeSinceLastMs: UInt32(
                    clamping: max(elapsedMs, 0)))],
            activeAfter: updated, accepted: true)
    }

    /// Mouse-up / Escape / owning-window close. Local
    /// state always clears for the owner, even when
    /// disconnected (then nothing is sent); a
    /// non-owner window ending nothing sends nothing.
    static func end(
        active: MacActiveTouchGrab592?,
        windowId: String,
        connected: Bool
    ) -> MacTouchGrabPlan592 {
        guard let active,
              active.ownerWindowId == windowId else {
            return MacTouchGrabPlan592(
                messages: [], activeAfter: active,
                accepted: false)
        }
        return MacTouchGrabPlan592(
            messages: connected
                ? [.objectDeGrab(localId: active.localId,
                                 info: active.info)]
                : [],
            activeAfter: nil, accepted: true)
    }

    /// A click that is not a drag: ObjectGrab
    /// immediately followed by ObjectDeGrab with the
    /// identical SurfaceInfo (Lumiya TouchObjectFace).
    static func tap(
        localId: UInt32,
        info: MacSurfaceInfo592,
        isKeyWindow: Bool,
        connected: Bool
    ) -> MacTouchGrabPlan592 {
        guard isKeyWindow, connected,
              info.wireBytes() != nil else {
            return MacTouchGrabPlan592(
                messages: [], activeAfter: nil,
                accepted: false)
        }
        return MacTouchGrabPlan592(
            messages: [
                .objectGrab(localId: localId, info: info),
                .objectDeGrab(localId: localId, info: info),
            ],
            activeAfter: nil, accepted: true)
    }
}
