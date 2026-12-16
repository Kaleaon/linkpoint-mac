import CoreGraphics
import Foundation
import Observation

// MARK: - Director — keyframed machinima camera (U-66, design §14) — macOS shell side
//
// The shared core owns the track model, the sampler, the pace model,
// the playback machine, the lock resolver, the RLVa gate hook, the
// recorder seam (frame clock), and the persistence format
// (linkpoint-base remote main `63b2ca34` "U-66 Director — keyframed
// machinima camera (CORE side)", local base-seed `de2298c`,
// `src/commonMain/kotlin/app/linkpoint/core/scene/Director.kt` +
// `DirectorSampler.kt` + `DirectorPlayback.kt` +
// `DirectorPersistence.kt` + `DirectorClock.kt` + `OrbitCamera.kt`,
// `ViewerSession.kt:572-578` + `:2526-2660`). This file mirrors that
// surface in pure Swift and owns only the macOS half: the timeline
// window's model (`DirectorView.swift`), per-account persistence
// (the D66.5 pattern — the shell owns the file, the core owns the
// format), the format-bars / rule-of-thirds geometry, the undo
// stack, and the recorder seam. The session adapter
// (`DirectorSessionAdapter.swift`) is the only file that talks to
// the framework; nothing here touches it, so this file compiles
// without it.
//
// macOS parameters: the Director UI is its own resizable desktop
// window (its own WindowGroup, opened from the Director menu,
// Ctrl+⌘+D) plus keyboard-first controls — Tab moves through the
// controls in order, Return applies a typed edit, Escape cancels
// an edit (or stops playback when nothing is being edited). No
// touch targets, no safe areas, no sheets for the main window — a
// resizable desktop window, like the camera window and the macro
// console. The iOS app has no menu bar and no separate Director
// window; its Director UI is a sheet instead. This window is a
// translation to macOS parameters, never a copy.
//
// Scope guards (D66.1–D66.24, landing record): a local camera tool
// — it never moves the avatar, never sends the track/playback state
// to the grid, never shows another avatar's name; recording is
// local capture only. U-72 (replay) is separate — the playback
// clock is reusable by it, not re-implemented here.
//
// What is NOT here (U-66's honest limits): the in-world path
// drawing and the free-camera / photo-window integration wait on
// the world view (M3); the lock's joint rest offset
// (`DirectorLockTarget.jointWorldOffset`, the skeleton chain) is
// NOT mirrored — no skeleton table exists in this shell, and the
// session's lock resolver owns it; the encoder does not exist in
// this shell (ffmpeg is user-supplied, never shipped — the
// recorder seam below is Apple platform capture only).

// MARK: - Roll-aware camera math (mirror of core Camera.kt:106-190)
//
// `MacCameraState.lookAt` (`CameraPresets.swift`) has no roll. The
// Director keeps "the full rotation with its roll" (D66.15), so the
// roll composition lives here as extensions on the camera types —
// `CameraPresets.swift` itself is untouched.

extension MacQuat {
    /// Rotation of [angle] radians about [axis] (the axis need not
    /// be unit length). Mirrors core `Quat.aroundAxis` (Math.kt:56).
    static func aroundAxis(_ axis: MacVec3, _ angle: Float) -> MacQuat {
        let a = axis.normalized()
        let s = sin(angle / 2)
        return MacQuat(x: a.x * s, y: a.y * s, z: a.z * s, w: cos(angle / 2))
    }

    /// Quaternion multiplication. Mirrors core `Quat.times`
    /// (Math.kt:18-24).
    static func * (a: MacQuat, b: MacQuat) -> MacQuat {
        MacQuat(
            x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
            y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
            z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
            w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z)
    }
}

/// The roll of a camera rotation around its view-forward axis, in
/// radians (D66.15): the angle between the world-up projected onto
/// the plane perpendicular to the forward direction and the
/// rotation's own up projected the same way. Positive = right-hand
/// rotation about the forward axis. Round-trips
/// `MacCameraState.lookAt(eye:target:roll:)` for non-vertical
/// views. Mirrors core `rollOf` (Camera.kt:176-190).
func macRollOf(_ rotation: MacQuat) -> Float {
    let forward = rotation.rotate(MacVec3(x: 1, y: 0, z: 0)).normalized()
    let up = rotation.rotate(MacVec3(x: 0, y: 0, z: 1))
    let worldUp: MacVec3 = abs(forward.z) > 0.999 ? MacVec3(x: 0, y: 1, z: 0) : MacVec3(x: 0, y: 0, z: 1)
    let ref = (worldUp - forward * forward.dot(worldUp)).normalized()
    let measured = (up - forward * forward.dot(up)).normalized()
    let cross = ref.cross(measured)
    return atan2(cross.dot(forward), ref.dot(measured))
}

extension MacCameraState {
    /// The zero-roll look-at with [rollRadians] composed onto it:
    /// a roll quaternion about the view forward axis, applied
    /// after the look-at. Roll 0 reproduces `lookAt` exactly. The
    /// roll never changes the forward direction. Mirrors core
    /// `CameraState.lookAt(eye:target:roll:)` (Camera.kt:140-153).
    static func lookAt(eye: MacVec3, target: MacVec3, rollRadians: Float) -> MacQuat {
        let base = lookAt(eye: eye, target: target)
        if rollRadians == 0 { return base }
        let forward = base.rotate(MacVec3(x: 1, y: 0, z: 0))
        return MacQuat.aroundAxis(forward, rollRadians) * base
    }

    /// Returns this state with [rollRadians] composed onto its
    /// rotation: the view turns around its own forward axis;
    /// position, focus and fov are unchanged. Mirrors core
    /// `CameraState.withRoll` (Camera.kt:156-164).
    func withRoll(_ rollRadians: Float) -> MacCameraState {
        if rollRadians == 0 { return self }
        let forward = rotation.rotate(MacVec3(x: 1, y: 0, z: 0))
        return MacCameraState(
            position: position,
            rotation: MacQuat.aroundAxis(forward, rollRadians) * rotation,
            focus: focus,
            fovRadians: fovRadians,
            mode: mode)
    }

    /// This state's roll around its view-forward axis, in radians
    /// (0 for a zero-roll look-at). Mirrors core
    /// `CameraState.rollRadians` (Camera.kt:167).
    func rollRadians() -> Float { macRollOf(rotation) }
}

// MARK: - The track model (mirror of core Director.kt)

/// Path interpolation between keyframes. Mirrors core
/// `DirectorCurve` (Director.kt).
enum MacDirectorCurve: Equatable {
    /// Catmull-Rom on the timeline's own spacing (default).
    case catmullRom
    /// Straight lines between keyframes.
    case straight
}

/// Picture formats. The aspect ratio is the stored value; bar
/// geometry is the shell's (`MacDirectorFormatBars`). Mirrors core
/// `DirectorFormat` (Director.kt).
enum MacDirectorFormat: Equatable, CaseIterable {
    case sixteenNine
    case oneEightFive
    case twoOne
    case twoThreeNine
    case fourThree
    case oneOne
    case nineSixteen

    /// The format label as the core stores it (`picture_format`).
    var label: String {
        switch self {
        case .sixteenNine: return "16:9"
        case .oneEightFive: return "1.85:1"
        case .twoOne: return "2:1"
        case .twoThreeNine: return "2.39:1"
        case .fourThree: return "4:3"
        case .oneOne: return "1:1"
        case .nineSixteen: return "9:16"
        }
    }

    /// The stored aspect ratio (width / height).
    var aspect: Double {
        switch self {
        case .sixteenNine: return 16.0 / 9.0
        case .oneEightFive: return 1.85
        case .twoOne: return 2.0
        case .twoThreeNine: return 2.39
        case .fourThree: return 4.0 / 3.0
        case .oneOne: return 1.0
        case .nineSixteen: return 9.0 / 16.0
        }
    }

    static func from(label: String) -> MacDirectorFormat? {
        allCases.first { $0.label == label }
    }
}

/// A lock target's joint. Bone names pinned from core
/// `AvatarSkeleton`. Mirrors core `DirectorJoint` (Director.kt).
enum MacDirectorJoint: Equatable {
    case head
    case neck
    case chest
    case pelvis
    case handLeft
    case handRight

    var label: String {
        switch self {
        case .head: return "head"
        case .neck: return "neck"
        case .chest: return "chest"
        case .pelvis: return "pelvis"
        case .handLeft: return "hand_left"
        case .handRight: return "hand_right"
        }
    }

    var boneName: String {
        switch self {
        case .head: return "mHead"
        case .neck: return "mNeck"
        case .chest: return "mChest"
        case .pelvis: return "mPelvis"
        case .handLeft: return "mWristLeft"
        case .handRight: return "mWristRight"
        }
    }

    static func from(label: String) -> MacDirectorJoint? {
        switch label {
        case "head": return .head
        case "neck": return .neck
        case "chest": return .chest
        case "pelvis": return .pelvis
        case "hand_left": return .handLeft
        case "hand_right": return .handRight
        default: return nil
        }
    }
}

/// Where the track's lens focuses. Mirrors core
/// `DirectorFocusMode` (Director.kt).
enum MacDirectorFocusMode: Equatable {
    /// Focus follows the active lock target (falls back to the
    /// lens focus distance with no lock).
    case lockTarget
    /// Focus at a fixed distance in metres.
    case distance
}

/// The track's lens (D66.3): the Director's own lens extends U-53's
/// PhotoTools, it does not duplicate it. Aperture is
/// `DepthOfFieldSettings.maxApertureDiameter`; focus distance is
/// `DepthOfFieldSettings.focusDistance`. Null = shell default in
/// both cases (the PhotoTools convention) — no number is invented
/// here. Mirrors core `DirectorLens` (Director.kt).
struct MacDirectorLens: Equatable {
    var aperture: Float? = nil
    var focusMode: MacDirectorFocusMode = .lockTarget
    var focusDistance: Float? = nil
}

