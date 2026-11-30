import Foundation
import simd

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides LinkpointBaseLoginService.swift)
// that touches the generated framework for animesh. It is written
// against the standard Kotlin/Native Obj-C export shapes for the base
// symbols named in docs/ANIMESH-MACOS.md — it has NOT been compiled
// against a built framework (no Xcode on this VM; base Apple targets
// UNVERIFIED), and `ViewerSession.connect` is not wired yet (cycle 1),
// so no live `ViewerSession` exists in the shell to construct this
// adapter with. The adapter takes the session as an init parameter
// on purpose: it cannot be used before a session exists, and it
// never opens a UDP circuit or a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm) and correct, in this
// file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `ViewerSession` — Kotlin `class ViewerSession` in
//     core/ViewerSession.kt; confirm the constructor's parameter
//     labels (http, scope, circuitFactory, clock, ...) before the
//     session cycle constructs one;
//   * `session.animesh` — public `val animesh: AnimeshStore`
//     (ViewerSession.kt:240); `AnimeshStore.objects` is a
//     `StateFlow<Map<Uuid, AnimeshObject>>` — confirm `.value`
//     surfaces as an NSDictionary keyed by `Uuid`, and how a
//     StateFlow is observed from Swift (a small Kotlin `collect`
//     helper may be needed; do NOT poll `.value` on a timer);
//   * `AnimeshObject` properties `objectId: Uuid`,
//     `rootLocalId: Int64`, `rigResolved: Bool` — and whether
//     Kotlin `Uuid.toString()` surfaces as `description`;
//   * `LinkpointBase.AnimeshSettings(allowLeftClick:maxLegalOffset:
//     maxLegalSize:debug:)` — Kotlin data class, Float fields;
//   * `setAnimeshSettings(settings:)` (ViewerSession.kt:4537);
//   * `requestAnimeshRig(localId:)` — Kotlin Long → Int64, returns
//     Bool (ViewerSession.kt:4583);
//   * `animeshPose(rootId:now:)` — Kotlin
//     `Map<String, JointPose>` → NSDictionary; `JointPose.rotation:
//     Quat` (x/y/z/w Float), `position: Vec3?` (nullable → optional);
//   * `animeshBounds(rootId:now:)` — Kotlin `Aabb?`, `Aabb.min/max:
//     Vec3` (x/y/z Float) (ViewerSession.kt:4557);
//   * `controlAvatarComplexityFor(id:)` → Int64? and
//     `complexityFor(id:)` → Int64? (ViewerSession.kt:4450-4453);
//   * `renderDecisionFor(id:visibilityRank:)` → `RenderDecision`
//     enum (FULL / IMPOSTER / SILHOUETTE / HIDDEN — Swift cases
//     `.full` / `.imposter` / `.silhouette` / `.hidden`);
//   * `animesh.isAnimesh(id:)` — the control-avatar test
//     (AnimeshStore, Animesh.kt).
// Do NOT work around a mismatch by re-implementing detection,
// ARC, or the pose feed in Swift: shared behaviour travels via
// linkpoint-base, always. Detection is the core's (the linkset
// root's 0x70 flag); the ObjectAnimation feed (High 30) is the
// core's; this adapter only reads the results.

import LinkpointBase

// MARK: - Plain-Swift values (the renderer consumes these, never Kotlin types)

/// One control avatar as the macOS renderer sees it: the animesh
/// root's identity, whether its rig has resolved, and its own ARC
/// total. `complexity` is the control avatar's OWN cost
/// (goldens 2770 for the base test scene) — attached roots
/// additionally join their owner's total in the core, so the shell
/// must never add this number to the owner's total a second time.
struct MacControlAvatar: Equatable, Identifiable {
    let id: String
    let rootLocalId: Int64
    let rigResolved: Bool
    /// Nil while the core has not computed the cost yet.
    let complexity: Int64?
}

