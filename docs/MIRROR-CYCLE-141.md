# Mirror cycle 141 — macOS verification record (be19cf5b slice 4: minimap range rings + camera wedge)

Target: pc `be19cf5b` "Modernization pass 2: O7-a slice 1
(TOGGLE_HUD rename + alias, atomic layout save, saved viewport),
chat modernisation (@mentions, group snooze, torn-off IM),
inventory favourites + filter tabs, minimap range rings + camera
wedge, adaptive quality (DeltaFPS), whole-UI font scaling, O4 panel
migrations + PANELS launcher" (local twin `c257520` in
`~/workspace/linkpoint-repos-work/pc-seed`; 13 files, +1169/−40,
a 7-feature bundle). **This leg mirrors ONLY the minimap range
rings + camera wedge slice named fourth** — O7-a slice 1
landed in cycle 138, chat modernisation in cycle 139,
inventory favourites + filter tabs in cycle 140, and adaptive
quality, font scaling, and O4 panels are queued for later cycles
and are NOT folded in here (see "NOT landed" below).
Spec: `docs/MINIMAP-RANGE-RINGS-CAMERA-WEDGE-MACOS.md`.

## Remote verification (fresh reads, 2026-12-04 ~15:26–15:40 CST)

- macOS remote head at cycle start: `43e8bd08` (cycle-140 fill),
  tree `56fecb38` == local HEAD `b3c3739` tree — exact match, no
  drift. Re-read fresh immediately before pushing (see below).
- Lock: no loop session in flight in the mac-seed tree (working
  tree clean except the 8 pre-existing untracked old
  `docs/MIRROR-CYCLE-*.md` files, left exactly as they are, not
  this cycle's to push). Base-seed untouched (U-67 in flight,
  Windows-loop Session 2 flag blocks base-seed ops). Disk 64 GB
  free — above the 55 GB floor. OpenSim up (HTTP 404 probe).
- The stranded macOS cycle-88 record commit `c40ef47` is still
  NOT pushed and NOT re-reported as new — same standing flag,
  Joe's go-ahead owed.

## What landed (macOS parameters throughout)

Code push sha: `af4f2dfec5dbc437295f5d6d0a071ee78a4fda0f`
Local commit: `5232d23`
Parent: `43e8bd08` (re-read fresh before pushing)
Tree: `eb961e72667e3e03b030743c8595c8320414a5f0` (remote tree == local tree — verified after the PATCH)

Files (5):

- `Linkpoint/Minimap.swift` — `MacMinimapRangeRing` (label +
  rangeMetres) + `MAC_MINIMAP_RANGE_RINGS` (Whisper 10.0, Chat
  20.0, Shout 96.0 — the pc's verbatim table); `MinimapGeometry`
  gains `ringRadiusPx` (`range * (mapSize / spanMetres)`),
  `visibleRangeRings` (radius ≤ mapSize / 2), `cameraBearingDegrees`
  (bearing = −yaw, normalised [0, 360)), `bearingPoint`
  (centre + r·sin, centre − r·cos), `cameraWedgePoints`
  (centre + two edge points at ±30° default half-angle) — the
  pc's formulas verbatim, in points on the resizable desktop
  canvas.
- `Linkpoint/MinimapSessionAdapter.swift` — `showRangeRings`
  (default true) + `setShowRangeRings`; `cameraYawProvider:
  (() -> Double?)?` seam (nil until the 3D view lands — the
  wedge is simply not drawn then, never invented) +
  `cameraBearing` derived from it; D-U79-5 retires halfway
  (wedge geometry + drawing land; live heading waits on the
  3D view, O141-1); the self marker stays a plain dot + YOU,
  no arrow.
- `Linkpoint/MinimapView.swift` — rings drawn after the edge
  circle (white alpha 110, label at the pc's (centre + 3,
  centre − r + 11)); wedge filled when `cameraBearing` is
  non-nil (yellow alpha 70, radius 55% of the half-size);
  RINGS Toggle beside the zoom picker (keyboard-operable,
  default ON, disabled while disconnected).
- `docs/MINIMAP-RANGE-RINGS-CAMERA-WEDGE-MACOS.md` (new) —
  parity spec (F141.1–F141.6, D141-1–D141-8, V-RING-1..8,
  no base surface, open items, scope guard).
- `README.md` — cycle-141 status paragraph.

## Verification

Vectors R50 in the fixed Apple `vectors.py` (no per-cycle
script file — the fixed-name rule): **16/0/0 tree-mode**
(2 trunk pins re-read from pc `c257520` + 5 logic goldens
+ logic pins + adapter pins + view pins + 3 balance scans
+ spec + scope guard + meta-check). The full-suite run was
2430 passed / 25 failed / 2 pending; the 25 failures are all
pre-existing stale checks outside this leg (old line-count
pins on files this cycle did not touch, and iOS-repo tree
checks reflecting the parallel iOS leg's uncommitted work) —
no R50 check failed. Record-tree `--landed`
(R50L) run after the fill push — see the run log.

- OpenSim probe: HTTP 404 (grid listening).
- No Xcode compile — Apple proof pending (O141-2).
- No live session yet — no live ring/wedge observation in a
  connected session is claimed (O141-3). The wedge is dormant
  until the 3D view wires the provider (O141-1).

## Push verification (fill after push)

- Remote head re-read immediately before pushing:
  `43e8bd08044073c8aa44c8ef7e46c9fa118fd258`, tree
  `56fecb382df11bf11df0fc6290880313a6551a9b` == local parent tree
  — gate held, no race.
- Remote commit `af4f2dfec5dbc437295f5d6d0a071ee78a4fda0f` created via the Git Database API
  (5 blobs, tree `eb961e72` == local tree, verified by the
  script before committing); ref updated to main by the script
  (PATCH path — the branch already existed).
- Remote head after PATCH re-verified: `af4f2dfe`, tree
  `eb961e72`, parent exactly `43e8bd08`.
- Record commit sha: `a3c82f56209ad6be7ee49ac079ba16ad74934cc4`
  (filled in the fill commit below).
- Fill commit sha: TBD.
