# TPV 3-gap fix — macOS parity spec

Cycle 110, 2026-12-03. Target: Android `41e8d244` (parent
`e32ae6d3`, commit `7b35d2b`) + follow-up `7d63ca88` (full sha
`7d63ca8866496bdad2d3310f23c0bf5748b45fd0`, `Login.kt` only).
TPV Directory application filed Dec 3, 2026, 12:09 CST as
secondlife/third-party-viewers#29. The fix is 7 files
+149/−11, read in full from the GitHub API by the macOS leg
itself — never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c110-ref-android/`
(commit JSONs + all 7 changed files at `41e8d244`, plus
`Login.kt` at `7d63ca88` — all 8 blob SHAs recomputed and
matching the API-reported tree entries). The Android leg's
parity spec (`MIRROR-C110-ANDROID-SPEC.md` in the new-version
goal's `hidden_files/`) was read and its rules followed;
where this spec says "spec §N" it means that file.
RESTRICTION (s287): PR #6's merge `9d206282` was NOT fetched,
checked out, read, or mirrored in any form. This cycle does
NOT touch base-seed (U-67 in flight there; Session 2 flag
stands) and makes NO WORK-QUEUE claim. The cycle-88 record
commit `c40ef47` is still stranded locally — NOT touched,
NOT pushed, NOT folded into this cycle.

## The three parts, translated to macOS parameters

### D110-1 — Real build version at login (spec rule 1) — SHELL HALF LANDED, WIRE BLOCKED ON BASE

- Android: `LoginRequest.viewerVersion` (trunk `Login.kt:148`,
  default `ViewerIdentity.VERSION` as fallback only) is the
  version actually sent; `buildParams` trims to 32 chars and
  falls back only when blank (`Login.kt:254-255`); the digest
  is `md5Hex("Linkpoint Viewer $buildVersion")` (`Login.kt:260`).
  The shell passes its stamped build (`ViewerHost.kt:341`,
  `BuildConfig.VERSION_NAME`).
- macOS shell half, this cycle: `MacLoginParameters.viewerVersion`
  (`CoreLoginService.swift`) reads the bundle's marketing
  version (`CFBundleShortVersionString` — the same source the
  Updates pane reads, `MacUpdateController.installedVersionName`),
  never a hardcoded string. The fallback is `"2.0.0"` — base
  `ViewerIdentity.VERSION` (base-seed `ViewerIdentity.kt:10`),
  the same fallback base `buildParams` uses today — and exists
  ONLY for a bundle with no stamped version; a stamped build
  sends its stamp. `CoreLoginService.viewerVersion` exposes it
  on the service contract, and `LinkpointBaseLoginService`
  carries the property, so wiring it into `LoginRequest` is a
  one-line change when base lands the field. The About pane
  shows it beside the build number (`MacLoginParameters.
  buildNumber`, `CFBundleVersion`).
- BASE FOLLOW-UP (not this shell, not worked around):
  base-seed head `9ab9dd4` has NO `viewerVersion` field on
  `LoginRequest` (`Login.kt:33-56`) and `buildParams`
  (`Login.kt:201-217`) still hardcodes `version =
  ViewerIdentity.VERSION` (`:210`), `viewer_digest =
  md5Hex(ViewerIdentity.IDENTITY)` (`:215`), `agree_to_tos =
  true` (`:216`), `read_critical = true` (`:217`). So TODAY
  the wire still carries the constant `"2.0.0"` — this cycle
  does NOT claim the wire carries the real build. The pins
  are in `CoreLoginService.swift` (`MacLoginParameters.
  viewerVersion` KDoc + the base-surface header comment) and
  in `LinkpointBaseLoginService.swift` (FIRST XCODE BUILD
  banner): when base lands the Android fields, pass
  `viewerVersion`, `tosAccepted`, and `criticalRead` into
  `LoginRequest` there, and `termsUrl` into the base `Grid`.
  BF-110-1: base must land `LoginRequest.viewerVersion` +
  `tosAccepted` + `criticalRead` + `Grid.termsUrl` (the
  Android `Login.kt:36,148-160` surface) before any shell can
  send the real version or an honest `agree_to_tos`.

### D110-2 — In-app ToS acceptance gate, per grid (spec rules 2–4) — LANDED IN THE SHELL

- Persistence: `MacTosAcceptanceStore`
  (`Linkpoint/MacTosAcceptance.swift`) — one JSON file,
  `~/Library/Application Support/Linkpoint/TosAcceptance.json`,
  mapping a per-grid storage key to the ISO-8601 acceptance
  timestamp; absence means "not accepted". Same home as the
  controller mappings and the AO sets. A missing or corrupt
  file reads as "nothing accepted" and is rewritten on the
  next change. Blank grid key reads false and never writes
  (Android `Prefs.kt:128-134` parity).
- Storage key: built-in grids use their key (`agni`, `aditi`,
  `osgrid`, `kitely`, `local-opensim`); custom grids get a
  distinct key derived from their login URL
  (`custom-<sanitized-login-url>`) — the Android
  `customGridKey` rule (trunk `Login.kt:427`,
  `custom-$slug-$digest`) translated: the macOS shell has no
  slug service, so the sanitized login URL is the
  distinguisher. Two custom grids never share one acceptance.
  macOS custom grids share the key `"custom"` in
  `LinkpointGrid`, so keying by that alone would wrongly
  accept every custom grid at once — the URL-derived key is
  the stricter, correct form of the same rule.
- Presentation: INLINE in the login form (`LoginView.swift`,
  "Terms of Service" section after Save-account, before the
  error row and Log In) — the grid's ToS link + an explicit
  acceptance checkbox. This is the deliberate choice against
  the brief's two offered surfaces: a sheet would hide the
  precondition behind a click (the MFA sheet precedent is for
  a challenge that arrives from the grid, not a precondition
  the user must see first), and a Settings pane is unreachable
  pre-login for a first-run user. The gate must be visible
  before Log In is pressed. The checkbox is a native
  `MacCheckboxRow` (Tab to focus, Space toggles), in Tab order
  after the password, before Log In; Return submits; the ToS
  link is a plain button opening the grid's ToS in the user's
  web browser, never in a viewer web frame (the G-U64-1
  precedent). The checkbox state is seeded from the store on
  init and re-seeded on every grid change (`LoginViewModel.
  refreshTosAcceptance`, called from the view's `onChange(of:
  grid)`, saved-account selection, and custom-grid add —
  Android `LaunchedEffect(gridKey)` parity, `LoginScreen.kt:157`).
- ToS URL: `LinkpointGrid.termsUrl` (same file) — Agni and
  Aditi both use
  `https://lindenlab.com/legal/second-life-terms-and-conditions`
  (Android `Login.kt:52,61`); every other grid has none, and
  the login screen then tells the user to read the ToS on that
  grid's website. A grid with no `termsUrl` still gates on the
  checkbox — the fallback text is the notice, not a waiver.
