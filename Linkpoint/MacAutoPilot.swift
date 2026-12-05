import Foundation

// MARK: - Auto-Pilot walk-to & Follow Avatar (mirror cycle 184, Android c1c850b5)
//
// The macOS translation of the Android Radar parity chunk's
// Auto-Pilot (`ViewerSession.kt`: `startFollowAvatar`,
// `startAutoPilotTo`, `stopAutoPilot`, `stepAutoPilot`,
// `computeDistanceToAvatar`, `agentUpdateLoop`; `Models.kt`:
// `AutoPilotState`) — never a copy of the iOS shell (iOS has
// its own repo and its own leg).
//
// macOS parameters throughout: the controller is session
// state held by `MacRadarSessionAdapter`; the status banner is
// a window-chrome strip with a Stop button (keyboard: the
// `/stop` slash command, Return submits); movement is driven by
// the session's agent-update tick, never by a view. The pure
// step function here is the controller's math; the adapter owns
// the tick and the `setMovement` call.
//
// Rules, verbatim from Android:
// - Tick: `stepAutoPilot()` runs from the agent-update loop,
//   every 100 ms while Auto-Pilot is active (the loop delays
//   100 ms whenever control flags are set OR Auto-Pilot is
//   active, else 1 s).
// - Manual movement cancels: any non-zero `setMovement`
//   (forward / strafe / up / turn) from anywhere but
//   Auto-Pilot itself idles the controller.
// - Teleport cancels: `sendTeleportRequest` idles the
//   controller and halts movement first.
// - Arrival (walk-to): horizontal distance <= stop distance
//   AND |dz| <= 3.5 m → stop with "Arrived at <label>".
// - Follow within range: face the target and pause walking
//   until they move again (movement zeroed, yaw toward the
//   target); target gone → stop with "<name> is no longer
//   nearby".
// - Fly when |dz| > 4 m; climb/descend while flying when
//   |dz| > 2 m; forward while horizontal distance exceeds the
//   stop distance; fast (run) when horizontal distance > 8 m.
// - No stall/timeout: an unreachable target is walked toward
//   forever (F184-4 — recorded, not fixed here; see
//   `docs/RADAR-PARITY-MACOS.md`).
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): none — this file is
// Foundation-only and vector-verified (cycle 184, R63).

/// Session-level Auto-Pilot / Follow-Avatar movement
/// controller state — Android `AutoPilotState` (`Models.kt`).
enum MacAutoPilotState: Equatable {
    case idle
    case walkingTo(label: String, targetX: Float, targetY: Float, targetZ: Float, distanceMeters: Float)
    case following(targetId: UUID, targetName: String, distanceMeters: Float)
}

/// One movement command the step function asks the session to
/// send — Android `setMovement(forward:strafe:up:yaw:fly:fast:)`.
/// `forward` / `strafe` / `up` are -1 / 0 / 1; `yaw` is radians.
struct MacAutoPilotMovement: Equatable {
    var forward: Int
    var strafe: Int
    var up: Int
    var yaw: Float
    var fly: Bool
    var fast: Bool

    /// Halt: zero movement, no fly.
    static let halt = MacAutoPilotMovement(forward: 0, strafe: 0, up: 0, yaw: 0, fly: false, fast: false)
}

/// What one Auto-Pilot tick decided.
enum MacAutoPilotStepOutcome: Equatable {
    /// No movement this tick; the controller stopped with a
    /// user-facing reason (arrival, target gone, disconnected).
    case stopped(reason: String?)
    /// Keep walking/flying with this movement; the state's
    /// distance is refreshed to `distanceMeters`.
    case moved(movement: MacAutoPilotMovement, distanceMeters: Float)
    /// Within follow distance: face the target (`yaw`) and
    /// pause walking until they move again.
    case facingTarget(movement: MacAutoPilotMovement, distanceMeters: Float)
}

/// Pure Auto-Pilot step — Android `stepAutoPilot`
/// (`ViewerSession.kt`), transliterated. Inputs are values,
/// never a session: `myPosition` is the agent's current region
/// position; `targetPosition` is the resolved target position
/// for a Follow (scene position when known, else coarse) or
/// `nil` when the target is no longer nearby; `stopDistance`
/// is the configured stop distance (WalkingTo default 2.0 m,
/// Following default 2.5 m); `bodyYaw` is the current heading
/// used when the target is directly overhead/underfoot.
/// Returns the outcome plus the state the controller must hold
/// afterwards (distance refreshed, or idle when stopped).
enum MacAutoPilot {
    /// Agent-update tick while Auto-Pilot is active (ms) —
    /// Android `agentUpdateLoop`: 100 ms when control flags are
    /// set OR Auto-Pilot is active, else 1 s.
    static let tickIntervalMs = 100
    /// Idle-loop delay (ms) when nothing is moving.
    static let idleIntervalMs = 1_000
    /// |dz| at or below which a walk-to counts as arrived.
    static let arrivalVerticalTolerance: Float = 3.5
    /// |dz| above which the controller flies instead of walking.
    static let flyThreshold: Float = 4
    /// |dz| above which the controller climbs/descends while flying.
    static let climbThreshold: Float = 2
    /// Horizontal distance above which the controller runs.
    static let fastThreshold: Float = 8
    /// Horizontal distance at or below which the heading keeps
    /// the current body yaw (target effectively overhead).
    static let yawDeadZone: Float = 0.05
    /// Walk-to stop-distance clamp (m) — Android
    /// `startAutoPilotTo` coerces to 0.8...10.
    static let walkStopDistanceRange: ClosedRange<Float> = 0.8...10
    /// Follow stop-distance clamp (m) — Android
    /// `startFollowAvatar` coerces to 1...10.
    static let followStopDistanceRange: ClosedRange<Float> = 1...10

