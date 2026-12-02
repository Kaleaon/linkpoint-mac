// Linkpoint for macOS — voice signaling shapes (U-10/U-62, mirror cycle 69).
//
// The pure-Swift mirror of the Android trunk's
// `core/voice/VoiceSignaling.kt` (Linkpoint-Android remote main
// af0f1b4a, sessions 270/271, Dec 2, 2026; ported from linkpoint-base
// U-10 + U-62 at base main f251ca87). HTTPS LLSD capability
// transport for WebRTC voice signaling.
//
// SL voice signaling is HTTPS POSTs of XML LLSD to per-region caps —
// not WebSockets. The trunk's `VoiceSignaling` is the only place in
// the voice stack that touches the wire; it follows the pattern the
// rest of the core uses (an LLSD XML body, the LLSD Accept header,
// replies parsed with `Llsd`). Payload shapes follow the official
// viewer's `llvoicewebrtc.cpp` flow.
//
// THE SHELL NEVER POSTS VOICE CAPS ITSELF. The live POSTs are the
// core's (`VoiceSignaling`, over the core's `Http`); this file models
// the request bodies the core builds and the reply shapes it parses,
// so the shapes can be vector-verified in Swift without a session.
// Where the trunk needs the LLSD layer, the mirror works on the
// already-parsed `[String: Any?]` map the adapter hands it (the
// adapter's LLSD decoding is the core's — the shell never re-parses
// LLSD XML).
//
// KOTLIN/NATIVE INTEROP — CONFIRM AT FIRST XCODE BUILD
// (UNVERIFIED-ON-MACOS): see `MacVoiceTypes.swift`.

import Foundation

/// HTTPS LLSD capability transport for WebRTC voice signaling —
/// the payload shapes, not the transport. (`VoiceSignaling.kt`.)
enum MacVoiceSignaling {

    // MARK: - Reply

    /// One POST's outcome: HTTP status plus the parsed LLSD reply,
    /// if any. (`VoiceSignaling.kt:21-24`.)
    struct Reply: Equatable {
        let httpCode: Int
        let body: [String: Any?]?

        var successful: Bool { (200...299).contains(httpCode) }

        static func == (lhs: Reply, rhs: Reply) -> Bool {
            lhs.httpCode == rhs.httpCode
        }
    }

    /// Whether a logout POST counts as success: 2xx, or HTTP 404
    /// (the server already reaped the session — benign).
    /// (`VoiceSignaling.kt:133-143`.)
    static func logoutSucceeded(httpCode: Int) -> Bool {
        (200...299).contains(httpCode) || httpCode == 404
    }

    // MARK: - SimulatorFeatures (the gate)

    /// The seed-cap request body: the LLSD list `["SimulatorFeatures"]`.
    /// (`VoiceSignaling.kt:53-76`.)
    static let simulatorFeaturesRequest: [String] = ["SimulatorFeatures"]

    /// Pick the features map out of a seed reply: the seed answers
    /// with the features nested under the cap name; some grids
    /// answer with the features map at the top level.
    /// (`VoiceSignaling.kt:70-74`.)
    static func featuresMap(from reply: [String: Any?]?) -> [String: Any?]? {
        guard let root = reply else { return nil }
        if let nested = root["SimulatorFeatures"] as? [String: Any?] { return nested }
        return root
    }

    // MARK: - ParcelVoiceInfoRequest

    /// The parcel-voice request body: an empty LLSD map.
    /// (`VoiceSignaling.kt:77-88`.)
    static let parcelVoiceInfoRequest: [String: Any?] = [:]

    /// Parse a ParcelVoiceInfoRequest reply into `MacParcelVoiceInfo`.
    /// Missing keys fail safe to 0 / "" — the trunk reads the same
    /// defaults (`:80-87`).
    static func parseParcelVoiceInfo(_ root: [String: Any?]?) -> MacParcelVoiceInfo? {
        guard let root = root else { return nil }
        let creds = root["voice_credentials"] as? [String: Any?]
        return MacParcelVoiceInfo(
            parcelLocalId: (root["parcel_local_id"] as? NSNumber)?.intValue ?? 0,
            regionName: root["region_name"] as? String ?? "",
            channelUri: creds?["channel_uri"] as? String ?? "",
            channelCredentials: creds?["channel_credentials"] as? String ?? "",
            voiceServerType: creds?["voice_server_type"] as? String ?? ""
        )
    }

