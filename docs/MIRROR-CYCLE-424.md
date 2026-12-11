# Mirror cycle 424 (macOS) — PR #72 network handover recovery / cancellable login+teleport

Target: Android `cd1ee0163fa9bc6feb4cdfcaac0071a13b852eda`
(PR #72 merge, "mobile network handover recovery /
cancellable login+teleport", 19 files: ViewerSession
+287/-60, Http +116/-74, LoginScreen +137/-12, ViewerHost
+114/-6, AndroidConnectivityObserver +68/-13, tests +687 —
read exactly via PAT gh.py compare, STATUS 200) onto cycle
423 (remote 4dc6e21e record). Disk 67 GB free.

## Contract (exact)

- `ConnectionState` gains `RECONNECTING`. `NetworkMonitor`
  gains `networkGeneration`: offline->online restoration
  and seamless handover each bump it; same-state does not.
  Interface snapshot: offline marks offline only when the
  handle matches the active interface (or either unknown);
  online on a different known handle is a handover.
- Host generation collector: generation increase while
  online + CONNECTED/RECONNECTING enqueues TRANSPORT_REBIND
  retry ("Reconnecting to region after network switch").
- `Circuit.rebind()`: fresh UDP socket (soTimeout 500) in
  place, preserving sequence/pending/toAck/seen; unacked
  reliable packets retransmit immediately with the same
  sequences; a send failing on the swapped-out socket
  retries once on the new socket; closed circuit refuses.
- `rebindActiveTransport()`: CONNECTED/RECONNECTING only,
  root circuit required; root + each successfully rebound
  child resend UseCircuitCode (current code, else login
  code), AgentUpdate (fallback position 128/128/30),
  StartPingCheck (u8 pingId & 0xFF, u32 oldestUnacked,
  unreliable); caps restart with preserveEnvironment when
  the seed capability is non-blank; scene/chat/heightmap
  preserved.
- EventQueue: offline pauses (before poll and on error,
  failures untouched); 404 -> GONE_404; 499/502/503/504
  held-poll timeouts reset failures and keep the ack;
  other failures back off min(1000*failures, 15000) up to
  15 transient failures -> MAX_FAILURES; poll timeout
  100 s. Caps supervision: GONE_404 refreshes the seed up
  to MAX_CAP_REFRESHES=4 (delay 1000*goneRefreshes, error
  only at the cap); MAX_FAILURES enqueues
  EVENT_QUEUE_RECOVERY guarded on same seed + live state.
- Watchdog: silence past timeout with a recovery manager
  enters RECONNECTING (waits for online up to the silence
  timeout), enqueues CIRCUIT_TIMEOUT (maxRetries 3):
  rebind, probe 3000 ms polling 50 ms; a packet newer than
  the pre-rebind watermark (or any inbound packet during
  RECONNECTING) restores CONNECTED and clears the error;
  exhausted retries disconnect with "The simulator stopped
  responding". No recovery manager: immediate disconnect.
- Teleport: 45 s deadline from the request (attempt-scoped;
  completed/failed/cancelled exempt) fails with "The
  teleport timed out before the simulator responded";
  cancel suppresses late TeleportStart/Progress/Failed when
  no live sheet (progress CONTACTING 40, PREPARING
  max(current,65), ARRIVING 90).
- Login: per-step 20 s, overall 45 s, max 4 indeterminate
  steps; overall timeout is an IOException ("Login timed
  out after 45s"), never a cancellation. User cancel
  aborts the in-flight HTTP at once (OkHttp call cancel /
  URLConnection disconnect / socket close), returns login
  UI to Idle, rethrows, clears the job only if current.
  `cancelConnection()` no-ops when disconnected, else
  cancels the pending logout wait and tears down; a stale
  logout completion cannot tear down the next session
  (teardown only if wait current + still LOGGING_OUT, 5 s
  grace). Cancelled recovery retries leave the queue,
  isRetrying recomputes, cancellation rethrows.
- Redaction additions: seedCapability, capability/cap
  URLs, sessionId, circuitCode (+ substring rules).
- DisconnectNotice: persistent per-login-window alert,
  unexpected drops only (never user logout), cleared on
  connect/new login/dismiss; formatted "reason in Region."
  (blank reason defaults, region not duplicated);
  Reconnect [to Region] gated on name+password+ToS+not
  working; Cancel affordance; reconnecting banner text.

## What landed (macOS)

- `Linkpoint/MacViewerSession.swift` only (no new file, no
  pbxproj change — shared fileRef ...12E defect untouched):
  `MacNetworkMonitor424`, `MacNetworkRecovery424` (handover
  decision, circuit/transport rebind plans, StartPingCheck
  wire plan, EventQueue/caps supervision, watchdog probe,
  teleport deadline/progress, cancellable login/logout/
  recovery, redaction, disconnect notice), 34 pinned
  cycle-424 vectors.
- macOS translation: per-window/session state (never
  app-wide), desktop interface identity (Wi-Fi/Ethernet/
  VPN path), login-window notice with menu-bar/window
  Cancel (Cmd-. / Escape). No iOS/Android shell copy.
- Live wiring unchanged: base has no networkGeneration /
  rebindActiveTransport / cancelConnection verbs yet
  (U-67), so policy is ready, not faked live. Base
  untouched.

## Verification

- swift_balance (vectors.py import) `([], 0)`.
- No Xcode/swiftc — Apple proof pending,
  UNVERIFIED-ON-APPLE; vectors pinned, not executed.

## Catch-up

- Base verbs: network generation/handover feed,
  rebindActiveTransport, cancelConnection/cancellable
  login+teleport, EventQueue supervision — to live-wire
  per-window recovery + menu-bar Cancel.
- NWPathMonitor desktop interface feed into the snapshot
  policy; disconnect-notice login-window UI.

Landed: remote `01929345d8fbb77ac0d3db94bdb9c163701825d2`
(parent `4dc6e21e`, tree
`9416e6533c506bfa8c0a038ea02ce06e3355fb20`), verified by
fresh commit readback (2 files).
