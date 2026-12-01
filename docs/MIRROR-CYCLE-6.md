# Mirror cycle 6 — macOS voice gate (base 5569886f) (Nov 30, 2026)

Mirror target: **VOICE GATE**, the base rule that any fetched
SimulatorFeatures map selects WebRTC (official viewer 26.5.1
removed Vivox entirely). Core landed in linkpoint-base remote
main `5569886f` ("Voice gate: default to WebRTC like official
viewer 26.5.1", 17:04 CST).

## What landed

- Pushed to remote main `2f12938bdaf9b4c9def1b08ae851ff912e161773`
  (local `41bd41d`, tree `7ce0be7d`, parent remote head `4abf81ee`
  read into a variable immediately before pushing, remote tree
  `7f6331cc` verified == local parent tree — chain verified, no
  clobber; ref PATCH after the expected 422; remote head re-read
  after the push, remote tree == local tree, parent correct).
- `Linkpoint/VoiceGate.swift` — framework-free Swift mirror of
  the gate: `MacVoiceAvailability` (unknown / webRTC /
  unavailable(reason)), `macVoiceAvailability(fromFeatures:)`
  (nil → unknown, any non-nil map → webRTC), plus the per-parcel
  join decision (`MacParcelVoiceInfo`,
  `MacParcelVoiceJoinDecision`, `macParcelVoiceJoinDecision`)
  mirroring `VoiceChannelSession.join` strictness exactly.
- `Linkpoint/VoiceSessionAdapter.swift` — `VoiceSessionAdapter`
  (ObservableObject: per-session gate state, parcel info, join
  decision, status text/detail) + `LinkpointBaseVoiceAdapter`
  (reads the live session's `voice.availability` /
  `voice.parcelVoice` values into it on demand).
- `Linkpoint/SessionView.swift` — Voice row in the session grid
  + status detail line + parcel join-decision line; Log Out
  resets the adapter.
- `Linkpoint/LinkpointApp.swift` — the adapter lives at app level
  (`@StateObject`, like the macro console model); new Voice menu
  showing the same status text + detail.
- `Linkpoint.xcodeproj/project.pbxproj` — both new files in
  Sources + group.
- `docs/VOICE-GATE-MACOS.md` — parity spec: base-surface table
  with file:line pins against remote `5569886f`, macOS
  parameters, test vectors V1–V10 (gate + parcel join + the
  Pailistia case), what must not change, verification, pending.
- README status updated.

## Verification

- Base symbols read from remote commit `5569886f` via the GitHub
  API PAT-surrogate route (raw contents API), plus a read-only
  cross-check against the local base-seed tree (`e6d25d0` — the
  new gate and the join code are identical at the pinned lines).
- All 16 Swift files brace/paren/bracket-balanced by a proper
  scanner (strings with interpolation + comments handled);
  pbxproj referentially validated (52 ids, all resolve; both new
  files in Sources + group; all 16 Swift files on disk have refs
  + build files).
- Vectors V1–V10 checked by Python transliteration of the exact
  Swift functions (same inputs, same check order) — 10/10 pass;
  the Swift was reviewed line by line against the base pins.
- Local OpenSim (127.0.0.1:9000) up at cycle start (HTTP 404,
  the expected signature); no live leg claimed — no live
  `ViewerSession` exists in the macOS shell yet, and the gate
  has no network call of its own. No live-socket MockGrid tests.
- Disk 54 GB free at start and end (below the floor; no
  downloads, source-only work).
- Base-seed untouched (U-60 in flight there; flag-blocked). No
  WORK-QUEUE claim (no base work in this chunk). No U-59 repair
  attempted — the `5569886f` deletion of `core/macro/` from
  remote main is the main session's F341.6 job, sequenced with
  U-60; this chunk mirrors ONLY the voice-gate half.

## Pending

- Apple proof pending (no Xcode here); FIRST XCODE BUILD items
  in the adapter banner (module name, `session.voice` spelling,
  `VoiceAvailability` sealed-interface subclass names in the
  generated header, `ParcelVoiceInfo` field spellings + Int32
  mapping, live StateFlow observation shape — `refreshFromSession()`
  is the on-demand read until it is pinned).
- Session cycle: attach `LinkpointBaseVoiceAdapter` once a live
  `ViewerSession` exists and call `refreshFromSession()` on
  region entry / after login.
- Voice engine (WebRTC media) — a later chunk; the gate only
  permits it to initialise.
- Live leg: region with no VoiceServerType + parcel channel
  offered (the Pailistia shape) → "Voice: WebRTC" + parcel join
  decision allow; then a real join once the engine exists.

## Session lock

Apple loop session 342 COMPLETE 18:35 CST — clear; session 341
is DEAD (VM restart ~17:19 CST). The mac-seed tree was clean at
cycle start (HEAD `b44837a`). Per the mirror brief, the shared
Apple STATE.md was NOT edited this cycle (the iOS subagent owns
that edit); this file is the macOS cycle record in
linkpoint-mac's own repo. No iOS code was written or copied, and
the login screen's start-location control is untouched.
