# Post-crash "Send bug report" popup — macOS parity spec (mirror cycle 84, PR #20)

Cycle 84, 2026-12-02 ~20:40–21:30 CST. Target: Android PR #20
("feat(diagnostics): add post-crash GitHub 'Send bug report' popup
on LoginScreen"), merged on Linkpoint-Android main as
`474f28cf8bf8b2d7f3ad2e35f20d81b4ebbe272a` (first parent
`d24b2cb3`, second parent `9e4790be`, merged 2026-12-02T02:29:01Z
= 20:29:01 CST). The merge diff vs first parent was verified
via the GitHub API (compare endpoint, merge base = `d24b2cb3`):
9 files. RESTRICTION (s287): PR #6's merge `9d206282` is a
FLAGGED fetch — Joe's go-ahead to process it is still pending.
This cycle mirrors ONLY the PR #20 branch changes; no PR #6
content was fetched, checked out, built, or mirrored.

## What already existed on macOS (the delta is small)

The cycle-73 leg (`docs/DIAGNOSTICS-MACOS.md`, cycle-73
section) already landed the `AutoBugReporter` surface mirror
(`Linkpoint/MacAutoBugReporter.swift`): the Android report
schema (`MacAutoBugReport`), the sanitizer, the fingerprint,
breadcrumbs (60), material records, `captureException` /
`captureEvent`, `markReviewed` / `deleteReport` / `clearAll`,
the in-memory `pendingCrashPrompt`, and the share/copy
payloads — plus the base-v1 center / store / reporter
(`Diagnostics.swift`, cycle 34/64) with crash capture via
`NSException` + signal handlers (`DiagnosticsCrashHandler.swift`)
and the Settings BUG REPORTS pane
(`DiagnosticsSettings.swift`). This cycle mirrors ONLY the
PR #20 DELTA on top of that:

1. **The prompt survives a relaunch.** Cycle 73's prompt was
   in-memory only: the crashed process died with its report
   list, so the popup could never appear on the next launch.
   PR #20 fixes exactly that on Android (synchronous
   `SharedPreferences.commit()` of `bug_unacknowledged_crash_id`
   + `loadFromDisk` re-selecting the pending crash). The macOS
   translation: the center's store gains an
   `unacknowledged-crash-id` file, written atomically in the
   same `captureSync` call that persists a CRASH report, and
   `MacAutoBugReporter.init` rebuilds the pending prompt from
   the id file + the base-v1 report JSON. (`MacBugReportStore`,
   `MacDiagnosticsCenter.captureSync`.)
2. **`dismissCrashPrompt` / `reopenCrashPrompt`.** PR #20's
   new reporter methods. Dismiss marks ALL unacknowledged
   crashes reviewed/dismissed and clears the id file — the
   popup never reappears for that crash. Reopen restores a
   dismissed report to PENDING + unreviewed and rewrites the
   id file. (`MacAutoBugReporter`.)
