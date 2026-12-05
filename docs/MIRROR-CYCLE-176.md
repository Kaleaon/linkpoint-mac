# Mirror cycle 176 — macOS leg: context gate — never auto-upload without a real app context

- **Target:** Android remote `98b61e9e` — `fix(diagnostics):
  never auto-upload bug reports without an Android context`
  (parent exactly `76a562ab`, 2 files, authored
  2026-12-05T17:10:39Z; CI + Publish SUCCESS, release
  v2.0.0.94 published 17:21 UTC).
- **Result:** LANDED (code + record; see push shas below).
- **Date:** 2026-12-05 ~11:36–12:00 CST.
- **STATE.md:** NOT edited — Apple session 661 is IN FLIGHT
  (started ~11:30 CST, Appetize run-137 verdict on the
  cycle-175 iOS leg + next warning-cull step). Its chunk is
  iOS work in `~/workspace/linkpoint-apple`; it landed no
  code in linkpoint-mac (mac-seed was clean at leg start
  apart from untracked prior-cycle record docs), so this leg
  landed macOS code without colliding with it. This file is
  the macOS leg's record.

## Files landed

- `Linkpoint/Diagnostics.swift` — `MacDiagnosticsCenter`:
  new `hasRealAppContext()` (bundle identifier present AND
  not under XCTest AND not a SwiftUI preview; parameters so
  the decision table is pinnable by vectors) + new
  `shouldAutoUpload()` (= context AND the toggle) + the
  `flushIfEnabled()` guard rewritten on it, with a distinct
  no-context status line. +47/−6 in the center; no new type.
- `docs/DIAGNOSTICS-MACOS.md` — new cycle-176 section: the
  macOS leak (same class), the gate (D-176-1), explicit
  flushes untouched (D-176-2), the login-flush note
  (D-176-3), what macOS does NOT mirror (endpoint-validity
  downstream, no app key, no historical-exit tail flush),
  the regression-test spec (D-176-4).
- `docs/MIRROR-CYCLE-176.md` (this file) — cycle record.

## Trunk source (re-read from the remote commit, not briefed)

- Contents API at `98b61e9e` (GH_DECODE=1,
  GH_LIMIT=1000000): `AutoBugReporter.kt` —
  `shouldAutoUpload()` = `context != null &&
  autoUploadEnabled && isValidEndpoint && appKey.isNotBlank()`
  (line 544), gating 4 automatic sites (init launch flush
  167–168, historical-exit tail flush 1172–1173, both
  `persistAndPublish` capture flushes 1322/1331–1332);
  explicit flushes `uploadPendingReportsNow` (560),
  `onLoginCompleted` (212), `onConnectivityRestored` (219)
  untouched.
- `CrashCaptureAndLoginPopupTest.kt` at `98b61e9e` —
  regression test `noAndroidContextNeverAutoUploads` (line
  432): context-less reporter + default prefs + local
  counting HTTP server → capture → 0 requests after a
  500 ms settle; explicit `uploadPendingReportsNow` → 1
  sent. The 3 leaking tests set
  `bugAutoUploadEnabled=false`.

## The macOS shell's automatic flush sites (all found by grep, not assumed)

All four funnel through `MacDiagnosticsCenter.flushIfEnabled()`:

1. Launch flush — `LinkpointApp.swift` `.task { ...
   await diagnosticsCenter.flushIfEnabled() }`.
2. Login flush — `LinkpointApp.swift` account `onChange`
   (`newValue != nil` → `Task { await
   diagnosticsCenter.flushIfEnabled() }`).
3. Capture flush — `MacDiagnosticsCenter.capture()` →
   `Task { await flushIfEnabled() }` (every non-crash capture).
4. `MacAutoBugReporter.uploadPendingReports()` →
   `center.flushIfEnabled()` (no callers in the shell today).