/// Isolation mode. M3-gated — the core carries it for round-trip,
/// never applies it. Mirrors core `DirectorIsolationMode`.
enum MacDirectorIsolationMode: Equatable {
    case everything
    case selfOnly
    case chosen
}

/// The isolation background. Mirrors core `DirectorBackground`.
enum MacDirectorBackground: Equatable {
    case live
    case flat
}

/// Isolation, stored in the track for round-trip: everything, our
/// avatar alone, or chosen avatars/objects, on a live or flat
/// background with a key color (green first). Targets are UUID
/// strings, never names. Application is the M3 renderer's, not the
/// core's and not this shell's. Mirrors core `DirectorIsolation`
/// (Director.kt).
struct MacDirectorIsolation: Equatable {
    var mode: MacDirectorIsolationMode = .everything
    var targets: [String] = []
    var background: MacDirectorBackground = .live
    var keyColor: String = "#00FF00"
}

/// A lock target: a joint of our avatar or another, or an object,
/// taken from the camera's focus. A worn body counts as its wearer
/// (resolved by the session, not by a name lookup). No name is ever
/// shown for the target. Mirrors core `DirectorLockTarget`
/// (Director.kt).
struct MacDirectorLockTarget: Equatable {
    enum Kind: Equatable {
        case avatar
        case object
    }

    var kind: Kind
    var id: String
    /// The joint, avatar targets only; null for objects.
    var joint: MacDirectorJoint? = nil

    /// Well-formed: an avatar target carries a joint, an object
    /// target carries none.
    func isWellFormed() -> Bool {
        switch kind {
        case .avatar: return joint != nil
        case .object: return joint == nil
        }
    }
}

// MARK: - Camera spec (mirror of core CmdLine.CameraSpec)
//
// The U-65 CmdLine `pos|focus|roll` spec (D66.16): `x,y,z|x,y,z|roll`
// — the capture operation shared with `cpcampos` / `pstcampos`.
// The macOS CmdLine mirror (`CmdLine.swift`) carries the command
// words but no spec parser, so the parse/format pair lives here,
// pinned to core `CmdLine.parseCameraSpec` / `formatCameraSpec`
// (CmdLine.kt:205-240). Floats format the core's way: the decimal
// string with a trailing ".0" dropped ("1", not "1.0").

struct MacCameraSpec: Equatable {
    var position: MacVec3
    var focus: MacVec3
    var roll: Float

    /// Parses `x,y,z|x,y,z|roll`. Nil when malformed (wrong part
    /// count, wrong component count, unparseable number).
    static func parse(_ spec: String) -> MacCameraSpec? {
        let parts = spec.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        func vec(_ s: Substring) -> MacVec3? {
            let p = s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard p.count == 3,
                  let x = Float(p[0]), let y = Float(p[1]), let z = Float(p[2]) else {
                return nil
            }
            return MacVec3(x: x, y: y, z: z)
        }
        guard let position = vec(parts[0]), let focus = vec(parts[1]),
              let roll = Float(parts[2].trimmingCharacters(in: .whitespaces)) else {
            return nil
        }
        return MacCameraSpec(position: position, focus: focus, roll: roll)
    }

    /// Formats as `x,y,z|x,y,z|roll` (the core's `formatCameraSpec`).
    func formatted() -> String {
        func fmt(_ v: MacVec3) -> String {
            "\(macFormatFloat(v.x)),\(macFormatFloat(v.y)),\(macFormatFloat(v.z))"
        }
        return "\(fmt(position))|\(fmt(focus))|\(macFormatFloat(roll))"
    }
}

/// The core's float formatting (`CmdLine.formatFloat`): the decimal
/// string with a trailing ".0" dropped.
func macFormatFloat(_ v: Float) -> String {
    let s = String(v)
    return s.hasSuffix(".0") ? String(s.dropLast(2)) : s
}

// MARK: - Keyframe

/// One keyframe: the view at [timeSeconds] — position (GLOBAL),
/// full rotation WITH roll, view angle. [durationSeconds] is the
/// time from this keyframe to the next (the LAST keyframe's duration
/// is ignored — no following segment); [stop] makes the camera hold
/// here until the user resumes; [lock] is the optional per-keyframe
/// lock target. Mirrors core `DirectorKeyframe` (Director.kt).
struct MacDirectorKeyframe: Equatable {
    /// Shell-assigned stable id; generated when the shell creates one.
    var id: String = UUID().uuidString
    var timeSeconds: Double
    var position: MacVec3
    var rotation: MacQuat
    var fovRadians: Float = MacCameraPreset.defaultFovRadians
    var durationSeconds: Double = MacDirectorKeyframe.defaultSegmentSeconds
    var stop: Bool = false
    var lock: MacDirectorLockTarget? = nil

    /// The view-forward direction (+X through the rotation).
    func forward() -> MacVec3 { rotation.rotate(MacVec3(x: 1, y: 0, z: 0)) }

    /// The focus point at [focusDistance] metres along the view.
    func focusAt(_ focusDistance: Float) -> MacVec3 {
        position + forward() * focusDistance
    }

    /// The keyframe as a U-65 CmdLine `pos|focus|roll` spec (D66.16,
    /// F368.5): the capture operation shared with `cpcampos` /
    /// `pstcampos`. The focus is the view at [focusDistance]; the
    /// roll is the keyframe rotation's roll around the view axis.
    func toCameraSpec(focusDistance: Float) -> String {
        MacCameraSpec(
            position: position,
            focus: focusAt(focusDistance),
            roll: macRollOf(rotation)).formatted()
    }

    /// Keyframes added in a row are 3 s apart.
    static let defaultSegmentSeconds: Double = 3.0

    /// Captures the current view: position, full rotation with roll,
    /// view angle. Mirrors core `DirectorKeyframe.fromCameraState`.
    static func fromCameraState(
        _ state: MacCameraState, timeSeconds: Double,
        durationSeconds: Double = defaultSegmentSeconds
    ) -> MacDirectorKeyframe {
        MacDirectorKeyframe(
            timeSeconds: timeSeconds,
            position: state.position,
            rotation: state.rotation,
            fovRadians: state.fovRadians,
            durationSeconds: durationSeconds)
    }

    /// Parses a U-65 CmdLine `pos|focus|roll` spec into a keyframe
    /// (D66.16): position + focus give the view direction, the roll
    /// composes onto it; the view angle is the caller's (the spec
    /// carries no fov). Nil when the spec is malformed. Mirrors core
    /// `DirectorKeyframe.fromCameraSpec`.
    static func fromCameraSpec(
        _ spec: MacCameraSpec, timeSeconds: Double,
        durationSeconds: Double = defaultSegmentSeconds,
        fovRadians: Float = MacCameraPreset.defaultFovRadians
    ) -> MacDirectorKeyframe? {
        MacDirectorKeyframe(
            timeSeconds: timeSeconds,
            position: spec.position,
            rotation: MacCameraState.lookAt(
                eye: spec.position, target: spec.focus, rollRadians: spec.roll),
            fovRadians: fovRadians,
            durationSeconds: durationSeconds)
    }
}

// MARK: - Track

/// A Director track: the saved sequence. Keyframes are ordered by
/// time ascending; the first is always at 0. Positions are GLOBAL
/// (D66.1). Mirrors core `DirectorTrack` (Director.kt).
struct MacDirectorTrack: Equatable {
    var name: String
    var keyframes: [MacDirectorKeyframe] = []
    var curve: MacDirectorCurve = .catmullRom
    var evenSpeed: Bool = false
    /// Ease the time parameter on the first/last segment (default
    /// OFF — no source pins a default).
    var smoothStartEnd: Bool = false
    var format: MacDirectorFormat = .sixteenNine
    var lens: MacDirectorLens = MacDirectorLens()
    var isolation: MacDirectorIsolation = MacDirectorIsolation()

    /// Number of segments (keyframe pairs); 0 for an empty or
    /// single-keyframe track.
    func segmentCount() -> Int { max(0, keyframes.count - 1) }

    /// Total duration: the sum of the traversal durations of all
    /// segments (D66.12). The last keyframe's duration is ignored
    /// (no following segment); an indefinite stop hold adds
    /// nothing — it is not a duration.
    func totalDuration() -> Double {
        keyframes.dropLast().reduce(0.0) { $0 + $1.durationSeconds }
    }

    /// True when the segment starting at keyframe [index] is held:
    /// the camera stops on its keyframe.
    func isStopSegment(_ index: Int) -> Bool {
        index >= 0 && index < keyframes.count && keyframes[index].stop
    }

    /// The path length of segment [index] (sampled polyline; exact
    /// for straight lines).
    func segmentLength(_ index: Int) -> Double {
        MacDirectorSampler.segmentLength(self, index)
    }

    /// The segment's mean speed: length ÷ duration (0 when the
    /// duration is 0).
    func meanSpeed(_ index: Int) -> Double {
        guard index >= 0 && index < segmentCount() else { return 0.0 }
        let d = keyframes[index].durationSeconds
        return d > 0.0 ? segmentLength(index) / d : 0.0
    }

    /// D66.23 — the duration/time invariant: a segment's duration IS
    /// the time to the next keyframe. Times re-derived from durations
    /// (cumulative from 0 — pace edits that rewrite durations).
    private func timesFromDurations(_ kfs: [MacDirectorKeyframe]) -> [MacDirectorKeyframe] {
        var t = 0.0
        return kfs.enumerated().map { (i, kf) in
            var out = kf
            out.timeSeconds = t
            if i < kfs.count - 1 { t += kf.durationSeconds }
            return out
        }
    }

