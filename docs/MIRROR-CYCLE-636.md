# Mirror cycle 636 (macOS leg)

Queued parity: @Observable batch 18 (no new origin contract
in this leg's brief).

## @Observable batch 18

Migrated end to end (LinkpointApp `@State` owners for Voice /
Poser / ObjectMedia, HUD-slot store in place — no construction
site yet, plain wrapper sites in session window and Poser /
Photo Tools panes, no `$` bindings):

- `VoiceSessionAdapter`
- `MacPoserSessionAdapter`
- `MacObjectMediaSessionAdapter`
- `MacHudSlotCoordinatorStore472`

`@ObservationIgnored` only on session/transport handles, the
poser photo-settings mirror, and object-media caches no view
reads. Tracked: every formerly `@Published` property, the
poser account, and the object-media versions / appliedIds /
pending tables (the session status line derives from them).
Isolation kept even: Poser stays `@MainActor`; Voice /
ObjectMedia / HUD keep their caller-owns-the-thread contract.

Defects fixed, not copied: equal-value setter / refresh /
detach / reset assignments invalidated readers every call —
now equality-suppressed.

~25 ObservableObject stores remain (c615 audit basis ~96, 71
migrated). UNVERIFIED-ON-APPLE (no Xcode on this VM).
