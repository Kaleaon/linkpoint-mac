// Linkpoint for macOS — the voice engine boundary (U-10/U-32, mirror cycle 69).
//
// The pure-Swift mirror of the Android trunk's
// `core/voice/VoiceEngine.kt` (Linkpoint-Android remote main af0f1b4a,
// sessions 270/271, Dec 2, 2026; ported from linkpoint-base U-10 at
// base main f251ca87). The platform boundary: everything WebRTC-media
// lives behind these protocols, on the platform side. The core
// contains no WebRTC native code and never will — it speaks SDP
// strings, ICE candidates and SLData text frames; the engine speaks
// media.
//
// NO IMPLEMENTATION EXISTS YET (U-32). This file is the shape the
// U-32 engine must satisfy — Apple WebRTC / VoiceProcessingIO — and
// the contract it must honour. Until an engine is installed on
// `ViewerSession.voice`, joins fail cleanly with "No voice engine
// installed" (`MacVoiceControllerModel.joinRefusalWithoutEngine`,
// trunk `VoiceController.kt:157`). Nothing in this file opens a peer
// connection, captures audio, or claims a live call.
//
// BRIDGING NOTE — FIRST XCODE BUILD: the core's `VoiceEngine` is a
// Kotlin interface, so the engine the core actually holds is a
// Kotlin-side object; a Swift implementation cannot simply be
// assigned to `session.voice.engine` from Swift. U-32's job is to
// decide the bridging shape (a Kotlin/Native-side engine written
// against the core interface, or a Swift class conforming to the
// exported protocol) and pin it against the built framework. This
// file pins the CONTRACT — the method names, the call order, and
// the six contract points — so that decision starts from the
// trunk's own words, not from a guess.
//
// The contract an engine must honour (the core relies on every point):
//  1. Peer connections are created with Unified Plan SDP, `max-bundle`,
//     `require` RTCP mux, continual ICE gathering (PR62:
//     GATHER_CONTINUALLY, was GATHER_ONCE), and the ICE servers from
//     `createPeerConnection` (cached provisioned TURN when present,
//     else grid STUN defaults).
//  2. `createDataChannel` is called by the core BEFORE `createOffer`;
//     the returned channel is the ordered "SLData" channel and must
//     appear in the offer's SDP, or the voice server rejects spatial
//     control.
//  3. `addMicrophoneTrack` attaches the engine's audio capture track
//     before the offer is created.
//  4. SDP crosses the boundary as plain strings: the core munges the
//     offer (see `MacSdpMunger`) and calls `setLocalDescription` with
//     the munged text, then optionally updates ICE servers via
//     `updateIceServers` (provisioned TURN, PR62) and calls
//     `setRemoteDescription` with the server's answer, verbatim.
//  5. Listener callbacks may arrive on ANY engine thread. The core
//     funnels them onto its signaling scope; implementations must never
//     block in a callback.
//  6. `close` releases all native resources and is idempotent; the core
//     calls it exactly once per session, but a defensive engine
//     tolerates repeats.
//
// macOS parameters: the Apple engine is VoiceProcessingIO (the OS
// voice-processing effect) behind the WebRTC APM; the macOS engine
// applies `MacVoiceProcessingSettings` where the platform allows
// (see `VoiceProcessingSettings.swift`). No touch, no CallKit — a
// desktop engine, driven from the session window and the menu bar.

import Foundation

/// The voice engine boundary. (`VoiceEngine.kt:37-55`.)
protocol MacVoiceEngine: AnyObject {
    /// Create one peer connection with the given ICE servers.
    func createPeerConnection(iceServers: [MacIceServerConfig]) -> any MacVoicePeerConnection

    /// Apply the voice-processing settings (U-62): echo cancellation /
    /// AGC / noise-suppression level (the WebRTC software APM) and, on
    /// platforms that have one, the OS effect (Apple VoiceProcessingIO).
    /// Default no-op: engines that cannot apply processing leave the
    /// call unimplemented and the core never requires it. The core
    /// calls this when the peer connection is created and again
    /// whenever the app changes the settings; the engine applies the
    /// values where its platform allows and ignores the rest.
    func applyVoiceProcessing(settings: MacVoiceProcessingSettings)
}

extension MacVoiceEngine {
    func applyVoiceProcessing(settings: MacVoiceProcessingSettings) {
        // Default no-op — see the header note. PR62: a live engine
        // re-applies to every active peer by swapping its audio
        // track/source (preserving the remembered mic-enabled flag);
        // listen-only peers are skipped. It must NOT unmute.
    }
}

extension MacVoicePeerConnection {
    func updateIceServers(iceServers: [MacIceServerConfig]) {
        // Default no-op — engines without setConfiguration keep the
        // servers they were created with (PR62 default).
    }
}

/// One WebRTC peer connection, engine-side. (`VoiceEngine.kt:58-79`.)
protocol MacVoicePeerConnection: AnyObject {
    /// Set by the core before any other call.
    var listener: (any MacVoicePeerListener)? { get set }

    /// Create the ordered data channel with `label` ("SLData"). Must
    /// precede `createOffer`.
    func createDataChannel(label: String) -> any MacVoiceDataChannel

    /// Attach the engine's microphone capture track. Must precede
    /// `createOffer`.
    func addMicrophoneTrack()

    func createOffer() async throws -> String

    /// Apply the (core-munged) local offer SDP.
    func setLocalDescription(sdp: String) async throws

    /// Update ICE servers (provisioned TURN relays) via the peer
    /// connection's setConfiguration, BEFORE the remote answer, so
    /// continual gathering can allocate relay candidates (PR62
    /// `VoicePeerConnection.updateIceServers`). Default no-op;
    /// empty lists and closed peers are ignored by the engine.
    func updateIceServers(iceServers: [MacIceServerConfig])

    /// Apply the server's answer SDP, verbatim.
    func setRemoteDescription(sdp: String) async throws

    /// Enable/disable microphone capture (mute).
    func setMicrophoneEnabled(enabled: Bool)

    func close()
}

/// Engine -> core notifications. May be called from any engine thread;
/// never block. (`VoiceEngine.kt:82-86`.)
protocol MacVoicePeerListener: AnyObject {
    func onIceCandidate(candidate: MacVoiceCandidate)
    func onIceGatheringComplete()
    func onIceConnectionFailed()
}

/// The ordered "SLData" data channel, engine-side. Text frames only.
/// (`VoiceEngine.kt:89-98`.)
protocol MacVoiceDataChannel: AnyObject {
    /// Set by the core before the offer is created.
    var listener: (any MacVoiceDataChannelListener)? { get set }

    var isOpen: Bool { get }

    /// Send one text frame; false when the channel is not open.
    func send(text: String) -> Bool

    func close()
}

/// Channel -> core notifications. May be called from any engine thread;
/// never block. (`VoiceEngine.kt:101-104`.)
protocol MacVoiceDataChannelListener: AnyObject {
    func onOpen()
    func onMessage(text: String)
}
