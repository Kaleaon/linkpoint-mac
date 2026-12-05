# Automated bug / log reporting — macOS shell (mirror cycle 34)

**Date:** 2026-12-01
**Target:** Joe's Dec 1, 2026 order — automated bug/log reporting on
every format, sent to Tinker immediately.
**Core:** LANDED in linkpoint-base remote main `f251ca87`
(current main head, verified this cycle via the GitHub API:
all four diagnostics blobs at
`src/commonMain/kotlin/app/linkpoint/core/diagnostics/` match
the staged copy blob-for-blob — LogBuffer `4f8844fe…`,
BugReport `616fe5de…`, ReportRedactor `45d6ad58…`,
DiagnosticsReporter `fd98df51…`). Cycle 34 quoted
`1acf07fd` / local `9ab9dd4` for the same content; re-anchored
cycle 64.
**Spec:** Android-goal
`hidden_files/bug-reporting-spec.md` (read in full first).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`.
**Result:** LANDED — see `docs/MIRROR-CYCLE-34.md`.

This doc is the macOS parity spec: what the core surface is, how
the macOS shell mirrors it in macOS parameters (translation, never
an iOS copy), and what is still open. The iOS leg is a separate
repo/subagent; nothing here is iOS code.

## §1 What the core package is (read-only reference)

`app.linkpoint.core.diagnostics` at base `f251ca87` (remote main
head; real path
`src/commonMain/kotlin/app/linkpoint/core/diagnostics/`),
four files, all read-only from this cycle (base-seed NOT
touched — U-67 in flight there, Session 2 flag blocks
base-seed ops):

| Core file | What it is | Pins |
|---|---|---|
| `LogBuffer.kt` | 300-line ring (`CAPACITY` :42), tail 200 (`TAIL_LINES` :43), atomicfu lock; `LpLog.i/w/e(tag, msg)` (:52-58) | `LogBuffer.kt:21`, `:42-43`, `:52-58` |
| `BugReport.kt` | Schema v1: `schema` (=1), `id`, `epochMs`, `platform`, `appVersion`, `kind` (CRASH/ERROR/MANUAL), `title`, `detail`, `logTail`, `context` | `BugReport.kt:21-36` |
| `ReportRedactor.kt` | Strips password/token/secret assignments, `Authorization:` headers, SL session/secure-session ids — incl. the quoted-value form `api_key "…"` (Dec 1 fix) | `ReportRedactor.kt:21-27`, `:29-31`, `:37-38` |
| `DiagnosticsReporter.kt` | `capture()` synchronous non-suspending → pending queue → id (:56-88); `flush()` POSTs JSON, drops only on 2xx (:111-129); `pendingJson()` / `restorePending()` (:92-108); default endpoint `https://linkpoint-reports.vercel.app/report` (:136); `TITLE_MAX` 300, `DETAIL_MAX` 24_000, `FLUSH_TIMEOUT_MS` 10_000 (:137-139) | `DiagnosticsReporter.kt:33`, `:56`, `:89`, `:92`, `:95`, `:111`, `:136-139` |

## §2 Surface table — core → macOS shell

