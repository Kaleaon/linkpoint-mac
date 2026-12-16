# Mirror cycle 652 (macOS) - connect(result:) call wiring

Queued parity from c651: cycle 651 retained the base
LoginResult beside the login Http (one-shot,
account-keyed hand-off) but deliberately did not call
connect, so the session owner sat DISCONNECTED after
login. This cycle wires the call.

Base contract read first (ViewerSession.kt connect):
it check()s DISCONNECTED (throws "Already connected"
otherwise), moves through CONNECTING, and on failure
runs teardown() and rethrows. The iOS shell's proven
spelling for the same base export is the completion
handler carrying only the error (Unit return); macOS
uses that spelling, in macOS parameters - per-window
service/owner, never an app-wide connect.

Landed:

- MacConnectCall652 - pure call policy + vectors:
  start only with a retained result, a live owner,
  and no connect already started; failure recorded
  honestly, failure after teardown is noise.
- MacViewerSession.startConnect(result:) - latches
  connectStarted before the call (re-entrant attach
  during CONNECTING holds), refuses torn-down /
  already-started owners, records connectFailure on
  a live-owner failure. No shell-side CONNECTED flag:
  base state is the truth the feeds read.
- LinkpointBaseLoginService.attachSession() now
  drives startConnectIfRetained(owner) for both the
  fresh and the existing owner. The account key is
  the retention's own (the account that logged in
  through this per-window service), retention is
  consumed one-shot before the call, and every hold
  leaves the session honestly DISCONNECTED with
  retention untouched for disconnect() to clear.
- Stale comments updated (CoreLoginService,
  LoginViewModel.loginSucceeded, hand-off doc).
- pbxproj 459/460.

Honesty: a connect failure is never retried off the
same result - it was consumed one-shot and base
already tore down; recovery is a fresh login. A new
login without logout keeps the existing owner and
its latch (account switch logs out first, c650).
The UDP circuit itself is unproven on macOS until a
real Xcode run against a grid; no live session is
claimed by this landing alone.

UNVERIFIED-ON-APPLE: no Xcode on this VM;
swift_balance + python replica of the policy vectors
only.

Catch-up: Xcode run (connect spelling, circuit,
friends/recoveryState feeds now reading a connecting
session), connect-failure surfacing in the session
window/menu, renderer begin/complete sites.