- Blocking, twice (spec rule 3): the Log In button is disabled
  unless accepted (`LoginViewModel.canLogIn` gains `&&
  tosAccepted`), AND the login service refuses when acceptance
  is absent (`LinkpointBaseLoginService.login` throws
  `.termsRequired` before any login RPC is built — Android
  `ViewerHost` parity, `ViewerHost.kt:327-331`). No caller can
  bypass the gate. The MFA retry (`answerMFA`) passes the same
  acceptance — it was already given to reach the challenge.
- Un-accepting re-blocks (spec vector V7): un-checking clears
  the stored acceptance for that grid at once.
- KNOWN GAP, shared with Android (spec §2): acceptance is a
  bare boolean (+ timestamp) per grid key. No ToS version,
  hash, or URL is stored, so if a grid changes its ToS text
  the stored acceptance still stands and the user is NOT
  re-prompted. The timestamp is kept so a future versioned
  re-prompt has the "accepted when" half already recorded;
  the re-prompt itself is a follow-up, not this cycle.

### D110-3 — Not-Linden-Lab disclosure (spec rule 5) — LANDED, VERBATIM

- Exact wording, identical on both surfaces (spec §3 — the
  in-app string, NOT the README's shorter paraphrase):
  > "Linkpoint is an open-source third-party viewer. It is not
  > made by, affiliated with, or endorsed by Linden Lab. Second
  > Life is a trademark of Linden Lab."
- Login window: below Log In on every login screen
  (`LoginView.swift`, `MacLindenDisclosure.text`) — visible
  before login, never buried in a submenu.
- Settings/About: the new About pane, the last tab of the
  Settings window (`MacAboutSettingsView.swift`, after
  Updates — the 25th tab), beside the version line. The pane
  also reads out the per-grid ToS acceptance state as it
  stands; it is a read-out, never a second gate — acceptance
  is given (and withdrawn) only on the login screen.
- F110-1: the macOS README carries NO disclosure line yet
  (the Android README's shorter paraphrase is not the
  canonical text — do not copy it). A README disclosure is a
  follow-up for the repo's docs pass, not this cycle.

### D110-4 — REASONS null-check audit (spec §4, follow-up 7d63ca88) — AUDITED, NOT PRESENT

- Android's bug: `41e8d244`'s critical-message branch did
  `"${known.second} $gridMessage"` on the nullable
  `REASONS[reason]` lookup — a hard Kotlin compile error
  that failed CI #46/#47 + Publish #69/#70. Fixed in
  `7d63ca88` by adding `known != null` to the condition
  (`Login.kt:280`).
- macOS audit: there is NO equivalent lookup to dereference.
  `LinkpointBaseLoginService.mapFailure` is a `switch` on
  `failure.code` — every arm is a literal case, the default
  is `.unknown(failure.message)`, and no dictionary is
  consulted. Base-seed `describeFailure` (`Login.kt:224-235`)
  still has the OLD safe form — `known?.second ?:
  (gridMessage?.takeIf { it.isNotBlank() } ?: "Login failed")`
  — the nullable dereference was introduced by Android
  `41e8d244`'s new branch, which base does not have. No fix
  is owed anywhere on this leg; the trap is recorded here so
  a future critical-branch port does not reintroduce it:
  NEVER dereference a nullable reason-map lookup inside a
  branch that assumes the key exists.
- Critical-message surfacing (spec rule 6, the behaviour half
  of the follow-up): ALREADY present on macOS — `mapFailure`
  maps `"critical_message"` to `.criticalMessage(failure.
  gridMessage ?? "")`, and `LoginError.criticalMessage`
  displays the grid's text verbatim. The `read_critical`
  assertion half waits on the base follow-up (BF-110-1):
  no `criticalMessageSeenGridKey` state is added this cycle
  because base hardcodes `read_critical = true` today and
  the state would be write-only; add it (the Android
  `@Volatile` session-only pattern, `ViewerHost.kt:182`) when
  the base field lands.

## What is NOT in this cycle

- The wire (BF-110-1): `version`, `viewer_digest`,
  `agree_to_tos`, `read_critical` are still base-hardcoded
  today. Nothing in this cycle claims otherwise.
- No live login leg: no live `ViewerSession` in the shell
  yet; the login CONTRACT was proved live in cycle 1 via a
  Python re-implementation — not re-claimed here.
- No live Agni/Aditi login with real credentials (Joe-gated).
- No Xcode compile here — FIRST XCODE BUILD items in the
  adapter banner (see `docs/MIRROR-CYCLE-110.md`).
- The Settings window itself exists; the ToS pane waits for
  nothing — the gate is inline on the login form by design
  (D110-2). A dedicated ToS pane is NOT owed.

## Files

- `Linkpoint/MacTosAcceptance.swift` (new, pbxproj `...112`):
  `MacLindenDisclosure`, `LinkpointGrid.termsUrl`,
  `MacTosAcceptanceStore`.
- `Linkpoint/MacAboutSettingsView.swift` (new, pbxproj `...113`):
  About pane.
- `Linkpoint/CoreLoginService.swift`: `viewerVersion` on the
  protocol + `MacLoginParameters.viewerVersion` /
  `buildNumber`; `tosAccepted` on `login(...)`; base-gap pins.
- `Linkpoint/LinkpointBaseLoginService.swift`: `viewerVersion`
  property, `tosAccepted` guard, FIRST XCODE BUILD banner.
- `Linkpoint/LoginViewModel.swift`: `tosAccepted` state,
  `refreshTosAcceptance` / `setTosAccepted`, `canLogIn` gate,
  both login calls pass acceptance.
- `Linkpoint/LoginView.swift`: ToS section + disclosure
  section, grid-change refresh, Tab-order comment.
- `Linkpoint/LinkpointApp.swift`: About tab (25th).
- `Linkpoint.xcodeproj/project.pbxproj`: both new files in all
  four spots (ids `...112`, `...113`).

## Open items

- O110.1 (base follow-up, BF-110-1): base lands
  `LoginRequest.viewerVersion` + `tosAccepted` +
  `criticalRead` + `Grid.termsUrl`; then the shell wires
  `viewerVersion` / `tosAccepted` / `criticalRead` (+ the
  `criticalMessageSeenGridKey` state) into `LoginRequest` in
  `LinkpointBaseLoginService.login` only, and the wire
  finally carries the real build version and honest flags.
- O110.2 (first Xcode build): confirm the new files compile
  in the project, the About tab appears, the ToS checkbox
  blocks/enables Log In per grid, and the disclosure renders
  on the login window.
- O110.3 (live session attach): the login contract was proved
  in cycle 1; attaching a live session and attempting a real
  grid login with the gate is Joe-gated.
- O110.4 (README disclosure, F110-1): the macOS README has
  no disclosure line; add the verbatim in-app string in the
  repo docs pass, never the shorter paraphrase.
- O110.5 (ToS versioning, known gap): store the accepted ToS
  version/URL alongside the boolean and re-prompt on change —
  follow-up, not this cycle; the timestamp is already stored.
