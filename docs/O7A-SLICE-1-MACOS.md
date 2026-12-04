# O7-a slice 1 — macOS parity spec (mirror cycle 138)

Target: pc `be19cf5b` "Modernization pass 2: O7-a slice 1
(TOGGLE_HUD rename + alias, atomic layout save, saved viewport),
chat modernisation (@mentions, group snooze, torn-off IM),
inventory favourites + filter tabs, minimap range rings + camera
wedge, adaptive quality (DeltaFPS), whole-UI font scaling, O4 panel
migrations + PANELS launcher" (local twin `c257520` in
`~/workspace/linkpoint-repos-work/pc-seed`; 13 files, +1169/−40,
a 7-feature bundle). **This leg mirrors ONLY the O7-a slice 1
named first** — the other six bundle slices (chat modernisation,
inventory favourites, minimap, adaptive quality, font scaling,
O4 panels) are queued for later cycles and are NOT folded in
here. The `mute_list` FLOATING default and the
`adaptiveQualityEnabled` flag in the same pc commit belong to
those slices, not this one.

Slice-1 source (all read from local twin `c257520`):

| Piece | Trunk file:line (pc `c257520`) |
|---|---|
| Rename `TOGGLE_ZEN_HUD` → `TOGGLE_HUD` | `WorldInput.kt:175`, `GamepadMapping.kt:200/223/436` |
| Alias `resolveWorldAction` | `WorldInput.kt:416-422`, applied `:452/:456` |
| Keyboard chord Ctrl+Alt+H, gamepad SELECT 109 | `WorldInput.kt:372/408` |
| Saved viewport keys | `PcLayoutModel.kt:829-830` (`layout.viewportWidthDp/HeightDp`) |
| Load against saved viewport | `PcDockedWindow.kt:711-728` |
| Atomic save | `PcDockedWindow.kt:749-758` (`AtomicFiles.write`) |
| Vectors | `SelfTest.kt:17805-17906` (`runO7ZenPersistenceChecks`, V-O7-7/8/11/12) |
| Dispatch | `Main.kt:4769` (`TOGGLE_HUD ->`) |

## Findings

