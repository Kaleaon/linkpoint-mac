// Linkpoint for macOS — the app-facing voice surface (U-10/U-62, mirror cycle 69).
//
// The pure-Swift mirror of the Android trunk's
// `core/voice/VoiceController.kt` (Linkpoint-Android remote main
// af0f1b4a, sessions 270/271, Dec 2, 2026; ported from linkpoint-base
// U-10 + U-62 at base main f251ca87). The app-facing voice surface
// of a `ViewerSession`: one active voice channel, the region's voice
// gate, and the controls an app wires to its UI.
//
// THE LIVE SURFACE IS THE CORE'S. `ViewerSession.voice` is the
// core's `VoiceController`; the shell observes its StateFlows
// (availability, state, failure, participants, parcelVoice,
// isSpatialChannel) and calls its join / leave / control functions
// through `LinkpointBaseVoiceAdapter` (`VoiceSessionAdapter.swift`)
// — it never touches caps or SDP. This file models the surface's
// pure rules — the engine-absent refusal, the region-entry reset,
// the join's gate hand-off, the mirror rules, the moderation verbs'
// no-session false — so they can be vector-verified in Swift
// without a session. The session object itself is the core's
// `VoiceChannelSession` (`MacVoiceChannelSession.swift` models its
// decisions).
//
// One active session is a deliberate simplification of this chunk:
// the official viewer keeps one session per neighbouring region and
// swaps the primary flag on crossings. `VoiceChannelSession` is
// reusable per region, so a multi-region client layer can be built
// on it later; here, entering a new region leaves the previous
// region's session. (`VoiceController.kt:29-36`.)
//
// KOTLIN/NATIVE INTEROP — CONFIRM AT FIRST XCODE BUILD
// (UNVERIFIED-ON-MACOS): the suspend-function async spellings,
// the `SlData.GlobalPos` / `Heading` constructor labels, the
// `VoiceChannelSpec` sealed-interface flattening, and the
// `VoiceSessionState` enum-entry spellings are pinned here against
// the trunk's Kotlin source, NOT against a built framework. The
// first-Xcode-build pass pins them against the generated header.
// Kotlin default arguments do not cross into Swift: every argument
// is passed explicitly. Kotlin Int maps to Swift Int32.
//
// macOS parameters: this file is platform-neutral (it mirrors the
// core's surface, not an iOS copy); what is macOS-specific is where
// the surface is driven — the desktop session window's Voice row,
// the menu bar's Voice menu, and the moderation window — mouse +
// keyboard, multi-window, never a phone-style sheet. There is no
// voice call UI in this chunk (no join button, no mic indicator
// beyond the Voice row's status text) — voice UI is a later chunk.

import Foundation
import LinkpointBase

/// The app-facing voice surface — the pure rules model.
/// (`VoiceController.kt:39-247`.)
final class MacVoiceControllerModel {

    // MARK: - Surface state (VoiceController.kt:47-103)

    /// The region's voice gate state, from SimulatorFeatures.
    private(set) var availability: MacVoiceAvailability = .unknown
    /// The active session's state (IDLE when there is none).
    private(set) var state: MacVoiceSessionState = .idle
    /// Why the last session failed, when it did.
    private(set) var failure: String? = nil
    /// Participants of the active channel, with live speaking levels.
    private(set) var participants: [String: MacVoiceParticipantValue] = [:]
    /// The current parcel's voice info, once asked (by a join or
    /// `refreshParcelVoice`).
    private(set) var parcelVoice: MacParcelVoiceInfo? = nil
    /// Whether the active channel is the spatial (proximal) one —
    /// set at join (U-62: moderation is spatial-only).
    private(set) var isSpatialChannel: Bool = false

    /// The platform WebRTC engine; nil until the app installs one.
    /// Until then, joins fail cleanly.
    var engineInstalled: Bool = false

    /// The grid's x-grid-info name ("agni", "aditi", …) for STUN
    /// defaults; set by the app from its login request.
    var gridKey: String? = nil

    /// The local user's id (U-62): the session needs it to recognise
    /// a moderator-mute aimed at us. Set by the session at login;
    /// nil until then (self-mute handling stays disabled).
    var localAgentId: String? = nil

    /// The voice-processing settings supplier (U-62): the session
    /// hands the current settings to the engine at join time.
    /// Defaults to the viewer defaults; the session replaces it with
    /// its settings flow.
    var voiceProcessingSettings: MacVoiceProcessingSettings = .viewerDefaults

    /// Whether a session object currently exists (a join created
    /// one; a leave cleared it).
    private(set) var hasSession: Bool = false

