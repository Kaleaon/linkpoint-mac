import Foundation

// MARK: - Locomotion snapshot feed (D261 follow-up, mirror cycle 354) — macOS shell side
//
// The Android half (Linkpoint-Android feature commit
// `a60b1d1c` "feat(viewer): add new UI layout packs and
// movement preferences", v2.0.0.106):
// - `AoLocomotionState` + `detectSlot()`,
//   `core/tools/PresenceAndAo.kt:170–197` (blob
//   `983ef37b…`, 454 lines), read fresh this cycle at the
//   pinned rev — the local linkpoint-android tree is NOT
//   on the `a60b1d1c` line, so no working-tree grep was
//   used. The struct + `detectSlot()` were ALREADY
//   mirrored in cycle 339 as `MacClientAoLocomotionState`
//   (`MacClientAo.swift:259–288`); this file does NOT
//   re-define them. It supplies the FEED the trunk
//   builds the snapshot from — the piece cycle 339 left
//   open, because on the trunk the feed is the session's
//   job, not the AO's.
// - The publish site, `ViewerSession.setMovement`,
//   `core/ViewerSession.kt:5914–5952` (blob `f43ea556…`,
//   6,022 lines), read fresh this cycle at the pinned
//   rev. The locomotion `StateFlow` is `:245–247`
//   (public); the publish is `:5940–5949`; the seated
//   source is `followOwnAvatar` `:5965–5990`.
// - The consumer, `ClientAoController.evaluate(profile,
//   locomotion)`, `PresenceAndAo.kt:229`, and the
//   `ViewerHost` combine that re-evaluates on every
//   locomotion change (`ViewerHost.kt:467–477` +
//   `evaluateAoNow` `:1637–1646`). The macOS adapter
//   half of that already exists
//   (`MacClientAoSessionAdapter.evaluate`, cycle 339);
//   this file wires the feed INTO it — see
//   `evaluateFromCommand` / `updateSeated` there.
//
// This closes the cycle-339 locomotion-feed gap at
// CONTRACT level: on the trunk, FLY / HOVER / SIT /
// GROUND_SIT / RUN slots could not trigger on the
// shells because no shell built the snapshot the
// controller reads. The snapshot fields and the slot
// precedence now exist on macOS with the trunk's exact
// rules; which fields are LIVE today and which stay
// specified-but-unfed is stated in D-C354-2 below —
// nothing here is claimed live that has no source.
//
// macOS parameters throughout (DIFFERENT PARAMETERS
// RULE): the feed reads the macOS movement command
// (`MacMovementCommand`, cycle 346 — keyboard + mouse,
// AppKit key-down/up, virtual joystick, DPad) instead
// of the trunk's `setMovement` args, and the seated
// source is the future scene's parenting, not an
// Android scene graph. No session, no circuit, no login
// in this file — the feed is pure values, testable
// standalone. The adapter owns the session and the
// evaluate call; the world view (when it lands) owns
// the tick that drives both.

// MARK: - The feed (ViewerSession.setMovement publish, :5940–5949)

/// Builds `MacClientAoLocomotionState` snapshots from
/// the resolved movement command — the trunk's
/// `setMovement` publish, verbatim:
///
/// ```
/// val runActive = (fast || _alwaysRun.value)
///     && (forward != 0 || strafe != 0)
/// _locomotion.value = AoLocomotionState(
///     forward = forward, strafe = strafe, up = up,
///     turn = turn, isFlying = fly,
///     isRunning = runActive,
///     isSeated = _isSeated.value,
///     isGroundSitting =
///         (f and AgentControl.SIT_ON_GROUND) != 0L,
/// )
/// ```
///
/// The caller supplies the three values the command
/// does not carry: `alwaysRun` (the trunk's
/// `_alwaysRun`; macOS: `MacQuickPrefsSessionAdapter.
/// alwaysRun`, staged — base has no `alwaysRun`,
/// B344-1), `sitOnGround` (the trunk's `SIT_ON_GROUND`
/// control-flag bit; macOS: the shell knows it
/// REQUESTED a ground-sit, see D-C354-2), and
/// `isSeated` (the trunk's `_isSeated`; macOS: the
/// `MacSeatedStateTracker` below, fed by the scene).
enum MacLocomotionFeed {
    /// Publish one snapshot from one resolved command.
    /// Pure: the same inputs always give the same
    /// snapshot. `isRunning` follows the trunk exactly
    /// — run is only a run while actually moving
    /// (forward or strafe non-zero); standing still with
    /// run held is STAND, not RUN.
    static func publish(
        command: MacMovementCommand,
        alwaysRun: Bool,
        sitOnGround: Bool,
        isSeated: Bool
    ) -> MacClientAoLocomotionState {
        let isRunning = (command.fast || alwaysRun)
            && (command.forward != 0 || command.strafe != 0)
        return MacClientAoLocomotionState(
            forward: command.forward,
            strafe: command.strafe,
            up: command.up,
            turn: command.turn,
            isFlying: command.fly,
            isRunning: isRunning,
            isSeated: isSeated,
            isGroundSitting: sitOnGround
        )
    }
}

// MARK: - The seated tracker (ViewerSession.followOwnAvatar, :5965–5990)

