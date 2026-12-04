# Mirror cycle 117 — macOS — Render-target pass scaffold (water layer + second View + offscreen target)

Cycle 117, 2026-12-03 ~18:27 CST. Target: Android `9ec76b87`
— "feat(water): render-target pass scaffold — water layer
+ second View + offscreen target" (parent `738b1860`,
tree `a36a4d0c`, committed 2026-12-03T22:59:31Z =
16:59:31 CST; 6 files +288/−3), read in full from the
GitHub API by the macOS leg itself — never briefed from
a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c117-ref-android/`
(commit JSON `commit-9ec76b87.json`,
`WaterRenderLayers.kt` blob `e2912daa` (2,947 B),
`WaterRenderLayersTest.kt` blob `6e9c7e9c` (2,122 B),
`RefractionPass.kt` blob `09b1d311` (5,052 B),
`WorldRenderer.kt` blob `80a62181` (143,756 B),
`WaterPrimRenderer.kt` blob `16cc7327` (29,622 B),
`EnvironmentRenderer.kt` blob `befb9893` (46,069 B)
— all six blob SHAs recomputed and matching the
API-reported file list; the parent blobs proving the old
builder lines are in the same dir
(`parent-WorldRenderer.kt` `390573c0` (142,507 B),
`parent-WaterPrimRenderer.kt` `6bf64893` (29,013 B),
`parent-EnvironmentRenderer.kt` `cff4f24a` (45,733 B)
— also SHA-verified; none carries a
`WaterRenderLayers` / `setLayerEnabled` / `layerMask`
reference, so the layer assignment is entirely new in
this commit)).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
the XR push is untouched. This cycle is the R/D/P
SCREEN-SAMPLE PASS SCAFFOLD PORT: the water layer
(bit 1) + the second-View / half-res offscreen-target
shape — cycle 112's recorded next chunk, and Joe's
17:39 directive point 2 (keep the water improvements
going). It does NOT port a screen-sample readback — it
does not exist yet (the next chunk, O117.1) — and it
does NOT claim refraction from the scaffold alone. It
does NOT touch base-seed (U-67 in flight there;
Session 2 flag stands) and makes NO WORK-QUEUE claim.

## Lock

Shared Apple STATE.md last marker is mirror cycle 76
(Dec 2, 15:20 CST, complete) — the lock does not apply;
this cycle proceeds and does NOT edit the shared Apple
STATE.md (the iOS leg owns it this cycle, per precedent —
avoids an append race). Note (F117.11): the STATE.md on
disk ends at cycle 76 — the cycle-116 record's "session
548 (gate re-verification, complete ~17:17 CST)" marker
is not in this file (624 markers total, last line 1339).
Flagged here, not reconciled here; the iOS leg owns the
file.
Remote mac head re-read fresh at cycle start via the
GitHub API (`/repos/Kaleaon/linkpoint-mac/git/refs/heads/main`):
`6e564b21`, tree verified against local HEAD below.

## Sync (verified before writing anything)

Local mac-seed HEAD is `52b503e` ("Mirror cycle 116:
fill record commit sha"), whose tree is identical to
the remote head tree, verified by local `git rev-parse`
against the fresh API readback (remote head `6e564b21`
== the brief's pin).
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

The macOS render-target pass scaffold port: the layer-
constant model in Swift + the RefractionPass equivalent
(second-view / offscreen-target shape in Filament-on-
Metal terms, in macOS parameters) + which water entities
move layers + the parity spec + test vectors
transliterated from `WaterRenderLayersTest.kt`. Files
(2 new Swift + 2 modified Swift + pbxproj + 3 docs +
README, all in Kaleaon/linkpoint-mac only):

- `Linkpoint/MacWaterRenderLayers.swift` (new) — the pure
  Swift mirror of the trunk's `WaterRenderLayers`: water
  layer bit 1, masks (water 0x02, default 0x01, main view
  0x03, refraction view 0x01, select 0x03, values 0x02),
  `waterOnlyLayerMask` (bits 0–1 replaced, higher bits
  kept), `isOnWaterLayer`, `waterVisible`.
- `Linkpoint/MacRefractionPass.swift` (new) — the macOS
  shape of the trunk's `RefractionPass`: the half-res
  target-size computation (`MacRefractionTargetSize`),
  the lifecycle state (`MacRefractionPassState` — the
  resize no-op rule, `isReady`, destroy), the Filament
  Metal backend protocol (`MacRefractionPassBackend` —
  create the second View on the same Scene/Camera with
  the water layer deselected, (re)create the colour +
  depth textures + RenderTarget, render before the main
  view, destroy target-then-view), and the pass class
  (`MacRefractionPass` — create / resize / render /
  destroy, one per world-view window).
- `Linkpoint/MacWaterPrimRenderer.swift` — the layer seam:
  `createWaterPrim` / `createWallPrim` build the entity
  on the water layer only (`.layerMask(
  WATER_LAYER_SELECT, WATER_LAYER_VALUES)`); the header
  records the cycle-117 landing.
- `Linkpoint/MacEnvironmentRenderer.swift` — the
  region-water creation-time rule: the backend builds
  the region water entity with layer mask water-only
  when it creates the instance.
- `Linkpoint.xcodeproj/project.pbxproj` — the new files
  wired in (ids `...118` / `...119`, next after cycle
  116's `...116` / `...117`).
- `docs/RENDER-TARGET-PASS-MACOS.md` (new) — the parity
  spec (decisions D117-1–D117-7, divergences
  D-117-1–D-117-5, findings F117.1–F117.12, base
  follow-up BF-117-1, open items O117.1–O117.3).
- `docs/WATER-PRIMS-MACOS.md` — the cycle-117 section
  (same decisions/divergences/findings/follow-up;
  O87-1 updated in place to name the pass as the
  pending home's newest piece).
- `docs/MIRROR-CYCLE-117.md` (this file).
- `README.md` — cycle-117 sentence in the Status section.

## What was NOT mirrored (honest scope)

- No base work: `WaterRenderLayers` belongs in
  linkpoint-base commonMain with the rest of the
  water-prims core when it lands there (BF-117-1
  recorded only; base-seed untouched, U-67 in flight,
  NO WORK-QUEUE claim). `WaterRenderLayers.kt` is trunk
  `core/`, NOT linkpoint-base commonMain; whether it
  ports to base first is a base decision, not this leg's.
- No screen-sample readback, no shader consumption:
  the trunk has none and macOS has none — the pass
  texture is unconsumed on both sides (O117.1). No
  pixel changes on either side from this chunk.
- No `.mat` / `.filamat` change: the trunk's chunk also
  changes no `.mat`, so there is nothing to translate.
- No stereo / cubemap per-eye pass: the trunk's mono
  path only renders the pass; macOS has no stereo
  preview or 360° capture either (O117.2).
- No live caller creates a pass yet (O117.3): no world
  view — the pass class + backend protocol are the spec
  the world view must satisfy when it lands.
- No live rendering leg: no Filament world view, no
  Metal texture, no water on screen (O87-1, O85-1).
  No shell has drawn a live refraction leg on screen
  yet.
- No iOS code — macOS is its own repo, own subagent, own
  parameters (the iOS leg mirrors the same trunk commit
  into its own shell).

## Base follow-ups recorded (not landed)

BF-117-1 (`WaterRenderLayers` in base commonMain with
the rest of the water-prims core when it lands there —
the layer constants + the pass shape; the trunk's
`WaterRenderLayers` is the shape to port). Full text in
`docs/RENDER-TARGET-PASS-MACOS.md`.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py`
  extended in place with Part AH (cycle 117) — no
  per-cycle vectors file created. Run standalone (the
  exact Part AH code, through a throwaway harness
  supplying the file's own shared helpers — the full
  file still cannot run end-to-end, F112-8): **118
  passed, 0 failed** (first run 114/4: AH1d used the
  author date (22:59:21Z) where the commit's date is
  the committer date (22:59:31Z) — the DOCS were wrong,
  fixed to 22:59:31Z everywhere (the brief's 16:59:31
  was right); AH3l/AH4a expected single-line API
  spellings where the Swift docs wrap them across
  comment lines (the `//` markers land between the
  tokens on a naive join) — fixed in the checks with
  a comment-leader-stripping normalisation; AH7a
  expected the dotted open-item convention (O117.1)
  where the docs used hyphens (O117-1) — standardised
  on dots, the cycle-116 convention, in docs + Swift +
  checks; all four fixed per the cycle-105 precedent
  except AH1d, where the docs were the error). Part AH
  adds the trunk pins incl. the commit JSON + the six
  blob SHAs + the three parent blob SHAs + the trunk's
  10 new-test assertions re-derived in Python, the
  Python mirror of the pass resize/no-op/render-order
  rules, the Swift layer/pass/seam pins, the balance
  pins, the pbxproj pins (ids `...118`/`...119`,
  Sources == disk), and the OpenSim leg.