    /// Durations re-derived from times (edits that move keyframes).
    private func durationsFromTimes(_ kfs: [MacDirectorKeyframe]) -> [MacDirectorKeyframe] {
        kfs.enumerated().map { (i, kf) in
            var out = kf
            if i < kfs.count - 1 {
                out.durationSeconds = kfs[i + 1].timeSeconds - kf.timeSeconds
            }
            return out
        }
    }

    /// Validation (the shell enforces the same rules at publish —
    /// the core returns LP_INVALID_ARGUMENT on a malformed track).
    /// Empty is legal (an empty track plays nothing). Returns every
    /// error found, in check order. Mirrors core `validate`.
    func validate() -> [String] {
        var errors: [String] = []
        if name.trimmingCharacters(in: .whitespaces).isEmpty { errors.append("track name is blank") }
        if keyframes.isEmpty { return errors }
        if keyframes.first!.timeSeconds != 0.0 { errors.append("first keyframe must be at 0") }
        for i in keyframes.indices {
            let kf = keyframes[i]
            if i > 0 && kf.timeSeconds <= keyframes[i - 1].timeSeconds {
                errors.append("keyframe \(i) time \(kf.timeSeconds) is not after \(keyframes[i - 1].timeSeconds)")
            }
            if i < keyframes.count - 1 && kf.durationSeconds <= 0.0 {
                errors.append("keyframe \(i) duration \(kf.durationSeconds) must be > 0")
            }
            // D66.23: a segment's duration IS the time to the next
            // keyframe — a disagreement makes the track incoherent.
            if i < keyframes.count - 1 {
                let gap = keyframes[i + 1].timeSeconds - kf.timeSeconds
                if abs(kf.durationSeconds - gap) > 1e-6 {
                    errors.append("keyframe \(i) duration \(kf.durationSeconds) does not match the time to the next keyframe \(gap)")
                }
            }
            if kf.fovRadians < MacDirectorTrack.minFovRadians || kf.fovRadians > MacDirectorTrack.maxFovRadians {
                errors.append("keyframe \(i) fov \(kf.fovRadians) outside 30..120 degrees")
            }
            if !kf.position.x.isFinite || !kf.position.y.isFinite || !kf.position.z.isFinite {
                errors.append("keyframe \(i) position is not finite")
            }
            if !kf.rotation.x.isFinite || !kf.rotation.y.isFinite || !kf.rotation.z.isFinite || !kf.rotation.w.isFinite {
                errors.append("keyframe \(i) rotation is not finite")
            }
            let len = kf.rotation.x * kf.rotation.x + kf.rotation.y * kf.rotation.y
                + kf.rotation.z * kf.rotation.z + kf.rotation.w * kf.rotation.w
            if len < 0.999 || len > 1.001 {
                errors.append("keyframe \(i) rotation is not a unit quaternion")
            }
            if let lock = kf.lock, !lock.isWellFormed() {
                errors.append("keyframe \(i) lock is malformed")
            }
        }
        return errors
    }

    /// True when [validate] finds nothing.
    func isValid() -> Bool { validate().isEmpty }

    /// Sets segment [index]'s duration to [seconds] and moves all
    /// LATER keyframes with it (times [0,3,6,9], kf2 duration 3 → 5
    /// s, later keyframes become [0,3,8,11]). No-op outside
    /// 0..<segmentCount or for seconds ≤ 0.
    func withSegmentDuration(_ index: Int, _ seconds: Double) -> MacDirectorTrack {
        guard index >= 0 && index < segmentCount(), seconds > 0.0 else { return self }
        let delta = seconds - keyframes[index].durationSeconds
        if delta == 0.0 { return self }
        var out = self
        out.keyframes = keyframes.enumerated().map { (i, kf) in
            var next = kf
            if i == index {
                next.durationSeconds = seconds
            } else if i > index {
                next.timeSeconds = kf.timeSeconds + delta
            }
            return next
        }
        return out
    }

    /// Stretches the total duration to [seconds], every segment
    /// alike (9 s → 18 s makes each 3 s segment 6 s). No-op for
    /// seconds ≤ 0 or a zero total duration. D66.23: the times move
    /// with the durations.
    func withTotalDuration(_ seconds: Double) -> MacDirectorTrack {
        let total = totalDuration()
        guard seconds > 0.0, total > 0.0 else { return self }
        let factor = seconds / total
        let scaled = keyframes.enumerated().map { (i, kf) in
            var next = kf
            if i < keyframes.count - 1 { next.durationSeconds = kf.durationSeconds * factor }
            return next
        }
        var out = self
        out.keyframes = timesFromDurations(scaled)
        return out
    }

    /// Even speed: the whole path at one speed — total length ÷
    /// total duration — rewriting every segment duration. Turning
    /// it OFF leaves the durations as they are (the pre-even
    /// durations are a shell undo step). Zero-length segments keep
    /// their duration (no speed is definable for them). D66.23:
    /// the times move with the durations.
    func withEvenSpeed(_ enabled: Bool) -> MacDirectorTrack {
        var out = self
        out.evenSpeed = enabled
        guard enabled, segmentCount() > 0 else { return out }
        let total = totalDuration()
        guard total > 0.0 else { return out }
        let length = (0..<segmentCount()).reduce(0.0) { $0 + segmentLength($1) }
        guard length > 0.0 else { return out }
        let speed = length / total
        let even = keyframes.enumerated().map { (i, kf) in
            var next = kf
            if i < keyframes.count - 1 {
                let segLen = segmentLength(i)
                if segLen > 0.0 { next.durationSeconds = segLen / speed }
            }
            return next
        }
        out.keyframes = timesFromDurations(even)
        return out
    }

    /// Moves keyframe [index] to [seconds] (D66.20 — the decided
    /// reading of the spec's ambiguous "editing time moves later
    /// keyframes with it": the drag clamp "never past a neighbour"
    /// only makes sense when the neighbours stay put). The keyframe
    /// moves only; the two adjacent segment durations adjust
    /// (preceding grows, following shrinks by the same delta);
    /// later keyframes do NOT move. Only a SEGMENT DURATION edit
    /// moves the tail. The first keyframe stays at 0; a move is
    /// clamped to (previous time, next time).
    func withKeyframeTime(_ index: Int, _ seconds: Double) -> MacDirectorTrack {
        guard index >= 0 && index < keyframes.count, index != 0 else { return self }
        let prev = keyframes[index - 1].timeSeconds
        let next = index + 1 < keyframes.count ? keyframes[index + 1].timeSeconds : nil
        let clamped = min(max(seconds, prev + 1e-6), next.map { $0 - 1e-6 } ?? Double.greatestFiniteMagnitude)
        let old = keyframes[index].timeSeconds
        guard clamped != old else { return self }
        var out = self
        out.keyframes = keyframes.enumerated().map { (i, kf) in
            var nextKf = kf
            if i == index - 1 {
                nextKf.durationSeconds = clamped - prev
            } else if i == index {
                nextKf.timeSeconds = clamped
                if let n = next { nextKf.durationSeconds = n - clamped }
            }
            return nextKf
        }
        return out
    }

    /// Replaces the keyframe with [keyframe]'s id (durations
    /// re-derived from times — D66.23 — when the replacement moves
    /// it).
    func withKeyframe(_ keyframe: MacDirectorKeyframe) -> MacDirectorTrack {
        guard let idx = keyframes.firstIndex(where: { $0.id == keyframe.id }) else { return self }
        var replaced = keyframes
        replaced[idx] = keyframe
        var out = self
        out.keyframes = durationsFromTimes(replaced)
        return out
    }

    /// Adds a keyframe at [atSeconds], or at the keyframe's own time
    /// when it is set (> 0), or 3 s after the last (row-add spacing)
    /// when neither is given (D66.24 — the keyframe's own time is
    /// the playhead capture; silently re-timing a capture to the end
    /// duplicated the last keyframe's time and failed validation).
    /// D66.23: inserting between two keyframes splits their segment
    /// — the two adjacent durations become the two new time gaps.
    func addKeyframe(_ keyframe: MacDirectorKeyframe, atSeconds: Double? = nil) -> MacDirectorTrack {
        let t: Double
        if let at = atSeconds {
            t = at
        } else if keyframe.timeSeconds > 0.0 {
            t = keyframe.timeSeconds
        } else if let last = keyframes.last {
            t = last.timeSeconds + last.durationSeconds
        } else {
            t = 0.0
        }
        var placed = keyframe
        placed.timeSeconds = t
        let all = (keyframes + [placed]).sorted { $0.timeSeconds < $1.timeSeconds }
        var out = self
        out.keyframes = durationsFromTimes(all)
        return out
    }

    /// Deletes the keyframe with [id]; deleting the first moves time
    /// 0 to the next keyframe. D66.23: deleting a middle keyframe
    /// merges its two segments — the predecessor's duration becomes
    /// the merged gap.
    func withoutKeyframe(_ id: String) -> MacDirectorTrack {
        let remaining = keyframes.filter { $0.id != id }
        guard remaining.count != keyframes.count else { return self }
        var shifted = remaining
        if !remaining.isEmpty, keyframes.first?.id == id {
            let delta = remaining.first!.timeSeconds
            shifted = remaining.map { kf in
                var next = kf
                next.timeSeconds = kf.timeSeconds - delta
                return next
            }
        }
        var out = self
        out.keyframes = durationsFromTimes(shifted)
        return out
    }

    /// View angle range: the window's 30°–120° slider.
    static let minFovRadians: Float = Float(30.0 * Double.pi / 180.0)
    static let maxFovRadians: Float = Float(120.0 * Double.pi / 180.0)
}

// MARK: - Sampler (mirror of core DirectorSampler.kt)

