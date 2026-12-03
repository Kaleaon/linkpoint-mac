# Mirror cycle 109 — macOS — Killer Frost water prims (C caustics shimmer on the refracted colour)

Cycle 109, 2026-12-03 ~12:30 CST. Target: Android `73c9bdb6`
— "feat(app): Killer Frost water prims — C caustics
shimmer on the refracted colour" (parent `41e8d244`,
tree `1771fe17`, committed 2026-12-03T18:12:01Z =
12:12:01 CST; 5 files +142/−3), read in full from the
GitHub API by the macOS leg itself — never briefed from
a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c109-ref-android/`
(commit JSON, `water.mat` blob `d7b21dda` (22,874 B),
`WaterPrimRender.kt` blob `af308e54` (25,900 B),
`WaterPrimRenderer.kt` blob `0facc9bd` (27,970 B),
`WaterCausticsMaterialTest.kt` blob `351a11e0`
(5,307 B) — all four blob SHAs recomputed and matching
the API-reported file list; the binary `water.filamat`
blob `1583d8d8` was NOT fetched — disk sits below the
55 GB floor, and macOS holds no `.filamat` anyway; the
parent `water.mat` blob `781e1434` (21,397 B, the
cycle-105 blob, already in `c105-ref-android/`) proves
the old lines — it carries no `uCaustics`).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the C CAUSTICS
PORT: the description's C key brightens the refracted
colour where the wave field tilts the surface normal.
It does NOT fold in the TPV fix (`41e8d244`, the parent
of `73c9bdb6`) — that is cycle 110's target. It does
NOT touch base-seed (U-67 in flight there; Session 2
flag stands) and makes NO WORK-QUEUE claim.

## Lock

Shared Apple STATE.md last marker session 529 (gate
re-verification, verify-only, complete ~12:14 CST) —
the lock does not apply; this cycle proceeds and does
NOT edit the shared Apple STATE.md (the iOS leg owns
it this cycle, per precedent — avoids an append race).
Remote mac head re-read fresh at cycle start via the
GitHub API (`/repos/Kaleaon/linkpoint-mac/git/refs/heads/main`):
`9681fa38`, tree `3899adb5` (the cycle-105 follow-up).

## Sync (verified before writing anything)

Local mac-seed HEAD is `66a46a8` ("Mirror cycle 105:
fill record commit sha"), whose tree is `3899adb5` —
identical to the remote head tree, verified by local
`git rev-parse` against the fresh API readback.
Working tree was clean except the known untracked
`docs/MIRROR-CYCLE-*.md` files (cycle 38/40/41/49/65/68/79
— pre-existing, untouched).

## Stranded record (NOT touched this cycle)

The cycle-88 record commit `c40ef47` (parent `8927ad6`, tree
`142c8661`) is local only, preserved on branch
`stranded-c88-record`; its push was BLOCKED by a security
check (exact wording unrecovered), recovery conditional on
Joe's go-ahead (still pending). This cycle does NOT push
`c40ef47`, does NOT self-approve it, and does NOT re-report
it.

## What landed

The macOS C caustics port: the Filament material-side
consumer contract for `uCaustics` in pure Swift (spec in
`docs/WATER-PRIMS-MACOS.md`, cycle-109 section). Files
(1 new Swift + 2 modified Swift + pbxproj + 2 docs +
README, all in Kaleaon/linkpoint-mac only):

- `Linkpoint/MacWaterCausticsContract.swift` (new) —
  the consumer contract: the uniform declaration
  (`{ type : float, name : uCaustics, default : 0.0 }`,
  declared after `uDynamicWaves`, last in the block),
  the caustic term (`pow(clamp((1 - normal.z) * 4, 0,
  1), 2)` — the clamp saturates at 1 past normal.z =
  0.75), the refracted-only modulation (`refracted *=
  1.0 + uCaustics * 0.1 * caustic`), the one
  application site after both wave paths from the
  final post-wake normal, the region-water non-pin
  (never sets it — unlike Y), the underwater/walls
  exclusions, the C = 0 identity, and the pure helpers
  (`causticTerm`, `refractedScale`,
  `modulatedRefracted`, `feedValue`).
- `Linkpoint/MacWaterPrimRenderer.swift` —
  `MacWaterPrimUniforms` gains `caustics: Float`, fed
  per sync in `make` as `p.caustics ?? 0` (the macOS
  shape of the trunk's `p.caustics ?: 0f`); the backend
  protocol's `applyWaterPrimUniforms` doc now says
  `uniforms.caustics` goes onto `uCaustics` every sync;
  the header records the cycle-109 landing.
- `Linkpoint/MacWaterPrimRender.swift` — the
  `ResolvedWaterParams` doc now says C is consumed as
  `uCaustics`; R/D/P/V pass through as-is (D109-3).
- `Linkpoint.xcodeproj/project.pbxproj` — the new file
  wired in (id `...111`, next after cycle 105's
  `...110`).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-109 section
  (decisions D109-1–D109-5, divergences D-109-1–D-109-4,
  findings F109-1–F109-9, base follow-up BF-109-1;
  O95-1 updated to carry the caustics line).
- `docs/MIRROR-CYCLE-109.md` (this file).
- `README.md` — cycle-109 sentence in the Status section.

## What was NOT mirrored (honest scope)

- No base work: C belongs in linkpoint-base commonMain
  with the rest of the water-prims core when it lands
  there (BF-109-1 recorded only; base-seed untouched,
  U-67 in flight, NO WORK-QUEUE claim).
- No `water.mat` / `.filamat` on macOS: the shimmer
  exists as the contract + the per-sync uniform feed,
  never faked as a live material (D-109-1, O87-1).
- No region-water rule for C: the trunk sets nothing
  at region creation, so macOS records the non-pin
  explicitly rather than inventing one (D109-2).
- No live caller drives the shimmer yet (O87-1,
  O94.4): no world view feeding supplies, no reconcile
  calling `sync` with a real C key — the contract +
  seam are the spec both must satisfy when they land.
- No live rendering leg: no Filament world view, no
  Metal texture, no water on screen (O87-1, O85-1).
  No shell has drawn a live C-caustics leg on screen
  yet.
- No TPV fix (`41e8d244`): cycle 110's target, not
  folded in here.
- No O87-1 world-view wiring: no Filament entity, no
  world view — that chunk stays separate.

## Base follow-ups recorded (not landed)

BF-109-1 (C in base commonMain with the rest of the
water-prims core when it lands there — the
material-side shimmer + the per-sync feed; the trunk's
`ResolvedWaterParams.caustics` passthrough is the shape
to port). Full text in `docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part AB (cycle 109) — no per-cycle vectors file
  created. Run standalone (the exact Part AB code, through a
  throwaway harness supplying the file's own shared helpers
  — the full file still cannot run end-to-end, F109-8):
  **58 passed, 0 failed** (Part AB adds 58 checks: trunk pins
  incl. the commit JSON + the four blob SHAs + the parent
  blob proving the old lines + the caustics lines verbatim +
  the five new test names, the Python mirror of the caustic
  term + the refracted scale + the feed value against the
  five new trunk test contracts, the Swift contract / seam
  pins, the pbxproj 111 claim, balance, and the OpenSim leg).
  Note: Part AA's AA5c ("no id ...111 claimed yet") is stale
  by design now that this cycle claims ...111 — Part AB's
  AB5c supersedes it (no ...112 yet).
