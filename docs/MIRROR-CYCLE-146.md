# Mirror cycle 146 — macOS verification record (Shout range ring 96 → 100 m)

Target: the minimap Shout range ring — 96 m as-shipped on all
five shells (cycle 141) vs 100 m. Firestorm-source confirmation
owed since cycle 141 (O141-4); coordinator-owned catch-up item.
No base work — the ring value is shell-side UI (minimap draw);
no WORK-QUEUE claim. Base-seed untouched (U-67 in flight;
the Windows-loop Session 2 flag blocks base-seed ops).

## The source says 100 — verified from the Firestorm source

Fresh reads this cycle (GitHub code search API + blob fetches
by full sha, so the fetched content is exactly the indexed
content — no stale-ref risk):

- Firestorm `indra/newview/lfsimfeaturehandler.cpp` (blob
  `79c93ef5db1bd2c7a6dd9a1aec96e7b7625fea09`):
  - `:39-41` constructor defaults — `mSayRange(20),
    mShoutRange(100), mWhisperRange(10)`.
  - `:105-107` SimulatorFeatures read — `mShoutRange =
    extras.has("shout-range") ? extras["shout-range"].asInteger()
    : 100;` (the sim may override it per region; the fallback
    is 100).
  - `:263-265` no-OpenSim reset — `mShoutRange = 100;`.
  - Header `lfsimfeaturehandler.h` (blob
    `8ffd088af294a5f64ff00b7809b1ac6385e4a814`): `:96-98`
    `sayRange() / shoutRange() / whisperRange()` accessors.
- Firestorm `indra/newview/llnetmap.cpp` (blob
  `7aebc317d727bf0fc713501370d3294b2dc2063d`) — the minimap
  itself: `:880-894` draws the chat range rings, `:894`
  `drawRing((F32)LFSimFeatureHandler::getInstance()->shoutRange(),
  pos_map, map_shout_ring_color)`; the commented-out hardcoded
  predecessor was `drawRing(100.0, pos_map,
  map_shout_ring_color)` (:891). Colours `:341-343`
  (`MapShoutRingColor` etc.).
- Firestorm `indra/newview/llviewerdisplay.cpp` (blob
  `0975163e90198b7436a29c8a500d4811a03dbc14`): `:1815-1834`
  `drawChatRangeSpheres()` renders the same three ranges as
  3D spheres from the same `simfeatures` accessors.
- Official viewer `indra/newview/llregioninfomodel.cpp`
  (blob `c15a5559aa48cfe08cb41ebfb0a5088dc40b7200`, same blob
  in both repos): `:179-197` reads `ChatWhisperRange` /
  `ChatNormalRange` / `ChatShoutRange` from the simulator's
  RegionInfo5 message — server-provided per region, and the
  viewer stores no hardcoded value at all. The same three
  files the coordinator's pre-check flagged
  (`llregioninfomodel.cpp`, `llfloatergodtools.cpp`,
  `llfloaterregioninfo.cpp`) DO contain the ranges — as
  lowercase `chat_shout_range` / `ChatShoutRange`, which a
  case-sensitive grep for `SHOUT` / `CHAT_` misses. The
  search index was fine; the pre-check's grep was
  case-sensitive. Correction recorded here so the next
  reader does not re-chase a stale index.
- No viewer source anywhere says 96: code searches for
  `CHAT_SHOUT_RANGE` / `SHOUT_RANGE` / `shoutRange` /
  `chat_shout_range` across `secondlife/viewer` and
  `FirestormViewer/phoenix-firestorm` return only the files
  above, and none of them contains 96 as a chat range. The
  pc slice's 96 had no source; the SL wiki's 100 m is what
  the source backs.

Nuance (recorded, not hidden): Firestorm reads the value
live from sim features — a region may override it. This
shell has no sim-features seam yet, so the constant becomes
Firestorm's default 100. A live-value seam is a follow-up,
not this cycle's scope. O141-4 is RESOLVED (see the parity
spec `docs/MINIMAP-RANGE-RINGS-CAMERA-WEDGE-MACOS.md`).

## Remote verification (fresh reads, 2026-12-04 ~20:15–20:30 CST)

- macOS remote head at cycle start: `d0348836` (cycle-145
  fill), tree `4436103d` == local HEAD `e06a631` tree — exact
  match, no drift. Re-read fresh immediately before pushing
  (see below).
