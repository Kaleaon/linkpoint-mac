# Mirror cycle 649 (macOS) — G-646M-1 base recoveryState link

The c646 recovery banner/menu adapter gains its session-side
feeder, `MacSessionRecovery649SessionAdapter`, following the
c648 friends-feed precedent (attach/detach, 1s poll,
synchronous `.value` snapshot). Semantics translated from the
iOS c648 base bridge into macOS parameters: per-window
non-modal banner + Session-menu Retry Reconnect (Cmd-Shift-R),
no sheet, no focus theft.

- Pure stateful mapper over plain feed entries: unknown phases
  ignored, IDLE only clears a base-raised banner, RECOVERED
  only after a base-raised phase, duplicates dropped, negative
  counts clamped, blank message dropped, `canRetry` exact.
- Attach wires the live `retryRecovery()` handler into the c646
  adapter (exactly-once per FAILED episode stays in the c646
  core); detach stops polling and clears a base-raised banner
  before the account-switch `setAccount` clears the handler.
- `activeError` not read yet (type unconfirmed; shell never
  renders raw diagnostics — sanitized `message` carries text).
- No live ViewerSession in the shell yet: nothing attaches
  until the session cycle; banner hidden, menu disabled,
  nothing faked. First Xcode build confirms generated-header
  spellings (`recoveryState`, `retryRecovery`, field names,
  phase string form).

UNVERIFIED-ON-APPLE: no Xcode on this VM; swift_balance +
python replica only.
