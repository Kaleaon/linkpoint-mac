# Memory pressure + texture sampling perf (macOS)

Mirror cycle 136 (Dec 4, 2026) — the macOS shell-side mirror of
the Android trunk commit `a3349b9a` ("perf: optimize memory
management and texture sampling", committed
2026-12-04T16:11:19Z = 10:11:19 CST, parent `8b9d7f38`,
21 files, +647/−137), read in full from the GitHub API by
the macOS leg itself — never briefed from a summary alone.
Record: `docs/MIRROR-CYCLE-136.md`.

The trunk commit has three mirrorable parts; all three land
here, in macOS parameters. The trunk's `core/` changes
(`TextureData`, `CapabilityAssetCache`, `AssetFetcher`,
`ViewerSession` prefetch wiring, `SoundFetcher` /
`SoundScene`, `BackgroundAssetCache`, `DynamicCubemap`,
`SceneStore`) are trunk-vendored core — NOT ported as macOS
core code. They are recorded as a base follow-up (below),
not landed here. Base-seed untouched (U-67 in flight,
Windows-loop Session 2 flag blocks base-seed ops).

## F136.1 — Memory pressure: a DispatchSource source, graded like the trunk

Android: `largeHeap` (manifest) + `LinkpointApp.
onTrimMemory` → `ViewerHost.trimMemory(aggressive)` —
non-aggressive releases textures + sculpts, aggressive
adds meshes + materials + sounds; raw assets stay in the
disk cache so visible assets reload without re-downloading.
The trunk also bounds the decoded caches with an LRU
(`TextureData` decoded/mip LRU + `CapabilityAssetCache`
`maxCachedBytes` + `AssetFetcher` decoded-entry cap).

macOS translation (`Linkpoint/MacMemoryPressure.swift`,
new — `MacMemoryPressure`, `MacMemoryPressureLevel`,
`MacMemoryPressureTrimTarget`,
`MacMemoryPressureTrimPolicy`):

- There is no `largeHeap` on macOS — macOS apps have no
  fixed heap cap. The answer here is releasing buffers,
  not raising a limit. Nothing is invented to stand in
  for it.
- There is no `onTrimMemory` lifecycle call and no
  iOS memory-warning path. A macOS desktop app has a
  system-wide memory-pressure signal, and it is a
  resizable multi-window app, so ONE pressure source
  serves the whole app (every world-view window shares
  the same caches). The correct macOS mechanism is a
  `DispatchSource` memory-pressure source (`.warning` /
  `.critical`) — that is what `MacMemoryPressure` owns.
- Grading maps directly: `.warning` is the trunk's
  non-aggressive tier, `.critical` the aggressive tier
  (`MacMemoryPressureTrimPolicy.targets(for:)` — pure,
  vector-pinned).
- Wired: `GpuTextureCache.handleMemoryPressure()`
  (uploaded textures not used this frame — the trunk's
  `textures.trimMemory()` tier), started from
  `LinkpointApp`'s launch `.task` beside
  `backgroundAssetCacheEngine.start()`. `start()` is
  idempotent, so a re-run of that task (login/session
  view swap) is a no-op. The source fires on its own
  serial queue and hops to the main actor before
  calling the handler (the same hop `GpuTextureCache`'s
  own notification handler makes). The source counts
  events by level (`pressureEventsTotal` /
  `warningCount` / `criticalCount` / `lastLevel`) so a
  pressure event stays visible as one.
- The existing `NSApplication.
  didReceiveMemoryWarningNotification` observer in
  `TextureEviction.swift` is left exactly as it is —
  it is a first-Xcode-build pin there (confirm the
  AppKit symbol name), and this cycle does not churn
  it. The DispatchSource source is the primary path.

## F136.2 — Preview-mip trim: `MacProgressiveTextureStore.trimMemory()`

Trunk `TextureFetcher.trimMemory` drops completed
decoded full + mip entries and clears the raw-J2K ring.
macOS (`MacPredictiveTexturePreloader.swift`):
`trimMemory()` drops completed preview-mip entries +
the raw-J2K promotion ring and returns the counts, so
the pressure diagnostics can say what a trim freed.
Full entries are NOT dropped here — and the difference
is deliberate, not an omission: this store tracks only
state flags, not decoded pixels (the pixels live in
the fetcher; uploaded full textures live in
`GpuTextureCache`, released by `handleMemoryPressure`).
Dropping a `hasFull` flag would lie about state the
store does not own.

