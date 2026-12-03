# Mirror cycle 90 — macOS — PR #12 accessible form controls + live-region semantics

Cycle 90, 2026-12-03 ~00:22 CST. Target: Linkpoint-Android merge
`6f17fea9f6b381686a625aaa91f3b73d0605177c` (PR #12 "feat(a11y):
add accessible form controls and live-region semantics across
Compose UI", parents `0fb524a8` + `b3a47522`, merged
2026-12-03T03:27:03Z = 21:27:03 CST Dec 2; 19 files, +1815/−651,
8 commits, author google-labs-stitch[bot]), read in full from the
GitHub API by the macOS leg itself — never briefed from a summary
alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c90-ref-android/`
(`compare.json` + `commit-6f17fea9.json`, `AccessibleControls.kt`
blob `475804da`, `AccessibleControlsTest.kt` blob `8bf443b5`,
`ChatScreen.kt` blob `9bc9b3ce`, `LinkpointLoadingState.kt` blob
`8bc70514`, `LoginScreen.kt` blob `27a66b38`,
`TeleportModalSheet.kt` blob `704b3641` — all six blob SHAs
recomputed and matching the compare JSON exactly; the remaining
patches from the compare JSON, which verified ahead 9 / behind 0,
merge base `0fb524a8`). WCAG 2.2 SC 4.1.2, 1.3.1, 3.3.2 + SC 4.1.3,
3.3.1, 1.4.1, 1.4.3, 1.4.11. RESTRICTION (s287): PR #6's merge
`9d206282` was NOT fetched, checked out, read, or mirrored in any
form; the XR push is untouched.

## Lock

Shared Apple STATE.md last marker session 494 COMPLETE ~00:17
CST — clear. The shared Apple STATE.md was NOT edited this cycle
(the iOS leg owns it this cycle, per precedent — avoids an append
race). Remote mac head re-read fresh at cycle start via the
GitHub API (`/repos/Kaleaon/linkpoint-mac/branches/main`):
`93d543921d417d85e14b43c02a69bb1be8329fbe`, tree
`bf18c9d47acb5b7b724e5886a28d619fdc94d7f9` (the cycle-89
follow-up).

## Sync (done first, before writing anything)

Local mac-seed HEAD was still `c40ef47` (the stranded cycle-88
record — see below), 3 commits behind remote head `93d54392`.
Synced BEFORE writing: the stranded record was preserved on a
local branch (`stranded-c88-record`, at `c40ef47`), then
mac-seed was reset to the cycle-89 worktree's HEAD `41843c6`
(tree `bf18c9d4` == remote head tree, verified by gh.py
readback). No push of `c40ef47`. The work below is built on
that synced tree.

## Stranded record (NOT touched this cycle)

The cycle-88 record commit `c40ef47` (parent `8927ad6`, tree
`142c8661`) is local only; its push was BLOCKED by a security
check (exact wording unrecovered), recovery conditional on Joe's
go-ahead (still pending, no reply through 00:08 CST). This cycle
does NOT push `c40ef47`, does NOT attempt the cycle-88 record
recovery, and does NOT re-report it. It is preserved on the
local branch `stranded-c88-record`.

## What landed

The PR #12 a11y contract, translated to macOS parameters
(keyboard-first tab order, Return submits, Escape dismisses;
multi-window resizable desktop UI + menu bar; VoiceOver via
SwiftUI accessibility — one element per control with label +
value + traits; polite vs assertive live regions;
domain-formatted slider values; chat coalescing with
"You"/"Incoming" prefixes + 1500 ms window; progress +
milestone semantics; contrast re-measured on the macOS
surfaces). Spec in `docs/ACCESSIBILITY-CONTROLS-MACOS.md`.
Files (1 new Swift + 6 modified Swift + pbxproj + 2 docs, all
in Kaleaon/linkpoint-mac only):

- NEW `Linkpoint/MacAccessibleControls.swift` — slider units +
  formats, switch/checkbox/radio rows (48 pt, one VoiceOver
  stop each), labeled slider, live-region + progress helpers,
  teleport milestones + colors, chat formatting + coalescer,
  milestone row.
- `Linkpoint/LoginView.swift` — checkbox row, assertive error,
  polite login progress, polite MFA prompt + assertive MFA
  error, polite custom-start validation.
- `Linkpoint/TeleportProgressView.swift` — milestone row,
  determinate progress semantics, polite status, assertive
  error; `resolvedTheme` is a required parameter.
- `Linkpoint/SessionView.swift` — appearance environment
  object; passes `appearance.resolved` to the teleport
  section.
- `Linkpoint/LinkpointApp.swift` — teleport window passes
  `appearanceStore.resolved`.
- `Linkpoint/MacGroupChatView.swift` — merged transcript rows
  with the trunk's row announcement, "You" for outgoing
  senders, coalescer ingest + polite announcement line.
- `Linkpoint/DirectorView.swift` — keyframe FoV slider is now
  a `MacLabeledSlider` (30...120°, step 1, spoken "60°").
- `Linkpoint.xcodeproj/project.pbxproj` — new file claims the
  `0100` ids (next after `FF`).
- NEW `docs/ACCESSIBILITY-CONTROLS-MACOS.md` — parity spec
  (decisions D-R90-1..8, divergences D90.1..8, trunk screen →
  macOS host map, findings F90.1..8, open items O-R90-1..6,
  base follow-ups BF-R90-1/2).
- `docs/MIRROR-CYCLE-90.md` — this record.

## What is spec-only (never faked as landed)

The trunk's other 14 screens map to macOS hosts in the parity
spec's table; all but the four above are SPEC-ONLY (no host yet,
or the host's migration is a follow-up). In particular: no live
local-chat surface yet (the coalescer core is landed, wired to
group chat); no script-permission banner; no grid mute list
(`mutedIds` is empty until one exists); no milestone stage
icons (no pinned SF Symbol mapping); `worldTextInputFocus`
has no macOS host (base follow-up BF-R90-1).

## Push

- Code: local `LOCAL_CODE_SHA`, remote `REMOTE_CODE_SHA`, tree
  `LOCAL_CODE_TREE` (parent = remote head `93d54392`).
- Record: local `LOCAL_RECORD_SHA`, remote `REMOTE_RECORD_SHA`.
- Follow-up: local `LOCAL_FOLLOWUP_SHA`, remote
  `REMOTE_FOLLOWUP_SHA` (remote head after this cycle).

Verified by independent gh.py readback after each push
(parents + trees + file lists); remote head re-read fresh
immediately before pushing, remote tree verified == local
parent tree before pushing, ref PATCHed for main.

## Verification

- `cycle74-macos-vectors.py` Part R (fixed name, extended in
  place): trunk pins (merge `6f17fea9`, compare JSON, 6 blob
  SHAs recomputed), Python mirrors of the slider formats,
  milestone resolution, milestone colors across all 240
  palette × layout combinations (re-measured on the macOS
  builder — the trunk's 240-combination claim is NOT carried
  over), chat formatting, the coalescer (the trunk's 8th test,
  step for step), Swift view pins, pbxproj 100-claim pins,
  balance pins, and the OpenSim leg. Result: **16495 passed, 0
  failed** (`python3 cycle74-macos-vectors.py`, tree mode,
  before the code push; the run also rolled forward nine
  stale pbxproj live-max pins (FF → 100), five stale
  164-count pins (→ 165), and made Part P's cycle-88 record
  reads stranded-aware — the record lives only on the local
  branch `stranded-c88-record`, so the pins now read it from
  there and pin the on-disk gap honestly).
- OpenSim probe: grid answering HTTP 404 on 127.0.0.1:9000.
- No Xcode compile — Apple proof pending. No live VoiceOver
  leg — no shell has run one.

## Still open

- O-R90-1 (grid mute list for chat), O-R90-2 (milestone
  icon SF Symbols), O-R90-3 (Settings-pane migration),
  O-R90-4 (live local-chat surface), O-R90-5 (script-permission
  banner), O-R90-6 (first Xcode build + live VoiceOver leg);
  BF-R90-1/2 (base follow-ups, recorded only).
- Cycle-88 record `c40ef47` still stranded locally (branch
  `stranded-c88-record`); recovery conditional on Joe's
  go-ahead.
- s287: PR #6 merge `9d206282` still pending Joe's go-ahead.
- Disk 53 GB free, BELOW the 55 GB floor (already reported
  once — do not re-report). Source-only work; no downloads.
