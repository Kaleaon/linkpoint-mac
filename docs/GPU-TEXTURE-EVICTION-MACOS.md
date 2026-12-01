# GPU texture memory eviction — macOS shell side (design §6)

Mirror cycle 8, Nov 30, 2026. Mirror target: **GPU texture
memory eviction**, landed in Linkpoint-Android remote main
`158606e0` (local `1186656`, tree `7ac424b7`; Android sessions
231/232/233, COMPLETE ~20:35 CST). This doc is the macOS
parity spec: what the Android trunk did, how the macOS shell
translates it, what was deliberately not copied, and the test
vectors that pin it.

## Source pins

- Android policy: `core/src/main/kotlin/app/linkpoint/core/image/TextureEviction.kt`
  (local linkpoint-android tree — read at this cycle).
- Android integration: `app/src/main/kotlin/app/linkpoint/viewer/world/GpuTextures.kt`
  (`beginFrame`, `get`, `evictFor`, `destroy`; `MAX_UPLOADS_PER_FRAME = 2`).
- Android tests: `core/src/test/kotlin/app/linkpoint/core/TextureEvictionTest.kt`
  (12 tests, 12/12; full `all` 55 classes — failures only the
  standing socket set).
- Capture note: `~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/gpu-texture-eviction-s231.md`.
- Design: `NEW-VERSION-DESIGN.md` §6 (spec-capture
  browser-task:e1b3487a, pinned official viewer `cf58687`).
  LOD policy (`selectMeshLod` + `MeshFetcher` wiring) is a
  LATER chunk — NOT this one.

## What the Android trunk landed

- `TextureEviction.DEFAULT_BUDGET_BYTES` — 256 MiB trunk
  default.
- `selectVictims(entries, incomingBytes, budgetBytes,
  usedThisFrame)` — oldest `lastUsedFrame` first, never an
  entry used this frame; empty when the projected total fits;
  an incoming texture larger than the whole budget still gets
  admitted after evicting every eligible entry.
- `gpuBytes(data)` — exact mip-chain sum
  (`TextureData.levels`, RGBA8).
- `GpuTextures` integration: frame counter, `lastUsed` /
  `bytes` accounting, `evictFor` on upload,
  `textureCount` / `textureBytesUsed` diagnostics,
  `beginFrame` (clears `usedThisFrame`, bumps the frame,
  resets the per-frame upload count, capped at 2 uploads per
  frame so a burst of arrivals does not stall one frame).

## The viewer's mechanism (design §6 — what this is NOT)

Under pressure the official viewer does NOT evict whole
textures: it raises discard levels (mip shedding via
`LLImageGL::scaleDown()`, driven by virtual size / on-screen
state / discard bias; `llviewertexture.cpp:3035`,
`llviewertexturelist.cpp:901` at cf58687). Whole-texture
deletion exists only as a lazy flush (refs ≤ 3,
lastReferenced > 30 s). The trunk uploads each texture as one
immutable Filament texture with its full RGBA8 mip chain, so
it has NO re-upload-at-lower-discard path — whole-texture
eviction under a byte budget is the trunk's translation, a
DELIBERATE trunk deviation recorded in the design, not a
parity miss to chase silently. The macOS shell inherits the
deviation: it evicts whole textures too.

## macOS surface

`Linkpoint/TextureEviction.swift` (new, in Sources + group):

| macOS piece | Android / base pin |
|---|---|
| `TextureEviction.defaultBudgetBytes` (256 MiB) | `TextureEviction.kt: DEFAULT_BUDGET_BYTES` |
| `TextureEviction.Entry` (id, bytes, lastUsedFrame) | `TextureEviction.Entry` |
| `TextureEviction.selectVictims` | `TextureEviction.kt` — identical semantics; Swift's `sorted(by:)` is stable, so equal `lastUsedFrame` keeps insertion order exactly as Android's `sortedBy` does |
| `TextureEviction.gpuBytes(levelByteCounts:)` | `TextureEviction.gpuBytes` — the caller passes the level byte sizes; the shell has no `TextureData` yet |
| `TextureEviction.mipChainByteCounts(width:height:)` | `TextureOps.mipChain` (`TextureData.kt`) — RGBA8 level sizes, level 0 first, down to 1x1 |
| `TextureEviction.viewerBudget(vramMB:settingMB:)` | `LLViewerTexture::updateClass`, `llviewertexture.cpp:483` — the viewer formula, as a test-vector / diagnostics helper only; the trunk budget stays 256 MiB until a `Prefs` key and VRAM detection land |
| `GpuTextureCache` (`@MainActor`, `ObservableObject`) | `GpuTextures` accounting shape — frame counter, `lastUsed`/`bytes`, `usedThisFrame`, `beginFrame`, `noteUsed`, `admit` (evict-then-record), `evictFor`, `evictUnused`, `remove`, `reset`; `textureCount` / `textureBytesUsed` diagnostics |
| `GpuTextureCache.onEvict` | `engine.destroyTexture` in Android `evictFor` — the seam: the world view sets it to destroy the Filament texture per evicted id; nil until the Filament scene lands, and until then eviction drops the accounting only (recorded, never hidden) |
| `TextureEvictionDiagnostics` + `TextureEvictionDiagnosticsView` | `textureCount` / `textureBytesUsed` diagnostics — count, bytes vs budget, eviction totals, manual "Free unused textures" button |
| Memory-pressure purge (`handleMemoryPressure`) | macOS addition, no Android counterpart — `NSApplication.didReceiveMemoryWarningNotification` triggers `evictUnused()` (every texture not used this frame); the purge is counted separately (`pressureEvictionsTotal`) so it stays visible as an event |