/// One sampled view: the camera state of record at a track time.
struct MacDirectorFrame: Equatable {
    var position: MacVec3
    var rotation: MacQuat
    /// The focus point (lock target when locked, else position +
    /// forward × resolved focus distance).
    var focus: MacVec3
    var fovRadians: Float
    /// The resolved focus distance in metres (lock-target distance
    /// when locked, else the lens value).
    var focusDistance: Float?
    /// The lock target active at this frame, if any.
    var lock: MacDirectorLockTarget?
    /// The camera state this frame publishes (mode Flycam — a free
    /// path camera, D66.21).
    var cameraState: MacCameraState
}

/// The Director sampler: pure Catmull-Rom on the timeline's own
/// spacing, plus the straight-line option. Per-segment parameter u =
/// (t − t0)/(t1 − t0) with the uniform CR formula on segment-local u
/// (D66.11 — whether Aurora weights tangents by segment duration is
/// unverified, G-U66-5; the uniform form is the pinned default).
/// Rotation is nlerp between the segment's keyframe rotations at the
/// same u. With `smoothStartEnd` the time parameter is eased
/// (smoothstep) on the first/last segment only. The sampler is pure
/// time → frame: stop holds live in the playback machine, which maps
/// wall time to track time and pauses at stops. Mirrors core
/// `DirectorSampler` (DirectorSampler.kt).
enum MacDirectorSampler {
    /// Samples [track] at [timeSeconds] (clamped to [0,
    /// totalDuration]). The [resolveLock] closure resolves a lock
    /// target to its current global position, or nil when gone.
    static func sampleAt(
        _ track: MacDirectorTrack, _ timeSeconds: Double,
        resolveLock: (MacDirectorLockTarget) -> MacVec3? = { _ in nil }
    ) -> MacDirectorFrame? {
        let kfs = track.keyframes
        guard !kfs.isEmpty else { return nil }
        if kfs.count == 1 {
            let kf = kfs[0]
            return frameAt(track, kf, kf.rotation, kf.fovRadians, resolveLock)
        }
        let total = track.totalDuration()
        let t = min(max(timeSeconds, 0.0), total)
        // The segment containing t (the last segment at exactly total).
        var seg = 0
        while seg < track.segmentCount() - 1 && t >= kfs[seg + 1].timeSeconds { seg += 1 }
        let k0 = kfs[seg]
        let k1 = kfs[seg + 1]
        let span = k1.timeSeconds - k0.timeSeconds
        var u = span > 0.0 ? (t - k0.timeSeconds) / span : 0.0
        if track.smoothStartEnd && (seg == 0 || seg == track.segmentCount() - 1) {
            u = smoothstep(u)
        }
        let position: MacVec3
        switch track.curve {
        case .straight:
            position = lerpVec(k0.position, k1.position, Float(u))
        case .catmullRom:
            let p0 = seg - 1 >= 0 ? kfs[seg - 1].position : k0.position
            let p3 = seg + 2 < kfs.count ? kfs[seg + 2].position : k1.position
            position = catmullRom(p0, k0.position, k1.position, p3, Float(u))
        }
        let rotation = nlerp(k0.rotation, k1.rotation, Float(u))
        let fov = k0.fovRadians + (k1.fovRadians - k0.fovRadians) * Float(u)
        let sampled = MacDirectorKeyframe(
            timeSeconds: t, position: position, rotation: rotation,
            fovRadians: fov, durationSeconds: 0.0, lock: k0.lock)
        return frameAt(track, sampled, rotation, fov, resolveLock)
    }

    /// The path length of segment [index] (sampled polyline, 16
    /// steps; exact for straight lines — the polyline collapses to
    /// the chord).
    static func segmentLength(_ track: MacDirectorTrack, _ index: Int) -> Double {
        guard index >= 0 && index < track.segmentCount() else { return 0.0 }
        let kfs = track.keyframes
        let k0 = kfs[index]
        let k1 = kfs[index + 1]
        let steps = 16
        var length = 0.0
        var prev = k0.position
        for s in 1...steps {
            let u = Float(s) / Float(steps)
            let p: MacVec3
            switch track.curve {
            case .straight:
                p = lerpVec(k0.position, k1.position, u)
            case .catmullRom:
                let p0 = index - 1 >= 0 ? kfs[index - 1].position : k0.position
                let p3 = index + 2 < kfs.count ? kfs[index + 2].position : k1.position
                p = catmullRom(p0, k0.position, k1.position, p3, u)
            }
            length += Double((p - prev).length())
            prev = p
        }
        return length
    }

    /// The standard uniform Catmull-Rom point at [u] in [0, 1]
    /// through P1 → P2 with neighbours P0, P3:
    /// 0.5 × [(2P1) + (−P0+P2)u + (2P0−5P1+4P2−P3)u² +
    /// (−P0+3P1−3P2+P3)u³].
    static func catmullRom(_ p0: MacVec3, _ p1: MacVec3, _ p2: MacVec3, _ p3: MacVec3, _ u: Float) -> MacVec3 {
        let u2 = u * u
        let u3 = u2 * u
        return MacVec3(
            x: 0.5 * ((2 * p1.x) + (-p0.x + p2.x) * u + (2 * p0.x - 5 * p1.x + 4 * p2.x - p3.x) * u2 + (-p0.x + 3 * p1.x - 3 * p2.x + p3.x) * u3),
            y: 0.5 * ((2 * p1.y) + (-p0.y + p2.y) * u + (2 * p0.y - 5 * p1.y + 4 * p2.y - p3.y) * u2 + (-p0.y + 3 * p1.y - 3 * p2.y + p3.y) * u3),
            z: 0.5 * ((2 * p1.z) + (-p0.z + p2.z) * u + (2 * p0.z - 5 * p1.z + 4 * p2.z - p3.z) * u2 + (-p0.z + 3 * p1.z - 3 * p2.z + p3.z) * u3))
    }

    /// Normalized lerp between unit quaternions (antipodal-safe:
    /// the short way round). Mirrors core `DirectorSampler.nlerp`.
    static func nlerp(_ a: MacQuat, _ b: MacQuat, _ t: Float) -> MacQuat {
        let dot = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w
        let bb = dot < 0 ? MacQuat(x: -b.x, y: -b.y, z: -b.z, w: -b.w) : b
        let x = a.x + (bb.x - a.x) * t
        let y = a.y + (bb.y - a.y) * t
        let z = a.z + (bb.z - a.z) * t
        let w = a.w + (bb.w - a.w) * t
        let len = sqrt(x * x + y * y + z * z + w * w)
        return len > 1e-6 ? MacQuat(x: x / len, y: y / len, z: z / len, w: w / len) : a
    }

    private static func lerpVec(_ a: MacVec3, _ b: MacVec3, _ t: Float) -> MacVec3 {
        MacVec3(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t, z: a.z + (b.z - a.z) * t)
    }

    private static func smoothstep(_ u: Double) -> Double {
        let c = min(max(u, 0.0), 1.0)
        return c * c * (3.0 - 2.0 * c)
    }

    /// Builds the frame for a sampled keyframe view: the focus is
    /// the lock target's position when locked (D66.13), else
    /// position + forward × resolved focus distance (the lens value;
    /// null = shell default, carried through unresolved).
    private static func frameAt(
        _ track: MacDirectorTrack, _ kf: MacDirectorKeyframe,
        _ rotation: MacQuat, _ fovRadians: Float,
        _ resolveLock: (MacDirectorLockTarget) -> MacVec3?
    ) -> MacDirectorFrame {
        let lock = kf.lock
        let lockPos: MacVec3? = lock.flatMap { resolveLock($0) }
        let focus: MacVec3
        let focusDistance: Float?
        if let lock = lock, let lockPos = lockPos {
            focus = lockPos
            focusDistance = (lockPos - kf.position).length()
        } else {
            let d = track.lens.focusDistance
            let forward = kf.rotation.rotate(MacVec3(x: 1, y: 0, z: 0))
            if let d = d {
                focus = kf.position + forward * d
            } else {
                focus = kf.position + forward * MacDirectorSampler.defaultFocusDistanceMetres
            }
            focusDistance = d
        }
        return MacDirectorFrame(
            position: kf.position,
            rotation: rotation,
            focus: focus,
            fovRadians: fovRadians,
            focusDistance: focusDistance,
            lock: lockPos != nil ? lock : nil,
            cameraState: MacCameraState(
                position: kf.position, rotation: rotation, focus: focus,
                fovRadians: fovRadians, mode: .flycam))
    }

    /// Focus distance used when the track lens carries none (shell
    /// default unresolved in core).
    static let defaultFocusDistanceMetres: Float = 10
}

// MARK: - Playback clock (mirror of core DirectorClock.kt)

/// The wall clock the playback machine runs on. U-72's recorder
/// reuses this same clock — it must not re-implement pace/lock.
/// Mirrors core `DirectorClock` (DirectorClock.kt).
protocol MacDirectorClock {
    func nowMs() -> Int64
}

/// The real wall clock.
struct MacSystemDirectorClock: MacDirectorClock {
    func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
}

/// A controllable clock for tests.
final class MacFakeDirectorClock: MacDirectorClock {
    var nowMsValue: Int64

    init(_ nowMs: Int64 = 0) { self.nowMsValue = nowMs }

    func nowMs() -> Int64 { nowMsValue }

    func advance(ms: Int64) { nowMsValue += ms }
}

/// The recorder seam's frame clock: the film keeps real time — a
/// late frame is repeated. Frame [index] covers the wall-time window
/// [index × 1000/fps, (index+1) × 1000/fps), so any present time
/// inside the window re-presents the same frame; frames are never
/// skipped to catch up. Pure, no state. Mirrors core
/// `DirectorFrameClock` (DirectorClock.kt).
enum MacDirectorFrameClock {
    /// The frame index live at [elapsedMs] after playback started,
    /// at [fps].
    static func frameIndexAt(_ elapsedMs: Int64, _ fps: Int) -> Int64 {
        precondition(fps > 0, "fps must be > 0")
        return elapsedMs * Int64(fps) / 1000
    }

