# Mirror cycle 15 — macOS retry-teleport epoch guard + LOD rounding fix (Dec 1, 2026)

Mirror target: **retry-teleport race hardening**, LANDED in
Linkpoint-Android remote main `37e6d3af` (local `98bcf30`, tree
`ef99f971`; Android sessions 236/237 COMPLETE ~00:15 CST Dec 1,
2026). Capture note read in full:
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/retry-teleport-race-s236.md`;
the landed Android code verified in the trunk (read-only
reference) at `ViewerSession.kt:84-86, 298-418, 1017-1035`,
`model/Models.kt:105-136`, `TeleportSessionLifecycleTest.kt`
(5/5). MIRROR-STATE.md's cycle-14 note already flagged this
as the next cycle's target.

## Result: LANDED — teleport-session epoch-guard model + LOD rounding fix

- Code pushed to remote main `022f8d85e8eb91de04b3a27022363b6ef633f856`
  (local `376830a`, tree `ed82e42ccc3a29eb5d94707706daa52ce7b10c79`,
  parent remote head `6cc0245b768642b0ae9819895e4077f97f4a49e4`
  read into a variable immediately before pushing — remote tree
  `f590b89ec6cdc58ac38a719022d96362b53b39c8` == local parent tree,
  no clobber; ref updated by the pusher, no 422; remote head
  re-verified after the push: head `022f8d85`, tree `ed82e42c`
  == local, parent `6cc0245b` correct).
- Docs pushed to remote main `2a784d30c31f20ab15d774e61100d7fa8ccfeddb`
  (local `223b038`, tree `3e9c9e46ce7076c8fc7bf64cccc685b60a09f0bc`;
  parent remote head `022f8d85e8eb91de04b3a27022363b6ef633f856`
  re-read into a variable immediately before pushing, remote tree
  verified == local parent tree before pushing; ref updated by
  the pusher, no 422; remote head re-verified after).

## What landed

- `Linkpoint/TeleportSession.swift` (new) — `MacTeleportPhase`
  (seven phases, lowercase wire names), `MacTeleportSessionState`
  (`attemptId: Int64 = 0`), `MacTeleportRetryResult`
  (noSession / failedDisconnected / restarted), and
  `MacTeleportSessionStore`: monotonic attempt epoch
  (`NSLock`-guarded counter), `startTeleportSession`,
  `updateTeleportProgress` (clamp 0...100, nil-session creation,
  blank-status keeps text), guarded `failTeleportSession`
  (stale id no-op, guarded nil no-resurrect, unguarded legacy
  fabricate-on-null), `completeTeleportSession` +
  `clearCompletedSession` (500 ms delay owned by the wiring,
  clear guarded to COMPLETED), `cancelTeleportSession`,
  synchronous disconnected `retryTeleport`, and
  `beginRegionLookup` / `failRegionLookup` threading the
  attempt id on the lookup-failure paths. Pure model
  (Foundation only) — no live session, no UI, no network.
- `Linkpoint/MeshLod.swift` (rounding fix) — `.rounded(
  .toNearestOrEven)` → `.rounded()` (half away from zero =
  the viewer's `ll_round` floor(x+0.5), cycle-14 settlement),
  comment re-pinned with the deliberate trunk deviation.
- `Linkpoint.xcodeproj/project.pbxproj` — 1 new source
  (`...00000021`), 31 Swift files total.
- `docs/RETRY-TELEPORT-MACOS.md` — parity doc (source pins,
  full base/Android surface table with file:line pins,
  vectors, macOS parameters, deviations, honest gaps, the
  rounding-fix fold-in).
- README status updated.

## Evidence checked

- **Lock:** Apple loop session 352 COMPLETE 23:55 CST and
  Mirror cycle 14 — iOS COMPLETE 23:59 CST — both markers
  have completion lines, so the lock did not apply and this
  cycle proceeded. This cycle writes nothing to the Apple
  tree or the shared Apple STATE.md (the iOS subagent owns
  that edit this cycle). STATE.md NOT edited this cycle.
  mac-seed tree clean at start (HEAD `e98fc9a`, main).
- **Base surface:** base-seed untouched (U-62 in flight there,
  flag-blocked); no WORK-QUEUE claim; no iOS code written,
  linkpoint-apple untouched; Android trunk read-only.
- **Balance + pbxproj:** all 31 Swift files
  brace/paren/bracket-balanced by the proper mode-stack scanner
  (strings with `\(...)` interpolation + comments handled);
  pbxproj 81 ids defined, 0 dangling; all 31 Swift files on disk
  have Sources entries, none orphaned
  (`hidden_files/test-vectors/cycle15-macos-check.py`).
- **Test vectors:** teleport vectors 63/63 by Python
  transliteration of the exact Swift store logic
  (`hidden_files/test-vectors/cycle15-macos-teleport-vectors.py`)
  — R1–R5 epoch + guarded fail (Android tests 4 + 5), R6–R9
  retry (Android test 3: synchronous disconnected fail,
  no-session, connected restart, home branch), R10–R12 lookup
  threading / cancel / complete-clear, R13–R15 progress
  creation / clamping / fail-keeps-id.
- **Rounding-fix re-run:** cycle-13 LOD vectors 90/90 and
  cycle-14 LOD UI vectors 69/69 (was 66 — T11 now also asserts
  the lodName, "medium_lod" for detail 2), no regression
  beyond the two intended tie changes. CORRECTION found by
  the re-run: the cycle-14 note that "an F32 can't hold 0.065
  exactly, so the tie is unreachable" was wrong in the scaled
  domain — f32(0.065)×100 is exactly 6.5 and f32(0.245)×100
  exactly 24.5 — so the fix changes tan 0.065 (detail 1 → 2)
  and tan 0.245 (detail 2 → 3), into agreement with the spec
  T7 table. Real behaviour change on those two inputs, not
  just contract parity; recorded in `MeshLod.swift`, the
  parity doc, and the LOD-UI doc. O-LOD-UI-2 is now closed at
  the model level (canonical lodNames pinned from the trunk
  `MeshLod.kt:39`); the overlay still shows the number only.
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP 404
  = grid listening). No live leg — no live `ViewerSession`,
  no teleport send; the store is vector-verified only. No
  live-socket MockGrid tests.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB floor;
  source-only, no downloads).

## NOT verified (needs real Apple tooling)

No Xcode compile here — the framework module name, the
session-adapter wiring of the store, and the XCFramework link
are TODO(first-Xcode-build) pins. XCFramework not built; no
Simulator/device login run or live teleport observation.

## Honest gaps (recorded, not hidden)

- No live teleport session in the macOS shell — the store is
  a pure model, not wired to a session; no grid lookup, no
  TeleportStart/Progress/Finish handling, no `teleportHome`
  send. The wiring chunk (session adapter + menu surface)
  owns the live leg.
- No failed-map retry back-off (the Android fix has none
  either — an honest limit of the source, carried over).
- The `teleport()` region-handle math and the
  `sendTeleportRequest` / `settleChildren` path are not
  mirrored here — they belong to the live-session wiring.
- The overlay still displays the LOD detail number only;
  showing the now-pinned lodName in the card is a follow-up.
- First Xcode build (framework name + interop pins +
  XCFramework link), Simulator/device login + live teleport
  leg, Filament world view replacing the connected view —
  all still pending.

## Gate note for the 20-min loop

Remote head is now `022f8d85` (re-created commit; local HEAD
`376830a` has the same tree) — next session must re-read
remote head before any push, per the push-race rule. U-62 is
IN PROGRESS in base (main session) — this loop stays
read-only on base-seed.
