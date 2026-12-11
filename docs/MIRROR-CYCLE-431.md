# Mirror cycle 431 (macOS) — consumed seed / 4xx fail-fast / UDP rebind escalation

Target: Android PR87 merge `d51a1c1951203e99bb7db9a1a4cc79b89e9739df`
fix(net): avoid re-POSTing consumed seed capabilities, fail fast on
4xx, escalate failed UDP rebind cleanly (9 files +737/-101, read
exactly via PAT gh.py GH_LIMIT=1000000). Disk 67 GB free. Base
untouched (U-67).

## Contract (Android PR87, exact)

- `HttpStatusException(status)`: `isPermanentClientError` = 400–499
  excluding 408/429. Seed + ExtEnvironment non-ok (non-404/410) now
  throw it instead of plain IOException.
- `ErrorRecoveryManager.isNonRetryable` walks the cause chain
  (PermanentFailure or permanent-4xx HTTP): fail fast on attempt 1,
  `<code>_GONE` telemetry, no activeError/bug report, no `_EXHAUSTED`.
  Transient 408/429/5xx still retry. `reportErrorOnFailure`
  (default true) gates activeError on exhaustion; `_EXHAUSTED`
  always logged. Silent sites: ENV_FETCH, EVENT_QUEUE_RECOVERY,
  CIRCUIT_TIMEOUT (whose maxRetries drops 3 → 2).
- Seed is single-use: `seedCapabilityConsumed` set only after a
  successful `Caps.fetchWithFeatures` (30 s, `application/llsd+xml`;
  WANTED gains `SimulatorFeatures`; inline features returned in
  `SeedResult`; unparseable → empty caps/nil features). Reset on
  new circuit, teardown, and new-region startCaps (not preserve/reuse).
- Rebind keeps resolved caps; restarts EventQueue supervisor with
  `reuseExistingCaps` only if caps job inactive and EventQueueGet
  present; fetches seed only if unconsumed and no caps job. Reused
  caps skip publish/ObjectMedia/gestures/voice/ExtEnvironment.
  `lastRebindStartedAt` stamps only after successful root rebind;
  UseCircuitCode-lost notice suppressed while RECONNECTING, after a
  rebind stamp, or during teleport retry.
- `probeOrReconnectAfterHandover`: CAS guard, CONNECTED only,
  rebind + probe (`reconnectProbeMs` 3 s / 50 ms poll, cycle 424),
  then RECONNECTING + one follow-up rebind/probe; recovery →
  CONNECTED + clearActiveError; failure → `HANDOVER_RECONNECT_ESCALATED`
  telemetry, Disconnected "The simulator stopped responding", teardown.
- EventQueue 404: give up at goneRefreshes ≥ 4 or blank seed;
  recovery reuses caps when consumed+EventQueueGet, else fetches
  once then reuse-restarts, seed-gone hands back to supervisor.
  Seed 404/410 after EQ-gone with consumed seed = expired session:
  CAPS_FETCH_GONE + Disconnected "The region's capabilities expired
  and could not be restored" + teardown (error notice only if no
  recovery manager); otherwise cycle-430 probe loop governs.
  Generic seed failure: non-retryable → CAPS_FETCH_GONE + return;
  retry enqueued only while seed unconsumed.
- ExtEnvironment permanent 4xx: forget base URL, ENV_FETCH_GONE,
  keep environment, no retry; transient → silent ENV_FETCH retry.
- Voice: prefetched inline features > GET SimulatorFeatures cap URL
  (30 s, !ok/unparseable → nil, nested map else root) >
  seedAlreadyFetched → nil > legacy seed POST; cancellation rethrows.
- Shell (ViewerHost): handover probes only from CONNECTED (no
  TRANSPORT_REBIND retry enqueue); exact circuit-request error
  while RECONNECTING is breadcrumb-only; activeError breadcrumb-only
  when offline or CIRCUIT_TIMEOUT/TRANSPORT_REBIND; auto-reconnect
  (repeat 10) waits for connectivity, then re-checks.

## Landed (macOS translation)

- `Linkpoint/MacViewerSession.swift` (already in project, no
  pbxproj change; fileRef ...12E defect untouched):
  `MacHttpStatusException431`, `MacNetHandover431` (fail-fast/retry
  outcomes, seed fetch, voice source, session seed/rebind state,
  rebind caps decision, circuit-notice suppression, two-probe
  handover escalation, reuse/EQ-gone/seed-gone/generic-failure,
  ExtEnvironment, shell decisions), 34 pinned vectors. Supersedes
  cycle-424 TRANSPORT_REBIND enqueue + watchdog maxRetries 3 where
  PR87 conflicts (noted in code).
- macOS parameters: per-session-window state, NWPathMonitor feed,
  menu-bar status, in-window notices, no modal/bug-report storm.
- Contract/policy only: live caps/circuit/voice wiring stays
  base-verb-gated (U-67); nothing live faked.

## Verification

- swift_balance ([], 0) via vectors.py import, called directly.
- Python mirror spot-checks (permanent-4xx set, retry cap) pass.
- No Xcode/swiftc — Apple proof pending, UNVERIFIED-ON-APPLE.

## Catch-up

- Wire into live caps/circuit/voice path when base lands the verbs
  (U-67); compile + run vectors under Xcode on a Mac.

Landed: remote `66935836c8679602b08383af804e9215446f9963`
(parent `043cc3844b92255aab039b388967905996d66016`, tree
`2897aefe7248cb6423c3502a60a669204c7976eb` == local tree),
verified by fresh branch readback.
