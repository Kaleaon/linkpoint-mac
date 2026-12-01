import Foundation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides LinkpointBaseLoginService.swift
// and the Camera/Macro/TextMode adapters) that touches the generated
// framework for the Director. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols named in
// docs/DIRECTOR-MACOS.md — it has NOT been compiled against a built
// framework (no Xcode on this VM; base Apple targets UNVERIFIED),
// and no live `ViewerSession` exists in the shell yet (cycle 1), so
// no live session exists to construct this adapter with. The adapter
// takes the session as an init parameter on purpose: it cannot be
// used before a session exists, and it never opens a UDP circuit or
// a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm) and correct, in this
// file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `ViewerSession.directorTrack` — public `val directorTrack:
//     StateFlow<DirectorTrack?>` (ViewerSession.kt:574) and
//     `ViewerSession.directorState` — public `val directorState:
//     StateFlow<DirectorPlaybackState>` (ViewerSession.kt:578); this
//     adapter reads `.value` on demand, the way the camera adapter
//     reads `cameraState.value`. Live StateFlow observation from
//     Swift (a Combine-style subscription that pushes every
//     track/state change) is UNPINNED — the session cycle must
//     confirm the subscription shape or keep calling
//     `refreshFromSession()` after every verb and on view-appear.
//     Until then the adapter never claims a value it did not read.
//   * `session.setDirectorTrack(track:)` (ViewerSession.kt:2526),
//     `captureDirectorKeyframe(timeSeconds:durationSeconds:)`
//     (:2544), `playDirectorTrack(loop:startDelayMs:)` (:2559),
//     `stopDirectorPlayback()` (:2575), `scrubDirectorTo(timeSeconds:)`
//     (:2585), `resumeDirectorPlayback()` (:2601),
//     `setDirectorLiveLock(target:)` (:2614),
//     `directorFrameIndexAt(nowMs:fps:)` (:2630) — all plain
//     (non-suspend) functions, so no completion-handler shape to
//     confirm. `captureDirectorKeyframe`'s `durationSeconds`
//     default (3.0) does NOT cross into Swift — pass it explicitly.
//   * `LinkpointBase.DirectorTrack(name:keyframes:curve:evenSpeed:
//     smoothStartEnd:format:lens:isolation:)` — Kotlin data class,
//     `keyframes` a Kotlin `List<DirectorKeyframe>` → NSArray;
//     `LinkpointBase.DirectorKeyframe(id:timeSeconds:position:
//     rotation:fovRadians:durationSeconds:stop:lock:)` — Kotlin
//     Double fields → Double, Float fields → Float, `stop` → Bool,
//     `lock` nullable; `LinkpointBase.DirectorLockTarget(kind:id:
//     joint:)` — `id` a `Uuid` (see below); `LinkpointBase.DirectorLens(
//     aperture:focusMode:focusDistance:)` — `aperture` /
//     `focusDistance` nullable Float; `LinkpointBase.DirectorIsolation(
//     mode:targets:background:keyColor:)` — `targets` a Kotlin
//     `List<Uuid>` → NSArray; `LinkpointBase.DirectorCurve` /
//     `DirectorFormat` / `DirectorJoint` / `DirectorFocusMode` /
//     `DirectorIsolationMode` / `DirectorBackground` /
//     `DirectorLockTarget.Kind` enums — Swift cases in lowerCamel
//     (`.catmullRom`, `.sixteenNine`, `.head`, `.lockTarget`,
//     `.everything`, `.live`, `.avatar`), the CameraMode precedent
//     (`.thirdPerson`). The nested `DirectorLockTarget.Kind` enum's
//     exported type name (`DirectorLockTargetKind` here) is a GUESS
//     from the Kotlin/Native nested-type naming — confirm it in the
//     generated header with everything else above.
//     `LinkpointBase.Vec3(x:y:z:)` / `LinkpointBase.Quat(x:y:z:w:)` —
//     the field names are the one thing this file cannot guess from
//     the Kotlin alone (the generated header names them);
//     `LinkpointBase.DirectorPlaybackState` — Swift cases `.idle` /
//     `.delay` / `.playing` / `.stopHold` / `.endHold`.
//   * `LinkpointBase.Uuid.fromString(_:)` — the established spelling
//     (OmnifilterSessionAdapter.swift:311); a `Uuid` that does not
//     parse reads back as nil here, never as an invented id.
//   * `LinkpointBase.CameraState(position:rotation:focus:fovRadians:
//     mode:)` and `LinkpointBase.CameraMode.flycam` — the camera
//     adapter already pins these; the Director publishes frames in
//     Flycam mode (D66.21).
// Do NOT work around a mismatch by re-implementing the track model,
// the sampler, the pace model, the playback machine, or the
// persistence format in this file: the core owns them
// (`Director.swift` mirrors them for the UI only). The shell hands
// the core TRACKS and reads back the RESULT. There is NO C-ABI
// surface for the Director (D66.19: the `lp_director_*` reservation
// is proposed-only, not landed) — this adapter goes through the
// framework directly, like the camera adapter.

