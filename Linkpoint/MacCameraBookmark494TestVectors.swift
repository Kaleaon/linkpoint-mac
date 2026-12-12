import Foundation

// Mirror cycle 494 pinned vectors: camera-bookmark codec
// (Android PR #264 unified camera_bookmarks_v1). Pure
// Foundation; verified on this VM by the python mirror in
// docs/MIRROR-CYCLE-494.md (no Xcode — UNVERIFIED-ON-APPLE).

enum MacCameraBookmark494TestVectors {
    static func pinnedVectors494() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias P = MacCameraBookmark494Policy
        typealias B = MacCameraBookmark494

        func near(_ a: Float, _ b: Float) -> Bool {
            abs(a - b) < 1e-4
        }

        // Round-trip with every field.
        let full = B(id: "a", name: "Sunset", yaw: 0.5, pitch: 0.2,
                     distance: 8, fovDegrees: 75, mode: .focus,
                     focusTarget: MacVec3(x: 10, y: 20, z: 30),
                     freeOffset: MacVec3(x: 1, y: -2, z: 3),
                     rollDegrees: 15)
        let rt = P.decode(P.encode([full]))
        out["roundTrip"] = rt.count == 1 && rt[0] == full

        // Malformed / blank / wrapper payloads.
        out["malformedEmpty"] = P.decode("not json").isEmpty
            && P.decode(nil).isEmpty && P.decode("  ").isEmpty
            && P.decode("{}").isEmpty
        out["itemsWrapper"] = P.decode(
            "{\"items\":[{\"name\":\"X\",\"yaw\":0,\"pitch\":0,\"distance\":5}]}"
        ).count == 1

        // Blank names dropped, missing core fields skipped.
        out["blankAndMissingDropped"] = P.decode(
            "[{\"name\":\" \",\"yaw\":0,\"pitch\":0,\"distance\":5},"
            + "{\"name\":\"Y\",\"pitch\":0,\"distance\":5},"
            + "{\"name\":\"Z\",\"yaw\":0,\"pitch\":0,\"distance\":5}]"
        ).map(\.name) == ["Z"]

        // Clamps: pitch/distance/fov/roll/coords, yaw wrap.
        let clamped = P.decode(
            "[{\"name\":\"C\",\"yaw\":9,\"pitch\":5,\"distance\":500,"
            + "\"fovDegrees\":999,\"rollDegrees\":-999,\"mode\":\"BOGUS\","
            + "\"focusTarget\":{\"x\":99999,\"y\":0,\"z\":0}}]")[0]
        out["clamps"] = near(clamped.pitch, 1.42)
            && near(clamped.distance, 64)
            && near(clamped.fovDegrees, 150)
            && near(clamped.rollDegrees, -180)
            && clamped.mode == .orbit
            && near(clamped.focusTarget?.x ?? 0, 4096)
            && clamped.yaw > -Float.pi && clamped.yaw <= Float.pi

        // Legacy `fov` key + defaults.
        let legacy = P.decode(
            "[{\"name\":\"L\",\"yaw\":0,\"pitch\":0,\"distance\":5,\"fov\":80}]")[0]
        out["legacyFovAndDefaults"] = near(legacy.fovDegrees, 80)
            && legacy.mode == .orbit && legacy.focusTarget == nil
            && legacy.freeOffset == .zero
            && near(legacy.rollDegrees, 0) && legacy.id == "L"

        // Name/id truncation at 64.
        let long = P.sanitize([B(
            id: String(repeating: "i", count: 100),
            name: String(repeating: "n", count: 100),
            yaw: 0, pitch: 0, distance: 5)])[0]
        out["truncate64"] = long.name.count == 64
            && long.id.count == 64

        // Cap 50, filter-before-cap (defect 1 fix): 10 blanks
        // first must not waste slots.
        var many: [B] = (0..<10).map { _ in
            B(id: "", name: " ", yaw: 0, pitch: 0, distance: 5)
        }
        many += (0..<60).map {
            B(id: "b\($0)", name: "B\($0)", yaw: 0, pitch: 0,
              distance: 5)
        }
        out["cap50FilterFirst"] = P.sanitize(many).count == 50
            && P.decode(P.encode(many)).count == 50

        // Non-finite encode sanitized (defect 2 fix).
        let nf = P.decode(P.encode([B(
            id: "nf", name: "NF", yaw: 0, pitch: 0, distance: 5,
            fovDegrees: .nan, rollDegrees: .infinity)]))
        out["nonFiniteSanitized"] = nf.count == 1
            && near(nf[0].fovDegrees, 60)
            && near(nf[0].rollDegrees, 0)

        // Duplicate ids de-duplicated (defect 4 fix).
        let dup = P.sanitize([
            B(id: "Same", name: "Same", yaw: 0, pitch: 0, distance: 5),
            B(id: "Same", name: "Same", yaw: 0, pitch: 0, distance: 5),
        ])
        out["duplicateIds"] = dup.map(\.id) == ["Same", "Same-2"]

        // wrapAngle / clamp helpers.
        out["helpers"] = near(P.wrapAngle(0.5), 0.5)
            && near(P.wrapAngle(.nan), 0)
            && near(P.clampFovDegrees(.nan), 60)
            && near(P.clampFovDegrees(1), 10)
            && near(P.clampRollDegrees(999), 180)

        return out
    }
}
