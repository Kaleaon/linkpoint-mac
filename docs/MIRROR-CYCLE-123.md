# Mirror cycle 123 — macOS — gamepad controller mapping visualizer

Cycle 123, 2026-12-04 ~01:00–01:40 CST. Target: the gamepad
controller mapping visualizer, LANDED on Linkpoint-Android
remote main `738b1860` ("feat: add gamepad controller mapping
visualizer", committed 2026-12-03T22:28:16Z = 16:28:16 CST,
parent `c3c5a6e0`, tree `8755f001`; CI #55 + Publish #76 both
success, v2.0.0.76 LIVE) — the newest UNMIRRORED trunk landing
(it slipped through cycles 116–122).

State on arrival: local HEAD `e542407` (tree `305724e0…` ==
remote `c28dc722`'s tree — the remote head re-read fresh at
cycle start; the local Android tree is STALE, predating
`738b1860`, so all five trunk files were read from the API at
`738b1860` and their blobs verified byte-identical:
`WorldInput.kt` `48fe2588…`, `ControllerMappingDiagram.kt`
`b0228464…`, `ControlsSettingsScreen.kt` `12ebb970…`,
`MoreScreens.kt` `87cbdc50…`,
`GamepadVisualMappingTest.kt` `a6b0b5eb…`). Refs saved in
`hidden_files/c123-macos/` for the vectors.

## 1. Gamepad mapping model + diagram — LANDED

- `Linkpoint/GamepadMapping.swift` (new) — the mapping model:
  `MacGamepadButton` (16 physical buttons, GameController
  element keys — NEVER Android KeyEvent codes, D123-1),
  `MacGamepadZone`, `MacGamepadButtonSpec` +
  `MacGamepadButtonCatalog` (16, Android order),
  `MacWorldAction` (24 actions, labels/categories/isHold/
  short labels verbatim), `MacGamepadLeftStickMode`
  (SL_STRAFE / SL_TURN), `MacGamepadPreset` (SL_STANDARD +
  SL_CAMERA_ORBIT, bindings verbatim), `MacGamepadMapping`
  (bindings table, `findGamepadConflict` /
  `actionForGamepadButton` / `matchingGamepadPreset` /
  `withGamepadBinding` / `withGamepadButtonMapped` /
  `withGamepadPreset`, `serialize`/`parse` in the Android
  v2 shape with element keys in place of codes),
  `MacGamepadLiveState` (all-empty until the GCController
  binding lands), and `MacGamepadMappingStore` (per-account
  file under `~/Library/Application Support/Linkpoint/
  GamepadMapping/<account>/gamepad-mapping.txt`).
- `Linkpoint/GamepadMappingView.swift` (new) — the Settings
  window's CONTROLLER MAPPING pane: preset picker,
  left-stick mode picker, the interactive diagram (shoulder
  row, D-pad cluster, face diamond, center cluster, stick
  cards as native SwiftUI Buttons — the diagram IS the
  picker, D123-5), the rebind sheet (all 24 actions grouped
  by category + Unbound, Return submits, Escape cancels),
  and reset. Semantic colours only; every node is 48 pt
  minimum with an accessibility label + hint.
- `LinkpointApp.swift` — the app-level
  `gamepadMappingStore`, its account following the login,
  and the Controller Mapping pane (invert flags from the
  Controls pane's store for the right-stick role line).
- `docs/GAMEPAD-VISUALIZER-MACOS.md` (new) — parity spec:
  Android surface table, the crosswalk (Android KeyEvent
  code ↔ macOS element ↔ core canonical button, codes
  verified against android-36 `android.jar`), decisions
  D123-1..6, vectors V123-1..6, findings F123-1..6, open
  items O123-1..5.
- `docs/MIRROR-CYCLE-123.md` (this record).
- pbxproj claims `...125` (GamepadMapping.swift) +
  `...126` (GamepadMappingView.swift), exactly 5 mentions
  each; `...127` still free; Sources 197 == Swift files on
  disk 197.
- README Status entry (gamepad visualizer landing).

Not mirrored this cycle (recorded, not dropped):
`MoreScreens.kt`'s HUD summary line (F123-4 → O123-3) and
the trunk's physical-button capture rebind (F123-5 →
O123-2). The stranded cycle-88 record commit `c40ef47` was
NOT touched and its recovery was NOT attempted (needs Joe's
go-ahead). The shared Apple STATE.md was NOT edited (the
iOS leg owns it this cycle).

## 2. Verification (actually run)

- **Part AM vectors: 33/0 GREEN** — appended to
  `cycle74-macos-vectors.py` as a new trailing script
  section (trunk pins against the `c123-macos` refs,
  Python mirrors of the V123 goldens — SL_STANDARD
  defaults, rebind/unbind, preset + stick-mode round-trip,
  16-button catalog, live-state empty shape, accessible
  controls + no hard-coded colours — Swift surface pins,
  balance + pbxproj pins, OpenSim leg). Run by range like
  the AL slice (the file's plain run stops after Parts
  A–J).
- **Swift balance check** (the vectors file's proper
  scanner, run standalone over the touched Swift files):
  GamepadMapping.swift braces 108/108, parens 86/86,
  brackets 15/15; GamepadMappingView.swift 56/56, 150/150,
  4/4; LinkpointApp.swift 163/163, 438/438, 23/23 — all
  zero, OK. No `#if`/`#endif` in the new files.
- **pbxproj referential validation:** `...125` and `...126`
  exactly 5 mentions each, `...127` free, Sources count
  197 == Swift files on disk 197.
- **OpenSim leg:** grid answering HTTP 404 on 127.0.0.1:9000.
- **No Xcode compile — Apple proof pending.** No live leg
  claimed.
- **Disk:** 52 GB free — BELOW the 55 GB floor (source-only,
  no downloads; already reported — do not re-report).

## 3. Push

- Parent: local `e542407` (remote `c28dc722`, tree
  `305724e0…` == local parent tree — re-read fresh
  immediately before pushing).
- Code commit: local `d19df2028b199262fa6389d56c2a9cbdd777f21d`,
  remote **`edb874bae4506108c3a5010e1f0c1706bc899fde`**
  (parent `c28dc722`, tree `5f78e086…` == local tree, read
  back via API — 7 files, exactly the cycle's set). This fill
  commit records the remote sha (same pattern as cycle 122).

## Open items

- O123-1: first Xcode build (module name, export shapes).
- O123-2: GCController live binding (adapter polling the
  Extended Gamepad profile, live-state fill, mapping apply,
  physical-button capture rebind).
- O123-3: MoreScreens HUD summary line.
- O123-4: live leg (real controller + live session).
- O123-5: adapter apply path (session cycle's push).
- macOS cycle-88 record `c40ef47` still stranded locally,
  recovery conditional on Joe's go-ahead.
