import Foundation

// MARK: - .anim rotation interpolation — slerp (mirror cycle 133)
//
// A Swift mirror of the trunk's `fix(core): slerp .anim rotation
// interpolation instead of nlerp` (landed remote main `8b9d7f38`,
// parent `9ef900e7`, tree `ee81b8c8`, committed 2026-12-04T13:54:23Z
// = 07:54:23 CST; 3 files: `AnimDecoder.kt` +40/−1,
// `AnimationPlayer.kt` +2/−2, `AnimationSlerpTest.kt` +153 new),
// read in full from the GitHub API by the macOS leg itself — never
// briefed from a summary alone. The trunk's commit message is the
// behaviour, quoted: "KeyframeAnim.sampleRotation and
// AnimationPlayer's blend accumulation used normalized lerp, which
// is not constant-angular-velocity like the official viewer's slerp
// (LLKeyframeMotion). Add KeyframeAnim.slerpQuat (shortest arc,
// nlerp fallback when near-identical) and use it at all three call
// sites; nlerpQuat stays as the fallback only."
//
// SEAM STATUS: macOS has no local `.anim` player yet — the base
// owns playback and this shell consumes poses through the base
// `JointPose` (`AnimeshSessionAdapter.swift`:77). These are pure
// functions the future local player calls; nothing here plays an
// animation, drives a session, or touches a live avatar. The
// test vectors (`cycle133-macos-slerp-vectors.py`, T1–T9) check
// the Swift numbers against the trunk's `AnimationSlerpTest`
// numbers exactly.
//
// NOT changed here: `MacDirectorSampler.nlerp` (`Director.swift`)
// is the Director's own path sampler (mirrors core
// `DirectorSampler.nlerp`), not the `.anim` rotation path — the
// trunk fix touched only `KeyframeAnim` / `AnimationPlayer`.
// BASE NOTE (read-only, base-seed `KeyframeMotion.kt:163-205`):
// base already has both `nlerp` (the viewer's hybrid: normalized
// lerp same-hemisphere, `slerp` when more than 90 degrees apart)
// and `slerp` (shortest-path, `nlerpPositive` fallback when dot
// > 0.9995), but `sampleRotation` still calls the hybrid `nlerp`.
// Whether base switches `sampleRotation` to pure slerp is the
// base loop's call, not this cycle's — no base-seed file was
// touched here.

/// `.anim` rotation interpolation: slerp + the nlerp fallback +
/// the sample-rotation and blend-accumulation seams. All functions
/// are pure and operate on `MacQuat` (`CameraPresets.swift`, the
/// mirror of core `Quat`); only unit quaternions are rotations
/// here, as in the core.
enum MacSlerpQuat {

    /// Spherical linear interpolation between unit quaternions [a]
    /// and [b] — the interpolation the official viewer
    /// (`LLKeyframeMotion`) uses for `.anim` rotation keys, giving
    /// constant angular velocity between keys. The previous
    /// normalized lerp ran fast near the keys and slow mid-span;
    /// the difference is small per key but accumulates across a
    /// multi-key track.
    ///
    /// Takes the shortest arc (negates [b] when the dot is
    /// negative, since q and −q are the same rotation). Falls back
    /// to [nlerp] when the quaternions are near-identical, where
    /// sin(theta) ~ 0 would divide by ~0. Mirrors trunk
    /// `KeyframeAnim.slerpQuat` (`AnimDecoder.kt`) exactly,
    /// including the `1 − 1e-6` fallback threshold — do not retune
    /// it (D-SLERP-1).
    static func slerp(_ a: MacQuat, _ b: MacQuat, _ t: Float) -> MacQuat {
        var bx = b.x; var by = b.y; var bz = b.z; var bw = b.w
        var dot = a.x * bx + a.y * by + a.z * bz + a.w * bw
        if dot < 0 {
            bx = -bx; by = -by; bz = -bz; bw = -bw
            dot = -dot
        }
        if dot > 1 - 1e-6 {
            return nlerp(a, MacQuat(x: bx, y: by, z: bz, w: bw), t)
        }
        let theta = acos(min(max(dot, -1), 1))
        let sinTheta = sin(theta)
        let w0 = sin((1 - t) * theta) / sinTheta
        let w1 = sin(t * theta) / sinTheta
        return MacQuat(
            x: a.x * w0 + bx * w1,
            y: a.y * w0 + by * w1,
            z: a.z * w0 + bz * w1,
            w: a.w * w0 + bw * w1
        )
    }