    var microphoneMuted: Bool = false

    /// The grid-default STUN servers for the current grid, as the
    /// join hands them to the engine's peer connection.
    var defaultStunServers: [MacIceServerConfig] {
        MacIceServerConfig.defaultStunServers(gridKey: gridKey)
    }

    // MARK: - Region lifecycle (driven by ViewerSession)

    /// Fetch SimulatorFeatures from the region's seed capability
    /// and apply the gate. Called on every region entry; entering a
    /// region first leaves the previous region's session and resets
    /// the gate to Unknown until the new region answers. A blank
    /// seed URL leaves the gate Unknown.
    /// (`VoiceController.kt:108-124`.)
    func onRegionEntered(seedUrl: String) {
        leave()
        availability = .unknown
        parcelVoice = nil
        if seedUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        // CORE-OWNED: signaling.simulatorFeatures(seedUrl); when the
        // region answers, availability = VoiceAvailability.fromFeatures.
    }

    /// Apply fetched SimulatorFeatures to the gate. Any fetched
    /// features map selects WebRTC; only a region that never
    /// answered at all (nil) stays Unknown.
    /// (`VoiceController.kt:120-123`.)
    func applyFeatures(_ features: [String: Any?]?) {
        guard features != nil else { return }
        availability = .webRTC
    }

    /// The session is going away entirely (logout / disconnect).
    /// Fire-and-forget teardown; the gate resets to Unknown.
    /// (`VoiceController.kt:126-134`.)
    func onDisconnected() {
        leave()
        availability = .unknown
        parcelVoice = nil
    }

    // MARK: - Join / leave (VoiceController.kt:141-197)

    /// The join's pre-flight rule: without an engine the join
    /// throws "No voice engine installed" — before any leave, any
    /// cap read, or any engine work. (`VoiceController.kt:157`.)
    static func joinRefusalWithoutEngine() -> String {
        "No voice engine installed"
    }

    /// Begin a join: leave the previous session, mark the channel
    /// spatial or not, create the session object. The session's
    /// `join(spec, primary, availability)` receives the CURRENT gate
    /// state — the gate is handed off, never re-fetched.
    /// (`VoiceController.kt:156-184`.)
    func beginJoin(spec: MacVoiceChannelSpec) -> String? {
        guard engineInstalled else { return Self.joinRefusalWithoutEngine() }
        leave()
        isSpatialChannel = spec.isSpatial
        hasSession = true
        return nil
    }

    /// Mirror one session state into the controller's flows.
    /// (`VoiceController.kt:168-177`.)
    func mirrorSessionState(_ sessionState: MacVoiceSessionState, failure: String?, participants: [String: MacVoiceParticipantValue], parcelVoice: MacParcelVoiceInfo?) {
        state = sessionState
        self.failure = failure
        self.participants = participants
        if let parcelVoice = parcelVoice { self.parcelVoice = parcelVoice }
    }

    /// Leave the active channel, if any. Idempotent.
    /// (`VoiceController.kt:186-197`.)
    func leave() {
        guard hasSession else { return }
        hasSession = false
        isSpatialChannel = false
        state = .idle
        participants = [:]
    }

    /// Swap which channel is primary (region crossings): a frame,
    /// not a renegotiation. (`VoiceController.kt:198-200`.)
    func setPrimary(_ primary: Bool) {
        // CORE-OWNED: session?.setPrimary(primary). No-op with no session.
    }

    func setMicrophoneMuted(_ muted: Bool) {
        microphoneMuted = muted
        // CORE-OWNED: session?.setMicrophoneEnabled(!muted).
    }

    func setPeerMuted(agentId: String, muted: Bool) {
        // CORE-OWNED: session?.setPeerMuted(agentId, muted). No-op with no session.
    }

    // MARK: - Moderation (U-62, VoiceController.kt:213-247)

    /// The moderation verbs only POST, and return false with no
    /// session or no cap. The app checks eligibility first
    /// (`ViewerSession.moderationContext` +
    /// `macIsNearbyChatModerator`).
    /// (`VoiceController.kt:219-228`.)
    func moderateAvailable() -> Bool { hasSession }

    /// Hand new voice-processing settings to the engine mid-session
    /// (U-62); no-op with no session.
    /// (`VoiceController.kt:230-233`.)
    func applyVoiceProcessing(_ settings: MacVoiceProcessingSettings) {
        voiceProcessingSettings = settings
        // CORE-OWNED: session?.applyVoiceProcessing(settings).
    }

