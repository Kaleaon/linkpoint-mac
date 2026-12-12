# Mirror cycle 472 (macOS) — HUD slot coordinator / themed chrome

Target: Android PR #238 merge `8741f096`, compare
`1878bf86...8741f096` read exactly via PAT gh.py
GH_LIMIT=1000000, STATUS 200, 8 files +700/-186. Disk
66 GB. Base untouched (U-67 in flight).

## Contract (PR #238, exact)

- `WorldHudCoordinator.kt` (+117): gutter 8dp, min top
  bar 58dp, `computeHudTopClearance = max(measured, 58)
  + 8`; `WorldHudOverlayState` mutual exclusion (camera
  expansion closes tool/pick; tool/pick closes camera +
  hover), deterministic Back order (diagnostic pick, HUD
  edit, hover, HUD menu, camera, pick, tool), Zen reset.
- `ThemedHudSurface` / `hudSurfaceColors` (+119):
  opaque reference background per NavChrome (LCARS
  black; terminal/Pip-Boy background; Liquid Glass
  surfaceContainerHigh; else panel container), WCAG 2.2
  AA >= 4.5:1 foreground, pack decorators (liquid glass
  0.82/0.95, Pip-Boy brackets, Winamp/Win95 bevel 2dp,
  Aero gloss 14dp), top strip, 6/8dp elevations.
- Persistent overlays unified on it: MCP kill-switch
  chip (labels/state, 48dp floor) + approval card
  (max 460dp, error accent <= 10 s), minimap (width
  176 -> 196, top strip), performance overlay, drawers
  padded by measured clearance; autopilot paired max
  196dp. `WorldHudCoordinatorTest` (+291).

## Landed (macOS translation)

- `MacHudSlotCoordinator.swift`: slot policy (58+8=66
  floor clearance, minimap/autopilot 196, column 10/8,
  chip 48pt floor per cycle 468, approval 460/10 s),
  `MacActiveWorldTool472` (16 cases, MCP name match),
  overlay state with Escape dismissal in Android's
  Back order, themed-surface policy over existing
  `MacResolvedTheme`/`MacColorContrast.bestOnColor`,
  MCP chrome labels, per-window
  `MacHudSlotCoordinatorStore472` (multi-window:
  each window measures + coordinates its own HUD).
- `MacHudSlotCoordinatorTestVectors.swift`:
  `pinnedVectors472()` — clearance, exclusion, Escape
  order, decorators, MCP labels/urgency.
- pbxproj IDs …230/…231.

Credited overlap: cycle-468 shell chrome policy,
MacNavChrome/MacResolvedTheme/MacColorContrast,
HudPlacement (worn-HUD geometry, different HUD).

## Verification

- swift_balance via vectors.py import on touched Swift:
  clean ([], 0) both files.
- Python mirror of clearance + Escape order: pass.
- Duplicate-definition audit: no prior 472 symbols.
- No Xcode on this VM — UNVERIFIED-ON-APPLE, Xcode
  proof pending; no live world viewport exists in this
  shell yet, so measurement feed / Escape routing /
  surface rendering is host-owed.

## Landing

- Remote feature commit `b457c5aa4bcda97076b5830c5d3dae4853418bb0`,
  tree `d1796799dc29de6baabd66660f5791e87c3aefcd` (verified
  equal local/remote), main PATCHed, read back.