    /// Normalized lerp between unit quaternions — kept as the
    /// near-identical fallback for [slerp], not as a general
    /// interpolator. Antipodal-safe (negates [b] when the dot is
    /// negative). Mirrors trunk `KeyframeAnim.nlerpQuat`
    /// (`AnimDecoder.kt`) exactly, including the degenerate
    /// `len <= 1e-6` → identity return.
    static func nlerp(_ a: MacQuat, _ b: MacQuat, _ t: Float) -> MacQuat {
        var bx = b.x; var by = b.y; var bz = b.z; var bw = b.w
        let dot = a.x * bx + a.y * by + a.z * bz + a.w * bw
        if dot < 0 {
            bx = -bx; by = -by; bz = -bz; bw = -bw
        }
        let omt = 1 - t
        let x = a.x * omt + bx * t
        let y = a.y * omt + by * t
        let z = a.z * omt + bz * t
        let w = a.w * omt + bw * t
        let len = sqrt(x * x + y * y + z * z + w * w)
        return len > 1e-6
            ? MacQuat(x: x / len, y: y / len, z: z / len, w: w / len)
            : .identity
    }

    /// One rotation key: time in track seconds, rotation as a unit
    /// quaternion. Mirrors trunk `KeyframeAnim.RotKey(time,
    /// rotation)`.
    struct RotKey: Equatable {
        var time: Float
        var rotation: MacQuat
    }

    /// Sample a joint's rotation curve at [t] — the trunk's
    /// `KeyframeAnim.sampleRotation` verbatim: empty keys → nil;
    /// one key, or [t] at/before the first key → the first key's
    /// rotation; [t] at/past the last key → the last key's
    /// rotation; between keys, binary-search the bracket and
    /// [slerp] at alpha clamped to [0, 1]; a zero-length span
    /// (span <= 1e-6) returns the later key's rotation.
    static func sampleRotation(keys: [RotKey], at t: Float) -> MacQuat? {
        if keys.isEmpty { return nil }
        if keys.count == 1 || t <= keys.first!.time { return keys.first!.rotation }
        if t >= keys.last!.time { return keys.last!.rotation }
        var lo = 0
        var hi = keys.count - 1
        while lo + 1 < hi {
            let mid = (lo + hi) / 2
            if keys[mid].time <= t { lo = mid } else { hi = mid }
        }
        let a = keys[lo]
        let b = keys[hi]
        let span = b.time - a.time
        if span <= 1e-6 { return b.rotation }
        let alpha = min(max((t - a.time) / span, 0), 1)
        return slerp(a.rotation, b.rotation, alpha)
    }

    /// One rotation contribution to a joint's blend: the sampled
    /// rotation of one running animation with its priority and
    /// its ease weight. Mirrors trunk `AnimationPlayer`'s
    /// `JointRotContrib(priority, weight, rot)`.
    struct RotContribution {
        var priority: Int
        var weight: Float
        var rotation: MacQuat
    }

    /// Blend rotation contributions for one joint — the trunk's
    /// `AnimationPlayer` accumulation loop verbatim: contributions
    /// sorted highest-priority-first (Swift's `sorted(by:)` is
    /// stable, so equal priorities keep caller order, matching
    /// the trunk's stable sort); acc starts at identity,
    /// remaining = 1, totalApplied = 0; per contribution take =
    /// (weight * remaining) clamped to [0, remaining]; the first
    /// application slerps from identity, later ones slerp from
    /// acc with ratio = take / (totalApplied + take); the loop
    /// stops when remaining <= 1e-4; nil when nothing applied
    /// (totalApplied <= 1e-4). Contributions with weight <= 1e-4
    /// are the player's gate — the player excludes them before
    /// accumulating; passed here they are harmless (take = 0
    /// leaves acc, totalApplied and remaining unchanged).
    static func blendRotations(_ contribs: [RotContribution]) -> MacQuat? {
        let sorted = contribs.sorted { $0.priority > $1.priority }
        var acc = MacQuat.identity
        var remaining: Float = 1
        var totalApplied: Float = 0
        for c in sorted {
            if remaining <= 1e-4 { break }
            let take = min(max(c.weight * remaining, 0), remaining)
            if totalApplied <= 1e-4 {
                acc = slerp(.identity, c.rotation, take)
            } else {
                let ratio = take / (totalApplied + take)
                acc = slerp(acc, c.rotation, ratio)
            }
            totalApplied += take
            remaining -= take
        }
        return totalApplied > 1e-4 ? acc : nil
    }
}