| Core surface | macOS mirror | File |
|---|---|---|
| `LogBuffer` (300 / tail 200) | `MacLogBuffer` (NSLock, same capacities) | `Linkpoint/Diagnostics.swift` |
| `LpLog.i/w/e` | `MacLog.i/w/e` — same `"I/<tag>: <message>"` line format, ALSO mirrored to `os.Logger` (subsystem `com.linkpoint.mac`) | `Linkpoint/Diagnostics.swift` |
| `BugReport` schema v1 | `MacBugReport` — field-for-field, same JSON keys, `platform` `"macos"`, `schema` 1; `MacBugReportJson.encode/decode` | `Linkpoint/Diagnostics.swift` |
| `ReportRedactor` | `MacReportRedactor` — the core's two regexes verbatim (incl. the quoted-value separator), `redact` / `redactLines` / `redactMap` | `Linkpoint/Diagnostics.swift` |
| `DiagnosticsReporter` (`Http` seam) | `MacDiagnosticsReporter` — `capture` synchronous → id, `flush` async, `pendingJson` / `restorePending`, `setContext` / `clearContext`, same constants; transport seam is `MacReportTransport` (URLSession in production) | `Linkpoint/Diagnostics.swift` |
| Shell: persist queue | `MacBugReportStore` — `bug-reports/` in Application Support (`~/Library/Application Support/Linkpoint/bug-reports/`), one `<id>.json` per report, atomic write on capture, reload at launch, reconcile after flush | `Linkpoint/Diagnostics.swift` |
| Shell: uncaught-exception capture | `MacDiagnosticsCrashHandler` — `NSSetUncaughtExceptionHandler` + signal handlers (SIGSEGV/SIGBUS/SIGABRT/SIGILL/SIGFPE/SIGTRAP), capture synchronously, persist, chain to previous handler / default behaviour | `Linkpoint/DiagnosticsCrashHandler.swift` |
| Shell: settings | `DiagnosticsSettingsStore` (UserDefaults, LOD precedent) + `DiagnosticsSettingsView` — toggle default ON + endpoint override + queued count + MANUAL button with optional note | `Linkpoint/DiagnosticsSettings.swift` |
| Shell: app wiring | `MacDiagnosticsCenter.shared` at app level; handler installed in `LinkpointApp.init`; flush at launch (`.task`) + after login (`onChange` of session, login only); Help menu "Send Bug Report Now…" (`CommandGroup(after: .help)`, ⇧⌘B); Settings BUG REPORTS pane (11th) | `Linkpoint/LinkpointApp.swift` |

## §3 Decisions (D-DIAG-1…)

- **D-DIAG-1 — Swift mirror, not framework delegation (yet).**
  The shell does NOT link the base framework yet (`Frameworks/`
  holds only a README; no xcframework is wired in), so the shell
  HOLDS the surface itself in Swift. When the framework lands,
  the shell pieces delegate to the core and these files shrink to
  the macOS-only seams (crash handler, store, settings pane).
- **D-DIAG-2 — Capture always queues, even with auto-send OFF.**
  The toggle gates the automatic FLUSH, not the capture: evidence
  is never dropped by a setting. A MANUAL send bypasses the toggle
  because the user explicitly asked.
- **D-DIAG-3 — No entitlement change.** `bug-reports/` lives in
  the sandboxed container's Application Support (allowed without
  an entitlement) and the POST is covered by the existing
  `com.apple.security.network.client`. `Linkpoint.entitlements`
  is UNCHANGED — no entitlement was added, none was needed.
  Recorded honestly here, not silently widened.
- **D-DIAG-4 — Center is NOT @MainActor, by design.** The crash
  handler must call `captureSync` synchronously from whatever
  thread dies; a @MainActor center would make that a compile-time
  isolation error. The reporter + store are lock-guarded /
  synchronous, so the center is thread-safe as written; the two
  @Published properties are written only through main-queue
  helpers.
- **D-DIAG-5 — Signal handlers are honest about their limit.**
  A Swift signal handler cannot be fully async-signal-safe — if
  the crash is inside the allocator or the lock itself, the
  report may not land. The capture path is kept to lock-guarded
  memory ops + one atomic file write; the limit is recorded in
  the handler file, not hidden. The NSException path (the common
  app-crash path) has no such caveat.
- **D-DIAG-6 — Report ids are sanitised for filenames.** The
  store maps any character outside `[A-Za-z0-9._-]` to `_`, so a
  hostile or malformed id can never escape `bug-reports/` via
  `../`.
- **D-DIAG-7 — The shell's log call sites ARE migrated
  (corrected cycle 64).** Cycle 34 claimed "no log call sites
  to migrate" because it counted only `print(` (zero in the
  tree). That was wrong: 23 `NSLog` error/warning sites existed
  — 18 settings-save failures, 3 dropped remap entries, 2
  haptics failures — and none reached the report buffer, which
  is exactly the Nov 30 lesson this spec exists to fix. Cycle
  64 routed all 23 through `MacLog` (D-DIAG-11); zero `NSLog(`
  / `print(` remain. `MacLog` mirrors every line to `os.Logger`
  too, so platform logging is preserved, not replaced.
