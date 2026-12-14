import Foundation

// Mirror cycle 553 (macOS) — head-tracked spatial audio contract.
// Android source: PR #568, merge 44ab1157ccdcfde518fc181e091afabf418ef0a9
// ("feat(audio): add Android 13+ head-tracked spatial audio with
// 5.1 Spatializer", head b5963b71, base eb0323c8, 14 files
// +1965/-61). Semantics mirrored: listener-local 3D channel state
// (right/forward/up + distance + attenuated gain), a status gate
// that is active only when OS support, route availability, system
// enablement, head-tracker presence, multichannel capability and
// the user preference (default on) all hold, constant-power 5.1
// speaker-ring panning (FL -30, FC 0, FR +30, BR +120, BL -120,
// LFE silent) with an omnidirectional blend inside 1 m, at most 8
// spatial voices with stereo fallback for the rest, and seamless
// re-routing when the output route appears or disappears.
//
// macOS translation, never an Android/iOS copy: there is no
// Android Spatializer here. The receiving parameters are a
// desktop output route (head-tracked headphones, a 5.1-capable
// output device, or plain stereo), a menu-bar / Settings toggle
// with a keyboard shortcut, app-global (not per-window) audio
// following the key window's listener, and output-device
// hot-swap preserving the playing channel set. Prior mac voice
// work (VoiceGate, MacVoiceEngine, MacAudioFocus520) is credited
// and untouched; this is the in-world sound spatial contract
// beside it, not a second voice stack.
//
// Defects in the Android slice deliberately not copied:
//  - channelSpatialState trusted a caller-supplied distance that
//    could disagree with the actual source delta; distance is
//    computed from the delta here.
//  - attenuation was fed params.loudness = max(left, right),
//    i.e. already pan-scaled, despite being documented as the
//    pre-pan scalar; the contract here takes the pure scalar.
//  - a forward vector parallel to up collapsed right/up to zero
//    and silently zeroed the local coordinates; a fallback basis
//    is derived here instead.
//  - non-finite inputs propagated NaN gains; they are rejected.
//  - relativeUp was computed then ignored by the panner, so an
//    elevated source panned as if level; elevation now fades the
//    directional component toward omnidirectional.
//  - the close-range omni blend was a linear mix whose total
//    energy dipped mid-blend; the blend is energy-normalised.
// Pure contract only: no AVAudioEngine/PHASE/CoreAudio wiring yet
// (catch-up G-553-mac-1). UNVERIFIED-ON-APPLE.

/// Region-space vector, Second Life Z-up, metres.
public struct MacVec3_553: Equatable {
    public var x: Double
    public var y: Double
    public var z: Double
    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }
    public var isFinite: Bool { x.isFinite && y.isFinite && z.isFinite }
    public var length: Double { (x * x + y * y + z * z).squareRoot() }
    public func dot(_ other: MacVec3_553) -> Double {
        x * other.x + y * other.y + z * other.z
    }
    public func cross(_ other: MacVec3_553) -> MacVec3_553 {
        MacVec3_553(x: y * other.z - z * other.y,
                    y: z * other.x - x * other.z,
                    z: x * other.y - y * other.x)
    }
    public func normalized() -> MacVec3_553? {
        guard isFinite, length > 1e-9 else { return nil }
        return MacVec3_553(x: x / length, y: y / length, z: z / length)
    }
    public static func - (a: MacVec3_553, b: MacVec3_553) -> MacVec3_553 {
        MacVec3_553(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z)
    }
}

/// Listener pose: position plus forward/up hints (need not be
/// unit or orthogonal; the basis derivation handles both).
public struct MacListenerPose553: Equatable {
    public var position: MacVec3_553
    public var forward: MacVec3_553
    public var up: MacVec3_553
    public init(position: MacVec3_553, forward: MacVec3_553, up: MacVec3_553) {
        self.position = position
        self.forward = forward
        self.up = up
    }
}

