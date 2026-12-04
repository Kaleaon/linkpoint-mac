# O1 layout-model core — macOS parity spec

- **Mirror cycle:** 122 (macOS leg)
- **Date:** 2026-12-03 ~23:55 CST
- **Status:** LANDED — `Linkpoint/LayoutModel.swift` (`MacLayoutModel`,
  pure Swift, no SwiftUI/AppKit/session imports), pbxproj claim `...124`,
  vectors Part AL in `cycle74-macos-vectors.py`.
- **Source (read-only):** `PcLayoutModel.kt` at linkpoint-pc remote main
  `6347fa00` (committed 21:29:44 CST Dec 3; blob
  `6d3daf15c21227dce2fd0af92bfdc0592aeead64`, verified byte-identical
  against the API) and `SelfTest.kt` `runO1LayoutModelChecks`
  (V-O1-1..V-O1-13 + V-O1-14 count check) at the same commit (blob
  `a299461da75d48c4e6f4abe5f14043644b02982f`). Refs snapshotted in the
  Apple goal `hidden_files/c122-macos/` (`PcLayoutModel.kt`,
  `SelfTest.kt`). The local pc-seed tree has since moved on (HEAD
  `2a4d10c`, cycle-121 Windows bridge half); the O1 files themselves
  were last touched by `c755625` only, so the working-tree read is the
  O1 read.
- **No Xcode compile on this VM — Apple proof pending**, as for every
  macOS leg. Verified by the Part AL vectors (Python mirrors of the
  V-O1 goldens + Swift surface pins + balance + pbxproj pins) and the
  local OpenSim leg.

## 1. What O1 is (Windows behaviour, translated — not copied)

A pure dock / panel-registry / per-pack geometry model: immutable
state + pure functions, no UI toolkit imports. The macOS port keeps
the same shape — a pure-Swift model in `Linkpoint/LayoutModel.swift`
(no SwiftUI imports in the model; SwiftUI views read the state and
render it), so its vectors run as plain Python mirrors of the
Windows SelfTest vectors, exactly like the other macOS pure models.

macOS parameters that change the translation (DIFFERENT PARAMETERS
RULE) — decisions D122-O1-1..D122-O1-6, recorded in the file header:

- **D122-O1-1 pack domain.** The O1 geometry table covers exactly
  the six bridge packs (polished, terminal, lcars, metro, rule_rail,
  press). macOS `MacLayoutPacks` also carries `orbital` and `compact`
  as appearance packs, but the Windows `PcLayoutPacks` knows only the
  six — so, exactly as the Kotlin model's `byKey` does, a pack key
  outside the six resolves to polished for layout purposes (D-O1-10).
  Orbital/compact keep their appearance identity in the theme picker;
  distinct orbital/compact *layout* geometry is owed as a design call,
  not invented here (O-O1-1). The Android leg's O1 spec records the
  same gap as "geometry OWED" — the macOS leg agrees and does not
  invent values.
- **D122-O1-2 units.** The model is unit-agnostic; the Kotlin dp are
  macOS points at 1:1. The shell supplies the window's content size
  in points. The 1920x1080 reference viewport in the vectors is in
  points.
- **D122-O1-3 windows.** The model holds no mutable state, so each
  macOS window can hold its own `MacLayoutState` — multi-window
  resizable desktop UI, one layout state per window. A window resize
  re-runs the pure functions (narrow rule, clamp) over the same
  state; nothing in the model assumes a single window.
- **D122-O1-4 menu bar.** The macOS system menu bar sits above the
  window and is NOT modelled — the model's toolbar strip
  (`toolbarHeightDp`) is in-window chrome, as on Windows. Zen hides
  the in-window chrome; the system menu bar stays, which is platform
  behaviour, not a model difference. The Zen fraction 1.0 is measured
  over the window content area.
- **D122-O1-5 persistence.** The key schema is byte-identical to the
  Windows schema (`layout.pack.<key>.panel.<id>.*`, slot raw values
  `TOP`/`BOTTOM`/`LEFT`/`RIGHT`/`FLOATING`/`HIDDEN`/`BASE`), so a
  layout saved on one desktop shell loads on the other. The model
  only produces/consumes the `[String: String]` map — the shell owns
  the store (per-account file under Application Support, the
  established macOS persistence convention).
- **D122-O1-6 input.** Dock/panel operations are input-agnostic pure
  functions; on macOS they are driven by mouse + keyboard (drag to
  float, arrow-key focus movement, keyboard shortcuts), not touch. No
  input handling lives in the model file.

