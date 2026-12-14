# Mirror cycle 567 (macOS): live SimStats telemetry (#540 remainder)

Origin: Android PR #540 (merge `7cbeceea`) remainder only. Cycle
565 landed the shared state kit (`MacStateKit565`, de949bf4);
this leg does not duplicate it. Mirrored chunk: `Msg.SimStats`
(Low 140) decode/encode, `SimStatId` indices, 1 Hz-throttled
telemetry merge, snapshot formatting, circuit packet counters.

Landed: `Linkpoint/MacSimTelemetry567.swift` +
`Linkpoint/MacSimTelemetry567TestVectors.swift` (pbxproj FE/FF).

macOS translation only (Kaleaon/linkpoint-mac): mouse +
keyboard (Command-Option-S toggles the statistics panel,
Command-C copies the snapshot), multi-window resizable UI (one
panel per viewer window bound to that window's region), menu
bar (View > Statistics, disabled without a live sample),
sandbox file access (export only via user-chosen save panel).
No iOS touch/single-window/safe-area parameters.

Origin defects not copied: packetLossRatio summed resent +
lost over initial sends (double-count, skewed) — loss is
lost/sent, resend rate separate; stale sample stayed "live"
forever — liveness window 5 s, stale marked in formatting;
NaN/Infinity stats could survive merge — non-finite never
replaces a previous value; SimStats from any region overwrote
current telemetry — expected region handle pinned, mismatches
rejected.

Verification: swift_balance via fixed Apple vectors.py import;
Python replica of vector logic. No Xcode here.

UNVERIFIED-ON-APPLE. Catch-ups: G-567-mac-1 live wiring
(SimStats dispatch into per-window panel, menu item, copy/
export); G-567-mac-2 Xcode/Appetize. Still owed: #540
transactions/offline/routes/screen-parity + LocalGrid
remainder, #573 test infrastructure, #487 gyro.
