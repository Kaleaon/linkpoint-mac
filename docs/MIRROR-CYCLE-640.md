# Mirror cycle 640 (macOS leg)

Target: newest Android landing 22137145..448af79a.
Genuine delta: Friends panel-width completion (#853,
mac policy already landed c638) and renderer recovery
(#856): auto-revert after an interrupted Filament start
plus staged-init optional-material failure staying
non-fatal. This leg mirrors #856 in macOS parameters.

## Translation (never iOS/Android copy)

macOS has one backend (Metal, D177-1) and its fallback
is the degraded profile (D177-2), so Android's
"revert persisted backend to Lumiya GLES" becomes
"launch degraded with the banner up; manual re-select
of Metal in Settings > Graphics (or Re-probe) is the
retry at full profile".

- `MacRenderBackendProbe.encodeRenderAttemptMarker` /
  `interruptedRenderAttemptDetail` /
  `buildInterruptedAttemptFallback` — marker
  `metal:metal`, detail "previous Filament (Metal)
  start did not finish". Defect not copied: unknown
  marker tokens do not fail open into recovery (the
  trunk's `byKey` default would degrade any `x:y`
  leftover); both tokens must match exactly.
- `MacRenderBackendStore`: marker key
  `render_attempt_in_progress` (trunk string). Init
  consumes a leftover marker exactly once and launches
  degraded with `interruptedAttemptDetail` set;
  `beginRenderAttempt()` writes + synchronizes before
  native engine creation, `completeRenderAttempt()`
  clears on engine-ready/fallback. No engine creation
  site exists in this shell yet, so begin/complete have
  no live caller — pinned for the renderer cycle, not
  faked in the SessionView placeholder. Init recovery
  is live (store constructed at app launch).
- `MacStagedOptionalRunner640` (in
  MacStagedMaterialPreload.swift): engine published via
  `onEngineReady` before optional staging; a throwing
  optional prepare is recorded/reported and staging
  continues; core-preload/engine failures still throw
  to the caller's fallback. Attach-false is neither
  attached nor a prepare failure (Android accounting).

Vectors: MacRenderAttempt640TestVectors (marker
goldens, store lifecycle on an isolated defaults
suite, staged broken/good/skip/refused).
UNVERIFIED-ON-APPLE (no Xcode on this VM).

Catch-up: renderer-cycle begin/complete call sites;
G-638M-1 live Friends wiring; @Observable batch 21
(~17 stores); first Xcode vectors run.
