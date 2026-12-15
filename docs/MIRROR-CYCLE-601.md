# Mirror cycle 601 — macOS leg

Target: Android `bb0fb41bab144d121a49981a892f5f262bb29df3`
"fix(core-test): set Busy after connect in OfflineImTest"
(parent `eddd26e6`, the cycle-600 target; range
eddd26e6..bb0fb41b is exactly this one commit,
SocialTest.kt +11/-2). Fallback #776 not needed.

## Residue

Test-only on Android, but it pins production behaviour:
`connect()` resets presence to ONLINE
(`resetPresenceState`), so Busy applied before connect
is discarded; historical offline IMs routed while Busy
must not trigger the Busy auto-reply or teleport
auto-decline, while live IMs/lures still do.

## macOS gap

`MacPresenceSessionAdapter.attach()` syncs only the
animation; nothing re-applies the config to the core
after connect, and no mac type distinguishes historical
from live IM origin. Base has no presence surface yet
(B343-2), so this lands as contract.

## Landed

- `Linkpoint/MacOfflinePresence601.swift` — connect
  ordering plan, effective-status computation (pill/menu
  show effective, not desired), and IM routing:
  historical/unknown origin delivered with auto-actions
  suppressed; live agent IM auto-replies per config;
  live lure auto-declines only Busy + flag.
- `Linkpoint/MacOfflinePresence601TestVectors.swift` —
  golden checks.
- pbxproj ids 368/369 (+8, additions only).

Defect not copied: Android's test latch-gates the
offline fetch to force ordering; production suppression
keys off the historical origin flag, not timing.
Unknown origin fails closed.

UNVERIFIED-ON-APPLE: no Xcode on this VM.

Catch-up: G-601-mac-1 live wiring (re-apply config
after connect in the session cycle, origin flag from
base ReadOfflineMsgs routing, pill shows effective
status); G-601-mac-2 Xcode build/test.