/// One joint of an animesh pose, in plain Swift floats. Mirrors
/// base `JointPose` (AnimationPlayer.kt:21): a rotation quaternion
/// plus an optional position offset.
struct MacJointPose: Equatable {
    let rotation: SIMD4<Float>
    let position: SIMD3<Float>?
}

/// A pose-aware bound in the animesh's local space, in plain Swift
/// floats. Mirrors base `Aabb` (SkinningBounds.kt:130).
struct MacAnimeshBounds: Equatable {
    let min: SIMD3<Float>
    let max: SIMD3<Float>
}

/// The render decision for one control avatar, as the shell's
/// renderer consumes it. Mirrors base `RenderDecision`
/// (RenderMode.kt:86). For control avatars only the too-slow rule
/// can hide them — the U-57 hiding modes exempt them
/// (`RenderDecisionInputs.isControlAvatar`).
enum MacRenderDecision: Equatable {
    case full
    case imposter
    case silhouette
    case hidden
}

// MARK: - The adapter

/// The animesh half of the base session, behind a class the world
/// view drives once a session is connected. Constructed with the
/// live `ViewerSession` — never before one exists.
///
/// Threading: the core's flows and stores are read on the caller's
/// thread here; the session cycle owns deciding whether the world
/// view reads them on the main actor or a background queue, and
/// whether `animesh.objects` is observed via a Kotlin `collect`
/// helper (see the FIRST XCODE BUILD banner). This adapter adds no
/// thread of its own.
final class LinkpointBaseAnimeshAdapter {
    private let session: LinkpointBase.ViewerSession

    init(session: LinkpointBase.ViewerSession) {
        self.session = session
    }

    // MARK: Settings

    /// Push the shell's settings into the core
    /// (`ViewerSession.setAnimeshSettings`). The shell persists them
    /// (`AnimeshSettingsStore`); the core owns the shape and the
    /// defaults. Call on connect and after every Settings-window
    /// change while connected.
    func applySettings(_ settings: MacAnimeshSettings) {
        session.setAnimeshSettings(
            settings: LinkpointBase.AnimeshSettings(
                allowLeftClick: settings.allowLeftClick,
                maxLegalOffset: settings.maxLegalOffset,
                maxLegalSize: settings.maxLegalSize,
                debug: settings.debug))
    }

    // MARK: Control avatars

    /// The region's known animesh roots right now, as control
    /// avatars. The ObjectAnimation feed (High 30) drives their
    /// poses in the core; this snapshot is for the renderer and the
    /// U-57 warning bar only.
    ///
    /// FIRST XCODE BUILD: confirm the `StateFlow.value` /
    /// NSDictionary bridging spelled here (see the banner). If the
    /// generated header does not expose the map, read it through a
    /// small Kotlin helper in the base instead of re-deriving the
    /// set from the scene in Swift.
    func controlAvatars() -> [MacControlAvatar] {
        // Kotlin Map surfaces as NSDictionary; iterate it as such
        // rather than assuming a Swift-dictionary cast.
        guard let objects = session.animesh.objects.value as? NSDictionary else {
            return []
        }
        var out: [MacControlAvatar] = []
        out.reserveCapacity(objects.count)
        for case let (key as LinkpointBase.Uuid, record as LinkpointBase.AnimeshObject) in objects {
            out.append(MacControlAvatar(
                id: record.objectId.description,
                rootLocalId: record.rootLocalId,
                rigResolved: record.rigResolved,
                complexity: session.controlAvatarComplexityFor(id: key)?.int64Value))
        }
        return out.sorted { $0.id < $1.id }
    }

    /// True when `id` is a known animesh root's full id — the
    /// control-avatar test (`AnimeshStore.isAnimesh`). The shell
    /// uses this to route a scene object to the control-avatar draw
    /// path instead of the attachment path.
    func isControlAvatar(id: LinkpointBase.Uuid) -> Bool {
        session.animesh.isAnimesh(id: id)
    }

    // MARK: Rig, pose, bounds

