# U-64 — In-viewer account creation (macOS)

**Mirror cycle 20, Dec 1, 2026.** macOS translation of Windows
session 175's WinUI 3 shell spec (`u64-account-creation-spec.md`,
§§0–14), which mirrors design §14 U-64 (survey Apple session 336,
Nov 30, 2026, pinned from the official viewer's own source).

## Pins (from the spec, not re-decided here)

- `LLPanelLogin::onClickSignUp` → `LLFloaterJoin`, modal 1024×768,
  single instance, no title/close/minimize/resize, centred,
  scroll-wrapped, `trusted_content` off, screen darkened 0.8.
- `LLMediaCtrl` loads JoinURL `https://join.secondlife.com/`.
- The join page talks back via
  `secondlife:///app/floaterjoin/{ACTION}` (handler marked
  sensitive — the join password must never reach the log):
  `close` hides the floater; `tos` / `tc` / `privacy` open
  separate `web_modal` floaters (ToS
  `https://lindenlab.com/tos`, T&C
  `https://lindenlab.com/legal/second-life-terms-and-conditions`,
  Privacy `https://lindenlab.com/privacy`);
  `join/<username>/<password>` calls
  `LLPanelLogin::setCredentialFields` — fills the login panel's
  username + password fields, sets remember-name +
  remember-password, enables login; the user then logs in
  normally (normal login hashing; the viewer never stores the
  handoff password beyond the form field).
- Gating, copy the official viewer: the login panel's LINKS row
  (CREATE ACCOUNT + FORGOT PASSWORD?) is visible ONLY on Linden
  system grids; on OpenSim / custom grids the button does not
  exist. Forgot-password opens externally, not in a floater.
- ONE endpoint, the JoinURL web page — no signup API client
  exists; the legacy Registration API (`check_name` /
  `create_user` / `get_last_names`, SL wiki ~2008) is NOT the
  viewer path and must not be built against.
- Landing order: (1) create-account entry on the login screen,
  gated to system grids; (2) modal web sheet + scheme interceptor
  (5 actions, no-log); (3) ToS/Privacy sheets; (4) credential
  prefill; then normal login → U-56 onboarding
  (`LoginResult.firstLogin` is the grid's first-login-ever flag,
  NOT the install first-run flag).
- Corrections K-U64-1–5: the gate function is
  `isSecondLifeLoginServer` (base `Login.kt:139–143`); the
  `lp_grid_create_account` reservation is the offline-grid
  local-account feature, NOT the Linden web join — not reused;
  the official floater has no close control but every shell
  keeps Esc + a labelled CLOSE; remember-password has no M2
  effect; no canonical LCARS code — the modal sits over
  `LOGIN · 4010`, no invented code.

## What landed (macOS)

- `Linkpoint/AccountCreation.swift` (new) — the pure logic:
  `MacJoinEndpoints` (the four pinned URLs);
  `macIsSecondLifeLoginServer` (host-or-subdomain, case-insensitive,
  base `Login.kt:139–143` as oracle — the shell-side copy,
  D-U64-4); `macParseFloaterJoinURL` (split-first-then-percent-decode,
  exactly-two-segments for `join`, empty username rejected,
  unknown actions ignored, case-sensitive match, D-U64-5);
  `macSplitJoinUsername` (verbatim split on the first space;
  single username takes the base `parseName` "Resident" default
  already pinned at `CoreLoginService.swift:39`);
  `MacJoinLegalSheet` (titles + pinned URLs);
  `macJoinAllowsNavigation` (in-flow hosts only).
- `Linkpoint/JoinView.swift` (new) — `MacJoinWebView`
  (WKWebView + `WKNavigationDelegate` coordinator: intercepts
  bridge URLs before navigation, blocks off-flow navigation,
  reports load failure; never logs a URL, title, or console
  message); `MacJoinView` (the JOIN window: loading spinner,
  honest failure + RETRY + CLOSE, rejection / blocked-navigation
  lines, Esc via `.onExitCommand`, footer CLOSE; the legal
  sheets as `.sheet`s); `MacJoinLegalSheetView` (one sheet per
  legal page, no bridge interception inside a sheet, CLOSE +
  Esc, page not reloaded on sheet close).
- `Linkpoint/LoginViewModel.swift` — `isCreateAccountVisible`
  (the §7 gate); `applyJoinPrefill` (fills the form's name +
  password fields; saves a name+grid+start profile ONLY if no
  profile with that name+grid exists, via
  `saveAccountProfileOnly` — no Keychain hash, ever); the
  profile-only save deliberately does NOT select the account:
  the view's `selectedSavedAccount` onChange would call
  `selectSavedAccount`, which replaces the password field with
  the Keychain hash — empty for a profile-only account — and
  wipe the prefilled password.
- `Linkpoint/LoginView.swift` — the LINKS row: a `CREATE
  ACCOUNT` button in its own section below PASSWORD, above
  CONNECT TO GRID, shown only when `isCreateAccountVisible`
  (hidden, never greyed), disabled while a login is in flight.
  FORGOT PASSWORD? is NOT built (G-U64-1, URL unpinned).
- `Linkpoint/LinkpointApp.swift` — `Window(id:
  "create-account")` (the single-instance shape: a second open
  focuses the existing window), default 1024×768, centred;
  Account-menu "Create Account…" (Ctrl+⌘+J) with the same gate
  plus disabled once logged in.
- `Linkpoint.xcodeproj/project.pbxproj` — 2 new sources
  (`AccountCreation.swift`: build file `...00000029`, file ref
  `...0000002A`; `JoinView.swift`: build file `...0000002B`,
  file ref `...0000002C`, above the verified section maxima
  0x27 / 0x28).

## macOS translations (recorded deviations, not hidden)

- **Window, not floater:** the JOIN modal is its own resizable
  desktop window (macOS desktop windows are resizable; the
  official floater is fixed 1024×768). Default size 1024×768,
  centred over the login window; the page owns its scrolling.
- **The 0.8 dim does not cross windows:** a macOS desktop
  window cannot dim another window, so the JOIN window opens
  centred over the login window on a pure-black background —
  the dim value is carried as the window's backdrop, not as a
  cross-window overlay.
- **Sheets, not floaters:** ToS/T&C/Privacy are macOS sheets
  attached to the JOIN window (`.sheet`), same 1024×768
  reference shape via a 640×480 minimum, Esc + CLOSE.
- **Menu-bar entry:** the Account menu carries "Create
  Account…" (Ctrl+⌘+J) — a desktop affordance the phone
  shells do not have.
- **First/last split:** the macOS login form holds first and
  last name separately (the WinUI form has one AVATAR NAME
  field). The prefill splits on the first space, verbatim, no
  `parseName` normalisation; a single username takes the
  "Resident" default the base already pins.
- **Forgot-password:** spec-only until its URL is pinned from
  the official viewer's `LLPanelLogin` handler (G-U64-1). No
  button is shipped with a guessed URL.

## Mirror cycle 26 (Dec 1, 2026) — core wiring + Forgot Password

Core U-64 landed in linkpoint-base remote main `0f915818`
(record `cad23e48`); this cycle wires the macOS shell to it
(`docs/MIRROR-CYCLE-26.md`):

- **Gate calls core:** `macIsSecondLifeLoginServer` now calls
  `JoinFlow.shared.isAccountCreationAvailable` (TODO(first-Xcode-build)
  pin — spelling follows the in-repo `LoginClient.shared` pattern,
  unproven until the first Xcode build). G-U64-12 CLOSED: no
  transliterated gate copy left to drift.
- **Parser is core `JoinFlow.parse`, step for step:** scheme
  case-insensitive; extra segments ignored; D64.3 blank-username /
  empty-password refusal; malformed `%` fails the parse (strict
  `macUnescapeSegment`); action words matched exactly, never
  percent-decoded. Parser + URL constants stay transliterated
  (no in-repo pattern for a Kotlin sealed interface or `const val`
  crossing to Swift — spellings recorded as TODO pins, never faked).
- **FORGOT PASSWORD? built (G-U64-1 CLOSED):**
  `MacJoinEndpoints.forgotPasswordURL`
  (`http://secondlife.com/account/request.php`, http as shipped),
  same system-grid gate, opens EXTERNALLY via `NSWorkspace.open`
  — login-form LINKS row + Account menu, never in a floater/sheet.
- **Verification:** 120/120 vectors (C1–C15 mirroring core
  JoinFlowTest + T1–T20 re-run; T15 changes meaning — extras
  ignored); 44 Swift files balanced; pbxproj 110/110 ids, 0
  dup/dangling/unref; OpenSim 127.0.0.1:9000 answering (404);
  disk 54 GB (below floor, source-only).
- **Follow-up (not this chunk):** `LinkpointGrid.isSecondLife`
  is still a substring check; its one remaining use is the
  16-char truncation in `LinkpointBaseLoginService.hashPassword`
  — fix: `truncate: macIsSecondLifeLoginServer(grid.loginUrl)`.

## Drift hazard found (not fixed in this chunk)

`LinkpointGrid.isSecondLife` is a SUBSTRING check
(`loginUrl.contains("lindenlab.com")`) — it passes the evil
hosts (`notlindenlab.com`, `lindenlab.com.evil.example`) that
the U-64 gate rejects. It is the pre-existing 16-char
password-truncation heuristic, not a gate, and the U-64 gate
must never be built on it (G-U64-12). The truncation heuristic
itself is out of this chunk's scope; a follow-up should replace
it with `macIsSecondLifeLoginServer`.

## Verification

- **Balance + pbxproj:** all 39 Swift files balanced by the
  proper mode-stack scanner; pbxproj 98 definitions / 98 unique
  ids, 0 duplicated, 0 dangling, all 39 Swift files on disk have
  Sources entries (`hidden_files/test-vectors/cycle20-macos-check.py`
  in the Apple goal).
- **Test vectors:** 57/57 by Python transliteration of the exact
  Swift logic (`hidden_files/test-vectors/cycle20-macos-u64-vectors.py`
  in the Apple goal) — T1–T16 bridge goldens (incl. the `%2F`
  split-then-decode case and all four rejections), T13 gate
  hosts incl. both evil hosts and the uppercase host, T14
  verbatim single username, T17 grid-switch gating, T18
  prefill discipline (static: no Keychain store in the prefill
  path, no logging calls in either new file, gate uses the host
  rule, no Registration API client, LINKS row conditional not
  disabled, forgot-password not built, Esc + CLOSE present,
  single-instance `Window`), T20 state machine
  (loading→open→failed→loading→open, RETRY reloads JoinURL
  only). T19 is N/A on macOS — WKWebView is a system framework,
  always present, so no runtime-missing branch exists.
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP
  404 = grid listening). No live leg — no live join, no
  `ViewerSession`, no world view; the specs are vector-verified
  only. No live-socket MockGrid tests.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB floor;
  source-only, no downloads).
