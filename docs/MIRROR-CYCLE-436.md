# Mirror cycle 436 (macOS) — MCP bridge lifecycle / timeout

Target: Android PR80 merge `ea44e0243807be709214bcf84a2a6652e1b7a803`
(parents 1bc47c84+6e896bc0, 7 files +476/-28, read exactly via
PAT gh.py GH_LIMIT=1000000, STATUS 200). Disk 67 GB. Base
untouched (U-67 in flight; core delta is base-candidate).

## Contract (PR80, exact bounded chunk)

- Manifest: McpBridgeService `stopWithTask=true`, exported
  false, dataSync type kept.
- Never resurrect on null-intent OS restart (shutdown, pref
  kept, Stopped); START_NOT_STICKY on every path (kill switch
  included); disabled start clears pref + Stopped; missing
  policy/bridge = Failed("Viewer session is not initialized
  yet.") + stop; restart cancels watchdog + closes old
  server/relay first; start failure = Failed kept, pref cleared.
- onTimeout (API 35 two-arg + API 34 one-arg) and onTaskRemoved:
  immediate teardown — watchdog cancelled, server/relay closed,
  pref cleared, Stopped, foreground notification removed.
- Idle watchdog: single-thread scheduled executor, 60 s check,
  stops at 15 min idle disconnected / 60 min connected, idle
  measured from McpLocalServer.lastActivityAtMs (core delta:
  stamped on start and on every processJsonRpc).
- ViewerHost wires isSessionConnected (CONNECTED state) and
  guards startForegroundService (failure clears pref + Failed).
- SessionTest/MobileNetworkRecoveryTest suppressLogoutReply is
  Android test-fixture only — no macOS analogue, not mirrored.

## Landed (macOS translation)

macOS has no foreground service / dataSync quota / onTimeout /
task stack / sticky restart, and the mac shell had no MCP
surface at all. Translated to macOS parameters, never copied:

- `MacMcpBridgeLifecycle.swift`: app-level @MainActor controller
  (one bridge for the multi-window app), status
  stopped/starting/running/failed, transport seam carrying the
  lastActivityAtMs delta (touch on request), bounded idempotent
  start (nil request = no-intent restart, never resurrects, pref
  kept; disabled/not-ready/start-failure exactly as PR80),
  kill switch, handleSystemTimeout, handleAppTermination,
  60 s DispatchSource watchdog at the exact 15/60-min
  thresholds, relay closer hook, UserDefaults mcpEnabled pref.
  Sandbox: network.server entitlement already present; no new
  entitlement, no file access.
- `MacMcpBridgeLifecycleTestVectors.swift`: pinnedVectors436 —
  11 checks mirroring the Android lifecycle tests (timeout,
  termination, null restart, disabled, not-ready, start
  failure, restart closes old, idle disconnected + activity
  reset, idle connected, kill switch, constants). No socket.
- `LinkpointApp.swift`: @StateObject controller, sessionConnected
  fed from the login onChange, willTerminateNotification
  teardown (stopWithTask analogue), menu-bar MCP menu (status /
  notice / Kill Switch / Stop — the persistent-notification
  analogue, mouse+keyboard surface).
- pbxproj: both files registered (fresh IDs …16C/…16D).

No base MCP server or Settings surface exists yet, so nothing
auto-starts and the menu honestly reads stopped. Honestly
labelled, not faked parity.

## Verification

- swift_balance ([],0) x3 via vectors.py import.
- Python mirror vectors pass (idle disconnected
  [F,F,F,T] across activity reset; connected [F,T];
  constants 900000/3600000).
- No Xcode — Apple proof pending, UNVERIFIED-ON-APPLE.

## Catch-up (base-candidate, U-67)

- Base adoption of McpLocalServer + lastActivityAtMs; macOS
  Settings MCP surface (enable/scope/port/relay/token) driving
  start(request:); policy/bridge + kill-switch wiring to the
  live session; Xcode compile + on-device run.

Landed: remote `efa4ffd0291807037c32111ad59dac50e956a635`
(parent `db3f1d5d95891e2fc33a53dcb3c27f37c771d43a`, tree
`0dc7e8911f05f86a478ab41a972619dbe5af768b` == local tree),
verified by commit readback (5 files).
