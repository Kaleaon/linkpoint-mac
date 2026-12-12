import Foundation
import SwiftUI

// MARK: - Camera bookmarks codec + store (cycle 494)
//
// Android PR #264 (merge 8fe5468b, "restore broken build,
// re-enforce guardrails, enable Merge Queue", 223 files) is
// overwhelmingly restore/tooling: Lovense + Phototools
// restoration (already mirrored, cycles 417/456 era),
// ShellChromeState alignment (MacShellChromePolicy exists),
// localization/Spotless/lint, CI guardrails, merge_group
// triggers. The one substantive slice not yet on macOS is
// the unified camera-bookmark persistence: Prefs
// loadCameraBookmarks reads `camera_bookmarks_v1` first and
// falls back to the legacy `phototools_camera_bookmarks_json`
// key; saveCameraBookmarks writes only v1. The codec
// (CameraRig.kt CameraBookmark/CameraBookmarkCodec) caps at
// 50 entries, trims names to 64 chars, drops blank names,
// wraps yaw into (-pi, pi], clamps pitch [-1.42, 1.42],
// distance [1.2, 64], fovDegrees [10, 150] (legacy `fov`
// key accepted, default 60), rollDegrees [-180, 180], mode
// by enum name (unknown -> ORBIT), focusTarget/freeOffset
// vectors clamped to +/-4096 per axis, malformed payloads
// and non-finite numbers decode to empty/skipped, and a
// `{"items": [...]}` wrapper object is accepted.
//
// macOS credit (already present, not duplicated):
// MacVec3, MacCameraMode/MacCameraSnapAngle + serialize/parse
// (CameraPresets.swift), PhotoToolsSettings, snapshot
// preview (492). No CameraBookmark type or bookmark store
// existed on macOS before this cycle.
//
// Defects in the Android slice NOT copied:
// 1. encode() takes the first 50 BEFORE dropping blank
//    names, wasting slots decode would have kept; here
//    sanitize filters first, then caps.
// 2. encode() writes non-finite floats verbatim (invalid
//    JSON / undecodable); here non-finite fields are
//    sanitized to clamped defaults on encode too.
// 3. save never clears the legacy key, so blanking v1
//    resurrects stale legacy bookmarks; here save removes
//    the legacy key after writing v1.
// 4. Missing id falls back to the (non-unique) name; kept
//    for wire compatibility but duplicate ids are
//    de-duplicated with a numeric suffix on decode.
// Note: PR body claims DEFAULT_FOV_DEGREES/clampRollDegrees
// were restored; at 8fe5468b CameraRig.kt has
// clampFovDegrees + MIN/MAX_ROLL_DEGREES inline clamps and
// no such symbols — mirrored as actually present.
//
// macOS translation: UserDefaults in the app sandbox (no
// file dance), docked Photo Tools panel list with mouse
// selection, context menu, and Delete-key removal — never
// a touch bottom sheet. Applying/saving the live rig waits
// on the base camera seam (U-66); stored bookmarks load
// for real today.

enum MacCameraBookmarkMode494: String, Equatable {
    case orbit = "ORBIT"
    case mouselook = "MOUSELOOK"
    case focus = "FOCUS"
    case freePan = "FREE_PAN"

    var label: String {
        switch self {
        case .orbit: return "Follow"
        case .mouselook: return "Mouselook"
        case .focus: return "Free Orbit"
        case .freePan: return "Camera Pan"
        }
    }
}

struct MacCameraBookmark494: Equatable, Identifiable {
    var id: String
    var name: String
    var yaw: Float
    var pitch: Float
    var distance: Float
    var fovDegrees: Float = 60
    var mode: MacCameraBookmarkMode494 = .orbit
    var focusTarget: MacVec3? = nil
    var freeOffset: MacVec3 = .zero
    var rollDegrees: Float = 0
}

enum MacCameraBookmark494Policy {
    static let maxSavedBookmarks = 50
    static let maxNameLength = 64
    static let maxIdLength = 64
    static let minDistance: Float = 1.2
    static let maxDistance: Float = 64
    static let minFovDegrees: Float = 10
    static let maxFovDegrees: Float = 150
    static let defaultFovDegrees: Float = 60
    static let minRollDegrees: Float = -180
    static let maxRollDegrees: Float = 180
    static let maxPitch: Float = 1.42
    static let maxCoord: Float = 4096
    static let v1Key = "camera_bookmarks_v1"
    static let legacyKey = "phototools_camera_bookmarks_json"

