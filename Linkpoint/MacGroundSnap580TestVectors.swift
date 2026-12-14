// MacGroundSnap580TestVectors.swift
// Golden checks for mirror cycle 580 (Android PR #588 ground snap),
// mirroring the origin tests: 60/120 FPS slope walking, downhill and
// uphill jump taps, fly-off landing, flying along terrain. Synthetic
// terrain h(dir) = 2*sin(8*atan2(dir.z, dir.y)) over radius 64; the
// walk path stays in the YZ plane heading -Z. Pure data + a self-check
// the Xcode test target can call; also mirrored by the python replica
// run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacGroundSnap580TestVectors {
    static let radius = 64.0

    static func heightAt(_ dir: MacVec3d580) -> Double {
        2.0 * sin(8.0 * atan2(dir.z, dir.y))
    }

    static func groundR(_ pos: MacVec3d580) -> Double {
        radius + heightAt(pos.normalized(fallback: .up))
    }

    /// Tangent forward for the YZ-plane walk path (heading -Z at spawn).
    static func tangentForward(_ pos: MacVec3d580) -> MacVec3d580 {
        let dir = pos.normalized(fallback: .up)
        return MacVec3d580(x: 0, y: dir.z, z: -dir.y)
    }

    static func spawn() -> MacGroundState580 {
        let dir = MacVec3d580.up
        return MacGroundState580(
            position: dir * (radius + heightAt(dir)),
            radialVelocity: 0, grounded: true)
    }

    static func tick(
        _ state: MacGroundState580, forward: Double = 0,
        jump: Bool = false, fly: Bool = false, dt: Double
    ) -> MacGroundState580 {
        MacGroundSnap580.step(
            state,
            input: MacGroundInput580(
                forward: forward, jump: jump, fly: fly,
                tangentForward: tangentForward(state.position)),
            dtSeconds: dt, radius: radius, heightAt: heightAt)
    }

    /// Returns the names of failing checks; empty means all pass.
    static func failures() -> [String] {
        var failed: [String] = []

        // Walking at 60 and 120 FPS stays grounded across slopes,
        // exactly on the surface, radial velocity pinned to 0.
        for fps in [60, 120] {
            var state = spawn()
            let dt = 1.0 / Double(fps)
            var prevHeight = heightAt(state.position.normalized(fallback: .up))
            var sawUphill = false
            var sawDownhill = false
            var ok = true
            for _ in 0..<(fps * 15) {
                state = tick(state, forward: 1, dt: dt)
                if !state.grounded || state.radialVelocity != 0
                    || abs(state.position.length - groundR(state.position)) > 1e-9 {
                    ok = false
                    break
                }
                let h = heightAt(state.position.normalized(fallback: .up))
                if h > prevHeight + 1e-4 { sawUphill = true }
                if h < prevHeight - 1e-4 { sawDownhill = true }
                prevHeight = h
            }
            if !ok || !sawUphill || !sawDownhill {
                failed.append("walk-\(fps)fps-slopes")
            }
        }

        // Jump taps on downhill and uphill slopes leave the ground
        // above terrain with upward velocity; downhill jump lands.
        for uphill in [false, true] {
            var state = spawn()
            let dt = 1.0 / 120.0
            var prevHeight = heightAt(state.position.normalized(fallback: .up))
            var found = false
            for _ in 0..<(120 * 15) {
                state = tick(state, forward: 1, dt: dt)
                let h = heightAt(state.position.normalized(fallback: .up))
                if uphill ? h > prevHeight + 1e-4 : h < prevHeight - 1e-4 {
                    found = true
                    break
                }
                prevHeight = h
            }
            let jumped = tick(state, forward: 1, jump: true, dt: dt)
            let name = uphill ? "uphill-jump-tap" : "downhill-jump-tap"
            if !found || jumped.grounded || jumped.radialVelocity <= 0
                || jumped.position.length <= groundR(jumped.position) {
                failed.append(name)
            }
            if !uphill {
                var landed = false
                var fall = jumped
                for _ in 0..<(120 * 3) {
                    fall = tick(fall, forward: 1, dt: dt)
                    if fall.grounded {
                        landed = fall.radialVelocity == 0
                        break
                    }
                }
                if !landed { failed.append("downhill-jump-lands") }
            }
        }

        // Disabling flight in mid-air falls smoothly (no snap) and lands.
        do {
            var state = spawn()
            let dt = 1.0 / 60.0
            var ok = true
            for _ in 0..<30 {
                state = tick(state, jump: true, fly: true, dt: dt)
                if state.grounded { ok = false }
            }
            let hover = tick(state, fly: true, dt: dt)
            let peak = hover.position.length - groundR(hover.position)
            let firstFall = tick(hover, dt: dt)
            let fallAlt = firstFall.position.length - groundR(firstFall.position)
            var fall = firstFall
            var fallTicks = 1
            while !fall.grounded && fallTicks < 60 * 5 {
                fall = tick(fall, dt: dt)
                fallTicks += 1
            }
            if !ok || hover.grounded || hover.radialVelocity != 0 || peak <= 2
                || firstFall.grounded || fallAlt <= 1.5
                || firstFall.radialVelocity >= 0 || !fall.grounded
                || fallTicks <= 10 || fall.radialVelocity != 0
                || abs(fall.position.length - groundR(fall.position)) > 1e-9 {
                failed.append("fly-off-landing")
            }
        }

        // Flying along terrain never sets grounded, never clips under.
        do {
            var state = spawn()
            let dt = 1.0 / 60.0
            var ok = true
            for _ in 0..<(60 * 5) {
                state = tick(state, forward: 1, fly: true, dt: dt)
                if state.grounded
                    || state.position.length < groundR(state.position) - 1e-9 {
                    ok = false
                    break
                }
            }
            if !ok { failed.append("flying-along-terrain") }
        }

        // Underground grounded jump clamps to surface before impulse;
        // dt == 0 is a no-op (origin rules).
        do {
            var buried = spawn()
            buried.position = buried.position * 0.99
            let jumped = tick(buried, jump: true, dt: 1.0 / 60.0)
            if jumped.grounded || jumped.radialVelocity <= 0
                || jumped.position.length <= groundR(jumped.position) {
                failed.append("underground-jump-clamp")
            }
            if tick(spawn(), forward: 1, jump: true, dt: 0) != spawn() {
                failed.append("dt-zero-noop")
            }
        }

        return failed
    }
}
