# Mirror cycle 344 (macOS) — QuickPrefsDrawer

Target: QuickPrefsDrawer from Android `a60b1d1c`
("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106, parent `cea65f1a`). The
seventh bounded piece of the rest of `a60b1d1c`
(after theme data c337, movement prefs/joystick
c338, D261 AO c339, ChatLogStore c340,
SavedAccountProfiles c341, InventoryShoppingToolsUi
c342, PresenceAndLogsUi c343). Movement chips
(`quick_prefs_move_*`) were cycle 338, ChatLogStore
UI was 340/343, presence was 343 — none redone here.

## Android source (verified this cycle, not trusted from the brief)

- `ui/QuickPrefsDrawer.kt`, blob
  `ace465e8c94a054bada1262de3102aaa1a1e738a`
  (16,047 B, 396 lines, read in full — matches the
  recorded sha from the cycle-343 record).
- `data/Prefs.kt` blob `10a46f9e…`, `ViewerHost.kt`
  blob `a5451036…` (1,891 lines), trunk
  `core/ViewerSession.kt` blob `f43ea556…`
  (6,023 lines), `core/scene/CameraRig.kt` blob
  `31f529d4…` (227 lines), `core/scene
  /AvatarComplexity.kt` blob `05bdf731…`,
  `core/scene/Glow.kt` blob `7c0d2c02…`,
  `viewer/world/WorldRenderOptimization.kt` blob
  `4b2f03d2…` — all fetched by full 40-char sha
  from the `a60b1d1c` tree `ac97d8af` (761 entries,
  NOT truncated), read in full or grepped by line.
- Mount verified: WorldScreen.kt (`005e1121…`,
  2,180 lines) mounts the drawer as an
  `ActiveWorldTool.QUICK_PREFS` panel inside the
  world view, toggled by the cockpit-bar "Quick"
  chip (`world_quick_prefs_chip`); `onClose`
  returns the tool to `NONE`. No world view exists
  on macOS yet — the panel window IS the mount now
  (D344-1); embedding the view in the future world
  view is the M3 follow-up.
- Shared-core: NO base work — `a60b1d1c` touches
  Android's own app/ module + trunk core (the
  Android repo's own core module, not
  linkpoint-base). NO WORK-QUEUE claim. Base-seed
  untouched (U-67 in flight) — read-only reference.

## Files

- `Linkpoint/MacQuickPrefs.swift` (new): sky
  preset values (5, verbatim), camera preset enum +
  `MacQuickCameraRig` (orbit fields, reset /
  mouselook / preset application verbatim),
  `MacQuickPrefsStore` (hover persistence +
  pure helpers: clamp / snap / format / ARC snap).
- `Linkpoint/MacQuickPrefsSessionAdapter.swift`
  (new): session adapter — Always Run, hover,
  sky, camera; attach/detach; every session effect
  staged with its base-gap note (B344-1..B344-3).
- `Linkpoint/MacQuickPrefsView.swift` (new): the
  window view — the drawer's five sections in the
  drawer's order, `mac_quick_prefs_*`
  accessibility identifiers mirroring Android's
  testTags; Escape closes via `.onExitCommand`.
- `Linkpoint/GraphicsQualitySettings.swift`:
  `glowOn` (default true) + `maxAvatarComplexity`
  (default 120,000, clamp 20,000..350,000) became
  stored fields on `MacGraphicsQualitySettings`
  (+ `MacWorldRenderOptimization` clamp/default);
  `snapshot()` / `applyingPreset()` /
  `applyingSavedPreset()` wire them; the store
  persists keys `glow_on` /
  `max_avatar_complexity` under its existing
  prefix. Preset matching now sees the user's real
  values instead of the codec defaults (D344-3).
- `Linkpoint/LinkpointApp.swift`: `@StateObject
  quickPrefsAdapter`; `WindowGroup(id:
  "quick-prefs")` (560×680, `.onAppear` sets the
  graphics store + adapter accounts); Window-menu
  "Quick Prefs…" button (no shortcut, not
  disabled without a session); login-change
  `quickPrefsAdapter.setAccount`.
- `Linkpoint/SessionView.swift`: "Quick Prefs"
  button in the panel row (the cockpit "Quick"
  chip, translated; no new param).
