# Mirror cycle 655 (macOS) — reconnect-retry token latch

Linux c654 (`ReconnectRetryTokenPolicy`, D-C654-1..4)
translated to macOS parameters: per-window latch on
`MacSessionRecovery646Core`, Retry Reconnect stays the
Session-menu item (Cmd-Shift-R) mirrored by the banner
button, no keyboard-focus theft, sandbox/entitlements
unchanged. Not an iOS copy.

Audit defects in the c646 `pendingRetry` bool this
replaces: it was not bound to the requesting episode, so
a background/offline-deferred retry survived
failed -> recovered -> failed and auto-fired on a FAILED
episode the user never asked to retry; a canRetry
withdrawal in the same phase left it stuck pending;
`retryEnabled` ignored pending/retried so the menu item
and banner button stayed enabled after a request; no
token meant a consumer refusal could not be correlated
with the request it refused; `reset()` zeroed the
episode counter, reusing identities across logins.

- M655-1 Exactly once per episode: monotonic token from
  1, never reused (release/cancel/reset included); a
  second issue for the same episode while pending is
  `duplicatePending` and mints nothing.
- M655-2 Stale/refused never mint: wrong presented
  episode is `refusedStaleEpisode`; not FAILED+canRetry
  is `refusedNotRetryable` (initial connect failure
  still never retries reconnect).
- M655-3 State-driven resolution: `observe` on every
  ingest clears the token when recovery leaves FAILED,
  canRetry is withdrawn, or episode identity changes;
  offline/online toggles within the episode keep it.
  `release(token)` exact-match only (releasing the sent
  token re-arms the episode); `cancel` on logout keeps
  the sequence.
- M655-4 Consumer: adapter exposes `pendingRetryToken`
  + `releaseRetry(token:)`, Retry disables while pending
  or already retried, and the base `retryRecovery()`
  handler (seam unchanged, `() -> Void`, c649 attach
  site untouched) fires only for an issued token —
  immediately or on the deferred flush. The latch stays
  pending after send until recovery leaves FAILED.

New: `MacReconnectRetry655.swift` +
`MacReconnectRetry655TestVectors.swift` (pbxproj
465/466). Modified: `MacSessionRecovery646Live.swift`
(core latch + adapter enablement/token surface).

UNVERIFIED-ON-APPLE (no Xcode on this VM): balance +
replica proof only. Catch-up: Xcode run of the
Session menu/banner disablement and the live
retryRecovery() flush once the base-framework link
exposes it (G-646M-1).
