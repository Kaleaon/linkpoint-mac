# Mirror cycle 84 — macOS — PR #20 (post-crash GitHub "Send bug report" popup)

Cycle 84, 2026-12-02 ~20:40–21:30 CST. Target: Android PR #20
("feat(diagnostics): add post-crash GitHub 'Send bug report'
popup on LoginScreen"), merged on Linkpoint-Android main as
`474f28cf8bf8b2d7f3ad2e35f20d81b4ebbe272a` (first parent
`d24b2cb3`, second parent `9e4790be`, merged 2026-12-02
20:29:01 CST). The merge diff vs first parent was verified
via the GitHub API (compare endpoint, merge base =
`d24b2cb3`): 9 files — `Prefs.kt` +26/−5,
`AutoBugReporter.kt` +332/−106, `BugReportUi.kt` +175/−102,
`LoginScreen.kt` +93/−5, `Root.kt` +3, `ThemedToolChrome.kt`
+8/−8, `CrashCaptureAndLoginPopupTest.kt` added +442, core
`BugReportModels.kt` +374/−72, `BugReportAndMatParserTest.kt`
+129. Full diff + compare JSON in
`hidden_files/c84-ref-android/` (Apple goal). RESTRICTION
(s287): PR #6's merge `9d206282` is a FLAGGED fetch — Joe's
go-ahead to process it is still pending. This cycle mirrors
ONLY the PR #20 branch changes; no PR #6 content was checked
out, fetched, built, or mirrored (vectors L6k pins the
absence).

## Lock

Apple loop session 483 COMPLETE ~20:00 CST; cycle-83 legs
complete. The mac tree (`~/workspace/linkpoint-repos-work/mac-seed`)
was free to write. The shared Apple STATE.md was NOT edited
this cycle (the iOS leg owns the STATE.md entry).

## Remote head

Re-read fresh at cycle start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/git/refs/heads/main`):
`e55221d995b9483ff3e0bd524b0c04c6c1fd0cd3`, tree
`8b1076e52fd0c889a4ab2e88c0adcb0339470eb1` — matches the local
HEAD `5e99d30` (tree `8b1076e5`). No sync commit needed.
Re-read again fresh before pushing (see below).

## What landed

Cycle 73 already landed the reporter surface; the delta this
cycle closes is the one PR #20 closes on the trunk: the
post-crash popup was in-memory only, so it could never appear
after a relaunch. This leg makes the crash survive the
relaunch (an unacknowledged-crash-id file, written in the same
`captureSync` call that persists a CRASH report) and wires the
popup onto the login window + the app-level window group, with
the GitHub Send flow.

Files (2 new + 7 modified + pbxproj, all in
Kaleaon/linkpoint-mac only):

- `Linkpoint/MacGitHubBugReportBuilder.swift` (new) — pure
  builder: `MacGitHubIssuePayload`, hand-rolled RFC 3986
  UTF-8 percent-encoder, `build` with the truncation ladder
  (full → drop breadcrumbs → binary-search stack slice →
  binary-search body prefix → minimal fallback), 6,500-char
  encoded budget, title sliced to 110, macOS Device line.
  Targets `Kaleaon/linkpoint-mac` issues.
- `Linkpoint/MacCrashReportPopup.swift` (new) —
  `MacLoginCrashPromptLogic.shouldShowPostCrashPopup` (pure
  helper mirroring trunk `LoginCrashPromptLogic`) +
  `MacCrashDetectedView` sheet (520 pt, notes field, show/hide
  trace, truncation notice, Send / Share via
  `NSSharingServicePicker` / Upload / Copy Markdown / Not now,
  `.keyboardShortcut(.defaultAction)` / `.cancelAction`,
  `.onExitCommand` → dismiss).
- `Linkpoint/MacAutoBugReporter.swift` — `import AppKit`;
  `baseReportId` link field; hardened sanitizer (cap URLs →
  `[REDACTED_CAP_URL]`, URL query secrets, XML-RPC/LLSD
  secrets, JSON/quoted secrets, `Bearer`/`Basic`,
  `sanitizeReport` with trunk field caps, stack cap 12k →
  64k, format-time sanitization); `ObservableObject` +
  `stateVersion` version clock; init restores the pending
  crash from the store; `dismissCrashPrompt` /
  `reopenCrashPrompt`; `sendBugReportToGitHub` (clipboard
  first, `NSWorkspace.open`, SENT only on a successful open)
  / `createAndSendManualBugReportToGitHub`; `buildReport` via
  `sanitizeReport` (fingerprint from sanitized title/stack,
  64k cap, blank thread → "—"); `persistAndPublish` records
  `baseReportId` + uses `selectPendingCrash` /
  `isUnacknowledgedCrash`; `markReviewed` / `deleteReport` /
  `clearAll` sync the id file; private
  `restorePendingCrashFromStore` + `reportFromBaseReport`.
- `Linkpoint/Diagnostics.swift` — store gains
  `unacknowledgedCrashIdFileName = "unacknowledged-crash-id"`
  + `persistUnacknowledgedCrashId(_:)` /
  `loadUnacknowledgedCrashId()`; `captureSync` writes the id
  file synchronously for kind == `.crash`; center gains
  `setUnacknowledgedCrashId(_:)` /
  `clearUnacknowledgedCrashId()`.
- `Linkpoint/LoginView.swift` — `import AppKit`;
  `@EnvironmentObject bugReporter`; "Send bug report" button
  section after Log In with `savedCrashButtonLabel` (saved
  crash count) opening Settings via
  `NSApp.sendAction(#selector(NSApplication.showSettingsWindow(_:)))`.
- `Linkpoint/LinkpointApp.swift` — `@StateObject
  autoBugReporter` after `diagnosticsCenter`;
  `.environmentObject(autoBugReporter)`; crash
  `.sheet(isPresented: crashPromptBinding)` on the main
  window group; `crashPromptBinding` +
  `refreshBugReporterContext()` helpers; context refresh
  called in launch `.task` and login `onChange`; Settings
  scene passes `reporter: autoBugReporter` to
  `DiagnosticsSettingsView`.
- `Linkpoint/DiagnosticsSettings.swift` — `@ObservedObject
  reporter` param; "Send bug report via GitHub" manual button
  + `sendManualViaGitHub()` (Vercel "Send bug report now"
  unchanged).
- `Linkpoint.xcodeproj/project.pbxproj` — the two new files,
  ids `…FA`/`…FB`; live max now FB, next claim from FC.
- `docs/DIAGNOSTICS-POPUP-MACOS.md` (new) — the parity spec:
  delta, macOS parameters, attached/redacted table,
  persistence keys, dismiss/send/failure semantics, decision
  matrix, divergences D-84-1–D-84-7, open items O84-1–O84-4,
  base follow-ups BF-84-1–BF-84-4.
- `docs/DIAGNOSTICS-MACOS.md` — cycle-84 section appended
  after the cycle-73 section.
- `docs/MIRROR-CYCLE-84.md` (this file).
- `README.md` — cycle-84 sentence in the Status section.

## Review fix (found during this cycle, landed here)

- RF-84-1: `Thread.current.name` is `String?` in Swift, but
  cycle-73 code passed it as `String` in three places
  (`captureException` default param, `captureEvent` body,
  `createAndSendManualBugReportToGitHub`) — latent first-Xcode-
  build failures, never compiled (no Xcode here). Fixed all
  three to `Thread.current.name ?? ""` (empty maps to "—" in
  `buildReport`, the trunk behaviour). Vectors L6f pins all
  three sites.

- RF-84-2: the hardened sanitizer's `secretParamPattern`
  never compiled. The pattern spliced `secretKeys` into the
  regex WITHOUT the capturing-group parens the trunk wraps
  it in (`(["'])($SECRET_KEYS)\1` / `\b($SECRET_KEYS)\b`),
  leaving the construction paren-unbalanced (9 opens, 10
  closes) — `try? NSRegularExpression` returned nil, so
  `replacingSecretParams` silently returned its input
  unchanged and JSON/quoted/bare `key=value` secrets were
  never redacted. Found by the Part L vectors (L3a/L3d/L4e
  failed on the Python mirror, which transliterated the same
  construction). Fixed with the trunk's exact grouping
  (one added `(`); the rebuilt pattern compiles with 4 groups
  and matches the trunk test's JSON + bare forms. Vectors L3
  now pass against the fixed mirror. The other patterns were
  checked the same way: `urlQuerySecretPattern` and
  `xmlLlsdSecretPattern` wrap their splice in `(?:...)`
  (correct), and the single-backslash escapes in the raw
  strings were verified byte-counted (no double-escaping).
  Known trunk-faithful limitation, NOT fixed: a
  `bearer=Bearer <token>` construction is shadowed —
  `secretParam` runs before `bearerBasic` on the trunk too
  and eats the word `Bearer`, orphaning the token. The
  bearer rule covers bare `Bearer <token>` headers, which is
  what it is for.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part L (cycle 84) — no per-cycle vectors file
  created. Run: `python3 cycle74-macos-vectors.py` → **13052
  passed, 0 failed** (baseline: cycle-83 run 12938/0; Part L
  adds 114 PR #20 checks; K7b re-pinned F9 → FB, and the
  cycle-81/82 live-max pins I9i/J7b re-pinned the same way).
  Part L caught and fixed one real bug this cycle (RF-84-2,
  the uncompilable `secretParamPattern`) and one mirror gap
  (breadcrumbs were not sanitized in the builder mirror —
  the Swift `sanitizeReport` does sanitize them). Part L also
  improved `_strip_swift` to handle Swift raw strings
  (`#"..."#`) — the new sanitizer patterns use them and the
  old stripper (only `//`, `/* */`, `"..."`) would mis-split
  on the quotes inside the raw strings and break balance
  counts.
- Balance: the 2 new + 5 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-strings
  scanner (L8a–c).
- pbxproj referentially validated: FA/FB in all four spots
  each, ids unique, Sources count == Swift files on disk (160).
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O84-1). No live
  crash leg from this code (needs a real crash + relaunch —
  Joe-gated, O84-2).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do not
  re-report).

