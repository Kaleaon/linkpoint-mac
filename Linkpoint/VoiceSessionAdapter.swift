import Foundation
import Observation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides LinkpointBaseLoginService.swift
// and the Animesh/Macro adapters) that touches the generated
// framework for voice. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols named in
// docs/VOICE-GATE-MACOS.md — it has NOT been compiled against a
// built framework (no Xcode on this VM; base Apple targets
// UNVERIFIED), and no live `ViewerSession` exists in the shell yet
// (cycle 1), so no live session exists to construct the base
// adapter with. The shell-side `VoiceSessionAdapter` below is
// framework-free and usable today; the `LinkpointBaseVoiceAdapter`
// at the bottom attaches once a session exists.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm) and correct, in this
// file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `session.voice` — public `val voice: VoiceController`
//     (ViewerSession.kt:218-219);
//   * `VoiceController.availability` — `StateFlow<VoiceAvailability>`
//     (VoiceController.kt:42-44); this adapter reads `.value` on
//     demand. Live StateFlow observation from Swift (a Combine-style
//     subscription that pushes every region-entry change) is UNPINNED
//     — the session cycle must confirm the subscription shape or
//     keep calling `refreshFromSession()` on region entry / after
//     login. Until then the adapter never claims a value it did not
//     read: an unrecognised core value maps to `.unknown`, never to
//     `.webRTC`.
//   * `VoiceAvailability` — a Kotlin SEALED INTERFACE, not an enum:
//     its cases export as separate classes, and the generated
//     subclass names are the one thing this file cannot guess. The
//     `as?` casts below use the standard Kotlin/Native naming
//     (`VoiceAvailabilityUnknown` / `VoiceAvailabilityWebRtc` /
//     `VoiceAvailabilityUnavailable`); if the header names them
//     differently, correct the casts here — and only here.
//     `Unavailable.reason` is a Kotlin String.
//   * `VoiceController.parcelVoice` — `StateFlow<ParcelVoiceInfo?>`
//     (VoiceController.kt:57-59); `ParcelVoiceInfo.parcelLocalId`
//     (Kotlin Int → Int32), `.regionName` / `.channelUri` /
//     `.channelCredentials` / `.voiceServerType` (Strings).
//   * `VoiceController.refreshParcelVoice()` is a Kotlin `suspend
//     fun` — the shell does NOT call it from here (the join path
//     calls it); if the session cycle wires it, use the login
//     service's `withCheckedThrowingContinuation` pattern and
//     confirm the completion-handler shape.
// Do NOT work around a mismatch by re-implementing the gate in
// Swift against a second source of truth: the core owns the gate
// (`VoiceAvailability.fromFeatures`); this file only MIRRORS it
// for the UI (`VoiceGate.swift`) and READS the core's value for
// display (`LinkpointBaseVoiceAdapter`).

import LinkpointBase

// MARK: - Shell-side voice state (framework-free)

///
/// The voice half of the base session, behind an @Observable store
/// the session window and the menu bar drive once a session is
/// connected. It owns only the region's voice-gate state and the
/// current parcel's join decision — the media engine is NOT here
/// (no WebRTC engine exists in this shell yet; the gate only
/// permits the stack to initialise).
///
/// Threading: the caller owns the thread (the session cycle
/// decides whether the session window updates this on the main
/// actor or a background queue). This adapter adds no thread of
/// its own. State changes come from the core: region entry resets
/// to Unknown until SimulatorFeatures answer (mirroring
/// `VoiceController.onRegionEntered`, VoiceController.kt:82-104),
/// disconnect resets to Unknown (VoiceController.kt:106-111).
///
/// macOS parameters: one adapter per SESSION, not per window —
//  every world-view window of that session shows the same voice
//  state, and the menu bar's Voice menu reads this same object
//  (LinkpointApp owns it at app level, like the macro console
//  model). Status is text in the session window's Voice row and
//  in the Voice menu; there is no phone-style sheet, no badge,
//  no sound — a desktop status line, nothing more.
@Observable
final class VoiceSessionAdapter {
    /// The region's voice-gate state. Starts Unknown — the shell
    /// must never show WebRTC before the region has answered.
    private(set) var availability: MacVoiceAvailability = .unknown

    /// The current parcel's voice info, once asked (by a join or
    /// a refresh). Nil until then; a nil parcel is NOT a refusal
    /// — the join decision needs the parcel's own report.
    private(set) var parcelVoice: MacParcelVoiceInfo?

