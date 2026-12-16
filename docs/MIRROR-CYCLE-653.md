# Mirror cycle 653 (macOS) - connect-failure surfacing

Queued parity from c652: cycle 652 wired
connect(result:) exactly once and recorded a live-owner
failure on MacViewerSession.connectFailure, but nothing
read it - the session window kept showing login facts
as if the world connection were on its way. This cycle
surfaces that one failure honestly, in macOS
parameters (multi-window, menu bar, keyboard; never an
iOS copy).

Landed:

- MacConnectFailure653 - pure surfacing policy +
  vectors: exactly-once (first failure wins, repeats
  duplicate), account-keyed (other/no session account
  is stale), teardown noise suppressed, blank text
  surfaces with generic copy, message capped, menu
  gate = notice present, copy says "not connected".
- MacViewerSession - onConnectFailure fired exactly
  once when the failure is recorded; logout/disconnect
  clear failure + callback.
- LinkpointBaseLoginService / CoreLoginService -
  account-keyed onConnectFailure seam, wired from the
  retention's account before startConnect, cleared on
  disconnect. Per-window service, never app-wide.
- LoginViewModel - connectFailureNotice +
  showConnectFailureSheet; handler registered before
  attachSession (main-actor hop), policy-gated;
  cleared on logout, account switch, fresh login.
- SessionView - per-window banner above docked and
  scaffold session windows (title, message, recovery
  hint, Details Cmd-Shift-E, Log Out) + details sheet
  (selectable message, Escape closes, Return logs out).
- LinkpointApp - Session menu "Connection Failure…"
  Cmd-Shift-E, enabled exactly while a notice exists.
- pbxproj 461/462.

Honesty: no retry affordance - the retained result was
consumed one-shot (c651) and base tore the session
down (c652); recovery is log out + fresh login, and
the copy says so. No fabricated CONNECTED.

UNVERIFIED-ON-APPLE: no Xcode on this VM;
swift_balance + python replica of the policy vectors
only.

Catch-up: Xcode run (banner/sheet/menu, connect
spelling, circuit), renderer begin/complete sites.
