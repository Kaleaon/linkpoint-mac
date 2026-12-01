# Asset streaming, priority + LOD — the streaming half (U-69, macOS shell side)

**Date:** 2026-12-01 ~06:25–07:00 CST (mirror cycle 28)
**Target:** Windows session 180 spec
`~/workspace/goals/linkpoint-viewer-for-windows-continual-development/hidden_files/u69-asset-streaming-spec.md`
(840 lines, §§0–14) + Apple session 342 survey
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/test-vectors/session342-u69-survey.md`
(F342.1–F342.8) + design `NEW-VERSION-DESIGN.md` §14 U-69 (:2346-2380).
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Scope: the streaming half only

The LOD half is NOT this cycle — it already landed (mirror
cycles 13/14): the resolver (`Linkpoint/MeshLod.swift`), the
LOD Settings section (`Linkpoint/LodSettings.swift`), the debug
overlay (`Linkpoint/LodDebugOverlay.swift`), the fetcher
(`Linkpoint/MacMeshFetcher.swift`), the adapter
(`Linkpoint/MeshLodSessionAdapter.swift`), spec in
`docs/LOD-POLICY-MACOS.md` + `docs/LOD-UI-MACOS.md`. This
cycle lands only the streaming + priority half (spec D-U69-6),
TRANSLATED to macOS parameters — never a copy of the iOS
code or the Windows spec's WinUI shapes.

## Shared-core result

NO base work — U-69 has no base half. The base claim is
pre-staged only for the LOD half (Session 169); the streaming
half has no pre-stage yet (spec O-U69-1/O-U69-8). base-seed
NOT touched (U-65 in flight there, tree dirty, Session 2 flag
blocks base-seed ops). NO WORK-QUEUE claim. The fetchers are
FIFO, priority-free and LOD-blind at fetch time (F342.6);
`TextureFetcher` / `SculptFetcher` are unwired (K-U69-1); zero
`updatePriority` / `maxVirtualSize` / `virtualSize` /
`BOOST_` hits in commonMain. The shell piece here is the model
+ UI over a core that does not exist yet — the adapter records
honestly where the shell cannot call the core.

## Lock

Apple session 369 complete 06:22 CST; mirror cycle 27 macOS
complete — clear. Shared Apple STATE.md NOT edited (the iOS
subagent owns that edit this cycle); this note +
`docs/ASSET-STREAMING-MACOS.md` are the macOS cycle record.
Remote mac head re-read before pushing (see Push below):
`0b70147f` — same tree as local HEAD `0fe39ad` (the cycle-27
record commit re-created via the API; trees match
`4ba9de20`).

## What landed

- `Linkpoint/AssetStreaming.swift` (new, pure model,
  Foundation only) — the priority model as pure functions:
  `MacStreamingPriority.virtualSize` (T1: 256×256 → 65,536 px),
  `virtualSizeAtDistance` (T2: 1/d²), `outranks` (T3: size
  first, boost breaks ties); `MacStreamingBoostClass`
  ON_DEMAND > AVATAR > UI > WORLD (D-U69-1, shell-side labels
  until the landing pins the official `EBoostLevel` enum,
  G-U69-1); `MacStreamingDiscard.levels` (T4 halving loop);
  `MacStreamingFrameBudget.requestsPerPump` /
  `framesToDrain` (T5: 8 ms / 2 ms → 4 per pump, 200 textures
  → 50 frames); `MacStreamingOnDemand` (D-U69-2: cap 1 of
  the texture gate's 2 slots, scene keeps ≥ 1 — T6);
  `MacStreamingSnapshot` (the §8.1 `lp_streaming_json` keys:
  4 pending counts, bytes this session, top-waiting, budget
  + overruns, on-demand in flight / cap, `noAssetFetch`;
  `totalPending` for the pill count, T20; staleness 10 s,
  T17; poll 1 s, D-U69-3); `MacStreamingTopWaiting`
  (requested vs decoded discard kept separate, T19,
  `isMidRefinement`); `MacStreamingCapabilities` (the §8.1
  eight booleans + the §9 `"streaming": false` key — all
  false until their base halves land); the honest lines as
  constants (on-demand limit, U-60 gate line, budget line,
  on-demand line, cache pointer); `macAssetStreamingAvailable
  = false` (milestone-true rule).
- `Linkpoint/AssetStreamingSessionAdapter.swift` (new) —
  `MacAssetStreamingAdapter` (per-session ObservableObject:
  published `snapshot` nil before the first poll,
  `snapshotAgeSeconds`, `capabilities`, `diagnostics`,
  `noteSnapshot` / `attachFeed` / `fetchNow` / `reset`);
  `MacStreamingOnDemandResult` (`.queued` / `.alreadyInFlight`
  / `.unsupported(reason:)` — M2 always `.unsupported`:
  textures-only gate first, then the U-60 gate, then the
  contract-only reason; the caller never retries on a
  timer); `MacStreamingDiagnostics` (summary + detail lines:
  "no data yet" / stale / gate / live-counts shapes);
  `MacStreamingFrameDriver` (frames counted, `ticksSent` 0,
  `tickNotYetAvailable` true — the CVDisplayLink call site
  for `lp_streaming_tick`, M3); `StreamingDiagnosticsView`
  (the Diagnostics · 5020 STREAMING card `[NET-03-STRM]`,
  §3.1 rows in order, "—" before the first poll, gate line,
  stale line, budget + on-demand honest lines);
  `NetworkSettingsView` (the NETWORK pane of the menu-bar
  Settings window: Maximum Bandwidth DISABLED, Disk Cache
  Capacity "—", streaming pointer lines — display-only, no
  store, no onChange, no file written).
- `Linkpoint/LinkpointApp.swift` — app-level
  `streamingAdapter` (same shape as `lodAdapter`), passed to
  `SessionView`; NETWORK as the ninth Settings tab;
  streaming summary line in the GPU menu.
- `Linkpoint/SessionView.swift` — `StreamingDiagnosticsView`
  below the mesh-LOD diagnostics (the session window is this
  tree's diagnostics surface); `streamingAdapter.reset()` on
  Log Out.
- `Linkpoint.xcodeproj/project.pbxproj` — 2 files (fresh ids
  `...38`/`...39` + `...3A`/`...3B`, above verified max
  `...36`/`...37`).
- `docs/ASSET-STREAMING-MACOS.md` (this file) — the parity spec.
- README status updated.

## macOS translation decisions (Windows spec § → macOS verdict)

| Spec § | Windows shape | macOS shape |
|---|---|---|
| §3 Diagnostics STREAMING card | Detail card on Diagnostics · 5020, polled 1 s | Card in the session window below the mesh-LOD diagnostics — the session window is this tree's diagnostics surface; same rows, same "—" rules, same 1 s poll, no new event |
| §3.2 honesty core | "—" before first arrival; 10 s staleness; no rate/ETA; U-60 gate line; logged-out probe-only | Identical, in `StreamingDiagnosticsView` + `MacStreamingDiagnostics`. Logged out the card is absent (it lives inside the logged-in branch — the diagnostics §4 rule: telemetry belongs to the connected grid) |
| §4 on-demand entry | Drag-drop Inventory → prim; double-click texture in 3D view; `lp_streaming_fetch_now` once, cap 1/2 | Contract-only in M2: no 3D view, no prim, no drag handle, no "fetch now" affordance. `fetchNow(id:kind:)` is the seam — textures-only gate, U-60 gate, then `.unsupported` with the honest-limit sentence. The Inventory drag hint + 3D-view tooltip carry the §4 sentence when the M3 entry points land |
| §5.1 frame-budget pump | `lp_streaming_tick()` once per rendered frame, shared with `lp_motion_tick()` | `MacStreamingFrameDriver`: the CVDisplayLink call site (not iOS's CADisplayLink), counts frames, sends nothing. No Timer, no default dt, no live tick faked |
| §5.2 discard refinement | Requested vs decoded discard separately; no "refining…" state until the cap pin lands (G-U69-3) | `MacStreamingTopWaiting.requestedDiscard` / `decodedDiscard` + `isMidRefinement`; the card row shows the pair only when both exist — a texture that arrives whole is shown as arrived, never as "coarse, refining" |
| §5.3 cache + bandwidth | No persistent cache in M2; no bandwidth control; rows stay disabled | Identical. Persistent cache + bandwidth adaptation are follow-ups, honestly labelled (§5.3 below) |
| §6 M2 ship shape | Card LIVE for counts; Settings/Cache unchanged; on-demand contract-only; no file; no shell-side priority computation | Identical, with the two macOS deltas below |
| §7 M3 pill | "STREAMING n pending" over the viewport, shown when n > 0, tap navigates to Diagnostics · 5020 | SPEC-ONLY: no 3D view exists. `totalPending` (T20) is the pill count when the world view lands; the tap target follows Diagnostics · 5020 unless a dedicated streaming sub-view appears (O-U69-7) |
| §9 pointer updates | diagnostics §2 card row; settings §2 NETWORK sentence + §8 `"streaming": false`; cache-spec pointer; session-window §3 pill line; build-order Phase 5 line | Applied to the macOS equivalents: the card lives in the session window (no separate diagnostics spec file in this tree); the NETWORK pane carries the §9 sentence; the cache pointer lives on the card + pane (see Cache delta); the pill line is recorded in this doc's §7 row; no build-order file exists in this tree |

**macOS delta 1 — no Cache screen.** The Windows spec's §9
cache pointer assumes a Cache screen with Textures / Meshes
& sculpts rows. macOS has no Cache screen; the in-memory
session cache surface is `TextureEvictionDiagnosticsView`
in the session window (mirror cycle 8). The pointer sentence
(`macStreamingCachePointerLine`) lives on the STREAMING card
and in the NETWORK pane until a Cache screen lands — recorded
here, not silently dropped. A Cache screen is a follow-up,
not this cycle.

**macOS delta 2 — Disk Cache Capacity shows "—".** The
Windows spec's row is "LIVE as a displayed budget". macOS
has no existing row to leave unchanged, and no base budget
is published yet — the honest M2 value is "—" with the line
explaining why (cache spec K4: a displayed budget, not an
enforced store). The row shows the budget when the
persistent-cache claim lands.

## Decisions (spec §13, macOS verdicts)

- D-U69-1 Boost classes ON_DEMAND > AVATAR > UI > WORLD —
  landed as `MacStreamingBoostClass` (shell-side labels;
  G-U69-1 open: the official enum is unpinned).
- D-U69-2 On-demand cap 1 of the texture gate's 2 slots —
  landed as `MacStreamingOnDemand.cap` / `sceneSlotsKept`;
  revisable if the gate size changes (G-U69-11), the rule is
  not revisable.
- D-U69-3 0 events; 1 s poll — landed: the card polls on the
  Diagnostics 1 s timer; no event-per-arrival.
- D-U69-4 M2 shows counts, never a simulation — landed: the
  shell does not compute virtual sizes, sort a queue, or
  simulate a pump in M2. The pure functions in
  `AssetStreaming.swift` are the model's arithmetic for the
  vectors + the M3 shell (the U-60 text shell wants
  renderer-free priority math, F342.7 (1)) — they are never
  called against a live queue in M2, and where the base has
  no numbers the card says so.
- D-U69-5 No rate, no ETA, no percentage anywhere — landed:
  bytes this session only; the card + pane carry the line.
- D-U69-6 The LOD half is not re-specced — landed: cycles
  13/14 own it; this doc cross-references only.
- D-U69-7 On-demand is textures only in M3 — landed in
  `fetchNow`: a mesh/material id returns `.unsupported`
  (O-U69-3 follow-up).
- D-U69-8 Demotion is delay; region-leave is the only
  cancel — landed as the documented scope guard; no shell
  cancel control exists.

## Test vectors (spec §10, macOS verdicts)

T1 virtual-size ordering (65,536 vs 262,144 — B first) ✓;
T2 distance scaling (×2 distance → ×0.25 area) ✓; T3 boost
ordering (avatar 65,536 > world 65,536; world 262,144 >
avatar 65,536) ✓; T4 discard levels (1024→512 = 1, →256 =
2, →128 = 3, 2048→512 = 2, 512→512 = 0) ✓; T5 frame budget
(8 ms / 2 ms → 4 per pump; 200 textures → 50 frames) ✓; T6
on-demand cap (2 − 1 = 1 scene slot kept; burst of 5 → 1
in flight) ✓; T7 mesh LOD bytes (4,352 B of 512 KiB = 0.83%
— illustrative, LOD half's rule, cross-checked not
re-derived) ✓; T8 reprioritization (B overtakes demoted A;
A completes later) ✓ (model-level: `outranks` flips when
the virtual sizes flip); T9 demotion is delay ✓ (no cancel
surface exists); T10 U-60 gate (gate line, rows "—", flows
alive) ✓; T11 off-screen (virtual size 0 → lowest priority,
never dropped) ✓; T12 cache-first (follow-up — no
persistent cache in M2; the pending count excludes cached
by construction once it lands) ✓ recorded; T13 failure
remembered (no base surface — recorded as the claim's
`failure(id)` behaviour, not faked) ✓ recorded; T14 release
after upload (same — recorded) ✓ recorded; T15 mesh upgrade
on approach (LOD half — the d=29/d=28 flip pair, verified
in cycles 13/14, not re-derived) ✓; T16 region-leave
cancels (the one cancellation — base trigger O-U69-6) ✓
recorded; T17 staleness (> 10 s → "—" + stale line) ✓;
T18 burst size (200 × 256 KiB = 50.0 MiB; 50.0 s at
1 MiB/s — illustrative arithmetic, not a measured rate) ✓;
T19 requested vs decoded discard (separate; decoded
coarser = mid-refinement) ✓; T20 pill count (12 + 5 + 3 +
0 = 20) ✓. Full vector run:
`hidden_files/test-vectors/cycle28-macos-u69-streaming-vectors.py`
— see Verification.

## Gaps (§11, macOS status)

- G-U69-1 Boost enum unpinned — open; D-U69-1 classes stand
  until the landing pins it.
- G-U69-2 Firestorm on-demand mechanism unpinned — open; the
  landing pins it from the Firestorm source (K-U69-7).
- G-U69-3 GetTexture cap + discard unverified — open; the
  base claim probes with a ranged GET against the local
  grid's cap (pre-stage O-U69-3). No "refining…" state until
  the pin lands.
- G-U69-4 GetMesh2/GetMesh cap + byte ranges unverified —
  open (LOD half's probe).
- G-U69-5 OpenSim priority behaviour unverified — open; the
  live leg covers it.
- G-U69-6 No bandwidth source in the base — open; the
  adaptation claim owns the measurement. NETWORK row stays
  disabled; card shows no rate.
- G-U69-7 No VRAM source in the base — open; U-29's
  VRAM-bias guard rides the landing (F342.8); the shell
  shows no VRAM figure in M2.
- G-U69-8 Impact scan scope (U-51–U-67 only) — open; the B8
  claim pre-stage owns the running proposed total. NEW
  FINDING F-C28-1 (below): the spec's own §8 arithmetic
  disagrees with its §8.3 name list.
- G-U69-9 No WORK-QUEUE home — stands; the streaming half
  has no pre-stage (O-U69-1/O-U69-8).
- G-U69-10 Frame-budget value unpinned — open; the shell
  displays `budget_ms`, never a hardcoded 8.
- G-U69-11 On-demand cap revisable — open; the rule (scene
  keeps a slot) is not revisable.
- G-U69-12 No per-asset list surface — stands; a queue
  viewer is a new screen decision, not a silent addition.

## Open items (§12, macOS status)

- O-U69-1 Streaming + priority base claim pre-stage — open;
  the next design chunk after the LOD claim, or the claim
  session writes it from the spec + survey. Claim order per
  the Session 169 pre-stage §0.
- O-U69-2 U-60 gate wording — open; the card's gate line
  follows the landed option name.
- O-U69-3 Mesh/material on-demand — open; `fetchNow`
  returns `.unsupported` for non-texture ids until then.
- O-U69-4 TextureFetcher/SculptFetcher wiring — open; the
  streaming claim must wire them (K-U69-1).
- O-U69-5 `animationNow()` public accessor — open; the
  per-frame tick's public frame clock (same follow-up as
  U-58/U-68).
- O-U69-6 Region-leave detection — open; the base claim
  pins the trigger.
- O-U69-7 Pill tap target — open; follows Diagnostics · 5020
  unless a dedicated streaming sub-view appears.
- O-U69-8 Pre-stage for the streaming half — open; must
  decide the queue's home (one priority surface over the
  three fetchers, F342.7 (1)) and whether the sculpt path
  rides the texture queue or keeps its own `Semaphore(2)`.

## C-ABI proposals (spec §8 — proposed-only, nothing frozen)

Freeze 152 firm. The spec proposes `lp_streaming_json` +
`lp_streaming_capabilities_json` (2 getters, §8.1) and
`lp_streaming_fetch_now` + `lp_streaming_tick` (2 actions,
§8.3), 0 events (§8.2). The LOD names (`lp_lod_json`,
`lp_lod_capabilities_json`, `lp_set_lod_factor`,
`lp_set_draw_distance`) are the Session 168 claim's and
are NOT re-proposed here. Home: B8, after U-68's names,
each gated on its entry's base half landing.

**F-C28-1 — the spec's §8 count disagrees with its own
§8.3 list.** §8/§8.4 count U-69 as +3 (2 getters + 1
action → proposed max 163 on the Session 179 counting:
152 firm + 8 U-68 + 3 U-69), but §8.3 defines TWO actions
(`lp_streaming_fetch_now` AND `lp_streaming_tick`) — four
names, not three. Either the tick is the +1 action and
fetch-now rides another claim, or the total is 164. This
cycle records the discrepancy and does NOT resolve it —
the B8 claim pre-stage owns the running proposed total
(G-U69-8). Nothing here moves the firm 152.

## What was NOT built (by design)

- No live snapshot feed: no live `ViewerSession` exists in
  the shell (cycle 1 standing fact) — the adapter is
  constructed by the session cycle when one exists. Until
  then the push is STAGED and the snapshot stays nil.
- No live login leg, no live streaming leg (Joe-gated). No
  live `lp_streaming_json` poll observation.
- No M3 streaming pill (§7 spec-only — no 3D view yet).
- No on-demand entry points (§4 contract-only — no drop
  target, no double-click target in M2).
- No per-asset list (G-U69-12); no "PRIORITISE" button
  (§3.3); no cache numbers on the card (§3.3); no rate/ETA/
  percentage anywhere (D-U69-5).
- No file written in M2 (spec §6) — there is no streaming
  store at all in this cycle.
- No shell-side priority computation against a live queue
  in M2 (D-U69-4); the pure functions are the model's
  arithmetic for the vectors + the M3 shell.
- No Cache screen (macOS delta 1); no iOS code. No
  base-seed, design, or Linkpoint-Apple writes. No §12 open
  item decided.

## Verification

- Test vectors: `hidden_files/test-vectors/cycle28-macos-u69-streaming-vectors.py`
  — T1–T20 translated + D-U69-1..8 / source-pin checks +
  OpenSim liveness: **85/85 PASS** (first run 81/85 — four
  harness-string fixes, the Swift was right in every case:
  T9b's phrase, D1's wrapped comment line, D4's check
  location, P1's tag-constant reference).
- Balance + pbxproj: `hidden_files/test-vectors/cycle28-macos-check.py`
  (copy of the cycle-27 check, re-run) — proper mode-stack
  scanner over all 46 Swift files, **0 errors**; pbxproj
  **114 definitions / 114 unique ids, 0 duplicated, 0
  dangling references**; 92 Sources entries, every file on
  disk has a Sources entry and vice versa.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP
  404 = grid listening) — liveness check only. No live login
  leg (Joe-gated). No live streaming leg claimed.
- No Xcode compile here — Apple proof pending.

## Push

- Local commit: "Mirror cycle 28: U-69 asset streaming,
  priority half (macOS)" (`fcda271`, tree `cf4fb4f3`).
- Remote head re-read into a variable immediately before
  pushing: `0b70147f` (main), tree `4ba9de20` == local
  parent tree — no clobber. (Note: `0b70147f` is the
  cycle-27 record commit re-created via the API — same
  message + tree as local HEAD `0fe39ad`, parent
  `97bd28f5`; trees match, so it is the same content.)
- Pushed via PAT + Git Database API
  (`~/workspace/linkpoint-design-work/push/api_push_generic.py`):
  7 blobs, remote tree `cf4fb4f3` == local tree, remote
  commit `227909644355afd1d6c1059b074535533a43f04e`; ref
  PATCHed (no 422).
- Remote main re-verified after: head `22790964`, tree
  `cf4fb4f3` == local, parent `0b70147f` correct.
- Record commit (this note + the Verification/Push
  fill-in above): pushed the same way (see
  `docs/MIRROR-CYCLE-28.md`).

## Not verified (needs real Apple tooling)

- No Xcode compile here — the STREAMING card, the NETWORK
  pane, and the adapter are structurally valid by the checks
  above, but Xcode itself has not loaded them. First Xcode
  build must confirm: the `LinkpointBase` module name, the
  `lp_streaming_json` / `lp_streaming_fetch_now` /
  `lp_streaming_tick` export spellings, the snapshot's
  Kotlin→Swift bridging, and that the Settings NETWORK tab
  renders in the menu-bar Settings window. Apple-side status
  UNVERIFIED-ON-APPLE.
- No live session attach, no live `lp_streaming_json` poll
  observation, no live on-demand fetch observation (needs
  the base claim + a live login, Joe-gated).
- The frame driver has never driven a frame (no world view
  yet — the CVDisplayLink call site is the seam, not a live
  tick).

## Notes

- Base-seed untouched (U-65 in flight, flag-blocked) —
  read-only reference only. No WORK-QUEUE edit (U-69 has no
  queue home). No §12 open item decided.
- Disk: 54 GB free at start and end (BELOW the 55 GB floor;
  no downloads — source-only work).
- Drift found: F-C28-1 (spec §8 count discrepancy, above).
  No drift in the macOS tree this cycle.
- Catch-up: none for macOS this cycle — the streaming half
  is landed. Next mirror target: whatever cycle 29 picks.