## F136.3 — Avatar prefetch at 128 px, not full-res

Android: `ViewerHost` routes the avatar-prefetch
`requestTexture` through `textures.requestMip(it,
TextureFetcher.AVATAR_PRELOAD_MIP_DIM)` = 128 px, so
off-screen avatars warm raw J2K + a lightweight 128 px
preview instead of decoding full 512 px RGBA8 bitmaps
into heap.

macOS (`MacBackgroundAssetCache.swift`):
`MacAvatarPrefetchHooks` gains `requestTextureMip:
((UUID, Int) -> Void)?` (nil default), and
`warmTexture` prefers it at
`MacProgressiveTextureStore.avatarPreloadMipDim`
(128) when the session wiring bound it, falling back
to `requestTexture` (full) when nil — never silently
dropping the warm. The 128 constant itself already
existed (`avatarPreloadMipDim`, and the preloader's
`selectTargetMipDimension` already picks it for near
avatars) — this cycle wires the background prefetcher
to the same constant; it does not re-pin it. The
`requestTextureMip` binding to the progressive store's
`requestMip` is owed to the session / world-view wiring
that starts the prefetcher (O-136-1 — see below); the
prefetcher is constructed in `LinkpointApp` but
`startAvatarPrefetcher` has no caller yet, so no live
hook exists to bind today, and none is faked.

## F136.4 — Allocation removal: `forEachObject`, the OOM-bug half

The trunk commit also removes snapshot-list allocations
from the hot paths (`SceneStore.forEachObject`, used by
`checkObjectMedia` / `checkWaterPrimMarkers`). That is
the same class of allocation behind Joe's bug report
shipped in the commit (see F136.6).

macOS (`MacPredictiveTexturePreloader.swift` +
`MacBackgroundAssetCache.swift`):
`MacPredictiveScene` gains a `forEachObject(_:)`
default implementation (iterates the snapshot, so
existing conformances compile unchanged — a scene
that can walk its live objects without a copy
overrides it and the copy disappears), and
`prefetchAvatarAssets` walks the live scene with it
instead of `scene.snapshot()` — the poll runs every
1.5 s, so the copy was per-poll heap churn. The
empty-scene case is covered by the `avatars.isEmpty`
guard, so no snapshot is needed to test for it.

## F136.5 — Clamp sampler for the refraction map + resize ordering

Android: `Materials.clampLinearSampler`
(`TextureSampler(LINEAR, LINEAR, CLAMP_TO_EDGE)`) —
the single-level offscreen refraction target is sampled
linear (no mip chain) and clamp-to-edge (no UV wrap);
every `uRefractionMap` bind in `EnvironmentRenderer`
and `WaterPrimRenderer` uses it. `WorldRenderer.
surfaceChanged` unbinds the refraction map before
resizing the pass and rebinds the new mono target
after, instead of waiting ~1 s for the next sync.

macOS:

- `MacRefractionSampler` (`MacWaterRefractionContract.
  swift`, new — pure value: min / mag / wrap /
  `mipLevels`) with `.clampLinear` (linear / linear /
  clamp-to-edge, 1 level). `MacWaterRefractionContract.
  refractionSampler` is that value. The previous
  sampler — linear-mipmap-linear + repeat, the general
  texture sampler — must never bind `uRefractionMap`
  on either water kind.
- Both backend protocols carry the sampler now:
  `MacRegionWaterEnvironmentBackend.
  applyRegionRefractionMap(texture:useRefraction:
  sampler: = .clampLinear)` and
  `MacWaterPrimRendererBackend.applyRefractionMapBind(
  handle:texture:sampler: = .clampLinear)` — defaulted,
  so existing conformances compile unchanged, and
  both bind call sites pass `.clampLinear`
  explicitly. The backend applies it onto the
  material when it lands (O87-1); mac-seed holds no
  `.mat` / `.filamat`, so no pixel changes until the
  world view lands.
- Resize ordering: `MacWaterPrimSessionAdapter.
  resizeRefractionPasses(viewportWidth:viewportHeight:
  mono:stereo:regionWater:primRenderer:)` (new) is
  the ONLY resize path the world view should call —
  it unbinds (nil) on both water kinds, resizes the
  mono pass then left (`width / 2`) then right
  (`width - width / 2`, the trunk's split, odd pixel
  to the right), and rebinds the new mono texture
  immediately. `MacRefractionPass.resize` and
  `MacStereoRefractionPasses.resize` both carry the
  ordering note: a resize destroys the target texture
  the water materials still reference, so a direct
  call from anywhere else must keep the same order.
  The per-eye binds still happen per eye in the
  frame loop (`bindStereoEyeRefractionMap`).