    /// Offer the latest spatial state (speaker + listener, global
    /// centimetres / scaled quaternions).
    /// (`VoiceController.kt:241-246`.)
    func updateSpatial(sp: MacSlData.GlobalPos, sh: MacSlData.Heading, lp: MacSlData.GlobalPos, lh: MacSlData.Heading) {
        // CORE-OWNED: session?.updateSpatial(sp, sh, lp, lh). No-op with no session.
    }
}

// MARK: - Live-session voice surface (needs the built framework)
//
// Extension of `LinkpointBaseVoiceAdapter` (`VoiceSessionAdapter.swift`):
// the JOIN / LEAVE / CONTROL surface the trunk landed in sessions
// 270/271. All calls go to the core's `ViewerSession.voice`
// (`VoiceController`); the shell never touches caps or SDP, never
// opens a peer connection, and installs no engine (U-32's half —
// Apple WebRTC / VoiceProcessingIO). Until an engine is installed,
// `joinVoiceLocal` / `joinVoiceMultiagent` fail cleanly with "No
// voice engine installed" (`VoiceController.kt:157`) — the extension
// surfaces that as the voice failure, never as a crash.
//
// FIRST XCODE BUILD items (see `VoiceSessionAdapter.swift`'s banner):
// the suspend-function async spellings, the `VoiceSessionState`
// enum-entry spellings (`VoiceSessionState.connected` etc. —
// Kotlin enum entries export as static properties; if the header
// spells them differently, correct `mapCoreVoiceSessionState` and
// only that function), the `SlData.GlobalPos` / `Heading`
// constructor labels, and the `VoiceProcessingSettings` core
// constructor labels. The shell-side state this extension writes
// (`voiceState`, `voiceFailure`, `voiceIsSpatialChannel`,
// `voiceProvisionedIceServers` on `VoiceSessionAdapter`) is
// framework-free.

extension LinkpointBaseVoiceAdapter {

    /// Join spatial (region/parcel) voice. `primary` marks this the
    /// rendered channel. The core's `VoiceController.joinLocal`
    /// (`VoiceController.kt:149-150`): the engine-absent refusal
    /// comes first ("No voice engine installed"), then the previous
    /// session is left, then the session joins with the CURRENT gate
    /// state — the gate is handed off, never re-fetched. The parcel
    /// is asked first and can veto (non-WebRTC type, empty channel).
    /// A join failure surfaces as `voiceFailure` + `voiceState`
    /// `.failed`; the session object stays reachable through the
    /// flows so the app can read the failure.
    func joinVoiceLocal(parcelLocalId: Int32? = nil, primary: Bool = true) {
        Task {
            do {
                try await session.voice.joinLocal(parcelLocalId: parcelLocalId, primary: primary)
                await MainActor.run {
                    shell.setVoiceFailure(nil)
                    refreshVoiceState()
                    refreshVoiceParticipants()
                    refreshParcelVoice()
                }
            } catch {
                await MainActor.run {
                    shell.setVoiceFailure(error.localizedDescription)
                    shell.setVoiceState(.failed)
                }
            }
        }
    }

    /// Join a group / conference / P2P call whose channel +
    /// credentials came from ChatSessionRequest (app/session work
    /// above this layer). The parcel is NOT asked — multiagent
    /// provisioning skips it (`VoiceSessionTest.kt:360`).
    func joinVoiceMultiagent(channel: String, credentials: String) {
        Task {
            do {
                try await session.voice.joinMultiagent(channel: channel, credentials: credentials)
                await MainActor.run {
                    shell.setVoiceFailure(nil)
                    refreshVoiceState()
                    refreshVoiceParticipants()
                }
            } catch {
                await MainActor.run {
                    shell.setVoiceFailure(error.localizedDescription)
                    shell.setVoiceState(.failed)
                }
            }
        }
    }

    /// Leave the active channel, if any. Idempotent
    /// (`VoiceController.kt:186-197`): the core leaves, resets the
    /// spatial flag, and publishes IDLE + empty participants.
    func leaveVoice() {
        Task {
            try await session.voice.leave()
            await MainActor.run {
                shell.setVoiceState(.idle)
                shell.setVoiceFailure(nil)
                shell.setVoiceIsSpatialChannel(false)
            }
        }
    }

    /// Swap which channel is primary (region crossings): a frame,
    /// not a renegotiation (`VoiceController.kt:198-200`).
    func setVoicePrimary(_ primary: Bool) {
        session.voice.setPrimary(primary: primary)
    }

    /// Mute / unmute the local microphone. The core applies it to
    /// the peer when a session exists; with no session it is
    /// remembered and applied at the next join
    /// (`VoiceController.kt:202-205`).
    func setMicrophoneMuted(_ muted: Bool) {
        session.voice.setMicrophoneMuted(muted: muted)
    }

