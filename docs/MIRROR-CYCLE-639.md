# Mirror cycle 639 (macOS leg)

Queued parity: @Observable batch 20 (no new origin
contract this cycle). Friends live wiring (G-638M-1)
remains the larger gap — no live FriendsScreen exists
yet — so the bounded batch goes first.

## @Observable batch 20

Migrated end to end (LinkpointApp `@State` owners for
the texture cache and diagnostics-center singleton,
background engine stays a plain app-level let, plain
wrapper sites in SessionView / Diagnostics Settings /
texture diagnostics readout, no `$` or environment
sites):

- `GpuTextureCache`
- `MacBackgroundAssetCacheEngine`
- `MacWorldInputFocusController`
- `MacDiagnosticsCenter`

`@ObservationIgnored` only on queue/lock-confined
internals, handlers/listeners, pointer capture, and
the diagnostics reporter/store/settings seams.
Tracked: every formerly `@Published` property plus
the focus gates. Isolation kept even: texture cache
and focus stay `@MainActor`; engine and center keep
caller-owns-thread.

Defects fixed, not copied: focus gates were plain
vars on an ObservableObject (views reading them never
invalidated — stale pane), now tracked; engine
telemetry was written on its background queue in
`stop()`/`runSweepInternal`, bypassing the main-queue
publish hop, now every tracked write lands on main;
equal-value assignments (per-frame diagnostics,
pending count/status, held-key auto-repeat, telemetry
republish) equality-suppressed.

~17 ObservableObject stores remain (c615 audit basis
~96, 79 migrated; LoginViewModel's form bindings are
the notable dedicated-batch candidate). UNVERIFIED-
ON-APPLE (no Xcode on this VM).

Catch-up: G-638M-1 live Friends wiring; batch 21
(~17 stores); first Xcode vectors run.
