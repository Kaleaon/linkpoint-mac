import Foundation

// MARK: - Killer Frost water prims, S/W/O renderer keys (cycle 94)
//
// A framework-free Swift mirror of the trunk's `:core`
// `WaterPrimWind.kt` (landed remote main `1e424b26`,
// "feat(app): Killer Frost water prims — S/W/O renderer keys on
// prim water", parent `84017d51`, tree `976bd7b6`, committed
// 2026-12-03T08:31:45Z; 4 files +220/−12), grounded in the
// format doc `~/workspace/user/files/water-prims-format.md` §3.
// Trunk refs: `hidden_files/c94-ref-android/` (all 4 files at
// `1e424b26` — `WaterPrimWind.kt` blob `53acbf22` (4,153 B),
// `WaterPrimWindTest.kt` blob `52510f2c` (4,616 B),
// `WaterPrimRender.kt` blob `a1b151fe` (24,866 B),
// `WaterPrimRenderer.kt` blob `f2664418` (26,296 B) — all four
// blob SHAs recomputed with `git hash-object` and matching the
// commit tree JSON exactly).
//
// The trunk's `:core` wind/time resolution for prim water.
// Pure — no Filament, no AppKit — so the renderer just applies
// what this returns, and the behaviour is pinned by the
// cycle-94 vectors (Part V of `cycle74-macos-vectors.py`),
// which transliterate all 10 `WaterPrimWindTest` contracts.
//
// Trunk choices (the format gives the keys and ranges but no
// formulas), verbatim from `WaterPrimWind.kt`:
// - **S (time scale, 0–4, default 1)** scales the elapsed time
//   before it reaches the shader: `uTime = timeSeconds * S`.
//   It moves every time-driven term in water.mat at once — the
//   normal-map scroll (`t = uTime * 0.5`), the analytic
//   four-wave phase (`uTime * phase`), and the displacer wake
//   ripple (`sin(... - time * 3)`). S = 0 freezes the water;
//   S = 2 doubles its animation rate.
// - **O (wind rotation, degrees, default 0)** rotates the prim's
//   wave directions in world frame, AFTER the prim-yaw rotation
//   that turns them from prim-local to world. Counterclockwise
//   in XY viewed from +Z: O = 90 turns (1, 0) into (0, 1).
// - **W (wind speed, 0.1–50, default 1)** scales the magnitude
//   of the world-frame wave directions. In the normal-map path
//   the scroll offset is `uWaveDir * t * coeff`, so a longer
//   direction scrolls faster — W = 2 scrolls twice as fast. The
//   analytic fallback keeps the fixed web-renderer wave tables
//   (`uDirection01/23`), which are not the description's wave
//   directions, so W and O move only the normal-mapped path; S
//   moves both paths, through uTime.
//
// Missing keys fall back to the no-change defaults (S = 1,
// W = 1, O = 0), so a prim without them renders exactly as
// before. Values are coerced to the spec ranges here as well
// as in the parser (`MacWaterPrim.swift` clamps W to 0.1–50,
// O to 0–360, S to 0–4 at parse time), so the resolver is
// safe on raw floats.
//
// No .mat change — the shader already consumes uTime/uWaveDir;
// macOS has no water.mat (shader facts pinned as contract
// only, as in prior cycles). No Xcode compile exists on this
// VM — Apple proof pending.
//
// macOS parameters: this file is pure model code — no window,
// no menu bar, no entitlements touch it — so there is nothing
// to translate across the iOS/macOS parameter split; the
// per-sync application lives in `MacWaterPrimRenderer.make`,
// whose uniforms feed the macOS Filament-on-Metal backend
// when the world view lands (O87-1).

/// The `:core` wind/time resolution for prim water (trunk
/// `WaterPrimWind`, cycle 94, `1e424b26`).
enum MacWaterPrimWind {

    /// One prim's wave directions after wind, plus its
    /// effective time scale. Trunk `WaterPrimWind.Resolved`.
    struct Resolved: Equatable {
        /// Large-wave scroll direction, world frame,
        /// yaw-then-wind rotated and W-scaled.
        var largeDirection: SIMD2<Float>
        /// Small-wave scroll direction, same treatment.
        var smallDirection: SIMD2<Float>
        /// Effective time scale (S, default 1).
        var timeScale: Float
    }

    /// Resolve the shader's wave directions from the
    /// description's prim-local ones (`largeLocal` /
    /// `smallLocal`, format §3 `w`/`v`). `rotation` is the
    /// prim's world rotation (yaw for a finite box);
    /// `windSpeed` (W), `windRotation` (O, degrees) and
    /// `timeScale` (S) are the resolved description values
    /// (nil = key absent). Trunk `WaterPrimWind.resolve`.
    static func resolve(
        largeLocal: [Float],
        smallLocal: [Float],
        rotation: MacWaterQuat,
        windSpeed: Float?,
        windRotation: Float?,
        timeScale: Float?
    ) -> Resolved {
        let speed = min(max(windSpeed ?? 1, 0.1), 50)
        let angle = (windRotation ?? 0) * Float.pi / 180
        let cosA = cos(angle)
        let sinA = sin(angle)
        return Resolved(
            largeDirection: windDirection(
                local: largeLocal, rotation: rotation,
                cosA: cosA, sinA: sinA, speed: speed),
            smallDirection: windDirection(
                local: smallLocal, rotation: rotation,
                cosA: cosA, sinA: sinA, speed: speed),
            timeScale: min(max(timeScale ?? 1, 0), 4))
    }

    /// Elapsed time scaled by S (nil = key absent = 1, no
    /// change). Trunk `WaterPrimWind.scaledTime`.
    static func scaledTime(_ timeSeconds: Float, timeScale: Float?) -> Float {
        timeSeconds * min(max(timeScale ?? 1, 0), 4)
    }

    /// One direction through the chain: prim-local → world
    /// (the prim's yaw), then rotated by the wind angle, then
    /// scaled by the wind speed. The shader scrolls on world
    /// XY, so only x/y survive. Trunk
    /// `WaterPrimWind.windDirection` (private there).
    private static func windDirection(
        local: [Float],
        rotation: MacWaterQuat,
        cosA: Float,
        sinA: Float,
        speed: Float
    ) -> SIMD2<Float> {
        let world = rotation.rotate(
            MacWaterVec3(x: local[0], y: local[1], z: 0))
        let x = world.x * cosA - world.y * sinA
        let y = world.x * sinA + world.y * cosA
        return SIMD2<Float>(x * speed, y * speed)
    }
}