    /// The active voice session's state (IDLE when there is none).
    /// Written by `LinkpointBaseVoiceAdapter`
    /// (`MacVoiceController.swift`, cycle 69) from the core's
    /// `VoiceController.state` flow — the session window's Voice
    /// row and the menu bar's Voice menu read this, not a
    /// phone-style sheet.
    private(set) var voiceState: MacVoiceSessionState = .idle

    /// Why the last session failed, when it did. Written by the
    /// adapter extension from the core's `VoiceController.failure`
    /// flow and from the `VoiceEvent` feed points (trickle / ICE
    /// failure). Nil means no failure is currently reported.
    private(set) var voiceFailure: String? = nil

    /// Whether the active channel is the spatial (proximal) one —
    /// set at join (U-62: moderation is spatial-only). Written by
    /// the adapter extension from the core's
    /// `VoiceController.isSpatialChannel` flow.
    private(set) var voiceIsSpatialChannel: Bool = false

    /// ICE servers from the provision answer. PR62: the core now
    /// caches them in the controller, applies them to the live
    /// peer via updateIceServers before the remote answer, and
    /// creates later peers with them — but does not expose the
    /// cache to the shell, so this stays empty (never faked).
    private(set) var voiceProvisionedIceServers: [MacIceServerConfig] = []

    /// Participants of the active channel, as moderation rows.
    /// Written by the adapter extension from the core's
    /// `VoiceController.participants` flow; the session cycle
    /// mirrors these rows into
    /// `MacVoiceModerationAdapter.updateParticipants` for the
    /// moderation window. Empty until a session is connected.
    private(set) var voiceParticipants: [MacVoiceParticipant] = []

    /// Reactive microphone mute (PR62): the ONE mute value every
    /// macOS surface reads (Voice menu toggle, session window) —
    /// user toggles and inbound self moderator-mutes write it via
    /// the adapter extension; no view keeps a local copy.
    private(set) var microphoneMuted: Bool = false

    func setMicrophoneMuted(_ muted: Bool) {
        if microphoneMuted != muted { microphoneMuted = muted }
    }

    /// Self moderator-mute sets reactive mute; unmute never clears.
    func noteSelfModeratorMuted(_ muted: Bool) {
        if muted && !microphoneMuted { microphoneMuted = true }
    }

    /// The one-line status the session window and menu bar show.
    var statusText: String { availability.statusText }

    /// The honest explanation behind `statusText`.
    var statusDetail: String { availability.statusDetail }

    /// The join decision for the current parcel, when the parcel
    /// has been asked. Nil while `parcelVoice` is nil — the shell
    /// must not present a join button as allowed or refused until
    /// the parcel has answered.
    var parcelJoinDecision: MacParcelVoiceJoinDecision? {
        guard let parcel = parcelVoice else { return nil }
        return macParcelVoiceJoinDecision(parcel: parcel, availability: availability)
    }

    /// Set the active voice session's state (adapter extension
    /// only — the shell never sets this from anywhere else).
    func setVoiceState(_ state: MacVoiceSessionState) {
        if voiceState != state { voiceState = state }
    }

    /// Set the current voice failure line (adapter extension
    /// only). Nil clears it.
    func setVoiceFailure(_ failure: String?) {
        if voiceFailure != failure { voiceFailure = failure }
    }

    /// Set whether the active channel is the spatial one
    /// (adapter extension only).
    func setVoiceIsSpatialChannel(_ spatial: Bool) {
        if voiceIsSpatialChannel != spatial { voiceIsSpatialChannel = spatial }
    }

    /// Set the provisioned ICE servers (adapter extension only).
    func setVoiceProvisionedIceServers(_ servers: [MacIceServerConfig]) {
        if voiceProvisionedIceServers != servers { voiceProvisionedIceServers = servers }
    }

    /// Replace the participant rows (adapter extension only).
    func updateVoiceParticipants(_ rows: [MacVoiceParticipant]) {
        if voiceParticipants != rows { voiceParticipants = rows }
    }

    /// Apply a fetched SimulatorFeatures map — the gate itself
    /// (VoiceGate.swift). Called by the session cycle when the
    /// region answers, and by `LinkpointBaseVoiceAdapter` below
    /// once a live session exists. A nil map leaves the state
    /// Unknown (the region never answered); it never clears a
    /// WebRTC the core already reported — the core only calls
    /// this with a fetched map.
    func updateAvailability(fromFeatures features: [String: Any?]?) {
        let next = macVoiceAvailability(fromFeatures: features)
        if availability != next { availability = next }
    }

