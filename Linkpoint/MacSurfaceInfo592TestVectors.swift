// Golden checks for mirror cycle 592 (Android PR #815
// SurfaceInfo wire order / UV-ST / touch normals).
// Pure data + self-check; mirrored by the python
// replica run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacSurfaceInfo592TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias V = MacVec3_592
        func near(_ a: Float, _ b: Float) -> Bool {
            abs(a - b) < 1e-5
        }
        func vecNear(_ a: V, _ b: V) -> Bool {
            near(a.x, b.x) && near(a.y, b.y) && near(a.z, b.z)
        }
        func floatLE(_ bytes: [UInt8], _ offset: Int) -> Float {
            let bits = UInt32(bytes[offset])
                | UInt32(bytes[offset + 1]) << 8
                | UInt32(bytes[offset + 2]) << 16
                | UInt32(bytes[offset + 3]) << 24
            return Float(bitPattern: bits)
        }

        // Wire order: UV, ST, FaceIndex, Position,
        // Normal, Binormal — 64 bytes, count-prefixed 65.
        let info = MacSurfaceInfo592(
            faceIndex: 3,
            position: V(x: 10, y: 11, z: 12),
            uv: MacTransformedUV592(value: V(x: 1, y: 2, z: 0)),
            st: MacRawST592(value: V(x: 0.25, y: 0.75, z: 0)),
            normal: V(x: 0, y: 0, z: 2),
            binormal: V(x: 0, y: 5, z: 0))
        let bytes = info.wireBytes() ?? []
        check(bytes.count == 64, "wire-64-bytes")
        check(info.countedWireBytes()?.count == 65
              && info.countedWireBytes()?.first == 1,
              "wire-count-prefix")
        if bytes.count == 64 {
            check(floatLE(bytes, 0) == 1
                  && floatLE(bytes, 4) == 2
                  && floatLE(bytes, 8) == 0, "wire-uv-first")
            check(floatLE(bytes, 12) == 0.25
                  && floatLE(bytes, 16) == 0.75,
                  "wire-st-second")
            check(bytes[24] == 3 && bytes[25] == 0
                  && bytes[26] == 0 && bytes[27] == 0,
                  "wire-faceindex-third")
            check(floatLE(bytes, 28) == 10
                  && floatLE(bytes, 32) == 11
                  && floatLE(bytes, 36) == 12,
                  "wire-position-fourth")
            // Normal/binormal sanitised to unit vectors.
            check(floatLE(bytes, 40) == 0
                  && floatLE(bytes, 44) == 0
                  && floatLE(bytes, 48) == 1,
                  "wire-normal-fifth-unit")
            check(floatLE(bytes, 52) == 0
                  && floatLE(bytes, 56) == 1
                  && floatLE(bytes, 60) == 0,
                  "wire-binormal-sixth-unit")
        }
        // Negative face index serialises as s32 LE.
        let negFace = MacSurfaceInfo592(
            faceIndex: -1, position: .zero,
            uv: MacTransformedUV592(value: .zero),
            st: MacRawST592(value: .zero))
        check(negFace.wireBytes().map {
            Array($0[24..<28]) } == [0xFF, 0xFF, 0xFF, 0xFF],
              "wire-faceindex-negative")
        // Defaults: zero frame, not invented.
        check(negFace.normal == .zero
              && negFace.binormal == .zero,
              "default-zero-frame")
        // Fail closed: non-finite position/uv/st, no bytes.
        check(MacSurfaceInfo592(
            faceIndex: 0,
            position: V(x: .nan, y: 0, z: 0),
            uv: MacTransformedUV592(value: .zero),
            st: MacRawST592(value: .zero))
            .wireBytes() == nil, "nan-position-no-bytes")
        check(MacSurfaceInfo592(
            faceIndex: 0, position: .zero,
            uv: MacTransformedUV592(
                value: V(x: .infinity, y: 0, z: 0)),
            st: MacRawST592(value: .zero))
            .wireBytes() == nil, "inf-uv-no-bytes")
        // Non-finite normal sanitises to zero, bytes flow.
        let nanNormal = MacSurfaceInfo592(
            faceIndex: 0, position: .zero,
            uv: MacTransformedUV592(value: .zero),
            st: MacRawST592(value: .zero),
            normal: V(x: .nan, y: 0, z: 0),
            binormal: V(x: 0, y: 1, z: 0))
        check(nanNormal.normal == .zero
              && nanNormal.binormal == V(x: 0, y: 1, z: 0)
              && nanNormal.wireBytes() != nil,
              "nan-normal-sanitised")
        // Parallel binormal -> tangent-plane fallback.
        let parallel = MacSurfaceInfo592.sanitizedFrame(
            normal: V(x: 0, y: 0, z: 1),
            binormal: V(x: 0, y: 0, z: 3))
        check(parallel.normal == V(x: 0, y: 0, z: 1)
              && near(parallel.binormal.lengthSquared, 1)
              && near(parallel.binormal.dot(parallel.normal), 0),
              "parallel-binormal-fallback")

        // Default centre: raw st = (0.5, 0.5, 0).
        let centre = MacSurfaceInfo592.defaultCentre(
            faceIndex: 1, position: .zero,
            transformedCentreUV: MacTransformedUV592(
                value: V(x: 0.5, y: 0.5, z: 0)))
        check(centre.st.value == V(x: 0.5, y: 0.5, z: 0)
              && centre.uv.value == V(x: 0.5, y: 0.5, z: 0),
              "default-centre-st")

        // Triangle frame: flat XY, +Z vertex normals,
        // identity UVs -> normal +Z, binormal +Y (dP/dv).
        let tri = MacSurfaceFrame592.triangleFrame(
            positions: [V(x: 0, y: 0, z: 0),
                        V(x: 1, y: 0, z: 0),
                        V(x: 0, y: 1, z: 0)],
            normals: [V(x: 0, y: 0, z: 1),
                      V(x: 0, y: 0, z: 1),
                      V(x: 0, y: 0, z: 1)],
            uvs: [(0, 0), (1, 0), (0, 1)],
            weights: (w0: 0.5, bu: 0.25, bv: 0.25),
            scale: V(x: 1, y: 1, z: 1))
        check(vecNear(tri.normal, V(x: 0, y: 0, z: 1)),
              "triangle-normal-z")
        check(vecNear(tri.binormal, V(x: 0, y: 1, z: 0)),
              "triangle-binormal-dpdv")
        // Geometric fallback without vertex normals/UVs.
        let geo = MacSurfaceFrame592.triangleFrame(
            positions: [V(x: 0, y: 0, z: 0),
                        V(x: 1, y: 0, z: 0),
                        V(x: 0, y: 1, z: 0)],
            normals: nil, uvs: nil,
            weights: (w0: 1, bu: 0, bv: 0),
            scale: V(x: 2, y: 2, z: 2))
        check(vecNear(geo.normal, V(x: 0, y: 0, z: 1))
              && near(geo.binormal.lengthSquared, 1)
              && near(geo.binormal.dot(geo.normal), 0),
              "triangle-geometric-fallback")
        // Degenerate triangle / zero scale / NaN -> zero.
        let degen = MacSurfaceFrame592.triangleFrame(
            positions: [V(x: 0, y: 0, z: 0),
                        V(x: 1, y: 0, z: 0),
                        V(x: 2, y: 0, z: 0)],
            normals: nil, uvs: nil,
            weights: (w0: 1, bu: 0, bv: 0),
            scale: V(x: 1, y: 1, z: 1))
        check(degen.normal == .zero && degen.binormal == .zero,
              "triangle-degenerate-zero")
        let zeroScale = MacSurfaceFrame592.triangleFrame(
            positions: [V(x: 0, y: 0, z: 0),
                        V(x: 1, y: 0, z: 0),
                        V(x: 0, y: 1, z: 0)],
            normals: [V(x: 0, y: 0, z: 1),
                      V(x: 0, y: 0, z: 1),
                      V(x: 0, y: 0, z: 1)],
            uvs: [(0, 0), (1, 0), (0, 1)],
            weights: (w0: 1, bu: 0, bv: 0),
            scale: V(x: 0, y: 1, z: 1))
        check(zeroScale.normal == .zero
              && zeroScale.binormal == .zero,
              "triangle-zero-scale-zero")

        // Slab table, all axes/signs; invalid fails closed.
        check(MacSurfaceFrame592.slabFrame(axis: 2, sign: 1)
              .normal == V(x: 0, y: 0, z: 1)
              && MacSurfaceFrame592.slabFrame(axis: 2, sign: -1)
              .binormal == V(x: 0, y: 1, z: 0), "slab-z")
        check(MacSurfaceFrame592.slabFrame(axis: 0, sign: -1)
              .normal == V(x: -1, y: 0, z: 0)
              && MacSurfaceFrame592.slabFrame(axis: 0, sign: 1)
              .binormal == V(x: 0, y: 0, z: 1), "slab-x")
        check(MacSurfaceFrame592.slabFrame(axis: 1, sign: 1)
              .normal == V(x: 0, y: 1, z: 0), "slab-y")
        check(MacSurfaceFrame592.slabFrame(axis: 3, sign: 1)
              .normal == .zero
              && MacSurfaceFrame592.slabFrame(axis: 0, sign: 0)
              .normal == .zero, "slab-invalid-zero")

        // Grab lifecycle.
        let begin = MacTouchGrab592.begin(
            active: nil, localId: 42, objectId: "obj-a",
            info: info, windowId: "win-1",
            isKeyWindow: true, connected: true)
        check(begin.accepted && begin.messages.count == 1
              && begin.activeAfter?.ownerWindowId == "win-1",
              "begin-grab")
        check(!MacTouchGrab592.begin(
            active: nil, localId: 42, objectId: "obj-a",
            info: info, windowId: "win-2",
            isKeyWindow: false, connected: true).accepted,
              "begin-nonkey-rejected")
        // Sibling window replaces: de-grab previous with
        // its stored info first, then grab.
        let replace = MacTouchGrab592.begin(
            active: begin.activeAfter, localId: 43,
            objectId: "obj-b", info: centre,
            windowId: "win-2",
            isKeyWindow: true, connected: true)
        check(replace.messages.count == 2
              && replace.messages.first
                == .objectDeGrab(localId: 42, info: info)
              && replace.activeAfter?.ownerWindowId == "win-2",
              "begin-replaces-degrabs-previous")
        // Update only from owner; elapsed clamped >= 0.
        let upd = MacTouchGrab592.update(
            active: replace.activeAfter, info: info,
            windowId: "win-2", connected: true,
            elapsedMs: -5)
        check(upd.accepted
              && upd.messages.first == .objectGrabUpdate(
                objectId: "obj-b", info: info,
                timeSinceLastMs: 0),
              "update-owner-clamped")
        check(!MacTouchGrab592.update(
            active: replace.activeAfter, info: info,
            windowId: "win-1", connected: true,
            elapsedMs: 10).accepted,
              "update-nonowner-rejected")
        // End: non-owner sends/clears nothing; owner
        // clears even disconnected, sends only connected.
        let endNonOwner = MacTouchGrab592.end(
            active: replace.activeAfter,
            windowId: "win-1", connected: true)
        check(!endNonOwner.accepted
              && endNonOwner.messages.isEmpty
              && endNonOwner.activeAfter != nil,
              "end-nonowner-noop")
        let endOffline = MacTouchGrab592.end(
            active: replace.activeAfter,
            windowId: "win-2", connected: false)
        check(endOffline.accepted
              && endOffline.messages.isEmpty
              && endOffline.activeAfter == nil,
              "end-owner-offline-clears")
        let endOnline = MacTouchGrab592.end(
            active: replace.activeAfter,
            windowId: "win-2", connected: true)
        check(endOnline.messages.count == 1
              && endOnline.activeAfter == nil,
              "end-owner-degrabs")
        // Tap: grab + de-grab, identical info.
        let tap = MacTouchGrab592.tap(
            localId: 42, info: info,
            isKeyWindow: true, connected: true)
        check(tap.accepted && tap.messages == [
            .objectGrab(localId: 42, info: info),
            .objectDeGrab(localId: 42, info: info),
        ] && tap.activeAfter == nil, "tap-pair")

        return failed
    }
}