## 2. Base / Windows surface table

| Windows (`LpLayoutModel`) | macOS (`MacLayoutModel`) | Notes |
|---|---|---|
| `LpDockSlot` (TOP/BOTTOM/LEFT/RIGHT/FLOATING/HIDDEN/BASE) | `MacDockSlot: String` (same raw values) | Raw values kept so persistence is cross-platform (D122-O1-5) |
| `LpViewport` (widthPx/heightPx, <1 clamps to 1) | `MacViewport` (same) | Points on macOS (D122-O1-2) |
| `LpRect` | `MacRect` | Same fields |
| `LpViewportClass` WIDE/NARROW, breakpoint 720 | `MacViewportClass` wide/narrow, `narrowBreakpointDp` 720 | Same |
| `LpPanelDef` (32 entries) | `MacPanelDef` (32 entries) | Registry verbatim: 21 coded design screens (incl. `world_3d` 1010) + 11 codeless bridge extras |
| `LpPanelState` (open/slot/width/height/floatRect/stackIndex/minimised/prevSlot/prevFloatRect) | `MacPanelState` (same) | `prev*` nil while open |
| `LpLayoutState` (packKey/paletteKey/zen/panels/viewport) | `MacLayoutState` (same) | Default palette `ink` |
| `LpPackGeometry` (6 packs) | `MacPackGeometry` (6 packs) | Geometry numbers verbatim (§5.2); terminal `minMetadataDp` 12 |
| `MIN_UNOBSTRUCTED_FRACTION` 0.85 | `minUnobstructedFraction` 0.85 | See G-O1-2 below |
| `HEADER_STRIP_DP` 48 | `headerStripDp` 48 | |
| `MIN_WORLD_WIDTH_DP` 240 | `minWorldWidthDp` 240 | |
| `FLOAT_CASCADE_DP` 24 | `floatCascadeDp` 24 | |
| `defaultState / openPanel / closePanel / minimisePanel / unminimisePanel / movePanel / floatPanel / dockPanel / applyPack / setZen / visiblePanels` | Same names (Swift camelCase) | All return a new state; model holds no mutable state |
| `panelRect / sideStack / chromeRects / unionArea / unobstructedFraction` | Same | x-slab sweep union area, `Int64` |
| `applyNarrowRule` | Same | Cascade iterates registry order (deterministic — F122-3) |
| `validate` | Same | Same error strings (slot raw values in messages) |
| `toProperties / fromProperties` | Same | Same key schema; `fromProperties` is total by construction in Swift (F122-2) |
| `geometryFor / resolvedPackKey / resolvedPaletteKey / viewportClass / dockWidth / sideDockWidth / defaultSizeFor / clampFloatRect` | Same | `resolvedPackKey` resolves against the O1 six (D122-O1-1) |

## 3. Test vectors (V-O1-1..V-O1-13, mapped to macOS)

Reference viewport 1920x1080 points, pack `polished`, unless noted.
Part AL mirrors each vector in Python against the Swift surface
(the Windows SelfTest goldens are pinned as source text from the
fetched `SelfTest.kt`).

- **V-O1-1** default state: `validate` empty for all 6 packs;
  default-open set is `world_3d` + `chat` + `friends` + `radar`;
  measured unobstructed fraction **0.558** (toolbar 107,520 + chat
  230,400 + Friends 289,280 + Radar 289,280 = 916,480 of 2,073,600;
  the minimap sits fully inside Radar's rect and adds nothing) —
  below the 0.85 budget (G-O1-2, do NOT fix).
- **V-O1-2** unknown pack key → polished defaults (panels equal);
  unknown palette key → current palette unchanged (`ink` stays).
- **V-O1-3** close/reopen: Friends closes to HIDDEN (`prevSlot`
  LEFT), fraction rises past 0.69 (0.69–0.71), reopen restores LEFT
  at 320 points.
- **V-O1-4** move/float/dock: inventory LEFT → FLOATING (480x360 at
  100,100) → RIGHT ends at 320 points with no stale float rect.
- **V-O1-5** minimise: Friends collapses to a 48-point strip
  (fraction 0.690), un-minimise restores the 904-point height.
- **V-O1-6** persistence round-trip: non-trivial state (inventory
  open, teleport floating, friends minimised, radar closed) survives
  `toProperties`/`fromProperties` exactly; per-pack namespacing keeps
  two packs' states independent (`layout.pack.polished…` vs
  `layout.pack.lcars…`).
