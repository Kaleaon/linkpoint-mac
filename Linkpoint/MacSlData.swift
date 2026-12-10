// Linkpoint for macOS — the "SLData" data-channel protocol (U-10, mirror cycle 69).
//
// The pure-Swift transliteration of the Android trunk's
// `core/voice/SlData.kt` (Linkpoint-Android remote main af0f1b4a,
// sessions 270/271, Dec 2, 2026; ported from linkpoint-base U-10 at
// base main f251ca87). UTF-8 JSON over the ordered SCTP channel the
// engine creates before the offer. Carries the join/primary
// handshake, throttled spatial position updates, per-peer mute/gain
// frames, and the server's mixer power/VAD frames.
//
// Wire facts (official viewer `llvoicewebrtc.cpp` constants):
//  - positions are GLOBAL world coordinates in centimetres (integers);
//    headings are unit quaternions scaled by 100 (integers);
//  - spatial updates are throttled to >= 100 ms and skipped when unchanged;
//  - per-peer gains are integers with a viewer quirk: volume * 200 when a
//    participant first joins, volume * 220 from setUserVolume — preserved
//    deliberately; both scales are named constants here.
//
// Outbound frames have fixed shapes and only ever contain UUIDs,
// integers and booleans, so they are built with string interpolation
// — no JSON allocation on the 10 Hz position path. Inbound parsing
// runs at most at the server's 100 ms frame cadence, which is
// control-plane frequency, and uses JSONSerialization (the trunk
// uses kotlinx.serialization.json; the shapes parsed are the same).
//
// The live SLData traffic flows through the core's
// `VoiceChannelSession` (the engine's data channel); this file is
// the parity mirror (and the test-vector target), not a second
// channel.
//
// KOTLIN/NATIVE INTEROP — CONFIRM AT FIRST XCODE BUILD
// (UNVERIFIED-ON-MACOS): see `MacVoiceTypes.swift`.

import Foundation

/// The "SLData" data-channel protocol. (`SlData.kt`.)
enum MacSlData {

    static let maxAudioDist: Float = 50.0
    static let positionUpdateIntervalMs: Int64 = 100
    static let levelScale: Float = 0.005
    static let levelStartPoint: Float = 0.18
    static let speakingAudioLevel: Float = 0.3
    static let joinGainScale: Int = 200
    static let setGainScale: Int = 220

    /// VoiceEarLocation (settings.xml): where the listener's ears are.
    enum EarLocation: Int {
        case camera = 0
        case avatar = 1
        case mixed = 2
    }

    /// A global position, centimetres, as sent on the wire.
    struct GlobalPos: Equatable {
        let x: Int
        let y: Int
        let z: Int

        /// Region-local metres -> global centimetres. x/y computed
        /// in Double: region origins reach ~256 000 m, where Float's
        /// 24-bit mantissa can no longer resolve a centimetre; z is
        /// computed in Float, exactly as the trunk does
        /// (`SlData.kt:63-70` — the trunk's z is
        /// `(local[2] * 100.0f).roundToInt()`).
        static func fromLocal(regionOriginXM: Double, regionOriginYM: Double, local: (Float, Float, Float)) -> GlobalPos {
            GlobalPos(
                x: Int(((regionOriginXM + Double(local.0)) * 100.0).rounded()),
                y: Int(((regionOriginYM + Double(local.1)) * 100.0).rounded()),
                z: Int((local.2 * 100).rounded())
            )
        }

        /// Region handle + local metres -> global centimetres
        /// (PR62 `SlData.GlobalPos.fromRegionHandle`): handle high
        /// 32 bits = origin X metres, low 32 = origin Y metres.
        static func fromRegionHandle(_ regionHandle: UInt64, localX: Float, localY: Float, localZ: Float) -> GlobalPos {
            let originXM = Double(regionHandle >> 32)
            let originYM = Double(regionHandle & 0xFFFF_FFFF)
            return GlobalPos(
                x: Int(((originXM + Double(localX)) * 100.0).rounded()),
                y: Int(((originYM + Double(localY)) * 100.0).rounded()),
                z: Int((localZ * 100).rounded()))
        }
    }

    /// A unit quaternion scaled by 100, as sent on the wire.
    struct Heading: Equatable {
        let x: Int
        let y: Int
        let z: Int
        let w: Int

        static func fromQuaternion(_ q: (Float, Float, Float, Float)) -> Heading {
            Heading(
                x: Int((q.0 * 100).rounded()),
                y: Int((q.1 * 100).rounded()),
                z: Int((q.2 * 100).rounded()),
                w: Int((q.3 * 100).rounded())
            )
        }

        static let identity = Heading(x: 0, y: 0, z: 0, w: 100)

        /// Z-up yaw quaternion (0 faces +X east, +pi/2 faces +Y
        /// north) — PR62 `Heading.fromYaw`.
        static func fromYaw(_ yawRadians: Float) -> Heading {
            let half = yawRadians * 0.5
            return Heading(x: 0, y: 0,
                           z: Int((sin(half) * 100).rounded()),
                           w: Int((cos(half) * 100).rounded()))
        }

        /// Z-up unit quaternion facing forward `(fx, fy, fz)` with
        /// world up `+Z` (yaw around `+Z`, then pitch around local
        /// `+Y`); degenerate vectors fall back to identity — PR62
        /// `Heading.fromForward`, verbatim.
        static func fromForward(_ fx: Float, _ fy: Float, _ fz: Float) -> Heading {
            let len = sqrt(fx * fx + fy * fy + fz * fz)
            if len <= 1e-5 { return .identity }
            let nx = fx / len
            let ny = fy / len
            let nz = min(max(fz / len, -1), 1)
            let halfYaw = atan2(ny, nx) * 0.5
            let halfPitch = -asin(nz) * 0.5
            let sz = sin(halfYaw)
            let cz = cos(halfYaw)
            let sy = sin(halfPitch)
            let cy = cos(halfPitch)
            return Heading(
                x: Int((-sz * sy * 100).rounded()),
                y: Int((cz * sy * 100).rounded()),
                z: Int((sz * cy * 100).rounded()),
                w: Int((cz * cy * 100).rounded()))
        }
    }

