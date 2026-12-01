import Foundation
import simd

// MARK: - Punctual-light fade hysteresis (design §6, E-3; mirror cycle 12)
//
// A framework-free Swift translation of the iOS shell's
// `NearbyLightFader` (`~/workspace/linkpoint-apple/Linkpoint/LightFade.swift`,
// mirror cycle 6) — the viewer's `calcNearbyLights` UPDATE/FIND/INSERT
// phases plus the `setupHWLights` per-frame fade tick, over the pure
// `macSelectNearbyLights` distance rule in `PunctualLight.swift`. One
// `update` call per rendered frame; the returned lights are closest
// first, each with the frame's visibility. Lights with visibility 0
// (new lights on their first frame) are kept in state but omitted
// from the return — the viewer uploads nothing for them that frame
// either.
//
// PRIMARY SOURCE (pinned by the iOS cycle-6 read of official viewer
// main, re-verified this cycle against design §6 line 469):
// - `pipeline.cpp` blob `686638a0` — `calcNearbyLights` `:5565`,
//   `setupHWLights` fade application `:5876-5892`.
// - `pipeline.h` blob `c0513063` — `Light` struct `:836-859`
//   (`dist` sort key, `fade` field).
// - `lllightconstants.h:32` — `LIGHT_FADE_TIME = 0.2f`.
//
// THE MODEL (verbatim from that source — do NOT "simplify" it):
// - `fade` is a TIME in seconds, not 0...1: >= 0 means fading IN
//   (visibility rises 0 -> 1 as fade goes 0 -> LIGHT_FADE_TIME);
//   < 0 means fading OUT (visibility falls 1 -> 0 as fade goes
//   -0 -> -LIGHT_FADE_TIME). New lights enter at fade 0: invisible
//   on their first frame, fully visible 0.2 s later.
// - UPDATE (per frame, before FIND/INSERT): drop a light whose fade
//   is <= -LIGHT_FADE_TIME (fully faded out); a light still in range
//   (dist < maxDistance) with fade < 0 reverses direction —
//   fade += LIGHT_FADE_TIME, so a 0.75-visible light stays 0.75
//   visible but fades back in; a light out of range with
//   fade >= LIGHT_FADE_TIME (was fully visible) flips to -0.0001,
//   else if fade >= 0 it flips by fade -= LIGHT_FADE_TIME.
// - FIND: new in-range lights enter at fade 0; non-deferred keeps
//   the 6 closest new lights (tightening maxDistance to the 6th).
// - INSERT: deferred inserts every new light; non-deferred inserts
//   while the set has < 6, else a new light closer than the farthest
//   marks the farthest to fade out with the same reverse rule —
//   and is NOT inserted that frame. It joins once the farthest has
//   fully faded out and dropped, so a swap takes ~0.4 s end to end
//   (0.2 out + 0.2 in). This deferred swap is the hysteresis; do not
//   "fix" it into an instant replacement.
// - TICK (per frame, `setupHWLights`, after selection): fade <
//   LIGHT_FADE_TIME advances by the frame interval — fade += dt when
//   fading in, fade -= dt when fading out — and visibility is
//   fade / LIGHT_FADE_TIME (in) or 1 + fade / LIGHT_FADE_TIME (out),
//   clamped 0...1; fade >= LIGHT_FADE_TIME is fully visible with no
//   tick. The rendered colour is multiplied by visibility
//   (colour alpha = intensity, so intensity fades too).
//
// WHAT IS NOT MODELLED HERE (the viewer drops these in UPDATE, the
// shell cannot — no such data reaches the registry yet):
// - Avatar too complex / muted / too slow (no avatar data in the
//   shell registry; the renderer remainder owns the avatar feed).
// - Attachments when `sRenderAttachedLights` is false, and HUD
//   attachments (no attachment flag on `MacLightCandidate` yet).
// - A drawable losing its LIGHT state: the shell analogue is
//   `PunctualLightSessionAdapter.forgetLight` (object killed, or its
//   update carried no PARAMS_LIGHT block) — that forgets the fade
//   entry outright, which is the same observable outcome one frame
//   earlier than the viewer's fade-out. A light that merely leaves
//   range still fades out here, as in the viewer.
// - `localLightCount` below 1: the viewer returns early from
//   `calcNearbyLights` and leaves a STALE set behind (its
//   `setupHWLights` would still light them). The shell clears
//   instead — turning lights off must turn them off, not freeze
//   them. Deliberate deviation, recorded here (same rule as iOS).
//
// macOS PARAMETERS (translation, never an iOS copy):
// - The fader is per-SESSION, not per-window: one
//   `PunctualLightSessionAdapter` owns one `MacNearbyLightFader`, and
//   every world-view window of that session reads the same faded
//   set — the same single-set shape as the adapter's raw
//   `nearbyLights`. That assumes ONE driving camera per frame
//   (the active/focused world view); multi-window multi-camera
//   fade is a follow-up, not silently modelled.
// - The frame interval comes from the world view's frame callback
//   once it lands — on macOS that is a CVDisplayLink callback,
//   not iOS's CADisplayLink. Until then the adapter exposes the
//   tick explicitly (`updateFaded(..., frameInterval:)`) and the
//   caller drives it — there is no Timer, no default dt, and no
//   faked frame loop in this file.
// - Reduced motion does NOT gate this fade (Apple session 347,
//   F347.8): the 0.2 s light fade is a light, not a UI animation.
// - Types are the macOS tree's: `SIMD3<Float>` positions and
//   `Float` scalars (iOS uses `[Double]`), and the image params
//   arrive as a separate `[Int64: MacLightImageParams]` map —
//   `MacLightCandidate` carries no image field, the same shape as
//   the adapter's `nearbySpotlights(images:)`.
// - Threading: this type adds no thread and no actor — the caller
//   owns the thread, exactly as the adapter does. FIRST XCODE
//   BUILD pin: if the world view's frame callback must run on the
//   main actor, the session cycle decides whether the adapter (and
//   this fader with it) moves to `@MainActor` like
//   `GpuTextureCache`, or stays off-main behind a lock.
//
// KOTLIN/NATIVE INTEROP — CONFIRM AT FIRST XCODE BUILD
// (UNVERIFIED-ON-APPLE): Foundation + simd only, no bridge. The
// caller supplies the frame interval (the `gFrameIntervalSeconds`
// analogue — CVDisplayLink dt); there is no default, because a
// guessed clock would silently mistime every fade.