- **V-O1-7** fail-open: schemaVersion 99 loads whole-layout defaults;
  unknown slot/id/negative size fall back per-panel; `validate` stays
  empty; Friends slot LEFT, ghost panel dropped, Radar slot RIGHT.
- **V-O1-8** pack switch polished → lcars: chat/friends/radar stay
  open, friends re-derives to the 240-point minimum (lcars rail 76
  clamps up), chat height stays 120, nothing closes.
- **V-O1-9** Zen round-trip: Zen on → fraction 1.0 and no visible
  panel; Zen off → byte-identical pre-Zen state.
- **V-O1-10** registry completeness: 21 design screens with canonical
  codes (1010…5040), 11 bridge extras codeless, 32 entries, ids
  distinct, default slots allowed.
- **V-O1-11** reserved slots: nothing claims TOP, only chat claims
  BOTTOM, only `world_3d` claims BASE, `world_3d` has no panel rect.
- **V-O1-12** narrow viewport: 700 points reports NARROW, friends
  collapses to 240 points, radar floats inside the viewport.
- **V-O1-13** floating clamp: half-off rect (1800,900,480,360) pulls
  to (1440,720,480,360); oversize rect shrinks to the viewport.
- **V-O1-14** the whole vector set ran (count check).

## 4. Findings

- **F122-1 (G-O1-2, carried).** The spec's ≥0.85 default budget
  (D-O1-1) is not attainable with the spec's own default-open set +
  geometry: toolbar + chat alone cover 16.3%. V-O1-1 asserts the
  true measured 0.558 and records the shortfall; nothing fudges the
  geometry to reach 0.85. The budget constrains the DEFAULT layout,
  never the user (D-O1-2). Joe/design own the desktop number.
- **F122-2 (Swift total parser).** Kotlin `fromProperties` wraps the
  parser in try/catch and falls back to defaults on any exception.
  Swift has no exceptions here, so the macOS parser is total by
  construction — every lookup falls back to its default instead of
  throwing. Same observable behaviour, no catch block to mirror.
- **F122-3 (cascade determinism).** Kotlin's narrow-rule cascade
  iterates the `associate` map, which preserves registry insertion
  order. Swift dictionaries are unordered, so the macOS cascade
  iterates `registry` explicitly — same order, deterministic by
  construction. The Python mirror pins the cascade order (radar is
  the only RIGHT-dock default-open panel, so it floats first).
- **F122-4 (validate geometry check is vacuous).** `validate`'s "no
  geometry for pack" check compares `geometryFor(key).packKey`
  against `resolvedPackKey(key)` — both resolve unknown keys to
  polished, so the check can never fire, in Kotlin or in Swift.
  Kept verbatim (it documents the invariant); not "fixed".
- **F122-5 (default-closed shape).** Default-closed panels store slot
  HIDDEN with no float rect — the same shape `closePanel` produces —
  so the persistence round-trip is exact (V-O1-6). Their default
  slot lives in the def for reopening.
- **F122-6 (no view wiring yet).** The model is not wired to any
  SwiftUI view this cycle — no `LayoutView`, no app-level layout
  store, no menu entries. That is the next chunk (O-O1-2), not an
  omission: O1 is the model core only, as on Windows (the WinUI 3
  shell adopts it later; the O2 Swing adapter translates it).

## 5. Open items

- **O-O1-1:** distinct orbital/compact *layout* geometry — a design
  call, not invented here (D122-O1-1). Until design supplies values,
  both resolve to polished geometry for layout.
- **O-O1-2:** view wiring — `LayoutView` / app-level layout store /
  menu entries driving the model from mouse + keyboard, and the
  per-window state holder (D122-O1-3). The O2 visual proof (Joe's
  eye on the rendered chrome) belongs there too.
- **O-O1-3 (G-O1-2):** the 0.85 budget vs 0.558 measured default is
  Joe/design's call. No vector may be written to pass 0.85 by
  shrinking default chrome.
- **O-O1-4:** first Xcode build, Simulator/device login, renderer
  remainder (Filament world view replacing ConnectedView) — Apple
  proof pending for this leg like every macOS leg.
- **O-O1-5:** the O1 spec's §5.2 geometry values (except the lcars
  rail/gap standards contract) are reasoned defaults awaiting Joe's
  eye on his PC (O2 visual proof) — the macOS numbers are the
  Windows numbers verbatim until that proof lands.
