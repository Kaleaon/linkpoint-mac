# Mirror cycle 69 — macOS leg: Phase 5 voice signaling + moderation (LANDED)

## Result: LANDED — code pushed to Kaleaon/linkpoint-mac

- Target: Phase 5 voice (U-10 WebRTC signaling + U-62
  moderation/processing), landed on Linkpoint-Android remote main
  `af0f1b4a` (sessions 270/271, complete ~09:02 CST Dec 2, 2026;
  local `b17335c`, tree `187dbdc7`, parent `5c7f4e60`; 9 core
  files + 3 test files + ViewerSession wiring + Caps WANTED;
  VoiceSignalingTest 17/17, VoiceSessionTest 22/22,
  VoiceModerationTest 11/11).
- Lock: Apple session 453 COMPLETE ~10:05 CST (gate
  re-verification, verify-only — no repo tree written, no push) —
  clear. Shared Apple STATE.md NOT edited by this leg beyond this
  leg's own entry (the iOS leg owns its own entry); this file is
  the record.
- Disk: 52 GB free (BELOW the 55 GB floor; source-only work, no
  downloads). OpenSim: HTTP 404 = grid listening.

## Remote heads (re-read fresh this cycle, authenticated GitHub API route)

- mac: remote **`6b2e3c36526900b36eb9379bf89bd2605dd8a1e8`** (code commit;
  parent `4651211b59980957c81c5388919e15f8348423fb`, the cycle-67
  note-shas head — tree verified == local parent tree before the
  push, per the push-race rule; ref updated directly, no 422).
  Local code commit `8a65e786973f583c3ac7bfe05c7007caeca6260d` — the
  sha difference is the PAT Git Database API route recreating
  commits (new timestamps); content is identical (tree
  `1724cb01b2c0cd79cb58e7b657b1827c92600ed6` on both sides,
  verified by independent readback after the push).
- Android: `af0f1b4a29d878d087866937ecc170279cbea5da` (Phase 5
  voice, landed; unchanged since session 270).
- base: `f251ca87` — unchanged (U-67 still IN PROGRESS; no voice
  work in base this leg — the `core/voice/` package is the
  reference, read-only). No base work this leg, no WORK-QUEUE claim.
- iOS leg this cycle: STAGED (session-407 flag still stands —
  reported to Joe ~21:00 CST Dec 1; needs Joe's go-ahead). The
  macOS leg lands normally — there is NO session-407 flag on
  mac-seed.

## What landed (7 new Swift files + 2 docs + adapter + pbxproj)

- `Linkpoint/MacVoiceTypes.swift` — value layer: `MacIceServerConfig`
  (grid STUN defaults, Agni 3 / other 2), `MacProvisionAnswer`,
  `MacVoiceCandidate`, `MacVoiceChannelSpec` (local / multiagent),
  `MacVoiceSessionState`, `MacVoiceParticipantValue`, `MacVoiceEvent`,
  `MacVoiceError`. Does NOT redefine `MacParcelVoiceInfo` /
  `MacVoiceAvailability` (VoiceGate.swift, cycle 6) or the
  `MacVoiceParticipant` row (VoiceModeration.swift, cycle 18).
- `Linkpoint/MacSdpMunger.swift` — Opus 48 kHz stereo munging +
  canonical `SL_OPUS_FMTP` (trunk `SdpMunger.kt`, verified exact).
- `Linkpoint/MacSlData.swift` — SLData frames, level curve, inbound
  parse. One trunk-faithful detail: `GlobalPos.fromLocal` computes
  z in Float, exactly as the trunk does (`SlData.kt:63-70`) — the
  iOS staged piece computes z in Double; the difference is at most
  1 cm at extreme altitudes and the trunk is the authority.
- `Linkpoint/MacVoiceSignaling.swift` — payload shapes + reply
  parsers only (provision / parcelVoiceInfo / trickle / logout /
  moderate / simulatorFeatures). The shell never POSTs voice caps
  itself — no `URLSession`, no `import LinkpointBase`.
- `Linkpoint/MacVoiceChannelSession.swift` —
  `MacVoiceChannelSessionModel`: the 13-step mandatory join order
  (SLData BEFORE createOffer), parcel vetoes, ICE queue discipline,
  100 ms spatial single-slot ticker, inbound fold incl. the
  moderator-mute-before-join race, self-mute mic cut, moderation
  verbs' fail-closed cap rule.
- `Linkpoint/MacVoiceController.swift` — `MacVoiceControllerModel`
  (engine-absent refusal, region-entry reset, gate hand-off, mirror
  rules) + the `LinkpointBaseVoiceAdapter` extension with the live
  join/leave/control surface (join local + multiagent, leave,
  primary swap, mic mute, peer volume, spatial updates, parcel-voice
  + state + participants refresh, trickle/ICE event feed points,
  region-entry / disconnect wiring, `updateVoiceProcessingSettings`).
- `Linkpoint/MacVoiceEngine.swift` — protocol mirror of the trunk
  `VoiceEngine` boundary (`MacVoiceEngine` /
  `MacVoicePeerConnection` / `MacVoiceDataChannel` + listeners).
  NO IMPLEMENTATION — U-32's half; the bridging shape (Kotlin-side
  engine vs Swift conformance to the exported protocol) is U-32's
  decision, recorded in the file's header.
