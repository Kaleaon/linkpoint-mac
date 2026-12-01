# Voice gate — macOS (mirror cycle 6, Nov 30, 2026)

Mirror target: **the voice gate** (base commit `5569886f`,
"Voice gate: default to WebRTC like official viewer 26.5.1",
17:04 CST). The gate is a policy rule, not a call: it decides
whether the WebRTC stack MAY initialise in a region. No voice
engine exists in this shell yet, and no live voice session is
claimed anywhere in this chunk.

## The rule

`VoiceAvailability.fromFeatures(features)`:

| Features map | Result |
|---|---|
| `["VoiceServerType": "webrtc"]` | WebRtc |
| `["VoiceServerType": "vivox"]` | WebRtc (legacy value — no second stack exists to select) |
| `["VoiceServerType": ""]` | WebRtc (empty type) |
| `[:]` (empty map) | WebRtc |
| `null` | Unknown |

`Unavailable` remains only for callers that force voice off /
parcel-level refusals; the features gate no longer produces it.
The official viewer at 26.5.1 removed Vivox entirely — WebRTC is
the only voice module, so there is nothing else for any value to
select (the P2P voice-server mismatch likewise defaults to
WebRTC).

## Base surface (read from remote commit 5569886f — NOT from the local base-seed clone, which was stale at cycle start)

| Base symbol | Location | What the macOS shell mirrors |
|---|---|---|
| `WEBRTC_VOICE_SERVER_TYPE = "webrtc"` | `VoiceTypes.kt:17` | `macVoiceServerType` (VoiceGate.swift) |
| `VoiceAvailability` sealed interface: `Unknown` / `WebRtc` / `Unavailable(reason)` | `VoiceTypes.kt:89-99` | `MacVoiceAvailability` (unknown / webRTC / unavailable(reason)) |
| `VoiceAvailability.fromFeatures` | `VoiceTypes.kt:110-113` | `macVoiceAvailability(fromFeatures:)` — nil → unknown, any non-nil map → webRTC |
| `ParcelVoiceInfo` (parcelLocalId, regionName, channelUri, channelCredentials, voiceServerType) | `VoiceTypes.kt:40-50` | `MacParcelVoiceInfo` |
| `VoiceChannelSession.join` strictness | `VoiceSession.kt:113-144` | `macParcelVoiceJoinDecision` — availability Unavailable refuses first; non-empty non-"webrtc" parcel server type refuses (EXACT comparison, no case folding); empty channel refuses ("Voice is disabled on this parcel") |
| `VoiceController.availability` StateFlow, reset to Unknown on region entry / disconnect | `VoiceController.kt:42-44, 82-104, 106-111` | `VoiceSessionAdapter` state + `resetOnRegionEntered()` / `resetOnDisconnected()` |
| `VoiceController.onRegionEntered` applies the gate from fetched features | `VoiceController.kt:82-104` | `VoiceSessionAdapter.updateAvailability(fromFeatures:)` — the feed point the session cycle calls |
| `ViewerSession.voice` | `ViewerSession.kt:218-219` | `LinkpointBaseVoiceAdapter(session:shell:)` — reads `session.voice.availability.value` on demand |
| `VoiceController.parcelVoice` StateFlow | `VoiceController.kt:57-59` | `LinkpointBaseVoiceAdapter.currentParcelVoice()` |
| Test `theGateDefaultsToWebRtcLikeTheViewer` | `VoiceSignalingTest.kt:136-146` | Vectors V1–V5 below |

Cross-check: the local base-seed clone has since moved to
`e6d25d0` ("U-60 text-only client mode core side") and its
`VoiceTypes.kt:110-113` now carries the same new gate, and its
`VoiceSession.kt:113-144` join code matches the remote pins
above. The local tree was NOT touched this cycle (U-60 in flight
there, flag-blocked) — it was read only, and the remote commit is
the authority for every pin in this doc.

## What landed in linkpoint-mac

- `Linkpoint/VoiceGate.swift` — framework-free Swift mirror of
  the gate + the per-parcel join decision (`MacParcelVoiceInfo`,
  `MacParcelVoiceJoinDecision`). No `import LinkpointBase`.
- `Linkpoint/VoiceSessionAdapter.swift` — `VoiceSessionAdapter`
  (ObservableObject: per-session gate state, parcel info, join
  decision, status text/detail for the UI) +
  `LinkpointBaseVoiceAdapter` (reads the live session's
  `voice.availability` / `voice.parcelVoice` values into it).
- `Linkpoint/SessionView.swift` — Voice row in the session grid
  + status detail line + parcel join-decision line; Log Out
  resets the adapter (Unknown until the next region answers).
- `Linkpoint/LinkpointApp.swift` — the adapter lives at app level
  (`@StateObject`, like the macro console model) so every session
  window and the menu bar read the same state; new Voice menu
  showing the same status text + detail.
- `Linkpoint.xcodeproj/project.pbxproj` — both new files in
  Sources + group.
- `docs/MIRROR-CYCLE-6.md` — cycle record. README status updated.

## macOS parameters (translation, never an iOS copy)

- One adapter per SESSION, not per window — every world-view
  window of a session shows the same voice state; the menu bar's
  Voice menu reads the same object.
