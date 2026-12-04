# Inventory favourites + filter tabs — macOS parity spec (mirror cycle 140)

Target: pc `be19cf5b` "Modernization pass 2" (local twin
`c257520` in `~/workspace/linkpoint-repos-work/pc-seed`; 13
files, +1169/−40, a 7-feature bundle). **This leg mirrors ONLY
the inventory favourites + filter tabs slice named third**
(`app/src/main/kotlin/app/linkpoint/pc/Inventory.kt`, +125/−40
in that file) — O7-a slice 1 landed in cycle 138, chat
modernisation in cycle 139, and minimap, adaptive quality,
font scaling, and O4 panels are queued for later cycles and
are NOT folded in here (see "NOT landed" below).

Sources: Firestorm's custom filter tabs + the official
viewer's Favourites, as the pc slice combines them in one
row; the pc's `SelfTest.runPass2Checks` inventory vectors
(V-P2, in `SelfTest.kt`).

## Findings

- F140.1 — The pc slice adds, in `Inventory.kt`:
  `PcInventoryFilterTab` (ALL, FAVOURITES, TEXTURES, OBJECTS,
  WEARABLES, MEDIA, SCRIPTS, OTHER — labels "All",
  "★ Favourites", "Textures", "Objects", "Wearables",
  "Sound & Anim", "Scripts", "Other"); `inventoryItemMatchesTab`
  (ALL always true; FAVOURITES handled by the caller; TEXTURES
  = asset types 0/57; OBJECTS = 6/49; WEARABLES = 5/13; MEDIA
  = 1/20/21; SCRIPTS = 10; OTHER = everything else);
  `filterInventoryTreeByTab` (ALL returns the tree untouched;
  otherwise keeps matching items — and, for FAVOURITES, only
  ids in the favourites set — with folders surviving only on a
  kept item's path); `PcInventoryFavourites` (serialize /
  parse / toggle / file / load / save — one UUID per line
  under `# linkpoint-inventory-favourites v1`, fail-open load,
  atomic save via `AtomicFiles`); panel wiring (a
  `filterTab` + `favouriteIds` state, a "★ Favourite" button,
  a row of toggle buttons under the search row, "★ " prefixed
  on favourited rows, tab filtering composed after the text
  query in `rebuildTree`).
- F140.2 — The pc's SelfTest vectors for the slice (V-P2):
  type tabs keep their family only, the favourites tab keeps
  starred items and their folder path, ALL returns the tree
  untouched; toggle adds/removes, serialize/parse round-trips,
  junk lines are skipped.
- F140.3 — Asset type 57 is `AT_MATERIAL` (the PBR material
  asset, `LLAssetType`). The mac shell's `MacInventoryAssetType`
  had no 57 constant and no label for it (it rendered
  "Item (57)").
- F140.4 — The mac shell has no filter-tab or favourites
  surface yet: `MacInventoryView` has a search field and the
  folder/item lists, and `MacInventoryActionLogic` resolves
  visible entries from the text query only.
- F140.5 — macOS per-install file precedent: controller
  mappings and AO sets live under
  `~/Library/Application Support/Linkpoint/<area>/…`
  (`AccessibilityRemap.swift`, `AnimationOverride.swift`).
  The pc writes its favourites file beside `user.dir`; the
  macOS translation is Application Support, not the working
  directory.
- F140.6 — No base surface is involved: favourites are
  bridge-local by design (the pc's own comment — a viewer
  convenience, not grid state), and the tab filter is pure
  tree/list logic. Base-seed untouched this cycle (U-67 in
  flight; the Windows-loop Session 2 flag blocks base-seed
  ops).

## Decisions

- D140-1 — The asset-family table is verbatim from the pc
  slice (`inventoryItemMatchesTab`): TEXTURES 0/57, OBJECTS
  6/49, WEARABLES 5/13, MEDIA 1/20/21, SCRIPTS 10, OTHER =
  the complement. No family is re-decided on macOS.
- D140-2 — Tab labels are verbatim from the pc slice,
  including the "★ " in "★ Favourites" — the star is part of
  the label on every platform.
- D140-3 — The tab filter is a pure function over the shell's
  flat folder + item lists
  (`MacInventoryActionLogic.filterVisibleEntriesByTab`), not a
  tree rebuild: items are filtered by the keep rule, and a
  folder survives only when its subtree holds a kept item
  (`MacInventoryState.subtreeHasItem`) — the pc's "folders
  survive only on a kept item's path" rule, flattened.
  ALL returns the entries untouched, exactly as the pc's
  early return does.
- D140-4 — Composition order is the pc's: the text query
  runs first (`resolveVisibleEntries`), the tab filter second
  (the view composes them in that order).
- D140-5 — The tab row is a segmented `Picker` under the
  search field — the macOS translation of the pc's row of
  toggle buttons, not a copy: keyboard navigable, arrow keys
  move between segments, and it sits in the normal tab order.
