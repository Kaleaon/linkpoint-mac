# Voice signaling + moderation — macOS leg (mirror cycle 69)

Mirror target: **Phase 5 voice** — U-10 WebRTC signaling +
U-62 moderation/processing — landed on Linkpoint-Android remote
main `af0f1b4a` (sessions 270/271, complete ~09:02 CST Dec 2,
2026; local `b17335c`, tree `187dbdc7`, parent `5c7f4e60`; 9 core
files + 3 test files + ViewerSession wiring + Caps WANTED;
VoiceSignalingTest 17/17, VoiceSessionTest 22/22,
VoiceModerationTest 11/11). Base surface: linkpoint-base remote
main `f251ca87` (`core/voice/` package) — read from the trunk
snapshot fetched via the authenticated GitHub API route (every
blob SHA verified against the remote tree listing); the local
base-seed tree is stale at `9ab9dd4` and was NOT touched.

Design treatment: `NEW-VERSION-DESIGN.md` §6 (U-10/U-62).

## What the trunk landed

| Trunk file | What it is | macOS mirror |
|---|---|---|
| `VoiceTypes.kt` (153 lines) | Value layer: `WEBRTC_VOICE_SERVER_TYPE`, `IceServerConfig`, `ParcelVoiceInfo`, `ProvisionAnswer`, `VoiceCandidate`, `VoiceChannelSpec`, `VoiceSessionState`, `VoiceAvailability`, `VoiceParticipant`, `VoiceEvent`, `VoiceException` | `MacVoiceTypes.swift` (new; `MacParcelVoiceInfo` + `MacVoiceAvailability` already in `VoiceGate.swift`, cycle 6 — not duplicated; `MacVoiceParticipant` row already in `VoiceModeration.swift`, cycle 18 — not duplicated) |
| `SdpMunger.kt` (70 lines) | Opus 48 kHz stereo munging + canonical `SL_OPUS_FMTP` | `MacSdpMunger.swift` (new) |
| `SlData.kt` (234 lines) | SLData frames, level curve, inbound parse | `MacSlData.swift` (new) |
| `VoiceSignaling.kt` (199 lines) | The only voice file that touches the wire: HTTPS LLSD POSTs to `provision` / `parcelVoiceInfo` / `trickle` / `logout` / `moderate` / `simulatorFeatures` | `MacVoiceSignaling.swift` (new — payload shapes + reply parsers only; the shell never POSTs voice caps itself) |
| `VoiceSession.kt` (535 lines) | One channel session: mandatory join order, 100 ms spatial ticker, 150 ms trickle flush, inbound fold, moderation verbs | `MacVoiceChannelSession.swift` (new — `MacVoiceChannelSessionModel`, pure decisions) |
| `VoiceController.kt` (247 lines) | App-facing surface on `ViewerSession.voice`: gate state, join local/multiagent, leave, mic/peer controls, moderation verbs | `MacVoiceController.swift` (new — `MacVoiceControllerModel` + `LinkpointBaseVoiceAdapter` extension with the live join/leave/control surface) |
| `VoiceEngine.kt` (104 lines) | Platform boundary: `VoiceEngine` / `VoicePeerConnection` / `VoiceDataChannel` + listeners; no WebRTC native code in the core | `MacVoiceEngine.swift` (new — protocol mirror of the boundary; NO implementation — U-32's half) |
| `VoiceModeration.kt` (187 lines) | U-62 signaling half: operands, parcel flags/powers, `isNearbyChatModerator` | Already landed cycle 18 (`VoiceModeration.swift` — re-verified, no drift) |
| `VoiceProcessingSettings.kt` (95 lines) | U-62 model: echo/AGC/NS 0–4, `linkpoint-voice-processing-settings v1` file format | Already landed (`VoiceProcessingSettings.swift` — model + per-account store + Settings-window pane; re-verified, no drift) |
| `Caps.kt` WANTED gains `VoiceSignalingRequest` + `SpatialVoiceModerationRequest` | Core-owned; the shell reads caps through the core, never fetches them itself | No shell change (recorded for the session cycle: the core fetches `SimulatorFeatures` from the seed URL directly, and group-call `ChatSessionRequest` is app work above this layer) |
| `ViewerSession.kt` wiring: `voice` field, `voice.localAgentId` + `voice.voiceProcessingSettings` at `connect()`, `voice.onRegionEntered(seed)` per region entry, `voice.onDisconnected()` in `teardown()`, `updateVoiceProcessingSettings()` | Core-owned | Session-cycle splice, documented below — `MacViewerSession` has no `connect()` yet (open item O-MSC-2), so the splice is recorded, not faked |

## Already-landed voice pieces this leg re-verified (no drift)

- The gate (`VoiceGate.swift`, cycle 6): `macVoiceAvailability(fromFeatures:)`
  (nil → Unknown, any fetched map → WebRTC) and
  `macParcelVoiceJoinDecision` (Unavailable refuses first; non-empty
  non-"webrtc" parcel server type refuses, exact comparison; empty
  channel refuses "Voice is disabled on this parcel") match trunk
  `VoiceTypes.kt:114-120` + `VoiceSession.kt:144-180` exactly.
- The U-62 moderation predicate + processing settings
  (`VoiceModeration.swift` + `VoiceProcessingSettings.swift`, cycle 18)
  match the new trunk files exactly: parcel flags `1 << 29` /
  `1 << 30`, `GP_SESSION_MODERATOR` `1L << 37`, the four operands
  (`mute` / `unmute` / `mute_all` / `unmute_all`), `isNearbyChatModerator`
  (WebRTC region + spatial channel + voice connected + parcel allows
  voice; restricted parcels go to the parcel owner, else the estate),
  `MacModerationParcelView.fromFlags` (the trunk's
  `ParcelView.fromFlags` — the trunk's `ParcelInfo` carries no parcel
  flags, so the session builds the view from raw flags; U-62
  follow-up), processing defaults echo on / AGC on / NS 4 with the
  `linkpoint-voice-processing-settings v1` format, tolerant parse,
  0–4 clamp.
- `TrustRank` is NOT ported in the trunk (only base
  `ViewerSession.trustRankFor` references it — no voice-file use);
  the macOS `MacTrustRank` (cycle 18, display badge + local
  defaults) is unaffected.
- The existing `VoiceSessionAdapter` gate state, `resetOnRegionEntered`
  / `resetOnDisconnected`, and `LinkpointBaseVoiceAdapter.refreshFromSession`
  are untouched except for the five new `@Published` voice-surface vars
  (`voiceState`, `voiceFailure`, `voiceIsSpatialChannel`,
  `voiceProvisionedIceServers`, `voiceParticipants`) and their setters.

## The mandatory join order (the leg's central pin)

`MacVoiceChannelSessionModel.joinOrder` — the core performs it, the
shell pins it (`VoiceSession.kt:144-232`):

1. `parcelVoiceInfo` (local only; vetoes: non-WebRTC type, empty channel)
2. `engine.createPeerConnection(defaultStunServers(gridKey))`
3. `engine.applyVoiceProcessing(settings)` (best-effort)
4. `peerConnection.createDataChannel("SLData")` BEFORE `createOffer`
5. `peerConnection.addMicrophoneTrack()`
6. `peerConnection.setMicrophoneEnabled(microphoneEnabled)`
7. `peerConnection.createOffer()`
8. `SdpMunger.mungeSecondLifeOpusSdp(offer)`
9. `peerConnection.setLocalDescription(munged)`
10. `signaling.provision(provisionUrl, channelFields, munged)`
11. record `answer.iceServers` (reconnects only)
12. `peerConnection.setRemoteDescription(answer.answerSdp)`
13. state = CONNECTED; `maybeSendJoin()`; `startTrickleFlush()`;
    `startSpatialTicker()`

The join's pre-flight: an `Unavailable` availability refuses before
anything is touched (`VoiceSession.kt:144-152`); Unknown proceeds and
lets the parcel check (and ultimately the provision POST) decide, for
grids that never answer SimulatorFeatures. Without an engine the join
throws "No voice engine installed" before any leave, cap read, or
engine work (`VoiceController.kt:157`).

## Gate + parcel veto (the two refusals)

- Gate (viewer 26.5.1, Vivox fully removed): any fetched features map
  selects WebRTC — `"webrtc"`, empty, absent and legacy `"vivox"`
  alike; only a region that never answers stays Unknown (join
  proceeds, the parcel check decides).
- Parcel check vetoes: non-WebRTC `voice_server_type` or an empty
  `channel_uri` refuses the join before any engine work.
- Pailistia case (parcel offers a channel, region advertises no type
  → voice opens) is a test vector: gate WebRTC + channel non-empty +
  server type `""` → allow.

## Trickle + spatial + inbound (the three loops)

- ICE trickle: candidates gathered before the answer lands are
  queued, never sent early; the flush loop drains them in batches
  every 150 ms (`TRICKLE_FLUSH_INTERVAL_MS`); after the last batch
  the completion sentinel is sent ALONE, never with candidates
  (`VoiceSession.kt:396-443`). A trickle POST failure emits
  `VoiceEvent.TrickleFailed` and the session stays up.
- Spatial ticker: 100 ms (`SlData.POSITION_UPDATE_INTERVAL_MS`),
  single-slot latest-wins, skipped when unchanged; positions are
  global centimetres, headings unit quaternions scaled by 100.
- Inbound fold: `"m"` / `"ug"` maps plus per-peer join/leave/level
  frames; a moderator-mute that arrives before its join frame is held
  in `pendingModeratorMute` and applied on join (the viewer's 1.5 s
  retry); a self-mute on the spatial channel cuts the mic and emits
  `SelfModeratorMuted` on change only — unmute never re-enables the
  mic (the user presses push-to-talk again).
- Leave: idempotent; sends the SLData leave frame + the logout POST
  (404 benign), then frees the peer (`VoiceSession.kt:241-267`).

## Moderation verbs (U-62)

The four verbs only POST (`VoiceSession.kt:313-345`): each returns
false when the region never granted `SpatialVoiceModerationRequest`
or the POST itself failed — the viewer likewise only logs the
outcome; the result arrives over SLData as `"m"` frames. The caller
must have checked eligibility (`macIsNearbyChatModerator`) first. The
shell verbs run through the `moderateHandler` seam on
`MacVoiceModerationAdapter` (cycle 18, unchanged); the adapter
extension in this leg adds the live join/leave/control surface only.

## Voice-processing settings (U-62)

Already landed (`VoiceProcessingSettings.swift`): the model
(echo/AGC/NS 0–4, viewer defaults echo on / AGC on / NS 4), the
`linkpoint-voice-processing-settings v1` file format, the
per-account store under `~/Library/Application Support/Linkpoint/
Voice/<account>/`, and the Settings-window pane (menu-bar Settings
window, keyboard-first: Tab moves, Return commits, Escape closes).
This leg adds the live hand-off: `LinkpointBaseVoiceAdapter.
updateVoiceProcessingSettings(_:)` calls the core's
`ViewerSession.updateVoiceProcessingSettings`, which replaces the
settings flow value and applies them to the engine at join and on
update (`ViewerSession.kt:293-295`).

## SLData wire shapes (pinned)

`MacSlData`: join `{"j":{"p":true/false}}`, leave `{"l":true}`,
ping `{"ping":true}`, spatial `{"sp":{…},"sh":{…},"lp":{…},"lh":{…}}`
(global cm / scaled quats), mute `{"m":{"<uuid>":bool}}`, gain
`{"ug":{"<uuid>":int}}` (x200 join scale, x220 slider scale). Level
curve: `0.18 + power * 0.005`, clamped [0,1], zero when no VAD and
power ≤ 0; speaking at level ≥ 0.3 or VAD. Inbound parse is lenient
(unknown keys / malformed entries skipped, never thrown).

## SDP munging (pinned)

`MacSdpMunger`: the Opus rtpmap line becomes `opus/48000/2` and the
fmtp line becomes the canonical `SL_OPUS_FMTP`
(`minptime=10;useinbandfec=1;stereo=1;sprop-stereo=1;
maxplaybackrate=48000;sprop-maxplaybackrate=48000;
sprop-maxcapturerate=48000`); a missing fmtp line is appended at
the end of the audio section. The `m=application` SCTP line for
SLData passes through untouched.

## Session wiring (the splice the session cycle owns)

The trunk wiring (`ViewerSession.kt:505-509, 839-841, 1425`) — the
core performs it; the shell's job is to call it at the right time.
`MacViewerSession` has no `connect()` yet (open item O-MSC-2), so
this leg records the splice points instead of faking them:

1. At `connect()`: `voice.localAgentId = agentId` (the session's own
   id — the session needs it to recognise a moderator-mute aimed at
   us) and `voice.voiceProcessingSettings = { _voiceProcessingSettings.value }`
   (the settings flow supplier; the core reads it at join).
2. Per region entry: `voice.onRegionEntered(seed)` — leaves the old
   session, resets the gate to Unknown until the new region answers.
   Shell side: `LinkpointBaseVoiceAdapter.noteRegionEntered(seedUrl:)`
   (this leg) calls it, then `refreshFromSession()`.
3. In `teardown()`: `voice.onDisconnected()` — leaves the session,
   resets the gate. Shell side: `LinkpointBaseVoiceAdapter.
   noteDisconnected()` (this leg).
4. Settings change: `LinkpointBaseVoiceAdapter.
   updateVoiceProcessingSettings(_:)` (this leg) → core
   `updateVoiceProcessingSettings` → `voice.applyVoiceProcessing`.
5. Voice events: the core `events` flow has replay=0 — the session
   cycle's collector must subscribe BEFORE the emission; the feed
   points are `noteVoiceTrickleFailed(_:)` and
   `noteVoiceIceConnectionFailed()` (this leg), and the existing
   `noteSelfModeratorMuted` on `MacVoiceModerationAdapter`.
6. Participants: the session cycle mirrors the adapter extension's
   `voiceParticipants` rows into
   `MacVoiceModerationAdapter.updateParticipants` for the moderation
   window.

FIRST XCODE BUILD items (in `MacVoiceController.swift` + the
`VoiceSessionAdapter.swift` banner — module name,
`VoiceController` / `VoiceChannelSession` / `VoiceSignaling` /
`SdpMunger` / `SlData` / `VoiceModeration` /
`VoiceProcessingSettings` export spellings, `VoiceSessionState`
enum-entry spellings, `SlData.GlobalPos` / `Heading` constructor
labels, `VoiceProcessingSettings` core constructor labels,
StateFlow observation shape, sealed-interface subclass names):
all recorded in the code, none worked around.

## Land order (dependencies, recorded not hidden)

1. U-32 engine half (Apple WebRTC / VoiceProcessingIO) — joins
   refuse cleanly until an engine is installed; the protocol shape
   is `MacVoiceEngine.swift`, but the bridging shape (Kotlin-side
   engine vs Swift conformance to the exported protocol) is U-32's
   decision, recorded in that file's header.
2. This signaling leg (LANDED this cycle).
3. Voice UI (no join button, no mic indicator beyond the Voice
   row's status text — a later chunk).
4. Live voice leg: no live `ViewerSession` in the shell yet
   (cycle 1); OpenSim advertises no VoiceServerType, so the gate
   stays Unknown and the parcel check decides; no Agni leg.

## Honest limits

- No WebRTC engine yet (U-32): joins fail cleanly until a platform
  engine is installed on `ViewerSession.voice`.
- No voice UI in this chunk (the Settings-window processing pane
  already exists from cycle 18).
- No live voice leg: no join against local OpenSim and no Agni leg.
- `ParcelFlags` decode still absent in the trunk
  (`ParcelView.fromFlags` follow-up, O62.1); the macOS mirror
  already takes raw flags (`MacModerationParcelView.fromFlags`).
- No Xcode compile here — Apple proof pending (first Xcode build
  items listed above).
- Failed-map retry has no back-off (trunk limitation, carried over).
