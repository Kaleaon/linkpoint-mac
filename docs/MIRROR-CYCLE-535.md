# Mirror cycle 535 (macOS) — PR #373 part 1: sit-latch monotonic clock

Origin: Android PR #373 "Fix ViewerSession sit-latch clock, pause
parity, and handover coalescing", merge `ace173b6`, 5 files
+322/-62, shipped v2.0.0.433 / Linkpoint 2.0.331 (Android head
`aaf71c41`). Cycle 533 landed parts 2+3 on macOS
(`MacPauseHandover533`, remote `95527486`); part 1 was recorded
OWED macOS in cycles 533/534. This cycle closes it. Spec derived
from the PR diff itself, cross-checked against the iOS part-1
landing (`SitLatchPauseHandoverPolicy`, `e839597e`).

## Mirrored slice (macOS parameters)

`Linkpoint/MacSitLatch535.swift` + pinned vectors
(`MacSitLatch535TestVectors.swift`):

- All sit/stand deadlines on the monotonic clock, never wall
  clock: sit-on-ground latch 600 ms, stand-up latch 600 ms,
  pending transition grace 3,000 ms, pending sit-request
  deadline 5,000 ms (15,000 ms awaiting autopilot arrival).
  Wall-clock jumps neither expire nor extend them.
- Live latch holds the 100 ms AgentUpdate cadence even when
  pause-throttled; expiry returns to paused 2,000 ms /
  foreground-idle 1,000 ms. Mouse/keyboard control and
  autopilot also hold 100 ms.
- Simulator confirmation clears the matching latch; grace
  expiry unconfirmed reverts optimistic seated/ground state to
  simulator truth and clears BOTH latches; pending request
  past deadline cancels (autopilot stop).
- macOS translation: commands by mouse context menu, keyboard
  shortcut, or Avatar menu with identical deadlines (source
  recorded, never deadline-relevant); Avatar menu title/enable
  derived from state; one session-owning world window schedules
  the single wakeup at `nextDeadlineMs` however many windows
  are open, key-window switches never touch the machine; app
  hidden / all windows minimized / menu-bar-only / Mac sleep
  does not pause or extend a latch — host supplies
  mach_continuous_time, first `follow()` after wake reconciles.
  No entitlement/sandbox change.

## Defects not copied

- Android `followOwnAvatar` no-pending branch clears the
  ground-sit latch unconditionally, killing a live 600 ms
  fast-update window; here both latches clear on confirmation
  or expiry only (pinned by `liveGroundLatchSurvivesFollow`).
- Android grace revert is silent; here it is an explicit
  `.revertedToSimulatorTruth` effect so menu/indicator chrome
  refreshes instead of going stale.

## Catch-up

- Live wiring: host mach_continuous_time clock, AgentUpdate
  timer at `nextDeadlineMs`, Avatar menu + context-menu/
  keyboard commands, `follow()` on own-avatar updates.
- Shared-core candidate for linkpoint-base once U-67 lands:
  the sit-latch state machine (all five shells now carry it).
  Base untouched this cycle (U-67 in flight, no WORK-QUEUE
  claim).
- UNVERIFIED-ON-APPLE: no Xcode on this VM; balance + replica
  vectors only. mac-seed and staged queues untouched; API-only
  landing on remote head `aae61b38`.

Remote commit `f5e783aab96912e7834f1a7e62f0d52ba5ed8721`, tree `159b4919abbdf6c17bd03e7e1b6eca89db21de22`, parent `aae61b384395afb30c8ce0999b91f8ebcc8ad82a` (record-fill follows).
