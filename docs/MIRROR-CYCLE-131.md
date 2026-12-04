# Mirror cycle 131 — macOS — O5 layout-pack switcher

Cycle 131, 2026-12-04 ~06:30–07:00 CST. Target: the O5 layout-pack
switcher, landed on linkpoint-pc remote main `67d11c48` (local
pc-seed `7b0b330`, tree `88ed49d5`, committed 06:05:36 CST Dec 4
2026; "switchPack + header quick-switcher + per-pack persistence
(V-O5-1..12)").

State on arrival: local HEAD `062cd0f` (tree `dfb60740` == remote
`418cf769`'s tree — the remote head re-read fresh at cycle start
via the fixed-name `heads.py`; Apple session 589 COMPLETE ~06:17
CST, so the lock did not apply). The local pc-seed HEAD has moved
past the O5 commit (`49bb0ec`, the C-O5-8 citation fix, one commit
ahead of `7b0b330`, NOT on the remote — remote pc head is still
`67d11c48`); the O5 refs were taken from `7b0b330` by object id,
and its tree `88ed49d5` matches the remote head tree exactly
(F131-2). All four O5 blobs re-verified against the remote tree
endpoint (`PcDockedWindow.kt` `90f73a8d`, `PcLayoutModel.kt`
`1c2ab172`, `SelfTest.kt` `641d3354`, `Main.kt` `8c527396` —
complete, not truncated). Refs saved in
`hidden_files/c131-macos/`. Base untouched (U-67 in flight;
Windows-loop Session 2 flag stands); no WORK-QUEUE claim.

## 1. O5 — LANDED

- `Linkpoint/LayoutModel.swift` — `fromPropertiesForPack` + the
  shared private `fromPropertiesOrDefaults` (the trunk's shape,
  D131-O5-2): the named pack's namespaced keys, never the file's
  top-level `layout.packKey`; schemaVersion > 1 yields the named
  pack's defaults. `fromProperties` itself is otherwise unchanged
  (V-O1-6/7 depend on it) except the version>1 fallback, which
  now follows the trunk (the map pack's defaults, not hardcoded
  polished — no prior vector pins the old shape).
- `Linkpoint/DockedSessionWindow.swift` — `MacDockedLayoutProperties.loadForPack`
  (named-pack load) + the merge-save in `save` (drop only
  `layout.pack.<packKey>.*`, other packs survive — D131-O5-3, the
  trunk's C-O5-7 fix); `MacDockedSessionStore.switchPack(_:paletteKey:)`
  (resolve → no-op → load target pack's stored state or defaults
  → carry session-level zen + palette → `applyPack` repair pass
  → transition) + `chromePlacementFor` / `chromePlacementForPackKey`
  (the §4.2 navChrome table as data, D131-O5-6); the docked root's
  header quick-switcher — a SwiftUI menu `Picker` beside ZEN
  (`headerControls`, D131-O5-5) listing the six layout packs,
  enabled in Zen, calling `switchPack` then the host's
  `onPackSwitch` with the landed key (geometry first, theme
  second). The ZEN button keeps its 48-point hit target and
  Ctrl+Cmd+Z, now riding in `headerControls`.
- `Linkpoint/SessionView.swift` — the root's `onPackSwitch` wired
  to the appearance store's `setLayoutKey` (D-O5-5/D-O5-10).
- `Linkpoint/LinkpointApp.swift` — the Appearance pane's onChange
  now calls `dockedLayoutStore.switchPack(settings.layoutKey,
  paletteKey: settings.paletteKey)` (D131-O5-4) instead of the
  cycle-126 `applyPack` — a Settings pick now loads the target
  pack's stored state, not a re-geometry of the current state.
  A palette-only pick no-ops the switch and only re-themes.
- `docs/O5-LAYOUT-PACK-SWITCHER-MACOS.md` (new) — parity spec:
  decisions D131-O5-1..9, the §11 corrections carried, V-O5-1..12
  in macOS form, findings F131-1..5, open items O-O5-1..7.
- No new Swift file — no pbxproj claim (`...129` still free).

## 2. Verification (actually run)

- **Part AP vectors: 39 passed, 1 failed** (the AP slice itself;
  the one failure is AP4d — the record-sha pin, which fails until
  the fill commit lands the remote sha, exactly as AO5i did in
  cycle 126). The driver also re-runs AL + AN + AO: 114 passed, 3
  failed — the two known-stale pins AL4c + AN4j, plus AO3i, newly
  stale because O5 intentionally replaces the cycle-126
  `applyPack` wiring it pins (F131-7; left untouched per the
  AL4c/AN4j precedent, new state pinned by AP3e). The AN V-O2-2
  pin was kept green by the one-line SessionView call site. The
  slice mirrors the trunk's V-O5-1..12 goldens (reusing Part AL's
  model mirror + Part AN's open-gated loader) plus the V-O5-13
  count check, the AP2x pre-O5-shape demonstration (F131-1: the
  old loader follows the file's top-level packKey and the old
  overwrite-save keeps only the last pack — the C-O5-7 bug,
  exhibited, not asserted), Swift surface pins, balance + pbxproj
  pins, docs + README pins, and the OpenSim leg. Run by range
  like the AO slice (the file's plain run stops after Parts A–J;
  the AP driver execs the preamble + `_strip_swift` + AL + AN +
  AO with their exits neutralized + AP).
- **Plain run (Parts A–J) NOT re-runnable this cycle (F131-6):**
  it fails at line 234 with `FileNotFoundError:
  /tmp/c80-ref/android/Palettes.kt` — a pre-existing missing
  `/tmp` ref, unrelated to this change (the diff touches none of
  the files the A–J parts read). Consequence: the Part C C31
  WCAG matrix (240 combinations) was not re-run; the V-O5-5
  WCAG half stands on the AP entry-point pins + the
  untouched-inputs argument.
- **Swift balance check** (the vectors file's proper scanner,
  run standalone over the touched Swift files):
  LayoutModel.swift braces/parens/brackets zero;
  DockedSessionWindow.swift zero; SessionView.swift zero;
  LinkpointApp.swift zero.
- **pbxproj referential validation:** Sources count == Swift
  files on disk (199 == 199); `...129` free.
- **OpenSim leg:** grid answering HTTP 404 on 127.0.0.1:9000.
- **No Xcode compile — Apple proof pending.** No live leg
  claimed.
- **Disk:** 52 GB free — BELOW the 55 GB floor (source-only,
  no downloads; the O5 refs came from the local pc-seed objects
  by id, not a fetch; already reported — do not re-report).

## 3. Push

- Parent: local `062cd0f` (remote `418cf769`, tree `dfb60740` ==
  local parent tree — re-read fresh immediately before pushing).
- Code commit: local `TBD`, remote `TBD` (tree `TBD` == local code
  tree; remote head + tree re-read fresh after the PATCH).
- Fill commit (records the remote sha): local `TBD`, remote `TBD`.

## Open items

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
  data and the switcher lists them with no code change; re-run
  V-O5-11.
- O-O5-5: on Joe's O-5 answer, move the store if the answer is
  %LOCALAPPDATA%-equivalent — schema unchanged, keys unchanged.
- O-O5-6: header control type is this spec's choice (a menu
  Picker beside ZEN); if Joe prefers a popup menu or a pack
  strip, swap the control, never the handler (G-O5-3).
- O-O5-7: no keyboard shortcut for pack switch in O5 (G-O5-4).
- macOS cycle-88 record `c40ef47` still stranded locally,
  recovery conditional on Joe's go-ahead (not touched here).
- The shared Apple STATE.md was NOT edited (the coordinator
  records the state; the iOS leg owns the shared file this
  cycle).
