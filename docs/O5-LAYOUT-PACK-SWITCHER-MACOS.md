# O5 layout-pack switcher — macOS

Mirror cycle 131, 2026-12-04. Target: the O5 layout-pack switcher,
landed on linkpoint-pc remote main `67d11c48` (local pc-seed
`7b0b330`, tree `88ed49d5`, committed 06:05:36 CST Dec 4 2026;
"switchPack + header quick-switcher + per-pack persistence
(V-O5-1..12)"). Spec:
`~/workspace/goals/linkpoint-viewer-for-windows-continual-development/hidden_files/o5-layout-pack-switcher-spec.md`
(§0 D-O5-1..13, §3 switch sequence, §9 V-O5-1..12, §11 C-O5-1..8).
Trunk refs in the Apple goal
`hidden_files/c131-macos/` (`PcDockedWindow.kt` /
`PcLayoutModel.kt` / `SelfTest.kt` / `Main.kt` at `67d11c48`,
blobs `90f73a8d` / `1c2ab172` / `641d3354` / `8c527396` —
verified against the remote tree `88ed49d5` via the git tree
endpoint, complete, not truncated).

## 0. What O5 is on macOS — and what it is not

Cycle 126 already landed O-O2-3 pack-switch re-geometry on macOS
(`MacLayoutModel.applyPack` + the Settings Appearance pane's
onChange wiring it). The O5 piece is the switch entry point +
quick-switcher + per-pack persistence **over** that model — it
does not duplicate O-O2-3. Concretely, O5 on macOS is:

1. `MacDockedSessionStore.switchPack(_:paletteKey:)` — resolve,
   no-op on the current pack, load the TARGET pack's stored state
   (or its defaults on first use), carry session-level zen +
   palette across, the `applyPack` repair pass, transition.
2. `MacLayoutModel.fromPropertiesForPack` — the named-pack loader
   (the trunk's C-O5-7 fix).
3. The merge-save in `MacDockedLayoutProperties.save` — per-pack
   memory in the one layout file.
4. The header quick-switcher: a SwiftUI menu `Picker` beside ZEN
   in the docked root + the Settings onChange now calling
   `switchPack` (load-or-default) instead of `applyPack`
   (re-geometry of the current state).
5. `chromePlacementFor` — the §4.2 `navChrome` table as data.

No base-seed touch (U-67 in flight; the Windows-loop Session 2
flag stands). No WORK-QUEUE claim (no base work). No new Swift
file — everything lands in the three existing files, so no
pbxproj claim. No Xcode compile on this VM — Apple proof pending.

## 1. Decisions (D131-O5-1 … D131-O5-9)

- **D131-O5-1 — build on O-O2-3, do not duplicate it.** The
  re-geometry primitive (`MacLayoutModel.applyPack`: open panels
  stay open, floating rects re-clamp, dock sizes re-derive) and
  the dock-width table already landed in cycle 126. O5 adds the
  user-facing switch on top: the entry point, the two switcher
  surfaces, and the per-pack memory that makes the switch load a
  different state per pack. `applyPack` stays the primitive —
  the switch's step-4 repair pass and the startup repair — never
  the switch itself.
- **D131-O5-2 — `fromPropertiesForPack` mirrors the trunk's
  shape exactly.** `fromProperties` /
  `fromPropertiesForPack` split over a shared private
  `fromPropertiesOrDefaults(map, viewport, currentPaletteKey,
  packKeyOverride:)` — the trunk's `PcLayoutModel` shape at
  `67d11c48`. The forced pack resolves first, so the schemaVersion
  > 1 fallback is that pack's defaults (not polished's). The
  unforced path follows the trunk too: a version-99 map now yields
  the map pack's defaults, where the pre-O5 code hardcoded
  polished — no prior vector pins the old shape, and the trunk's
  V-O5-12 pins the named-pack form. `fromProperties` itself is
  otherwise unchanged (V-O1-6/7 depend on it).
- **D131-O5-3 — per-pack memory is the merge-save + the named
  loader (the trunk's C-O5-7, found on macOS too).** As written
  before this cycle, `MacDockedLayoutProperties.load` read the
  file's top-level `layout.packKey` (via `fromProperties`) and
  `save` overwrote the whole file with one pack's keys — a switch
  into lcars would have loaded polished's stored panels, and the
  first switch would have destroyed every other pack's stored
  state. Fixed the trunk's way: `loadForPack` loads the NAMED
  pack's namespaced keys (never reads `layout.packKey` from the
  map), and `save` merges — it drops only
  `layout.pack.<packKey>.*` keys and adds the new pack's, so other
  packs survive. A file that fails to parse starts from an empty
  map (fail-open, O1 D-O1-9). One file per account
  (`layout.properties` under Application Support/Linkpoint/Layout/
  `<account>/`) — not one file per pack; the trunk keeps one file
  too, and the macOS store is per-account already.
- **D131-O5-4 — the Settings onChange calls `switchPack`, not
  `applyPack`.** A Settings pick now loads the target pack's
  stored state (D-O5-3) or its defaults on first use (D-O5-4) —
  the cycle-126 wiring re-geometrised the CURRENT pack's state,
  which is the wrong operation for a switch (C-O5-1's
  disambiguation). The palette passes through (`paletteKey:
  settings.paletteKey`); a palette-only pick no-ops the switch
  (the key is unchanged) and only re-themes. `applyPack` stays
  callable for the repair path — it is not deleted.
- **D131-O5-5 — the quick-switcher is a SwiftUI menu Picker
  beside ZEN (the macOS translation of the trunk's header
  JComboBox).** It lives in the docked root's header row
  (`headerControls`: Picker + ZEN button, top-right, 48-point
  bar) — docked mode only, because this view IS the docked root.
  It lists the six layout packs (`MacLayoutModel.packKeys`, the
  ones with geometry records); orbital/compact are appearance
  packs, not layout packs (D122-O1-1), and keep their identity in
  the Settings pane. It stays enabled in Zen (D-O5-9). Its
  selection binds to `store.state.packKey`; on pick it calls
  `store.switchPack` and then the host's `onPackSwitch` with the
  landed key (geometry first, theme second, D-O5-10) — the host
  is SessionView, which passes the appearance store's
  `setLayoutKey`, so the two switcher surfaces stay in sync
  (D-O5-5). The root takes `onPackSwitch` as a defaulted-nil
  closure, so it stays standalone without a host.
- **D131-O5-6 — `chromePlacementFor` is the §4.2 table as data.**
  `MacDockedSessionStore.chromePlacementFor(_ pack:
  MacLayoutPack) -> MacNavChrome` returns `pack.navChrome` (plus
  a `chromePlacementForPackKey` convenience that resolves unknown
  keys to polished first). The six bridge packs map to exactly
  the trunk's six placements (polished BOTTOM_DOCK, terminal
  BOTTOM_TERMINAL, lcars LCARS_SPLIT_FRAME, metro TOP_PIVOT,
  rule_rail LEFT_RAIL, press BOTTOM_EDITORIAL); orbital maps to
  ORBITAL_HUD and compact to COMPACT_DOCK (the macOS catalogue's
  two extra packs, D122-O1-1's appearance identity carried into
  chrome). No movable toolbar component exists on macOS either —
  the header row is frame chrome (D-O5-8) and the chat bar is a
  panel — so the component move waits on a toolbar component
  existing (the trunk's C-O5-5 carries verbatim).
- **D131-O5-7 — Zen and palette are session-level, carried
  across (D-O5-7, D-O5-9).** `switchPack` takes an optional
  `paletteKey`: the Settings pane passes the live palette, the
  quick-switcher passes nil and the state's palette carries. The
  loaded state's zen is overwritten with the live zen before the
  transition — a switch in Zen stays in Zen, and the stored
  palette never clobbers the live one.
- **D131-O5-8 — the step-4 repair pass is kept, as a no-op by
  construction (the trunk's C-O5-8).** The forced loader already
  returns the requested pack's state with clamped rects and the
  root reads live `geometryFor()`, so there is nothing for the
  repair pass to repair. The `applyPack` call is kept to pin the
  sequence, so a future geometry-record change that needs a
  repair pass has its hook.
- **D131-O5-9 — no dockedWindow-null branch on macOS (the
  trunk's §3.2, translated).** The trunk's Settings handler
  branches on `dockedWindow != null` (tabbed = theme-only). On
  macOS the docked store is app-lifetime — it exists whether or
  not the flag shows the root — so the Settings onChange always
  calls `switchPack`: the switch always lands in the STORED
  state, and the visible root (when shown) re-renders from it.
  With the flag off this is the trunk's pre-selection path: a
  pack picked in the tabbed window is the pack the next docked
  session opens in. The theme half alone (appearance
  `setLayoutKey` with no store switch) never touches the layout
  state — the two stores are independent.

## 2. Corrections carried (from the O5 spec §11)

- **C-O5-4 — V-O5-3's "320 → 76" is wrong: the true
  re-derivation is 320 → 240.** Already in the macOS model
  (`sideDockWidth` clamps the 76-point lcars rail up to the
  240-point minimum); the AP vector asserts 240.
- **C-O5-6 — V-O5-8's "shrinks to sideDockMaxWidthDp" is wrong:
  no such rule exists.** Floating rects clamp to the VIEWPORT
  only (`clampFloatRect`, O1 V-O1-13); the AP vector asserts the
  viewport clamp on the switch path.
- **C-O5-5 — §4.2 navChrome re-homing has no movable component.**
  Implemented as placement data + the V-O5-11 vector (D131-O5-6);
  the component move waits on a toolbar component existing.
- **C-O5-7 — the §1 persistence claim was wrong, found at
  implementation on the trunk and confirmed on macOS.** Fixed
  here (D131-O5-3): `fromPropertiesForPack` + the merge-save.
- **C-O5-8 — the §3 step-4 repair pass is a no-op by
  construction.** Kept as the pinned call (D131-O5-8).
- **C-O5-1 — `applyPack` vs the user-facing switch are different
  operations.** Resolved by D131-O5-1/D131-O5-4: the switcher is
  load-or-default; `applyPack` is the re-geometry primitive.

## 3. Vectors (V-O5-1 … V-O5-12, macOS forms)

The Part AP slice in the Apple goal
`hidden_files/cycle74-macos-vectors.py` mirrors the trunk's
`runO5LayoutPackSwitchChecks` goldens against the macOS model +
store mirror (reusing Part AL's `_al_*` mirror and Part AN's
`_an_from_props` open gate). The trunk's SelfTest vectors run
without a window (pure functions + the headless adapter); the
macOS vectors run the same way (pure model + the store mirror —
no AppKit, no SwiftUI). The two call-site halves the host owns
(the Settings handler, the header Picker) are asserted as Swift
surface pins — the live-window proof is the Joe-run (O5-e).

- **V-O5-1** Switch loads the target pack's stored state: state A
  (polished, Friends open LEFT + Inventory open RIGHT) and state B
  (lcars, Friends closed + Map open RIGHT) persist per pack via
  the merge-save; switch A→B yields exactly B's open set; switch
  back yields exactly A's. (D-O5-3; the core switcher vector.)
- **V-O5-2** First use is defaults: no stored state for metro →
  switch yields `defaultState("metro", viewport)` exactly.
- **V-O5-3** `applyPack` preserves the open set on the switch path
  (V-O1-8, referenced not duplicated): open panels stay open
  across polished → lcars; side-dock widths re-derive (320 →
  240, C-O5-4); BOTTOM height re-derives (120 → 120 lcars chat
  bar; assert the value, not the sameness).
- **V-O5-4** Unknown key → polished, no throw;
  `resolvedPackKey("nope") == "polished"`; a switch to "nope"
  lands on polished defaults and validates empty.
- **V-O5-5** Palette unchanged across switch: `paletteKey`
  identical before/after for every ordered pack pair (6 × 5,
  model level). The WCAG half stands on Part C's C31 matrix
  (30 palettes × 8 layouts = 240 combinations, all passing the
  4.5:1 text / 3.0:1 chrome floors through
  `MacThemeBuilder.build` + `MacColorContrast` at its last run —
  not re-run this cycle, F131-6; no input file changed); the AP
  slice pins the builder + contrast entry points exist with the
  floors.
- **V-O5-6** Zen composition: Zen on + switch polished → lcars →
  `zen == true`, stored pack is lcars, `visiblePanels` empty; Zen
  off → the lcars geometry shows and the pre-Zen lcars state is
  byte-identical to the stored one.
- **V-O5-7** Persistence round-trip across two switches: A → B →
  A restores A's stored state byte-identical (merged file +
  merged map; namespaced keys do not collide).
- **V-O5-8** Floating re-clamp: a stored lcars teleport rect half
  off-viewport pulls fully inside on switch ((1800,900,600,400)
  → (1320,680,600,400)); an oversize rect shrinks to the viewport
  ((-100,-50,2500,1400) → (0,0,1920,1080)). No side-dock
  max-width shrink (C-O5-6).
- **V-O5-9** Narrow viewport switch: 700-point viewport, switch
  into lcars → side docks at the 240-point minimum, radar
  FLOATING, nothing clipped (O1 V-O1-12 rule, asserted on the
  switch path).
- **V-O5-10** Tabbed-window switch is theme-only: applying a new
  pack's theme with no store switch changes the appearance
  layoutKey and persists it, and leaves a live docked store's
  layout state untouched (the two stores are independent,
  D131-O5-9); the Settings handler's `switchPack` call is pinned
  as a surface check.
- **V-O5-11** `navChrome` table completeness: every pack in the
  macOS catalogue maps to a defined chrome placement; the six
  bridge packs map to exactly the trunk's six placements; metro
  → TOP_PIVOT; the mapping reads `navChrome` data, not the pack
  key (a synthetic pack record with TOP_PIVOT lands in the top
  strip).
- **V-O5-12** Corrupt target-pack state fails open: stored map
  with unknown ids, unknown slots, negative sizes, `schemaVersion`
  99 → switch loads `defaultState(target)` without throwing and
  yields a valid state (`validate` empty).

## 4. Findings

- **F131-1 — the C-O5-7 bug existed on macOS verbatim.** The
  pre-O5 `load` read the file's top-level packKey and `save`
  overwrote the file with one pack — per-pack memory (D-O5-3)
  did not exist on macOS either. Fixed the trunk's way
  (D131-O5-3); the AP slice's AP2x check demonstrates the old
  shape failing in the mirror (the old loader follows the file's
  top-level packKey; the old overwrite-save keeps only the last
  pack), and V-O5-1/V-O5-7 pass under the new shape.
- **F131-2 — local pc-seed has moved past the O5 commit.** At
  cycle start the local pc-seed HEAD is `49bb0ec` ("O5: correct
  C-O5-4 citation to C-O5-8"), one commit ahead of the O5 commit
  `7b0b330` and NOT on the remote (remote pc head is still
  `67d11c48`). The O5 refs were taken from `7b0b330` by object id
  (`git show 7b0b330:<path>`), and its tree `88ed49d5` matches
  the remote head tree exactly. The `49bb0ec` citation fix is
  the Windows loop's; it changes one comment and no O5 behaviour.
- **F131-3 — the Settings onChange has no dockedWindow-null
  branch on macOS (D131-O5-9).** The store is app-lifetime, so a
  Settings pick always switches the stored state. With the flag
  off this is the trunk's pre-selection path, not a bug.
- **F131-4 — the quick-switcher lists 6 packs, the Settings pane
  8.** The docked Picker lists the layout packs (geometry
  holders); orbital/compact keep their appearance identity in
  Settings. Picking orbital in Settings resolves to polished
  layout (D122-O1-1) — unchanged cycle-126 behaviour, now with
  per-pack memory behind it.
- **F131-5 — Disk 52 GB free, BELOW the 55 GB floor.** Source-only
  work; no downloads (the O5 refs came from the local pc-seed
  objects by id, not a fetch). Already reported once — do not
  re-report.

- **F131-6 — the vectors file's plain run is broken by a missing
  pre-existing `/tmp` ref.** Running `cycle74-macos-vectors.py`
  directly (Parts A–J) fails at line 234 with
  `FileNotFoundError: /tmp/c80-ref/android/Palettes.kt` — the
  Android palette ref did not survive in `/tmp`. Pre-existing,
  unrelated to this change (no file the A–J parts read was
  touched — the diff is LayoutModel / DockedSessionWindow /
  SessionView / LinkpointApp + docs + README only), and not fixed
  here (disk is below the floor; no downloads). Consequence: the
  Part C C31 WCAG matrix (30 palettes × 8 layouts = 240
  combinations) was not re-run this cycle; the V-O5-5 WCAG half
  stands on the AP entry-point pins + the untouched-inputs
  argument. The AP driver (preamble + AL + AN + AO + AP) does
  not need the `/tmp` ref and runs clean.
- **F131-7 — AO3i is now stale, by O5's intentional change.**
  The cycle-126 AO3i pin asserts
  `dockedLayoutStore.applyPack(settings.layoutKey)` in
  LinkpointApp.swift — O5 replaces that call with `switchPack`
  (D131-O5-4). Left untouched, per the AL4c/AN4j precedent for
  pins a later cycle legitimately consumes; the new state is
  pinned by AP3e. The AN V-O2-2 pin was kept green by keeping
  the SessionView root call on one line (the pin matches the
  call-site text, not the wiring).

## 5. Open items

- O-O5-1: first Xcode build (module name, export shapes, the
  Picker's `.menu` style + the `Binding(get:set:)` switchPack
  call inside the docked root, `onPackSwitch` closure capture of
  the environment object in SessionView).
- O-O5-2: live leg (Joe-run O5-e: switch through all six packs
  in the docked window; Friends/Radar/Chat keep their open state
  per pack; switch twice A→B→A and confirm the layout returns;
  Zen on + switch + Zen off; light palette + lcars; narrow
  window + switch into lcars).
- O-O5-3: the `navChrome` component move (O5-d) waits on a
  toolbar component existing — placement is data only (C-O5-5).
- O-O5-4: on Joe's O-1 answer, the three gated packs arrive as
  data (pack record + geometry + navChrome) and the switcher
  lists them with no code change (D-O5-1); re-run V-O5-11.
- O-O5-5: on Joe's O-5 answer, move the store if the answer is
  %LOCALAPPDATA%-equivalent — schema unchanged, keys unchanged.
- O-O5-6: header control type is this spec's choice (a menu
  Picker beside ZEN, the macOS translation of the trunk's
  JComboBox); if Joe prefers a popup menu or a pack strip, swap
  the control, never the handler (G-O5-3).
- O-O5-7: no keyboard shortcut for pack switch in O5 (G-O5-4);
  a shortcut is O7 polish if Joe asks.
- macOS cycle-88 record `c40ef47` still stranded locally,
  recovery conditional on Joe's go-ahead (not touched here).
