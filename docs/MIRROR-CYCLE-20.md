# Mirror cycle 20 — macOS: U-64 in-viewer account creation

**Date:** 2026-12-01 ~02:25–02:45 CST
**Target:** U-64 in-viewer account creation (design §14),
mirroring Windows loop session 175's WinUI 3 shell spec
(`u64-account-creation-spec.md`, §§0–14, 675 lines).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (see Push).

## Pins (Windows spec, read in full first)

- `LLPanelLogin::onClickSignUp` → `LLFloaterJoin` (1024×768,
  single instance, no title/close/minimize/resize, centred,
  scroll-wrapped, `trusted_content` off, screen darkened 0.8);
  `LLMediaCtrl` loads JoinURL `https://join.secondlife.com/`.
- Bridge `secondlife:///app/floaterjoin/{ACTION}` — `close`
  hides; `tos` / `tc` / `privacy` open separate `web_modal`
  floaters (ToS `https://lindenlab.com/tos`, T&C
  `https://lindenlab.com/legal/second-life-terms-and-conditions`,
  Privacy `https://lindenlab.com/privacy`);
  `join/<username>/<password>` fills the login panel's
  username + password fields, sets remember-name +
  remember-password, enables login — user then logs in normally;
  the join password must NEVER reach the log.
- Gating: LINKS row visible ONLY on Linden system grids
  (`isSecondLifeLoginServer`, base `Login.kt:139–143`); on
  OpenSim/custom grids the button does not exist.
  Forgot-password opens externally, URL UNPINNED (G-U64-1 —
  button is spec-only until pinned). ONE endpoint, the JoinURL
  web page — no signup API client; the legacy Registration API
  is NOT the viewer path and must not be built against.
- Corrections K-U64-1–5: gate is `isSecondLifeLoginServer`;
  `lp_grid_create_account` is the offline-grid feature, NOT
  reused; every shell keeps Esc + a labelled CLOSE;
  remember-password has no M2 effect; no canonical LCARS code
  — modal over `LOGIN · 4010`.

## What landed

- `Linkpoint/AccountCreation.swift` (new) — `MacJoinEndpoints`
  (the four pinned URLs); `macIsSecondLifeLoginServer`
  (host-or-subdomain, case-insensitive);
  `macParseFloaterJoinURL` (split-first-then-percent-decode,
  exactly-two-segments for `join`, empty username rejected,
  unknown actions ignored, case-sensitive);
  `macSplitJoinUsername` (verbatim first-space split; single
  username takes the base `parseName` "Resident" default);
  `MacJoinLegalSheet`; `macJoinAllowsNavigation`.
- `Linkpoint/JoinView.swift` (new) — `MacJoinWebView`
  (WKWebView + `WKNavigationDelegate` coordinator, no-log);
  `MacJoinView` (JOIN window: loading, honest failure +
  RETRY + CLOSE, rejection/blocked lines, Esc + CLOSE);
  `MacJoinLegalSheetView` (ToS/T&C/Privacy sheets, no bridge
  interception inside a sheet).
