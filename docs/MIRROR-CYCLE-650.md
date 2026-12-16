# Mirror cycle 650 (macOS) - session attach for friends + recovery feeds

Queued parity from c649 catch-up: G-647M-1 (c648 friends
feed) and G-646M-1 (c649 recoveryState feed) both landed
attach/detach adapters with no live call site.

Reading the shell at bd93c849: a live owner already
exists per login - `LoginViewModel.loginSucceeded` calls
`service.attachSession()` (one `MacViewerSession`, fresh
`linkpointMainScope()`, DISCONNECTED until the session
cycle wires `connect(result:)`) and `logOut` calls
`service.disconnect()`. Only the hand-off was missing.

Landed:

- `MacSessionAttach650` - pure attach policy + vectors
  (logout / blank account / no owner / torn-down owner
  detach only; account + live owner attaches; self-name
  trimmed or nil). A cancelled-scope owner is never
  handed to an adapter.
- `LoginViewModel.liveSessionOwner` - read-only seam over
  `service.liveSession`; the service stays private.
- `LinkpointApp` account-change handler: after the
  existing detach/reset and `sessionRecovery646
  .setAccount(_:)` (which clears the retry handler),
  attach both feeds to the owner's `ViewerSession` when
  policy says attach - c649 re-wires `retryRecovery()`
  for the fresh account, c648 ingests into the Friends
  window with the account as self-name. Order is
  load-bearing; see the in-code comment.
- pbxproj 455/456.

Honesty: the session is DISCONNECTED until
`connect(result:)` lands (session cycle, needs the base
`LoginResult` retained - O-MSC-2), so both feeds read
their honest initial values; attaching fabricates no
friend, no recovery phase, and no retry. Logout and
account switch still detach first, so nothing leaks
across accounts. macOS parameters: app-level feeds,
per-window non-modal banner, Session-menu Cmd-Shift-R,
Friends window Cmd-Shift-F - translated, not an iOS copy.

UNVERIFIED-ON-APPLE: no Xcode on this VM; swift_balance
+ python replica of the policy vectors only. First
Xcode build confirms the c648/c649 header spellings
this attach now exercises (`friends`, `recoveryState`,
`retryRecovery`).

Catch-up: `connect(result:)` / LoginResult retention
(session cycle), renderer begin/complete sites, Xcode
run.
