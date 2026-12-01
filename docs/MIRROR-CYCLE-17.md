# Mirror cycle 17 — macOS: teleport progress UI + session-adapter wiring

**Date:** 2026-12-01 ~00:56–01:20 CST
**Target:** Teleport progress UI — the shell UI layer on top of the
cycle-15 retryTeleport epoch-guard pieces (session-adapter wiring of
the cycle-15 teleport store + the menu/window surface).
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main `d7c33946` (code).

## Corrections applied (from the Android spec, cycle 17)

The brief's phase list did NOT match the trunk enum. Verified by
direct read (`model/Models.kt:105-113`): INITIATING, CONTACTING,
PREPARING, ARRIVING, COMPLETED, FAILED, CANCELLED. There is NO
LOOKING_UP phase (map-name lookup runs inside `teleport()` while the
phase is INITIATING), NO REQUESTED phase (`sendTeleportRequest` is
instant; nearest observable is CONTACTING), and NO IN_PROGRESS phase
(PREPARING then ARRIVING). The panel mirrors the TRUNK enum — the
cycle-15 macOS store already did, so no store correction was needed
(verified: `MacTeleportPhase` has exactly the seven trunk cases;
cycle-15 vectors re-run 63/63).

- **COMPLETED auto-clear is DECIDED:** the trunk clears COMPLETED
  after a literal `delay(500)` (`ViewerSession.kt:371-376`, unnamed
  literal). The adapter implements exactly that 0.5 s delay. The OPEN
  decision is ONLY whether FAILED/CANCELLED should also auto-clear
  and at what value (`pendingTerminalAutoClearTimeout == nil` —
  undecided; terminal failure states stay until dismissed). The 500 ms
  is not presented as undecided anywhere, and it is not changed.
- **RETRY HOME gated to FAILED:** the trunk's retry renders always,
  including mid-flight (a real hardening gap found by the Android
  cycle-17 work). This panel gates Retry — home branch included — to
  `phase == .failed`; a gated-out retry returns `.notRetryable`
  (new `MacTeleportRetryResult` case, the only change to the cycle-15
  store file — 5 added lines) and touches nothing.
- **Landmark retry pending the core export:** there is NO
  session-level landmark teleport verb in the trunk (wire message
  exists, no `ViewerSession.teleportToLandmark`). Both
  `launchNamedRegionRetry` and `launchLandmarkRetry` return
  `.pendingCoreExport` and start nothing — never faked.

## What landed

- `Linkpoint/TeleportSessionAdapter.swift` (new) —
  `MacTeleportSessionAdapter`: per-session adapter wrapping the
  cycle-15 `MacTeleportSessionStore`. Publishes the snapshot on
  demand; gates Retry (FAILED only, home included) / Cancel
  (in-flight only) / Dismiss (terminal only); session-cycle feed
  points (`start`, `noteProgress`, `noteFailure`, `noteCompleted`,
  `beginRegionLookup`, `noteLookupFailure`, `failReissue`); the retry
  re-issue seam (`pendingReissue` + `attachReissueHandler`); the
  core-flow seam (`refreshFromCore`, no-op while
  `coreTeleportSessionAvailable == false`); named-region / landmark
  launch seam (always `.pendingCoreExport`); the trunk's 500 ms
  COMPLETED auto-clear scheduled once per COMPLETED observation.
- `Linkpoint/TeleportProgressView.swift` (new) — the progress panel:
  phase (trunk names), destination ("Home" for home teleports),
  region, attempt id (debug only), elapsed time (1 s tick, frozen at
  `completedAt`), progress bar, status / error, Retry / Cancel /
  Dismiss. Return submits in its own window; Escape dismisses.
- `Linkpoint/LinkpointApp.swift` — teleport adapter at app level,
  WindowGroup `"teleport"` (resizable, 480×400), Teleport menu
  (status line + detail + "Teleport Window", Ctrl+⌘+P, disabled
  before login); `SessionView` now takes the adapter.
