# Mirror cycle 419 (macOS) — WebRTC voice parity (PR62)

Target: Android PR62 `facb66d0baece797122de45c96032a6c70a7b6b4`
"TURN config, 10 Hz spatial poses, auto-rejoin, and reactive
mute" (13 files +696/-93, read via PAT route). Remote macOS head
at cycle start: `791f608d67623938fb16f8a9a7ab93b9706e4a66`, tree
`7da1cf9593341f04407dc6e3ec73c91df15860b9` = local HEAD tree —
sync gate passed. Disk 68 GB free.

## Android contract (PR62, exact)

1. TURN: provisioned `ice_servers` cached in controller
   (non-empty only), applied to live peer via
   `updateIceServers` (setConfiguration) BEFORE remote answer,
   reused as initial servers at next peer creation (else grid
   STUN: agni 3 hosts, other 2). Continual gathering
   GATHER_CONTINUALLY (was GATHER_ONCE); unified-plan/max-bundle/
   rtcp-mux-require unchanged. Single ICE retry only when join
   started without cached servers, cache now non-empty, session
   still current, not already retried.
2. Spatial 10 Hz: 100 ms ticker, unchanged frames skipped;
   `GlobalPos.fromRegionHandle` (handle hi/lo 32 = origin m),
   `Heading.fromYaw` (Z-up), `Heading.fromForward` (degenerate
   -> identity 0,0,0,100); speaker = avatar + body yaw, listener
   = camera eye/forward iff ears-at-camera, else speaker.
3. Auto-rejoin: spatial intent set by Local join, cleared by
   explicit leave/disconnect (disconnect also clears TURN cache);
   multiagent preserved across region entry; spatial leaves but
   keeps intent; region generation guards stale answers; parcel
   refresh: Unknown -> pending, WebRTC -> apply, Unavailable ->
   leave-keep-intent; disabled parcel (empty channelUri or
   non-empty type != "webrtc") leaves-keep-intent; same channel
   already CONNECTED = no-op; parcelLocalId 0 -> nil.
4. Reactive mute: core `microphoneMuted` StateFlow; UI reads it,
   no local copy; self moderator-mute sets it true, unmute never
   clears; engine remembers mic-enabled across track swaps;
   applyVoiceProcessing re-applies to active peers (track swap),
   never unmutes (old code called setMicrophoneMute(false)).

## What landed (macOS)

- `MacSlData.swift`: fromRegionHandle, Heading.identity/fromYaw/
  fromForward verbatim.
- `MacVoiceController.swift`: controller model gains TURN cache,
  active spec/channel, spatial intent, pending parcel, region
  generation, single-retry guard, reactive-mute writes, parcel
  decision enums; adapter extension live-wires shell mute +
  core StateFlow read in refreshVoiceState, toggle from reactive
  value, `spatialPose` builder (ears-at-camera rule);
  `MacVoiceParity419TestVectors` (27 checks mirroring PR62 tests
  incl. goldens 25_612_850/51_206_425/2_200, yaw north 71/71).
- `MacVoiceChannelSession.swift`: initialIceServers(cached:),
  join order updated, applyProvisionAnswer returns servers to
  cache+apply before remote SDP.
- `MacVoiceEngine.swift`: `updateIceServers` protocol + default
  no-op, contract points 1/4 updated, APM track-swap note.
- `MacWebRtcVoiceEngine.swift`: requiredContinualGathering
  gatherOnce -> gatherContinually (+ TODO-A6).
- `VoiceSessionAdapter.swift`: @Published reactive
  microphoneMuted single source; provisioned-ICE doc corrected
  (core caches, shell copy stays empty — not exposed).
- `LinkpointApp.swift`: Voice menu "Microphone muted" Toggle
  bound to the one adapter value (menu-bar/mouse-keyboard
  surface, not an iOS copy). No new Swift file, no pbxproj change.

Wiring vs contract: mute + menu + spatial-pose builder are
live shell wiring; controller/session/engine pieces are the
pure policy mirror (live session/engine are core/U-32-owned,
no WebRTC engine installed in shell yet — joins still refuse
cleanly). Base untouched (U-67).

## Verification

- swift_balance (vectors.py import form) `([], 0)` on all 7
  edited Swift files; Python goldens pass.
- No Swift/Xcode toolchain — Apple proof pending,
  UNVERIFIED-ON-APPLE; vectors pinned, not executed.

## Catch-up

- Live world-view spatial feed (avatar/camera pose source +
  core SlData construction TODO), engine implementation of
  updateIceServers/track-swap at U-32, ParcelProperties ->
  refreshParcelVoice trigger in session cycle, core
  microphoneMuted StateFlow spelling at first Xcode build.

Landed on remote mac main as
`36f3cf345c2b72636878856bf9abcc6726ced2de` (parent
`791f608d`, tree `e9670687dbaa2dddbe1fe02b33e386d59dccfd47`
= local tree; read back via gh_commit.py, 8 files). This
record-fill commit follows it.
