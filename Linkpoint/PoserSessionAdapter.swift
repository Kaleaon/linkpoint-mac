import Foundation
import Observation
import SwiftUI

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides LinkpointBaseLoginService.swift)
// that touches the generated framework for the photo studio. It is
// written against the standard Kotlin/Native Obj-C export shapes for
// the base symbols named in docs/PHOTO-STUDIO-MACOS.md — it has
// NOT been compiled against a built framework (no Xcode on this VM;
// base Apple targets UNVERIFIED), and no live `ViewerSession` exists
// in the shell yet, so no live session exists to construct this
// adapter with. The adapter takes the session as an attach parameter
// on purpose: it cannot be used before a session exists, and it
// never opens a UDP circuit or a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm: Kotlin/Native derives it
// from the base project name `linkpoint-base`, so it may arrive as
// `LinkpointBase` or `linkpoint_base`) and correct, in this file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `ViewerSession.poser` — public `val poser: Poser`
//     (ViewerSession.kt:442); `ViewerSession.photoSettings` —
//     public `val photoSettings: StateFlow<PhotoSettings>` (:445-446);
//   * `ViewerSession.selfId` — public `val selfId: Uuid?` (:719):
//     the subject id every poser verb below needs (the Kotlin
//     default `subjectId = agentId` does NOT cross into Swift —
//     Kotlin default arguments are not visible there, so the
//     adapter passes `selfId` explicitly, and no-ops while it is
//     nil, i.e. before login completes);
//   * `ViewerSession.posedPose(subjectId:now:)` (:2922 — the
//     renderer seam; this adapter never calls it, the world view
//     samples it when it lands; `now` has a Kotlin default and
//     must be passed explicitly in Swift);
//   * `ViewerSession.startPosing(subjectId:)` (:2928),
//     `.stopPosing(subjectId:)` (:2933),
//     `.isPosing(subjectId:)` (:2938),
//     `.setPoserJointRotation(subjectId:jointName:delta:zeroBase:)`
//     (:2941), `.setPoserJointPosition(subjectId:jointName:delta:)`
//     (:2945), `.setPoserJointScale(subjectId:jointName:delta:)`
//     (:2949), `.clearPoserJoint(subjectId:jointName:)` (:2953),
//     `.clearPoserJoints(subjectId:)` (:2957),
//     `.mirrorPoserJointTo(subjectId:fromJoint:toJoint:)` (:2960),
//     `.clonePoserJointTo(subjectId:fromJoint:toJoint:)` (:2964),
//     `.swapPoserJoints(subjectId:aJoint:bJoint:)` (:2968),
//     `.undoPoserChange(subjectId:)` (:2972),
//     `.redoPoserChange(subjectId:)` (:2976),
//     `.poserToRest(subjectId:)` (:2980),
//     `.capturePoseMotionStates(subjectId:)` (:2984),
//     `.poseMotionStates(subjectId:)` (:2988 — returns
//     `List<MotionState>`), `.savePose(subjectId:)` (:2996 —
//     returns the LLSD-XML `String`), `.loadPose(subjectId:xml:)`
//     (:3006 — returns `Bool`), `.startPoseAnimations(subjectId:)`
//     (:3018), `.setLegacyPoseAnimation(id:)` (:3032),
//     `.legacyPoseAnimation()` (:3042 — returns `Uuid?`),
//     `.savePoserPreset(name:subjectId:)` (:3045),
//     `.loadPoserPreset(name:subjectId:)` (:3051 — returns `Bool`),
//     `.deletePoserPreset(name:)` (:3057 — returns `Bool`),
//     `.poserPresets()` (:3060 — returns `Set<String>`),
//     `.setPhotoSettings(settings:)` (:3063),
//     `.updatePhotoSettings(transform:)` (:3068 — a Kotlin
//     function-type parameter; confirm the Swift closure shape);
//   * `Poser.MAX_UNDO` (64), `Poser.INTERPOLATION_TIME` (0.25),
//     `Poser.CLOSE_ENOUGH` (1e-6), `Poser.POSE_FORMAT`
//     ("linkpoint-pose"), `Poser.POSE_VERSION` (1) — Kotlin
//     companion constants; confirm whether they surface as
//     `Poser.companion.maxUndo` / `.interpolationTime` /
//     `.closeEnough` / `.poseFormat` / `.poseVersion` (the
//     `Messages.*.companion` precedent) or as statics;
//   * `Quat` / `Vec3` — Kotlin data classes (scene/Math.kt):
//     confirm the constructor labels and order (`x`, `y`, `z`,
//     `w` for Quat; `x`, `y`, `z` for Vec3) and that the Float
//     fields cross as Swift `Float`;
//   * `PhotoSettings` + `DepthOfFieldSettings` /
//     `LensFlareSettings` / `VignetteSettings` /
//     `BlackAndWhiteSettings` / `MotionBlurSettings` /
//     `ShadowDistanceSettings` — Kotlin data classes
//     (scene/PhotoTools.kt): confirm each constructor's labels
//     and order (see docs/PHOTO-STUDIO-MACOS.md §3 for the field
//     lists) — Kotlin default arguments do NOT cross into Swift,
//     so every field is passed explicitly here, nils included.
//     Nullable Kotlin primitives (`Float?`, `Int?`) are passed
//     here as `NSNumber?` (the standard Kotlin/Native Obj-C
//     mapping for a boxed primitive) and a nullable
//     `List<Float>?` as `[NSNumber]?` — confirm the mapping
//     holds for these classes, and that a nil `NSNumber?` reads
//     in Kotlin as a null (not as 0);
//   * `Uuid.companion.fromString(_:)` — the strict-canonical
//     parse (base docs/UUID-DECISION.md); confirm the companion
//     shape, and whether `Uuid.toString()` surfaces as
//     `description` (the Animesh adapter precedent uses
//     `.description` on the Uuid it reads);
//   * `Set<String>` → NSSet bridging for `poserPresets()`;
//     `List<MotionState>` → NSArray bridging for
//     `poseMotionStates()` (only its count is read here).
// Do NOT work around a mismatch by re-implementing the poser
// engine, the interpolation, the undo stack, the mirror/clone/
// swap rules, or the LLSD serial form in Swift: shared behaviour
// travels via linkpoint-base, always. The shell reads the core's
// results and hands the core the actions; the per-account files
// hold the core's own bytes.

