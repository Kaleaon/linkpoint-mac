# Mirror cycle 64 — macOS diagnostics log routing (Dec 2, 2026)

Mirror target: **automated bug/log reporting — macOS shell leg**
(Joe's Dec 1, 2026 order). The shared core
`app.linkpoint.core.diagnostics` is LANDED in linkpoint-base
remote main `f251ca87` (current main head, verified this cycle
via the GitHub API: the four diagnostics blobs at
`src/commonMain/kotlin/app/linkpoint/core/diagnostics/` match
the staged copy blob-for-blob — LogBuffer `4f8844fe…`,
BugReport `616fe5de…`, ReportRedactor `45d6ad58…`,
DiagnosticsReporter `fd98df51…`). Cycle 34 already landed the
full macOS shell piece against that core (crash handler,
store, settings pane, Help-menu manual send — see
`docs/DIAGNOSTICS-MACOS.md`); this cycle re-verified the landed
shell against the finally-landed core per file and closed the
one gap the re-verification found.

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`719d4daabb06c1f14e77e2b0e5b5b825f5d4c3cc`**
  (local `9a2c7e54c106bca102c82b707faeb4d64a400356`, tree
  `73c103ee24546838447012f5e6825188015075df` == remote,
  parent `6b8a973b94f89222ba8f3761da522c744a87434e` re-read fresh
  immediately before pushing; remote tree verified == local
  parent tree `704f7b2e0a75686aa46abe1cdd57ab64f2bbf3a5`
  before pushing), message "Mirror cycle 64: diagnostics log
  routing (macOS shell)".
- This record (`docs/MIRROR-CYCLE-64.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50,
  51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62 and 63.
- Lock: Apple loop session 438 COMPLETE ~05:45 CST — clear.
  Per the brief, the shared Apple STATE.md is NOT edited (the
  iOS subagent owns it); this file is the record.
- Base-seed was not touched (U-67/U-52-AO-locked,
  Session-2-flag-blocked; read-only reference, verified per
  file via the GitHub API; NO WORK-QUEUE claim). The iOS tree
  was not touched.
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads); 52 GB at push
  time, no change by this cycle.

## What landed (19 files)

- **The gap (D-DIAG-11): all 23 `NSLog` sites routed through
  `MacLog`.** Cycle 34 claimed "no log call sites yet" because
  it counted only `print(` (zero in the tree). That was wrong:
  23 `NSLog` error/warning sites existed — 18 settings-save
  failures, 3 dropped remap entries, 2 haptics failures — and
  none reached the report buffer, which is exactly the Nov 30
  lesson this spec exists to fix (render/save errors must reach
  the log, and the log must reach Tinker). This cycle routes
  all 23 through `MacLog` (16 files): save failures and
  haptics failures become `MacLog.e(tag, message, error:
  error)` (the `Error` overload, so the error text lands in the
  buffer); dropped remap entries become `MacLog.w("remap",
  …)`. Tags are the feature's short name (`remap`, `camera`,
  `cmdline`, `director`, `gamecontrol`, `language`,
  `accessibility`, `appearance`, `macro`, `motion`,
  `omnifilter`, `recording`, `rendermode`, `textmode`,
  `viewermode`, `voice`). No message text changed meaning —
  only the sink changed, from NSLog-only to buffer +
  `os.Logger`. `MacLog` mirrors every line to `os.Logger` too,
  so platform logging is preserved, not replaced. Zero
  `NSLog(` / `print(` code call sites remain in the tree.
- `Linkpoint/Diagnostics.swift` (header only) — re-anchored
  to base `f251ca87` (cycle 34 quoted `1acf07fd` / `9ab9dd4`
  for the same content) with the real core path
  `src/commonMain/kotlin/app/linkpoint/core/diagnostics/`,
  and the "no log call sites" claim corrected.
- `docs/DIAGNOSTICS-MACOS.md` — core re-anchored to
  `f251ca87` + real path, D-DIAG-7 corrected (it was the
  wrong claim), new D-DIAG-11 (the NSLog → MacLog mapping),
  §5 notes the cycle-64 vectors script, O-DIAG-5 partially
  closed (all pre-existing sites routed; new sites adopt
  `MacLog` as written).

## Re-verification against the landed core (no drift)

Checked per file against the staged copy (blob-SHA verified
== remote `f251ca87`): `LogBuffer` 300 / tail 200
(`LogBuffer.kt:42-43`), `LpLog.i/w/e` line format
(`:52-58`), `BugReport` schema v1 field-for-field
(`BugReport.kt:21-36`), `ReportRedactor` two regexes verbatim
incl. the quoted-value `api_key "…"` fix
(`ReportRedactor.kt:21-27`, `:29-31`, `:37-38`),
`DiagnosticsReporter` capture/flush/`pendingJson`/
`restorePending`/constants 300 / 24_000 / 10_000 / default
endpoint (`DiagnosticsReporter.kt:56`, `:92`, `:95`, `:111`,
`:136-139`). The Swift mirror matches on every pin — no
semantic change was needed, only the log routing above and
the stale commit labels. One honest note: the Swift id hex
is zero-padded to 6 (`%06x`) where the core uses unpadded hex;
ids are opaque strings, so this is shape-compatible, not a
parity break.

## Verification

- New vectors
  `hidden_files/test-vectors/cycle64-macos-diagnostics-nslog-vectors.py`
  (Apple goal): **37 passed, 0 failed** — zero `NSLog(` /
  `print(` code sites; all 23 migrated sites pinned by file +
  tag + message; every error site uses `error: error`; core
  re-anchor pins + blob SHAs.
- Cycle-34 vectors re-run (no regression): **79 passed,
  0 failed**. (It compares against local base-seed `9ab9dd4`,
  whose diagnostics blobs are identical to `f251ca87`'s by
  SHA, so the result stands for the landed core.)
- Swift balance check (`cycle34-macos-check.py`, same logic):
  **117 files scanned, 0 errors**; pbxproj **256/256 unique
  ids, 0 dangling references, 0 unreferenced definitions** —
  no new files this cycle, so the pbxproj is unchanged.
- Local OpenSim listening (cycle-34 vectors Part I): HTTP 404
  = grid listening at `http://127.0.0.1:9000/`.
- NO Xcode compile here — Apple proof pending. FIRST XCODE
  BUILD banner items (unchanged from cycle 34, O-DIAG-1):
  the `MacLog` `os.Logger` call shape, `CommandGroup(after:
  .help)` placement, `@StateObject` + custom `init()` in
  `LinkpointApp`, `signal()` / `SIG_DFL` / `SIG_IGN` Swift
  overlay spellings, `NSSetUncaughtExceptionHandler` closure
  type, `URLSession.shared.data(for:)` + `HTTPURLResponse`
  cast, `JSONEncoder` sorted-keys output,
  `MacReportTransport` protocol conformance. New this cycle:
  the 23 `MacLog.e/w` call sites (tag + message + `error:
  error` overload) are part of that same first build.
- NO live delivery leg: the Vercel ingest endpoint is still
  NOT deployed (team-scope 403, awaiting Joe's reconnect
  decision) — reports queue on-device in `bug-reports/` and
  flush retries at launch/login. Nothing here fakes a
  delivery.

## Open items (unchanged)

- O-DIAG-1 — first-Xcode-build pins (above, incl. the new
  call sites). O-DIAG-2 — live leg (Joe-gated): one MANUAL
  report to the real collector once Vercel deploys.
  O-DIAG-3 — framework delegation when the LinkpointBase
  xcframework is wired in (D-DIAG-1). O-DIAG-4 — session
  context feed on login. O-DIAG-6 — Vercel deploy itself
  (queued follow-up, not this cycle's work).