    /// The presentation time of frame [index] at [fps] (ms after
    /// playback start).
    static func presentationTimeMs(_ frameIndex: Int64, _ fps: Int) -> Int64 {
        precondition(fps > 0, "fps must be > 0")
        return frameIndex * 1000 / Int64(fps)
    }
}

// MARK: - Playback machine (mirror of core DirectorPlayback.kt)

/// Playback states: idle → delay → playing → hold → idle, plus the
/// stop-keyframe hold. Mirrors core `DirectorPlaybackState`.
enum MacDirectorPlaybackState: Equatable {
    /// Nothing playing.
    case idle
    /// Holding the first view for the start delay (default 2 s).
    case delay
    /// Playing the track.
    case playing
    /// Holding on a stop keyframe until the user resumes.
    case stopHold
    /// The last view, held 1 s after the track ends.
    case endHold
}

/// The RLVa gate's answer for one Director action. The core gates
/// `director-playback`, `director-scrub` and `director-lock` through
/// `macroEnforcement.check` (D66.8 — allow-all until U-42 plugs the
/// real gate in). The shell passes an allow-all closure until then;
/// a denial carries the reason the window shows.
enum MacDirectorGateDecision: Equatable {
    case allow
    case deny(reason: String)
}

/// Resolves lock targets to world positions (the session implements
/// this against the scene: avatar joints via the skeleton rest chain
/// + body yaw, objects via the scene store). A target that no longer
/// exists resolves to null — the segment plays FREE, never aborts.
/// Mirrors core `DirectorLockResolver` (DirectorPlayback.kt).
protocol MacDirectorLockResolver {
    /// The target's current position (global), or nil when it is gone.
    func resolveTarget(_ target: MacDirectorLockTarget) -> MacVec3?

    /// True when the target is dancing — the lock snaps per step
    /// rather than lagging. False at v1: no dance-state signal
    /// exists in core yet.
    func isDancing(_ target: MacDirectorLockTarget) -> Bool
}

extension MacDirectorLockResolver {
    func isDancing(_ target: MacDirectorLockTarget) -> Bool { false }
}

/// A null lock resolver (no scene yet): every target is gone, so
/// every locked segment plays free — never aborts.
struct MacNullDirectorLockResolver: MacDirectorLockResolver {
    func resolveTarget(_ target: MacDirectorLockTarget) -> MacVec3? { nil }
}

/// The Director playback machine: idle → 2 s delay holding the
/// first view → playing → last view held 1 s → idle. Escape/stop
/// ends it; Loop restarts (delay included on each loop); a stop
/// keyframe holds until resume; teleport / region crossing ends it
/// (the session calls `endForTeleport`); the RLVa gate is checked
/// at start, on every scrub / Go-to / lock, AND on every tick
/// (D66.8) — a restriction appearing mid-play ends playback with
/// return to the pre-play view.
///
/// The machine is time-driven on `MacDirectorClock`: the session
/// ticks it on a timer (~33 ms, the core's ticker) and publishes
/// the returned camera state through `updateCameraState` — the
/// machine keeps no second camera state. The machine owns no
/// timers and no rendering; the recorder seam is `frameIndexAt`.
/// Mirrors core `DirectorPlaybackMachine` (DirectorPlayback.kt).
final class MacDirectorPlaybackMachine {
    private let clock: MacDirectorClock
    /// The enforcement gate, read live (U-42 plugs the real gate
    /// here later; allow-all until then).
    private let enforcement: () -> MacDirectorGateDecision
    private let lockResolver: MacDirectorLockResolver

    /// The track being played (a snapshot at play start; edits
    /// publish a new track).
    private(set) var track: MacDirectorTrack?

    private(set) var state: MacDirectorPlaybackState = .idle

    /// The playhead in track seconds.
    private(set) var trackTimeSeconds: Double = 0.0

    /// Why the last playback ended (gate denial reason, or nil).
    private(set) var lastDenial: String?

    /// True while the machine is driving the camera (any state but
    /// IDLE).
    var isActive: Bool { state != .idle }

    /// Wall time the current play started (the frame clock's origin).
    private var playStartedAtMs: Int64 = 0
    private var delayUntilMs: Int64 = 0
    private var endHoldUntilMs: Int64 = 0
    private var loop: Bool = false
    private var startDelayMs: Int64 = MacDirectorPlaybackMachine.defaultStartDelayMs
    private var returnView: MacCameraState?
    private var lastTickMs: Int64 = 0
    private var currentRotation: MacQuat = .identity
    private var wasLocked: Bool = false
    private var liveLock: MacDirectorLockTarget?
    /// True until the first live-lock tick seeds the blend from the
    /// live camera.
    private var liveLockArmed: Bool = false

    init(
        clock: MacDirectorClock,
        enforcement: @escaping () -> MacDirectorGateDecision = { .allow },
        lockResolver: MacDirectorLockResolver = MacNullDirectorLockResolver()
    ) {
        self.clock = clock
        self.enforcement = enforcement
        self.lockResolver = lockResolver
    }

    /// Publishes [newTrack] as the current track. Stops playback
    /// first (returning the view).
    @discardableResult
    func setTrack(_ newTrack: MacDirectorTrack) -> MacCameraState? {
        let ret = isActive ? stopInternal() : nil
        track = newTrack
        return ret
    }

    /// Starts playback of the current track from [view] (the
    /// pre-play view, restored on any end). Returns false (and does
    /// not start) when the RLVa gate refuses, the track is missing,
    /// empty, unnamed, or invalid.
    func play(_ view: MacCameraState, loop: Bool = false, startDelayMs: Int64 = MacDirectorPlaybackMachine.defaultStartDelayMs) -> Bool {
        guard let t = track else { return false }
        guard !t.keyframes.isEmpty, !t.name.trimmingCharacters(in: .whitespaces).isEmpty, t.isValid() else { return false }
        guard gate("director-playback") else { return false }
        lastDenial = nil
        self.loop = loop
        self.startDelayMs = startDelayMs
        returnView = view
        liveLock = nil
        trackTimeSeconds = 0.0
        playStartedAtMs = clock.nowMs()
        delayUntilMs = playStartedAtMs + startDelayMs
        lastTickMs = playStartedAtMs
        guard let first = MacDirectorSampler.sampleAt(t, 0.0, resolveLock: resolveLock) else { return false }
        currentRotation = first.rotation
        wasLocked = false
        state = .delay
        return true
    }

    /// Ends playback and returns the pre-play view (or nil when idle).
    func stop() -> MacCameraState? { stopInternal() }

    /// Ends playback for a teleport / region crossing (D66.1): same
    /// as [stop], the reason is recorded.
    func endForTeleport() -> MacCameraState? { stopInternal() }

    /// Moves the playhead to [timeSeconds] (GO TO / hold-playhead /
    /// GO TO START). RLVa-gated ("director-scrub"), clamped to [0,
    /// totalDuration]. While idle it publishes the scrubbed view at
    /// once; while playing it continues from there. Returns the view
    /// to publish, or nil on gate denial / no track.
    func scrubTo(_ timeSeconds: Double, _ currentCamera: MacCameraState) -> MacCameraState? {
        guard let t = track else { return nil }
        guard gate("director-scrub") else { return nil }
        let clamped = min(max(timeSeconds, 0.0), t.totalDuration())
        trackTimeSeconds = clamped
        lastTickMs = clock.nowMs()
        guard let frame = MacDirectorSampler.sampleAt(t, clamped, resolveLock: resolveLock) else { return nil }
        currentRotation = frame.rotation
        wasLocked = frame.lock != nil
        var out = frame.cameraState
        out.rotation = currentRotation
        out.focus = frame.focus
        return out
    }

    /// Resumes from a stop-keyframe hold. Returns false when not
    /// holding.
    func resume() -> Bool {
        guard state == .stopHold else { return false }
        guard gate("director-playback") else { return false }
        lastTickMs = clock.nowMs()
        state = .playing
        return true
    }

    /// Sets the LIVE lock: with no keyframe, the lock turns the
    /// user's own camera. RLVa-gated ("director-lock"). Nil clears
    /// it. Returns false on gate denial.
    func setLiveLock(_ target: MacDirectorLockTarget?) -> Bool {
        if target != nil && !gate("director-lock") { return false }
        liveLock = target
        liveLockArmed = target != nil
        return true
    }

    /// The live lock target, if one is set.
    func liveLock() -> MacDirectorLockTarget? { liveLock }