- F138.1 — The macOS action already existed as
  `MacWorldAction.toggleZenHud = "TOGGLE_ZEN_HUD"`
  (`GamepadMapping.swift:392` pre-change): label "Hide / Show HUD",
  short label "Hide HUD", category Interface, both gamepad presets
  bind it to `.buttonOptions` (the trunk's SELECT). The keyboard
  chord lives on the in-window ZEN button (Ctrl+Cmd+Z,
  `DockedSessionWindow.swift:1315`), not in a `k.` config file —
  macOS has no `PcInputConfig` keyboard-chord table (the remap
  editor is avatar-mode labels, `AccessibilityRemap.swift`).
- F138.2 — The macOS layout save was ALREADY atomic:
  `MacDockedLayoutProperties.save` writes via
  `String.write(to:atomically: true)` (temp file + rename), the
  Foundation equivalent of the trunk's `AtomicFiles.write`.
  What it lacked was the trunk's failure half: it returned false
  in silence. (D-O7-9's atomicity is VERIFIED-ALREADY; the
  logging is the new code.)
- F138.3 — The macOS layout schema stored NO viewport:
  `MacLayoutModel.toProperties` wrote no viewport keys and
  `fromPropertiesOrDefaults` loaded every float rect against the
  live viewport, so a small live viewport crushed a wide-monitor
  layout exactly the way D-O7-8 describes. The live resize feed
  (`MacDockedSessionStore.updateViewport`,
  `DockedSessionWindow.swift:688`) corrects the state viewport
  once the window is built — same shape as the trunk's D-O7-6
  feed.
- F138.4 — No window-geometry persistence existed: cycle 137
  added a one-shot zoom (`MacSessionWindowZoomView`,
  `DockedSessionWindow.swift:994`) that opens every fresh session
  window maximised, but nothing remembered where the user left
  the window. The trunk has no window to persist (one Swing
  frame); on macOS the window IS the viewport's frame.
- F138.5 — There was NO menu-bar item for the HUD toggle: the
  View menu held only the LOD overlay toggle. The toggle's only
  surfaces were the in-window ZEN button and the gamepad action.
- F138.6 — The `MacSessionWindowZoomView` type is now uninstalled
  (SessionView installs the geometry view instead). The type is
  RETAINED as the standalone one-shot primitive; deleting a
  cycle-137 type in the same cycle that subsumes it would remove
  the O2 pin target. See O-138-4.
- F138.7 — The pbxproj ids are HEX, not decimal: the first
  "next free id" read used a decimal sort and reported `...129`
  as the max, while `...12A` (MacSlerpQuat, cycle 133) and
  `...12B` (MacMemoryPressure, cycle 136) already existed — the
  first `...12A` claim for the new file would have duplicated
  MacSlerpQuat's id. Caught by the R47 pbx vector before any
  push; the new file takes `...12C`, the true next free id.

## Decisions (macOS parameters throughout)

- D138-O7-1 (rename + alias): `MacWorldAction.toggleHud =
  "TOGGLE_HUD"` (`GamepadMapping.swift:395`); `MacWorldAction.
  resolve(_:)` (`:405-408`) maps `"TOGGLE_ZEN_HUD"` → `.toggleHud`
  and otherwise `rawValue` — the trunk's `resolveWorldAction`
  verbatim. `MacGamepadMapping.parse` uses it (`:745`);
  `serialize()` writes the raw value, so files now write
  `g.TOGGLE_HUD=` and old `g.TOGGLE_ZEN_HUD=` lines still bind.
  Label, category, short label, and both presets' `.buttonOptions`
  bindings are unchanged (the trunk's chord + SELECT are unchanged
  too — V-O7-11 pins that).
- D138-O7-2 (menu-bar item + chord): the View menu gains
  "Hide / Show HUD" (`LinkpointApp.swift:1635`), keyboard
  shortcut Ctrl+Option+H — the trunk's Ctrl+Alt+H translated to
  macOS modifier names (Alt → Option; Ctrl+Cmd+H is taken by
  Chat History). It posts `.macHudToggleRequested`
  (`DockedSessionWindow.swift:811`); the session host observes it
  and calls `dockedStore.toggleZen()` (`SessionView.swift:146`).
  A notification, not a shared object: the menu lives in
  `LinkpointApp`, the store in the session window. The ZEN button
  keeps Ctrl+Cmd+Z (O2-pinned) — two chords, one action, by design.
  The item is disabled without a session (the Window-menu precedent).
- D138-O7-3 (atomic save): `MacDockedLayoutProperties.save`
  keeps `atomically: true` and now logs failures via `MacLog.e`
  (`DockedSessionWindow.swift:253`) before returning false — the
  trunk's "log via AppLog and return false" half (D-O7-9).
- D138-O7-4 (saved viewport): `toProperties` writes
  `layout.viewportWidthDp` / `layout.viewportHeightDp` from
  `state.viewport` (`LayoutModel.swift:1047-1048`, schema stays v1);
  `fromPropertiesOrDefaults` resolves a `loadViewport` from the
  saved keys when both parse positive, else the live viewport
  (`:1136-1143`), and loads defaults, clamps, float rects, and the
  state's viewport against it (`:1144/1151/1162/1165/1181/1186/
  1210`). Pre-O7 files carry neither key and load exactly as today
  (fail-open). The stale `load` comment ("the schema stores no
  viewport") is corrected (`DockedSessionWindow.swift:164-171`).
- D138-O7-5 (window geometry): new `Linkpoint/MacWindowGeometry.swift`
  (pbxproj ids `...12C`, the true next free id after `...12B` —
  see F138.7):
  `MacWindowGeometry` (`:27` — frame in AppKit screen coords,
  `zoomed`; fail-open decode, `minWidth/minHeight` sanity floor,
  `clampedFrame(in:)` into the visible frame), `MacWindowGeometryStore`
  (`:103` — `~/Library/Application Support/Linkpoint/WindowGeometry/
  <window-id>.json`, atomic write, `MacLog.e` on failure, id
  sanitiser so a hostile id cannot escape the directory),
  `MacSessionWindowGeometryView` (`:163` — restores the saved frame
  once per window lifetime, `zoom(nil)` when the saved state was
  zoomed, one-shot zoom fallback when nothing was saved; saves on
  move / live-resize end / resize / close, only when the frame or
  zoomed state actually changed). Installed as the docked root's
  background (`SessionView.swift:145`), replacing the zoom view's
  install site.
- D138-O7-6 (scope): the O4 `mute_list` FLOATING default, the
  `adaptiveQualityEnabled` flag, chat modernisation, inventory
  favourites, minimap rings, font scaling, and O4 panel migrations
  in pc `c257520` are NOT mirrored here. No base work (bridge-app
  behaviour, no base export; U-67 in flight; Windows-loop Session 2
  flag blocks base-seed ops). No iOS code. No WORK-QUEUE claim.

## Vectors (V-O7M-*, run R47 in the fixed Apple `vectors.py`)

The trunk's slice-1 vectors are V-O7-7 (atomic save), V-O7-8
(saved viewport), V-O7-11 (rename), V-O7-12 (quit-in-Zen
round-trip); V-O7-1..6/9/10 are the slice-2 frame-wiring half
and are NOT this cycle's. The macOS mirrors:

| Vector | What it pins |
|---|---|
| V-O7M-1 | `MacWorldAction.resolve("TOGGLE_ZEN_HUD")` → `.toggleHud`; `resolve("TOGGLE_HUD")` → `.toggleHud`; unknown → nil; serialise writes `g.TOGGLE_HUD=` and never `TOGGLE_ZEN_HUD` |
| V-O7M-2 | Gamepad parse of `g.TOGGLE_ZEN_HUD=buttonOptions` binds `.toggleHud`; both presets still bind it to `.buttonOptions`; label "Hide / Show HUD", short label "Hide HUD" |
| V-O7M-3 | Menu item exists (View menu, "Hide / Show HUD", Ctrl+Option+H, disabled without session) and posts `.macHudToggleRequested`; SessionView observes it and calls `toggleZen()`; ZEN button keeps Ctrl+Cmd+Z |
| V-O7M-4 | Layout save is atomic (`atomically: true`) and logs failures (`MacLog.e("layout", …)` + return false) |
| V-O7M-5 | Save at 1600×900 with a 1200-wide float rect → load with a live 880×560 viewport keeps the 1200 width; strip the viewport keys → load clamps to 880 (fail-open, pre-O7 shape) |
| V-O7M-6 | `toProperties` writes both viewport keys from `state.viewport`; schema stays v1 |
| V-O7M-7 | Window geometry: fail-open decode (bad JSON / undersized / non-finite → nil); clamp pulls an off-screen frame into the visible frame and shrinks an oversize frame; sanitised id cannot escape the directory; store writes atomically and round-trips |
| V-O7M-8 | Balance scan on all touched Swift files; pbxproj referential validation for `MacWindowGeometry.swift` (buildFile ↔ fileRef ↔ group children ↔ Sources, ids unique, next-free `...12C`) |
| V-O7M-9 | Meta-check: all 8 slice-1 vectors ran |

## Open items

- O-138-1 — First Xcode build (Apple proof pending): the
  rename, the notification wiring, and the geometry applier have
  never compiled. The geometry view's `zoom(nil)` fallback and the
  `NSWindow` notification observers need a live launch to observe.
- O-138-2 — Live session-window restore: saved frame + zoomed
  restore across quit/relaunch, and the move/resize save path,
  are specified-not-observed until a macOS run exists.
- O-138-3 — Slice 2 (trunk V-O7-1..6/9/10, Main.kt frame wiring)
  extends the Zen vectors when the coordinator opens it; the
  quit-in-Zen round-trip (V-O7-12) is covered at the model/file
  level by V-O7M-5/6, not by a live quit.
- O-138-4 — `MacSessionWindowZoomView` is retained but uninstalled;
  remove it once the geometry restore is observed live, or keep it
  as the standalone primitive for the tabbed fallback.
- O-138-5 — The other six pc `c257520` bundle slices (chat
  modernisation, inventory favourites, minimap, adaptive quality,
  font scaling, O4 panels) are queued for later mirror cycles.
- O-138-6 — The stranded macOS cycle-88 record commit `c40ef47`
  is still NOT pushed and NOT re-reported as new — same standing
  flag, Joe's go-ahead owed.