- `Linkpoint/SessionView.swift` — the panel as a session-window
  section (`submitOnReturn: false`, so Return stays Log Out's), a
  Teleport button (Ctrl+⌘+P), and `teleportAdapter.resetOnDisconnected()`
  in Log Out.
- `Linkpoint/TeleportSession.swift` — one amendment: the
  `.notRetryable` case (see above). `git diff 376830a` on the file
  shows only those 5 added lines — the cycle-15 epoch guard stands
  unchanged.
- `Linkpoint.xcodeproj/project.pbxproj` — 2 new sources
  (`...00000022`/`...00000023` build files, `...00000023`/`...00000024`
  file refs, above the verified section maxima 0x21 / 0x22).
- `docs/TELEPORT-UI-MACOS.md` — parity spec (surface table with
  file:line pins, vectors U1–U12, macOS parameters, deviations,
  honest gaps). README status updated.

## Evidence checked

- **Lock:** Apple loop session 353 COMPLETE 00:22 CST and mirror
  cycle 16 COMPLETE 00:52 CST — clear; no loop session in flight in
  the mac tree. Shared Apple STATE.md NOT edited (iOS subagent owns
  it this cycle). MIRROR-STATE.md NOT edited (parent owns it).
- **Cycle-15 piece stands:** `git diff 376830a` on
  `TeleportSession.swift` is exactly the 5 added `.notRetryable`
  lines; `MeshLod.swift` untouched this cycle.
- **Balance + pbxproj:** all 33 Swift files brace/paren/bracket-
  balanced by the proper mode-stack scanner (strings with `\(...)`
  interpolation + comments handled); pbxproj 86 definitions / 86
  unique ids, 0 duplicated, 0 dangling, all 33 Swift files on disk
  have Sources entries, none orphaned
  (`hidden_files/test-vectors/cycle17-macos-check.py`). Scanner
  note: the two-tab-indent definition test (cycle-16's
  TargetAttributes false positive counted as a definition under an
  `isa`-in-block test — HEAD has 82 real definitions, not 83; the
  cycle-16 "83" included that key. This checker's 86 = 82 + 4 new.)
- **Test vectors:** teleport-UI vectors 71/71 by Python
  transliteration of the exact Swift adapter + store logic
  (`hidden_files/test-vectors/cycle17-macos-teleport-ui-vectors.py`)
  — U1 trunk phase names, U2 destination display, U3 retry gate
  incl. home mid-flight, U4 cancel/dismiss gates, U5 dismiss,
  U6 elapsed, U7 500 ms COMPLETED auto-clear + stale-timer no-op +
  FAILED persists, U8 guarded lookup failures, U9 re-issue seam,
  U10 launch pending, U11 core seam + reset, U12 status lines.
  One vacuous check caught and removed before running (a U9
  `or True` tautology — replaced with the deterministic
  second-retry assertion). Cycle-15 vectors re-run: 63/63.
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP 404
  = grid listening). No live leg — no live `ViewerSession`, no
  teleport send; the adapter + panel are vector-verified only. No
  live-socket MockGrid tests.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB floor;
  source-only, no downloads).
- **Base-seed untouched** (U-62 in flight there, flag-blocked); no
  WORK-QUEUE claim; no iOS code written, linkpoint-apple untouched.

## Push

- Local commit `5a52567` ("Mirror cycle 17: teleport progress UI +
  session-adapter wiring (macOS)"), parent local `a47a03c`.
- Remote head re-read into a variable immediately before pushing:
  `27350ca64229c2150bf66d660d9f0e908122862d` (the re-created cycle-16
  docs commit; remote tree `75c21955...` == local parent tree — no
  clobber). Note: the brief's stated head `27350ca6` was correct;
  cycle 16's doc had recorded the earlier `25c2eb78` code push.
- Pushed via PAT + Git Database API (`api_push_generic.py`): 7 blobs,
  remote tree `99949e0f` == local tree, ref PATCHed (no 422).
- Remote main re-verified after: head `d7c33946`, tree `99949e0f`
  == local, parent `27350ca6` correct.
- Docs push: remote main `d7b5a5c8` (local `412967c`, tree `ad2f77ba`,
  parent remote head `d7c33946` re-read into a variable immediately
  before pushing; ref PATCHed, no 422; remote head re-verified after,
  tree == local, parent correct).

## Not verified (needs real Apple tooling)

- No Xcode compile here — the framework module name, the
  `Grid` / `ProgressView` / keyboard-shortcut shapes, the 1-second
  elapsed timer, and the WindowGroup wiring are TODO(first-Xcode-
  build) pins. XCFramework not built; no Simulator/device login run
  or live teleport observation. Apple-side status UNVERIFIED-ON-APPLE.

## Honest gaps (recorded, not hidden)

- No live teleport leg (see above); core `teleportSession` flow
  observation not pinned and the base flow does not exist yet
  (base s236 port is the base loop's job, not landed).
- Named-region / landmark retry launch pending the core export.
- FAILED / CANCELLED auto-clear undecided (OPEN).
- No orbit / teleport-target controls (U-66 territory).

## Gate note for the 20-min loop

Remote head is now `d7c33946` (re-created commit; local HEAD
`5a52567` has the same tree) — next session must re-read remote head
before any push, per the push-race rule. U-62 is IN PROGRESS in base
(main session) — this loop stays read-only on base-seed.
