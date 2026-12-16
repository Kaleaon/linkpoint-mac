# Mirror cycle 656 (macOS) — typed reconnect-retry resolution

Apple origin delta ab67fe33..06db7c8b is a SwiftFormat
indent fix (+51/-51, no semantics) — nothing to mirror.
Queued parity instead: Linux c655
(`ReconnectRetryResolutionPolicy`, D-C655-1..4)
translated to macOS parameters: per-window state on
`MacSessionRecovery646Core`, Retry Reconnect stays the
Session-menu item (Cmd-Shift-R) mirrored by the banner
button, a window opened after a refusal reads the
retained outcome, no keyboard-focus theft, no modal,
sandbox/entitlements unchanged. Not an iOS copy.
Stores are 96/96 and G-646M-1's adapter landed c649;
the remaining G-646M-1 item is the live base-framework
link + Xcode run, which this VM cannot do.

Audit defects in the c655 consumer this wraps:
`releaseRetry(token:)` was the only answer, so a
terminal refusal re-armed the episode like a retryable
one (re-issue loop into the same refusing verb); no
outcome was retained for a late window; `issue`
silently overwrote a pending token minted for a
different episode; the token sequence had no ceiling
guard.

- M656-1 Typed resolution, retained: accepted /
  refusedRetryable / refusedTerminal for the exact
  pending token, (outcome, token) retained. Accepted
  keeps the latch pending until recovery leaves
  FAILED and is terminal for resolution
  (alreadyResolved, never a release).
- M656-2 Refusal classes differ: refusedRetryable
  clears and the same episode may issue afresh (new
  token); refusedTerminal clears but blocks re-issue
  for that exact episode (refusedBlockedTerminal)
  until the episode changes, recovery leaves
  FAILED+canRetry, or cancel on logout.
- M656-3 Stale/invalid never mutate (staleToken /
  noPending); issue while ANY token is pending is
  duplicatePending; sequence ceiling is
  refusedSequenceExhausted, never overflow.
- M656-4 Consumer: adapter exposes retryBlocked +
  lastRetryOutcome beside pendingRetryToken, Retry
  disables while pending OR blocked, c655
  releaseRetry stays the refusedRetryable spelling,
  handler seam unchanged (() -> Void).

New: `MacReconnectRetryResolution656.swift` +
`MacReconnectRetryResolution656TestVectors.swift`
(pbxproj 467/468). Modified:
`MacSessionRecovery646Live.swift` (core resolution
state + adapter surface).

UNVERIFIED-ON-APPLE (no Xcode on this VM): balance +
replica proof only. Catch-up: Xcode run of the
Session menu/banner blocked disablement and the live
retryRecovery() resolution once the base-framework
link exposes it (G-646M-1 remainder).