import LinkpointBase

// MARK: - The adapter

/// The photo-studio half of the base session, behind a class
/// the Settings window's Poser pane and Photo Tools pane drive
/// once a session is connected. Attached with the live
/// `ViewerSession` — never before one exists.
///
/// Threading: the core owns the poser engine, the interpolation
/// loop, the undo stack, and the pose record (the session's own
/// pose sampling — `ViewerSession.posedPose`); this adapter adds
/// no thread of its own. Pose files are written on the main
/// actor: one save per change, atomic, from the core's own
/// `savePose()` string.
///
/// Account: the adapter follows the login like the Animation
/// Override adapter — a new account loads that account's pose
/// list into the pane; a logout clears the live read-out but
/// never the files, and never clears the core's overrides
/// itself. Unlike AO, NOTHING is auto-applied on login: a pose
/// file is loaded only when the user asks for it in the pane,
/// because applying a pose moves their avatar.
///
/// Wire: none — the poser sends only ordinary AgentAnimation
/// START/STOP (the legacy pose animation path, plus the loaded
/// pose's captured motion states, both batched through the
/// session's own send). This adapter opens no circuit and sends
/// no message itself.
@MainActor
@Observable
final class MacPoserSessionAdapter {

    /// True while a live session is attached. The panes read
    /// "Not connected" until the session cycle attaches one.
    private(set) var isConnected: Bool = false
    /// True while the self avatar has a live posing session in
    /// the core (`ViewerSession.isPosing`). False while no
    /// session is attached.
    private(set) var isPosing: Bool = false
    /// The legacy pose animation currently started on self, as
    /// a UUID string, or nil when none. Nil while no session
    /// is attached.
    private(set) var legacyPoseAnimationId: String?
    /// The preset names saved in this session (the core session
    /// store — they die with the session, they are not files).
    /// Empty while no session is attached.
    private(set) var presetNames: [String] = []
    /// How many motion states the last capture recorded (0
    /// when never captured). The pane shows this next to the
    /// "Start captured animations" button.
    private(set) var motionStateCount: Int = 0
    /// The last load / save / apply failure, in plain words, or
    /// nil when the last action succeeded. The panes show this;
    /// they never show a stack trace.
    private(set) var lastError: String?