    /// Advances the machine one step. The session calls this on a
    /// timer (~33 ms) and publishes the returned state through
    /// `updateCameraState`. Returns nil when nothing changes (idle
    /// with no live lock). The returned state is the view to publish
    /// — the pre-play view on any end.
    func tick(_ currentCamera: MacCameraState) -> MacCameraState? {
        let now = clock.nowMs()
        let t = track
        switch state {
        case .idle:
            guard let lock = liveLock else { return nil }
            guard let targetPos = lockResolver.resolveTarget(lock) else { return nil }
            // Live lock: steer the user's own camera (position stays).
            if liveLockArmed {
                currentRotation = currentCamera.rotation
                liveLockArmed = false
                lastTickMs = now
            }
            let desired = MacCameraState.lookAt(eye: currentCamera.position, target: targetPos)
            let dt = Double(max(now - lastTickMs, 0)) / 1000.0
            lastTickMs = now
            let factor = lockResolver.isDancing(lock) ? 1.0 : 1.0 - exp(-dt / MacDirectorPlaybackMachine.lockSmoothingSeconds)
            currentRotation = MacDirectorSampler.nlerp(currentRotation, desired, Float(factor))
            var out = currentCamera
            out.rotation = currentRotation
            out.focus = targetPos
            return out
        case .delay:
            guard let t = t else { return nil }
            if now >= delayUntilMs {
                state = .playing
                playStartedAtMs = now
                lastTickMs = now
                return tick(currentCamera)
            }
            guard let first = MacDirectorSampler.sampleAt(t, 0.0, resolveLock: resolveLock) else { return nil }
            currentRotation = first.rotation
            return first.cameraState
        case .playing:
            guard let t = t else { return nil }
            if !gate("director-playback") {
                return stopInternal()
            }
            let dtMs = max(now - lastTickMs, 0)
            lastTickMs = now
            let before = trackTimeSeconds
            trackTimeSeconds += Double(dtMs) / 1000.0
            // A stop keyframe in (before, now] holds the camera until resume.
            if let stopKf = t.keyframes.first(where: { $0.stop && $0.timeSeconds > before && $0.timeSeconds <= trackTimeSeconds }) {
                trackTimeSeconds = stopKf.timeSeconds
                state = .stopHold
                guard let frame = MacDirectorSampler.sampleAt(t, trackTimeSeconds, resolveLock: resolveLock) else { return nil }
                currentRotation = frame.rotation
                wasLocked = frame.lock != nil
                return frame.cameraState
            }
            if trackTimeSeconds >= t.totalDuration() {
                trackTimeSeconds = t.totalDuration()
                state = .endHold
                endHoldUntilMs = now + MacDirectorPlaybackMachine.endHoldMs
                guard let frame = MacDirectorSampler.sampleAt(t, trackTimeSeconds, resolveLock: resolveLock) else { return nil }
                currentRotation = frame.rotation
                wasLocked = frame.lock != nil
                return frame.cameraState
            }
            return playFrame(t, Double(dtMs) / 1000.0)
        case .stopHold:
            guard let t = t else { return nil }
            if !gate("director-playback") {
                return stopInternal()
            }
            // Hold the stop keyframe's view (the camera waits for resume).
            guard let frame = MacDirectorSampler.sampleAt(t, trackTimeSeconds, resolveLock: resolveLock) else { return nil }
            var out = frame.cameraState
            out.rotation = currentRotation
            return out
        case .endHold:
            guard let t = t else { return nil }
            if now >= endHoldUntilMs {
                if loop {
                    trackTimeSeconds = 0.0
                    delayUntilMs = now + startDelayMs
                    lastTickMs = now
                    state = .delay
                    guard let first = MacDirectorSampler.sampleAt(t, 0.0, resolveLock: resolveLock) else { return nil }
                    currentRotation = first.rotation
                    return first.cameraState
                }
                return stopInternal()
            }
            guard let frame = MacDirectorSampler.sampleAt(t, trackTimeSeconds, resolveLock: resolveLock) else { return nil }
            var out = frame.cameraState
            out.rotation = currentRotation
            return out
        }
    }

    /// The recorder seam: the frame index live at [nowMs] at [fps],
    /// on the playback clock (wall time since play started; the film
    /// keeps real time, a late frame is repeated). -1 when not
    /// playing.
    func frameIndexAt(_ nowMs: Int64, _ fps: Int) -> Int64 {
        guard isActive else { return -1 }
        return MacDirectorFrameClock.frameIndexAt(nowMs - playStartedAtMs, fps)
    }

    /// Clears the machine (disconnect): idle, no track, no live lock.
    func reset() {
        state = .idle
        track = nil
        liveLock = nil
        liveLockArmed = false
        trackTimeSeconds = 0.0
        returnView = nil
        lastDenial = nil
        currentRotation = .identity
        wasLocked = false
    }

    private func resolveLock(_ target: MacDirectorLockTarget) -> MacVec3? {
        lockResolver.resolveTarget(target)
    }

    private func gate(_ action: String) -> Bool {
        switch enforcement() {
        case .allow:
            return true
        case .deny(let reason):
            lastDenial = reason
            return false
        }
    }

    private func stopInternal() -> MacCameraState? {
        guard isActive else { return nil }
        let ret = returnView
        state = .idle
        returnView = nil
        liveLock = nil
        return ret
    }

    /// One playing frame: sampled position/fov, rotation blended
    /// toward the lock (D66.14).
    private func playFrame(_ t: MacDirectorTrack, _ dtSeconds: Double) -> MacCameraState? {
        guard let sampled = MacDirectorSampler.sampleAt(t, trackTimeSeconds, resolveLock: resolveLock) else { return nil }
        let lock = sampled.lock
        let targetPos = lock.flatMap { lockResolver.resolveTarget($0) }
        if let lock = lock, let targetPos = targetPos {
            let desired = MacCameraState.lookAt(eye: sampled.position, target: targetPos)
            let factor = lockResolver.isDancing(lock) ? 1.0 : 1.0 - exp(-dtSeconds / MacDirectorPlaybackMachine.lockSmoothingSeconds)
            currentRotation = MacDirectorSampler.nlerp(currentRotation, desired, Float(factor))
            wasLocked = true
            var out = sampled.cameraState
            out.rotation = currentRotation
            out.focus = targetPos
            return out
        } else {
            if wasLocked {
                // Locked → free transition: turn smoothly back onto the path (D66.14).
                let factor = 1.0 - exp(-dtSeconds / MacDirectorPlaybackMachine.lockSmoothingSeconds)
                currentRotation = MacDirectorSampler.nlerp(currentRotation, sampled.rotation, Float(factor))
                wasLocked = false
            } else {
                currentRotation = sampled.rotation
            }
            let forward = currentRotation.rotate(MacVec3(x: 1, y: 0, z: 0))
            let d = sampled.focusDistance
            let focus: MacVec3
            if let d = d {
                focus = sampled.position + forward * d
            } else {
                focus = sampled.position + forward * MacDirectorSampler.defaultFocusDistanceMetres
            }
            var out = sampled.cameraState
            out.rotation = currentRotation
            out.focus = focus
            return out
        }
    }

    /// Start delay default: 2 s.
    static let defaultStartDelayMs: Int64 = 2000
    /// Last view held: 1 s.
    static let endHoldMs: Int64 = 1000
    /// Lock smoothing time constant: 0.15 s (per-frame factor
    /// 0.1052 at 60 fps).
    static let lockSmoothingSeconds: Double = 0.15
}

// MARK: - Orbit controller (mirror of core OrbitCamera.kt)

/// The orbit state: focus + azimuth/elevation/distance. Azimuth is
/// measured around +Z from +X; elevation above the focus plane.
/// Mirrors core `OrbitState` (OrbitCamera.kt).
struct MacOrbitState: Equatable {
    var focus: MacVec3
    /// Azimuth around +Z, radians.
    var azimuthRadians: Float
    /// Elevation above the focus plane, radians, clamped to ±89°.
    var elevationRadians: Float
    /// Distance from the focus, metres, clamped to ≥ 0.1.
    var distanceMeters: Float
}

/// The orbit controller: pure core math — the shell drives it
/// through `updateCameraState` with its own input (drag orbits
/// around the current focus, wheel dollies along the view axis,
/// right-drag pans the focus); sensitivities are M3 shell tuning,
/// not core. A keyframe captured from orbit is an ordinary
/// keyframe. Convention: x = forward, y = left, z = up. Mirrors core
/// `OrbitController` (OrbitCamera.kt).
final class MacOrbitController {
    private(set) var state: MacOrbitState

    init(_ initial: MacOrbitState) { self.state = initial }

    /// Drag: orbit around the focus (azimuth + elevation).
    func orbit(dAzimuthRadians: Float, dElevationRadians: Float) {
        state = MacOrbitState(
            focus: state.focus,
            azimuthRadians: state.azimuthRadians + dAzimuthRadians,
            elevationRadians: min(max(state.elevationRadians + dElevationRadians, -MacOrbitController.maxElevationRadians), MacOrbitController.maxElevationRadians),
            distanceMeters: state.distanceMeters)
    }

    /// Wheel: dolly along the view axis (positive = farther).
    func dolly(dDistanceMeters: Float) {
        state = MacOrbitState(
            focus: state.focus,
            azimuthRadians: state.azimuthRadians,
            elevationRadians: state.elevationRadians,
            distanceMeters: max(state.distanceMeters + dDistanceMeters, MacOrbitController.minDistanceMetres))
    }

    /// Right-drag: pan the focus in the camera-right / camera-up
    /// plane. Positive [dRight] moves the focus to the camera's
    /// right (-Y, the convention's left is +Y); positive [dUp]
    /// moves it up.
    func pan(dRight: Float, dUp: Float) {
        let cam = cameraState()
        let right = cam.rotation.rotate(MacVec3(x: 0, y: -1, z: 0))
        let up = cam.rotation.rotate(MacVec3(x: 0, y: 0, z: 1))
        state = MacOrbitState(
            focus: state.focus + right * dRight + up * dUp,
            azimuthRadians: state.azimuthRadians,
            elevationRadians: state.elevationRadians,
            distanceMeters: state.distanceMeters)
    }

    /// The camera state for the current orbit state (mode Orbit, roll 0).
    func cameraState(fovRadians: Float = MacCameraPreset.defaultFovRadians) -> MacCameraState {
        let s = state
        let position = s.focus + MacVec3(
            x: cos(s.elevationRadians) * cos(s.azimuthRadians) * s.distanceMeters,
            y: cos(s.elevationRadians) * sin(s.azimuthRadians) * s.distanceMeters,
            z: sin(s.elevationRadians) * s.distanceMeters)
        return MacCameraState(
            position: position,
            rotation: MacCameraState.lookAt(eye: position, target: s.focus),
            focus: s.focus,
            fovRadians: fovRadians,
            mode: .orbit)
    }

    /// Elevation clamp: ±89° (never exactly vertical — lookAt's
    /// near-vertical fallback).
    static let maxElevationRadians: Float = Float(89.0 * Double.pi / 180.0)
    /// Minimum orbit distance, metres.
    static let minDistanceMetres: Float = 0.1

