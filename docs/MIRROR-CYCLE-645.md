# Mirror cycle 645 — macOS leg

Target (a): linkpoint-base `f9daa792..4d4101fc`
(22 commits, PRs #27/#32/#33/#36/#38, PAT compare read
exactly). Shell-facing contract: `ConnectionState`
gains `RECOVERING`; `RecoveryPhase`
{IDLE, DETECTING, RECONNECTING, RECOVERED, FAILED};
`SessionRecoveryState` snapshot on
`ViewerSession.recoveryState`; `retryRecovery()` manual
retry; budgets event-queue recoveries 3 / caps retries
3 / circuit retries 2 / EventQueue consecutive failures
5 (1s×failures backoff, onHealthy reset, 404 = expired);
six `session.*` string keys en/fr/ja. BaseHttp,
CapabilityAssetCache and the tag-triggered release
workflow are base-internal — no macOS shell surface
(appleMain HttpCFNetwork already rides BaseHttp in base).

macOS: `MacSessionRecovery645` + test vectors, pbxproj
445/446. Base RECOVERING maps onto the shell's existing
`MacConnectionState424.reconnecting` (cycle 424) — one
state, no duplicate; base budgets supersede the 424
Android numbers where they differ (EventQueue 5, not
15). Presentation is desktop-shaped: per-session-window
non-modal banner, Retry Reconnect in the Session menu
(Cmd-Shift-R) enabled exactly when `canRetry`, banner
button mirror, FAILED persistent until dismissed,
RECOVERED transient, offline swaps to
waiting-for-network without burning attempts.
UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: live wiring when the macOS base-framework
link exposes recoveryState/retryRecovery (G-645M-1);
Friends live wiring G-638M-1; first Xcode vectors run.
@Observable migration complete 96/96 (c644).