/// Tracks seated-ness from scene parenting with the
/// trunk's pending-sit latch — `followOwnAvatar`
/// (`ViewerSession.kt:5965–5990`), verbatim:
///
/// ```
/// val parented = me.parentId != 0L
/// if (pending != null) {
///     if (parented == pending) {
///         pendingSitState = null
///         if (!parented) standUpLatchUntilMs = 0L
///         _isSeated.value = parented
///     } else if (now >= pendingSitUntilMs) {
///         pendingSitState = null
///         _isSeated.value = parented
///     }
/// } else {
///     _isSeated.value = parented
/// }
/// if (_locomotion.value.isSeated != _isSeated.value) {
///     _locomotion.update { it.copy(isSeated = _isSeated.value) }
/// }
/// ```
///
/// The pending state is set by the sit/stand request
/// sites, not by this tracker — `sitOn(targetId:)`
/// (`ViewerSession.kt:3025–3041`) and the RLVa `ForceSit`
//  (`:2994–3001`) set `pendingSitState = true` with a
//  3,000 ms deadline and clear the stand-up latch, and
//  `standUp()` (`:3043–3052`) and the RLVa
//  `ForceUnsit` (`:3002–3007`) set `pendingSitState =
//  false` with a 3,000 ms deadline and arm the 600 ms
//  stand-up latch. This tracker mirrors both halves:
//  the world view (or the sit-request adapter) calls
//  `noteSitRequested` / `noteStandRequested` when it
//  issues the request, and `observe(parented:nowMs:)`
//  on every scene update, exactly as the trunk's
//  `agentUpdateLoop` calls `followOwnAvatar`.
///
/// The stand-up latch (`standUpLatchUntilMs`) is part
/// of the trunk's `sendAgentUpdate`, not of the
/// snapshot: while the latch runs, the STAND_UP control
/// flag rides the agent update. This tracker exposes
/// `standUpLatchActive(nowMs:)` so the future send
/// path can apply it; the snapshot itself carries no
/// latch field — `isSeated` is the only seated value
/// the controller reads.
struct MacSeatedStateTracker {
    /// Sit-transition grace (ms) —
    /// `SIT_TRANSITION_GRACE_MS = 3_000L`.
    static let sitTransitionGraceMs: Int64 = 3_000
    /// Stand-up latch (ms) — `STAND_UP_LATCH_MS = 600L`.
    static let standUpLatchMs: Int64 = 600

    /// The last seated value published (`_isSeated`).
    private(set) var isSeated: Bool = false

    /// The pending sit/stand expectation, if a request
    /// is in flight (`pendingSitState`).
    private var pendingSitState: Bool?
    /// Wall-clock ms the pending expectation expires
    /// (`pendingSitUntilMs`).
    private var pendingSitUntilMs: Int64 = 0
    /// Wall-clock ms the stand-up latch runs to
    /// (`standUpLatchUntilMs`).
    private var standUpLatchUntilMs: Int64 = 0

    /// Note a sit request issued (the trunk's `sitOn`
    /// / RLVa `ForceSit` sites). Expect the avatar to
    /// become parented within the grace window, and
    /// publish seated at once — the trunk sets
    /// `_isSeated = true` immediately on request, and
    /// the latch only corrects it if the scene disagrees
    /// past the deadline.
    mutating func noteSitRequested(nowMs: Int64) {
        pendingSitState = true
        pendingSitUntilMs = nowMs + Self.sitTransitionGraceMs
        standUpLatchUntilMs = 0
        isSeated = true
    }

    /// Note a stand request issued (the trunk's
    /// `standUp` / RLVa `ForceUnsit` sites). Expect the
    /// avatar to become un-parented within the grace
    /// window, arm the 600 ms stand-up latch, and
    /// publish un-seated at once.
    mutating func noteStandRequested(nowMs: Int64) {
        pendingSitState = false
        pendingSitUntilMs = nowMs + Self.sitTransitionGraceMs
        standUpLatchUntilMs = nowMs + Self.standUpLatchMs
        isSeated = false
    }

    /// One scene update: `parented` is true when the
    /// own avatar's scene object has a non-zero parent
    /// id (`me.parentId != 0L`). Returns the published
    /// seated value. The pending expectation wins until
    /// the scene agrees with it or its deadline passes —
    /// a sit that never lands in the scene corrects
    /// itself to un-seated after 3,000 ms, never stuck.
    /// When the scene confirms an un-parented state the
    /// stand-up latch clears, exactly as the trunk's
    /// `if (!parented) standUpLatchUntilMs = 0L`.
    @discardableResult
    mutating func observe(parented: Bool, nowMs: Int64) -> Bool {
        if let pending = pendingSitState {
            if parented == pending {
                pendingSitState = nil
                if !parented { standUpLatchUntilMs = 0 }
                isSeated = parented
            } else if nowMs >= pendingSitUntilMs {
                pendingSitState = nil
                isSeated = parented
            }
        } else {
            isSeated = parented
        }
        return isSeated
    }

    /// True while the stand-up latch runs — the future
    /// send path ORs the STAND_UP control flag into the
    /// agent update while this holds (the trunk's
    /// `sendAgentUpdate`: `clock() <
    /// standUpLatchUntilMs`).
    func standUpLatchActive(nowMs: Int64) -> Bool {
        nowMs < standUpLatchUntilMs
    }

    /// Clear on disconnect / teardown (the trunk's
    /// disconnect reset, `:5871–5873` + `:739`): no
    /// pending expectation, no latch, un-seated.
    mutating func reset() {
        pendingSitState = nil
        pendingSitUntilMs = 0
        standUpLatchUntilMs = 0
        isSeated = false
    }
}
