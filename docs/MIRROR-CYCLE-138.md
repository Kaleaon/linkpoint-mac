# Mirror cycle 138 — macOS verification record (O7-a slice 1: TOGGLE_HUD rename + alias, atomic layout save, saved viewport)

Target: pc `be19cf5b` "Modernization pass 2: O7-a slice 1
(TOGGLE_HUD rename + alias, atomic layout save, saved viewport),
chat modernisation (@mentions, group snooze, torn-off IM),
inventory favourites + filter tabs, minimap range rings + camera
wedge, adaptive quality (DeltaFPS), whole-UI font scaling, O4 panel
migrations + PANELS launcher" (local twin `c257520` in
`~/workspace/linkpoint-repos-work/pc-seed`; 13 files, +1169/−40,
a 7-feature bundle). **This leg mirrors ONLY the O7-a slice 1
named first** — the other six bundle slices are queued for later
cycles and are NOT folded in here (see "NOT landed" below).
Spec: `docs/O7A-SLICE-1-MACOS.md`.

## Remote verification (fresh reads, 2026-12-04 ~12:30–13:00 CST)

- macOS remote head at cycle start: `d61d7a40` (cycle-137 fill),
  tree `e54063f0138856208177e935d4fcf609d564eed1` == local HEAD
  `f417ac5` tree — exact match, no drift. The remote head's
  parent is `d7b801af` (the remote record commit) while the
  local parent chain runs through `d1156659` — same trees, the
  chains were recreated; the gate compares trees, and they match.
  Re-read fresh immediately before pushing (see below).
- Lock: Apple session 602 complete ~11:20 CST; session 604
  (11:50 slot) produced no evidence, nothing in flight — clear.
  No loop session in flight in the mac-seed tree (working tree
  clean except the 8 pre-existing untracked old
  `docs/MIRROR-CYCLE-*.md` files, left exactly as they are, not
  this cycle's to push). Base-seed untouched (U-67 in flight,
  Windows-loop Session 2 flag blocks base-seed ops). Disk 64 GB
  free — above the 55 GB floor. OpenSim up (HTTP 404 probe).
- The stranded macOS cycle-88 record commit `c40ef47` is still
  NOT pushed and NOT re-reported as new — same standing flag,
  Joe's go-ahead owed.

## What landed (macOS parameters throughout)

Code push sha: `074f3bbe4ce78a0313c162bc08e10a377361aae0`
Local commit: `645b3ccf58c18ef1142f826b72df81f97ba9b6cf`
Parent: `d61d7a40` (re-read fresh before pushing)
Tree: `0bf360957c429859a2331ce101cc6f935fe2f708` (remote tree == local tree — verified after the PATCH)

Files (9):

- `Linkpoint/GamepadMapping.swift` — `toggleZenHud` →
  `toggleHud = "TOGGLE_HUD"`; `MacWorldAction.resolve(_:)`
  maps `"TOGGLE_ZEN_HUD"` → `.toggleHud` (old files keep
  working, serialisation writes the new name); parse uses it;
  label / category / short label / both presets'
  `.buttonOptions` bindings unchanged.
- `Linkpoint/LayoutModel.swift` — `toProperties` writes
  `layout.viewportWidthDp` / `layout.viewportHeightDp` (schema
  stays v1); `fromPropertiesOrDefaults` resolves a
  `loadViewport` from the saved keys when both parse positive,
  else the live viewport (fail-open), and loads defaults,
  clamps, float rects, and the state's viewport against it.
- `Linkpoint/DockedSessionWindow.swift` — layout save keeps
  the atomic Foundation write and now logs failures via
  `MacLog.e` before returning false (D-O7-9's failure half;
  atomicity was verified-already); `load` comment corrected
  (the schema now stores a viewport); `.macHudToggleRequested`
  notification name.
- `Linkpoint/MacWindowGeometry.swift` (new, pbxproj ids
  `...12C`) — per-window frame/zoomed persistence:
  fail-open decode, visible-frame clamp, atomic JSON store in
  Application Support, restore-once applier with one-shot zoom
  fallback, move/resize/close save when the frame changes.
- `Linkpoint/SessionView.swift` — docked root installs the
  geometry view instead of the zoom view; observes
  `.macHudToggleRequested` and calls `dockedStore.toggleZen()`.
- `Linkpoint/LinkpointApp.swift` — View menu gains
  "Hide / Show HUD" (Ctrl+Option+H — the trunk's Ctrl+Alt+H
  translated; Ctrl+Cmd+H is taken by Chat History), disabled
  without a session.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file's four
  entries (`...12C`); 208 fileRefs, no duplicate ids.
- `docs/O7A-SLICE-1-MACOS.md` (new) — findings F138.1–F138.7,
  decisions D138-O7-1–D138-O7-6, vectors V-O7M-1–V-O7M-9,
  open items O-138-1–O-138-6.
- `README.md` — one Status paragraph (cycle 138).

NOT landed (recorded, not faked):

- The other six pc `c257520` bundle slices — chat
  modernisation (@mentions, group snooze, torn-off IM),
  inventory favourites + filter tabs, minimap range rings +
  camera wedge, adaptive quality (DeltaFPS), whole-UI font
  scaling, O4 panel migrations + PANELS launcher — are queued
  for later cycles. The `mute_list` FLOATING default and the
  `adaptiveQualityEnabled` flag belong to those slices.
- Slice 2 (trunk V-O7-1..6/9/10, Main.kt frame wiring) is a
  later cycle; the quit-in-Zen round-trip (V-O7-12) is covered
  at the model/file level only.
- `MacSessionWindowZoomView` is retained but uninstalled (O-138-4).
- No base work (U-67 in flight); no iOS code; no WORK-QUEUE claim.

## Verification

Vectors R47 in the fixed Apple `vectors.py` (no per-cycle
script file — the fixed-name rule): **38/0/0 tree-mode**
(4 trunk pins re-read from pc `c257520` + 24 macOS content /
mirror checks + 6 balance scans + pbxproj refs / uniqueness /
next-free id + spec + scope guard + meta-check). Two first-run
failures were harness mistakes, not file bugs: the pbx max-id
read used a decimal sort on hex ids and claimed `...129` was
free while `...12A`/`...12B` already existed (the new file
first took a duplicate `...12A`, caught by the pbx vector
before any push, fixed to `...12C` — F138.7), and the
meta-check counted the check itself before its own increment
(arguments evaluate before the call — fixed to 37 prior);
corrected checks re-run ALL PASS.

- OpenSim probe: HTTP 404 (grid listening).
- No Xcode compile — Apple proof pending (O-138-1).
- No live world view — no pixel changes on screen until it
  lands (O87-1).

## Push verification (fill after push)

- Remote head re-read immediately before pushing:
  `d61d7a407ae06f98dd62f72e2c48e4437cdf28ed`, tree
  `e54063f0138856208177e935d4fcf609d564eed1` == local parent tree
  — gate held, no race.
- Remote commit `074f3bbe` created via the Git Database API
  (9 blobs, tree `0bf36095` == local tree, verified by the
  script before committing); ref-create 422 expected (branch
  exists), then PATCH 200.
- Remote head after PATCH re-verified: `074f3bbe`, tree
  `0bf36095`, parent exactly `d61d7a40`.
- Record commit sha: `9a75dee83166280014b7b21c6213636465f38d85`
  (filled in the fill commit below).
- Fill commit sha: TBD.
