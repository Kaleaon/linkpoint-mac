# Teleport progress UI — macOS parity (mirror cycle 17)

Source: the cycle-15 teleport store (`docs/RETRY-TELEPORT-MACOS.md`,
`Linkpoint/TeleportSession.swift` — the epoch-guarded model mirroring
Android sessions 236/237, remote main `37e6d3af`) plus the cycle-17
Android-spec corrections (read from the trunk by direct read, not from
the brief): the phase enum, the COMPLETED auto-clear, the retry-home
gate, and the landmark-verb absence. Design: NEW-VERSION-DESIGN.md §5
(teleport session treatment) + §6 (gaps-line closures).

## What landed

- `Linkpoint/TeleportSessionAdapter.swift` (new) —
  `MacTeleportSessionAdapter`: the per-session adapter wrapping the
  cycle-15 `MacTeleportSessionStore`. It publishes a snapshot of the
  store on demand, gates Retry / Cancel / Dismiss, carries the
  session-cycle feed points (`start`, `noteProgress`, `noteFailure`,
  `noteCompleted`, `beginRegionLookup`, `noteLookupFailure`,
  `failReissue`), the retry re-issue seam (`pendingReissue` +
  `attachReissueHandler`), the core-flow seam (`refreshFromCore`,
  no-op while `coreTeleportSessionAvailable` is false), and the
  named-region / landmark launch seam (always `pendingCoreExport`
  today). The COMPLETED auto-clear (trunk's 500 ms) is scheduled
  here, once, on first observation of a COMPLETED snapshot.
- `Linkpoint/TeleportProgressView.swift` (new) — the progress panel:
  phase, destination, region, attempt id (debug only), elapsed time,
  progress bar, status / error, and the Retry / Cancel / Dismiss
  buttons. Return submits (Retry) in its own window; Escape
  dismisses. The session-window section passes `submitOnReturn:
  false` so it never steals the session window's default action.
- `Linkpoint/LinkpointApp.swift` — the teleport adapter at app level
  (shared by the session window, the teleport window, and the menu),
  WindowGroup `"teleport"` (resizable, 480×400 default), and the
  menu-bar Teleport menu (status line + detail + "Teleport Window",
  Ctrl+⌘+P, disabled before login).
- `Linkpoint/SessionView.swift` — the panel as a session-window
  section, a Teleport button (Ctrl+⌘+P), and
  `teleportAdapter.resetOnDisconnected()` in Log Out.
- `Linkpoint/TeleportSession.swift` (one amendment) — a new
  `MacTeleportRetryResult.notRetryable` case: the adapter's Retry
  gate returns it when a session exists but is not FAILED, so the
  store is never touched by a gated-out retry. Nothing else in the
  cycle-15 store changed (`git diff 376830a` on the file shows only
  these 5 added lines).
- `Linkpoint.xcodeproj/project.pbxproj` — 2 new sources
  (`...00000022`/`...00000023` build files, `...00000023`/`...00000024`
  file refs, above the verified section maxima 0x21 / 0x22); 33 Swift
  files total.

## Corrections applied (cycle 17, from the trunk by direct read)

1. **Phase names are the TRUNK enum, not the brief's list.**
   `model/Models.kt:105-113`: INITIATING, CONTACTING, PREPARING,
   ARRIVING, COMPLETED, FAILED, CANCELLED. There is NO LOOKING_UP
   phase (the map-name lookup runs inside `teleport()` while the
   phase is INITIATING), NO REQUESTED phase (`sendTeleportRequest`
   is instant; the nearest observable is CONTACTING), and NO
   IN_PROGRESS phase (PREPARING then ARRIVING). The panel shows the
   trunk names, uppercased (`MacTeleportSessionAdapter.phaseDisplayName`).
   The cycle-15 store already mirrored the trunk enum, so no store
   correction was needed — verified by re-reading
   `TeleportSession.swift` (`MacTeleportPhase` has exactly the seven
   trunk cases) and by the re-run of the cycle-15 vectors (63/63).
2. **COMPLETED auto-clear is DECIDED, not OPEN.**
   `ViewerSession.kt:371-376`: the trunk clears the COMPLETED state
   after a literal `delay(500)` (unnamed literal). The adapter
   implements exactly that (`completedAutoClearDelaySeconds = 0.5`,
   scheduled once on first COMPLETED observation, the store's
   guarded `clearCompletedSession()` doing the clearing — a stale
   timer can never clear a racing retry's fresh session). The OPEN
   decision is ONLY whether FAILED / CANCELLED should also auto-clear
   and at what value (`pendingTerminalAutoClearTimeout: TimeInterval?
   = nil` — nil = undecided, terminal failure states stay until
   dismissed). The 500 ms value is not presented as undecided
   anywhere, and it is not changed.
3. **RETRY HOME is gated to FAILED.** The trunk's retry renders
   always, including mid-flight (a real hardening gap found by the
   Android cycle-17 work). This panel gates Retry — home branch
   included — to `snapshot?.phase == .failed` (`canRetry`); a
   mid-flight session offers Cancel, never Retry. A gated-out retry
   returns `.notRetryable` and touches nothing.
4. **Landmark retry is pending the core export — never faked.** There
   is NO session-level landmark teleport verb in the trunk (the wire
   message exists, no `ViewerSession.teleportToLandmark`), and the
   named-region export is likewise unconfirmed. Both
   `launchNamedRegionRetry` and `launchLandmarkRetry` return
   `.pendingCoreExport` and start nothing; `namedRegionLaunchAvailable`
   is false, so the panel never offers a launch it cannot make.

## Surface table (file:line pins)

| Surface | Trunk / Android location | macOS mirror |
|---|---|---|
| `TeleportPhase` (7 cases) | `model/Models.kt:105-113` | `MacTeleportPhase` (`TeleportSession.swift`); display = uppercased wire name (`TeleportSessionAdapter.phaseDisplayName`) |
| `startTeleportSession` | `ViewerSession.kt:298-307` | `MacTeleportSessionAdapter.start(destination:)` → store |
| `updateTeleportProgress` | `ViewerSession.kt:309-331` | `noteProgress(phase:stepPercent:statusText:regionName:)` → store |
| Guarded `failTeleportSession` | `ViewerSession.kt:334-364` | `noteFailure(reason:attemptId:)` → store |
| `completeTeleportSession` + 500 ms clear | `ViewerSession.kt:366-377` | `noteCompleted(regionName:)` → store; clear scheduled in `refreshSnapshot()` via `scheduleCompletedClearIfNeeded()` |
| `cancelTeleportSession` | `ViewerSession.kt:378-383` | `cancel()` (gated to in-flight) → store |
| `retryTeleport` disconnected | `ViewerSession.kt:390-397` | `retry()` → `.failedDisconnected`, synchronous, deterministic |
| `retryTeleport` connected | `ViewerSession.kt:398-418` | `retry()` → `.restarted` + `pendingReissue` / `attachReissueHandler` re-issue seam; catch via `failReissue(reason:attemptId:)` |
| `teleport` lookup threading | `ViewerSession.kt:1017-1035` | `beginRegionLookup(regionName:)` → id + `noteLookupFailure(reason:attemptId:)` |
| Named-region launch | no confirmed core export | `launchNamedRegionRetry` → `.pendingCoreExport` |
| Landmark launch | no `ViewerSession.teleportToLandmark` in the trunk | `launchLandmarkRetry` → `.pendingCoreExport` |
| Core `teleportSession` flow | base `teleportSession` StateFlow (not yet in base — the core flow does not exist yet) | `refreshFromCore()` no-op while `coreTeleportSessionAvailable == false` |

## Test vectors

`hidden_files/test-vectors/cycle17-macos-teleport-ui-vectors.py`
transliterates the exact Swift adapter + store logic — 71/71 pass:

- **U1 — phase display:** all seven trunk phases map to their
  uppercased names; LOOKING_UP / REQUESTED / IN_PROGRESS appear
  nowhere.
- **U2 — destination display:** "home"/"HOME"/"HoMe" → "Home";
  region and landmark names pass through unchanged.
- **U3 — Retry gate:** mid-flight home teleport offers no Retry
  (`notRetryable`, store untouched, attempt id unchanged); FAILED
  home retry restarts under a fresh attempt id with `isHome` true;
  ARRIVING offers Cancel, not Retry; no session offers no Retry.
- **U4 — Cancel / Dismiss gates:** Cancel only in the four
  in-flight phases; Dismiss only on the three terminal phases;
  Retry only on FAILED.
- **U5 — Dismiss:** COMPLETED clears via the guarded clear,
  FAILED / CANCELLED drop the session, in-flight is a no-op.
- **U6 — Elapsed:** nil / "—" with no session; in-flight measures
  `startedAt` → now; completed freezes at `completedAt`.
- **U7 — COMPLETED auto-clear:** scheduled once at first COMPLETED
  observation, fires at +0.5 s, a racing retry's fresh session is
  never cleared by the stale timer; FAILED persists (no auto-clear —
  the OPEN timeout is nil).
- **U8 — Lookup-failure call sites:** the current attempt's lookup
  failure surfaces (phase FAILED, error text in the panel); a stale
  lookup failure after a newer attempt started is a no-op.
- **U9 — Re-issue seam:** connected retry with no handler parks the
  re-issue; attaching a handler delivers it at once; Cancel drops
  it; disconnected retry fails synchronously and deterministically
  (second retry identical, same attempt id).
- **U10 — Launch pending:** named-region and landmark launches both
  return `pendingCoreExport` and start nothing.
- **U11 — Core seam + reset:** `refreshFromCore` is a no-op while
  the export is unpinned; `resetOnDisconnected` clears the session,
  the connected flag, and any parked re-issue.
- **U12 — Status lines:** idle vs live lines, never a faked live
  value.

Cycle-15 vectors re-run this cycle: 63/63 (no regression from the
`.notRetryable` enum addition).

## macOS parameters

- Keyboard-first: Return submits (Retry) in the teleport window,
  Escape dismisses (Dismiss / Clear); the session-window section
  passes `submitOnReturn: false` so Return stays Log Out's.
- Multi-window: one resizable teleport window (WindowGroup
  `"teleport"`, 480×400) AND a session-window section, both reading
  the same per-session adapter — one teleport session shared by
  every world-view window of that session.
- Menu bar: the Teleport menu carries the live status line, the
  honest detail line, and the window opener (Ctrl+⌘+P).
- Nothing here is copied from the iOS shell: the iOS shell's
  teleport UI is its own chunk under its own parameters, and the
  two platforms' parameters differ (DIFFERENT PARAMETERS RULE).

## Deliberate deviations (recorded, not hidden)

- **Retry returns a result instead of re-issuing** (cycle-15
  deviation, carried over): the adapter cannot re-issue through a
  session that does not exist yet, so a connected retry parks the
  re-issue in `pendingReissue` until the session cycle attaches a
  handler. The epoch semantics are identical; only the call shape
  differs.
- **The 500 ms clear is adapter-scheduled, not store-scheduled:**
  the store has no scope/timer (cycle-15 design); the adapter owns
  the delay via `DispatchQueue.main.asyncAfter`, guarded by the
  store's COMPLETED-only clear. One timer at most
  (`completedClearPending`).
- **The panel is a view over the store, not a live session:** the
  elapsed timer re-reads the store once a second; until the session
  cycle feeds it, the panel shows the store's state only — which is
  idle until a teleport is started through the adapter's feed
  points.

## Honest gaps (recorded, not hidden)

- No live teleport leg: no live `ViewerSession`, no grid lookup, no
  TeleportStart/Progress/Finish handling, no `teleportHome` send —
  the adapter + panel are vector-verified only. The wiring chunk
  owns the live leg (this chunk IS the wiring chunk's shell half;
  the session half is still the session cycle's).
- Core `teleportSession` flow observation not pinned
  (`coreTeleportSessionAvailable == false`); the base flow itself
  does not exist yet in base-seed (the base s236 port is the base
  loop's job, not landed).
- Named-region / landmark retry launch pending the core export.
- FAILED / CANCELLED auto-clear undecided (OPEN) — terminal failure
  states stay until dismissed.
- No Xcode compile here — the module name, framework link, and the
  `Grid` / `ProgressView` / keyboard-shortcut shapes are
  TODO(first-Xcode-build) pins, as with every other Apple chunk on
  this VM. No orbit / teleport-target controls (U-66 territory).