- `Linkpoint/VoiceSessionAdapter.swift` (edit) — five new
  `@Published` voice-surface vars (`voiceState`, `voiceFailure`,
  `voiceIsSpatialChannel`, `voiceProvisionedIceServers`,
  `voiceParticipants`) + setters. Existing gate behaviour untouched.
- `Linkpoint.xcodeproj/project.pbxproj` (edit) — 7 file refs
  (`...D4`–`...DA`) + 7 build files (`...D3`–`...D9`); live max
  before the leg was build file `...D2`, file ref `...D3`.
- `docs/VOICE-SIGNALING-MACOS.md` (new) — parity spec: join order,
  gate + parcel veto, trickle/spatial/inbound, moderation verbs,
  processing settings, SLData + SDP pins, session-wiring splice,
  land order, honest limits.
- `docs/MIRROR-CYCLE-69.md` (this file).

## Already-landed pieces re-verified (no drift)

- Gate (`VoiceGate.swift`, cycle 6) + U-62 moderation predicate +
  processing settings (`VoiceModeration.swift` +
  `VoiceProcessingSettings.swift`, cycle 18) match the new trunk
  files exactly (flags `1 << 29` / `1 << 30`, `GP_SESSION_MODERATOR`
  `1L << 37`, four operands, `isNearbyChatModerator`,
  `MacModerationParcelView.fromFlags`, processing defaults echo on /
  AGC on / NS 4, v1 file format, tolerant parse, 0–4 clamp).
- `TrustRank` is NOT ported in the trunk; the macOS `MacTrustRank`
  (cycle 18, display badge + local defaults) is unaffected.
- `ParcelFlags` decode still absent in the trunk
  (`ParcelView.fromFlags` follow-up, O62.1); the macOS mirror
  already takes raw flags.

## Verification

- Cycle-69 macOS voice vectors
  (`hidden_files/cycle69-macos-voice-vectors.py`): **201 passed /
  0 failed / 4 pending** (plain run; the 4 pending are the
  `--landed` checks, by design pre-push). `--landed` run after the
  record commit: **204 passed / 1 failed / 0 pending** — the single
  failure was R4.9 itself (this placeholder line); filled in this note-shas
  commit. Remote head after the record commit:
  `3f3fb4dc606219f1e77f9a37f432039881b810b2` (parent `6b2e3c36`,
  tree `18d92bd282d83da287e5e679bac59dd1df472605`).
  R1: VoiceSignalingTest 17 + VoiceSessionTest 22 sims +
  VoiceModerationTest 11 transliterated. R2: trunk pins from the
  committed remote snapshot `af0f1b4a` (blob SHAs re-verified).
  R3: landed-Swift checks + proper balance scanner (strings /
  interpolation / comments / #if) over all 128 Swift files.
  R4: pbxproj referential validation (28 references, no duplicate
  ids). R5: OpenSim HTTP 404.
- No Xcode compile — Apple proof pending. First-Xcode-build items
  are recorded in `MacVoiceController.swift` + the
  `VoiceSessionAdapter.swift` banner (module name,
  `VoiceController` / `VoiceChannelSession` / `VoiceSignaling` /
  `SdpMunger` / `SlData` / `VoiceModeration` /
  `VoiceProcessingSettings` export spellings, `VoiceSessionState`
  enum-entry spellings, `SlData.GlobalPos` / `Heading` constructor
  labels, `VoiceProcessingSettings` core constructor labels,
  StateFlow observation shape, sealed-interface subclass names).

## Honest limits (unchanged)

- No WebRTC engine yet (U-32): joins fail cleanly until a platform
  engine is installed on `ViewerSession.voice`.
- No voice UI in this chunk (the Settings-window processing pane
  already exists from cycle 18; no join button, no mic indicator
  beyond the Voice row's status text).
- No live voice leg: no live `ViewerSession` in the shell yet
  (cycle 1); OpenSim advertises no VoiceServerType, so the gate
  stays Unknown and the parcel check decides; no Agni leg.
- `MacViewerSession` has no `connect()` yet (open item O-MSC-2) —
  the ViewerSession voice wiring (`voice.localAgentId` +
  `voice.voiceProcessingSettings` at connect, `onRegionEntered` per
  region entry, `onDisconnected` in teardown) is recorded as a
  session-cycle splice in `docs/VOICE-SIGNALING-MACOS.md`, not faked.
- Failed-map retry has no back-off (trunk limitation, carried over).

## Files

- Code: `Linkpoint/MacVoice{Types,Signaling,ChannelSession,Controller,Engine}.swift`,
  `Linkpoint/Mac{SdpMunger,SlData}.swift`,
  `Linkpoint/VoiceSessionAdapter.swift` (edit),
  `Linkpoint.xcodeproj/project.pbxproj` (edit).
- Docs: `docs/VOICE-SIGNALING-MACOS.md`, `docs/MIRROR-CYCLE-69.md`
  (this file).
- Vectors: `hidden_files/cycle69-macos-voice-vectors.py` (goal
  hidden-files only).