- D140-6 — Starring is a row in the item's action menu /
  context menu ("Add to Favourites" / "Remove from
  Favourites"), not the pc's bottom "★ Favourite" button —
  macOS has no bottom action bar in this window. The star
  appears on the row immediately ("★ " prefix, the pc's cell
  renderer rule); no separate status line is added.
- D140-7 — Favourites persist per install under
  `~/Library/Application Support/Linkpoint/linkpoint-inventory-favourites.txt`
  (the macOS convention, D140-5's precedent), in the pc's
  byte-compatible serial form (header + one UUID per line,
  sorted) so a resident switching platforms keeps their stars.
  Load is fail-open; save is atomic (`.atomic` write after
  creating the folder) and returns a Bool the view ignores —
  the in-memory set stays authoritative.
- D140-8 — Favourites are keyed by canonical UUID string
  (the shell's id form everywhere else); the parse step drops
  any line that is not a UUID — the pc's `Uuid.parse`
  junk-line rule, via `UUID(uuidString:)`.
- D140-9 — Asset type 57 gains a `MacInventoryAssetType.material`
  constant and a "Material" label (`LLAssetType AT_MATERIAL`)
  so items in the Textures tab render a real name instead of
  "Item (57)". This is the official viewer name, not an
  invented label.
- D140-10 — The Favourites empty state explains itself ("No
  favourites yet — star items from their action menu.") and
  the type-tab empty state names the tab, instead of
  reporting "this folder is empty" under a filter that hid
  everything.

## Base surface (read-only, no base write)

None. Favourites are bridge-local and the tab filter is pure
shell logic; nothing in linkpoint-base commonMain is read,
written, or needed. The base's `InventoryState` /
`InventoryFolder` / `InventoryItem` shapes are unchanged,
and no new base follow-up is filed.

## Files

- `Linkpoint/MacInventory.swift` — `material = 57` constant
  + "Material" label; `MacInventoryState.subtreeHasItem`;
  `MacInventoryFilterTab` (all 8 tabs, verbatim labels);
  `macInventoryItemMatchesTab` (verbatim family table);
  `MacInventoryFavourites` (serialize / parse / toggle /
  fileURL / load / atomic save); `MacInventoryActionLogic.filterVisibleEntriesByTab`.
- `Linkpoint/MacInventoryView.swift` — `filterTab` +
  `favouriteIds` state (loaded once, saved on toggle);
  segmented tab picker under search; tab filter composed
  after the text query; "★ " prefix on favourited rows;
  "Add to / Remove from Favourites" menu row; tab-aware
  empty-state text.
- `docs/INVENTORY-FAVOURITES-FILTER-TABS-MACOS.md` (this file).
- `README.md` — cycle-140 status paragraph.

## Vectors (V-INV-1..8)

- V-INV-1 — Type tabs keep their family only (pc V-P2
  re-expressed: TEXTURES keeps a texture + a material and
  drops an object and a script; SCRIPTS keeps only the
  script; OBJECTS keeps object + mesh; WEARABLES keeps
  clothing + body part; MEDIA keeps sound + animation +
  gesture; OTHER keeps landmark + notecard and drops every
  listed family).
- V-INV-2 — Favourites tab keeps starred items only, and
  folders survive only on a kept item's path (pc V-P2:
  starred object kept, unstarred texture dropped, the
  Objects folder kept, an unrelated folder dropped; ALL
  returns the entries untouched).
- V-INV-3 — Composition: the tab filter applies after the
  text query (a texture named "Chair" is dropped by the
  SCRIPTS tab even though the query matched it; a script
  survives both).
- V-INV-4 — Favourites toggle adds/removes; serialize/parse
  round-trips; junk lines (blank, `#` comment, "not a uuid")
  are skipped; the serial form starts with the v1 header and
  is sorted.
- V-INV-5 — `subtreeHasItem` finds kept items in nested
  subfolders and returns false for an empty subtree; the
  walk is cycle-safe (a folder whose parent chain loops
  terminates).
- V-INV-6 — View wiring: segmented picker with all eight
  labels; the favourite menu row with both wordings; the
  "★ " row prefix; the tab-aware empty states; the tab
  filter composed after `resolveVisibleEntries` in `visible`.
- V-INV-7 — Scope guard: no other pc-bundle slice is in
  this leg (no minimap / adaptive-quality / font-scale / O4
  / O7-a / chat-modernisation symbols in the touched files).
- V-INV-8 — Spec + balance: this doc carries D140-1..D140-10
  and V-INV-1..8; both touched Swift files balance.

## Verification

- Vectors R49 in the fixed Apple `vectors.py` (no per-cycle
  script file — the fixed-name rule): tree-mode run before
  the push, `--landed` (R49L) run after the fill push — see
  the run log in `docs/MIRROR-CYCLE-140.md`.
- OpenSim probe: HTTP 404 (grid listening).
- No Xcode compile — Apple proof pending (O140-1).
- No live session yet — no live favourites round-trip or
  tab observation in a connected session is claimed (O140-2).

## Open items

- O140-1 — First Xcode build (the tab picker, menu row, and
  favourites file path compile-check on macOS; no Swift
  toolchain exists on this VM).
- O140-2 — Live leg: star an item in a connected session,
  quit, relaunch, confirm the star and the Favourites tab
  survive; confirm each type tab against a real inventory.
- O140-3 — The favourites file is per install, not per
  account: two residents on one install share one stars
  file. That is the pc's behaviour too (per-install file);
  per-account favourites would be a follow-up if Joe wants
  it, not a correction of this cycle.

## NOT landed (scope guard)

NOT folded in: O7-a slice 1 (cycle 138), chat modernisation
(cycle 139), minimap range rings + camera wedge, adaptive
quality (DeltaFPS), whole-UI font scaling, O4 panel
migrations + PANELS launcher — all queued for later cycles.
No other pc-bundle slice is in this leg. The stranded macOS
cycle-88 record commit `c40ef47` is still NOT pushed and NOT
re-reported as new — same standing flag, Joe's go-ahead owed.