- Balance: the 2 new Swift files + the 2 touched Swift
  files are brace/paren/bracket-balanced by the
  strip-comments-and-strings scanner (AH6).
- pbxproj: referential validation — every BuildFile's
  fileRef resolves, every Sources entry has a
  FileReference, ids unique, Sources count == Swift
  files on disk (184).
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live render leg from this code (needs a Mac with Xcode —
  Joe-gated).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: local `6899058`, remote `4f29887fd9c962319f5fb9ba0f72698bad1d7a5e`, tree
  `3ea6288f9ce9bc2c699cce08244f86813126c852` (parent = local HEAD `52b503e`, whose tree
  `d51bd099` == remote head tree; remote head `6e564b21` re-read fresh immediately before
  pushing; remote commit read back after the push: parent `6e564b21`, tree `3ea6288f`,
  5 files +450/−3).
- Record: this commit (docs/MIRROR-CYCLE-117.md +
  docs/RENDER-TARGET-PASS-MACOS.md +
  docs/WATER-PRIMS-MACOS.md + README cycle-117
  sentence) — sha filled below after its push.
- Record commit sha: 071a3c86f427d52fb74f58ca805e483f4a1b7a67

## Open items

- **O117.1 — Shader consumption.** water.mat samples
  the pass texture with the resolved R/D/P offset (the
  trunk's next chunk; macOS mirrors it when it lands).
  Until then the texture is unconsumed on both sides
  and R/D/P still change no pixel.
- **O117.2 — Per-eye pass** for stereo preview / 360°
  capture (trunk follow-up; macOS has neither yet).
- **O117.3 — Live caller.** The world view must create
  the pass, resize on window size change, render before
  the main view, destroy on teardown; the main View
  must opt into the water layer.
- O87-1 (Filament world-view wiring) and O85-1 (first
  Xcode build) and O85-3–O85-5 still stand, unchanged.