- Status is text: a Voice row in the session window + a Voice
  menu. No phone-style sheet, no badge, no sound.
- Mouse + keyboard throughout; the Voice menu has no shortcut
  (nothing to invoke yet — there is no call to start).
- The adapter never invents a state: it starts Unknown, stays
  Unknown until the region answers, and an unrecognised core
  value maps to Unknown — never to a WebRTC the core did not
  report.

## Test vectors

Gate vectors (base `theGateDefaultsToWebRtcLikeTheViewer`):

- V1 `["VoiceServerType": "webrtc"]` → webRTC
- V2 `["VoiceServerType": "vivox"]` → webRTC
- V3 `["VoiceServerType": ""]` → webRTC
- V4 `[:]` → webRTC
- V5 `nil` → unknown

Parcel-join vectors (base `VoiceSession.join`, :113-144):

- V6 Pailistia case: availability webRTC (region advertised no
  type) + parcel channel non-empty + parcel server type "" →
  allow. This is the bug the gate fixes: the parcel offered a
  channel, the region advertised no type, and the OLD strict gate
  refused voice.
- V7 parcel server type "vivox", channel non-empty → refuse
  ("Parcel voice server is vivox, not WebRTC") — the strictness
  that must NOT change.
- V8 parcel channel empty (voice disabled on the parcel),
  server type "webrtc" → refuse ("Voice is disabled on this
  parcel").
- V9 availability unavailable(reason: "Voice off") →
  refuse with that reason, whatever the parcel says.
- V10 parcel server type "WEBRTC" (wrong case) → refuse — the
  core comparison is exact (`!= WEBRTC_VOICE_SERVER_TYPE`), no
  case folding; the shell mirrors the core, it does not soften
  it. (If the core ever folds case, the shell follows the core.)

## What must NOT change

- Per-parcel join strictness (V7–V10) — the gate change touches
  only the region-level default.
- `VoiceChannelSession.join` itself — untouched by the gate
  commit; the shell never re-implements it, only mirrors its
  decision for display / early-out.
- The `Unavailable` case stays for callers that force voice off;
  the features gate must never produce it.

## What this chunk does NOT do

- No voice engine. No WebRTC media, no mic, no speakers, no
  join/leave call from the UI. `VoiceSessionAdapter` owns state
  only; `LinkpointBaseVoiceAdapter` only READS the core's value.
- No live voice session is claimed: the session window says
  "No voice session is open" in the Unknown and WebRTC detail
  lines.
- No `VoiceSignaling` calls from the shell (no
  `simulatorFeatures` fetch, no `parcelVoiceInfo` fetch, no
  provision) — the core fetches on region entry; the shell reads
  the result.

## Verification

- Base symbols read from remote commit `5569886f` via the
  GitHub API PAT-surrogate route (raw contents API), plus a
  read-only cross-check against the local base-seed tree
  (`e6d25d0` — gate + join code identical at the pinned lines).
- All Swift files brace/paren/bracket-balanced by a proper
  scanner (strings with interpolation + comments handled);
  pbxproj referentially validated (all ids resolve, both new
  files in Sources + group).
- Gate + parcel vectors V1–V10 checked by Python transliteration
  of the exact Swift functions (same inputs, same order of
  checks) — the Swift was reviewed line by line against the
  base pins; the transliteration is the check, not the proof.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening); no live leg claimed — no live `ViewerSession`
  exists in the macOS shell yet, and the gate has no network
  call of its own. No live-socket MockGrid tests.
- Disk 54 GB free (below the 55 GB floor; source-only, no
  downloads). Base-seed untouched; no WORK-QUEUE claim; shared
  Apple STATE.md untouched per the mirror brief.

## Pending

- Apple proof pending (no Xcode here). FIRST XCODE BUILD items
  in the `VoiceSessionAdapter.swift` banner: module name,
  `session.voice` spelling, `VoiceAvailability` sealed-interface
  subclass names in the generated header (the `as?` casts use
  the standard Kotlin/Native naming — correct them there if the
  header differs), `ParcelVoiceInfo` field spellings + Int32
  mapping, and the live StateFlow observation shape (until it is
  pinned, `refreshFromSession()` is the on-demand read).
- Session cycle: attach `LinkpointBaseVoiceAdapter` once a live
  `ViewerSession` exists (`ViewerSession.connect` work) and call
  `refreshFromSession()` on region entry / after login; wire
  `refreshParcelVoice()` from the join path when it lands.
- Voice engine (WebRTC media) — a later chunk, platform work;
  the gate only permits it to initialise.
- Live leg: region with no VoiceServerType + parcel channel
  offered (the Pailistia shape) → session window shows
  "Voice: WebRTC" and the parcel join decision reads allow;
  then a real join once the engine exists.

## The U-59 warning (NOT this chunk's work)

Commit `5569886f` ALSO deleted the entire U-59 macro deliverable
from base remote main (stale-tree push accident; `core/macro/`
404s on remote main). The F341.6 repair is the main session's
job, sequenced with U-60 — NOT this mirror cycle's, NOT
attempted here. This chunk mirrors ONLY the voice-gate half
(`VoiceTypes.kt` + `VoiceSignalingTest.kt`); nothing in it
snapshots base main for U-59 or touches base-seed.