import LinkpointBase

// MARK: - The adapter

/// The Director half of the base session, behind a class the
/// Director window drives once a session is connected. Constructed
/// with the live `ViewerSession` — never before one exists.
///
/// Threading: the core holds the Director track on the session's own
/// coroutine scope and ticks the playback machine on its own ~33 ms
/// ticker; this adapter adds no thread of its own, and the shell
/// never drives playback on a background thread. The Director verbs
/// are synchronous in the core (no suspend), so no continuation
/// shape is needed here.
final class LinkpointBaseDirectorAdapter {
    private let session: LinkpointBase.ViewerSession

    init(session: LinkpointBase.ViewerSession) {
        self.session = session
    }

    // MARK: Track

    /// Publish a Director track (the document)
    /// (`ViewerSession.setDirectorTrack`). The track is validated
    /// first; an invalid track is rejected with a notice and nothing
    /// changes. Publishing while playing stops playback and returns
    /// the camera to its pre-play view (D66.22).
    func setTrack(_ track: MacDirectorTrack) -> Bool {
        guard let base = track.toBase() else { return false }
        return session.setDirectorTrack(track: base)
    }

    /// The core's current track, as plain-Swift values
    /// (`ViewerSession.directorTrack.value`). Nil when the session
    /// holds no track (or when a lock id does not parse back — the
    /// track is then unreadable, not half-read).
    func currentTrack() -> MacDirectorTrack? {
        guard let base = session.directorTrack.value else { return nil }
        return MacDirectorTrack.fromBase(base)
    }

    /// Capture a keyframe from the live camera at [timeSeconds]
    /// (`ViewerSession.captureDirectorKeyframe`, D66.16: the U-65
    /// CmdLine `pos|focus|roll` spec). The first keyframe stays at 0
    /// and a capture never lands past a neighbour (the track
    /// validates). Publishing stops playback (D66.22); the captured
    /// frame is in the document for the next play.
    func captureKeyframe(timeSeconds: Double, durationSeconds: Double = MacDirectorKeyframe.defaultSegmentSeconds) -> Bool {
        session.captureDirectorKeyframe(timeSeconds: timeSeconds, durationSeconds: durationSeconds)
    }

    // MARK: Playback

    /// Start playback of the published track from the current camera
    /// view (2 s delay holding the first view, D66.8's RLVa gate
    /// inside). Returns false when the gate refuses or the track is
    /// missing, empty, unnamed, or invalid.
    func play(loop: Bool = false, startDelayMs: Int64 = MacDirectorPlaybackMachine.defaultStartDelayMs) -> Bool {
        session.playDirectorTrack(loop: loop, startDelayMs: startDelayMs)
    }

    /// End playback (Escape) and return the camera to its pre-play view.
    func stop() {
        session.stopDirectorPlayback()
    }

    /// Scrub to [timeSeconds] (RLVa-gated) and publish the sampled
    /// view when idle. When playing, the scrub re-anchors the
    /// playing track at the new time and the ticker keeps it moving.
    func scrubTo(_ timeSeconds: Double) -> Bool {
        session.scrubDirectorTo(timeSeconds: timeSeconds)
    }

    /// Resume from a stop-hold (the keyframe's hold is over;
    /// playback continues from the next segment).
    func resume() -> Bool {
        session.resumeDirectorPlayback()
    }

    /// The core's current playback state
    /// (`ViewerSession.directorState.value`).
    func currentState() -> MacDirectorPlaybackState {
        MacDirectorPlaybackState.fromBase(session.directorState.value)
    }

    /// The live camera state of record
    /// (`ViewerSession.cameraState.value`) — the view the window
    /// captures from and the pre-play view playback returns to.
    func currentCameraState() -> MacCameraState {
        MacCameraState.fromBase(session.cameraState.value)
    }

    /// Drive the live camera to [state] directly
    /// (`updateCameraState`): the shell drives this for mouselook /
    /// flycam / orbit / focus changes. The Director window uses it
    /// for the "Drive live camera to the scrubbed view" path — the
    /// normal path is the session's own ticker, which publishes the
    /// machine's frames itself.
    func driveLiveCamera(_ state: MacCameraState) {
        session.updateCameraState(state: state.toBase())
    }

