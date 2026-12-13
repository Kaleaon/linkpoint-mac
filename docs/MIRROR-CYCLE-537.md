# Mirror cycle 537 (macOS) — PR #381 VoiceController detachActiveSession slice

Origin: Android PR #381, merge `3bb6ed93`. Cycle 532 mirrored
its RemoteInput direct-reply slice and split the bundled
`VoiceController.kt` slice (+27/-7) out unmirrored; this cycle
closes that slice on macOS. Spec derived independently from
the PR diff and the post-merge `VoiceController.kt` blob
`79d380ef`. Distinct from cycle 527 (PR #346 mirror-job
lifecycle), which is credited, not duplicated.

## Mirrored slice (macOS parameters)

`Linkpoint/MacVoiceDetach537.swift` + pinned vectors
(`MacVoiceDetach537TestVectors.swift`):

- Synchronous `detachActiveSession(clearSpatialIntent,
  currentJobId)` split out of the suspending leave, Android
  order pinned by trace: clear spatial intent (if asked);
  cancel the ICE retry job unless the caller is that job,
  clear the slot either way; capture and null
  session/spec/channel; spatial flag off; label cleared if
  clearing intent; capture/PTT/mute reset (mute =
  PTT-enabled ? true : openMicMuted, exact);
  listen-only/moderator off; known participants cleared;
  mirror jobs cancelled; only if a session existed, idle +
  empty participants. Returns the detached handle — the
  caller owes exactly that session's async leave; no
  session means no leave is launched. Idempotent.
- `onDisconnected(preserveIntent)`: region generation bump;
  preserve parks a multiagent call for rejoin or re-arms
  spatial join for a local channel, pending parcel always
  dropped; non-preserve clears intent and label. Cached ICE
  servers, incoming call, peer volumes cleared; detach
  commits synchronously before any async leave, so a
  reconnect attaching a new session can never be detached
  by the old teardown (the pre-#381 race); availability and
  parcel voice reset after.
- Explicit leave detaches with the caller's job identity
  (a retry job never cancels itself); completion re-asserts
  idle/empty/label only if no new session attached
  meanwhile (Android's `session == null` guard),
  generation-checked so stale/duplicate completions drop.
- macOS translation: one app-wide controller shared by
  every window and the menu bar — closing one voice window
  never detaches while another remains, closing the last
  does; the Voice menu Leave item disables the moment
  detach commits, even while the detached leave is in
  flight (no double-leave); PTT disarmed by detach, held
  key never resumes (cycle-527 gate). No iOS shell code or
  settings, no entitlement/sandbox change.

## Defects not copied

- Android swallows detached-leave failures on the disconnect
  path with no trace; here failure is recorded
  (`lastLeaveFailure`), never rethrown into a disconnect.
- A single outstanding-leave slot would lose the first
  obligation if a second detach lands before the first
  leave finishes; obligations are keyed by handle and each
  completes independently.
- Android's identity comparison on Job objects becomes an
  explicit job id here, so the self-cancel exemption is
  testable without coroutine machinery.

## Catch-up

- Live wiring: bind detach/leave/completion into the macOS
  voice controller (Task cancellation for mirror jobs per
  cycle 527, detached leave off the main actor), Voice menu
  Leave enablement, last-window-close hook, menu-bar state.
- Shared-core candidate for linkpoint-base once U-67 lands.
  Base untouched this cycle (U-67 in flight, no WORK-QUEUE
  claim).
- UNVERIFIED-ON-APPLE: no Xcode on this VM; balance +
  replica vectors only. mac-seed and the cycle-511 staged
  queue untouched; API-only landing on remote head
  `e8dba12a`.

Remote commit `8d3837a7cb142f064463017f810a8f7ab5c39856`, tree `8eb41d23423dc7a03dc533f104f965b2b59163ba`, parent `e8dba12a3388ab849f237a6916135220c9373715` (record-fill follows).
