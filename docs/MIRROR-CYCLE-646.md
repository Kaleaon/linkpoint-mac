# Mirror cycle 646 — macOS leg

Target: c645 catch-up G-645M-1 — live wiring of
`MacSessionRecovery645` into the session window + menu bar.
Parent c3ceeae5 (fresh-read, unchanged).

macOS: `MacSessionRecovery646Live` (pure core + @Observable
adapter + banner view) + test vectors, pbxproj 447/448;
`LinkpointApp` wiring — app-level adapter, per-main-window
non-modal top banner overlay (world visible/interactive, not
focusable, no sheet/alert, no focus theft), Session menu
Retry Reconnect Cmd-Shift-R enabled exactly when base
`canRetry` and a live handler is attached, banner Retry
mirror, scene-phase feed, account-switch reset. Core:
exactly-once snapshot ingest, exactly-once manual retry per
FAILED episode, background/offline deferral flushing once
when active+online (attempts not burned), FAILED persistent
until dismissed/retried, RECOVERED transient (6 s),
waiting-for-network while offline. swift_balance ([],0) x3.
UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: G-646M-1 base-framework link exposing
recoveryState/retryRecovery to attach the live seam (until
then banner hidden, menu disabled — nothing faked);
Friends live wiring G-638M-1; first Xcode vectors run.
Disk 51 GB, below floor — source-only, no downloads.