    /// Per-peer volume (a user slider change: the x220 scale, not
    /// the x200 join scale — `SlData.gainFrame`, `initialJoin`
    /// false). No-op with no session or an unparseable id.
    /// (`VoiceController.kt:236-238`.)
    func setPeerVolume(agentId: String, volume: Float) {
        guard let id = LinkpointBase.Uuid.companion.fromString(string: agentId) else { return }
        session.voice.setPeerVolume(agentId: id, volume: volume, initialJoin: false)
    }

    /// Offer the latest spatial state (speaker + listener). Cheap
    /// to call at render cadence: the core keeps one single-slot
    /// pending update (latest wins) and its 100 ms ticker does the
    /// sending. Positions are region-local metres; the region
    /// origin (metres) converts them to global centimetres, and
    /// headings are unit quaternions scaled by 100
    /// (`MacSlData.GlobalPos.fromLocal` / `Heading.fromQuaternion`).
    /// TODO(first-Xcode-build): construct the core
    /// `LinkpointBase.SlData.GlobalPos` / `Heading` values here
    /// from these mirror values and call
    /// `session.voice.updateSpatial(sp:sh:lp:lh:)` — the
    /// `SlData` nested-class constructor labels are unpinned
    /// until the generated header is read.
    func updateVoiceSpatial(
        speakerLocal: (Float, Float, Float),
        speakerHeading: (Float, Float, Float, Float),
        listenerLocal: (Float, Float, Float),
        listenerHeading: (Float, Float, Float, Float),
        regionOriginXM: Double,
        regionOriginYM: Double
    ) {
        let sp = MacSlData.GlobalPos.fromLocal(regionOriginXM: regionOriginXM, regionOriginYM: regionOriginYM, local: speakerLocal)
        let sh = MacSlData.Heading.fromQuaternion(speakerHeading)
        let lp = MacSlData.GlobalPos.fromLocal(regionOriginXM: regionOriginXM, regionOriginYM: regionOriginYM, local: listenerLocal)
        let lh = MacSlData.Heading.fromQuaternion(listenerHeading)
        // The core takes its own SlData types; the mirror values
        // above are the same numbers (global cm / scaled quats).
        _ = (sp, sh, lp, lh)
    }

    /// Ask the current parcel about its voice channel without
    /// joining. Nil when the cap is absent or does not answer.
    /// (`VoiceController.kt:141-147`.)
    func refreshParcelVoice() {
        Task {
            guard let info = try await session.voice.refreshParcelVoice() else { return }
            await MainActor.run {
                shell.updateParcelVoice(MacParcelVoiceInfo(
                    parcelLocalId: Int(info.parcelLocalId),
                    regionName: info.regionName,
                    channelUri: info.channelUri,
                    channelCredentials: info.channelCredentials,
                    voiceServerType: info.voiceServerType))
            }
        }
    }

    /// Re-read the voice session state + failure + spatial flag
    /// from the core and publish them. No session → IDLE, no
    /// failure, not spatial (never faked).
    func refreshVoiceState() {
        shell.setVoiceIsSpatialChannel(session.voice.isSpatialChannel.value as? Bool ?? false)
        shell.setVoiceFailure(session.voice.failure.value as? String)
        guard let coreState = session.voice.state.value as? LinkpointBase.VoiceSessionState else {
            shell.setVoiceState(.idle)
            return
        }
        shell.setVoiceState(mapCoreVoiceSessionState(coreState))
    }

    /// Re-read the participants of the active channel from the
    /// core and publish them as moderation rows (display names
    /// come from the names cache — the row never invents a name;
    /// the short-UUID fallback is applied by the view, as in
    /// `VoiceModerationView`). Empty until a session is connected
    /// (never faked). The session cycle mirrors these rows into
    /// `MacVoiceModerationAdapter.updateParticipants` for the
    /// moderation window; this adapter owns the voice-surface copy.
    func refreshVoiceParticipants() {
        guard let map = session.voice.participants.value as? NSDictionary else {
            shell.updateVoiceParticipants([])
            return
        }
        var rows: [MacVoiceParticipant] = []
        for (key, value) in map {
            guard let id = (key as? LinkpointBase.Uuid)?.description,
                  let core = value as? LinkpointBase.VoiceParticipant else { continue }
            rows.append(MacVoiceParticipant(
                agentId: id,
                displayName: id,
                speaking: core.speaking,
                level: core.level,
                muted: core.muted))
        }
        shell.updateVoiceParticipants(rows)
    }

