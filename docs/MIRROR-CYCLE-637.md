# Mirror cycle 637 (macOS leg)

Queued parity: @Observable batch 19 (no new origin contract
in this leg's brief).

## @Observable batch 19

Migrated end to end (LinkpointApp `@State` owners for the
Language / Recording Consent adapters and the auto bug
reporter, Graphics Settings sections `@State` monitor,
plain wrapper sites in the Settings panes and crash popup,
reporter via `.environment` / `@Environment(...self)` on
the login window, no `$` bindings):

- `MacLanguageAdapter`
- `MacRecordingConsentAdapter`
- `MacDisplayPowerMonitor`
- `MacAutoBugReporter`

`@ObservationIgnored` only on push handlers, login tokens,
monitor flag/started/observer, and reporter center/lock/
rings/context provider. Tracked: every formerly
`@Published` property plus reporter `reports` /
`pendingCrashPrompt` (login count + crash sheet derive
from them). Isolation kept even: monitor stays
`@MainActor`; adapters/reporter keep caller-owns-thread.

Defects fixed, not copied: reporter `reports` was
`private` yet LoginView read it (latent compile defect) —
now tracked `private(set)`; equal-value push/refresh
assignments equality-suppressed.

~21 ObservableObject stores remain (c615 audit basis ~96,
75 migrated). UNVERIFIED-ON-APPLE (no Xcode on this VM).
