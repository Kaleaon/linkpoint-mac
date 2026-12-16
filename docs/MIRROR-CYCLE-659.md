# Mirror cycle 659 (macOS): G-646M-1 live flush resolution

Origin check: newest Apple landing `780fb054..9634949a`
(s1371 reopen-pane call-site fix + language/lod store
ungating, s1372 `!SWIFT_PACKAGE` re-gating) is
Apple-internal CI conformance. macOS already carries
its own language-preference and LOD-debug stores in
macOS parameters, so nothing mirrors from that range
and no iOS shell code was copied.

## Landed

- Audit defect: the c646 retry handler seam was
  `() -> Void` and the c649 attach site discarded the
  base answer. Base `ViewerSession.retryRecovery()` is
  `suspend fun retryRecovery(): Int` (linkpoint-base
  `4fa5741c`, ViewerSession.kt:1413): 0 when no
  exhausted tasks remain (recovery state untouched,
  phase stays FAILED), otherwise the retried count.
  On 0/error the c655 latch never cleared — Session
  menu Retry Reconnect (Cmd-Shift-R) and the banner
  button stayed disabled and the episode's one retry
  stayed burned; c656 `resolveRetry` had no consumer.
- Handler seam now carries the exact minted token
  (M659-1); a completion landing after logout or
  account switch is stale by construction and mutates
  nothing (c656 M656-3).
- `MacRetryFlush659.classify` (M659-2..4): count > 0
  accepted; 0 / missing / negative count and any
  completion error are refusedRetryable — the episode
  re-arms, never terminal (base had no work, it did
  not refuse the verb), and resolution never re-issues
  by itself, so no refusal loop.
- c649 attach wires the suspend completion (spelling
  per the `connect(result:)` precedent), hops to the
  main actor, and resolves the token. pbxproj 473/474.

## Not fixed here

- Renderer begin/complete sites still queued (no
  engine creation site in this shell yet).
- UNVERIFIED-ON-APPLE: no Xcode on this VM. First
  Xcode build confirms the `retryRecovery` suspend
  completion spelling and count type in the generated
  header.