    static func clampFovDegrees(_ degrees: Float) -> Float {
        degrees.isFinite
            ? min(max(degrees, minFovDegrees), maxFovDegrees)
            : defaultFovDegrees
    }

    static func clampRollDegrees(_ degrees: Float) -> Float {
        degrees.isFinite
            ? min(max(degrees, minRollDegrees), maxRollDegrees)
            : 0
    }

    /// Wrap into (-pi, pi]; identity inside so round-trips
    /// stay exact (Android wrapAngle).
    static func wrapAngle(_ radians: Float) -> Float {
        guard radians.isFinite else { return 0 }
        let pi = Float.pi
        if radians > -pi && radians <= pi { return radians }
        let twoPi = 2 * pi
        var a = (radians + pi).truncatingRemainder(dividingBy: twoPi)
        if a < 0 { a += twoPi }
        return a - pi
    }

    private static func clamp(_ v: Float, _ lo: Float, _ hi: Float,
                              fallback: Float) -> Float {
        v.isFinite ? min(max(v, lo), hi) : fallback
    }

    private static func sanitizeVec(_ v: MacVec3) -> MacVec3 {
        MacVec3(x: clamp(v.x, -maxCoord, maxCoord, fallback: 0),
                y: clamp(v.y, -maxCoord, maxCoord, fallback: 0),
                z: clamp(v.z, -maxCoord, maxCoord, fallback: 0))
    }

    /// Filter blank names first, then cap (defect 1 fix);
    /// every numeric field clamped/finite (defect 2 fix).
    static func sanitize(_ bookmarks: [MacCameraBookmark494])
        -> [MacCameraBookmark494] {
        var out: [MacCameraBookmark494] = []
        var seenIds: Set<String> = []
        for b in bookmarks {
            if out.count >= maxSavedBookmarks { break }
            let name = String(b.name.trimmingCharacters(
                in: .whitespacesAndNewlines).prefix(maxNameLength))
            if name.isEmpty { continue }
            guard b.yaw.isFinite, b.pitch.isFinite,
                  b.distance.isFinite else { continue }
            var id = String(b.id.trimmingCharacters(
                in: .whitespacesAndNewlines).prefix(maxIdLength))
            if id.isEmpty { id = name }
            if seenIds.contains(id) {
                var n = 2
                while seenIds.contains("\(id)-\(n)") { n += 1 }
                id = "\(id)-\(n)"
            }
            seenIds.insert(id)
            out.append(MacCameraBookmark494(
                id: id, name: name,
                yaw: wrapAngle(b.yaw),
                pitch: clamp(b.pitch, -maxPitch, maxPitch, fallback: 0),
                distance: clamp(b.distance, minDistance,
                                maxDistance, fallback: minDistance),
                fovDegrees: clampFovDegrees(b.fovDegrees),
                mode: b.mode,
                focusTarget: b.focusTarget.map(sanitizeVec),
                freeOffset: sanitizeVec(b.freeOffset),
                rollDegrees: clampRollDegrees(b.rollDegrees)))
        }
        return out
    }

    static func encode(_ bookmarks: [MacCameraBookmark494]) -> String {
        let arr: [[String: Any]] = sanitize(bookmarks).map { b in
            var obj: [String: Any] = [
                "id": b.id, "name": b.name,
                "yaw": Double(b.yaw), "pitch": Double(b.pitch),
                "distance": Double(b.distance),
                "fovDegrees": Double(b.fovDegrees),
                "mode": b.mode.rawValue,
                "freeOffset": vecJson(b.freeOffset),
                "rollDegrees": Double(b.rollDegrees),
            ]
            if let f = b.focusTarget { obj["focusTarget"] = vecJson(f) }
            return obj
        }
        guard let data = try? JSONSerialization.data(
                withJSONObject: arr, options: [.sortedKeys]),
              let s = String(data: data, encoding: .utf8)
        else { return "[]" }
        return s
    }

