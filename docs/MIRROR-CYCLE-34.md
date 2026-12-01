# Mirror cycle 34 — macOS: automated bug / log reporting

**Date:** 2026-12-01 ~11:43–12:05 CST
**Target:** Joe's Dec 1, 2026 order — automated bug/log reporting on
every format, sent to Tinker immediately.
**Core:** LANDED in linkpoint-base remote main `1acf07fd` (local
base-seed HEAD `9ab9dd4`, tree == remote; record commit), TRANSLATED
to macOS parameters (never iOS code, never the Kotlin form).
**Spec:** Android-goal `hidden_files/bug-reporting-spec.md` (read in
full first).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Shared-core result

NO base work — the diagnostics core landed before this cycle
(`1acf07fd`); no base-side export needed. base-seed NOT touched
(U-67 in flight there, Session 2 flag blocks base-seed ops;
read-only reference, file:line pins at `9ab9dd4`). NO WORK-QUEUE
claim.

## Lock

Apple session 383 started 11:37 CST, no completion line at cycle
start (~11:43 CST) — the 20-minute loop session, working read-only
(survey re-verification per its pattern); mac-seed tree was CLEAN
at start (HEAD `e2ca946`, tree `3e2a000b`), so no loop session was
in flight in mac-seed — proceeded with the full leg. Shared Apple
STATE.md NOT edited (the iOS subagent owns it); this note +
`docs/DIAGNOSTICS-MACOS.md` are the macOS cycle record. Disk 53 GB
free at start (BELOW the 55 GB floor; source-only work, no
downloads — 53 GB at push time, no change by this cycle).

## What landed

- `Linkpoint/Diagnostics.swift` (new, framework-free) — the pure-
  Swift mirror of the core surface: `MacLogBuffer` (NSLock, 300-
  line ring, tail 200) + `MacLog.i/w/e` (core `"I/<tag>: <message>"`
  format, also mirrored to `os.Logger`); `MacBugReport` schema v1
  field-for-field (`schema` 1, `id`, `epochMs`, `platform`
  `"macos"`, `appVersion`, `kind` CRASH/ERROR/MANUAL, `title`,
  `detail`, `logTail`, `context`) + `MacBugReportJson`;
  `MacReportRedactor` (the core's two regexes verbatim, incl. the
  quoted-value `api_key "…"` fix); `MacDiagnosticsReporter`
  (synchronous `capture` → id, `flush` drops only on 2xx,
  `pendingJson` / `restorePending`, `setContext` / `clearContext`,
  same constants 300 / 24_000 / 10_000, default endpoint
  `https://linkpoint-reports.vercel.app/report`) over the
  `MacReportTransport` seam (URLSession in production);
  `MacBugReportStore` (`bug-reports/` in Application Support,
  one `<id>.json` per report, atomic write on capture, reload at
  launch, reconcile after flush, id sanitised to `[A-Za-z0-9._-]`);
  `MacDiagnosticsCenter.shared` (reporter + store + settings,
  NOT @MainActor by design — the crash handler must call
  `captureSync` from any dying thread; @Published writes go
  through main-queue helpers).
- `Linkpoint/DiagnosticsCrashHandler.swift` (new) —
  `NSSetUncaughtExceptionHandler` + signal handlers
  (SIGSEGV/SIGBUS/SIGABRT/SIGILL/SIGFPE/SIGTRAP): capture(CRASH)
  synchronously, persist the queue, then chain to the previous
  handler / default behaviour (SIG_DFL restore + re-raise).
  Honest limit recorded in-file: a Swift signal handler cannot
  be fully async-signal-safe.
- `Linkpoint/DiagnosticsSettings.swift` (new) —
  `DiagnosticsSettingsStore` (UserDefaults, LOD precedent) +
  `DiagnosticsSettingsView`: "Send bug reports to Tinker
  automatically" toggle default ON + endpoint override field +
  queued count + last-flush status + "Send bug report now"
  MANUAL button with optional note (Return sends, ⌘⏎ also
  sends; Escape closes Settings, standard macOS).
- `Linkpoint/LinkpointApp.swift` — `diagnosticsCenter` at app
  level (shared singleton); handler installed in `init` + one
  `MacLog.i("app", …)` startup line; flush at launch (`.task`)
  + after login (`onChange` of session, login only — a logout
  does not flush); Help menu "Send Bug Report Now…" (`⇧⌘B`,
  `CommandGroup(after: .help)`, quick path, no note — the note
  lives in the Settings pane); Settings BUG REPORTS pane (11th).
- `Linkpoint.xcodeproj/project.pbxproj` — the three files added
  (build files `…58/5A/5C`, file refs `…59/5B/5D`; fresh ids,
  verified unused before minting).