- `Linkpoint/LoginViewModel.swift` — `isCreateAccountVisible`;
  `applyJoinPrefill` (form fields only; profile-only save,
  no Keychain hash; deliberately does NOT select the account —
  the view's onChange would wipe the prefilled password).
- `Linkpoint/LoginView.swift` — LINKS row (CREATE ACCOUNT
  below PASSWORD, gated, hidden never greyed, disabled while
  logging in). FORGOT PASSWORD? NOT built (G-U64-1).
- `Linkpoint/LinkpointApp.swift` — `Window(id:
  "create-account")` (single instance, 1024×768, centred);
  Account-menu "Create Account…" (Ctrl+⌘+J, same gate,
  disabled once logged in).
- `docs/ACCOUNT-CREATION-MACOS.md` (new parity spec) — the
  pins, the macOS translations, the `isSecondLife` substring
  drift hazard, verification, gaps.
- `Linkpoint.xcodeproj/project.pbxproj` — 2 new sources
  (`AccountCreation.swift`: build file `...00000029`, file ref
  `...0000002A`; `JoinView.swift`: build file `...0000002B`,
  file ref `...0000002C`, above the verified section maxima
  0x27 / 0x28).
- README status updated.

## Evidence checked

- **Lock:** Apple loop session 358 COMPLETE 02:21 CST — clear;
  no loop session in flight in the mac tree. Shared Apple
  STATE.md NOT edited (iOS owns it this cycle). MIRROR-STATE.md
  NOT edited (parent owns it).
- **Balance + pbxproj:** all 39 Swift files brace/paren/
  bracket-balanced by the proper mode-stack scanner (strings
  with `\ (...)` interpolation + comments handled); pbxproj 98
  definitions / 98 unique ids, 0 duplicated, 0 dangling, all
  39 Swift files on disk have Sources entries, none orphaned
  (`hidden_files/test-vectors/cycle20-macos-check.py` in the
  Apple goal).
- **Test vectors:** 57/57 by Python transliteration of the exact
  Swift logic (`hidden_files/test-vectors/cycle20-macos-u64-vectors.py`
  in the Apple goal) — T1–T16 bridge goldens, T13 gate hosts
  incl. both evil hosts, T14 verbatim single username, T17
  grid-switch gating, T18 prefill discipline (static), T20
  state machine. T19 N/A on macOS (WKWebView is a system
  framework — no runtime-missing branch exists).
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP
  404 = grid listening). No live leg — no live join, no live
  `ViewerSession`, no world view; the specs are vector-verified
  only. No live-socket MockGrid tests.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB
  floor; source-only, no downloads).
- **Base-seed untouched** (U-63 in flight there; Session 2
  flag blocks base-seed ops); no WORK-QUEUE claim; no iOS code
  written, linkpoint-apple untouched.

## Push

- Local commit (code): `962d819` ("Mirror cycle 20: U-64
  in-viewer account creation (macOS)"), parent local `33e2fa1`.
  8 files, +941/−1.
- Remote head re-read into a variable immediately before
  pushing: `41f4475e75708403dd293d4088f6375bd2d3f958` (the
  cycle-19 record commit; remote tree `1278711c...` == local
  parent tree — no clobber). The brief's stated head `41f4475e`
  was correct.
- Pushed via PAT + Git Database API (`api_push_generic.py`):
  8 blobs, remote tree `4f457b43` == local tree, ref updated
  directly (no 422).
- Remote main re-verified after: head `d41ef45ce0123faa41ebef7c81adaccdd7cf6494`,
  tree == local, parent correct.
- Docs push: this record (`docs/MIRROR-CYCLE-20.md`) is
  committed and pushed separately: local `f3a30ba`, remote
  `5a335c1a70a8592ed5466265841492cfe112da34` (tree `776bacd6`
  == local, parent `d41ef45c`, ref updated directly, no 422;
  remote head re-verified after).

## Not verified (needs real Apple tooling)

- No Xcode compile here — the WKWebView /
  `WKNavigationDelegate` shape, the scheme-handler
  registration, and the WebKit framework link are
  TODO(first-Xcode-build) pins. No Simulator/device run, no
  live join leg. Apple-side status UNVERIFIED-ON-APPLE.

## Honest gaps (recorded, not hidden)

- **G-U64-1 — Forgot-password URL unpinned.** Button not
  built; pin from the official viewer at landing.
- **G-U64-2 — ToS age floor unverified.** Landing chunk checks
  the live ToS page.
- **G-U64-3 — Unverified-account login error unpinned.**
- **G-U64-4 — Firestorm 7.2.5 re-check owed.**
- **G-U64-5 — Scheme case behaviour unpinned.**
- **G-U64-6 — Username containing a literal `/`.**
- **G-U64-12 — Shell-side gate drift**, plus the
  `LinkpointGrid.isSecondLife` substring hazard found this
  cycle (passes `notlindenlab.com` / `lindenlab.com.evil.example`)
  — a follow-up should replace that heuristic with
  `macIsSecondLifeLoginServer`; out of this chunk's scope.
- **No live join leg** — JOE-GATED, never attempted by an
  agent.

## Gate note for the 20-min loop

Remote head is now TBD (re-created commit; local HEAD has the
same tree) — next session must re-read remote head before any
push, per the push-race rule. U-63 is IN PROGRESS in base (main
session) — this loop stays read-only on base-seed.
