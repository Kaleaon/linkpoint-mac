# Mirror cycle 13 — macOS LOD policy (Nov 30, 2026)

Mirror target: **MESH LOD POLICY (design §6)** — the shell-side
piece on macOS, translated from the Android trunk landing in
Linkpoint-Android remote main `122e8a05` (local `040245d`, tree
`aa2d4d28`; Android sessions 234/235, COMPLETE ~22:50 CST).

## Result: LANDED — pure-Swift resolver + fetcher shape + session adapter

- Code pushed to remote main `ad8a87ec3204e1466acd465afd8a3051a7b1926c`
  (local `8619d16`, tree `4438891e1855264c7bdb8ab0e4d3b4b50bf91acc`,
  parent remote head `f6f7923526b4e843def93709470549c8a9a2a013`
  read into a variable immediately before pushing — remote tree
  `ad99e67a98b921795b3271fd47258a425121867f` == local parent tree,
  no clobber; ref updated by the pusher, no 422; remote head
  re-verified after the push: head `ad8a87ec`, tree `4438891e`
  == local, parent `f6f79235` correct).
- Docs pushed to remote main `749a2d5daefa32dce05d661af7e2be430d0a5245`
  (local `2b4f0fb`, tree `d0328bf400f632b471c73bf74d135ab46f96188c`;
  parent remote head `ad8a87ec` re-read into a variable
  immediately before pushing, remote tree verified == local
  parent tree before pushing; ref updated by the pusher, no
  422; remote head re-verified after).

## What landed

- `Linkpoint/MeshLod.swift` (new) — `MacMeshLod`, the pure
  resolver: `selectDetail` (tan formula + 0.01 rounding +
  thresholds {0.03, 0.06, 0.24, 3.0}, `RenderVolumeLODFactor`
  1.0 clamped ≥ 0.01, no upper clamp), `lodName` (detail 0..3 →
  lowest/low/medium/high_lod), `selectLodName` (one-call form);
  degenerate inputs safe (distance ≤ 0 / NaN → 3, radius ≤ 0 →
  0). macOS addition over the trunk: the rounding rule pinned —
  Kotlin's `round()` is `rint` (half-to-even), Swift uses
  `.rounded(.toNearestOrEven)`; the default `.rounded()` (half
  away from zero) disagrees on exact .5 ties and must not be
  substituted.
- `Linkpoint/MacMeshFetcher.swift` (new) — `MacMeshFetcher`,
  the download-once / decode-per-LOD shape: raw asset downloads
  once per id; `peek(id, preferredLod:)` decodes the requested
  LOD on first use into a per-(id, LOD) cache; a missing LOD
  falls back via the decode's preferred-first order;
  `request(id:)` eagerly decodes the default (highest-first)
  LOD on completion; `failure(id:)` also reports per-LOD decode
  failures. Download starter + decode are injected closures —
  the session cycle plugs the GetMesh2/GetMesh call and the
  base `LlMesh` decode in once they land. One `NSLock`, not
  `@MainActor` (download completion arrives off-main). Deliberate
  deviation: `MacDecodedMesh` (`lod` actually decoded +
  `faceCount`) is the shell-side placeholder for the base
  `LlMesh.Decoded` export.
- `Linkpoint/MeshLodSessionAdapter.swift` (new) —
  `MacMeshLodAdapter`, the per-session wiring: `lodFactor`
  (default 1.0, Prefs wiring follow-up), `meshRadius(scale:)` =
  0.5·|scale| (trunk choice — viewer's `mLODScaleBias`
  unmodelled), `lodName(for:cameraPosition:)` (nil for non-mesh /
  avatar / no-asset), `drawSignature` + `selectionChanged`
  (approach rebuilds, retreat drops, no hysteresis),
  `decodedMesh(for:lodName:)` (nil while the fetcher is
  unwired — never a faked decode), `forgetObject` / `reset`,
  and `MeshLodDiagnosticsView` for the session window / GPU
  menu. Deliberate deviation: the draw signature is a
  structured triple `(localId, assetId, lodName)` compared with
  `==`, not a folded `Int` — Swift's `Hasher` is randomised
  per process, so a folded hash is not stable or vector-
  comparable. Per-SESSION, not per-window (the viewer's
  `RenderVolumeLODFactor` is a global setting).
- `Linkpoint.xcodeproj/project.pbxproj` — 3 new sources
  (`...0000001C/1D/1E`), 28 Swift files total.
- `docs/LOD-POLICY-MACOS.md` — parity doc (source pins, trunk
  behaviour, macOS translation, deliberate deviations, vectors,
  honest gaps, pending).

## Evidence checked