    static func decode(_ raw: String?) -> [MacCameraBookmark494] {
        guard let raw, !raw.trimmingCharacters(
                in: .whitespacesAndNewlines).isEmpty,
              let data = raw.trimmingCharacters(
                in: .whitespacesAndNewlines).data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data)
        else { return [] }
        let arr: [Any]
        if let a = root as? [Any] {
            arr = a
        } else if let o = root as? [String: Any],
                  let a = o["items"] as? [Any] {
            arr = a
        } else {
            return []
        }
        var parsed: [MacCameraBookmark494] = []
        for elem in arr {
            guard let obj = elem as? [String: Any],
                  let name = obj["name"] as? String,
                  let yaw = finiteFloat(obj["yaw"]),
                  let pitch = finiteFloat(obj["pitch"]),
                  let distance = finiteFloat(obj["distance"])
            else { continue }
            parsed.append(MacCameraBookmark494(
                id: (obj["id"] as? String) ?? "",
                name: name, yaw: yaw, pitch: pitch,
                distance: distance,
                fovDegrees: finiteFloat(obj["fovDegrees"])
                    ?? finiteFloat(obj["fov"]) ?? defaultFovDegrees,
                mode: MacCameraBookmarkMode494(
                    rawValue: (obj["mode"] as? String) ?? "") ?? .orbit,
                focusTarget: vecFromJson(obj["focusTarget"]),
                freeOffset: vecFromJson(obj["freeOffset"]) ?? .zero,
                rollDegrees: finiteFloat(obj["rollDegrees"]) ?? 0))
        }
        return sanitize(parsed)
    }

    private static func finiteFloat(_ v: Any?) -> Float? {
        guard let n = v as? NSNumber else { return nil }
        let f = n.floatValue
        return f.isFinite ? f : nil
    }

    private static func vecJson(_ v: MacVec3) -> [String: Any] {
        ["x": Double(v.x), "y": Double(v.y), "z": Double(v.z)]
    }

    private static func vecFromJson(_ v: Any?) -> MacVec3? {
        guard let o = v as? [String: Any],
              let x = finiteFloat(o["x"]),
              let y = finiteFloat(o["y"]),
              let z = finiteFloat(o["z"]) else { return nil }
        return MacVec3(x: x, y: y, z: z)
    }

    // MARK: Store (UserDefaults, app sandbox)

    /// v1 first; legacy fallback only when v1 absent/blank
    /// (Android loadCameraBookmarks).
    static func load(from defaults: UserDefaults = .standard)
        -> [MacCameraBookmark494] {
        let rawV1 = defaults.string(forKey: v1Key)
        if let rawV1, !rawV1.trimmingCharacters(
            in: .whitespacesAndNewlines).isEmpty {
            return decode(rawV1)
        }
        return decode(defaults.string(forKey: legacyKey))
    }

    /// Writes v1 and clears the legacy key so stale legacy
    /// data cannot resurrect (defect 3 fix).
    static func save(_ bookmarks: [MacCameraBookmark494],
                     to defaults: UserDefaults = .standard) {
        defaults.set(encode(bookmarks), forKey: v1Key)
        defaults.removeObject(forKey: legacyKey)
    }
}

// MARK: - Docked Photo Tools bookmarks panel (macOS)

struct MacCameraBookmarksView494: View {
    @State private var bookmarks: [MacCameraBookmark494] = []
    @State private var selection: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Camera Bookmarks").font(.headline)
                Spacer()
                Text("\(bookmarks.count)/\(MacCameraBookmark494Policy.maxSavedBookmarks)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if bookmarks.isEmpty {
                Text("No saved camera bookmarks yet.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                List(bookmarks, selection: $selection) { b in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(b.name)
                        Text("\(b.mode.label) · \(String(format: "%.1f", b.distance)) m · FOV \(String(format: "%.0f", b.fovDegrees))° · roll \(String(format: "%.0f", b.rollDegrees))°")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .contextMenu {
                        Button("Delete Bookmark", role: .destructive) {
                            delete(b)
                        }
                    }
                }
                .frame(minHeight: 90)
                .onDeleteCommand {
                    if let id = selection,
                       let b = bookmarks.first(where: { $0.id == id }) {
                        delete(b)
                    }
                }
            }
            // Live rig capture/apply waits on the base camera
            // seam (U-66); stored bookmarks above are real.
            Button("Save Current Camera") {}
                .disabled(true)
                .help("Waiting on the base camera seam (U-66)")
        }
        .onAppear {
            bookmarks = MacCameraBookmark494Policy.load()
        }
    }

    private func delete(_ b: MacCameraBookmark494) {
        bookmarks.removeAll { $0.id == b.id }
        MacCameraBookmark494Policy.save(bookmarks)
    }
}