/// One channel in world space and listener-local space.
/// relativeRight > 0 is to the listener's right,
/// relativeForward > 0 in front, relativeUp > 0 above.
/// attenuation is the pure pre-pan scalar gain, 0...1.
public struct MacChannelSpatialState553: Equatable {
    public var worldPosition: MacVec3_553
    public var relativeRight: Double
    public var relativeForward: Double
    public var relativeUp: Double
    public var distanceMeters: Double
    public var attenuation: Double
}

public enum MacSpatialAudio553 {
    /// Listener-local state for a source, or nil when any input
    /// is non-finite or the forward hint is degenerate.
    public static func channelSpatialState(
        listener: MacListenerPose553,
        source: MacVec3_553,
        attenuation: Double
    ) -> MacChannelSpatialState553? {
        guard source.isFinite, listener.position.isFinite,
              attenuation.isFinite,
              let forward = listener.forward.normalized() else {
            return nil
        }
        // Right = forward x up (Z-up region space: facing +Y,
        // right is +X; facing +X, right is -Y). If the up hint
        // is parallel to forward, substitute the world axis
        // least aligned with forward instead of collapsing.
        var right = forward.cross(listener.up).normalized()
        if right == nil {
            let hint = abs(forward.z) < 0.9
                ? MacVec3_553(x: 0, y: 0, z: 1)
                : MacVec3_553(x: 0, y: 1, z: 0)
            right = forward.cross(hint).normalized()
        }
        guard let rightAxis = right,
              let upAxis = rightAxis.cross(forward).normalized() else {
            return nil
        }
        let delta = source - listener.position
        return MacChannelSpatialState553(
            worldPosition: source,
            relativeRight: delta.dot(rightAxis),
            relativeForward: delta.dot(forward),
            relativeUp: delta.dot(upAxis),
            distanceMeters: delta.length,
            attenuation: min(1, max(0, attenuation)))
    }
}

/// Desktop output route the spatial contract can render to.
public enum MacSpatialRoute553: Equatable {
    case headTrackedHeadphones
    case multichannel51
    case stereo
}

/// Mirror of Android's SpatializerStatus gate, in macOS terms:
/// active only when every condition holds at once.
public struct MacSpatialStatus553: Equatable {
    public var osSupportsSpatial: Bool = false
    public var routeAvailable: Bool = false
    public var systemEnabled: Bool = false
    public var headTrackerAvailable: Bool = false
    public var canSpatializeMultichannel: Bool = false
    /// Persisted user preference; Android defaults it on.
    public var userPreferenceEnabled: Bool = true
    public var route: MacSpatialRoute553 = .stereo

    public init() {}

    public var isActive: Bool {
        osSupportsSpatial && userPreferenceEnabled && routeAvailable
            && systemEnabled && headTrackerAvailable
            && canSpatializeMultichannel && route != .stereo
    }
}

/// 5.1 gains in Android's channel order [FL, FR, FC, LFE, BL, BR].
public struct MacSpatial51Gains553: Equatable {
    public var fl: Double = 0
    public var fr: Double = 0
    public var fc: Double = 0
    public var lfe: Double = 0
    public var bl: Double = 0
    public var br: Double = 0
    public var energy: Double {
        (fl * fl + fr * fr + fc * fc + lfe * lfe
            + bl * bl + br * br).squareRoot()
    }
}

public enum MacSpatial51Panning553 {
    /// 1/sqrt(5): constant-energy omnidirectional gain over the
    /// five directional speakers (LFE stays silent, as Android).
    public static let omniGain = 0.4472135954999579

    // Speaker azimuths, degrees: 0 = front, positive = right.
    static let ring: [(azimuth: Double, index: Int)] = [
        (-120, 4), (-30, 0), (0, 2), (30, 1), (120, 5), (240, 4),
    ]