## F136.6 — Joe's bug report in the commit: tracked, not mirrored

The commit ships `public/assets/aistudio/
linkpoint-bug-6d6e08bb48b02b7682022019_f394fe64.md` —
Joe's bug report, NOT code. It names a real bug macOS
must track:

- `java.lang.OutOfMemoryError` on the Android heap
  (201,326,592 B limit, <1% free after GC) inside
  `ViewerSession.pruneMediaImpls` — a `HashSet` /
  `toSet` allocation over the scene snapshot in
  `checkObjectMedia`, on a connected session in
  region `Pailistia` (device: Google sdk_gphone64_arm64,
  Android 15, app 2.0.0, Filament 1.81.0).
- macOS status (O-136-3): the macOS media-prune path
  (`MediaPlaybackSessionAdapter.pruneMediaImpls`)
  already prunes against the producer's version table
  instead of a scene snapshot, so it never builds the
  HashSet the trunk built — verified by reading the
  path, not assumed. The remaining macOS exposure was
  the snapshot copy in the 1.5 s prefetch poll,
  removed this cycle (F136.4). The report file itself
  is NOT copied into mac-seed.

## Decisions

- D-136-1: One DispatchSource pressure source for the
  whole app (not one per window) — the caches are
  app-wide, and macOS pressure is system-wide.
- D-136-2: The pressure handler purges uploaded
  textures at either level; the critical tier's
  meshes/materials/sounds are named in the policy but
  not wired — mac-seed holds no decoded cache for
  them to trim (O-136-2). Naming the tier without a
  seam to call is honest; pretending the tier is
  wired would be fake parity.
- D-136-3: `trimMemory()` drops preview mips + raw
  ring only, never `hasFull` flags — the store does
  not own decoded pixels (F136.2).
- D-136-4: `requestTextureMip` is optional with a
  full-request fallback — the prefetcher has no live
  caller yet, so a non-optional hook would be a
  promise the app cannot keep (O-136-1).
- D-136-5: The sampler is a pure value on the
  contract, applied by the backend — mac-seed has no
  live Filament sampler object to set (O87-1).
- D-136-6: No per-cycle vectors script file this
  cycle — the fixed-name rule (Joe, Dec 2) names
  `vectors.py` + `heads.py` as the Apple fixed
  scripts and bans `cycleNN-*-vectors.py`. The
  vectors below were run as ad-hoc checks (no
  persisted script file) and their results are
  recorded here + in `docs/MIRROR-CYCLE-136.md`.
  Prior macOS legs' per-cycle vectors files in
  `hidden_files/` remain the reusable pattern if Joe
  relaxes the rule; this leg does not mint another.

## Open items

- O-136-1: Bind `requestTextureMip` to the
  progressive store's `requestMip` + wire
  `MacProgressiveTextureStore.trimMemory()` into the
  pressure handler — owed to the session / world-view
  wiring that starts the avatar prefetcher and creates
  the store (no live instance exists in the app yet).
- O-136-2: Aggressive-tier meshes / materials /
  sounds trim — needs a decoded in-memory cache for
  them to exist in mac-seed (`MacMeshFetcher` keeps
  download state + decoded entries behind its own
  fetch API with no trim seam; the background cache
  engine holds pending disk writes + telemetry, not
  decoded buffers).
- O-136-3: The OOM bug's macOS exposure — the
  prefetch-poll copy is removed (F136.4); the media
  prune path is already snapshot-free. Re-check if a
  macOS media-prune path ever starts snapshotting the
  scene.
- O-136-4: First Xcode build — `MacMemoryPressure`
  (`makeMemoryPressureSource`, `.warning` /
  `.critical` mask), `@StateObject` lifetime across
  login/session swaps, the `Task { @MainActor in }`
  hop, the defaulted `sampler:` protocol params, and
  the `entries[id]?.hasMip = false` optional-chaining
  assignment in `trimMemory()` are all first-build
  pins. No Xcode compile exists on this VM — Apple
  proof pending.
- O-136-5: No live world view drives a refraction
  bind or a resize yet (O87-1) — the sampler +
  ordering are contract + seam, not pixels on screen.

## Base follow-up (for the base sessions, not landed here)