- **D-DIAG-11 — NSLog → MacLog mapping (cycle 64).** Save
  failures and haptics failures become `MacLog.e(tag, message,
  error: error)` (the `Error` overload, so the error text lands
  in the buffer); dropped remap entries become `MacLog.w(
  "remap", …)`. Tags are the feature's short name (`camera`,
  `cmdline`, `director`, `gamecontrol`, `language`,
  `accessibility`, `appearance`, `macro`, `motion`,
  `omnifilter`, `recording`, `rendermode`, `textmode`,
  `viewermode`, `voice`, `remap`). No message text changed
  meaning — only the sink changed, from NSLog-only to
  buffer + `os.Logger`. File paths in messages are app-owned
  settings paths, never credentials (the redactor strips
  secret-shaped assignments anyway).
- **D-DIAG-8 — `sortedKeys` JSON.** Reports are encoded with
  sorted keys so one report file diffs cleanly against another;
  the collector parses by key, not order, so this is wire-safe.
- **D-DIAG-9 — Endpoint override is per-machine UserDefaults,**
  like the LOD settings (the O-LOD-UI-4 class: per-machine vs
  per-account undecided; the store is the one seam that moves).
- **D-DIAG-10 — Help-menu send has no note field.** The note
  lives in the Settings pane; the Help menu button is the quick
  path and sends with no note. Both are the same MANUAL kind.

## §4 Transport honesty