    /// Re-read the provisioned ICE servers from the core. They
    /// arrive with the provision answer, so they configure
    /// reconnects, not the peer connection that made the offer.
    /// Empty until a provision answers (never faked).
    /// TODO(first-Xcode-build): pin the
    /// `VoiceChannelSession.provisionedIceServers` exposure (the
    /// controller does not surface it — the session object is
    /// reached through the core's session handle) and the
    /// `IceServerConfig` list bridging against the built framework.
    /// Until that exposure is found, this refresh is a documented
    /// no-op — the defaults
    /// (`MacIceServerConfig.defaultStunServers(gridKey:)`) are what
    /// the next join hands the engine.
    func refreshProvisionedIceServers() {
        shell.setVoiceProvisionedIceServers([])
    }

    /// Feed point for the `VoiceEvent.TrickleFailed` event: an ICE
    /// trickle POST failed; the session stays up (the viewer retries
    /// the whole session from its own policy layer). Surfaced as the
    /// voice failure line; the session is NOT torn down here.
    /// (The core `events` flow has replay=0, so the session cycle's
    /// collector must subscribe before the emission — see
    /// `docs/VOICE-SIGNALING-MACOS.md`.)
    func noteVoiceTrickleFailed(_ message: String) {
        shell.setVoiceFailure(message)
    }

    /// Feed point for the `VoiceEvent.IceConnectionFailed` event:
    /// the engine reported an ICE connection failure and the
    /// session has been torn down (the core already logged the
    /// voice session out). Refresh the published state so the UI
    /// stops showing a live call.
    func noteVoiceIceConnectionFailed() {
        shell.setVoiceFailure("ICE connection failed")
        refreshVoiceState()
        refreshVoiceParticipants()
    }

    /// Region entry (session-cycle call): leave the old region's
    /// session, reset the gate, fetch the new region's
    /// SimulatorFeatures. Mirrors the trunk wiring
    /// (`ViewerSession.kt:839-841` — `launch {
    /// voice.onRegionEntered(seed) }` per region entry).
    func noteRegionEntered(seedUrl: String) {
        Task {
            try await session.voice.onRegionEntered(seedUrl: seedUrl)
            await MainActor.run { refreshFromSession() }
        }
    }

    /// Logout / disconnect (session-cycle call): tear the voice
    /// session down and reset the gate. Mirrors the trunk wiring
    /// (`ViewerSession.kt:1425` — `voice.onDisconnected()` in
    /// `teardown()`).
    func noteDisconnected() {
        session.voice.onDisconnected()
        shell.resetOnDisconnected()
    }

    /// Hand new voice-processing settings to the live session
    /// (U-62): the core replaces its settings flow value and
    /// applies them to the engine at join and on update
    /// (`ViewerSession.kt:293-295` —
    /// `updateVoiceProcessingSettings`). Called by the Settings
    /// pane's `onChange` (see `VoiceProcessingSettingsView`) via
    /// the session cycle once a session exists; the settings still
    /// persist locally without one.
    /// TODO(first-Xcode-build): pin the core
    /// `VoiceProcessingSettings` constructor labels
    /// (`echoCancellation` / `automaticGainControl` /
    /// `noiseSuppressionLevel`) against the generated header.
    func updateVoiceProcessingSettings(_ settings: MacVoiceProcessingSettings) {
        let core = LinkpointBase.VoiceProcessingSettings(
            echoCancellation: settings.echoCancellation,
            automaticGainControl: settings.automaticGainControl,
            noiseSuppressionLevel: Int32(settings.noiseSuppressionLevel))
        session.updateVoiceProcessingSettings(settings: core)
    }

    /// Map the core's `VoiceSessionState` to the Swift mirror.
    /// Anything unrecognized maps to `.idle`: an unknown shape must
    /// never be reported as a live call.
    /// TODO(first-Xcode-build): pin the enum-entry spellings
    /// against the generated header (see the file header).
    private func mapCoreVoiceSessionState(_ core: LinkpointBase.VoiceSessionState) -> MacVoiceSessionState {
        if core == LinkpointBase.VoiceSessionState.idle { return .idle }
        if core == LinkpointBase.VoiceSessionState.connecting { return .connecting }
        if core == LinkpointBase.VoiceSessionState.connected { return .connected }
        if core == LinkpointBase.VoiceSessionState.closing { return .closing }
        if core == LinkpointBase.VoiceSessionState.closed { return .closed }
        if core == LinkpointBase.VoiceSessionState.failed { return .failed }
        return .idle
    }
}
