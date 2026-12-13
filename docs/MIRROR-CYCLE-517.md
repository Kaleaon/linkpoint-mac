# Mirror cycle 517 (macOS) — Android PR #378 EventQueue backoff slice

Android PR #378 "Add duration-gated EventQueue backoff and
watchdog liveness supervision" (merge 4d6b9f65, head 607d9966;
Caps.kt +21/-5, ViewerSession.kt +197/-77, 709-line test),
verified read-only via PAT gh.py at Android head aaf71c41.

Mirrored slice (Caps.kt half): 499/502 are idle held-poll
timeouts only when elapsed >= minHeldPollMs (default 5_000);
immediate 499/502 and all 503/504 are transient failures with
exponential backoff base*2^(failures-1) (exponent clamped 10,
cap min(base*30, 30_000), base default 1_000), exiting at
maxTransientFailures (15). 404/410 gone; offline pauses with
failures untouched; transport exceptions share the ladder.

Prior mac credit, untouched: MacViewerSession cycle-424
eventQueueStep (499/502/503/504 all reset, linear backoff) —
pre-#378 behaviour; wiring this policy into that step is
catch-up. MacLoginSeedCaps503, MacDisconnectOrdering507.

macOS parameters: session-scoped queue shared across world
windows (never per-window backoff); monotonic uptime elapsed
so sleep/wake cannot fake a held poll; no entitlement/menu
change. Policy-only, no live wiring faked. UNVERIFIED-ON-APPLE.

Defects recorded, not copied: Android multiplies base*exp
before capping (Long overflow for a huge configured base) —
here saturation is by comparison; a negative minHeldPollMs
would make every immediate 499/502 a held poll — clamped.

Remainder owed: ViewerSession seed-retry/offline/permanent-4xx
escalation and watchdog EventQueue liveness restart (#378
second half); live poll wiring into MacViewerSession step.
Cycle-511 staged re-chain untouched.

Landed: commit 008e36f8e4fc9afa40d7043d80c1d324ad684172,
tree 3f94dfca66cc22f86c49620d33e41b4d65eea927, parent
68423678ebe864f70d4c251cc9f27b0e0f065f85 (API-only landing;
fresh clone execution-risk flagged, untouched). 27 vectors,
balance clean, replica PASS. UNVERIFIED-ON-APPLE.
