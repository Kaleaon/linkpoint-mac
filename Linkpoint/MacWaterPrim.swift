import Foundation

// MARK: - Killer Frost water prims, marker + description parser (cycle 85)
//
// A framework-free Swift mirror of the Android trunk's `WaterPrim.kt`
// (landed remote main `0fb524a8` as part of the render-decision commit;
// the marker/parser half itself is `d24b2cb3`, v2.0.0.53), grounded in
// the format doc `~/workspace/user/files/water-prims-format.md` (§1–§3).
// The render decision itself lives in `MacWaterPrimRender.swift`.
//
// macOS parameters (translation, never an iOS/Android copy):
// - The model is pure Swift with no `LinkpointBase` import: the base
//   supplies no water-prim surface yet (U-67 in flight; no base
//   `WaterPrimSettings` / `SimObject` face-0 feed exists for the shell
//   to read), so the shell carries its own value types and the
//   adapter (`MacWaterPrimSessionAdapter`) is the feed point the
//   future base supply plugs into. Shared behaviour still travels
//   via linkpoint-base when it lands there — this file ports the
//   trunk's pure logic, it does not re-decide the format.
// - Face-0 colour arrives as an RGBA `[Float]` (`faceZeroColor`),
//   not a base `TextureEntry`: FIRST XCODE BUILD must confirm the
//   bridge read (`entry.face(0)?.color`, trunk
//   `TextureEntry.kt:32-33`, RGBA 0..1) and wire it in the adapter.
// - The tracker is per live session (the adapter owns one); the
//   fetch itself (`RequestObjectPropertiesFamily`) is a base
//   session send and is NOT issued here — the adapter only reports
//   the `fetch` event, exactly like the trunk's tracker.
//
// No Xcode compile exists on this VM — Apple proof pending. No live
// session exists in the shell yet, so no live marked prim has been
// planned; the vectors (Apple goal `hidden_files/cycle74-macos-
// vectors.py`, Part M) mirror the trunk's `WaterPrimTest` + the
// render test's parameter-resolution vectors against this file.

// MARK: - Self-contained math (NOT MacVec3)
//
// mac-seed already has TWO top-level `struct MacVec3` definitions
// (`CameraPresets.swift:64` and `Poser.swift:108`) — a latent
// duplicate-definition first-Xcode-build failure (F85-1, recorded
// not fixed here). These water types are deliberately named
// `MacWater*` so this chunk adds no third claimant and stays
// compilable on its own.

/// A 3-vector of Floats. Mirrors core `Vec3` (`Math.kt:5-13`):
/// `+` / `-` / `* scalar`, `dot`, `cross`, `length`,
/// `normalized` (zero vector normalises to (0, 0, 1), as the core does).
struct MacWaterVec3: Equatable {
    var x: Float
    var y: Float
    var z: Float

    static let zero = MacWaterVec3(x: 0, y: 0, z: 0)

    static func + (a: MacWaterVec3, b: MacWaterVec3) -> MacWaterVec3 {
        MacWaterVec3(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z)
    }

    static func - (a: MacWaterVec3, b: MacWaterVec3) -> MacWaterVec3 {
        MacWaterVec3(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z)
    }

    static func * (a: MacWaterVec3, s: Float) -> MacWaterVec3 {
        MacWaterVec3(x: a.x * s, y: a.y * s, z: a.z * s)
    }

    func dot(_ o: MacWaterVec3) -> Float { x * o.x + y * o.y + z * o.z }

    func cross(_ o: MacWaterVec3) -> MacWaterVec3 {
        MacWaterVec3(x: y * o.z - z * o.y, y: z * o.x - x * o.z, z: x * o.y - y * o.x)
    }

    func length() -> Float { dot(self).squareRoot() }

    func normalized() -> MacWaterVec3 {
        let l = length()
        return l > 1e-12 ? self * (1 / l) : MacWaterVec3(x: 0, y: 0, z: 1)
    }
}

/// A unit quaternion. Mirrors core `Quat` (`Math.kt:16-44`):
/// Hamilton product, `rotate` (the `u × v` form), `inverse`
/// (conjugate), `IDENTITY`, `aroundZ`.
struct MacWaterQuat: Equatable {
    var x: Float
    var y: Float
    var z: Float
    var w: Float

    static let identity = MacWaterQuat(x: 0, y: 0, z: 0, w: 1)

    static func * (a: MacWaterQuat, b: MacWaterQuat) -> MacWaterQuat {
        MacWaterQuat(
            x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
            y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
            z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
            w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z
        )
    }