- `Linkpoint.xcodeproj/project.pbxproj`: three new
  files, IDs `...159` / `...15A` / `...15B`
  (next after the `...158` max), all four places
  each.
- `docs/QUICK-PREFS-MACOS.md` (new): parity spec.
- `docs/MIRROR-CYCLE-344.md` (this file).

## Decisions (D344-*) — full text in QUICK-PREFS-MACOS.md

- D344-1 Mount: panel window + Window menu +
  SessionView button; future world-view embed (M3).
- D344-2 Movement via cycle-338 store; D344-4
  presence via cycle-343 adapter; D344-3 graphics
  via the Graphics store (single source of truth).
- D344-5 Always Run: session-only, no key (Android
  has none either). D344-6 Flight Mode: disabled
  row, not faked. D344-7 Hover key
  `avatar_hover_z_<account>` (per-account
  translation of the trunk's per-avatar key).
- D344-8 Camera rig verbatim; live drive waits on
  M3 (no honest rig → `MacCameraState` mapping
  without an avatar position). D344-9 Sky values
  verbatim; no `buildPhototoolsSky` port needed.
- D344-10 Base gaps B344-1..B344-3 staged, not
  faked. D344-11 Active presets in-memory only
  (Android `remember`). D344-12 Keyboard: native
  Tab order, Return activates, Escape closes.

## Verification

- Android source re-verified via `gh.py` (STATUS
  200) — see above; all blobs by full 40-char sha.
- Independent Python re-implementation
  (`/tmp/c344-mac-quickprefs-vectors.py`, from the
  Android source) — **76/76 PASS**.
- Brace/paren/bracket balance 0/0/0 on all six
  touched Swift files (independent scanner,
  strings/comments stripped). `vectors.py`
  `swift_balance` was NOT run — it hung on the
  cycle-343 leg and the brief directs the counter
  instead.
- pbxproj referential validation: balanced 0/0/0;
  new IDs present in all four places (4 hits each);
  buildfile defs 250→253, fileRef defs 252→255
  (+3 each; the pre-existing `...12E` collision
  untouched).
- Base read-only check: local base-seed `c7a163f`;
  remote base main `f251ca87` at the last heads
  read. B344-1..B344-3 stated against that read.
- Disk 55 GB free at start and end — AT the floor;
  no downloads, source-only work.
- No Xcode compile — Apple proof pending. No Swift
  test file (no test target exists — established
  precedent). No live-socket tests. OpenSim not
  needed (no new grid call exists in this chunk —
  the live rows stage until the base verbs land).
- Shared Apple STATE.md NOT edited (per brief).

## Pending / not claimed

- First Xcode build: `ViewerSession.state` export
  + `ConnectionState.connected` spelling; the new
  WindowGroup id `quick-prefs`; the SessionView
  button (no new param).
- B344-1..B344-3 (base follow-up): SetAlwaysRun
  verb, hover verb (+ `VisualParams.IDX_HOVER`
  sync), fixed-environment verbs. Until they land,
  Always Run / hover-grid-sync / sky apply are
  staged, and the window says so.
- Live camera drive (`rig → MacCameraState`) waits
  on the 3D world view (M3) + an avatar position.
- Flight Mode toggle: disabled until M3.
- Session-cycle attach call site specified, not
  faked (no live session exists in this shell yet,
  for ANY adapter).
- The pre-existing `...12E` pbxproj id collision —
  coordinator's call, not fixed here.
- The 9 untracked `docs/MIRROR-CYCLE-*.md` files in
  this tree (38/40/41/49/65/68/79/134/147) are
  pre-existing strays from earlier cycles — left
  untracked, not committed here.

## Commit

- Local leg commit: `fb951310042a365f27509da713bb5368d532849c`
  (parent exactly `d44248f3…`, tree exactly
  `0c568d77…`; 9 files, +1584/−0).
- Remote leg commit: `0d353e917fdbccb768afe2be962c7b97aed0734b`
  (parent exactly `38ee54f0…`, tree exactly
  `0c568d77…` == local tree; read back via API:
  9 files, +1584/−0). Remote main verified at
  `0d353e91…` after the ref update.
- Record commit: `95f59c9a7f2ea17692b4b4e9e0b68c44f5f7daf6`
  (parent exactly `0d353e91…`, tree exactly
  `7b895531…` == local tree; remote main verified at
  this sha by fresh readback after the ref update).
