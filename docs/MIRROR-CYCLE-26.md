# Mirror cycle 26 — macOS (U-64 core wiring + Forgot Password)

2026-12-01, ~05:25–05:50 CST. Target: U-64 in-viewer account
creation, CORE LANDED in linkpoint-base remote main `cad23e48`
(record commit; core commit `0f915818`, tree `002f389d`,
2026-12-01T11:19:43Z; landing record docs/WORK-QUEUE.md:2297).
Core surface pinned against remote main `0f915818` via the
GitHub API/raw (tree call + blob shas `ff89973b…` /
`6b0b2e07…`), never from the local base-seed clone alone.
Base-seed untouched (read-only reference; U-65 is next; the
Windows-loop Session 2 flag still blocks base-seed ops pending
Joe's plain-words go).

## Chunk done

**U-64 core wiring + FORGOT PASSWORD? — macOS shell-side piece
LANDED** — pushed to Kaleaon/linkpoint-mac main at
`23a7f1a07c2df6535b90acde7ffb6676fcd700c3` (local `5f62b4d0`,
tree `16dde02e16a1ac58bed77cbf648151b892129245`, parent remote
head `d7c51db4275f2d22d618b1f4e21fb8a4ff873a90` re-read into a
variable immediately before pushing, remote tree verified ==
local parent tree `be06cc4b069cdb356efbf97a0dae55234985526c`
before pushing — the remote head had moved to `d7c51db4`
("Mirror cycle 25: record pushed shas", tree-identical to the
local parent, so the chain was re-based onto it with no content
clobbered; first push attempt PATCHed the existing `main` ref
directly, no 422 — `api_push_generic.py` PATCHes first; remote
main re-verified after, head `23a7f1a0`).

- `Linkpoint/AccountCreation.swift` —
  - the gate now CALLS the core gate:
    `JoinFlow.shared.isAccountCreationAvailable(grid:
    LinkpointBase.Grid(key:label:loginUrl:))` — the exact
    spelling is a TODO(first-Xcode-build) pin (follows the
    in-repo `LoginClient.shared.hashPassword` /
    `LinkpointBase.Grid(key:label:loginUrl:)` patterns; the
    framework binary is not present here and there is no Xcode
    compile, so the spelling is unproven until the first Xcode
    build — recorded, not faked). The host-or-subdomain rule is
    kept as the oracle the call must satisfy. G-U64-12 CLOSED:
    the cycle-20 transliteration is gone, so the gate can no
    longer drift from the base's rule.
  - `MacJoinEndpoints` gains `forgotPasswordURL`
    (`http://secondlife.com/account/request.php`, http as
    shipped — G-U64-1 CLOSED). The five constants are
    byte-identical to core's (verified against the remote blob).
  - `macOpenForgotPasswordExternally()` / `macOpenURLExternally(_:)`
    (`NSWorkspace.open`) — external browser, never a floater.
  - the bridge parser is re-shaped to core `JoinFlow.parse`
    exactly, fixing all four cycle-20 divergences: scheme
    case-insensitive (path/action words stay lowercase exact);
    segments past the password IGNORED; D64.3 blank-username /
    empty-password refusal; malformed `%` fails the parse
    (new strict `macUnescapeSegment`, scalar-wise like core;
    `+` stays `+`; `%2F` split-then-decode kept). The parser
    stays transliterated (no in-repo pattern pins how a Kotlin
    sealed interface crosses to Swift — would-be spelling
    recorded as a TODO pin, never faked).
- `Linkpoint/LoginViewModel.swift` — `isForgotPasswordVisible`
  (same core gate as create-account); `isCreateAccountVisible`
  doc updated to name the core gate.
- `Linkpoint/LoginView.swift` — LINKS section gains a
  `Forgot Password?` button (same gate, disabled while logging
  in, opens externally).
- `Linkpoint/LinkpointApp.swift` — Account menu gains
  `Forgot Password?…` (same gate + disabled once logged in).
- `docs/ACCOUNT-CREATION-MACOS.md` — cycle-26 section (below in
  that file).
- Test vectors:
  `~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/test-vectors/cycle26-macos-u64-vectors.py`
  (C1–C15 mirroring core JoinFlowTest's 15 tests + T1–T20
  re-run) and `cycle26-macos-check.py` (balance + pbxproj).

## Verification

- **Vectors: 120/120** (`cycle26-macos-u64-vectors.py`) — the
  15 core tests mirrored (incl. the four fixed divergences as
  C7/C8/C9/C11b, the evil-host gate cases, and D64.6 failure
  surfacing via `mapFailure`) + T1–T20 re-run (T15 changes
  meaning: extra segments are now IGNORED per core, not
  rejected).
- **Balance + pbxproj:** all 44 Swift files balanced by the
  proper mode-stack scanner; pbxproj 110 definitions / 110
  unique ids, 0 duplicated, 0 dangling, 0 unreferenced, all 44
  Swift files on disk have Sources entries (no new files this
  cycle, so no pbxproj change).
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP
  404 = grid listening). No live leg — no live join (JOE-GATED,
  never attempted by an agent), no `ViewerSession`, no world
  view.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB floor;
  source-only, no downloads).
- **Base-seed untouched**; no WORK-QUEUE claim; no iOS code
  written, linkpoint-apple untouched; no shared Apple STATE.md
  edit (iOS owns it this cycle).

## Not verified (needs real Apple tooling)

- No Xcode compile here — the `JoinFlow.shared` gate call, the
  `LinkpointBase.Grid` construction, and the `NSWorkspace`
  import are TODO(first-Xcode-build) pins. No Simulator/device
  run, no live join leg. Apple-side status UNVERIFIED-ON-APPLE.
- The URL constants and the parser are transliterations, not
  core calls (see above) — the first Xcode build reads the
  generated header and replaces them if the consts / sealed
  interface export cleanly.

## Honest gaps (recorded, not hidden)

- **FOLLOW-UP — `LinkpointGrid.isSecondLife` still a substring
  check.** Its one remaining use is the 16-char password
  truncation in `LinkpointBaseLoginService.hashPassword`
  (`truncate: grid.isSecondLife`): a grid at
  `notlindenlab.com` would wrongly get Linden truncation (and
  a Linden-hosted custom grid via the core gate is fine — the
  gate and the truncation now disagree on evil hosts). Not
  rewritten here per the brief (login-path code outside this
  chunk); its fix is one line —
  `truncate: macIsSecondLifeLoginServer(grid.loginUrl)` — owed
  to its own session.
- **G-U64-2 — ToS age floor unverified.** DOB is collected by
  the page; the landing chunk checks the live ToS page.
- **G-U64-4 — Firestorm 7.2.5 re-check owed.** Survey: no
  in-viewer join floater in 7.2.5 (links out instead).
- **G-U64-6 — Username containing a literal `/`.** `%2F`
  decodes inside the segment; SL usernames cannot contain `/`,
  so the normal login validation rejects it — harmless,
  confirm against the official handler at landing.
- **Core quirk carried:** `JoinFlow.unescape` decodes `%C3%A9`
  as two Latin-1 chars; the Swift `macUnescapeSegment` mirrors
  core exactly (scalar-wise), so the quirk is shared, not
  fixed here.
- **No live join leg** — JOE-GATED, never attempted by an
  agent. The live gate is: the window loads the real JoinURL
  on Joe's Mac and the prefill path is exercised with
  credentials Joe supplies.

## Next target

U-65 (next in NEW-VERSION-DESIGN.md work order) when the mirror
cycle picks it; the `isSecondLife` truncation follow-up above is
the outstanding macOS-side item from this cycle.