    // MARK: - ProvisionVoiceAccountRequest

    /// Build a provision request body: the caller's channel fields
    /// plus `voice_server_type` = "webrtc" and the `jsep` offer.
    /// (`VoiceSignaling.kt:96-111`.)
    static func provisionFields(channelFields: [String: Any?], offerSdp: String) -> [String: Any?] {
        var fields = channelFields
        fields["voice_server_type"] = MacVoiceServerType.webRTC
        fields["jsep"] = ["type": "offer", "sdp": offerSdp]
        return fields
    }

    /// Parse a provision reply into `MacProvisionAnswer`. Null on any
    /// failure (unparseable reply, missing jsep or viewer_session).
    /// (`VoiceSignaling.kt:104-110`.)
    static func parseProvisionAnswer(_ root: [String: Any?]?) -> MacProvisionAnswer? {
        guard let root = root,
              let jsep = root["jsep"] as? [String: Any?],
              let answerSdp = jsep["sdp"] as? String,
              let viewerSession = root["viewer_session"] as? String else { return nil }
        return MacProvisionAnswer(
            viewerSession: viewerSession,
            answerSdp: answerSdp,
            iceServers: parseIceServers(root["ice_servers"])
        )
    }

    /// Parse a provision answer's `ice_servers` array. Entries with
    /// no urls are skipped; `urls` may be a list or a single string.
    /// (`VoiceSignaling.kt:178-199`.)
    static func parseIceServers(_ node: Any?) -> [MacIceServerConfig] {
        guard let array = node as? [Any?] else { return [] }
        var servers: [MacIceServerConfig] = []
        for entry in array {
            guard let map = entry as? [String: Any?] else { continue }
            let urls: [String]
            if let list = map["urls"] as? [String] {
                urls = list
            } else if let single = map["urls"] as? String {
                urls = [single]
            } else {
                urls = []
            }
            guard !urls.isEmpty else { continue }
            servers.append(MacIceServerConfig(
                urls: urls,
                username: map["username"] as? String,
                credential: map["credential"] as? String
            ))
        }
        return servers
    }

    // MARK: - SpatialVoiceModerationRequest (U-62)

    /// Build a moderation POST body: exactly the viewer's
    /// (`llnearbyvoicemoderation.cpp` @ cf586871):
    /// `{operand, agent_id?}` — the `_all` forms omit `agent_id`.
    /// (`VoiceSignaling.kt:122-131`.) The operand's wire string is
    /// its raw value (`MacModerationOperand`, `VoiceModeration.swift`).
    static func moderateFields(operand: MacModerationOperand, agentId: String?) -> [String: Any?] {
        var fields: [String: Any?] = ["operand": operand.rawValue]
        if let agentId = agentId { fields["agent_id"] = agentId }
        return fields
    }

    // MARK: - Logout

    /// Build a logout POST body. (`VoiceSignaling.kt:133-143`.)
    static func logoutFields(viewerSession: String) -> [String: Any?] {
        [
            "logout": true,
            "viewer_session": viewerSession,
            "voice_server_type": MacVoiceServerType.webRTC,
        ]
    }

    // MARK: - VoiceSignalingRequest (trickle)

    /// Build a trickle POST body. The caller passes EITHER a
    /// candidates array OR the completion sentinel — the two keys
    /// must never appear in the same request (protocol invariant,
    /// enforced here by construction): `candidates` non-nil sends
    /// the batch form; the sentinel is sent only by passing
    /// candidates = nil, completed = true. Passing neither sends
    /// nothing (nil — the trunk returns false without posting).
    /// (`VoiceSignaling.kt:153-176`.)
    static func trickleFields(viewerSession: String, candidates: [MacVoiceCandidate]?, completed: Bool) -> [String: Any?]? {
        var fields: [String: Any?] = [
            "viewer_session": viewerSession,
            "voice_server_type": MacVoiceServerType.webRTC,
        ]
        if let candidates = candidates {
            fields["candidates"] = candidates.map { c -> [String: Any?]([
                "candidate": c.candidate,
                "sdpMid": c.sdpMid ?? "",
                "sdpMLineIndex": c.sdpMLineIndex,
            ]) }
        } else if completed {
            fields["candidate"] = ["completed": true]
        } else {
            return nil
        }
        return fields
    }
}