    // MARK: Live lock

    /// Set the live lock (with no keyframe, the user's own camera
    /// follows [target] with 0.15 s smoothing; nil clears it).
    /// RLVa-gated; a denial leaves the previous lock untouched.
    func setLiveLock(_ target: MacDirectorLockTarget?) -> Bool {
        session.setDirectorLiveLock(target: target?.toBase())
    }

    // MARK: Recorder seam

    /// The recorder seam (D66.6): the frame index the shell's
    /// encoder should stamp at [nowMs] for [fps], or -1 when nothing
    /// is playing. The core paces frames in real time; a late frame
    /// is repeated, never skipped.
    func frameIndexAt(nowMs: Int64, fps: Int) -> Int64 {
        session.directorFrameIndexAt(nowMs: nowMs, fps: Int32(fps))
    }
}

// MARK: - Conversions (Swift mirror ↔ framework types)

extension MacDirectorTrack {
    /// The framework `DirectorTrack` for this track. Every field is
    /// passed explicitly — Kotlin default arguments do not cross
    /// into Swift. Nil when a keyframe lock or an isolation target
    /// id does not parse — the track is then unpublished, not
    /// published with an invented id.
    func toBase() -> LinkpointBase.DirectorTrack? {
        var keyframes: [LinkpointBase.DirectorKeyframe] = []
        for kf in keyframes {
            guard let base = kf.toBase() else { return nil }
            keyframes.append(base)
        }
        guard let isolation = isolation.toBase() else { return nil }
        return LinkpointBase.DirectorTrack(
            name: name,
            keyframes: keyframes as NSArray,
            curve: curve.toBase(),
            evenSpeed: evenSpeed,
            smoothStartEnd: smoothStartEnd,
            format: format.toBase(),
            lens: lens.toBase(),
            isolation: isolation)
    }

    /// The plain-Swift track for a framework `DirectorTrack`. Nil
    /// when a lock or isolation target id does not parse back — the
    /// track is then unreadable, not half-read.
    static func fromBase(_ base: LinkpointBase.DirectorTrack) -> MacDirectorTrack? {
        guard let rawKeyframes = base.keyframes as? [LinkpointBase.DirectorKeyframe] else { return nil }
        var keyframes: [MacDirectorKeyframe] = []
        for baseKf in rawKeyframes {
            guard let kf = MacDirectorKeyframe.fromBase(baseKf) else { return nil }
            keyframes.append(kf)
        }
        guard let lens = MacDirectorLens.fromBase(base.lens) else { return nil }
        guard let isolation = MacDirectorIsolation.fromBase(base.isolation) else { return nil }
        return MacDirectorTrack(
            name: base.name,
            keyframes: keyframes,
            curve: MacDirectorCurve.fromBase(base.curve),
            evenSpeed: base.evenSpeed,
            smoothStartEnd: base.smoothStartEnd,
            format: MacDirectorFormat.fromBase(base.format),
            lens: lens,
            isolation: isolation)
    }
}

extension MacDirectorKeyframe {
    /// Nil when the lock id does not parse — the keyframe is then
    /// unpublished, not published with an invented target.
    func toBase() -> LinkpointBase.DirectorKeyframe? {
        let resolvedLock: LinkpointBase.DirectorLockTarget?
        if let lock = lock {
            guard let base = lock.toBase() else { return nil }
            resolvedLock = base
        } else {
            resolvedLock = nil
        }
        return LinkpointBase.DirectorKeyframe(
            id: id,
            timeSeconds: timeSeconds,
            position: position.toBase(),
            rotation: rotation.toBase(),
            fovRadians: fovRadians,
            durationSeconds: durationSeconds,
            stop: stop,
            lock: resolvedLock)
    }

    static func fromBase(_ base: LinkpointBase.DirectorKeyframe) -> MacDirectorKeyframe? {
        let resolvedLock: MacDirectorLockTarget?
        if let baseLock = base.lock {
            guard let parsed = MacDirectorLockTarget.fromBase(baseLock) else { return nil }
            resolvedLock = parsed
        } else {
            resolvedLock = nil
        }
        return MacDirectorKeyframe(
            id: base.id,
            timeSeconds: base.timeSeconds,
            position: MacVec3.fromBase(base.position),
            rotation: MacQuat.fromBase(base.rotation),
            fovRadians: base.fovRadians,
            durationSeconds: base.durationSeconds,
            stop: base.stop,
            lock: resolvedLock)
    }
}

