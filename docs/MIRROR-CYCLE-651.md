# Mirror cycle 651 (macOS) - LoginResult retention for connect(result:)

Newest landing Apple bce6d88b (past 4590c85a) is a
SwiftFormat indent fix in SessionBridge.swift only -
trivial, nothing to translate. This leg takes the
queued fallback from c650: connect(result:) retention
(O-MSC-2).

Reading the shell at 107b4f15:
LinkpointBaseLoginService.login already retains the
successful login's Http (loginHttp) so attachSession
builds the MacViewerSession owner on the same
transport, but the base LoginResult was dropped after
SessionInfo was mapped out of it, so
ViewerSession.connect(result:) could never be called.

Landed:

- MacConnectRetention651 - pure retention policy +
  vectors: only a successful login retains; a failed
  attempt never overwrites or clears; retention is
  account-keyed (multi-window macOS: one window's
  login never hands its result to another account);
  the hand-off is one-shot (a successful take consumes
  it, connect can never run twice off one login); a
  torn-down owner is refused without consuming;
  disconnect clears outright.
- LinkpointBaseLoginService retains the LoginResult
  beside loginHttp under the same lifecycle, clears
  both on disconnect, and exposes
  takeRetainedLoginResultForConnect(account:
  ownerTornDown:) - deliberately not on the
  CoreLoginService protocol, so base types never cross
  into the views.
- Stale O-MSC-2 comments in CoreLoginService and
  MacViewerSession updated to match.
- pbxproj 457/458.

Honesty: this cycle retains and hands off only - it
does NOT call connect(result:), so the session stays
DISCONNECTED and no live session is claimed. Starting
the UDP circuit is the session cycle's verified step.
The retained result carries session ids and the seed
capability: memory only, never persisted or logged.

UNVERIFIED-ON-APPLE: no Xcode on this VM;
swift_balance + python replica of the policy vectors
only.

Catch-up: the connect(result:) call itself (session
cycle, now unblocked on retention), renderer
begin/complete sites, Xcode run.