- **Base-seed untouched** (U-63 in flight there); no
  WORK-QUEUE claim; no iOS code written, linkpoint-apple
  untouched.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the WKWebView /
  `WKNavigationDelegate` shape, the scheme-handler registration,
  and the WebKit framework link are TODO(first-Xcode-build)
  pins. No Simulator/device run, no live join leg.
  Apple-side status UNVERIFIED-ON-APPLE.

## Honest gaps (recorded, not hidden)

- **G-U64-1 — CLOSED in cycle 26.** Forgot-password URL pinned
  in core (`http://secondlife.com/account/request.php`, http as
  shipped); button built in the LINKS row + Account menu, opens
  externally via `NSWorkspace.open`.
- **G-U64-2 — ToS age floor unverified.** DOB is collected by
  the page; the landing chunk checks the live ToS page.
- **G-U64-3 — Unverified-account login error unpinned.** The
  normal failure path shows whatever the grid returns.
- **G-U64-4 — Firestorm 7.2.5 re-check owed.** Survey: no
  in-viewer join floater in 7.2.5 (links out instead).
- **G-U64-5 — Scheme case behaviour unpinned.** Spec matches
  case-sensitively; one-place flip if the landing session
  finds otherwise.
- **G-U64-6 — Username containing a literal `/`.** `%2F`
  decodes inside the segment; SL usernames cannot contain
  `/`, so the normal login validation rejects it — harmless,
  confirm against the official handler at landing.
- **G-U64-12 — Shell-side gate drift.** If the base's
  `isSecondLifeLoginServer` rule ever changes, this copy must
  follow in the same session. (Plus the `isSecondLife`
  substring hazard above — a follow-up, not this chunk.)
- **No live join leg** — JOE-GATED, never attempted by an
  agent. The live gate is: the window loads the real JoinURL
  on Joe's Mac and the prefill path is exercised with
  credentials Joe supplies.
