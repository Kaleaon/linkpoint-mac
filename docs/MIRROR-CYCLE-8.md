# Mirror cycle 8 — macOS GPU texture memory eviction (Nov 30, 2026)

Mirror target: **GPU TEXTURE MEMORY EVICTION** (design §6),
landed in Linkpoint-Android remote main `158606e0` (local
`1186656`, tree `7ac424b7`; Android sessions 231/232/233,
COMPLETE ~20:35 CST).

## What landed

- Pushed to remote main `efdbe7488f951a7481ce703507604035e53f7b19`
  (local `78db296`, tree `0120ee32`, parent remote head
  `f0b8696a` read into a variable immediately before pushing
  — remote tree `6b852275` == local parent tree, no clobber;
  ref PATCH path via `api_push_generic.py`; remote head +
  tree re-verified after the push).
  - Note: remote head `f0b8696a` and local `bbaff19` are the
    same cycle-7 commit content (same message, same tree
    `6b852275`, parent `f4882512`) — the API push recreated
    it with a new sha. Not a race, not a divergence.
- `Linkpoint/TextureEviction.swift` — Swift mirror of the
  Android policy + cache, translated to macOS parameters:
  `TextureEviction` (`defaultBudgetBytes` 256 MiB,
  `selectVictims` oldest-first never-used-this-frame,
  `gpuBytes` exact mip-chain sum, `mipChainByteCounts`,
  `viewerBudget` formula helper), `GpuTextureCache`
  (`@MainActor`, frame counter, lastUsed/bytes accounting,
  `evictFor` on upload via `admit`, `textureCount` /
  `textureBytesUsed` diagnostics, `onEvict` seam for the
  future Filament destroy call), `TextureEvictionDiagnostics`
  + `TextureEvictionDiagnosticsView`, and the macOS
  addition: a memory-pressure purge
  (`NSApplication.didReceiveMemoryWarningNotification` →
  evict everything not used this frame, counted separately
  as `pressureEvictionsTotal`).
- `Linkpoint/LinkpointApp.swift` — cache as `@StateObject`,
  passed to `SessionView`; menu-bar GPU menu with the two
  diagnostic lines (same pattern as the Voice menu).
- `Linkpoint/SessionView.swift` — diagnostics view in the
  session window; Log Out resets the cache.
- `Linkpoint.xcodeproj/project.pbxproj` — new file in
  Sources + group.
- `docs/GPU-TEXTURE-EVICTION-MACOS.md` — parity spec: source
  pins, viewer-mechanism treatment, macOS surface table,
  traps not copied, test vectors V1–V32, pending.
- README status updated.

## Verification

- All 20 Swift files brace/paren/bracket-balanced by a
  proper scanner (strings with interpolation scanned as
  code, multiline strings, nested block comments); pbxproj
  referentially validated (60 ids, 0 missing; 20 sources ==
  20 files on disk).
- Vectors V1–V32 all pass by Python transliteration of the
  exact Swift functions — V1–V12 are Android's
  `TextureEvictionTest` 12, same numbers; V13–V32 cover the
  viewer budget formula, mip chains, cache admit/pressure
  behaviour, and the diagnostics summary line.
- Local OpenSim answering on http://127.0.0.1:9000/ (HTTP
  404 = grid listening). No live leg claimed — no live
  `ViewerSession` and no Filament scene exist in the macOS
  shell yet. No live-socket MockGrid tests.
- Disk 54 GB free (below the 55 GB floor; source-only, no
  downloads).
- Apple STATE.md lock: Session 344 COMPLETE 20:03 CST —
  clear at cycle start. Shared Apple STATE.md NOT edited
  (the iOS subagent owns that edit this cycle); this cycle
  is recorded here instead.
- No base work: eviction lives in the Android trunk, not
  base commonMain. base-seed untouched, no WORK-QUEUE claim.

## Pending — Apple proof (first Xcode build)

FIRST XCODE BUILD items in the `TextureEviction.swift`
banner (correct in that file only): the
`NSApplication.didReceiveMemoryWarningNotification` symbol
name; `@MainActor` on the cache vs the world view's frame
callback; `onEvict` wired to Filament's
`engine.destroyTexture` once the world view lands;
`@StateObject` surviving window close/reopen. No Xcode
compile here; no Simulator/device run.

## Follow-up (not this chunk)

- The Filament world view: upload path through
  `admit(id:bytes:)` + `onEvict` destroy, the 2-uploads-per-
  frame cap, `beginFrame` / `noteUsed` from the real frame
  callback.
- The lazy-flush 30 s trigger (§6 follow-up); LOD policy
  (next Android chunk — mirror when it lands); `Prefs`
  budget key + VRAM detection; fetch priority by virtual
  size (U-69's landing shape).
