# Mirror cycle 484 (macOS): slot-managed World HUD + tool hub

Android PR #278 (merge
`7ba8e83b00402c58b68d4054ed9e5ce2b42d5e48`, feature head
`979a28e958676a0fcc0378131f85dbec7e06ba45`, base
`c66e14bca8124766f32145eea7a31e1679e9507e`; 19 files
+2243/-1947 — WorldScreen +1773/-1673, WorldHudCoordinator
+102, QuickPrefsDrawer +24/-191, SavedAccountProfiles +13,
ViewerHost +7, Prefs +5, Root +5, strings +34/-4, tests
incl. new WorldHudSlotArchitectureTest +220), read exactly
via PAT gh.py (`GH_LIMIT=100000`, STATUS 200; WorldScreen
read at the merge sha, its PR patch is API-truncated).
Brief head `cbe5c2df` (PR #297 tooling) already contained
#278; Android head moved to `b28b84cb` (PR #246 tooling)
during this leg. Not tooling-only, not already mirrored
(cycle 472 was the earlier PR #238 coordinator).

## Semantics (exact)

- 4 non-overlapping slots: top-start Voice/Quick/Tools
  pills, top-end Zen, top-center single banner, bottom
  movement + Cam/Fly + chat. `WindowInsets.safeDrawing`
  unconditional (Zen included). Default chrome ≤15% of
  390x844, controls ≥48dp.
- Banner priority HUD_ADJUST > DIAGNOSTIC_PICK >
  MCP_APPROVAL > LOVENSE_CONSENT > RENDER_FALLBACK >
  AUTOPILOT > CAPTURE_STATUS; call-site gating: all
  Zen-suppressed except MCP approval; Lovense needs
  !DND+enabled+pending; autopilot waypoint-or-running;
  capture non-blank.
- `ThumbstickPlacement` LEFT/RIGHT/AUTO_HIDE (labels
  Left/Right/Auto-Hide, short Auto), `fromKey` trim +
  case-insensitive, default LEFT; persisted
  `thumbstick_placement`; bottom corners mirror, AUTO_HIDE
  = LEFT geometry + manual reveal/hide buttons.
- Minimap: `showMinimap = !anyBottomSheetExpanded` where
  that is cam-expanded || tool-open || pick || shared-media;
  final gate also minimap-visible + RLVa-can-show.
- Cam sheet replaces 336dp camera panel + 300dp hover
  popover: Camera Mode, Angle Presets, Bookmarks (only if
  any), Zoom & Pitch, Hover Height (-0.5...+0.5 m, 0.01
  steps, reset iff |hover| > 0.004); visible only
  !Zen && no pick && expanded.
- Tools sheet: In-World Daily grid (Photo, Poser, Mini-Map,
  AO, Quick-Touch, Teleports, Stats, dev-only Inspect,
  expandable teleport history; Poser/Mini-Map/Stats "· ON");
  Safety & Integrations only when enabled/active (RLVa
  [count], Lovense [· Paused] + Panic Stop, Kill Switch if
  MCP running/engaged; ≤2 taps); Open in More (Gestures,
  Area Search, MCP Agent, Diagnostics; MCP_CENTER aliases
  MCP_AGENT; returnTab=WORLD, 1-tap Return to World).
- Dedup: stand chip + camera-mode chip removed (bottom
  stand button kept); Quick Prefs drops Movement Style,
  Joystick Axis, Always Run, Flight, Hover, Camera Presets,
  keeps Presence/Placement/Sky/Graphics.

## Landed (macOS translation, not a copy)

- `Linkpoint/MacWorldHudSlotHubPolicy484.swift` — placement
  + corner mirroring + reveal state, exact Android chrome
  formula (parity) + measured per-window coverage, banner
  queue + gated resolver, minimap gate, daily/safety/more
  tool-hub policy, Cam panel sections/hover, dedup tables.
  Desktop parameters: menu-bar/toolbar popover detachable
  to a window (no bottom sheet), inspector panel/window
  for Camera & Hover, mouse + keyboard shortcuts/menu
  commands for every action, per-window slot state,
  titlebar/toolbar insets in Zen too, keyboard movement
  always available (cluster is a mouse overlay), grid
  columns 3/4/6 by window width. Credited: cycle-472
  MacHudSlotPolicy/OverlayState/ActiveWorldTool, cycle-468
  chip floor, Minimap/MacWorldCockpit/HudPlacement.
- `Linkpoint/MacWorldHudSlotHubPolicy484TestVectors.swift`
  — 12 pinned vector groups.
- pbxproj IDs 248/249. UNVERIFIED-ON-APPLE (no Xcode);
  swift_balance `([],0)` x2 via vectors.py import form;
  python mirror of the vector logic PASS.

## Defects recorded, not copied

1. Chrome-coverage formula hardcodes areas (210x48 etc.),
   ignores banner/minimap/stats/insets, and returns 1 for
   an invalid viewport. Mac: measured areas, nil invalid.
2. Banner queue drops lower banners with no record. Mac:
   suppressed set returned in priority order.
3. AUTO_HIDE has no idle timer — manual reveal/hide only,
   and reveal state survives placement changes. Mac: idle
   timeout hook + reset on placement change.
4. Panic Stop and Kill Switch fire unconfirmed. Mac:
   Panic stays immediate (safety), Kill Switch confirms.
5. `anyBottomSheetExpanded` also covers pick/shared-media
   (name misleads); behaviour pinned, name not copied.
6. Architecture tests are source-string contains checks
   (brittle); mac vectors pin behaviour instead.

## Catch-up

Host wiring: toolbar/menu popover + detachable tool-hub
window, Cam inspector, UserDefaults placement, banner
host + suppressed badge, minimap host gate, Xcode vector
run. Base: shared placement/banner/tool taxonomy (U-67).
