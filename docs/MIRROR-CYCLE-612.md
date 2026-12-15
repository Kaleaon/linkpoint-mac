# Mirror cycle 612 — macOS leg

Target: Android PR #851 (merge ae14ae9f) — teleport
invalid_tport classification / localization / auto-report
policy + AgentUpdate snapshot ordering + attempt-guarded
completion dismissal. Mirrored into Kaleaon/linkpoint-mac
only, in macOS parameters (desktop teleport panel window,
menu-bar status, mouse+keyboard; never an iOS copy).

Landed:
- `MacTeleportFailure612`: 13 canonical codes (8 existing +
  invalid_tport, no_response, couldnt_start_teleport,
  too_many_requests, no_home), PR #851 aliases, token
  normalization, friendly text (raw token never shown),
  expected-user-error flag, auto-report policy (expected
  rejections never file; unclassified reports only while
  connected).
- `MacAgentUpdateSnapshot612`: entry ordering contract —
  snapshot + encode initial (and child) AgentUpdate BEFORE
  CompleteAgentMovement, send after, record sent; promoted
  skips UseCircuitCode. Attempt-guarded completion clear.
- Wiring: `MacTeleportSessionAdapter.noteFailure` classifies
  (lookup/reissue failures route through it; stale attempts
  classify nothing), publishes `lastFailure` +
  `lastFailureShouldAutoReport`; completed auto-clear is
  attempt-guarded. `TeleportProgressView` shows the
  localized `macos.teleport.error.*` reason.
- 13 catalog keys en/fr/ja; pbxproj 388/389; test vectors.

Honest gaps: G-612-mac-1 live session feed (TeleportFailed
from base, AgentUpdate send path, bug-reporter hookup to
lastFailureShouldAutoReport) awaits the session cycle;
G-612-mac-2 Xcode build (UNVERIFIED-ON-APPLE).
