# Mirror cycle 112 — macOS — Killer Frost water prims (R/D/P refraction resolution)

Cycle 112, 2026-12-03 ~14:55 CST. Target: Android `d7fb4747`
— "feat(water): R/D/P refraction resolution — :core contract
for the screen-sample pass" (parent `09a2beda`,
tree `da2c1c12`, committed 2026-12-03T20:41:11Z =
14:41:11 CST; 3 files +210/−2), read in full from the
GitHub API by the macOS leg itself — never briefed from
a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c112-ref-android/`
(commit JSON `commit-d7fb4747.json`,
`WaterPrimRefraction.kt` blob `a255a7eb` (4,769 B),
`WaterPrimRender.kt` blob `90851560` (26,174 B),
`WaterPrimRefractionTest.kt` blob `88f27b1e` (4,056 B)
— all three blob SHAs recomputed and matching the
API-reported file list; the parent blob proving the old
KDoc lines is the cycle-111 blob already in
`c111-ref-android/` (`WaterPrimRender.kt` `1a7fa384`,
26,045 B — copied to `c112-ref-android/` as
`parent-WaterPrimRender.kt` and SHA-verified there)).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the R/D/P
REFRACTION-RESOLUTION PORT: the description's R/D/P
keys plus the refraction scales a/b are resolved into
the plan the future screen-sample pass will consume. It
does NOT touch base-seed (U-67 in flight there;
Session 2 flag stands) and makes NO WORK-QUEUE claim.

## Lock

Shared Apple STATE.md last marker session 539 (gate
re-verification, complete ~14:55 CST) — the lock does
not apply; this cycle proceeds and does NOT edit the
shared Apple STATE.md (the iOS leg owns it this cycle,
per precedent — avoids an append race).
Remote mac head re-read fresh at cycle start via the
GitHub API (`/repos/Kaleaon/linkpoint-mac/git/refs/heads/main`):
`e4681e66`, tree `19b202e4` (the cycle-111 follow-up).

## Sync (verified before writing anything)

Local mac-seed HEAD is `94ccf40` ("Mirror cycle 111:
fill record commit sha"), whose tree is `19b202e4` —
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

The macOS R/D/P refraction-resolution port: the pure
Swift resolver mirror + the per-sync feed seam, in
`Linkpoint/MacWaterRefractionContract.swift` (new) and
the renderer seam, with the render-doc line corrected
to RESOLVED (not consumed). Files (1 new Swift + 2
modified Swift + pbxproj + 3 docs + README, all in
Kaleaon/linkpoint-mac only):

- `Linkpoint/MacWaterRefractionContract.swift` (new) —
  the pure mirror of the trunk's `WaterPrimRefraction`:
  IOR 1.33 (eta 1/1.33 in IOR mode, nil in SIMPLE),
  default depth 1.0 m, EEP scales 0.0299 above / 0.2
  below, ranges a/b 0–3, D 0.1–50 m, P 0–1, channel
  scales (1+P, 1, 1−P), the `resolve` function (mode
  default SIMPLE, eye side picks the active scale, all
  values coerced to the spec ranges), and the per-sync
  feed shape `refractionPlan(for:eyeBelowWater:)` from
  a prim's already-resolved params.
- `Linkpoint/MacWaterPrimRenderer.swift` — the per-sync
  feed seam `macWaterPrimRefractionPlan(entry:eyeBelowWater:)`
  (nil unless the entry's plan is `.water`; the caller
  supplies the eye side from the camera-vs-level test,
  the same test as `MacWaterPrimRender.isEyeInsideVolume`);
  the header records the cycle-112 landing.
- `Linkpoint/MacWaterPrimRender.swift` — the
  `ResolvedWaterParams` doc now says R/D/P/a/b are
  RESOLVED by `MacWaterRefractionContract` into the
  refraction plan the screen-sample pass will consume
  (contract-only — water.mat has no consumer for them
  yet, no screen sample on macOS either); the old
  "R/D/P pass through as-is" line is gone (D112-3).
- `Linkpoint.xcodeproj/project.pbxproj` — the new file
  wired in (id `...115`, next after cycle 111's
  `...114`).
- `docs/R-D-P-REFRACTION-MACOS.md` (new) — the parity
  spec (decisions D112-1–D112-5, divergences
  D-112-1–D-112-3, findings F112-1–F112-9, base
  follow-up BF-112-1).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-112 section
  (same decisions/divergences/findings/follow-up;
  O87-1 updated in place to call
  `macWaterPrimRefractionPlan` every sync beside the
  underwater params).
- `docs/MIRROR-CYCLE-112.md` (this file).
- `README.md` — cycle-112 sentence in the Status section.

## What was NOT mirrored (honest scope)

- No base work: R/D/P belongs in linkpoint-base commonMain
  with the rest of the water-prims core when it lands
  there (BF-112-1 recorded only; base-seed untouched,
  U-67 in flight, NO WORK-QUEUE claim).
- No screen-sample pass, no render-target path: the
  trunk has none and macOS has none — the resolver is
  the contract the pass will implement, never faked as
  a live refraction (D-112-1, O87-1).
- No `.mat` / `.filamat` change: water.mat and
  underwater.mat have no R/D/P/a/b consumer on either
  side (D-112-2). The surface half of this cycle is the
  absence of a change, recorded explicitly.
- No region-water rule for R/D/P: the trunk sets
  nothing at region creation, so macOS records the
  non-pin explicitly rather than inventing one (D112-2).
- No live caller resolves a plan yet (O87-1, O94.4):
  no world view feeding supplies, no reconcile calling
  `macWaterPrimRefractionPlan` with a real eye side —
  the contract + seam are the spec both must satisfy
  when they land.
- No live rendering leg: no Filament world view, no
  Metal texture, no water on screen (O87-1, O85-1).
  No shell has drawn a live refraction leg on screen
  yet.
- No O87-1 world-view wiring: no Filament entity, no
  world view — that chunk stays separate.

## Base follow-ups recorded (not landed)

BF-112-1 (R/D/P in base commonMain with the rest of the
water-prims core when it lands there — the resolver +
the per-sync plan feed; the trunk's
`WaterPrimRefraction` is the shape to port). Full text in
`docs/R-D-P-REFRACTION-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part AE (cycle 112) — no per-cycle vectors file
  created. Run standalone (the exact Part AE code, through a
  throwaway harness supplying the file's own shared helpers
  — the full file still cannot run end-to-end, F112-8):
  **61 passed, 0 failed** (first run 58/3: AE1f was my own
  message-scope check — the trunk message wraps "have no"
  / "consumer" across a line — and AE6f/AE7e were my own
  s287 checks — the record wraps "was NOT" / "fetched"
  across a line; all three fixed in the checks, not the
  code or the docs, cycle-105 precedent). Part AE adds 61
  checks: trunk pins incl. the commit JSON +
  the three blob SHAs + the parent blob proving the old
  KDoc lines + the resolver lines verbatim + the ten new
  test names, the Python mirror of `resolve` against the
  ten trunk test contracts, the Swift contract / seam
  pins, the pbxproj 115 claim, balance, and the OpenSim leg).
  Note: Part AD's AD6c ("no id ...115 claimed yet") is stale
  by design now that this cycle claims ...115 — Part AE's
  AE6c supersedes it (no ...116 yet).