    /// Builds an orbit state from a camera state: the focus is kept,
    /// the offset becomes azimuth/elevation/distance.
    static func fromCameraState(_ state: MacCameraState) -> MacOrbitState {
        let offset = state.position - state.focus
        let distance = offset.length()
        let elevation: Float = distance > 1e-6 ? asin(min(max(offset.z / distance, -1), 1)) : 0
        let azimuth = atan2(offset.y, offset.x)
        return MacOrbitState(
            focus: state.focus, azimuthRadians: azimuth,
            elevationRadians: elevation,
            distanceMeters: max(distance, minDistanceMetres))
    }
}

// MARK: - Persistence (mirror of core DirectorPersistence.kt)

/// Director persistence (D66.5): the core-owned LLSD map format
/// `linkpoint-director` v1, the same record form as
/// `linkpoint-pose` v1 — the shell owns the per-account file, the
/// core owns the format. The shell serializes the record as JSON
/// (the LLSD map's keys and values, verbatim — `format`,
/// `version`, `name`, `curve`, `even_speed`, `smooth_start_end`,
/// `picture_format`, `dof`, `isolation`, `keyframes`; a keyframe
/// carries `id`, `time`, `position` [x, y, z], `rotation`
/// [x, y, z, w], `fov`, `duration`, `stop`, and an optional `lock`
/// with `kind`, `id`, and `joint`). Positions are GLOBAL (D66.1).
/// Load is all-or-nothing: a malformed record returns nil and
/// applies nothing. Mirrors core `DirectorPersistence`
/// (DirectorPersistence.kt).
enum MacDirectorPersistence {
    static let format = "linkpoint-director"
    static let version = 1

    /// Serializes [track] to the v1 record (JSON-compatible).
    static func saveTrack(_ track: MacDirectorTrack) -> [String: Any] {
        let keyframes: [[String: Any]] = track.keyframes.map { kf in
            var m: [String: Any] = [
                "id": kf.id,
                "time": kf.timeSeconds,
                "position": [Double(kf.position.x), Double(kf.position.y), Double(kf.position.z)],
                "rotation": [Double(kf.rotation.x), Double(kf.rotation.y), Double(kf.rotation.z), Double(kf.rotation.w)],
                "fov": Double(kf.fovRadians),
                "duration": kf.durationSeconds,
                "stop": kf.stop,
            ]
            if let lock = kf.lock {
                var lm: [String: Any] = [
                    "kind": lock.kind == .avatar ? "avatar" : "object",
                    "id": lock.id,
                ]
                if let joint = lock.joint { lm["joint"] = joint.label }
                m["lock"] = lm
            }
            return m
        }
        var dof: [String: Any] = [:]
        if let aperture = track.lens.aperture { dof["aperture"] = Double(aperture) }
        dof["focus_mode"] = track.lens.focusMode == .lockTarget ? "lock_target" : "distance"
        if let focusDistance = track.lens.focusDistance { dof["focus_distance"] = Double(focusDistance) }
        let isolation: [String: Any] = [
            "mode": track.isolation.mode == .everything ? "everything" : (track.isolation.mode == .selfOnly ? "self_only" : "chosen"),
            "targets": track.isolation.targets,
            "background": track.isolation.background == .live ? "live" : "flat",
            "key_color": track.isolation.keyColor,
        ]
        return [
            "format": format,
            "version": version,
            "name": track.name,
            "curve": track.curve == .catmullRom ? "catmull_rom" : "straight",
            "even_speed": track.evenSpeed,
            "smooth_start_end": track.smoothStartEnd,
            "picture_format": track.format.label,
            "dof": dof,
            "isolation": isolation,
            "keyframes": keyframes,
        ]
    }

    /// The v1 record as JSON data (what the per-account file holds).
    static func jsonData(for track: MacDirectorTrack) -> Data? {
        try? JSONSerialization.data(
            withJSONObject: saveTrack(track), options: [.prettyPrinted, .sortedKeys])
    }

    /// Loads a track record. Returns nil (and applies nothing —
    /// the caller keeps its own track) when the record is not a
    /// Director track (wrong format, unknown version, malformed
    /// keyframe/lock). Unknown keys are ignored; unknown enum
    /// values fail the load.
    static func loadTrack(_ record: [String: Any]) -> MacDirectorTrack? {
        guard (record["format"] as? String) == format else { return nil }
        guard let versionNumber = record["version"] as? NSNumber, versionNumber.intValue == version else { return nil }
        guard let name = record["name"] as? String else { return nil }
        let curve: MacDirectorCurve
        switch (record["curve"] as? String)?.lowercased() {
        case "catmull_rom": curve = .catmullRom
        case "straight": curve = .straight
        case nil: curve = .catmullRom
        default: return nil
        }
        let evenSpeed = record["even_speed"] as? Bool ?? false
        let smoothStartEnd = record["smooth_start_end"] as? Bool ?? false
        let format: MacDirectorFormat
        if let label = record["picture_format"] as? String {
            guard let f = MacDirectorFormat.from(label: label) else { return nil }
            format = f
        } else {
            format = .sixteenNine
        }
        guard let lens = parseLens(record["dof"] as? [String: Any]) else { return nil }
        guard let isolation = parseIsolation(record["isolation"] as? [String: Any]) else { return nil }
        guard let keyframeList = record["keyframes"] as? [[String: Any]] else { return nil }
        var keyframes: [MacDirectorKeyframe] = []
        for raw in keyframeList {
            guard let kf = parseKeyframe(raw) else { return nil }
            keyframes.append(kf)
        }
        let track = MacDirectorTrack(
            name: name, keyframes: keyframes, curve: curve,
            evenSpeed: evenSpeed, smoothStartEnd: smoothStartEnd,
            format: format, lens: lens, isolation: isolation)
        guard track.isValid() else { return nil }
        return track
    }

    /// Loads a track from the file's JSON data. Nil for malformed
    /// JSON or a record `loadTrack` rejects.
    static func track(fromJSON data: Data) -> MacDirectorTrack? {
        guard let record = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return loadTrack(record)
    }

    private static func parseLens(_ raw: [String: Any]?) -> MacDirectorLens? {
        guard let raw = raw else { return MacDirectorLens() }
        let aperture = (raw["aperture"] as? NSNumber)?.floatValue
        let focusMode: MacDirectorFocusMode
        switch (raw["focus_mode"] as? String)?.lowercased() {
        case nil, "lock_target": focusMode = .lockTarget
        case "distance": focusMode = .distance
        default: return nil
        }
        let focusDistance = (raw["focus_distance"] as? NSNumber)?.floatValue
        return MacDirectorLens(aperture: aperture, focusMode: focusMode, focusDistance: focusDistance)
    }

    private static func parseIsolation(_ raw: [String: Any]?) -> MacDirectorIsolation? {
        guard let raw = raw else { return MacDirectorIsolation() }
        let mode: MacDirectorIsolationMode
        switch (raw["mode"] as? String)?.lowercased() {
        case nil, "everything": mode = .everything
        case "self_only": mode = .selfOnly
        case "chosen": mode = .chosen
        default: return nil
        }
        var targets: [String] = []
        if let list = raw["targets"] as? [String] {
            for t in list {
                guard UUID(uuidString: t) != nil else { return nil }
                targets.append(t)
            }
        }
        let background: MacDirectorBackground
        switch (raw["background"] as? String)?.lowercased() {
        case nil, "live": background = .live
        case "flat": background = .flat
        default: return nil
        }
        let keyColor = (raw["key_color"] as? String) ?? "#00FF00"
        return MacDirectorIsolation(mode: mode, targets: targets, background: background, keyColor: keyColor)
    }

    private static func parseKeyframe(_ entry: [String: Any]) -> MacDirectorKeyframe? {
        let id = (entry["id"] as? String) ?? UUID().uuidString
        guard let time = (entry["time"] as? NSNumber)?.doubleValue else { return nil }
        guard let position = vec3(entry["position"]) else { return nil }
        guard let rotation = vec4(entry["rotation"]) else { return nil }
        let fov = (entry["fov"] as? NSNumber)?.floatValue ?? MacCameraPreset.defaultFovRadians
        let duration = (entry["duration"] as? NSNumber)?.doubleValue ?? MacDirectorKeyframe.defaultSegmentSeconds
        let stop = entry["stop"] as? Bool ?? false
        let lock: MacDirectorLockTarget?
        if let rawLock = entry["lock"] {
            guard let lockMap = rawLock as? [String: Any], let parsed = parseLock(lockMap) else { return nil }
            lock = parsed
        } else {
            lock = nil
        }
        return MacDirectorKeyframe(
            id: id, timeSeconds: time, position: position, rotation: rotation,
            fovRadians: fov, durationSeconds: duration, stop: stop, lock: lock)
    }

    private static func parseLock(_ raw: [String: Any]) -> MacDirectorLockTarget? {
        let kind: MacDirectorLockTarget.Kind
        switch (raw["kind"] as? String)?.lowercased() {
        case "avatar": kind = .avatar
        case "object": kind = .object
        default: return nil
        }
        guard let id = raw["id"] as? String, UUID(uuidString: id) != nil else { return nil }
        let joint: MacDirectorJoint?
        if let j = (raw["joint"] as? String)?.lowercased() {
            guard let parsed = MacDirectorJoint.from(label: j) else { return nil }
            joint = parsed
        } else {
            joint = nil
        }
        let target = MacDirectorLockTarget(kind: kind, id: id, joint: joint)
        return target.isWellFormed() ? target : nil
    }

    private static func vec3(_ value: Any?) -> MacVec3? {
        guard let list = value as? [NSNumber], list.count == 3 else { return nil }
        return MacVec3(x: list[0].floatValue, y: list[1].floatValue, z: list[2].floatValue)
    }