/// Fade time for punctual lights (`lllightconstants.h:32`):
/// a light takes this long (seconds) to fade fully in or out.
let macLightFadeTime: Float = 0.2

/// One light the renderer shows this frame, with the viewer's
/// per-frame visibility applied (design §6, E-3).
struct MacFadedNearbyLight {
    let localId: Int64
    let position: SIMD3<Float>
    let params: MacLightParams
    /// The light's projection parameters, when the object carries a
    /// PARAMS_LIGHT_IMAGE (0x40) block; nil for a point light.
    let image: MacLightImageParams?
    /// Render rotation (world transform) — the Filament spec's
    /// spot direction is rotation × (0, 0, −1). Identity until
    /// the base export lands.
    let rotation: simd_quatf
    /// Viewer distance (0 when the camera is inside the volume or
    /// the light is selected).
    let distance: Float
    /// 0...1: the `setupHWLights` visibility multiplier for this
    /// frame. 0 on a new light's first frame (it is still fading
    /// in); 1 when fully visible.
    let visibility: Float

    /// Colour already multiplied by visibility — what the renderer
    /// uploads (the viewer sends `light_color * fade` to the
    /// shader; colour alpha is the intensity).
    var fadedColorR: Float { params.colorR * visibility }
    var fadedColorG: Float { params.colorG * visibility }
    var fadedColorB: Float { params.colorB * visibility }
    /// Intensity already multiplied by visibility.
    var fadedIntensity: Float { params.intensity * visibility }
    /// True when the light has a projection texture (a spot).
    var isSpotlight: Bool { image?.isSpotlight == true }
}

/// Stateful fade hysteresis for the nearby-light set (design §6,
/// E-3): the viewer's `calcNearbyLights` UPDATE/FIND/INSERT phases
/// plus the `setupHWLights` per-frame fade tick, over the pure
/// `macSelectNearbyLights` distance rule. One `update` call per
/// rendered frame; the returned lights are closest first, each with
/// the frame's visibility. Lights with visibility 0 (new lights on
/// their first frame) are kept in state but omitted from the
/// return — the viewer uploads nothing for them that frame either.
final class MacNearbyLightFader {
    /// Per-light fade state: `fade` is a TIME in seconds (>= 0
    /// fading in, < 0 fading out — see the file header); `distance`
    /// is the last computed viewer distance, the set's sort key.
    private struct Entry {
        var fade: Float
        var distance: Float
    }

    private var entries: [Int64: Entry] = [:]

    /// The stored fade time for a light (seconds; >= 0 fading in,
    /// < 0 fading out, nil when the light is not in the set).
    /// Exposed for inspection and the doc's test vectors.
    func fade(for localId: Int64) -> Float? {
        entries[localId]?.fade
    }

    /// Forget one light's fade state (its object was killed, or its
    /// update carried no PARAMS_LIGHT block — the shell analogue of
    /// the viewer's LIGHT-state drop).
    func forget(localId: Int64) {
        entries.removeValue(forKey: localId)
    }

    /// Clear all fade state (logout / region change).
    func reset() {
        entries.removeAll()
    }