- Default endpoint: `https://linkpoint-reports.vercel.app/report`
  (bare URL, no secrets — the bot token lives only in the
  function's server-side env).
- The Vercel function is NOT deployed yet (team-scope 403,
  awaiting Joe's reconnect decision). NO live leg can complete
  this cycle: reports queue on-device in `bug-reports/` and
  flush retries at launch/login. Capture and queue work from day
  one; delivery starts the day the endpoint deploys.
- The local stub `~/workspace/linkpoint-reports/collector.py`
  is loopback-only for verification legs: the vectors script
  drives the same POST shape (one BugReport JSON to `/report`,
  2xx = accepted, 5xx = stays queued) against a loopback stub
  server and asserts the queue behaviour — the wire contract,
  not a Swift runtime (no swiftc on this VM).
- "Immediately" = immediate send attempt on capture + flush on
  launch/login, not a guarantee against a dead network (spec).

## §5 Test vectors

`hidden_files/test-vectors/cycle34-macos-diagnostics-vectors.py`
(Apple goal) — Parts A–H (see the script header for the count):
redactor vectors incl. the quoted-value form, schema
field-for-field vs core, buffer wrap (300/200), reporter
capture/flush shape incl. failure-keeps-queued + restore
round-trip against a loopback stub, store write/load/reconcile,
crash-handler install + chain pins, settings + app-wiring pins,
entitlements-unchanged. Balance + pbxproj:
`hidden_files/test-vectors/cycle34-macos-check.py` (same logic
as cycle 33's).

Cycle 64 adds
`hidden_files/test-vectors/cycle64-macos-diagnostics-nslog-vectors.py`:
zero `NSLog(` / `print(` in the tree; all 23 migrated sites
pinned by file + tag + message; every error site passes
`error: error` (the `Error` overload); core blob SHAs at base
`f251ca87` recorded; `Diagnostics.swift` header re-anchored.

## §6 Open items (O-DIAG-1…)

- **O-DIAG-1 — FIRST XCODE BUILD pins:** the `MacLog` `os.Logger`
  call shape (`Logger(subsystem:category:).log(level:message:)`),
  `CommandGroup(after: .help)` placement, `@StateObject` +
  custom `init()` in `LinkpointApp` (handler install + `MacLog.i`
  in init), `signal()` / `SIG_DFL` / `SIG_IGN` Swift overlay
  spellings, `NSSetUncaughtExceptionHandler` closure type,
  `URLSession.shared.data(for:)` + `HTTPURLResponse` cast,
  `JSONEncoder` sorted-keys output, `MacReportTransport`
  protocol + `MacURLSessionTransport` conformance.
- **O-DIAG-2 — Live leg (Joe-gated):** one MANUAL report to the
  real collector once the Vercel function deploys, confirmed in
  the inbox. Until then, queued-on-device is the honest state.
- **O-DIAG-3 — Framework delegation (D-DIAG-1):** when the
  LinkpointBase xcframework is wired in, delegate `MacLogBuffer` /
  `MacBugReport` / `MacReportRedactor` / `MacDiagnosticsReporter`
  to the core and delete the Swift duplicates — the shell files
  then hold only the crash handler, the store, and the pane.
- **O-DIAG-4 — Session context feed:** the session cycle calls
  `center.setContext` (grid / region / avatar name) on login;
  today the flush-after-login hook is wired but no context is
  set (no live session exists yet).
- **O-DIAG-5 — Log adoption (partially closed cycle 64):**
  all 23 pre-existing `NSLog` sites now route through
  `MacLog.i/w/e` (D-DIAG-11); new call sites adopt `MacLog`
  as they are written, and a sweep that re-routes any future
  `NSLog(` / `print(` call site belongs to the session that
  adds it.
- **O-DIAG-6 — Vercel deploy:** the ingest function itself
  (`~/workspace/linkpoint-reports/api/report.js`) is a queued
  follow-up, not this cycle's work. Do NOT attempt it here.

## §7 macOS parameters (what makes this a translation)

- Multi-window desktop app: the Settings pane is a pane of the
  menu-bar Settings window (⌘,), keyboard-first Tab order,
  Return commits / sends, Escape closes (standard macOS).
- Menu bar: the Help menu carries the MANUAL button (⇧⌘B) —
  iOS has no menu bar; this surface does not exist there.
- Application Support, not filesDir: `bug-reports/` under the
  sandboxed container's Application Support (D-DIAG-3).
- NSException + Unix signals in Swift, chained to the previous
  handlers (D-DIAG-5) — the macOS crash-capture shape.
- No touch targets, no safe areas, no sheets — a resizable
  desktop window pane.

## Cycle 73 — AutoBugReporter surface mirror (from the Studio landing)

The Studio landing on Android remote main `cb2c91d2` (Dec 2, 2026,
12:14 CST; tree `89e769aa`) contains the Android shell's automatic
reporter: `AutoBugReporter.kt` (blob `b25450bfae63f2da9d38c3f7c41ab2659e9c5f63`)
+ `BugReportModels.kt` (blob `5223db02081ccc0e410a4684e1fa1e23902dac81`).
This leg lands its macOS mirror as
`Linkpoint/MacAutoBugReporter.swift` — the surface macOS did not
yet have: breadcrumbs (60), SHA-256 fingerprint dedup, Filament
material-compile records, the pending-crash prompt, the endpoint
rule, share/copy payloads, and the Android report schema itself
(`MacAutoBugReport`), field for field, with macOS values
(`macOSVersion`, `arch`, platform "macos").

NOT a second reporter: persistence + upload stay the ONE existing
implementation (`MacDiagnosticsCenter` / `MacBugReportStore` /
`MacDiagnosticsReporter`, base schema v1). This reporter adapts
onto it — each capture also hands the event to the center as a
base-v1 report. The Android-schema JSON is never posted.

DIVERGENCES (recorded, not hidden):

1. **Two schemas, not one.** The Android `BugReport` is a richer,
   different schema from base v1 (fingerprint, occurrenceCount,
   6-value severity, materialStatuses, breadcrumbs, telemetryLines,
   userNotes, status, reviewed, filament/device/ABI fields vs
   base v1's schema/id/epochMs/platform/appVersion/kind/title/
   detail/logTail/context). macOS keeps both: base v1 on disk +
   upload, Android schema in memory + share payload. Whether the
   Vercel ingest accepts the Android schema is UNVERIFIED — the
   ingest was written against base schema v1 (O-DIAG-6 owns the
   deploy).
2. **Two redactors, not one.** The Android sanitizer is wider
   than the staged base `ReportRedactor` (2 regexes): it adds
   mfa_hash/mfa_token/pass/cookie/circuit_code keys, a standalone
   Bearer rule, email addresses, URL credentials, and non-loopback
   IPv4. `MacAutoBugReportSanitizer` mirrors Android's five;
   `MacReportRedactor` still mirrors base's two. Both run before
   anything leaves the device; do not "unify" without re-checking
   both call sites.
3. **Fingerprint frame format.** The trunk takes the top 5 stack
   lines starting with "at "; Swift traces
   (`Thread.callStackSymbols`) have no "at " prefix, so on macOS
   the fingerprint usually falls back to the title — the trunk's
   own fallback, same algorithm.
4. **Previous-run exit inspection: NOT available on macOS.**
   Android reads `getHistoricalProcessExitReasons` (native crash
   / ANR / low-memory from the previous run). macOS has no such
   API. The live macOS path is the crash-time signal handler
   (`DiagnosticsCrashHandler.swift`); inspecting
   `~/Library/Logs/DiagnosticReports/` `.ips` files is SPEC ONLY
   (no parser this leg). `MacAutoBugReporter
   .previousRunInspectionAvailable` is `false`.
5. **Material records start empty.** No macOS material compiler
   publishes records yet; `recordMaterialCompile` is the hook
   the compiler lands onto. A failed compile captures a
   RENDERER_ERROR, as on the trunk.
6. **Share shape is macOS:** Markdown file
   (`linkpoint-bug-<fingerprint>.md`) for NSSharingService / the
   save panel + the same Markdown for NSPasteboard — no
   FileProvider share sheet. Presentation lives in the Settings /
   Help-menu view; the reporter produces the payload.

Entitlements UNCHANGED by this file (endpoint POST covered by
the existing `com.apple.security.network.client`). No iOS code
was read or copied; written from the trunk semantics directly.

## Cycle 84 — PR #20 post-crash GitHub popup (from the Android merge)

Android PR #20 (merge `474f28cf`, Dec 2, 2026, 20:29 CST)
closes the gap cycle 73 left open: the pending-crash prompt
was in-memory only, so it could never appear after a relaunch.
This leg lands the macOS delta in `docs/DIAGNOSTICS-POPUP-MACOS.md`
(full parity spec — delta, decision matrix, divergences
D-84-1–D-84-7, open items O84-1–O84-4, base follow-ups
BF-84-1–BF-84-4):

- The unacknowledged-crash id lives in a FILE
  (`bug-reports/unacknowledged-crash-id`, written atomically
  in the same `captureSync` call that persists a CRASH report),
  not UserDefaults — macOS has no synchronous UserDefaults
  flush a dying process can rely on. Its presence IS the
  review state; on launch the reporter rebuilds the pending
  crash from the base-v1 store (rebuilt reports carry the
  base-v1 id as their own `id`, D-84-4).
- The popup is a sheet on the main window group (login AND
  in-session, the trunk `Root.kt` equivalent), gated by the
  pure `MacLoginCrashPromptLogic.shouldShowPostCrashPopup`
  (crash severity, not reviewed, not dismissed/sent, login
  not working, MFA sheet not open — D-84-3). No banner
  (D-84-6); the login form gains a "Send bug report" button
  opening the Settings BUG REPORTS pane (D-84-5).
- GitHub Send opens a pre-filled `Kaleaon/linkpoint-mac`
  issue (own repo, not the trunk's), clipboard first; SENT
  only on a successful browser open — a failed open leaves
  the report PENDING and the popup up (D-84-1), and dismiss
  clears the id file without deleting the queued report
  (D-84-2). The builder truncates (6,500-char encoded budget)
  and the sanitizer is hardened to the trunk's (cap URLs,
  query secrets, XML/LLSD secrets, tokens, email; stack cap
  64k).
- Review fix RF-84-1 (this cycle): `Thread.current.name` is
  `String?` — three cycle-73 call sites fixed to `?? ""`.

Previous-run exit inspection is STILL unavailable on macOS
(D-84-7, carried from cycle 73); the live path remains the
crash-time signal handler. First Xcode build (O84-1) and the
live crash leg (O84-2, Joe-gated) are still pending.

## Cycle 176 — context gate: never auto-upload without a real app context (Android `98b61e9e`)

- **Target:** Android remote `98b61e9e` — `fix(diagnostics):
  never auto-upload bug reports without an Android context`
  (parent exactly `76a562ab`, 2 files). Verified against the
  remote files via the Contents API at that ref, not briefed:
  `shouldAutoUpload()` = `context != null &&
  autoUploadEnabled && isValidEndpoint && appKey.isNotBlank()`,
  gating 4 automatic sites (init launch flush, historical-exit
  tail flush, both `persistAndPublish` capture flushes);
  explicit flushes (`uploadPendingReportsNow`,
  `onLoginCompleted`, `onConnectivityRestored`) untouched;
  regression test `noAndroidContextNeverAutoUploads`
  (context-less reporter + default prefs + local counting
  server: 0 requests on capture, 1 sent on explicit flush).
- **The macOS leak, same class:** `sendBugReports` defaults
  ON (Joe's order, §Shell duties 5) and the center's
  `capture()` auto-flushes — so any harness constructing a
  `MacDiagnosticsCenter` / `MacAutoBugReporter` and capturing
  would have POSTed synthetic reports to the production ingest
  (`https://linkpoint-reports.vercel.app/report`, bare URL, no
  key). No macOS test target exists yet, so no test was
  leaking today — the gate lands before one can.
- **The gate (D-176-1):** `MacDiagnosticsCenter.shouldAutoUpload()`
  = `hasRealAppContext() && settings.sendBugReports`, checked
  in `flushIfEnabled()` — the single funnel for every automatic
  flush (launch `.task`, login `onChange`, `capture()`,
  `MacAutoBugReporter.uploadPendingReports()`). `hasRealAppContext()`
  = bundle identifier present AND not under XCTest
  (`NSClassFromString("XCTestCase")`) AND not a SwiftUI preview
  (`XCODE_RUNNING_FOR_PREVIEWS`) — the bundle check alone is
  NOT enough, because a test host's `Bundle.main` is the host
  app. Parameters exist so the decision table is pinnable by
  vectors; production calls use the live defaults.
- **Explicit flushes untouched (D-176-2):** `flush()`,
  `sendManual`, `uploadReportNow` bypass `flushIfEnabled()`
  entirely — a manual send works from any context, exactly as
  on Android. The crash path (`captureSync`) never flushed
  and still doesn't. Capture still persists when the gate
  blocks — evidence is never dropped by a missing context.
- **Login-flush note (D-176-3):** Android leaves
  `onLoginCompleted` ungated because login implies a real
  context; macOS funnels the login flush through the same
  gate, which passes in the real app — production behaviour
  is identical, and the gate only bites where no real login
  can happen (a harness or a preview).
- **What macOS does NOT mirror:** the endpoint-validity and
  app-key terms. Endpoint validity is already enforced
  downstream in `MacDiagnosticsReporter.flush` (invalid URL
  breaks the flush); macOS has no app key — the ingest is a
  bare public URL, so there is no key term. The historical-exit
  tail flush has no macOS analogue (`previousRunInspectionAvailable`
  is false — no `getHistoricalProcessExitReasons` on macOS);
  the launch flush covers the relaunched queue instead.
- **Regression test (D-176-4):** no XCTest target exists in
  the macOS project, so the Android regression test has no
  runnable home yet — its exact shape is specified here for
  the day a target lands (name
  `noAppContextNeverAutoUploads`: center built on a temp
  store dir + default settings + a local counting server as
  the endpoint override; `capture()` → 0 requests after a
  settle delay; explicit `flush()` → 1 sent). Until then the
  behaviour is pinned by vectors (truth table over
  bundle-id × test-host × preview × toggle, 16 combos) run
  from /tmp — see `docs/MIRROR-CYCLE-176.md`. Adding a test
  target by hand-editing the pbxproj without Xcode to verify
  it is out of scope for this leg; the mac loop owns it.
- **Status:** gate landed this cycle; Apple proof pending (no
  Xcode on this VM — no compile, no test run here). No
  entitlement change; no new type; no `MacVec3`/`MacQuat`
  touch.