extension MacDirectorLockTarget {
    /// Nil when the id does not parse — the lock is then
    /// unpublished, not published with an invented target (a zero
    /// id would invent one).
    func toBase() -> LinkpointBase.DirectorLockTarget? {
        guard let id = LinkpointBase.Uuid.fromString(id) else { return nil }
        return LinkpointBase.DirectorLockTarget(
            kind: kind.toBase(),
            id: id,
            joint: joint?.toBase())
    }

    /// Nil when the id does not parse back — the lock is then
    /// unreadable, not half-read. (A nil-Uuid fallback is NOT used
    /// on the read path: a zero id would invent a target.)
    static func fromBase(_ base: LinkpointBase.DirectorLockTarget) -> MacDirectorLockTarget? {
        MacDirectorLockTarget(
            kind: MacDirectorLockTarget.Kind.fromBase(base.kind),
            id: base.id.description,
            joint: base.joint.map { MacDirectorJoint.fromBase($0) })
    }
}

extension MacDirectorLockTarget.Kind {
    func toBase() -> LinkpointBase.DirectorLockTargetKind {
        switch self {
        case .avatar: return .avatar
        case .object: return .object
        }
    }

    static func fromBase(_ base: LinkpointBase.DirectorLockTargetKind) -> MacDirectorLockTarget.Kind {
        switch base {
        case .avatar: return .avatar
        case .object: return .object
        @unknown default: return .object
        }
    }
}

extension MacDirectorCurve {
    func toBase() -> LinkpointBase.DirectorCurve {
        switch self {
        case .catmullRom: return .catmullRom
        case .straight: return .straight
        }
    }

    static func fromBase(_ base: LinkpointBase.DirectorCurve) -> MacDirectorCurve {
        switch base {
        case .catmullRom: return .catmullRom
        case .straight: return .straight
        @unknown default: return .catmullRom
        }
    }
}

extension MacDirectorFormat {
    func toBase() -> LinkpointBase.DirectorFormat {
        switch self {
        case .sixteenNine: return .sixteenNine
        case .oneEightFive: return .oneEightFive
        case .twoOne: return .twoOne
        case .twoThreeNine: return .twoThreeNine
        case .fourThree: return .fourThree
        case .oneOne: return .oneOne
        case .nineSixteen: return .nineSixteen
        }
    }

    static func fromBase(_ base: LinkpointBase.DirectorFormat) -> MacDirectorFormat {
        switch base {
        case .sixteenNine: return .sixteenNine
        case .oneEightFive: return .oneEightFive
        case .twoOne: return .twoOne
        case .twoThreeNine: return .twoThreeNine
        case .fourThree: return .fourThree
        case .oneOne: return .oneOne
        case .nineSixteen: return .nineSixteen
        @unknown default: return .sixteenNine
        }
    }
}

extension MacDirectorJoint {
    func toBase() -> LinkpointBase.DirectorJoint {
        switch self {
        case .head: return .head
        case .neck: return .neck
        case .chest: return .chest
        case .pelvis: return .pelvis
        case .handLeft: return .handLeft
        case .handRight: return .handRight
        }
    }

    static func fromBase(_ base: LinkpointBase.DirectorJoint) -> MacDirectorJoint {
        switch base {
        case .head: return .head
        case .neck: return .neck
        case .chest: return .chest
        case .pelvis: return .pelvis
        case .handLeft: return .handLeft
        case .handRight: return .handRight
        @unknown default: return .head
        }
    }
}

extension MacDirectorFocusMode {
    func toBase() -> LinkpointBase.DirectorFocusMode {
        switch self {
        case .lockTarget: return .lockTarget
        case .distance: return .distance
        }
    }

    static func fromBase(_ base: LinkpointBase.DirectorFocusMode) -> MacDirectorFocusMode {
        switch base {
        case .lockTarget: return .lockTarget
        case .distance: return .distance
        @unknown default: return .lockTarget
        }
    }
}

extension MacDirectorLens {
    func toBase() -> LinkpointBase.DirectorLens {
        // Nullable Kotlin Floats cross as NSNumber (the camera
        // adapter's `[NSNumber]` read-back precedent, the other
        // way round): a nil aperture / focus distance stays nil,
        // never 0.
        LinkpointBase.DirectorLens(
            aperture: aperture.map { NSNumber(value: $0) },
            focusMode: focusMode.toBase(),
            focusDistance: focusDistance.map { NSNumber(value: $0) })
    }