    /// The account the pose files belong to, or nil when signed
    /// out. Set by the app on login change.
    private(set) var account: String?

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?

    // MARK: - Session cycle

    /// Attach the live session. The session cycle calls this
    /// once a `ViewerSession` exists. Attach loads nothing and
    /// applies nothing — a pose is only ever applied when the
    /// user asks for it in the pane. Until then the adapter
    /// holds no read-out and the panes never apply.
    func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        setConnected(true)
        refreshReadout()
    }

    /// Detach on logout / teardown. The read-out clears with
    /// the session; the pose files are untouched, and the core's
    /// overrides are left as-is: the next login poses its own
    /// avatar over them. (The core itself clears the poser on
    /// disconnect — `ViewerSession` teardown calls
    /// `poser.clear()` — so a stale pose never survives a logout.)
    func detach() {
        session = nil
        setConnected(false)
        setPosing(false)
        setLegacyPoseAnimationId(nil)
        setPresetNames([])
        setMotionStateCount(0)
        noteError(nil)
    }

    /// Alias the session window's Log Out path uses, matching
    /// the other adapters' `resetOnDisconnected` spelling.
    func resetOnDisconnected() {
        detach()
    }

    // MARK: - Account

    /// Point the adapter at an account (called when the login
    /// changes): the pane's pose list re-reads from that
    /// account's folder. The read-out mirror clears — the app
    /// does NOT auto-apply a pose for the new account (see the
    /// class doc). Signed out it holds no poses and writes
    /// nothing. This method touches no core state itself.
    func setAccount(_ account: String?) {
        if self.account != account { self.account = account }
        noteError(nil)
    }

    /// Push stored photo settings into the core — the session
    /// cycle's apply path (the LOD `lodFactor` pattern): the
    /// app calls this after `attach(session:)` and after
    /// `setAccount(_:)`, and the Photo Tools pane's onChange
    /// calls it on every settings change. A repeated call with
    /// the same value is a no-op — the core's `setPhotoSettings`
    /// replaces the StateFlow value, and the Filament layer
    /// re-reads it; the mirror must not re-apply a value the
    /// core already holds, so the adapter keeps the last value
    /// it pushed and skips an identical one.
    func applyPhotoSettings(_ settings: MacPhotoSettings) {
        guard settings != lastAppliedPhotoSettings else { return }
        lastAppliedPhotoSettings = settings
        session?.setPhotoSettings(settings: macPhotoCoreSettings(settings))
    }

    /// The last photo settings pushed into the core, or nil
    /// when nothing has been pushed yet (a fresh attach pushes
    /// the stored settings once, even when they are the viewer
    /// defaults — the core starts at `PhotoSettings.DEFAULT`,
    /// so the first push is the pane's truth, not a change).
    @ObservationIgnored private var lastAppliedPhotoSettings: MacPhotoSettings?

    // MARK: - Poser verbs (the session surface, ViewerSession.kt:2922-3060)

    /// The self avatar's id, or nil while the session has not
    /// finished logging in. Every poser verb below needs it:
    /// the Kotlin default `subjectId = agentId` does not cross
    /// into Swift, so a nil here makes the verb a no-op (the
    /// pane shows "Not connected" rather than a half-pose).
    private var selfId: LinkpointBase.Uuid? {
        session?.selfId
    }

    /// Begin posing the self avatar: creates its live posing
    /// session in the core. No wire traffic. A repeat call is
    /// harmless — the core's `session()` returns the live one.
    func startPosing() {
        guard let selfId else { return }
        session?.startPosing(subjectId: selfId)
        refreshReadout()
    }

    /// Stop posing the self avatar: drops its overrides and
    /// interpolation state in the core. No wire traffic.
    func stopPosing() {
        guard let selfId else { return }
        session?.stopPosing(subjectId: selfId)
        refreshReadout()
    }

    /// Set one joint's rotation delta, from the pane's XYZ
    /// Euler degrees (the viewer's maya XYZ order —
    /// `MacQuat.fromEulerXYZDegrees`). False (recorded as an
    /// error) on an unknown joint name — the picker only offers
    /// table names, so this is the core's guard, not the pane's
    /// path. An identity delta clears the joint's rotation
    /// entry (the core's rule). Posing starts implicitly: the
    /// core creates the session on first use, so the pane does
    /// not need a separate "start posing" step before editing.
    func setJointRotation(jointName: String, eulerDegrees: MacVec3, zeroBase: Bool = false) {
        guard let session, let selfId else { return }
        let ok = session.setPoserJointRotation(
            subjectId: selfId,
            jointName: jointName,
            delta: macCoreQuat(MacQuat.fromEulerXYZDegrees(eulerDegrees)),
            zeroBase: zeroBase)
        if !ok {
            noteError("“\(jointName)” is not a poseable joint.")
        } else {
            noteError(nil)
            setPosing(true)
        }
    }

    /// Set one joint's position delta (nil clears it).
    func setJointPosition(jointName: String, delta: MacVec3?) {
        guard let session, let selfId else { return }
        let ok = session.setPoserJointPosition(
            subjectId: selfId,
            jointName: jointName,
            delta: delta.map { macCoreVec3($0) })
        if !ok {
            noteError("“\(jointName)” is not a poseable joint.")
        } else {
            noteError(nil)
            setPosing(true)
        }
    }

    /// Set one joint's scale delta (nil clears it). Saved by the
    /// core, NOT rendered — the core `JointPose` has no scale
    /// channel. The pane says so next to the scale steppers.
    func setJointScale(jointName: String, delta: MacVec3?) {
        guard let session, let selfId else { return }
        let ok = session.setPoserJointScale(
            subjectId: selfId,
            jointName: jointName,
            delta: delta.map { macCoreVec3($0) })
        if !ok {
            noteError("“\(jointName)” is not a poseable joint.")
        } else {
            noteError(nil)
            setPosing(true)
        }
    }

    /// Drop one joint's override entirely.
    func clearJoint(jointName: String) {
        guard let session, let selfId else { return }
        if !session.clearPoserJoint(subjectId: selfId, jointName: jointName) {
            noteError("“\(jointName)” has no override to clear.")
        } else {
            noteError(nil)
        }
    }

    /// Drop every override on the self avatar (keeps the posing session).
    func clearAllJoints() {
        guard let session, let selfId else { return }
        session.clearPoserJoints(subjectId: selfId)
        noteError(nil)
    }

    /// Mirror one joint's posed rotation onto another
    /// (Firestorm's `mirrorRotationFrom`: the source's target
    /// rotation is reflected — its x and z quaternion
    /// components negated — and stored on the target as the
    /// delta that reproduces it against the target's base).
    func mirrorJoint(from fromJoint: String, to toJoint: String) {
        guard let session, let selfId else { return }
        if !session.mirrorPoserJointTo(subjectId: selfId, fromJoint: fromJoint, toJoint: toJoint) {
            noteError("Cannot mirror “\(fromJoint)” onto “\(toJoint)” — check both joints are poseable.")
        } else {
            noteError(nil)
        }
    }

    /// Copy one joint's posed rotation onto another (Firestorm's
    /// `cloneRotationFrom`).
    func cloneJoint(from fromJoint: String, to toJoint: String) {
        guard let session, let selfId else { return }
        if !session.clonePoserJointTo(subjectId: selfId, fromJoint: fromJoint, toJoint: toJoint) {
            noteError("Cannot copy “\(fromJoint)” onto “\(toJoint)” — check both joints are poseable.")
        } else {
            noteError(nil)
        }
    }

    /// Exchange two joints' posed rotations (Firestorm's
    /// `swapRotationWith`).
    func swapJoints(_ aJoint: String, _ bJoint: String) {
        guard let session, let selfId else { return }
        if !session.swapPoserJoints(subjectId: selfId, aJoint: aJoint, bJoint: bJoint) {
            noteError("Cannot swap “\(aJoint)” and “\(bJoint)” — check both joints are poseable.")
        } else {
            noteError(nil)
        }
    }

    /// Undo the last poser change (whole-map snapshot, bounded
    /// to 64 in the core). False when there is nothing to undo.
    func undo() {
        guard let session, let selfId else { return }
        if !session.undoPoserChange(subjectId: selfId) {
            noteError("Nothing to undo.")
        } else {
            noteError(nil)
        }
    }

    /// Redo the last undone poser change.
    func redo() {
        guard let session, let selfId else { return }
        if !session.redoPoserChange(subjectId: selfId) {
            noteError("Nothing to redo.")
        } else {
            noteError(nil)
        }
    }

    /// Pose every bone at its rest rotation — Firestorm's T-pose
    /// (rotations only, collision volumes untouched). The undo
    /// queue is cleared, as in Firestorm: a T-pose is a fresh
    /// start, not an edit, so there is nothing to undo back to.
    func toRest() {
        guard let session, let selfId else { return }
        session.poserToRest(subjectId: selfId)
        noteError(nil)
        setPosing(true)
    }

    /// Capture the animations currently posing the self avatar
    /// for the next pose save (Firestorm's
    /// `captureMotionStates`): one motion state per playing
    /// animation, with how long it has played. The capture
    /// replaces any earlier one; it is what `savePose` writes.
    func captureMotionStates() {
        guard let session, let selfId else { return }
        session.capturePoseMotionStates(subjectId: selfId)
        refreshReadout()
    }

    /// Start the loaded pose's captured animations on self, as
    /// one batched AgentAnimation message (Firestorm's
    /// `applyMotionStatesToPosingMotion`). No-op when no motion
    /// states are captured, or when not connected.
    func startPoseAnimations() {
        guard let session, let selfId else { return }
        session.startPoseAnimations(subjectId: selfId)
    }

    // MARK: - Pose files (the core owns the format — D-PS-9)

    /// Save the current pose to the account's file, serialised
    /// by the core's own `savePose()` (an LLSD-XML string — the
    /// shell stores it verbatim and never parses it). The write
    /// is atomic (a torn file must never be mistaken for a
    /// pose); the directory is created on first use. A failed
    /// save records the error and leaves the in-core pose alone.
    func savePoseFile(named name: String) {
        guard let session, let selfId, let account else {
            noteError("No account is signed in — the pose cannot be saved.")
            return
        }
        guard let url = MacPoseFile.fileURL(for: name, account: account) else {
            noteError("No account is signed in — the pose cannot be saved.")
            return
        }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try session.savePose(subjectId: selfId).write(
                to: url, atomically: true, encoding: .utf8)
            noteError(nil)
        } catch {
            noteError("Could not save the pose “\(name)”: \(error.localizedDescription)")
        }
    }

    /// Load a pose from the account's file, parsed by the
    /// core's own `loadPose(xml:)` (a `linkpoint-pose` v1
    /// record, or a legacy absolute pose when the record has
    /// no version). False in the core — a missing file, a
    /// wrong format, an unknown version, a malformed entry —
    /// applies nothing and records the error. A loaded pose's
    /// captured motion states are restored to the session; call
    /// `startPoseAnimations()` to play them.
    func loadPoseFile(named name: String) {
        guard let session, let selfId, let account,
              let url = MacPoseFile.fileURL(for: name, account: account),
              let xml = try? String(contentsOf: url, encoding: .utf8) else {
            noteError("No saved pose named “\(name)” for this account.")
            return
        }
        if session.loadPose(subjectId: selfId, xml: xml) {
            noteError(nil)
            setPosing(true)
            refreshReadout()
        } else {
            noteError("“\(name)” is not a pose record — nothing was applied.")
        }
    }

    /// Delete one pose file. A missing file is not an error.
    func deletePoseFile(named name: String) {
        guard let account,
              let url = MacPoseFile.fileURL(for: name, account: account) else { return }
        try? FileManager.default.removeItem(at: url)
        noteError(nil)
    }

    /// The pose names on disk for the current account, by file
    /// name, sorted. Empty while signed out or before the first
    /// pose is saved — an empty pose list, never an error.
    func availablePoseNames() -> [String] {
        MacPoseFile.poseNames(for: account)
    }

    // MARK: - Legacy pose animation + presets

    /// Set the legacy pose animation on self (Firestorm's
    /// `FSPose::setPose`): a pose that IS an animation asset.
    /// The previous pose animation is stopped, then the new one
    /// starts, as one batched AgentAnimation message; nil clears
    /// the pose (stops it). No-op in the core when the requested
    /// pose is already the current one. The id is a UUID string;
    /// a non-UUID string records the error and changes nothing.
    func setLegacyPoseAnimation(id: String?) {
        guard let session else { return }
        guard let id else {
            session.setLegacyPoseAnimation(id: nil)
            refreshReadout()
            return
        }
        guard let uuid = macCoreUuidOrNil(id) else {
            noteError("“\(id)” is not a UUID — the legacy pose was not changed.")
            return
        }
        session.setLegacyPoseAnimation(id: uuid)
        noteError(nil)
        refreshReadout()
    }

    /// Save the current pose under a name in this session's
    /// preset store (the core holds it in memory; it dies with
    /// the session — it is NOT a file).
    func savePreset(named name: String) {
        guard let session, let selfId else { return }
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else {
            noteError("A preset needs a name.")
            return
        }
        session.savePoserPreset(name: name, subjectId: selfId)
        noteError(nil)
        refreshReadout()
    }

    /// Load the named preset onto the self avatar; false in the
    /// core when no preset of that name exists or the record is
    /// not a pose — then nothing is applied.
    func loadPreset(named name: String) {
        guard let session, let selfId else { return }
        if session.loadPoserPreset(name: name, subjectId: selfId) {
            noteError(nil)
            setPosing(true)
            refreshReadout()
        } else {
            noteError("No preset named “\(name)” in this session.")
        }
    }

    /// Delete the named preset from this session's store.
    func deletePreset(named name: String) {
        guard let session else { return }
        if session.deletePoserPreset(name: name) {
            noteError(nil)
            refreshReadout()
        } else {
            noteError("No preset named “\(name)” in this session.")
        }
    }

    // MARK: - Read-out

    /// Refresh the pane's read-out from the core. While no
    /// session is attached (or the session has not finished
    /// logging in, so `selfId` is nil) the read-out clears:
    /// a posing state without a subject id is not a state.
    func refreshReadout() {
        guard let session, let selfId else {
            setPosing(false)
            setLegacyPoseAnimationId(nil)
            setPresetNames([])
            setMotionStateCount(0)
            return
        }
        setPosing(session.isPosing(subjectId: selfId))
        setLegacyPoseAnimationId(session.legacyPoseAnimation()?.description)
        // The AO precedent: a Kotlin `Set<…>` crosses as a Swift
        // `Set<…>` (see `MacAnimationOverrideSessionAdapter`
        // `refreshReadout`); a Kotlin `List<…>` crosses as an
        // NSArray — only its count is read here.
        setPresetNames(((session.poserPresets() as? Set<String>) ?? []).sorted())
        setMotionStateCount((session.poseMotionStates(subjectId: selfId) as? [Any] ?? []).count)
    }
    // MARK: - Equality-suppressed tracked writes
    // (@Observable invalidates readers on equal assignment;
    // readout refresh / repeated errors and clears must not.)

    private func setConnected(_ value: Bool) {
        if isConnected != value { isConnected = value }
    }
    private func setPosing(_ value: Bool) {
        if isPosing != value { isPosing = value }
    }
    private func setLegacyPoseAnimationId(_ value: String?) {
        if legacyPoseAnimationId != value {
            legacyPoseAnimationId = value
        }
    }
    private func setPresetNames(_ value: [String]) {
        if presetNames != value { presetNames = value }
    }
    private func setMotionStateCount(_ value: Int) {
        if motionStateCount != value { motionStateCount = value }
    }
    private func noteError(_ value: String?) {
        if lastError != value { lastError = value }
    }
}

