# Mirror cycle 91 — macOS — Killer Frost water prims (reflections cubemap bind)

Cycle 91, 2026-12-03 ~01:00 CST. Target: Android `0985e441`
("feat(app): Killer Frost water prims — reflections cubemap
bind for prim water", parent `dedb0723`, tree `6ecf5b0b`,
committed 2026-12-03T06:38:23Z = 00:38:23 CST; 4 files
+193/−13; v2.0.0.62 live), read in full from the GitHub API by
the macOS leg itself — never briefed from a summary alone;
refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c91-ref-android-mac/`
(commit + compare JSONs, `WaterPrimRenderer.kt` blob
`78825e27`, `WorldRenderer.kt` blob `92338cd2`,
`EnvironmentMapBind.kt` blob `37b1c087` (new),
`EnvironmentMapBindTest.kt` blob `1aa113ee` (new) — all four
blob SHAs recomputed with `git hash-object` and matching the
commit JSON exactly; the compare JSON verifies ahead 1 /
behind 0, merge base `dedb0723`). Design source: design §6
W-3. RESTRICTION (s287): PR #6's merge `9d206282` was NOT fetched,
checked out, read, or mirrored in any form; the XR push is untouched.

This closes O87-2's third clause: the reflections cubemap bind
the cycle-87/88/89 commits left as a follow-up is now landed
on the trunk AND mirrored here. The underwater variant is not
in this commit — no underwater code in the 4-file diff — and
is NOT mirrored; the trunk's renderer doc calls it "the
remaining follow-up".

## Lock

Shared Apple STATE.md last marker session 494 COMPLETE ~00:17
CST (session 495 complete ~00:56 CST) — clear. The shared
Apple STATE.md was NOT edited this cycle (the iOS leg owns it
this cycle, per precedent — avoids an append race). Remote mac
head re-read fresh at cycle start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/branches/main`):
`ff7f78e2cc99e7506f52f0c34f7b6c63775d9507`, tree
`654380bb5e352dbe0b4ff3e997b990f659ab1f9d` (the cycle-90
follow-up).

## Sync (verified before writing anything)

Local mac-seed HEAD is `a6cfd1d8f0e8f4b55e2c13c701de74b413dbbb6a`
("Mirror cycle 90: fill record commit sha"), whose tree is
`654380bb5e352dbe0b4ff3e997b990f659ab1f9d` — identical to the
remote head tree, verified by local `git rev-parse` against
the fresh API readback. The local sha differs from the remote
sha (a recreated commit with the same tree and message); the
tree is what the gate checks, and it matches, so no sync
commit was needed and the work below is built on the synced
tree. Working tree was clean except the known untracked
`docs/MIRROR-CYCLE-*.md` files (cycle 38/40/41/49/65/68/79
— pre-existing, untouched).

## Stranded record (NOT touched this cycle)

The cycle-88 record commit `c40ef47` (parent `8927ad6`, tree
`142c8661`) is local only, preserved on branch
`stranded-c88-record`; its push was BLOCKED by a security
check (exact wording unrecovered), recovery conditional on
Joe's go-ahead (still pending, no reply through 00:56 CST
per session 495). This cycle does NOT push `c40ef47`, does
NOT self-approve it, and does NOT re-report it.

## What landed

The macOS shell-side reflections-cubemap-bind half,
mirroring `0985e441` in pure Swift behind a backend protocol
(spec in `docs/WATER-PRIMS-MACOS.md`, cycle-91 section).
Files (1 new + 3 modified Swift + pbxproj + 2 docs + README,
all in Kaleaon/linkpoint-mac only):

- `Linkpoint/MacEnvironmentMapBind.swift` (new) — the pure
  resolver, a verbatim port of the trunk's new `:core`
  `EnvironmentMapBind.kt`: `MacEnvironmentMapBind<T:
  AnyObject>` + `resolveEnvironmentMapBind(texture:applied:)`
  — same identity (including null-to-null) → no change; a
  real texture → bind it, flag 1; null after a real texture →
  restore the placeholder, flag 0. Generic over the texture
  type so the pure half stays Filament-free, exactly like the
  trunk's `:core` generic.
- `Linkpoint/MacWaterPrimRenderer.swift` — the renderer half:
  `appliedEnvironmentMap: AnyObject?` +
  `bindEnvironmentMap(_:)` (resolve, apply to every live
  prim-water instance only when `changed`, store the
  texture) + `applyEnvironmentMapBind(handle:bind:)` through
  the new `MacWaterPrimRendererBackend.
  applyEnvironmentMapBind(handle:bind:)` protocol method;
  the `sync` create branch resolves the initial bind against
  the current applied state and applies it when it changed —
  a prim created after the cubemap landed starts in the bound
  state. Order note (D91-2/D-91-2): the initial bind lands
  immediately AFTER creation, not inside it as on the trunk
  — same resulting instance state, no frame in between.