The trunk commit's `core/` changes are trunk-vendored
core and belong in linkpoint-base commonMain, not in a
shell: bounded decoded/mip LRU accounting in
`TextureData` (`trimMemory`, `decodedFullBytes` /
`decodedMipBytes`, `TextureEviction.gpuBytes`
tracking), `CapabilityAssetCache` byte-bounded LRU +
`trimMemory`, `AssetFetcher` mesh/material/sculpt
decoded-entry caps + `trimMemory`, `ViewerSession`
avatar-prefetch `requestMip(128)` wiring +
`forEachObject` hot-path change, `SoundFetcher` /
`SoundScene` trim + iteration change,
`BackgroundAssetCache` + `DynamicCubemap` +
`SceneStore.forEachObject`. Base-seed untouched this
cycle (U-67 in flight, Windows-loop Session 2 flag).
No WORK-QUEUE claim made (the base sessions own the
claim).

## Verification

Vectors (ad-hoc checks, no persisted script file —
D-136-6): 24/0/0 — C136-1..C136-18 below (23 source /
pbx checks + the OpenSim probe), run against the
working tree before the code commit; `--landed`
re-run after the push is recorded in
`docs/MIRROR-CYCLE-136.md`.

- C136-1: `MacMemoryPressure.swift` exists; creates
  a DispatchSource memory-pressure source with event
  mask `[.warning, .critical]`; `level(for:)` maps
  `.critical` → `.critical`, `.warning` → `.warning`,
  `.normal` / empty → nil.
- C136-2: `MacMemoryPressureTrimPolicy`: warning
  targets are exactly {decodedTextures, previewMips,
  rawPromotionRing}; critical adds {meshes, materials,
  sounds}.
- C136-3: `start()` is idempotent (`guard source ==
  nil`); `stop()` cancels; the event handler hops via
  `Task { @MainActor in ... }` and counts events by
  level.
- C136-4: `LinkpointApp` holds `@StateObject
  memoryPressure`; the launch `.task` sets
  `onPressure` (calls
  `textureCache.handleMemoryPressure()`) and calls
  `memoryPressure.start()`.
- C136-5: `MacProgressiveTextureStore.trimMemory()`
  drops `hasMip` flags + the raw ring, returns the
  counts, and never touches `hasFull`.
- C136-6: `MacPredictiveScene.forEachObject`
  extension exists; `prefetchAvatarAssets` walks with
  `scene.forEachObject` and contains no
  `scene.snapshot()` call.
- C136-7: `requestTextureMip` is optional-nil by
  default; `warmTexture` calls it with
  `avatarPreloadMipDim` when set, else
  `requestTexture`.
- C136-8: `avatarPreloadMipDim` is 128;
  `selectTargetMipDimension` still picks it for near
  avatars (pre-existing pin, unchanged).
- C136-9: `MacRefractionSampler.clampLinear` is
  linear / linear / clamp-to-edge / 1 level;
  `MacWaterRefractionContract.refractionSampler` is
  `.clampLinear`.
- C136-10: Both backend protocols carry a `sampler:`
  param defaulting to `.clampLinear`; both bind call
  sites pass `sampler: .clampLinear` explicitly; no
  `uRefractionMap` bind call remains without a
  sampler argument.
- C136-11: `resizeRefractionPasses` order in source:
  nil-unbind → mono resize → stereo resize → mono
  rebind (`mono.texture`).
- C136-12: Both pass `resize` docs carry the
  ordering note naming `resizeRefractionPasses`.
- C136-13: Swift brace/paren/bracket balance clean
  on every file touched (comment/string-aware scan).
- C136-14: pbxproj referential validation — all 412
  definitions carry unique ids (410 at HEAD + the 2
  new `...12B` ids); `...12B` build + ref defined
  exactly once each; Sources build-file definitions
  (202) == Swift files on disk (202); Sources phase
  entries (202) == disk; every disk Swift file has a
  file reference (202).
- C136-15: No iOS code copied (no UIKit /
  `UIApplication` / `UIDevice` in new/edited files);
  no base-seed touch; no new script file created.
- C136-16: Local OpenSim answers HTTP 404 (grid
  listening).
- C136-17: Trunk commit record verified via the API:
  `a3349b9a`, parent `8b9d7f38`, message "perf:
  optimize memory management and texture sampling",
  21 files.
- C136-18: The bug-report file is NOT mirrored into
  mac-seed; its OOM is recorded (F136.6) and the
  macOS prune path verified snapshot-free.

No Xcode compile — Apple proof pending. No live
world view — no pixel changes on screen until it
lands (O87-1, O-136-5).