// MARK: - Swift ↔ core conversion (field for field, no behaviour)

/// The core `Quat` for a Swift quaternion. FIRST XCODE BUILD:
/// confirm the constructor labels and order (see the banner).
private func macCoreQuat(_ quat: MacQuat) -> LinkpointBase.Quat {
    LinkpointBase.Quat(x: quat.x, y: quat.y, z: quat.z, w: quat.w)
}

/// The core `Vec3` for a Swift vector. FIRST XCODE BUILD:
/// confirm the constructor labels and order (see the banner).
private func macCoreVec3(_ vec: MacVec3) -> LinkpointBase.Vec3 {
    LinkpointBase.Vec3(x: vec.x, y: vec.y, z: vec.z)
}

/// The core `Uuid` for a Swift UUID string, or nil when the
/// string is not a UUID. FIRST XCODE BUILD: confirm the
/// companion shape (see the banner) — the parse is
/// strict-canonical, so a non-canonical string must fail here
/// rather than reach the core.
private func macCoreUuidOrNil(_ string: String) -> LinkpointBase.Uuid? {
    LinkpointBase.Uuid.companion.fromString(string: string)
}

/// The core `PhotoSettings` for Swift photo settings. Every
/// field is passed explicitly — Kotlin default arguments do NOT
/// cross into Swift, so a nil here is the shell's "not
/// overridden", exactly the core's rule (null = the shell leaves
/// its own default alone; nothing here invents a Filament
/// default). FIRST XCODE BUILD: confirm each data-class
/// constructor's labels and order (see the banner).
private func macPhotoCoreSettings(_ settings: MacPhotoSettings) -> LinkpointBase.PhotoSettings {
    LinkpointBase.PhotoSettings(
        depthOfField: LinkpointBase.DepthOfFieldSettings(
            enabled: settings.depthOfFieldEnabled,
            focusDistance: settings.focusDistance.map { NSNumber(value: $0) },
            cocScale: settings.cocScale.map { NSNumber(value: $0) },
            maxApertureDiameter: settings.maxApertureDiameter.map { NSNumber(value: $0) },
            ringCount: settings.ringCount.map { NSNumber(value: Int32($0)) },
            maxCoc: settings.maxCoc.map { NSNumber(value: $0) }),
        lensFlare: LinkpointBase.LensFlareSettings(
            enabled: settings.lensFlareEnabled,
            starburst: settings.lensFlareStarburst.map { NSNumber(value: $0) },
            ghostCount: settings.lensFlareGhostCount.map { NSNumber(value: Int32($0)) },
            ghostSpacing: settings.lensFlareGhostSpacing.map { NSNumber(value: $0) },
            haloThickness: settings.lensFlareHaloThickness.map { NSNumber(value: $0) },
            haloRadius: settings.lensFlareHaloRadius.map { NSNumber(value: $0) },
            haloThreshold: settings.lensFlareHaloThreshold.map { NSNumber(value: $0) },
            chromaticAberration: settings.lensFlareChromaticAberration.map { NSNumber(value: $0) }),
        vignette: LinkpointBase.VignetteSettings(
            enabled: settings.vignetteEnabled,
            midPoint: settings.vignetteMidPoint.map { NSNumber(value: $0) },
            roundness: settings.vignetteRoundness.map { NSNumber(value: $0) },
            feather: settings.vignetteFeather.map { NSNumber(value: $0) },
            color: settings.vignetteColor.map { macCoreVec3($0) }),
        blackAndWhite: LinkpointBase.BlackAndWhiteSettings(
            enabled: settings.blackAndWhiteEnabled),
        motionBlur: LinkpointBase.MotionBlurSettings(
            enabled: settings.motionBlurEnabled,
            strength: settings.motionBlurStrength.map { NSNumber(value: $0) }),
        shadowDistance: LinkpointBase.ShadowDistanceSettings(
            shadowFar: settings.shadowFar.map { NSNumber(value: $0) },
            cascadeSplitPositions: settings.cascadeSplitPositions.map { $0.map { NSNumber(value: $0) } }))
}