- `Linkpoint/MacWaterPrimSessionAdapter.swift` — the
  environment-sync wiring seam: `currentEnvironmentMap:
  AnyObject?` + `setEnvironmentMap(_:)` (called by the world
  view's environment sync on BOTH branches — nil on
  teardown, the rebuilt reflections texture on rebuild —
  beside the region water's bind); `clear()` drops it with
  the plan cache.
- `Linkpoint/MacWaterPrimRender.swift` — header comment only
  (cubemap bind done, underwater the one remaining
  follow-up).
- `Linkpoint.xcodeproj/project.pbxproj` — new file wired in
  (ids `...101`, next after cycle 90's `...100`).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-91 section
  (decisions D91-1–D91-5, divergences D-91-1–D-91-4,
  findings F91-1–F91-6, base follow-ups BF-91-1–BF-91-3,
  open items O87-1/O87-2 narrowed to the underwater variant
  alone).
- `docs/MIRROR-CYCLE-91.md` (this file).
- `README.md` — cycle-91 sentence in the Status section.

## What was NOT mirrored (honest scope)

- The underwater variant is explicitly NOT in the trunk
  commit ("the remaining follow-up") and is NOT mirrored
  here (O87-2 now narrows to it alone, BF-91-3).
- The region water's bind has no macOS counterpart yet: no
  `MacEnvironmentRenderer`, no region-water material
  instance, no sky-sample surface (BF-87-3). The "beside the
  region bind" half of the trunk's `syncEnvironment` delta is
  therefore a pinned call-site contract (D91-3 — the adapter
  session state the world view's environment sync reads),
  not a second bind call this cycle. The region bind lands
  with the world view (O87-1).
- No base work: the cubemap-bind resolver lives in the
  Android trunk core, not base commonMain (BF-91-1/BF-91-2
  recorded only; base-seed untouched, U-67 in flight, NO
  WORK-QUEUE claim).

## Base follow-ups recorded (not landed)

BF-91-1 (water-prims core half in base, incl. the new
`EnvironmentMapBind` resolver), BF-91-2 (the water-material
`uEnvironmentMap` / `uUseEnvironmentMap` bind surface in
base), BF-91-3 (underwater variant — mirror when the trunk
lands it). Full text in `docs/WATER-PRIMS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part S (cycle 91) — no per-cycle vectors file
  created. Earlier live-max / Sources-count pins re-pinned
  (max 100 → 101, 165 → 166 Swift files). Run:
  `python3 cycle74-macos-vectors.py` →
  **16576 passed, 0 failed** (Part S adds 72 checks: 60 static
  + 12 from the S7 balance loop). Part S mirrors all 7 trunk
  `EnvironmentMapBindTest` vectors in Python against the
  resolver contract (incl. the identity-not-equality trap),
  the renderer bind behaviour (identity gate, teardown nulls
  all live, create-after-bind starts bound), the adapter
  session seam (set/clear/version), the Swift pins, the
  pbxproj 101-claim, balance, and the OpenSim leg.
- Balance: the 4 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (S7).
- pbxproj: new file in all four spots (ids `...101`);
  Sources count == Swift files on disk (166); ids unique.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live water leg from this code (needs the Filament world
  view + a live marked prim — Joe-gated, O87-1/O85-5).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `2c4a1528483980d56f4857d0592d2401c93b78a6`, remote
  `7ec10d240c45207778ed449e09d1e077dc4ee9f5`, tree
  `343dad98464d8a6509bf9fcfe5d431813dc986ea` (parent = local
  HEAD `a6cfd1d8`, whose tree `654380bb` == remote head tree;
  remote head `ff7f78e2` re-read fresh immediately before
  pushing; remote commit read back after the PATCH: parent
  `ff7f78e2`, tree `343dad98`, 5 files +229/−15).
- Record: local `ef627e03dc9f6c99cfb0fb09486e5649b177ff9c`,
  remote `01a73666210a8b2cf2b8f9a4ba8e857d0f09cef1`, tree
  `97f1ead8337c623d815314569f5b295ce64d9381` (parent = code
  `7ec10d24`; remote head re-read fresh immediately before
  pushing; remote commit read back after the PATCH: parent
  `7ec10d24`, tree `97f1ead8`, 3 files).
- Follow-up: local `LOCAL_FOLLOWUP_SHA`, remote
  `REMOTE_FOLLOWUP_SHA` (remote head after this cycle).

## Open items

- **O87.1 — Filament world-view wiring.** Implement
  `MacWaterPrimRendererBackend` (now including the
  environment-map bind `uEnvironmentMap` /
  `uUseEnvironmentMap` on the water material instance, with
  the white-placeholder restore on the null bind), drive
  `MacWaterPrimRenderer.sync` on the object-sync cadence,
  drive `bindEnvironmentMap` from the adapter's
  `currentEnvironmentMap` on the environment cadence
  (teardown-null AND rebuild, beside the region water's
  bind), apply `hiddenLocalIds` through the
  INVISIBLE_APPEARANCE path (with the `pbrFp` re-apply
  sentinel), and own the avatar/sculpt/attachment guards +
  linkset transform resolution.
- **O87.2 — the underwater variant only** (the trunk's
  remaining follow-up). The finite-box side walls, the
  displacer cuts, and the reflections cubemap bind are DONE
  on macOS as of this cycle.
- O85-1 (first Xcode build) and O85-3–O85-5 still stand,
  unchanged; O85-2 is now closed except for O87-1 (see the
  parity doc).