- Balance: the 3 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (AE5).
- pbxproj: the new file in all four spots (id `...115`);
  Sources count == Swift files on disk (180); ids unique.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `2c61d69bf01837c390abccf97097c71a6b225743`, remote `52b77878eaff20ca5b2a655263b347177bcd2f16`, tree
  `815184e38e1ad735d6deba91e23df9809b4081f2` (parent = local HEAD `94ccf40`, whose tree
  `19b202e4` == remote head tree; remote head `e4681e66`
  re-read fresh immediately before pushing; remote commit read
  back after the push: parent `e4681e66`, tree `815184e3`,
  4 files +267/−4).
- Record: this commit (docs/MIRROR-CYCLE-112.md +
  docs/R-D-P-REFRACTION-MACOS.md +
  docs/WATER-PRIMS-MACOS.md + README cycle-112 sentence) —
  sha filled below after its push.
- Record commit sha: 24aa3a1764827c2442acf206e9090657379fdd98

## Open items

- **O87.1 — Filament world-view wiring.** (Unchanged —
  see `docs/WATER-PRIMS-MACOS.md`.) The screen-sample
  pass is the pending home: the world view must call
  `macWaterPrimRefractionPlan(entry:eyeBelowWater:)`
  every sync beside the underwater params and apply
  the plan to the sampled scene behind the water
  (offset by the wave normal, per-channel scales
  (1+P, 1, 1−P), IOR bend when mode is IOR).
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged.
