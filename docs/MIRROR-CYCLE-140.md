# Mirror cycle 140 — macOS verification record (be19cf5b slice 3: inventory favourites + filter tabs)

Target: pc `be19cf5b` "Modernization pass 2: O7-a slice 1
(TOGGLE_HUD rename + alias, atomic layout save, saved viewport),
chat modernisation (@mentions, group snooze, torn-off IM),
inventory favourites + filter tabs, minimap range rings + camera
wedge, adaptive quality (DeltaFPS), whole-UI font scaling, O4 panel
migrations + PANELS launcher" (local twin `c257520` in
`~/workspace/linkpoint-repos-work/pc-seed`; 13 files, +1169/−40,
a 7-feature bundle). **This leg mirrors ONLY the inventory
favourites + filter tabs slice named third** — O7-a slice 1
landed in cycle 138, chat modernisation in cycle 139, and
minimap, adaptive quality, font scaling, and O4 panels are
queued for later cycles and are NOT folded in here (see "NOT
landed" below).
Spec: `docs/INVENTORY-FAVOURITES-FILTER-TABS-MACOS.md`.

## Remote verification (fresh reads, 2026-12-04 ~14:36–15:00 CST)

- macOS remote head at cycle start: `d842b86b` (cycle-139 fill),
  tree `a5134a9d` == local HEAD `5b5dc95` tree — exact match, no
  drift. Re-read fresh immediately before pushing (see below).
- Lock: Apple session 605 complete ~13:18 CST — clear. No loop
  session in flight in the mac-seed tree (working tree clean
  except the 8 pre-existing untracked old
  `docs/MIRROR-CYCLE-*.md` files, left exactly as they are, not
  this cycle's to push). Base-seed untouched (U-67 in flight,
  Windows-loop Session 2 flag blocks base-seed ops). Disk 65 GB
  free — above the 55 GB floor. OpenSim up (HTTP 404 probe).
- The stranded macOS cycle-88 record commit `c40ef47` is still
  NOT pushed and NOT re-reported as new — same standing flag,
  Joe's go-ahead owed.

## What landed (macOS parameters throughout)

Code push sha: `be7ca5142f3ca1b8200dc40f4dd780145102b074`
Local commit: `b027729431093497991980a0c5b093f540197977`
Parent: `d842b86b` (re-read fresh before pushing)
Tree: `8d518b883afc34eed39d9bbef39df177d4683043` (remote tree == local tree — verified after the PATCH)

Files (4):

- `Linkpoint/MacInventory.swift` — `material = 57`
  (`LLAssetType AT_MATERIAL`) + "Material" label;
  `MacInventoryState.subtreeHasItem` (cycle-safe subtree walk);
  `MacInventoryFilterTab` (all 8 tabs, the pc's verbatim
  labels incl. "★ Favourites"); `macInventoryItemMatchesTab`
  (the pc's verbatim family table: TEXTURES 0/57, OBJECTS 6/49,
  WEARABLES 5/13, MEDIA 1/20/21, SCRIPTS 10, OTHER =
  complement); `MacInventoryFavourites` (serialize / parse /
  toggle / fileURL / fail-open load / atomic save under
  `~/Library/Application Support/Linkpoint/`, byte-compatible
  with the pc's serial form); `MacInventoryActionLogic.filterVisibleEntriesByTab`
  (items filtered by the keep rule, folders surviving only when
  their subtree holds a kept item — the pc's tree rule,
  flattened; ALL returns the entries untouched).
- `Linkpoint/MacInventoryView.swift` — `filterTab` +
  `favouriteIds` state (loaded once at view creation, saved on
  every toggle); segmented tab picker under the search field
  (the macOS translation of the pc's toggle-button row —
  keyboard navigable, arrow keys move between segments); tab
  filter composed after the text query in `visible` (the pc's
  composition order); "★ " prefix on favourited rows;
  "Add to / Remove from Favourites" row in the item's action
  menu / context menu; tab-aware empty-state text.
- `docs/INVENTORY-FAVOURITES-FILTER-TABS-MACOS.md` (new) —
  parity spec (F140.1–F140.6, D140-1–D140-10, V-INV-1..8,
  no base surface, open items, scope guard).
- `README.md` — cycle-140 status paragraph.

## Verification

Vectors R49 in the fixed Apple `vectors.py` (no per-cycle
script file — the fixed-name rule): **15/0/0 tree-mode**
(2 trunk pins re-read from pc `c257520` + 5 logic goldens
+ 1 subtree-loop golden + logic pins + view pins + 2 balance
scans + spec + scope guard + meta-check). First run ALL
PASS. Record-tree `--landed` (R49L) run after the fill
push — see the run log.

- OpenSim probe: HTTP 404 (grid listening).
- No Xcode compile — Apple proof pending (O140-1).
- No live session yet — no live favourites round-trip or tab
  observation in a connected session is claimed (O140-2).

## Push verification (fill after push)

- Remote head re-read immediately before pushing:
  `d842b86b7b239c59fe805dbe4a6d5bc927271c9d`, tree
  `a5134a9d2ac0f85b5c9ef5cd2e3f3f21cf06e0ea` == local parent tree
  — gate held, no race.
- Remote commit `be7ca5142f3ca1b8200dc40f4dd780145102b074` created via the Git Database API
  (4 blobs, tree `8d518b88` == local tree, verified by the
  script before committing); ref-create 422 expected (branch
  exists), then PATCH 200.
- Remote head after PATCH re-verified: `be7ca514`, tree
  `8d518b88`, parent exactly `d842b86b`.
- Record commit sha: `7eae82d58e86df177a9f2625d0bb605ad9a90957`
  (filled in the fill commit below).
- Fill commit sha: TBD.