    /// Constant-power pair panning on the speaker ring, blended
    /// toward omnidirectional inside 1 m horizontal range and
    /// as elevation grows, energy-normalised to the attenuation.
    public static func gains(
        for state: MacChannelSpatialState553
    ) -> MacSpatial51Gains553 {
        var out = [Double](repeating: 0, count: 6)
        let gain = min(1, max(0, state.attenuation))
        guard gain > 0, state.relativeRight.isFinite,
              state.relativeForward.isFinite,
              state.relativeUp.isFinite else {
            return MacSpatial51Gains553()
        }
        let horiz = (state.relativeRight * state.relativeRight
            + state.relativeForward * state.relativeForward).squareRoot()
        var directional = [Double](repeating: 0, count: 6)
        if horiz > 1e-4 {
            var theta = atan2(state.relativeRight,
                              state.relativeForward) * 180 / Double.pi
            if theta < -120 { theta += 360 }
            for i in 0..<(ring.count - 1) {
                let a = ring[i]
                let b = ring[i + 1]
                if theta >= a.azimuth && theta < b.azimuth {
                    let t = (theta - a.azimuth) / (b.azimuth - a.azimuth)
                    let angle = t * Double.pi / 2
                    directional[a.index] = cos(angle)
                    directional[b.index] = sin(angle)
                    break
                }
            }
        } else {
            for index in [0, 1, 2, 4, 5] { directional[index] = omniGain }
        }
        // Directional weight: full at >= 1 m horizontal, fading
        // to omni at the listener and overhead/underfoot.
        let dist = state.distanceMeters
        let elevationFade = dist > 1e-9 ? min(1, horiz / dist) : 0
        let dirWeight = min(1, horiz) * elevationFade
        let omniWeight = 1 - dirWeight
        for index in [0, 1, 2, 4, 5] {
            out[index] = directional[index] * dirWeight
                + omniGain * omniWeight
        }
        // Energy-normalise so the blend never dips or swells.
        let energy = out.reduce(0) { $0 + $1 * $1 }.squareRoot()
        if energy > 1e-9 {
            for index in out.indices { out[index] *= gain / energy }
        }
        return MacSpatial51Gains553(fl: out[0], fr: out[1], fc: out[2],
                                     lfe: 0, bl: out[4], br: out[5])
    }
}

/// A playing channel competing for a spatial voice.
public struct MacSpatialVoiceCandidate553: Equatable {
    public var channel: Int
    public var attenuation: Double
    public var distanceMeters: Double
    public init(channel: Int, attenuation: Double, distanceMeters: Double) {
        self.channel = channel
        self.attenuation = attenuation
        self.distanceMeters = distanceMeters
    }
}

public enum MacSpatialRouting553 {
    /// Android's spatial voice cap; overflow falls back to stereo.
    public static let maxSpatialVoices = 8

    /// Deterministic split of playing channels into spatial and
    /// stereo sets. Inactive status routes everything to stereo
    /// (the seamless fallback); a route hot-swap is just a
    /// re-run of this split, so no channel is dropped or doubled.
    public static func route(
        candidates: [MacSpatialVoiceCandidate553],
        status: MacSpatialStatus553
    ) -> (spatial: [Int], stereo: [Int]) {
        let valid = candidates.filter {
            $0.attenuation.isFinite && $0.attenuation > 0
                && $0.distanceMeters.isFinite && $0.distanceMeters >= 0
        }
        guard status.isActive else {
            return ([], valid.map(\.channel).sorted())
        }
        let ranked = valid.sorted {
            if $0.attenuation != $1.attenuation {
                return $0.attenuation > $1.attenuation
            }
            if $0.distanceMeters != $1.distanceMeters {
                return $0.distanceMeters < $1.distanceMeters
            }
            return $0.channel < $1.channel
        }
        let spatial = ranked.prefix(maxSpatialVoices).map(\.channel).sorted()
        let stereo = ranked.dropFirst(maxSpatialVoices).map(\.channel).sorted()
        return (spatial, stereo)
    }
}

/// macOS surface descriptors for the toggle (menu bar + Settings
/// pane, keyboard shortcut). Stable localization keys, never
/// hard-coded English in the contract.
public enum MacSpatialSettings553 {
    public static let preferenceKey = "headTrackedSpatialAudio"
    public static let defaultEnabled = true
    public static let titleKey = "sound.headTrackedSpatial.title"
    public static let statusKey = "sound.headTrackedSpatial.status"
    public static let menuTitleKey = "menu.sound.headTrackedSpatial"
    public static let shortcutKeyEquivalent = "s"
    public static let shortcutModifiers = ["command", "option"]
}