Explicit paths bypass `flushIfEnabled()` and stay untouched:
`flush()` (manual button), `sendManual`, `uploadReportNow`
→ `center.flush()`. The crash path (`captureSync`, called by
`DiagnosticsCrashHandler`) never flushed and still doesn't.
`sendBugReports` defaults ON (Joe's order, spec §Shell
duties 5); the ingest is the bare public Vercel URL
(`https://linkpoint-reports.vercel.app/report`, no key), so
a context-less construction with default settings would
have auto-uploaded synthetic reports — the same leak class
as Android. No macOS test was leaking today (no test target
exists in the project), so the gate lands before one can.

## Verification (25/25 — vectors run from /tmp, no per-cycle script file)

- V1 `hasRealAppContext` truth table, 8 combos (bundle ×
  test-host × preview): only (bundle, not-test,
  not-preview) is true — 8/8.
- V2 `shouldAutoUpload` table, 16 combos (V1 × toggle):
  toggle-off always blocks, toggle-on == V1 — 16/16.
- V3 Swift brace/paren/bracket balance on
  `Diagnostics.swift` (raw `#"..."#` strings + interpolation
  + comments handled): 0/0/0 on the working copy AND on
  HEAD (the first V3 run tripped on the pre-existing raw
  regex strings at lines 264/268 — a scanner gap, not a
  code imbalance; fixed the scanner, re-ran both).
- V4 source pins (14): gate defined once with the exact
  terms; `flushIfEnabled` guarded on `shouldAutoUpload`;
  both status branches present; all 4 automatic sites still
  route via `flushIfEnabled` (launch + login counted 2 in
  LinkpointApp); explicit paths still call `flush()`
  directly; crash handler is `captureSync`-only with no
  `flush` mention; no new type in the code diff; no
  `MacVec3`/`MacQuat` in the code diff.
- Remote heads re-read via the fixed `heads.py` (exit 0):
  mac `78f18a34` (tree `58bbd218` == local parent tree) at
  push-gate time; Android `98b61e9e` confirmed as the
  target.
- Disk 59 GB free — above the 55 GB floor; no downloads, no
  localhost servers opened (nothing to bind; 18777 not
  needed this cycle). No live login; no OpenSim leg needed
  (no network leg in this chunk).

## What could NOT be verified

- No Xcode here — no Swift compile, no test run here.
  Apple proof pending.
- The pre-existing MacVec3/MacQuat duplicate-definition
  break stands (mac loop owns it). This leg adds no new type
  and touches neither definition.
- No XCTest target exists in the macOS project, so the
  Android regression test (`noAndroidContextNeverAutoUploads`)
  has no runnable home yet. Its exact macOS shape is
  specified in `docs/DIAGNOSTICS-MACOS.md` (D-176-4: name
  `noAppContextNeverAutoUploads`, temp store dir + default
  settings + local counting server as the endpoint override;
  `capture()` → 0 requests; explicit `flush()` → 1 sent)
  for the day a test target lands. Adding a test target by
  hand-editing the pbxproj without Xcode to verify it is out
  of scope for this leg; the mac loop owns it. Until then the
  behaviour is pinned by the V1/V2 vectors above.

## Push

- Remote mac head re-read fresh immediately before pushing
  (heads.py): `78f18a34` (tree `58bbd218` == local parent
  tree `293a76a`, unchanged).
- Code commit: local `d821d2b6e1b983726a12ffb6a8e535edd539710d`
  → remote `ea442956364819b808182e392db7e5b990052682`
  (tree `36eae3fbf7c6811ac0b729adf0cf972bd92144b1` == local
  tree, parent exactly `78f18a34`, patch_ref 200, readback
  confirms sha/tree/parent/message).
- Record commit: local `cd3b58cdc3d4c8baf929530c623ee67c4ce1e5e8`
  → remote `7287f35c3b45bed83b9e9eaa9d3edbeec2c73796`
  (tree `dc54861e129c6d08845460456ffb1accb4e988d1` == local
  tree, parent exactly `ea442956`, patch_ref 200, readback
  confirms sha/tree/parent/message).