    /// Set the availability from the core's own value (called by
    /// `LinkpointBaseVoiceAdapter` only — the shell never sets this
    /// from anywhere else).
    func setAvailability(_ value: MacVoiceAvailability) {
        if availability != value { availability = value }
    }

    /// Force voice off (the ONLY path to `.unavailable` — the
    /// features gate never produces it). Callers: a user setting
    /// that disables voice, or a session-level refusal. The
    /// reason is shown verbatim in the session window.
    func noteVoiceForcedOff(reason: String) {
        let next = MacVoiceAvailability.unavailable(reason: reason)
        if availability != next { availability = next }
    }

    /// Region entry: forget the parcel, reset the gate to Unknown
    /// until the new region answers. PR62: the core preserves
    /// multiagent calls and spatial rejoin intent across the
    /// crossing — the shell must not clear mute or intent here.
    func resetOnRegionEntered() {
        if availability != .unknown { availability = .unknown }
        if parcelVoice != nil { parcelVoice = nil }
    }

    /// Logout / disconnect: forget the parcel and the gate.
    /// Mirrors `VoiceController.onDisconnected`
    /// (VoiceController.kt:106-111).
    func resetOnDisconnected() {
        if availability != .unknown { availability = .unknown }
        if parcelVoice != nil { parcelVoice = nil }
    }

    /// Record the parcel's voice info as the core reported it
    /// (from `LinkpointBaseVoiceAdapter` or the join path).
    func updateParcelVoice(_ info: MacParcelVoiceInfo?) {
        if parcelVoice != info { parcelVoice = info }
    }
}

// MARK: - Live-session reader (needs the built framework)

/// Reads the core's voice state out of a live `ViewerSession`
/// into the shell-side adapter. Constructed with the live session
/// — never before one exists. It never fetches features itself
/// (the core fetches them on region entry via
/// `VoiceController.onRegionEntered`); it only reads the value
/// the core already computed, so it can never disagree with the
/// gate — and an unrecognised core value maps to `.unknown`,
/// never to a WebRTC the core did not report.
final class LinkpointBaseVoiceAdapter {
    private let session: LinkpointBase.ViewerSession
    private let shell: VoiceSessionAdapter

    init(session: LinkpointBase.ViewerSession, shell: VoiceSessionAdapter) {
        self.session = session
        self.shell = shell
    }

    /// Read `session.voice.availability.value` into the shell
    /// adapter. Call on region entry and after login; the live
    /// StateFlow subscription shape is a FIRST XCODE BUILD item
    /// (see the banner) — until it is pinned, this on-demand
    /// read is the honest shape. An unrecognised core value maps
    /// to `.unknown` (see `MacVoiceAvailability.init(_:)`), never
    /// to a WebRTC the core did not report.
    func refreshFromSession() {
        shell.setAvailability(MacVoiceAvailability(session.voice.availability.value))
        shell.updateParcelVoice(currentParcelVoice())
    }

    /// The core's current parcel voice info as plain-Swift values,
    /// or nil when the parcel has not been asked yet.
    /// FIRST XCODE BUILD: confirm the `ParcelVoiceInfo` field
    /// spellings and the Int32 mapping (see the banner).
    func currentParcelVoice() -> MacParcelVoiceInfo? {
        guard let core = session.voice.parcelVoice.value else { return nil }
        return MacParcelVoiceInfo(
            parcelLocalId: Int(core.parcelLocalId),
            regionName: core.regionName,
            channelUri: core.channelUri,
            channelCredentials: core.channelCredentials,
            voiceServerType: core.voiceServerType)
    }
}

// MARK: - Private mapping

private extension MacVoiceAvailability {
    /// Maps the core's `VoiceAvailability` onto the shell enum.
    /// FIRST XCODE BUILD: correct the subclass names to the
    /// generated header (see the banner). Unknown is the fallback
    /// for any value this mapping does not recognise — the shell
    /// must never invent a WebRTC.
    init(_ core: LinkpointBase.VoiceAvailability) {
        if core is LinkpointBase.VoiceAvailabilityUnknown {
            self = .unknown
        } else if core is LinkpointBase.VoiceAvailabilityWebRtc {
            self = .webRTC
        } else if let unavailable = core as? LinkpointBase.VoiceAvailabilityUnavailable {
            self = .unavailable(reason: unavailable.reason)
        } else {
            self = .unknown
        }
    }
}