    func rotate(_ v: MacWaterVec3) -> MacWaterVec3 {
        let u = MacWaterVec3(x: x, y: y, z: z)
        let t = u.cross(v) * 2
        return v + t * w + u.cross(t)
    }

    func inverse() -> MacWaterQuat { MacWaterQuat(x: -x, y: -y, z: -z, w: w) }

    /// Rotation about the vertical (Z) axis by `angle` radians.
    static func aroundZ(_ angle: Float) -> MacWaterQuat {
        MacWaterQuat(x: 0, y: 0, z: sin(angle / 2), w: cos(angle / 2))
    }
}

// MARK: - Prim parameters

/// Parametric-prim shape parameters. Mirrors core `PrimParams`
/// (`Objects.kt:6-19`) with the trunk defaults verbatim:
/// line path (`0x10`), square profile (low nibble 1), full
/// path/profile, no shear/twist/taper/hollow. The defaults are
/// exactly the untortured box `MacWaterPrimRender.isUntorturedBox`
/// recognises — the trunk's `defaultBoxIsUntortured` test pins it.
struct MacWaterPrimParams: Equatable {
    /// 0x10 line, 0x20 circle, 0x30 alternating circle2.
    var pathCurve: Int = 0x10
    /// Low nibble: 0 circle, 1 square, 2 isosceles triangle,
    /// 3 equilateral, 4 right triangle, 5 half circle.
    /// High nibble: hole shape.
    var profileCurve: Int = 1
    var pathBegin: Float = 0
    var pathEnd: Float = 1
    var pathScaleX: Float = 1
    var pathScaleY: Float = 1
    var shearX: Float = 0
    var shearY: Float = 0
    var twist: Float = 0
    var twistBegin: Float = 0
    var radiusOffset: Float = 0
    var taperX: Float = 0
    var taperY: Float = 0
    var revolutions: Float = 1
    var skew: Float = 0
    var profileBegin: Float = 0
    var profileEnd: Float = 1
    var profileHollow: Float = 0
}

// MARK: - Settings types

/// What a displacer cuts: region water (`r`), water prims (`p`),
/// both (`rp`, default), or neither (`0`). Trunk `DisplacerCut`.
enum MacDisplacerCut: Equatable {
    case region
    case prims
    case both
    case none
}

/// Refraction mode (`R`): IOR (`i`) or simple (`s`).
/// Trunk `RefractionMode`.
enum MacRefractionMode: Equatable {
    case ior
    case simple
}

/// An RGB colour, each 0..1. Trunk `Rgb`.
struct MacWaterRgb: Equatable {
    var r: Float
    var g: Float
    var b: Float
}

/// Parsed water-prim description settings (format §3). Every
/// nullable field is "left out" — the renderer falls back to the
/// region's or parcel's EEP water for it. `isDisplacer` /
/// `displacerCut` are never null: `d` marks a displacer (not
/// water) and `x` defaults to `.both`. Trunk `WaterPrimSettings`.
struct MacWaterPrimSettings: Equatable {
    var isDisplacer: Bool = false
    var displacerCut: MacDisplacerCut = .both
    var wakeStrength: Float? = nil
    var underwaterFogModifier: Float? = nil
    var waveletNormalScale: [Float]? = nil
    var largeWaveDirection: [Float]? = nil
    var smallWaveDirection: [Float]? = nil
    var fresnel: [Float]? = nil
    var refractionAbove: Float? = nil
    var refractionBelow: Float? = nil
    var blurMultiplier: Float? = nil
    var normalMapId: UUID? = nil
    var refractionMode: MacRefractionMode? = nil
    var refractionDepth: Float? = nil
    var dispersion: Float? = nil
    var windSpeed: Float? = nil
    var windRotation: Float? = nil
    var turbulence: Float? = nil
    var timeScale: Float? = nil
    var caustics: Float? = nil
    var volumetricLighting: Bool? = nil
    var dynamicWaves: Bool? = nil
    var underwaterEffect: Bool? = nil
}

// MARK: - Marker, parser, colour/clarity

/// Killer Frost water prims (format doc §1–§3): the pure part —
/// marker detection, the description-token parser, the
/// colour/clarity formulas, and the per-appearance fetch tracker.
/// Trunk `WaterPrim`.
enum MacWaterPrim {
    /// BRAILLE PATTERN BLANK — the marker, exactly one of these
    /// as the hover text.
    static let marker: Character = "\u{2800}"

    /// The floor for clarity (format §2 / trunk `MIN_CLARITY`).
    static let minClarity: Float = 0.05

