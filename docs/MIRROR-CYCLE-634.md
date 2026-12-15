# Mirror cycle 634 (macOS leg)

Origin: Android `ae14ae9f..7cfb4851` — stop R8 minifying the
release app (Joe's directive), `publish.yml` + `build.gradle.kts`
only. Android build config; macOS has no minifier contract, so
nothing to mirror. Queued parity instead.

## @Observable batch 16

Migrated end to end (LinkpointApp `@State` owners, plain wrapper
sites, no `$` bindings):

- `MacChatModernisationSessionAdapter`
- `MacGameControlSessionAdapter`
- `MacGroupChatSessionAdapter`
- `MacPaymentSessionAdapter`

`@ObservationIgnored` only on session handles, timers,
controller/haptic handles, observers, and private caches no view
reads. Group-chat drafts/group names and payment group-name maps
stay tracked (UI-read through computed accessors).

Defects fixed, not copied: equal-value poll/refresh/reset
assignments invalidated readers every tick (group-chat 1 s poll,
game-control tick, payment balance refresh, detach clears) — now
equality-suppressed.

~33 ObservableObject stores remain (c615 audit basis ~96, 63
migrated). UNVERIFIED-ON-APPLE (no Xcode on this VM).
