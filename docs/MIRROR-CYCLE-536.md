# Mirror cycle 536 (macOS) — PR #382 appearance-bake/wearables CAS slice

Origin: Android PR #382, merge `fea8865c`. Cycle 512 mirrored
its background-notification consolidation and split the bundled
appearance-bake/wearables CAS slice out unmirrored; this cycle
closes that slice on macOS. Spec derived from the PR diff
(`AppearanceBakeCoordinator.kt` +7/-3, `ViewerSession.kt` +21/-13,
`AppearanceBakeCoordinatorTest.kt` +48).

## Mirrored slice (macOS parameters)

`Linkpoint/MacAppearanceBakeCas536.swift` + pinned vectors
(`MacAppearanceBakeCas536TestVectors.swift`):

- Immediate non-SSA sync cancels the pending debounced bake,
  merges `pendingRebake || isRebake` and the union of pending +
  forced indices, clears pending, dispatches exactly once; the
  superseded debounced bake can never fire and clobber forced
  indices (Android's
  `immediateLegacySyncCancelsPendingDebouncedLegacyBake`,
  translated as `immediateDispatchesOnce` /
  `supersededDebounceNeverFires`). Debounce coalesces (flag OR,
  index union, fresh generation per reschedule, stale/early
  fires refused). Disconnected immediate is ignored with
  pending preserved; SSA immediate merges into a zero-debounce
  schedule for the SSA path.
- Legacy bake serializer: new job cancels the previous queued
  job and cooperatively cancels a running one; only one bake
  runs at a time; a token cancelled while queued is refused at
  the mutex point and neither bakes nor publishes state.
- Wearables CAS gate for both outfit entry points (wear /
  replace): first unsynced attempt sends one
  AgentWearablesRequest, the rest report "Syncing current
  wearables from server; try again in a moment"; sync response
  unblocks; new session resets.
- macOS translation: one shared coordinator/gate across every
  window, the Avatar menu, and the menu-bar item (Cmd-R
  Rebake Textures, disabled while disconnected/running);
  Escape/menu cancel drops a pending debounced bake only;
  status in the resizable Appearance window + menu bar. No
  file IO, no entitlement/sandbox change. Credited, not
  duplicated: cycle 488 wearables latch/handshake, cycle 479
  AppearanceSyncState, cycles 422/423 COF sync.

## Defects not copied

- Android flips the outfit CAS before `circuit?.send(...)`, so
  a null circuit consumes the latch with no request sent; here
  the latch flips only with the circuit up.
- A lost AgentWearablesUpdate strands Android's latch until
  relogin; here a host-supplied timeout re-arms it and the
  next outfit attempt re-requests.
- A running bake cancelled by a newer job can still publish
  Succeeded/Failed on Android; here only the latest
  uncancelled token publishes.
- Forced indices unvalidated on Android; clamped to
  EBakedTextureIndex 0...10 here.

## Catch-up

- Live wiring: host timer for the debounce deadline, circuit
  send for the one AgentWearablesRequest, bake execution under
  the serializer, Avatar menu / Cmd-R / Escape, Appearance
  window + menu-bar status, timeout choice for the gate.
- Shared-core candidate for linkpoint-base once U-67 lands.
  Base untouched this cycle (U-67 in flight, no WORK-QUEUE
  claim).
- UNVERIFIED-ON-APPLE: no Xcode on this VM; balance + replica
  vectors only. mac-seed and staged queues untouched;
  API-only landing on remote head `4e4d0545`.

Remote commit `941ff59e98860fd4ad8f4a82da93b394e507d52a`, tree `adfd1f25ecbf7d63a0147e63cdc58fe5b89acad0`, parent `4e4d0545a9aecaab2ceab4fa90a252264e747e66` (record-fill follows).
