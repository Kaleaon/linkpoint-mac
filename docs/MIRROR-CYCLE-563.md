# Mirror cycle 563 (macOS) — MapBlockReply arbitration

Android PR #579 "Fix 4 broken main unit tests and stabilize flaky
core inventory test" (merge 38d0bdcf, 6 files +78/-33) mirrored to
Kaleaon/linkpoint-mac only.

## Origin semantics

- Substantive: ViewerSession MapBlockReply race fix. The teleport
  sentinel guard changed from "search did not complete on this
  packet" to "no region search is active": an empty or
  canonical-sentinel reply arriving while a region search is in
  flight no longer completes/fails a concurrent teleport lookup.
  New Android test:
  `emptyMapBlockReplyDuringActiveRegionSearchDoesNotFailConcurrentTeleportLookup`.
- Substantive: mesh-asset diagnostics format with `Locale.ROOT`
  instead of `Locale.US`; the UiLocalizationCoverageTest line-range
  allowlist for BugReportUi is deleted — no hardcoded Locale.US
  anywhere in viewer/ui.
- Not mirrored (Android test harness only): BuildManifestIntegrityTest
  liveTest source-set scoping; InventoryMutationsSessionTest
  StateFlow collector stabilization.

## macOS translation

- `MacMapBlockReplyArbitration563`: per-window arbitration state
  (multi-window desktop: search window and world window hold
  independent search/teleport waiters), decision enum
  ignore / deliverToSearchOnly / completeTeleport(alsoDeliverToSearch:).
  Sentinel = origin block with blank name; empty reply counts only
  at/past the map-block request deadline; target match is
  case-insensitive; untargeted lookup completes on any reply.
- `MacDiagnosticNumber563`: POSIX/root-locale fixed and percent
  formatting for diagnostics; NaN/Infinity spellings match Android
  String.format. User-facing numbers never use this path.
- 12 decision vectors + 6 format vectors in
  `MacMapBlockReplyArbitration563TestVectors`.

Policy + vectors only, UNVERIFIED-ON-APPLE (no Xcode here).

Catch-up: G-563-mac-1 live wiring (base MapBlockReply dispatch
consumes the decision per window; mesh diagnostic readout uses
MacDiagnosticNumber563); G-563-mac-2 Xcode/Appetize. macOS #487
gyro catch-up (cycle 561, flag-blocked) still owed, not attempted
this cycle.