- `docs/DIAGNOSTICS-MACOS.md` (new parity spec: §1 core pins,
  §2 surface table, §3 decisions D-DIAG-1–10, §4 transport
  honesty, §5 vectors, §6 open items O-DIAG-1–6, §7 macOS
  parameters) + this note (`docs/MIRROR-CYCLE-34.md`).
- README status paragraph (cycle-34 diagnostics).

## Deliberately NOT done

- No entitlement change (D-DIAG-3): `bug-reports/` lives in the
  sandboxed container's Application Support (allowed without an
  entitlement) and the POST is covered by the existing
  `com.apple.security.network.client` — recorded, not silently
  widened.
- No live leg: the Vercel endpoint is NOT deployed yet
  (team-scope 403, awaiting Joe's reconnect decision) — reports
  queue on-device; delivery starts the day the endpoint deploys.
  Do NOT attempt the Vercel deploy from this cycle.
- No session-context feed yet (O-DIAG-4): the flush-after-login
  hook is wired but no context is set — no live session exists.
- No framework delegation yet (D-DIAG-1 / O-DIAG-3): the shell
  holds the surface in Swift until the LinkpointBase xcframework
  is wired in.
- No log call-site migration (D-DIAG-7): zero `print(` in this
  tree, so there was nothing to re-route; call sites adopt
  `MacLog.i/w/e` as they are written.

## Verification

- Test vectors:
  `hidden_files/test-vectors/cycle34-macos-diagnostics-vectors.py`
  — **79/79 checks pass**: Part A redactor vectors (the two
  patterns extracted verbatim from `Diagnostics.swift` and
  compared unescaped against the core's `ReportRedactor.kt`,
  incl. the quoted-value form, auth headers, secret-key maps);
  Part B schema field-for-field vs core + JSON round-trip; Part C
  buffer wrap (300/200); Part D reporter shape pins + stub leg
  (loopback `/report`: 200 drops all three, 500 keeps queued,
  restore dedupes by id); Part E store write/load/reconcile +
  hostile-id sanitisation; Part F crash-handler install + chain
  ordering; Part G settings + app-wiring pins; Part H
  entitlements unchanged; Part I OpenSim HTTP 404. Two harness
  fixes during the run, both in the vectors script, not faked:
  the A0a/A0c pattern comparison now unescapes the Kotlin
  literals properly (the first version had a vacuous `or True`),
  and the balance scanner learned Swift raw strings (`#"..."#`)
  — the source was right in both cases.
- Balance + pbxproj:
  `hidden_files/test-vectors/cycle34-macos-check.py` —
  60 Swift files, 0 errors; 142/142 unique ids, 0 duplicated, 0
  dangling, 0 unreferenced; 120 Sources entries == files on disk.
- Cycle-30 regression: 301/302 — the 1 failure is the stale
  P25 file-count pin (expects 52 Swift files, the tree now has
  60: 57 at cycle 33 + these 3); every substantive check passes.
  The count pin is harness staleness, not a regression.
- Local OpenSim answering (HTTP 404 = grid listening). Disk 53 GB
  free at push time (BELOW the 55 GB floor; no downloads by this
  cycle — source-only, ~60 KB).

## Push

- Code commit: local `8bbf5c7`, tree `ffa01966`, remote
  `429d46b5ee1773b677dfd189b0061c5f531b5373` (tree `ffa01966`
  == local tree, parent `0e4fc43c` — remote head re-read into a
  variable immediately before pushing, remote tree verified
  == local parent tree `3e2a000b` before pushing; the
  api_push ref-create 422'd "Reference already exists" as
  expected for an existing branch, PATCHed the ref (200);
  head + tree + the `Diagnostics.swift` blob sha `05170e91`
  re-verified after).
- Record commit (this note + spec + README): local `78acc44`,
  tree `1af2a08e`, remote
  `2bc0afe6d84caf0ea5eb9f26e6893de81ac761b1`.
- Fill-in commit (record-commit shas): local (sha below),
  remote (sha below).

## PENDING (honest, not faked)

First Xcode build (O-DIAG-1 pins: the `os.Logger` call shape,
`CommandGroup(after: .help)` placement, @StateObject + custom
`init()` in `LinkpointApp`, `signal()` / `SIG_DFL` / `SIG_IGN`
Swift overlay spellings, `NSSetUncaughtExceptionHandler`
closure type, URLSession POST + `HTTPURLResponse` cast,
sorted-keys JSON, transport protocol conformance); the live leg
vs the real collector once the Vercel function deploys
(Joe-gated — the function deploy itself is a queued follow-up);
framework delegation when the xcframework is wired in
(O-DIAG-3); the session-context feed on login (O-DIAG-4).
Apple-side status UNVERIFIED-ON-APPLE.