    /// True when `hoverText`, trimmed, is exactly one U+2800
    /// marker (format §1).
    static func isWaterMarker(_ hoverText: String?) -> Bool {
        guard let hoverText else { return false }
        let t = hoverText.trimmingCharacters(in: .whitespaces)
        return t.count == 1 && t.first == marker
    }

    /// Water colour = face 0 colour; clarity = face 0 alpha
    /// (format §2). Lower alpha means clearer water.
    /// `clarity = max((25 - 25*alpha) / 2, 0.05)`.
    static func clarityFromFaceAlpha(_ alpha: Float) -> Float {
        max((25 - 25 * min(max(alpha, 0), 1)) / 2, minClarity)
    }

    /// SL fog is `0.98^(distance*density)`; density from
    /// clarity (format §2): `-1 / (clarity * ln 0.98)`.
    static func fogDensityFromClarity(_ clarity: Float) -> Float {
        Float(-1.0 / (Double(max(clarity, minClarity)) * log(0.98)))
    }

    /// The surface is the faces whose normal points up in the
    /// prim's local frame (format §4): scaled normal z > 0.5.
    static func isSurfaceFace(_ scaledNormalZ: Float) -> Bool {
        scaledNormalZ > 0.5
    }

    /// Face 0 RGB, or white when the object has no texture entry
    /// yet. `faceZeroColor` is the face-0 RGBA array (0..1);
    /// a missing component reads as 1.
    static func faceZeroRgb(_ faceZeroColor: [Float]?) -> MacWaterRgb {
        MacWaterRgb(
            r: faceZeroColor?.indices.contains(0) == true ? faceZeroColor![0] : 1,
            g: faceZeroColor?.indices.contains(1) == true ? faceZeroColor![1] : 1,
            b: faceZeroColor?.indices.contains(2) == true ? faceZeroColor![2] : 1
        )
    }

    /// Face 0 alpha, or 1 (opaque — murkiest) when the object
    /// has no texture entry yet.
    static func faceZeroAlpha(_ faceZeroColor: [Float]?) -> Float {
        faceZeroColor?.indices.contains(3) == true ? faceZeroColor![3] : 1
    }

    /// Clarity straight from a live texture entry (face 0 alpha).
    static func clarityFromEntry(_ faceZeroColor: [Float]?) -> Float {
        clarityFromFaceAlpha(faceZeroAlpha(faceZeroColor))
    }

    /// Parse a water-prim description (format §3):
    /// space-separated tokens, each a one-letter key followed
    /// directly by its value (no `=`, no space between them);
    /// vectors comma-separated with no spaces; numbers use
    /// period decimals. Unknown tokens and bad values are
    /// ignored; values are clamped to the format's ranges; a
    /// setting left out is nil, meaning "follow the region's
    /// or parcel's EEP water". Old keys `c`/`f`/`t`/`q` were
    /// removed — colour and clarity now come from face 0 — and
    /// are ignored as unknown. An empty description means plain
    /// water (all nils, not a displacer). Later tokens win over
    /// earlier ones for the same key.
    static func parseDescription(_ description: String) -> MacWaterPrimSettings {
        var s = MacWaterPrimSettings()
        guard !description.trimmingCharacters(in: .whitespaces).isEmpty else { return s }
        for token in description.split(whereSeparator: { $0.isWhitespace }) {
            let token = String(token)
            if token.isEmpty { continue }
            if token == "d" { s.isDisplacer = true; continue }
            guard let key = token.first else { continue }
            let value = String(token.dropFirst())
            if value.isEmpty { continue }
            switch key {
            case "x":
                switch value {
                case "r": s.displacerCut = .region
                case "p": s.displacerCut = .prims
                case "rp": s.displacerCut = .both
                case "0": s.displacerCut = .none
                default: break // Bad value, ignored.
                }
            case "k":
                if let v = parseFloat(value) { s.wakeStrength = min(max(v, 0), 10) }
            case "u":
                if let v = parseFloat(value) { s.underwaterFogModifier = min(max(v, 0), 20) }
            case "n":
                if let v = parseVec3(value) { s.waveletNormalScale = v.map { min(max($0, 0), 10) } }
            case "w":
                if let v = parseVec2(value) { s.largeWaveDirection = v.map { min(max($0, -20), 20) } }
            case "v":
                if let v = parseVec2(value) { s.smallWaveDirection = v.map { min(max($0, -20), 20) } }
            case "r":
                if let v = parseVec2(value) { s.fresnel = v.map { min(max($0, 0), 1) } }
            case "a":
                if let v = parseFloat(value) { s.refractionAbove = min(max(v, 0), 3) }
            case "b":
                if let v = parseFloat(value) { s.refractionBelow = min(max(v, 0), 3) }
            case "l":
                if let v = parseFloat(value) { s.blurMultiplier = min(max(v, -0.5), 0.5) }
            case "m":
                if let v = parseUuid(value) { s.normalMapId = v }
            case "R":
                switch value {
                case "i": s.refractionMode = .ior
                case "s": s.refractionMode = .simple
                default: break
                }
            case "D":
                if let v = parseFloat(value) { s.refractionDepth = min(max(v, 0.1), 50) }
            case "P":
                if let v = parseFloat(value) { s.dispersion = min(max(v, 0), 1) }
            case "W":
                if let v = parseFloat(value) { s.windSpeed = min(max(v, 0.1), 50) }
            case "O":
                if let v = parseFloat(value) {
                    s.windRotation = ((v.truncatingRemainder(dividingBy: 360)) + 360)
                        .truncatingRemainder(dividingBy: 360)
                }
            case "T":
                if let v = parseFloat(value) { s.turbulence = min(max(v, 0), 1) }
            case "S":
                if let v = parseFloat(value) { s.timeScale = min(max(v, 0), 4) }
            case "C":
                if let v = parseFloat(value) { s.caustics = min(max(v, 0), 10) }
            case "V":
                if let v = parseBool01(value) { s.volumetricLighting = v }
            case "Y":
                if let v = parseBool01(value) { s.dynamicWaves = v }
            case "U":
                if let v = parseBool01(value) { s.underwaterEffect = v }
            default:
                break // Unknown keys (including the removed c/f/t/q) are ignored.
            }
        }
        return s
    }