    /// Resolve one animesh root's rig: fetch the root mesh asset and
    /// resolve its skin against the avatar skeleton
    /// (`ViewerSession.requestAnimeshRig`). `localId` may name the
    /// root or any of its children — the core resolves the linkset
    /// root first. Returns false when the object is unknown, not
    /// part of a known animesh, not a mesh, or its rig is already
    /// resolved. Call only while the record's `rigResolved` is
    /// false — the store's settle signal (Animesh.kt).
    @discardableResult
    func requestRig(localId: Int64) -> Bool {
        session.requestAnimeshRig(localId: localId)
    }

    /// The blended joint pose of one animesh root — the
    /// subject-generic pose with the root's full id as the subject,
    /// driven by the ObjectAnimation feed
    /// (`ViewerSession.animeshPose`).
    ///
    /// - Parameter now: seconds on the session's animation clock —
    ///   the same value the shell passes to the avatar pose path.
    ///   The core's `animationNow()` is private (ViewerSession.kt:
    ///   2861), so the session cycle must define how the shell learns
    ///   the animation origin; do NOT pass wall-clock time here.
    func pose(rootId: LinkpointBase.Uuid, now: Double) -> [String: MacJointPose] {
        // Kotlin Map<String, JointPose> surfaces as NSDictionary.
        guard let raw = session.animeshPose(rootId: rootId, now: now) as? NSDictionary else {
            return [:]
        }
        var out: [String: MacJointPose] = [:]
        out.reserveCapacity(raw.count)
        for case let (joint as String, jointPose as LinkpointBase.JointPose) in raw {
            let rotation = jointPose.rotation
            let position = jointPose.position.map { SIMD3<Float>($0.x, $0.y, $0.z) }
            out[joint] = MacJointPose(
                rotation: SIMD4<Float>(rotation.x, rotation.y, rotation.z, rotation.w),
                position: position)
        }
        return out
    }

    /// The exact pose-aware bound of one animesh root's rigged mesh,
    /// in the animesh's local space (`ViewerSession.animeshBounds`).
    /// Nil while the mesh has not arrived or the rig is unresolved:
    /// the shell draws the animesh UNCULED until then — never
    /// culled, never hidden. That nil-means-unculled rule is the
    /// bounds-culling contract; the culling itself lands with the
    /// renderer cycle.
    ///
    /// - Parameter now: seconds on the session's animation clock,
    ///   as in `pose(rootId:now:)`.
    func bounds(rootId: LinkpointBase.Uuid, now: Double) -> MacAnimeshBounds? {
        guard let raw = session.animeshBounds(rootId: rootId, now: now) else {
            return nil
        }
        return MacAnimeshBounds(
            min: SIMD3<Float>(raw.min.x, raw.min.y, raw.min.z),
            max: SIMD3<Float>(raw.max.x, raw.max.y, raw.max.z))
    }

    // MARK: Cost and render decision

    /// This animesh root's own ARC total
    /// (`ViewerSession.controlAvatarComplexityFor`) — the number the
    /// U-57 warning bar's animesh line shows. Nil while the core
    /// has not computed it yet.
    func controlAvatarComplexity(rootId: LinkpointBase.Uuid) -> Int64? {
        session.controlAvatarComplexityFor(id: rootId)?.int64Value
    }

    /// The pure render decision for one control avatar at a
    /// shell-supplied visibility rank (self = 1;
    /// `ViewerSession.renderDecisionFor`). The decision reads the
    /// control avatar's own complexity through the core's
    /// `complexityFor` fallback, so its own cap can fire.
    func renderDecision(rootId: LinkpointBase.Uuid, visibilityRank: Int) -> MacRenderDecision {
        switch session.renderDecisionFor(id: rootId, visibilityRank: Int32(visibilityRank)) {
        case .full: return .full
        case .imposter: return .imposter
        case .silhouette: return .silhouette
        case .hidden: return .hidden
        @unknown default: return .hidden
        }
    }
}
