# Mirror cycle 635 (macOS leg)

Origin: Android `7cfb4851..8003e9d5` — CI only (managed-device
`testedAbi`, stop caching the GMD system image), `.github` action
+ `build.gradle.kts`. No mac contract, so nothing to mirror.
Queued parity instead.

## @Observable batch 17

Migrated end to end (LinkpointApp `@State` owners for MeshLod /
RenderMode / MediaPlayback, WaterPrim stays MacViewerSession's
per-session let, plain wrapper sites, no `$` bindings):

- `MacMeshLodAdapter`
- `MacRenderModeSessionAdapter`
- `MacWaterPrimSessionAdapter`
- `MacMediaPlaybackSessionAdapter`

`@ObservationIgnored` only on session/transport/producer handles,
private caches/registries no view reads, the LOD mesh fetcher, and
the water-prim plan/displacer/environment/supply state (views read
`planVersion`). Tracked: every formerly `@Published` property.

Defects fixed, not copied: equal-value refresh/detach/reset
assignments invalidated readers every call — now
equality-suppressed. Water-prim `planVersion` bumps are genuine
changes and stay unsuppressed.

~29 ObservableObject stores remain (c615 audit basis ~96, 67
migrated). UNVERIFIED-ON-APPLE (no Xcode on this VM).
