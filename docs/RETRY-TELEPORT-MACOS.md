# Retry-teleport race hardening — macOS parity (mirror cycle 15)

Source: the retry-teleport race hardening landed in
Kaleaon/Linkpoint-Android remote main `37e6d3af` (local
`98bcf30`, tree `ef99f971`; Android sessions 236/237, COMPLETE
~00:15 CST Dec 1, 2026). Capture note:
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/retry-teleport-race-s236.md`.
Design: NEW-VERSION-DESIGN.md §5 (teleport session treatment)
+ §6 (gaps-line closures); the retryTeleport race queued item
is closed there and the s203 flake mechanism is recorded as
fixed, not just noted.

## What the Android fix is

A teleport retry could race an in-flight attempt. Two
failure modes, both session-state determinism only (the fix
does not change what the grid sees; the async teleport path
itself is unchanged):

1. **Stale-attempt clobber.** A retry starts a new session
   while an earlier attempt's async failure (e.g. a region
   lookup failing) is still in flight; the old failure then
   marks the NEW session FAILED.
2. **Disconnected-retry flake (s203).** `retryTeleport()`
   launched an async `teleport()` that threw at
   `requireConnected()` before doing any work, and the async
   catch failed the freshly-started INITIATING session before
   the caller could observe it — once in the s203 full run
   under ~94% CPU contention.

The fix is an attempt epoch: every `TeleportSessionState` is
stamped with the `attemptId` its attempt started under, and a
failure carrying an attempt id applies only while it is still
the current attempt.

## Base / Android surface table (file:line pins)

All pins are to the landed Android trunk
(`~/workspace/linkpoint-android`, read-only reference; remote
main `37e6d3af`).

| Surface | Android location | macOS mirror |
|---|---|---|
| `TeleportSessionState.attemptId` | `core/src/main/kotlin/app/linkpoint/core/model/Models.kt:118-136` (`attemptId: Long = 0`, KDoc :128-134) | `MacTeleportSessionState.attemptId: Int64 = 0` (`Linkpoint/TeleportSession.swift`) |
| `TeleportPhase` | `Models.kt:105-113` (INITIATING, CONTACTING, PREPARING, ARRIVING, COMPLETED, FAILED, CANCELLED; `wireName` lowercase) | `MacTeleportPhase` (same seven cases, `wireName` = rawValue) |
| Attempt epoch counter | `ViewerSession.kt:84-86` (`teleportAttemptIds` `AtomicLong` + `nextTeleportAttemptId()`) | `MacTeleportSessionStore` private `attemptCounter` + `NSLock`, `nextTeleportAttemptId()` |
| `startTeleportSession` | `ViewerSession.kt:298-307` (INITIATING, 15%, "Resolving \<dest>...", fresh id) | `startTeleportSession(destination:)` |
| `updateTeleportProgress` | `ViewerSession.kt:309-331` (clamp 0...100; nil session creates one with a fresh id; blank status keeps previous text) | `updateTeleportProgress(phase:stepPercent:statusText:regionName:)` |
| Guarded `failTeleportSession` | `ViewerSession.kt:334-364` (KDoc :334-339; `attemptId != null && cur?.attemptId != attemptId` returns early; nil session + guarded id is a no-op; nil session + no id fabricates a FAILED "Destination" state with a fresh id) | `failTeleportSession(reason:attemptId:)` |
| `completeTeleportSession` | `ViewerSession.kt:366-377` (COMPLETED, 100%, "Arrived at destination"; clears the state 500 ms later from the session scope) | `completeTeleportSession(regionName:)` + `clearCompletedSession()` (see deviations) |
| `cancelTeleportSession` | `ViewerSession.kt:378-383` (nulls the state; also resets `teleportAskedAt` / `lastTeleportRequest` / `awaitingRetryStart`) | `cancelTeleportSession()` (state only — the retry bookkeeping lives in the session, not the store) |
| `retryTeleport` disconnected | `ViewerSession.kt:390-397` (fails synchronously with "Not connected to Second Life"; no coroutine launched) | `retryTeleport()` → `.failedDisconnected` |
| `retryTeleport` connected | `ViewerSession.kt:398-418` (captures the new attempt's id; home branch, last-request resend, else `teleport(dest)` with the catch failing under the captured id) | `retryTeleport()` → `.restarted(attemptId:destination:isHome:)` (see deviations) |
| `teleport` lookup threading | `ViewerSession.kt:1017-1035` (captures the id from `startTeleportSession`; both lookup-failure calls pass it) | `beginRegionLookup(regionName:)` → id + `failRegionLookup(reason:attemptId:)` |
| Tests | `core/src/test/kotlin/app/linkpoint/core/TeleportSessionLifecycleTest.kt` — 5/5 (was 3) | `hidden_files/test-vectors/cycle15-macos-teleport-vectors.py` — 63 checks (see below) |

## Test vectors (mirror of the Android tests)

`hidden_files/test-vectors/cycle15-macos-teleport-vectors.py`
transliterates the exact Swift store logic (no floats — the
attempt ids are Int64 — so no F32 emulation is needed):

- **T-R1..R5 — epoch + guarded fail** (Android tests 4 + 5):
  start stamps attempt 1 then 2 (monotonic, R1); a stale
  attempt's failure is a no-op once a newer attempt exists
  while the current attempt's failure still lands and keeps
  the session's own attempt id (R2–R3); a guarded failure
  does not resurrect a cancelled session (R4); an unguarded
  failure on a nil session keeps the legacy fabricate-a-FAILED-
  "Destination"-state behaviour (R5).
- **T-R6..R9 — retry** (Android test 3): disconnected retry
  fails synchronously with "Not connected to Second Life",
  destination kept, and a second observation is identical —
  no async work was launched (R6); retry with no session is a
  no-op (R7); connected retry restarts under a fresh attempt
  id with the same destination (R8); a "home"/"HOME" retry
  takes the home branch (R9).
- **T-R10..R12 — lookup threading, cancel, complete:** the
  lookup's captured id lands while a stale id no-ops after a
  retry started mid-lookup (R10); cancel clears (R11);
  complete sets COMPLETED/100%/"Arrived at destination" and
  the delayed clear only fires on COMPLETED, so a stale
  completion timer can never clear a racing retry's fresh
  INITIATING session (R12).
- **T-R13..R15 — progress:** update-progress on a nil session
  creates one with a fresh id (R13); percent clamps 0...100
  and a blank status keeps the previous text (R14); fail keeps
  the session's attempt id (R15).

63/63 pass.

## macOS parameters

- Keyboard-first: the retry surface, when it lands, is a
  menu-bar / keyboard-driven action (no touch sheet, no
  long-press); the store itself has no UI.
- Home: the home branch is the menu-bar / Settings-window
  home if a home exists — the store only reports `isHome`,
  it never decides where home lives.
- Multi-window: the store is per-SESSION, not per-window —
  one teleport session is shared by every world-view window
  of that session, the same rule as the LOD adapter.
- Nothing here is copied from the iOS shell: the iOS shell
  has no teleport session model to copy, and the two
  platforms' parameters differ (DIFFERENT PARAMETERS RULE).

## Deliberate deviations (recorded, not hidden)

- **No live session, no wiring.** The macOS shell has no
  `ViewerSession.connect` yet, so the store is a pure model
  (Foundation only): it holds no task, no timer, no network
  handle, and launches no async work. The wiring chunk drives
  it from the session adapter once the base session export
  lands; the 3D-view / menu surface is that chunk's work.
- **Retry returns a result instead of re-issuing.** Android's
  `retryTeleport()` re-issues the teleport itself (home /
  last-request resend / `teleport(dest)`) inside the call.
  The Swift store cannot — there is no session to re-issue
  through — so it returns `.restarted(attemptId:destination:
  isHome:)` and the wiring re-issues, passing the returned
  attempt id to its catch exactly as the trunk does. The
  epoch semantics are identical; only the call shape differs.
  Note the trunk subtlety preserved here: the wiring's
  re-issue itself starts a newer session with a newer id, so
  the catch only fires when the re-issue throws before
  starting (e.g. a logout raced the retry).
- **Completion clear is explicit.** The trunk clears the
  COMPLETED state 500 ms later from its coroutine scope.
  This store has no scope, so the wiring owns that delay and
  calls `clearCompletedSession()`; the clear is guarded to
  COMPLETED only, so a stale timer cannot clear a racing
  retry. The 500 ms value itself is the trunk's, not a new
  choice.
- **`isConnected` is a flag, not a live read.** The store
  defaults to disconnected — a store nobody wired up reports
  disconnected, and a retry fails synchronously instead of
  launching work into the void. The wiring sets it from the
  live connection state.

## Honest gaps (recorded, not hidden)

- No live teleport leg: no session, no grid lookup, no
  TeleportStart/Progress/Finish handling, no `teleportHome`
  send — the store is vector-verified only.
- No failed-map retry back-off (the Android fix has none
  either; it is an honest limit of the source, carried over).
- The `teleport()` handle math (`(block.x * 256) << 32 |
  block.y * 256`, `ViewerSession.kt:1031`) and the
  `sendTeleportRequest` / `settleChildren` path are NOT
  mirrored here — they belong to the live-session wiring
  chunk, which also owns the `MapBlocks` lookup.
- No Xcode compile here — the module name, framework link,
  and the session-adapter wiring are TODO(first-Xcode-build)
  pins, as with every other Apple chunk on this VM.

## Rounding-fix fold-in (same cycle)

Cycle 14 settled the rounding rule: the viewer's `ll_round`
is `floor(x + 0.5)`, half away from zero. The macOS LOD
resolver used `.rounded(.toNearestOrEven)` (half-to-even);
cycle 15 changes it to the half-away-from-zero form
(`MeshLod.swift`, `.rounded()`). Re-run vectors:
cycle-13 LOD vectors 90/90, cycle-14 LOD UI vectors 69/69
(was 66 — T11 now also asserts the lodName, see below).

**Correction to the cycle-14 note, found by the re-run:**
the cycle-14 claim that "an F32 can't hold 0.065 exactly,
so the tie is unreachable through F32 arithmetic" was wrong
in the scaled domain. The unscaled F32 is 0.06499999..., but
after ×100 it lands exactly on 6.5 (and f32(0.245)×100 is
exactly 24.5). So the fix DOES change the resolved detail
for tan 0.065 (detail 1 → 2) and tan 0.245 (detail 2 → 3) —
into agreement with the spec's T7 half-up table. It is a
real behaviour change on those two inputs, not just
contract parity. The 0.025/0.035 ties resolve to the same
detail either way (0.03 ≤ 0.03 → 0; 0.04 → 1).

**Deliberate deviation from the trunk:** Kotlin's `round()`
is `rint` (half-to-even), so the trunk still rounds the
other way on ties — this port follows the viewer, not the
trunk, on this point (recorded in `MeshLod.swift`).

**T11 display-name table re-pinned:** O-LOD-UI-2 is now
closed at the model level — `MacMeshLod.lodNames` =
lowest_lod / low_lod / medium_lod / high_lod, pinned from
the Android trunk `MeshLod.kt:39` (Windows session 168) —
and the T11 vector asserts detail 2 → "medium_lod". The
overlay still displays the detail NUMBER only ("LOD 2");
showing the name in the card is a follow-up, not this cycle.