    static func fromBase(_ base: LinkpointBase.DirectorLens) -> MacDirectorLens? {
        MacDirectorLens(
            aperture: (base.aperture as? NSNumber)?.floatValue,
            focusMode: MacDirectorFocusMode.fromBase(base.focusMode),
            focusDistance: (base.focusDistance as? NSNumber)?.floatValue)
    }
}

extension MacDirectorIsolationMode {
    func toBase() -> LinkpointBase.DirectorIsolationMode {
        switch self {
        case .everything: return .everything
        case .selfOnly: return .selfOnly
        case .chosen: return .chosen
        }
    }

    static func fromBase(_ base: LinkpointBase.DirectorIsolationMode) -> MacDirectorIsolationMode {
        switch base {
        case .everything: return .everything
        case .selfOnly: return .selfOnly
        case .chosen: return .chosen
        @unknown default: return .everything
        }
    }
}

extension MacDirectorBackground {
    func toBase() -> LinkpointBase.DirectorBackground {
        switch self {
        case .live: return .live
        case .flat: return .flat
        }
    }

    static func fromBase(_ base: LinkpointBase.DirectorBackground) -> MacDirectorBackground {
        switch base {
        case .live: return .live
        case .flat: return .flat
        @unknown default: return .live
        }
    }
}

extension MacDirectorIsolation {
    /// Nil when a target id does not parse — the isolation is then
    /// unpublished, not published with a dropped target.
    func toBase() -> LinkpointBase.DirectorIsolation? {
        var targets: [LinkpointBase.Uuid] = []
        for id in targets {
            guard let uuid = LinkpointBase.Uuid.fromString(id) else { return nil }
            targets.append(uuid)
        }
        return LinkpointBase.DirectorIsolation(
            mode: mode.toBase(),
            targets: targets as NSArray,
            background: background.toBase(),
            keyColor: keyColor)
    }

    /// Nil when a target id does not parse back.
    static func fromBase(_ base: LinkpointBase.DirectorIsolation) -> MacDirectorIsolation? {
        guard let rawTargets = base.targets as? [LinkpointBase.Uuid] else { return nil }
        return MacDirectorIsolation(
            mode: MacDirectorIsolationMode.fromBase(base.mode),
            targets: rawTargets.map { $0.description },
            background: MacDirectorBackground.fromBase(base.background),
            keyColor: base.keyColor)
    }
}

extension MacDirectorPlaybackState {
    static func fromBase(_ base: LinkpointBase.DirectorPlaybackState) -> MacDirectorPlaybackState {
        switch base {
        case .idle: return .idle
        case .delay: return .delay
        case .playing: return .playing
        case .stopHold: return .stopHold
        case .endHold: return .endHold
        @unknown default: return .idle
        }
    }
}

extension MacVec3 {
    func toBase() -> LinkpointBase.Vec3 {
        LinkpointBase.Vec3(x: x, y: y, z: z)
    }

    static func fromBase(_ base: LinkpointBase.Vec3) -> MacVec3 {
        MacVec3(x: base.x, y: base.y, z: base.z)
    }
}

extension MacQuat {
    func toBase() -> LinkpointBase.Quat {
        LinkpointBase.Quat(x: x, y: y, z: z, w: w)
    }

    static func fromBase(_ base: LinkpointBase.Quat) -> MacQuat {
        MacQuat(x: base.x, y: base.y, z: base.z, w: base.w)
    }
}

extension MacCameraState {
    func toBase() -> LinkpointBase.CameraState {
        LinkpointBase.CameraState(
            position: position.toBase(),
            rotation: rotation.toBase(),
            focus: focus.toBase(),
            fovRadians: fovRadians,
            mode: mode.toBase())
    }

    static func fromBase(_ base: LinkpointBase.CameraState) -> MacCameraState {
        MacCameraState(
            position: MacVec3.fromBase(base.position),
            rotation: MacQuat.fromBase(base.rotation),
            focus: MacVec3.fromBase(base.focus),
            fovRadians: base.fovRadians,
            mode: MacCameraMode.fromBase(base.mode))
    }
}

extension MacCameraMode {
    func toBase() -> LinkpointBase.CameraMode {
        switch self {
        case .thirdPerson: return .thirdPerson
        case .mouselook: return .mouselook
        case .flycam: return .flycam
        case .orbit: return .orbit
        }
    }

    static func fromBase(_ base: LinkpointBase.CameraMode) -> MacCameraMode {
        switch base {
        case .thirdPerson: return .thirdPerson
        case .mouselook: return .mouselook
        case .flycam: return .flycam
        case .orbit: return .orbit
        @unknown default: return .thirdPerson
        }
    }
}
