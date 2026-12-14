// MacGroundSnap580.swift
// Mirror cycle 580 (macOS) — Android PR #588 "Snap grounded avatars to
// terrain surface in LocalWorldSession" (merge 507f9c0c).
//
// Origin semantics (LocalWorldSession.tick, core WorldSession.kt): the
// grounded flag is carried from the previous tick instead of being
// re-derived from altitude, so a walking avatar stays glued to sloped
// terrain at any frame rate:
//   wasGrounded = state.grounded && !input.fly   (before tangent move)
//   tangent move at walk/fly speed, preserving radial velocity
//   fly:            radialVel = jump ? FLY_SPEED*0.6 : 0, grounded=false
//   wasGrounded && jump: clamp position up to groundR first if the
//                   tangent step went underground, then
//                   radialVel = JUMP_SPEED, grounded=false
//   wasGrounded:    project position onto groundR along its direction,
//                   radialVel = 0, grounded = true (the snap)
//   airborne & !fly: radialVel -= GRAVITY*dt (also on the jump tick)
//   airborne:       integrate radialVel; if at/below the new groundR,
//                   clamp onto it, and only set grounded (radialVel=0)
//                   when radialVel <= 0 && !fly — flying into terrain
//                   clamps underground travel but never grounds.
// Constants: WALK_SPEED 6, FLY_SPEED 14, JUMP_SPEED 4.5, GRAVITY 9.81,
// dt clamped to 0...0.1 s, dt == 0 returns the state unchanged,
// groundR = planet radius + heightAt(unit direction).
//
// macOS translation (never an iOS/Android copy): pure stateless step
// over Double world positions, shared by every window so multi-window
// views of one session cannot disagree on ground contact. The caller
// (focused window) supplies keyboard axes (WASD/arrows forward/strafe,
// Space jump, fly toggle) plus the mouse-look tangent forward/right
// vectors; menu-bar commands toggle the same fly/jump inputs. No
// touch, safe-area or lifecycle surface. Terrain height is injected
// (base heightAt) so the shell never invents protocol/terrain data.
// Live wiring into the mac world session tick is G-580-mac-1;
// UNVERIFIED-ON-APPLE (no Xcode here), G-580-mac-2.
//
// Origin defects not copied: non-finite dt/axes/vectors are sanitised
// (origin propagated NaN into position); a zero-length position falls
// back to +Y up exactly as origin's normalized(Vec3d.Y).

import Foundation

/// Double-precision world vector (feet-on-surface positions, origin rule).
struct MacVec3d580: Equatable {
    var x: Double
    var y: Double
    var z: Double

    static let zero = MacVec3d580(x: 0, y: 0, z: 0)
    static let up = MacVec3d580(x: 0, y: 1, z: 0)

    var length: Double { (x * x + y * y + z * z).squareRoot() }
    var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }

    static func + (a: MacVec3d580, b: MacVec3d580) -> MacVec3d580 {
        MacVec3d580(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z)
    }

    static func * (a: MacVec3d580, s: Double) -> MacVec3d580 {
        MacVec3d580(x: a.x * s, y: a.y * s, z: a.z * s)
    }

    /// Unit vector, or `fallback` when degenerate/non-finite.
    func normalized(fallback: MacVec3d580) -> MacVec3d580 {
        let len = length
        guard isFinite, len > 1e-12 else { return fallback }
        return MacVec3d580(x: x / len, y: y / len, z: z / len)
    }
}

/// Avatar radial state the snap contract reads/writes.
struct MacGroundState580: Equatable {
    var position: MacVec3d580
    var radialVelocity: Double = 0
    var grounded: Bool = false
}

/// One tick of desktop input: keyboard axes + mouse-look tangent frame.
struct MacGroundInput580 {
    var forward: Double = 0      // W/S or Up/Down, -1...1
    var strafe: Double = 0       // A/D or Left/Right, -1...1
    var jump: Bool = false       // Space (or menu command)
    var fly: Bool = false        // fly toggle (key or menu command)
    var tangentForward: MacVec3d580 = MacVec3d580(x: 0, y: 0, z: -1)
    var tangentRight: MacVec3d580 = MacVec3d580(x: 1, y: 0, z: 0)
}

enum MacGroundSnap580 {
    static let walkSpeed = 6.0
    static let flySpeed = 14.0
    static let jumpSpeed = 4.5
    static let gravity = 9.81
    static let defaultRadius = 64.0

    private static func finite(_ value: Double) -> Double {
        value.isFinite ? value : 0
    }

    /// One movement tick. `heightAt` is the base terrain height above
    /// `radius` along a unit direction (the collision surface).
    static func step(
        _ state: MacGroundState580,
        input: MacGroundInput580,
        dtSeconds: Double,
        radius: Double = defaultRadius,
        heightAt: (MacVec3d580) -> Double
    ) -> MacGroundState580 {
        let dt = min(max(finite(dtSeconds), 0), 0.1)
        if dt == 0 { return state }
        let planetRadius = radius.isFinite && radius > 0 ? radius : defaultRadius

        // Grounded is carried from last tick, captured BEFORE the
        // tangent move; engaging fly immediately un-grounds.
        let wasGrounded = state.grounded && !input.fly

        // Tangent-plane movement, preserving radial velocity.
        let wish = input.tangentRight * finite(input.strafe)
            + input.tangentForward * finite(input.forward)
        let wishDir = wish.length > 1e-9
            ? wish.normalized(fallback: .zero) : MacVec3d580.zero
        let speed = input.fly ? flySpeed : walkSpeed
        var pos = state.position + wishDir * (speed * dt)

        // Radial dynamics: snap, jump impulse, fly lift, gravity.
        var radialVel = finite(state.radialVelocity)
        let posDir = pos.normalized(fallback: .up)
        let groundR = planetRadius + finite(heightAt(posDir))
        var grounded = wasGrounded
        if input.fly {
            radialVel = input.jump ? flySpeed * 0.6 : 0
            grounded = false
        } else if wasGrounded && input.jump {
            // Never launch from underground: clamp to the surface
            // before the jump impulse (uphill tap after a tangent step
            // into the slope).
            if pos.length < groundR {
                pos = posDir * groundR
            }
            radialVel = jumpSpeed
            grounded = false
        } else if wasGrounded {
            // The snap: grounded walkers project onto the terrain
            // surface every tick, uphill and downhill alike.
            pos = posDir * groundR
            radialVel = 0
            grounded = true
        }
        if !input.fly && !grounded {
            radialVel -= gravity * dt
        }
        if !grounded {
            let upNow = pos.normalized(fallback: .up)
            pos = pos + upNow * (radialVel * dt)
            let newDir = pos.normalized(fallback: .up)
            let newGroundR = planetRadius + finite(heightAt(newDir))
            if pos.length <= newGroundR {
                pos = newDir * newGroundR
                // Landing grounds only when falling and not flying;
                // flying along terrain clamps but never grounds.
                if radialVel <= 0 && !input.fly {
                    radialVel = 0
                    grounded = true
                }
            }
        }
        return MacGroundState580(
            position: pos, radialVelocity: radialVel, grounded: grounded)
    }
}