3. **The GitHub Send flow.** PR #20's new core
   `GitHubBugReportBuilder` (in `BugReportModels.kt`) +
   `sendBugReportToGitHub` / `createAndSendManualBugReportToGitHub`.
   The macOS builder is `Linkpoint/MacGitHubBugReportBuilder.swift`
   (pure: sanitize → render → RFC 3986-encode → truncate to a
   6,500-char encoded budget). The issue targets
   `Kaleaon/linkpoint-mac` — THIS repo, never
   `Kaleaon/Linkpoint-Android` (the trunk's target). No token,
   no API call: a plain browser open of the pre-filled
   `issues/new` URL, with the full Markdown on the clipboard
   first.
4. **The login-screen popup.** PR #20's `CrashDetectedDialog`
   (retitled "Previous Crash Detected") + the pure
   `LoginCrashPromptLogic` + the login form's "Send bug report"
   button + the `Root.kt` mount when not DISCONNECTED. The
   macOS popup is `Linkpoint/MacCrashReportPopup.swift` — a
   sheet on the login window (MFA-sheet precedent), mounted
   once at the app level so it shows on login AND in-session.
   The login form's button opens the Settings window's BUG
   REPORTS pane (`showSettingsWindow:`); there is no
   diagnostics overlay on macOS to open instead.
5. **Sanitizer hardening.** PR #20's core hardening
   (capability URLs, URL query secrets, XML-RPC/LLSD secrets,
   JSON/quoted secrets, `Basic` auth, whole-report
   `sanitizeReport`, 64 k stack cap) is mirrored into
   `MacAutoBugReportSanitizer` + the formatter (sanitize at
   format time too, so a report rebuilt from disk is never
   shown or sent unsanitized). Review fix RF-84-2 (this
   cycle, caught by the vectors): the `secretParamPattern`
   as first written spliced `secretKeys` without the
   capturing-group parens the trunk wraps it in, so the
   pattern was paren-unbalanced and never compiled —
   `replacingSecretParams` silently returned its input and
   no `key=value` secret was redacted. Fixed with the
   trunk's exact grouping; verified by the rebuilt pattern
   compiling with 4 groups. Known trunk-faithful
   limitation: a `bearer=Bearer <token>` construction is
   shadowed — `secretParam` runs before `bearerBasic` on the
   trunk too and eats the word `Bearer`, orphaning the
   token; the bearer rule covers bare `Bearer <token>`
   headers, which is what it is for.

## The trunk-core half (base follow-up, NOT landed here)

PR #20's `core/.../BugReportModels.kt` delta (+374/−72) is
trunk-core code: `GitHubBugReportBuilder`,
`GitHubIssuePayload`, `sanitizeReport`, the hardened
sanitizer, format-time sanitization. It belongs in
linkpoint-base commonMain as a base follow-up (BF-84-1) —
the macOS shell mirrors it in Swift this cycle and records
the core half for the base sessions. Do NOT touch
base-seed: U-67 is in flight there and the Windows-loop
Session 2 flag still blocks base-seed ops.

## macOS parameters (translation, never a copy)

- **Persistence:** `bug-reports/` under Application Support
  (`~/Library/Application Support/Linkpoint/bug-reports/`),
  one `<id>.json` per base-v1 report + the
  `unacknowledged-crash-id` file. No new entitlement: the
  container's Application Support needs none, and the
  browser open / clipboard need none.
- **Crash capture:** unchanged — `NSException` + the fatal
  signals (SIGSEGV/SIGBUS/SIGABRT/SIGILL/SIGFPE/SIGTRAP),
  chained to the previous handlers. The id file is written
  inside `captureSync`, i.e. in the same synchronous call as
  the report file — the same durability class.
- **Popup:** a sheet, 520 pt wide, keyboard-first (Tab
  order is visual, Return sends, Escape dismisses as "Not
  now"). Notes field, show/hide sanitized stack trace,
  truncation notice, Send (primary) / Share / Upload / Copy
  Markdown / Not now. No touch targets, no safe areas.
- **GitHub send:** clipboard first, then `NSWorkspace.open`.
  A failed browser open leaves the report PENDING and the
  popup up (deliberate macOS deviation — see below); the
  user can retry or file manually from the clipboard.
- **Manual send:** the Settings BUG REPORTS pane keeps its
  Vercel "Send bug report now" (to Tinker) AND gains "Send
  bug report via GitHub" (the reporter's manual flow).
- **Context:** the reporter’s `contextProvider` is pointed
  at the live login + theme by the app (connection state +
  layout pack / palette); the region stays "—" until the
  session cycle attaches a live ViewerSession.

## What is attached / redacted (the GitHub payload)

Attached (sanitized): severity, fingerprint, occurrence
count, timestamp, title, exception class + thread, app
version + Filament version, device model, macOS version +
arch, connection state, region, theme (layout pack /
palette), user notes, message, stack trace (truncated to
fit the 6,500-char URL budget; the clipboard holds the
full trace), material compile records, breadcrumbs (last
10 in the issue body), telemetry lines (in the full
Markdown only).

Redacted (PR #20 hardened set, mirrored): capability URLs
(`/cap/…`, `/caps/…`, `/CAPS/…`) → `[REDACTED_CAP_URL]`;
URL query secrets (`?session_id=…`, `&token=…`, …);
XML-RPC / LLSD secret elements (`<name>passwd</name>…`,
`<key>session_id</key>…`); JSON/quoted secrets
(`"password": "…"`, `"secure_session_id": "…"`);
`password` / `passwd` / `pwd` / `passphrase` / `token` /
`secret` / `api_key` / `session_id` / `circuit_code` /
`seed_capability` / `cap_url` / `mfa_hash` key assignments
(including the bare words `pass`, `authorization`,
`bearer`, `cookie`, `set-cookie`, `id0`); `Bearer` /
`Basic` credentials; email addresses; URL-embedded
credentials (`https://user:pass@…`); non-loopback IPv4
(`127.0.0.1` and `0.0.0.0` stay readable). Credentials
and session keys NEVER leave the machine unredacted: the
report is sanitized at build time, again at format time,
and the GitHub payload is built from the sanitized report
only. The trunk's test asserts the raw disk JSON contains
no secret, cap UUID, session token, or email — the macOS
vectors (Part L) assert the same over the Python mirror of
the sanitizer.

## Persistence keys

- `unacknowledged-crash-id` — a file in `bug-reports/`,
  one base-v1 report id. Written synchronously on every
  CRASH capture (`captureSync`); cleared on dismiss, on a
  successful GitHub send, on `clearAll`, and when the
  pending prompt is replaced by another crash. Its presence
  is the review state.
- No `UserDefaults` key: macOS has no synchronous
  `UserDefaults` flush a dying process can rely on, so the
  id lives in a file next to the report it names (atomic
  write, same call as the report file).
- The reporter's in-memory reports carry `baseReportId`
  (the base-v1 id of their on-disk copy) so the id file
  can name the right report. Rebuilt reports (from disk)
  carry the base id as their own `id`.

## Dismiss / never-show / send success / failure

- **Dismiss ("Not now", Escape, sheet dismissal):** the
  report + all unacknowledged crashes are marked reviewed
  + DISMISSED (in memory), the id file is cleared, the
  popup never reappears for that crash — including on the
  next launch. The queued base-v1 report is NOT deleted:
  prompt dismissal is about the popup, not the evidence —
  it still flushes to Tinker on the next flush (the same
  rule as the settings toggle).
- **Never-show:** there is no separate never-show toggle —
  dismiss IS never-show for that crash (the id file is the
  only trigger). A NEW crash writes a new id and prompts
  again, as on the trunk.
- **Send success:** browser opens → the report is marked
  SENT + reviewed, the id file is cleared, the popup
  closes and never reappears for that crash. The full
  Markdown is on the clipboard either way.
- **Send failure (browser did not open):** the report
  stays PENDING, the popup stays up, and the popup says
  the full report is on the clipboard with the manual
  filing URL. Retry or dismiss from there. (Deliberate
  macOS deviation from the trunk, which marks SENT on
  launch-attempt because its share-sheet fallback fires —
  macOS has no automatic fallback from the reporter, so
  claiming SENT would be false.)
- **Upload (Vercel ingest):** flushes the whole queue;
  the ingest is NOT deployed yet, so it queues on-device
  and the popup dismisses (the trunk's behaviour). Nothing
  here fakes a delivery.
- **Share:** the Markdown file via `NSSharingServicePicker`
  (anchored to the key window), then dismiss. **Copy
  Markdown:** clipboard, then dismiss.

## Decision matrix (LoginCrashPromptLogic, mirrored)

`shouldShowPostCrashPopup(pendingCrash, isLoginWorking,
isOverlayOpen)` is true only when ALL hold: a pending
crash exists; the login is NOT working; no overlay is open
(the MFA sheet on macOS); the severity is FATAL_CRASH or
NATIVE_OR_ANR; the report is not reviewed; its status is
neither DISMISSED nor SENT. Non-fatal errors never
trigger the popup. A dismissed or sent crash never
reappears — including on the next launch, because the id
file is gone.

## Divergences (recorded, not hidden)

- **D-84-1 — Failed browser open leaves the report
  PENDING** (see "Send failure" above). Trunk marks SENT
  on launch-attempt; macOS does not, because there is no
  automatic share fallback. The popup explains the
  clipboard path.
- **D-84-2 — Dismiss does not delete the queued report.**
  The trunk's dismiss also only marks the report (its file
  stays on disk until the reporter deletes it); on macOS
  the base-v1 file stays queued and flushes to Tinker.
  Prompt dismissal ≠ evidence deletion, on both.
- **D-84-3 — "Overlay open" covers the MFA sheet only.**
  The payment / SLurl sheets are session-state; if one is
  up while the crash sheet tries to present, SwiftUI shows
  the inner sheet and this binding re-evaluates on the next
  render. Open item O84-3 (below).
- **D-84-4 — Rebuilt reports carry the base-v1 id as
  their own id.** The trunk's reports keep one id from
  capture to disk; macOS has two namespaces (UUID in
  memory, base-v1 on disk) and the rebuild unifies them on
  the base id. The `baseReportId` link field exists for the
  live-run reports.
- **D-84-5 — The login button opens Settings, not an
  overlay.** macOS has no diagnostics overlay; the BUG
  REPORTS pane is the surface. The saved-crash count is
  the same as the trunk's button label.
- **D-84-6 — No `PostCrashLoginBanner`.** The trunk has a
  banner variant for its compact login layout; macOS has
  one login form and one popup — the banner would be a
  second surface for the same prompt. Not a parity gap: the
  popup IS the login-screen surface.
- **D-84-7 — Previous-run exit inspection still
  unavailable.** Unchanged from cycle 73 (divergence 4):
  macOS has no `getHistoricalProcessExitReasons`; the
  live path is the crash-time signal handler. The `.ips`
  inspection stays SPEC ONLY.

## Open items

- **O84-1 — First Xcode build.** No Xcode / swiftc on
  this VM: the two new files + six edited files have not
  compiled. FIRST XCODE BUILD banner items: `MacAutoBugReporter`
  as `ObservableObject` (`@Published stateVersion` writes
  from the `bump()` helper — main-queue dispatch);
  `NSSharingServicePicker.show(relativeTo:of:preferredEdge:)`
  anchoring to `NSApp.keyWindow?.contentView` from the sheet;
  `NSApp.sendAction(#selector(NSApplication.showSettingsWindow(_:)))`
  from the login form (macOS 14+, the deployment target);
  `MacCrashDetectedView`'s `.onExitCommand` + `.keyboardShortcut`
  inside a sheet; the `MacGitHubBugReportBuilder` percent-encoder
  (hand-rolled over UTF-8 — no `URLComponents` involved).
- **O84-2 — Live leg (Joe-gated).** Crash the app (or
  force a fatal signal) → relaunch → the popup appears on
  the login window → Send opens the pre-filled issue on
  `Kaleaon/linkpoint-mac` with the full report on the
  clipboard → Not now never re-prompts. The Vercel ingest
  leg stays blocked on the deploy (O-DIAG-6).
- **O84-3 — Sheet competition (D-84-3).** If a payment /
  SLurl sheet is up when a crash prompt is pending, the
  crash sheet waits for the next render. Decide whether the
  crash sheet should queue behind session sheets or
  pre-empt them.
- **O84-4 — Manual GitHub send from the crash popup's
  report list.** The trunk's diagnostics list has a per-card
  GitHub button; the macOS diagnostics list lives in the
  Settings pane (no per-report rows yet — the pane shows
  counts, not cards). The manual flow exists on the
  reporter; the per-report UI is a follow-up.

## Base follow-ups (for the base sessions, not this leg)

- **BF-84-1 — `GitHubBugReportBuilder` in base commonMain.**
  Port the trunk's builder (`BugReportModels.kt`, PR #20)
  to the shared core so all five shells build the same
  payload shape; the macOS builder then delegates to it
  and keeps only the repo URL + Device line.
- **BF-84-2 — `sanitizeReport` + hardened sanitizer in
  base.** The trunk's PR #20 sanitizer hardening (cap URLs,
  query secrets, XML/LLSD, JSON secrets, `Basic`) belongs
  in the shared core; the base `ReportRedactor` (two
  regexes) is narrower, and the macOS base-v1 path still
  uses it.
- **BF-84-3 — `sanitizeReport` caps in the base
  `BugReportFormatter`.** `toJson` / `toMarkdown` sanitize
  at format time on the trunk now; the base formatter does
  not.
- **BF-84-4 — 64 k stack cap.** The trunk raised the
  stack cap from 12 k to 64 k; the base formatter still
  caps at the old value (check `BugReport.kt`).

## Verification (this cycle, no Xcode)

- Proper Swift scanner balance checks on all new +
  touched Swift files (strings with interpolation +
  comments handled — the naive counter misfires on `//`
  inside URLs, as in cycle 2).
- pbxproj referential validation (both new files in the
  Sources phase + the Linkpoint group; ids FA/FB minted
  above the previous max F9).
- Vectors: `cycle74-macos-vectors.py`, Part L — Python
  mirrors of the GitHub builder (encoding, build,
  truncation ladder, fence balance), the sanitizer
  (cap URLs, query secrets, XML/LLSD, JSON secrets), the
  popup decision matrix, Swift pins, app-wiring pins, and
  the local OpenSim leg (grid answering on 127.0.0.1:9000).
- Live legs: none this cycle — no Xcode compile, no
  device, no live crash leg (Joe-gated, O84-2).

## Files

- NEW `Linkpoint/MacGitHubBugReportBuilder.swift` — the
  pure GitHub issue builder (payload, RFC 3986 encoder,
  truncation ladder, body renderer).
- NEW `Linkpoint/MacCrashReportPopup.swift` —
  `MacLoginCrashPromptLogic` + `MacCrashDetectedView`
  (sheet content, Share via picker, Upload, Copy, Not now).
- `Linkpoint/MacAutoBugReporter.swift` — ObservableObject
  + version clock; hardened sanitizer + `sanitizeReport`;
  format-time sanitization; `baseReportId` link field;
  `dismissCrashPrompt` / `reopenCrashPrompt`;
  `sendBugReportToGitHub` / `createAndSendManualBugReportToGitHub`;
  relaunch restore from the store; id-file sync on every
  prompt transition; 64 k stack cap.
- `Linkpoint/Diagnostics.swift` — the store's
  `unacknowledged-crash-id` file (+ persist/load); the
  center writes it synchronously on CRASH capture and
  exposes set/clear.
- `Linkpoint/LoginView.swift` — the "Send bug report"
  button (saved crash count, opens Settings BUG REPORTS).
- `Linkpoint/LinkpointApp.swift` — the reporter as
  app-level `@StateObject` + environment object, the crash
  sheet on the main window group, the context refresh on
  launch + login change, the reporter passed to Settings.
- `Linkpoint/DiagnosticsSettings.swift` — the reporter
  parameter + the "Send bug report via GitHub" manual
  button.
- `Linkpoint.xcodeproj/project.pbxproj` — ids FA/FB.
- `docs/DIAGNOSTICS-POPUP-MACOS.md` (this file),
  `docs/MIRROR-CYCLE-84.md`, `docs/DIAGNOSTICS-MACOS.md`
  (cycle-84 section), README status.