Wiring (this chunk): `LinkpointApp` holds the cache as a
`@StateObject` (same pattern as the voice/text-mode models)
and passes it to `SessionView`; the session window shows
`TextureEvictionDiagnosticsView` (count, bytes vs the 256 MiB
budget, evictions, purge button); the menu bar gains a GPU
menu with the same two diagnostic lines (same pattern as the
Voice menu); Log Out calls `textureCache.reset()`.

Not in this chunk (the shell has no Filament scene and no
live `ViewerSession` yet): the actual Filament upload /
destroy calls (`onEvict` unwired — nil), the 2-uploads-per-
frame cap (Android `GpuTextures.MAX_UPLOADS_PER_FRAME` —
belongs to the world view's upload path, not the cache),
the lazy-flush 30 s trigger (recorded as a follow-up in §6),
fetch priority by virtual size (not built — the trunk
fetcher has no per-face pixel area), the `Prefs` budget key,
VRAM detection for the viewer formula.

## macOS parameters

Mouse + keyboard, multi-window resizable desktop UI, menu
bar — no iOS code, no touch assumptions. The cache is
per-session (one scene's texture set is shared by every
world-view window of that session), and the diagnostics live
in the session window + the menu bar, never in a phone-style
single screen. The memory-pressure trigger is macOS-native:
the system posts the warning; the shell never polls for it.

## Traps NOT copied

- Do NOT implement the viewer's discard-level mip shedding
  as if it were whole-texture eviction — the two mechanisms
  differ; this file is the whole-texture one, and the
  deviation is recorded in §6 and in the file header.
- `llviewertexturemanager.cpp` does NOT exist at cf58687
  (`LLViewerTextureManager` is a static-only interface in
  `llviewertexture.h:619`); `setCachedRawImage` does not
  exist at cf58687 — the discard path is `scaleDown()`.
- No generic object-count cap (the viewer has none).
- Rigged volumes are NOT excluded from culling (dynamic
  LastAnimExtents bounds instead) — recorded in §6; not a
  reason to exempt any texture from eviction here.
- LOD thresholds `{0.03, 0.06, 0.24, 3.0}`,
  `RenderVolumeLODFactor` 1.0, no hysteresis — the LOD
  policy chunk, NOT this one; nothing in this file selects a
  mesh LOD.

## Test vectors

Checked by Python transliteration of the exact Swift
functions (`/tmp/mirror8_verify.py` — kept as the run
record, not in the repo): all 32 pass. V1–V12 are Android's
`TextureEvictionTest` 12, same numbers; V13–V32 are the
macOS additions.

- V1 `gpuBytes` sums mip levels: 4x4 RGBA8 base (64) + 2x2
  (16) + 1x1 (4) = 84.
- V2 under budget evicts nothing: entries (100@f1,
  100@f2), incoming 100, budget 1000 → [].
- V3 exactly at budget evicts nothing: (400@f1, 400@f2),
  incoming 200, budget 1000 → [].
- V4 evicts oldest first until under budget: (400@f1,
  400@f5, 400@f3), incoming 200, budget 1000 → [1].
- V5 evicts several oldest in order: (300@f1..f4),
  incoming 300, budget 1000 → [1, 2].
- V6 never evicts used-this-frame: V4's entries, used {1}
  → [3].
- V7 all used this frame means nothing can be evicted:
  (400@f1, 400@f2), incoming 500, used {1, 2} → [].
- V8 oversize incoming still admitted after evicting all
  eligible: (400@f1, 400@f2), incoming 2000 → [1, 2].
- V9 oversize incoming keeps used-this-frame: as V8, used
  {1} → [2].
- V10 empty entries evict nothing.
- V11 equal `lastUsedFrame` keeps insertion order:
  (300@f7 ×3), incoming 300, budget 600 → [1, 2].
- V12 default budget is 256 MiB (268,435,456 bytes).
- V13 viewer budget, VRAM 2048 MB, setting 0 →
  budget 1024 MB, target 768 MB.
- V14 viewer budget, VRAM 4096 MB, setting 0 →
  budget 2048 MB, target 1536 MB.
- V15 viewer budget, VRAM 512 MB, setting 0 → budget
  1024 MB (the 1024 floor), target 768 MB.
- V16 viewer budget, VRAM 8192 MB, setting 0 →
  budget 4096 MB, target 3276 MB.
- V17 viewer budget, setting 512 MB → budget 512 MB,
  target 768 MB (the floor wins over `budget − 512 = 0`).
- V18 viewer budget, setting 2048 MB → budget 2048 MB,
  target 1536 MB.
- V19 mip chain 4x4 → [64, 16, 4].
- V20 mip chain 256x256 sums to 349,524 bytes.
- V21 mip chain 1x1 → [4].
- V22 mip chain 3x5 (non-square) → [60, 8, 4].
- V23 `gpuBytes` of the 256 chain == 349,524.
- V24 cache admit evicts oldest: budget 1000; admit 400
  (frame 1), 400 (frame 2); frame 3 admit 400 → evicts the
  frame-1 texture.
- V25 count after V24 is 2; V26 bytes after V24 are 800.
- V27 pressure spares used-this-frame: A/B/C admitted
  frames 1/2/3 (C's admit evicted A); frame 4, B noted used
  → pressure purge evicts [C] only.
- V28 the purge is counted (`pressureEvictionsTotal` 1).
- V29 B survives the purge.
- V30 oversize admitted into an empty cache (2000 bytes
  into budget 1000) — held, nothing to evict.
- V31 oversize bytes held: 2000.
- V32 diagnostics summary line:
  "GPU textures: 12 · 48.2 MiB of 256 MiB (19%) · 3 evicted".

## Verification (this cycle)

- All 20 Swift files brace/paren/bracket-balanced by a
  proper scanner (strings with `\(...)` interpolation
  scanned as code, `"""` multiline strings, `//` + nested
  `/* */` comments, `#if` lines skipped — the first scanner
  pass misfired on interpolation closings before the mode-
  stack rewrite; the two V27–V29 failures were a test-
  scenario error, fixed by rebuilding the pressure scenario
  from a fresh cache, not a code change).
- pbxproj referentially validated: 60 ids, 0 missing
  fileRefs; 20 sources in the Sources phase == 20 Swift
  files on disk; `TextureEviction.swift` in Sources + group.
- Vectors V1–V32 all pass by Python transliteration of the
  exact Swift functions; the Swift was reviewed line by
  line against the Android pins.
- Local OpenSim answering on http://127.0.0.1:9000/ (HTTP
  404 = grid listening). No live leg claimed — no live
  `ViewerSession` and no Filament scene exist in the macOS
  shell yet, and every cache call in this chunk is
  session-local until the world view wires uploads through
  `admit` / `onEvict`. No live-socket MockGrid tests.
- Disk 54 GB free (below the 55 GB floor; source-only, no
  downloads).

## Pending — Apple proof (first Xcode build)

FIRST XCODE BUILD items in the file banner (correct in
`TextureEviction.swift` only): the
`NSApplication.didReceiveMemoryWarningNotification` symbol
name; `@MainActor` on `GpuTextureCache` vs the world view's
frame callback (a main-actor hop is expected; if the render
thread must stay off-main, move the cache off `@MainActor`
and protect the maps with a lock instead); `onEvict` wired
to the Filament scene's `engine.destroyTexture` once the
world view lands; the diagnostics view's `@StateObject`
surviving window close/reopen the way the voice/text-mode
models do. No Xcode compile here; no Simulator/device run.

## Follow-up (not this chunk)

- The Filament world view: upload path through
  `admit(id:bytes:)` + `onEvict` destroy, the 2-uploads-per-
  frame cap, and `beginFrame` / `noteUsed` driven from the
  real frame callback.
- The lazy-flush 30 s unreferenced-eviction trigger (§6
  follow-up).
- LOD policy (`selectMeshLod` + `MeshFetcher` wiring) —
  the next Android chunk; mirror it when it lands.
- `Prefs` budget key + VRAM detection so the viewer
  budget formula replaces the 256 MiB trunk default.
- Fetch priority by virtual size (U-69's landing shape).