    private static func parseFloat(_ value: String) -> Float? {
        guard let v = Float(value), v.isFinite else { return nil }
        return v
    }

    private static func parseVec2(_ value: String) -> [Float]? {
        let parts = value.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        var nums: [Float] = []
        for p in parts {
            guard let v = parseFloat(String(p)) else { return nil }
            nums.append(v)
        }
        return nums
    }

    private static func parseVec3(_ value: String) -> [Float]? {
        let parts = value.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var nums: [Float] = []
        for p in parts {
            guard let v = parseFloat(String(p)) else { return nil }
            nums.append(v)
        }
        return nums
    }

    private static func parseBool01(_ value: String) -> Bool? {
        switch value {
        case "0": return false
        case "1": return true
        default: return nil
        }
    }

    private static func parseUuid(_ value: String) -> UUID? {
        guard let u = UUID(uuidString: value),
              u != UUID(uuidString: "00000000-0000-0000-0000-000000000000") else { return nil }
        return u
    }
}

// MARK: - Fetch tracker

/// Which marked prims still need their description fetched
/// (format §1: viewers only re-read the description when the
/// marker appears). Pure state — the session owns the network
/// send. `note` fires `.fetch` once per marker appearance; the
/// session calls `markFetched` when the
/// `RequestObjectPropertiesFamily` actually goes out, so a batch
/// bound leaves the fetch pending for the next batch instead of
/// dropping it. Clearing the marker fires `.clear` so the
/// settings drop; a later re-appearance fetches again.
/// Trunk `WaterPrimTracker`.
final class MacWaterPrimTracker {
    enum Event: Equatable {
        case fetch(UUID)
        case clear(UUID)
        case none
    }

    private var marked = Set<UUID>()

    func note(objectId: UUID?, isMarker: Bool, isInWorld: Bool) -> Event {
        guard let id = objectId else { return .none }
        let markedNow = isMarker && isInWorld
        if markedNow {
            return marked.contains(id) ? .none : .fetch(id)
        } else {
            return marked.remove(id) != nil ? .clear(id) : .none
        }
    }

    /// The fetch for `objectId` went out — later batches must
    /// not re-offer it.
    func markFetched(_ objectId: UUID) {
        marked.insert(objectId)
    }

    func isMarked(_ objectId: UUID) -> Bool { marked.contains(objectId) }

    /// Drop specific departed ids O(k) without scanning the
    /// scene (cycle 443, Android PR66 `removeAll`).
    func removeAll(objectIds: Set<UUID>) {
        if objectIds.isEmpty { return }
        marked.subtract(objectIds)
    }

    /// Drop tracked ids for objects that left the region.
    func prune(knownIds: Set<UUID>) {
        marked = marked.intersection(knownIds)
    }

    func clear() {
        marked.removeAll()
    }

    var markedCount: Int { marked.count }
}