- Lock: Apple session 623 COMPLETE ~20:15 CST — clear. No
  loop session in flight in the mac-seed tree (working tree
  clean except the 8 pre-existing untracked old
  `docs/MIRROR-CYCLE-*.md` files, left exactly as they are,
  not this cycle's to push). Disk 62 GB free — above the 55 GB
  floor. OpenSim up (HTTP 404 probe).
- The stranded macOS cycle-88 record commit `c40ef47` is still
  NOT pushed and NOT re-reported as new — same standing flag,
  Joe's go-ahead owed. The O144-1 pbxproj id collision is NOT
  this cycle's work (Apple loop's); no new Swift file is added
  here, so no pbxproj change.

## What landed (macOS parameters throughout)

Code push sha: `fe2d5eea3a088fc9789594d1c82194ed5c6007ad`
Local commit: `06a576a`
Parent: `d0348836` (re-read fresh before pushing)
Tree: `6b411fa137fd5f17440ea1eb3c80b0cb457d5e07` (remote tree == local tree — verified after the PATCH)

Files (4):

- `Linkpoint/Minimap.swift` — `MAC_MINIMAP_RANGE_RINGS`
  Shout `96.0` → `100.0` (`:290`); the two `96 m` comments
  corrected to `100 m` with a cycle-146 note citing
  `lfsimfeaturehandler.cpp` (default 100) + `llnetmap.cpp`
  (rings draw `shoutRange()`).
- `docs/MINIMAP-RANGE-RINGS-CAMERA-WEDGE-MACOS.md` — the
  parity spec: sources line, F141.1, D141-1, V-RING-1 golden
  (100 m at span 64, size 300 = 468.75 pt), V-RING-2
  arithmetic (100·(300/128) = 234.375 > 150 hidden at MEDIUM;
  100·(300/256) = 117.1875 ≤ 150 shown at FAR), and O141-4
  marked RESOLVED with the full Firestorm citation. The
  visibility sets are unchanged (CLOSE/MEDIUM show Whisper +
  Chat; FAR shows all three).
- `README.md` — the cycle-141 paragraph's "Shout 96 m" →
  "Shout 100 m" + a cycle-146 status paragraph.
- `docs/MIRROR-CYCLE-146.md` (this file) — the record.

## Verification

Vectors R55 in the fixed Apple `vectors.py` (no per-cycle
script file — the fixed-name rule): **8/0/0 tree-mode**
(targeted: Shout 100.0 pin + no 96.0 in Minimap.swift +
goldens 468.75 pt + visibility sets + spec citation +
record-doc pins + README pins + balance scan + scope guard
+ meta-check). R50's tree-state pins were updated in place
to 100.0 (the 96.0 golden + ring-table pin + visibility
helper, with a cycle-146 note); R50's pc-trunk pin stays
96.0 (the pc twin `c257520` is immutable history until the
Windows leg fixes pc) and R50L is untouched (it pins the
cycle-141 remote tree, which still ships 96). Record-tree
`--landed` (R55L) run after the fill push — see below.

- OpenSim probe: HTTP 404 (grid listening).
- No Xcode compile — Apple proof pending (O141-2).
- No live session yet — no live ring observation in a
  connected session is claimed (O141-3). No live Shout-range
  leg is feasible here (two avatars at 96–100 m) — recorded
  as not run, not faked.
- No live-socket tests; no downloads; no new scripts.

## Push verification (fill after push)

- Remote head re-read immediately before pushing:
  `d034883681fc2f42ba1eabe3828f69508851971f`, tree
  `4436103de672652c023ce58ac2548b7b3088855a` == local parent tree
  — gate held, no race.
- Remote commit `fe2d5eea3a088fc9789594d1c82194ed5c6007ad` created via the Git Database API
  (4 blobs, tree `6b411fa1` == local tree, verified by the
  script before committing); ref updated to main by PATCH
  (the branch already existed — the script's ref-create
  422'd "Reference already exists" as expected).
- Remote head after PATCH re-verified: `fe2d5eea`, tree
  `6b411fa1`, parent exactly `d0348836`; compare readback
  exactly 1 ahead / 0 behind `d0348836`, 4 files.
- Record commit sha: `b228d6119506308bf3be9da9bc4d545c4a2c76c8`
  (local twin `15e8670f930c75c0f47751435a2b13d1f347aebf`,
  tree `12c82b1b4fd03b1ba5e5689a4608efe990878533`,
  parent `fe2d5eea`).
- Fill commit sha: this commit (below).
- R55L `--landed`: run after the fill commit is created on
  GitHub (before the ref PATCH); result in the coordinator's
  MIRROR-STATE.md cycle-146 entry.