- **Lock:** Apple loop session 349 COMPLETE 23:01 CST (U-75
  survey, read-only, iOS tree) — clear; it does not touch
  mac-seed. This cycle writes nothing to the Apple tree or
  the shared Apple STATE.md (the iOS subagent owns that edit).
  STATE.md NOT edited this cycle. mac-seed tree clean at start
  (HEAD `d9b3718`, main).
- **Base surface re-pinned against design §6 lines 505/508**
  (the LOD treatment verbatim: tan formula, thresholds,
  `RenderVolumeLODFactor` 1.0, no hysteresis, trunk choices)
  and the Android `MeshLod.kt` + `AssetFetcher.kt`
  (`MeshFetcher`) + `WorldRenderer.kt` LOD half +
  `LlMesh.decode` read in full (preferred-first order,
  `LODS = [high, medium, low, lowest]`). The local base-seed
  clone is STALE and was NOT used for pinning; base-seed
  untouched, no WORK-QUEUE claim. U-62 is in flight in base;
  the Windows-loop Session 2 flag blocks base-seed ops.
- **Balance + pbxproj:** all 28 Swift files
  brace/paren/bracket-balanced by the proper mode-stack scanner
  (strings with `\(...)` interpolation + comments handled);
  pbxproj 75 ids defined, 0 dangling; all 28 Swift files on disk
  have Sources entries, none orphaned
  (`hidden_files/test-vectors/cycle13-macos-check.py`, the
  cycle-12 scanner reused).
- **Test vectors R1–R9 / S1–S6 / F1–F6:** 90/90 pass by Python
  transliteration of the exact Swift logic with F32 arithmetic
  emulated after every operation
  (`hidden_files/test-vectors/cycle13-macos-lod-vectors.py`) —
  R1–R8 mirror Android `MeshLodTest`'s 8 tests case-for-case,
  R9 pins the half-to-even rounding rule, S1–S6 the adapter
  selection (radius, distance LODs, nil cases, no-hysteresis
  approach/retreat 0→2→3→2→0, signature change + forget,
  diagnostics), F1–F6 the fetcher state machine
  (download-once, decode-per-LOD, missing-LOD fallback,
  peek-before-request nil, download-failure reporting,
  corrupt-preferred-block skip vs all-LOD failure, clear +
  re-download). One vector bug found in-session: F5 first
  expected a corrupt preferred LOD to fail the peek — the
  trunk's `LlMesh.decode` SKIPS a corrupt block in favour of
  the next LOD, so the peek falls back (low → high) and only
  an all-LOD failure reports; the vector was corrected to pin
  the real rule, then 90/90.
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP 404
  = grid listening). No live leg — no live `ViewerSession` and
  no mesh traffic on the grid; the fetcher is unwired until
  the base `LlMesh` export lands. No live-socket MockGrid tests.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB floor;
  source-only, no downloads).

## NOT verified (needs real Apple tooling)

No Xcode compile here — the framework module name, the base
`LlMesh.Decoded` export spelling, the `ViewerSession`
object-feed spelling, and the GetMesh2 capability call shape
are TODO(first-Xcode-build) pins in `MacMeshFetcher.swift` /
`MeshLodSessionAdapter.swift`. XCFramework not built; no
Simulator/device login run or live LOD observation. The F32-vs-
F64 vector arithmetic agrees exactly on all 90 vectors (the
Python emulation rounds after every op, like Swift Float).

## Honest gaps (recorded, not hidden)

- No Filament mesh entities or LOD switching on screen (the
  renderer remainder, next chunk). The world view reads
  `drawSignature` + `decodedMesh` from the adapter; until the
  world view lands, selection is idle.
- No live LOD leg — the base `LlMesh` export is still the open
  base item; until it lands, `meshFetcher` stays nil and
  `decodedMesh` is nil on every grid.
- No live device run shows a mesh actually switching LOD on
  approach (the signature-rebuild path is vector-verified
  only; the resolver + fetcher halves are transliteration-
  tested).
- Multi-window multi-camera selection is a follow-up: the
  adapter assumes one driving camera per frame (the
  active/focused world view), the same single-set shape as the
  punctual-light adapter.
- No avatar/attachment/HUD/rigged exclusions beyond the
  avatar-nil rule (no such data reaches the adapter yet).
- First Xcode build (framework name + interop pins + XCFramework
  link), Simulator/device login + live LOD leg, Filament world
  view replacing the connected view — all still pending.

## Gate note for the 20-min loop

Remote head is now `ad8a87ec` (re-created commit; local HEAD
`8619d16` has the same tree) — next session must re-read remote
head before any push, per the push-race rule. U-62 is IN PROGRESS
in base (main session) — this loop stays read-only on base-seed.