    // ------------------------------------------------------------------
    // Outbound frames
    // ------------------------------------------------------------------

    static func joinFrame(primary: Bool) -> String {
        primary ? "{\"j\":{\"p\":true}}" : "{\"j\":{\"p\":false}}"
    }

    static func leaveFrame() -> String { "{\"l\":true}" }

    static func pingFrame() -> String { "{\"ping\":true}" }

    /// Spatial frame: speaker pos/heading + listener pos/heading.
    static func spatialFrame(sp: GlobalPos, sh: Heading, lp: GlobalPos, lh: Heading) -> String {
        "{\"sp\":\(posJson(sp)),\"sh\":\(headingJson(sh)),\"lp\":\(posJson(lp)),\"lh\":\(headingJson(lh))}"
    }

    static func muteFrame(agentId: String, muted: Bool) -> String {
        "{\"m\":{\"\(agentId)\":\(muted)}}"
    }

    /// Per-peer gain frame. `initialJoin` selects the viewer's join
    /// scale (x200); a user slider change uses the setUserVolume
    /// scale (x220).
    static func gainFrame(agentId: String, volume: Float, initialJoin: Bool) -> String {
        let scale = initialJoin ? joinGainScale : setGainScale
        return "{\"ug\":{\"\(agentId)\":\(Int((volume * Float(scale)).rounded()))}}"
    }

    private static func posJson(_ p: GlobalPos) -> String {
        "{\"x\":\(p.x),\"y\":\(p.y),\"z\":\(p.z)}"
    }

    private static func headingJson(_ h: Heading) -> String {
        "{\"x\":\(h.x),\"y\":\(h.y),\"z\":\(h.z),\"w\":\(h.w)}"
    }

    // ------------------------------------------------------------------
    // Speaking levels (viewer meter mapping)
    // ------------------------------------------------------------------

    /// Mixer power -> UI level in [0,1], the viewer's curve.
    static func computeLevel(powerRaw: Float, vad: Bool) -> Float {
        if !vad && powerRaw <= 0 { return 0 }
        return min(max(levelStartPoint + powerRaw * levelScale, 0), 1)
    }

    static func isSpeaking(level: Float, vad: Bool) -> Bool {
        vad || level >= speakingAudioLevel
    }

    // ------------------------------------------------------------------
    // Inbound frames
    // ------------------------------------------------------------------

    enum Inbound: Equatable {
        case peerJoined(agentId: String, primary: Bool)
        case peerLeft(agentId: String)
        case peerLevel(agentId: String, level: Float, speaking: Bool)
        case moderatorMute(agentId: String, muted: Bool)
        case moderatorGain(agentId: String, gain: Int)
    }

    /// Parse one inbound SLData message into zero or more events.
    /// Unknown keys and malformed entries are skipped, never thrown
    /// — the channel must survive a server frame this client
    /// predates. (`SlData.kt:174-211`.)
    static func parseInbound(_ text: String) -> [Inbound] {
        guard let data = text.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return []
        }
        var events: [Inbound] = []
        for (key, value) in root {
            switch key {
            case "m":
                parseUuidBoolMap(value) { id, muted in
                    events.append(.moderatorMute(agentId: id, muted: muted))
                }
            case "ug":
                parseUuidIntMap(value) { id, gain in
                    events.append(.moderatorGain(agentId: id, gain: gain))
                }
            default:
                guard isCanonicalUuid(key),
                      let peer = value as? [String: Any] else { continue }
                if let join = peer["j"] as? [String: Any] {
                    events.append(.peerJoined(agentId: key, primary: join["p"] as? Bool ?? false))
                }
                if peer["l"] as? Bool == true {
                    events.append(.peerLeft(agentId: key))
                }
                if peer.keys.contains("p") || peer.keys.contains("V") {
                    let power = (peer["p"] as? NSNumber)?.floatValue ?? 0
                    let vad = peer["V"] as? Bool ?? false
                    let level = computeLevel(powerRaw: power, vad: vad)
                    events.append(.peerLevel(agentId: key, level: level, speaking: isSpeaking(level: level, vad: vad)))
                }
            }
        }
        return events
    }

    /// A canonical-UUID key check (the trunk parses with
    /// `UUID.fromString`, lenient; a non-canonical key is skipped
    /// like any other malformed entry either way, and a real
    /// mixer's keys are canonical, so there is no behavioural
    /// difference on real traffic).
    static func isCanonicalUuid(_ s: String) -> Bool {
        UUID(uuidString: s) != nil && s.count == 36
    }

    private static func parseUuidBoolMap(_ value: Any?, emit: (String, Bool) -> Void) {
        guard let map = value as? [String: Any] else { return }
        for (key, v) in map {
            guard isCanonicalUuid(key) else { continue }
            emit(key, v as? Bool ?? false)
        }
    }

    private static func parseUuidIntMap(_ value: Any?, emit: (String, Int) -> Void) {
        guard let map = value as? [String: Any] else { return }
        for (key, v) in map {
            guard isCanonicalUuid(key) else { continue }
            // The content fallback keeps string-encoded integers readable.
            if let n = v as? NSNumber {
                emit(key, n.intValue)
            } else if let s = v as? String, let n = Int(s) {
                emit(key, n)
            } else {
                emit(key, 0)
            }
        }
    }
}
