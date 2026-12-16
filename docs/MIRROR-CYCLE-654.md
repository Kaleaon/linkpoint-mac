# Mirror cycle 654 (macOS) - connect-failure attempt token

Audit follow-on to c653 surfacing: the notice was
account-keyed only, so a failure handler Task queued
from attempt N could run after a same-account logout +
re-login and banner attempt N+1's healthy session as
"not connected" - account equality cannot tell two
logins of one account apart. iOS c653 retention token
semantics, translated to macOS parameters (per-window
service/VM pair counts its own attempts, never
app-wide; never an iOS copy).

Landed:

- MacConnectAttempt654 - pure policy + vectors:
  monotonic Tracker (begin supersedes, invalidate is
  the disconnect watermark, token 0 never accepts);
  decide wraps c653 with staleAttempt ahead of the
  account check, teardown noise still first.
- LinkpointBaseLoginService - token minted beside
  the c651 retention on each successful login,
  invalidated on disconnect, captured into the
  owner's failure closure at connect start.
- CoreLoginService - onConnectFailure carries
  (account, attempt, message); connectAttempt seam.
- LoginViewModel - currentToken read live from the
  service when the queued Task executes (a captured
  value would let a stale Task pass itself).
- pbxproj 463/464.

UNVERIFIED-ON-APPLE: no Xcode on this VM;
swift_balance + python replica of the policy vectors
only.

Catch-up: Xcode run (banner/sheet/menu, connect
spelling, circuit), renderer begin/complete sites.