    /// Clamp a walk-to stop distance the way Android does.
    static func clampedWalkStopDistance(_ value: Float) -> Float {
        min(max(value, walkStopDistanceRange.lowerBound), walkStopDistanceRange.upperBound)
    }

    /// Clamp a follow stop distance the way Android does.
    static func clampedFollowStopDistance(_ value: Float) -> Float {
        min(max(value, followStopDistanceRange.lowerBound), followStopDistanceRange.upperBound)
    }

    /// Manual movement cancels Auto-Pilot — Android
    /// `setMovement`: any non-zero forward / strafe / up /
    /// turn from a caller other than Auto-Pilot idles the
    /// controller.
    static func manualMovementCancels(
        state: MacAutoPilotState,
        forward: Int, strafe: Int, up: Int, turn: Int,
        fromAutoPilot: Bool
    ) -> Bool {
        if fromAutoPilot { return false }
        if state == .idle { return false }
        return forward != 0 || strafe != 0 || up != 0 || turn != 0
    }

    static func step(
        state: MacAutoPilotState,
        connected: Bool,
        myPosition: (x: Float, y: Float, z: Float)?,
        targetPosition: (x: Float, y: Float, z: Float)?,
        stopDistance: Float,
        bodyYaw: Float
    ) -> (outcome: MacAutoPilotStepOutcome, nextState: MacAutoPilotState) {
        if state == .idle { return (.stopped(reason: nil), .idle) }
        if !connected { return (.stopped(reason: nil), .idle) }
        guard let my = myPosition else { return (.stopped(reason: nil), state) }

        let tx: Float
        let ty: Float
        let tz: Float
        switch state {
        case let .walkingTo(_, targetX, targetY, targetZ, _):
            tx = targetX
            ty = targetY
            tz = targetZ
        case let .following(_, targetName, _):
            guard let target = targetPosition else {
                return (.stopped(reason: "\(targetName) is no longer nearby"), .idle)
            }
            tx = target.x
            ty = target.y
            tz = target.z
        case .idle:
            return (.stopped(reason: nil), .idle)
        }

        let dx = tx - my.x
        let dy = ty - my.y
        let dz = tz - my.z
        let dxd = Double(dx)
        let dyd = Double(dy)
        let dzd = Double(dz)
        let horizDist = Float(hypot(dxd, dyd))
        let totalDist = Float((dxd * dxd + dyd * dyd + dzd * dzd).squareRoot())
        let yaw: Float = horizDist > yawDeadZone ? Float(atan2(dyd, dxd)) : bodyYaw

        switch state {
        case let .walkingTo(label, targetX, targetY, targetZ, _):
            let next = MacAutoPilotState.walkingTo(
                label: label, targetX: targetX, targetY: targetY, targetZ: targetZ,
                distanceMeters: totalDist)
            if horizDist <= stopDistance && abs(dz) <= arrivalVerticalTolerance {
                return (.stopped(reason: "Arrived at \(label)"), .idle)
            }
            return (.moved(movement: movement(
                horizDist: horizDist, dz: dz, yaw: yaw, stopDistance: stopDistance),
                distanceMeters: totalDist), next)
        case let .following(targetId, targetName, _):
            let next = MacAutoPilotState.following(
                targetId: targetId, targetName: targetName, distanceMeters: totalDist)
            if horizDist <= stopDistance && abs(dz) <= arrivalVerticalTolerance {
                // Within follow distance: face the target and
                // pause walking until they move again.
                let face = MacAutoPilotMovement(
                    forward: 0, strafe: 0, up: 0, yaw: yaw, fly: false, fast: false)
                return (.facingTarget(movement: face, distanceMeters: totalDist), next)
            }
            return (.moved(movement: movement(
                horizDist: horizDist, dz: dz, yaw: yaw, stopDistance: stopDistance),
                distanceMeters: totalDist), next)
        case .idle:
            return (.stopped(reason: nil), .idle)
        }
    }

    /// The movement for one tick — Android `stepAutoPilot`'s
    /// tail: fly when |dz| > 4, climb/descend while flying when
    /// |dz| > 2, forward while beyond the stop distance, fast
    /// while horizontal distance > 8 m.
    static func movement(
        horizDist: Float,
        dz: Float,
        yaw: Float,
        stopDistance: Float
    ) -> MacAutoPilotMovement {
        let shouldFly = abs(dz) > flyThreshold
        let up: Int
        if shouldFly && dz > climbThreshold {
            up = 1
        } else if shouldFly && dz < -climbThreshold {
            up = -1
        } else {
            up = 0
        }
        return MacAutoPilotMovement(
            forward: horizDist > stopDistance ? 1 : 0,
            strafe: 0,
            up: up,
            yaw: yaw,
            fly: shouldFly,
            fast: horizDist > fastThreshold)
    }

    /// 3D distance from the agent to a target — Android
    /// `computeDistanceToAvatar`. The coarse branch uses the
    /// target's RAW coarse z here; `teleportToAvatar`'s coarse
    /// branch instead clamps z to at least the agent's z
    /// (F184-2 — the inconsistency is recorded, not fixed).
    static func distanceToAvatar(
        myPosition: (x: Float, y: Float, z: Float),
        targetPosition: (x: Float, y: Float, z: Float)
    ) -> Float {
        let dx = targetPosition.x - myPosition.x
        let dy = targetPosition.y - myPosition.y
        let dz = targetPosition.z - myPosition.z
        let dxd = Double(dx)
        let dyd = Double(dy)
        let dzd = Double(dz)
        return Float((dxd * dxd + dyd * dyd + dzd * dzd).squareRoot())
    }
}