- Balance: the 3 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (AB4).
- pbxproj: the new file in all four spots (id `...111`);
  Sources count == Swift files on disk (176); ids unique.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `c1a0d5e97b13fc23df2a508f7c7936c305e2b07f`, remote
  `0c3628eb692a9bde781c72f21f35c192eb765450`, tree
  `b2cc25aaf9b0c4a6a78b2dfb87281f6567c55325` (parent = local HEAD `66a46a8`, whose tree
  `3899adb5` == remote head tree; remote head `9681fa38`
  re-read fresh immediately before pushing; remote commit read
  back after the push: parent `9681fa38`, tree `b2cc25aa`,
  6 files +469/−5).
- Record: local `90f6793c5599b667c32d77e7498c40a1c88e652e`, remote
  `447784f28165fefb19e864b04dc96e42956412af`, tree
  `196542e7a4118ccd54627cbabd77876aafa709e9` (parent = code
  `0c3628eb692a9bde781c72f21f35c192eb765450`;
  remote head re-read fresh immediately before pushing; remote commit read
  back after the push: parent `0c3628eb692a9bde781c72f21f35c192eb765450`, tree
  `196542e7a4118ccd54627cbabd77876aafa709e9`,
  1 file +197/−0).
- Follow-up: local `LOCAL_FOLLOWUP_SHA`, remote
  `REMOTE_FOLLOWUP_SHA` (remote head after this cycle).

## Open items

- **O87.1 — Filament world-view wiring.** (Unchanged —
  see `docs/WATER-PRIMS-MACOS.md`.) The reconcile must now
  also drive the per-sync `caustics` feed on the
  object-sync cadence (the uniforms already carry it —
  `MacWaterPrimUniforms.make` feeds it every sync), and
  the region-water backend must NOT set `uCaustics` at
  creation (the non-pin recorded in
  `MacWaterCausticsContract.regionWaterSetsCaustics`).
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.