    /// One frame of fade hysteresis. `frameInterval` is seconds
    /// since the last frame (`gFrameIntervalSeconds` analogue —
    /// CVDisplayLink dt on macOS once the world view lands).
    /// `cameraPosition` / `farClip` / `deferred` /
    /// `localLightCount` are the `macSelectNearbyLights` inputs;
    /// `images` is the session's current
    /// `localId -> MacLightImageParams` map, from the same object
    /// snapshot the candidates came from.
    func update(
        candidates: [MacLightCandidate],
        images: [Int64: MacLightImageParams],
        cameraPosition: SIMD3<Float>,
        farClip: Float,
        deferred: Bool,
        frameInterval: Float,
        localLightCount: Int = macLocalLightCountDefault
    ) -> [MacFadedNearbyLight] {
        guard localLightCount >= 1 else {
            entries.removeAll()
            return []
        }
        let maxDistance = deferred ? farClip : Swift.min(farClip, macLightMaxRadius * 4)
        let byId: [Int64: MacLightCandidate] = Dictionary(
            uniqueKeysWithValues: candidates.map { ($0.localId, $0) }
        )

        // UPDATE the existing nearby set (`calcNearbyLights`).
        var kept: [Int64: Entry] = [:]
        for (localId, entry) in entries.sorted(by: { $0.value.distance < $1.value.distance }) {
            guard let candidate = byId[localId] else {
                continue // object gone / light block gone: dropped.
            }
            var fade = entry.fade
            if fade <= -macLightFadeTime {
                continue // fully faded out: dropped.
            }
            let dist = macLightDistance(
                params: candidate.params,
                position: candidate.position,
                cameraPosition: cameraPosition,
                isMoving: candidate.isMoving,
                isSelected: candidate.isSelected,
                maxDist: maxDistance
            )
            if dist < maxDistance {
                if fade < 0 {
                    fade += macLightFadeTime // reverse: keep visibility, fade back in.
                }
            } else {
                if fade >= macLightFadeTime {
                    fade = -0.0001 // was fully visible: start fading out.
                } else if fade >= 0 {
                    fade -= macLightFadeTime // reverse: keep visibility, fade out.
                }
            }
            kept[localId] = Entry(fade: fade, distance: dist)
        }
        entries = kept

        // FIND new in-range lights (`calcNearbyLights`).
        var fresh: [MacNearbyLight] = []
        for candidate in candidates where entries[candidate.localId] == nil {
            let dist = macLightDistance(
                params: candidate.params,
                position: candidate.position,
                cameraPosition: cameraPosition,
                isMoving: candidate.isMoving,
                isSelected: candidate.isSelected,
                maxDist: maxDistance
            )
            guard dist < maxDistance else { continue }
            fresh.append(MacNearbyLight(
                localId: candidate.localId,
                position: candidate.position,
                params: candidate.params,
                rotation: candidate.rotation,
                distance: dist
            ))
        }
        fresh.sort { $0.distance < $1.distance }
        if !deferred, fresh.count > macMaxLocalLights {
            fresh = Array(fresh.prefix(macMaxLocalLights))
        }

        // INSERT (`calcNearbyLights`): deferred takes every new light;
        // non-deferred takes them while the set has room, else a
        // closer newcomer marks the farthest to fade out — and waits
        // for it to drop before joining (see the file header).
        for light in fresh {
            if deferred || entries.count < macMaxLocalLights {
                entries[light.localId] = Entry(fade: 0, distance: light.distance)
                continue
            }
            guard let farthestId = entries.max(by: { $0.value.distance < $1.value.distance })?.key,
                  let farthest = entries[farthestId] else { continue }
            if light.distance < farthest.distance {
                var fade = farthest.fade
                if fade >= macLightFadeTime {
                    fade = -0.0001
                } else if fade >= 0 {
                    fade -= macLightFadeTime
                }
                entries[farthestId] = Entry(fade: fade, distance: farthest.distance)
            } else {
                break // sorted closest first: none of the rest can displace.
            }
        }

        // TICK + visibility (`setupHWLights` `:5876-5892`).
        var shown: [MacFadedNearbyLight] = []
        for (localId, entry) in entries.sorted(by: { $0.value.distance < $1.value.distance }) {
            guard let candidate = byId[localId] else { continue }
            var fade = entry.fade
            let visibility: Float
            if fade < macLightFadeTime {
                if fade >= 0 {
                    visibility = fade / macLightFadeTime
                    fade += frameInterval
                } else {
                    visibility = 1 + fade / macLightFadeTime
                    fade -= frameInterval
                }
            } else {
                visibility = 1
            }
            entries[localId] = Entry(fade: fade, distance: entry.distance)
            let clamped = Swift.max(0, Swift.min(visibility, 1))
            guard clamped > 0 else { continue } // new light, first frame: nothing uploaded.
            shown.append(MacFadedNearbyLight(
                localId: localId,
                position: candidate.position,
                params: candidate.params,
                image: images[localId],
                rotation: candidate.rotation,
                distance: entry.distance,
                visibility: clamped
            ))
        }
        return shown
    }
}