## Push

- Code commit: local `183983d`, remote `c0c6baf7` (parent
  `e55221d9` re-read fresh before pushing; tree `71fad7c1` ==
  local; ref PATCHed; head + tree re-verified after).
- Record commit (this file): local TBD, remote TBD.

## Base follow-ups recorded (not landed)

BF-84-1 (GitHub issue builder in base — trunk
`GitHubBugReportBuilder` in `BugReportModels.kt` has no base
equivalent), BF-84-2 (hardened sanitizer in base — base
`MacReportRedactor` / `ReportRedactor` still the narrow two-
regex mirror), BF-84-3 (format-time sanitization in the base
formatter), BF-84-4 (64k stack cap in base). Full text in
`docs/DIAGNOSTICS-POPUP-MACOS.md`.

## Divergences found (recorded, not papered over)

- D-84-1: a failed browser open leaves the report PENDING and
  the popup up (trunk marks SENT on launch-attempt — macOS
  has no automatic fallback, so claiming SENT would be false).
- D-84-2: dismiss clears the id file but does NOT delete the
  queued base-v1 report — prompt dismissal ≠ evidence
  deletion; it still flushes to Tinker.
- D-84-3: the "overlay open" gate covers the MFA sheet only.
- D-84-4: rebuilt reports carry the base-v1 id as their own
  `id`.
- D-84-5: the login button opens the Settings BUG REPORTS
  pane, not a diagnostics overlay.
- D-84-6: no `PostCrashLoginBanner` — one login form, one
  popup.
- D-84-7: previous-run exit inspection still unavailable;
  `.ips` inspection spec-only.

## Open items

- O84-1 first Xcode build (RF-84-1 fixed the known latent
  sites; the build is the proof).
- O84-2 live crash leg (Joe-gated): real crash + relaunch +
  popup + Send.
- O84-3 sheet competition (MFA sheet vs crash sheet racing
  on the same window group).
- O84-4 per-report GitHub button in the Settings pane.

## Run line

Vectors: `python3 cycle74-macos-vectors.py` → **13052 passed,
0 failed** (baseline cycle 83: 12938/0; Part L added 114 PR
#20 checks; K7b re-pinned F9 → FB).