    private static func vec4(_ value: Any?) -> MacQuat? {
        guard let list = value as? [NSNumber], list.count == 4 else { return nil }
        return MacQuat(x: list[0].floatValue, y: list[1].floatValue, z: list[2].floatValue, w: list[3].floatValue)
    }
}

// MARK: - Per-account store (D66.5)

/// Owns one account's Director files: one `linkpoint-director` v1
/// JSON file per track, under
/// `~/Library/Application Support/Linkpoint/Director/<account>/`.
/// Created by the app itself, so no new sandbox entitlement and no
/// security-scoped bookmark is needed. The files hold no secret
/// (camera paths), so nothing here uses the Keychain. The store is
/// deliberately file-based, not UserDefaults: the track file is a
/// core-format file the user can read, copy, or hand-edit.
///
/// The account sanitiser is the same one the camera / macro /
// text-mode stores use, so an account maps to the same directory
/// name in all of them.
@MainActor
@Observable
final class MacDirectorStore {
    // Mirror cycle 644 (@Observable batch 24, final):
    // `account` is tracked (the Director window reads it);
    // `directory` is @ObservationIgnored — no view reads it,
    // it is derived from the account on setAccount.
    /// The account these tracks belong to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two accounts
    /// on one Mac keep separate Director tracks.
    private(set) var account: String?

    /// The account's Director directory. Set alongside the account
    /// (init / setAccount) — stored, not computed, so init can read
    /// it before the other properties are assigned.
    @ObservationIgnored private var directory: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
    }

    /// Point the store at another account (called when the login
    /// changes). A nil account clears back to no directory — another
    /// account's tracks must never leak into this window.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
    }

    /// The account's Director directory.
    static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("Director")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// A track name as a file name: strip path separators and
    /// control characters so the track can never escape its own
    /// Director directory. Empty → "untitled".
    static func sanitizedTrackName(_ name: String) -> String {
        var out = ""
        out.reserveCapacity(name.count)
        for scalar in name.unicodeScalars {
            if scalar == "/" || scalar == "\\" || scalar.value < 0x20 {
                out.append("-")
            } else {
                out.unicodeScalars.append(scalar)
            }
        }
        out = out.trimmingCharacters(in: .whitespaces)
        return out.isEmpty ? "untitled" : out
    }

    /// The same account sanitiser as the camera store
    /// (`CameraPresetStore.sanitizedAccount`).
    static func sanitizedAccount(_ account: String) -> String {
        CameraPresetStore.sanitizedAccount(account)
    }

    /// The file URL for the track named [name].
    func fileURL(forTrackNamed name: String) -> URL? {
        directory?.appendingPathComponent("\(Self.sanitizedTrackName(name)).director.json")
    }

    /// The track names this account has saved (file names without
    /// the extension, sorted).
    func trackNames() -> [String] {
        guard let directory else { return [] }
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "json" && $0.lastPathComponent.hasSuffix(".director.json") }
            .map { $0.deletingPathExtension().deletingPathExtension().lastPathComponent }
            .sorted()
    }

    /// Saves [track] to its per-account file. With no account
    /// (signed out) nothing is written anywhere — there is no
    /// account to file it under. Returns false when the write fails.
    @discardableResult
    func saveTrack(_ track: MacDirectorTrack) -> Bool {
        guard let url = fileURL(forTrackNamed: track.name),
              let data = MacDirectorPersistence.jsonData(for: track) else { return false }
        do {
            try FileManager.default.createDirectory(
                at: directory!, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            MacLog.e("director", "could not save Director track \(url.path)", error: error)
            return false
        }
    }

    /// Loads the track named [name] from its per-account file. Nil
    /// when there is no such file, or when the file is malformed —
    /// a corrupt file loads nothing (the caller keeps its own track).
    func loadTrack(named name: String) -> MacDirectorTrack? {
        guard let url = fileURL(forTrackNamed: name),
              let data = try? Data(contentsOf: url) else { return nil }
        return MacDirectorPersistence.track(fromJSON: data)
    }

    /// Deletes the track named [name]. Returns false when there was
    /// nothing to delete or the delete failed.
    @discardableResult
    func deleteTrack(named name: String) -> Bool {
        guard let url = fileURL(forTrackNamed: name) else { return false }
        do {
            try FileManager.default.removeItem(at: url)
            return true
        } catch {
            return false
        }
    }
}

// MARK: - Undo / redo (100 steps)

/// The timeline's undo stack: snapshots of the whole track, capped
/// at 100 steps. Every track edit pushes the pre-edit track; undo
/// restores it and pushes the current track onto the redo stack. A
/// new edit after an undo drops the redo stack (the standard
/// linear-history rule).
struct MacDirectorUndoStack {
    private var past: [MacDirectorTrack] = []
    private var future: [MacDirectorTrack] = []

    static let maxSteps = 100

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    mutating func push(_ track: MacDirectorTrack) {
        past.append(track)
        if past.count > Self.maxSteps { past.removeFirst(past.count - Self.maxSteps) }
        future.removeAll()
    }

    mutating func undo(current: MacDirectorTrack) -> MacDirectorTrack? {
        guard let previous = past.popLast() else { return nil }
        future.append(current)
        return previous
    }

    mutating func redo(current: MacDirectorTrack) -> MacDirectorTrack? {
        guard let next = future.popLast() else { return nil }
        past.append(current)
        if past.count > Self.maxSteps { past.removeFirst(past.count - Self.maxSteps) }
        return next
    }

    mutating func clear() {
        past.removeAll()
        future.removeAll()
    }
}

// MARK: - Format bars + rule-of-thirds overlay (shell geometry)

/// The picture-format overlay geometry: given a viewport and a
/// picture format, the picture area (the largest rect of the
/// format's aspect inside the viewport) and the letterbox/pillarbox
/// bars around it, plus the rule-of-thirds grid inside the picture
/// area. Pure geometry — the core stores the aspect (D66.3's
/// "bar geometry is the shell's"); the world view draws these rects
/// once it exists. Until then the Director window's preview draws
/// them, so the numbers are visible and checkable now.
enum MacDirectorFormatBars {
    /// The largest rect of the format's aspect that fits inside
    /// [viewport], centered.
    static func pictureRect(in viewport: CGSize, format: MacDirectorFormat) -> CGRect {
        guard viewport.width > 0, viewport.height > 0 else { return .zero }
        let aspect = CGFloat(format.aspect)
        let viewportAspect = viewport.width / viewport.height
        if viewportAspect > aspect {
            // Viewport wider than the picture: pillarbox (side bars).
            let height = viewport.height
            let width = height * aspect
            return CGRect(x: (viewport.width - width) / 2, y: 0, width: width, height: height)
        } else {
            // Viewport taller than the picture: letterbox (top/bottom bars).
            let width = viewport.width
            let height = width / aspect
            return CGRect(x: 0, y: (viewport.height - height) / 2, width: width, height: height)
        }
    }

    /// The four bars around the picture area (zero-size where the
    /// picture touches the viewport edge).
    static func barRects(in viewport: CGSize, format: MacDirectorFormat) -> (top: CGRect, bottom: CGRect, left: CGRect, right: CGRect) {
        let picture = pictureRect(in: viewport, format: format)
        let top = CGRect(x: 0, y: 0, width: viewport.width, height: picture.minY)
        let bottom = CGRect(x: 0, y: picture.maxY, width: viewport.width, height: viewport.height - picture.maxY)
        let left = CGRect(x: 0, y: picture.minY, width: picture.minX, height: picture.height)
        let right = CGRect(x: picture.maxX, y: picture.minY, width: viewport.width - picture.maxX, height: picture.height)
        return (top: top, bottom: bottom, left: left, right: right)
    }

    /// The rule-of-thirds grid inside the picture area: the x
    /// positions of the two vertical lines and the y positions of
    /// the two horizontal lines (thirds of the picture, not of the
    /// viewport — the bars are outside the picture).
    static func thirdsLines(in picture: CGRect) -> (vertical: [CGFloat], horizontal: [CGFloat]) {
        (
            vertical: [picture.minX + picture.width / 3, picture.minX + 2 * picture.width / 3],
            horizontal: [picture.minY + picture.height / 3, picture.minY + 2 * picture.height / 3]
        )
    }
}

// MARK: - Recorder seam (D66.6)

/// The recorder seam: the shell owns recording, the core owns the
/// frame clock. The shell's encoder is ffmpeg, user-supplied, never
/// shipped; on Apple the capture itself is platform capture
/// (ReplayKit / ScreenCaptureKit — the choice is unpinned until the
/// world view exists, and no capture runs in this shell: there are
/// no frames to capture until the world view lands). What this seam
/// owns now: the fps, the armed state, and the frame index the
/// encoder stamps — the core's real-time frame clock, a late frame
/// repeated, never skipped. Recording is local capture only.
struct MacDirectorRecorderSeam: Equatable {
    /// Frames per second the film is stamped at (24 / 25 / 30 / 60).
    var fps: Int = 30
    /// True once the user arms recording (capture starts with
    /// playback once the world view exists).
    var isArmed: Bool = false
    /// Wall time the current play started (the frame clock's
    /// origin), or nil when nothing is playing.
    var playStartedAtMs: Int64?

    /// The frame index live at [nowMs] at the seam's fps, or -1
    /// when nothing is playing.
    func frameIndexAt(_ nowMs: Int64) -> Int64 {
        guard let started = playStartedAtMs else { return -1 }
        return MacDirectorFrameClock.frameIndexAt(nowMs - started, fps)
    }

    /// The capture note the window shows: what recording is, and
    /// what it is not yet.
    static let captureNote = "Recording is local capture only (D66.6): the film is stamped at the fps above on the playback clock — a late frame is repeated, never skipped. The encoder is ffmpeg, user-supplied, never shipped; on Apple the capture is platform capture (ReplayKit / ScreenCaptureKit — unpinned until the world view exists). No frames are captured until the world view lands."
}
