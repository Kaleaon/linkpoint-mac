# U-56 Simplified / onboarding mode — macOS shell side (mirror cycle 61)

Mirror target: **U-56 Simplified / onboarding mode (design §14)** — CORE
LANDED 2026-11-30 in linkpoint-base remote main `116c08f4f` (claim
`6490445d`, record `5b37b2754`; suite 1028 → 1043). The core side is
pinned against base remote main `f251ca87`, the head this cycle read
it from — verified per file, not assumed: local base-seed
`ViewerMode.kt` blob SHA `6f3bd2da4377d6957c7dfaf820776fa9ba371724`
equals the remote blob at `f251ca87` exactly, and local base-seed
`ViewerSession.kt` blob SHA `1188ea6930f66cf9f14aa1bc5eb89e7f1bd8a09b`
equals the remote blob at `f251ca87` exactly. (Local base-seed HEAD
`9ab9dd4` is a local-only chain — it holds neither `116c08f4f` nor
`f251ca87` as commits, so no pin here rests on it.) Never mirrored
before — this is the first U-56 mirror. Scenegate is the only live
precedent (2019–2020-vintage, Windows-only, OpenSim-focused, an
Alchemy 5.1.1 fork); the official viewer's Basic/Advanced modes
shipped in Beta Viewer 2.6.0 (2011) and were merged away months
later — 26.5 has no simplified mode.

## What landed (macOS shell side)

- `Linkpoint/ViewerMode.swift` — the Swift mirror of the core
  model (`core/mode/ViewerMode.kt`, base `f251ca87`): `MacViewerMode`
  (Simplified / Extended, `parse` fails open to Extended, fresh
  default Simplified), `MacModeDefaults` (draw distance,
  firstPersonAvatarVisible, rear-view offset, scale — Simplified
  64 m / true / (-2.0, 0, -0.4) / 1.3, Extended 128 m / false /
  (-3.0, 0, 0.75) / 1.0), `MacViewerModeState` (mode + firstRun,
  `serialize` / `parse` in the core's exact
  `linkpoint-viewer-mode v1` format, byte-identical for the same
  value), the per-account `MacViewerModeStore` (file
  `viewer-mode.txt` under
  `~/Library/Application Support/Linkpoint/ViewerMode/<account>/`,
  the TextMode / macro Application Support precedent, same
  account sanitiser), the Scenegate menu-trim table
  (`MacViewerModeWindowEntry`: Live Material Editor + Chat
  History hidden in Simplified), and the Settings pane
  (`ViewerModeSettingsView`: mode picker, draw-distance + camera
  tuning read-out, first-run status, the grid's `first_login`
  shown separately, reset-to-fresh-default).
- `Linkpoint/ViewerModeSessionAdapter.swift` — the adapter over
  the live `ViewerSession`: attach/detach, `loadStored(_:)` (nil
  = fresh install → the core's fresh default), `setMode(_:)`
  (no-op on repeat, never touches firstRun), `viewerModeText()`,
  `refreshAfterLogin()` (re-reads the core's firstRun clearing
  and returns the text the store persists), `dismissOnboarding()`
  (presentation only — never clears the flag), and the published
  read-outs (`currentMode`, `firstRun`, `showOnboarding`,
  `loginFirstLogin`). The FIRST XCODE BUILD banner pins every
  export spelling it touches.
- `Linkpoint/ViewerModeView.swift` — the first-run onboarding
  sheet (`ViewerModeOnboardingView`): what Simplified is, what
  it trims, the choice itself — Return continues in Simplified
  (the default the core already holds), "Switch to Extended"
  flips through the adapter + store, Escape dismisses keeping
  Simplified. The U-74 first-run offer (text size, colourblind,
  reduce motion) is referenced as the next onboarding step, not
  built here.
- `Linkpoint/LinkpointApp.swift` — the store + adapter at app
  level, the account following the login, the VIEWER MODE pane
  (sixteenth) in the Settings window, and the Window-menu trim:
  the Live Material Editor and Chat History entries leave the
  menu in Simplified and return in Extended.
- `Linkpoint/SessionView.swift` — the adapter + store passed in,
  the onboarding sheet presented from the adapter's flag, the
  mode + draw-distance status line, and the adapter reset on
  Log Out.
- `Linkpoint.xcodeproj/project.pbxproj` — the three new files in
  Sources + group, next id pairs BB/BC, BD/BE, BF/C0 (after
  B9/BA).
- `README.md` — the cycle-61 entry.
- `docs/MIRROR-CYCLE-61.md` — this cycle record (second commit).

## The core surface, pinned (base remote main f251ca87)

| Core symbol | Location | Shell mirror |
|---|---|---|
| `ViewerMode` enum + `parse` + `DEFAULT_MODE` + `SIMPLIFIED_DRAW_DISTANCE_METERS` 64f / `EXTENDED_DRAW_DISTANCE_METERS` 128f | `ViewerMode.kt:34-90` | `MacViewerMode` (`ViewerMode.swift`) |
| `ModeDefaults` + `CameraOffset` | `ViewerMode.kt:101-124` | `MacModeDefaults` |
| `ViewerModeState` + `serialize` + `parse` + `fresh()` | `ViewerMode.kt:126-186` | `MacViewerModeState` |
| `ViewerSession.viewerMode: StateFlow<ViewerModeState>` | `ViewerSession.kt:478-479` | `adapter.refreshReadout()` |
| `ViewerSession.loginFirstLogin: StateFlow<Boolean?>` | `ViewerSession.kt:488-489` | `adapter.loginFirstLogin` |
| `ViewerSession.setViewerMode(mode)` | `ViewerSession.kt:5206-5208` | `adapter.setMode(_:)` |
| `ViewerSession.loadViewerMode(text: String?)` | `ViewerSession.kt:5218-5220` | `adapter.loadStored(_:)` |
| `ViewerSession.viewerModeText()` | `ViewerSession.kt:5223` | `adapter.viewerModeText()` |
| `ViewerSession.drawDistanceMeters()` | `ViewerSession.kt:5673` | (core-internal; the far value) |
| `ViewerSession.applyViewerMode` (immediate AgentUpdate on mode change while connected) | `ViewerSession.kt:5948-5952` | (core-internal; D56.6) |
| `connect()` clears `firstRun`, records `firstLogin` | `ViewerSession.kt:756-758` | `adapter.refreshAfterLogin()` |
| disconnect resets `loginFirstLogin` only | `ViewerSession.kt:5109` | `adapter.detach()` |
| `LoginResult.firstLogin: Boolean?` (tolerant parse) | `Login.kt:76-83, 293-300` | surfaced in pane + sheet, never conflated |

## Landing choices carried (from ~/workspace/linkpoint-u56/DESIGN.md)

- **D56.1** Simplified draw distance 64 m — chosen, not a
  Scenegate fact (`RenderFarClip` is 256.0 in Scenegate AND the
  official viewer @ cf586871). Extended keeps 128 m.
- **D56.2** Mode parse fails OPEN to Extended; fresh-install
  default is separately Simplified. Parse ≠ default — both are
  pinned in the Swift KDoc, as in the core.
- **D56.3** First-run flag mirrors `FirstLoginThisInstall`
  (cleared after first successful login); login `first_login`
  is read and surfaced separately.
- **D56.4** Camera tuning carried as data (Scenegate-faithful
  values); no camera model in core — the first-person DEFAULT
  camera mode is U-61, not faked here.
- **D56.5** Persistence is shell-owned, core holds the format
  (`linkpoint-viewer-mode v1`, U-51 blacklist precedent).
- **D56.6** Mode change re-sends AgentUpdate immediately; mode
  and first-run survive disconnect/relog; `loginFirstLogin` is
  per-login.

## macOS parameters

- Per-account store under `~/Library/Application Support/
  Linkpoint/` (the TextMode / macro precedent) — no new sandbox
  entitlement, no security-scoped bookmark.
- Settings pane in the menu-bar Settings window (⌘,) — the iOS
  app has no menu bar and no Settings window; its mode UI is a
  Preferences screen instead.
- Keyboard-first throughout: Tab order follows the visual order,
  Return commits (Continue in Simplified / Log In), Escape
  dismisses (the sheet, the Settings window) keeping Simplified.
  Mouse + keyboard input; no touch targets, no safe areas, no
  sheets-as-cards.
- The onboarding sheet attaches to the session window after
  login — a desktop sheet, not a full-screen takeover.
- Menu trim is a macOS menu-bar translation of Scenegate's XUI
  tree, never a copy of the iOS shell (which has no menu bar).

## The menu trim, mapped (survey F297.2)

Scenegate's measured trim: 131 vs 208 `menu_item_call` (~37%
fewer), Build and Communicate dropped entirely, Advanced /
Develop / Admin REMAIN. The macOS shell has no Build and no
Communicate top-level menu yet, so no top-level menu is dropped
today — the trim maps onto the Window-menu entries that ARE
those menus' tools: Live Material Editor (build tool) and Chat
History (1:1 DM history — the Communicate menu's core) leave
the Window menu in Simplified. Kept deliberately: Text Mode
(the U-60 text client is the screen-reader half, not
Communicate), Message Rules (filtering, not messaging), Macro
Console (scripting is Develop-adjacent), Director (an advanced
tool), Area Search, Teleport, Minimap, Voice Moderation,
Camera. When a Build or Communicate top-level menu lands, it
is dropped wholesale in Simplified — the rule, not the two
entries, is the trim.

Deviation from Scenegate, stated plainly: Scenegate selects
its XUI tree once at startup, so a mode change there needs a
restart. This shell's SwiftUI menu bar re-renders live, so the
trim applies at once when the mode flips — no restart. The
draw distance flips at once too (D56.6). The Settings pane
says so.

## Open (not this chunk)

- O297.5 `setMenuMode` body unpinned — shell-side XUI
  resolution, not core.
- O297.6 menu-trim-only vs status-bar/camera-floater trim —
  this chunk takes the menu-trim half only; Scenegate's
  simplified `panel_status_bar.xml` / `floater_camera.xml`
  trim is the open scope decision. The Camera window stays
  fully available in Simplified (the camera floater is where
  the U-61 first-person default will land).
- First-person default camera mode — U-61.
- The session cycle's call sites: `attach(session:)` +
  `loadStored(store.textForCore())` on attach, and
  `refreshAfterLogin()` + `store.saveCoreText(_:)` once the
  login completes — the adapter and store are built for them,
  the cycle owns calling them (no live `ViewerSession` exists
  in the shell yet).
- The U-74 first-run offer (text size, colourblind preset,
  reduce motion) is the next onboarding step — referenced in
  the sheet, owned by the Accessibility pane.
- Live leg: fresh install Simplified, first-run cleared on
  login, far 64 m / 128 m / 64 m across flips — the base live
  leg proved the wire half (see below); the shell live leg
  (sheet presenting, pane flipping, menu entries leaving and
  returning) waits on a live session in the shell.

## Verification

Vectors `hidden_files/cycle61-macos-u56-vectors.py` (Apple goal)
— run before the push. T1 core-surface pins vs remote base main
`f251ca87` (blob SHAs + the verb/file:line table above); T2 the
base U-56 test vectors transliterated in Python against the Swift
mirror semantics (mode parse incl. unknown/empty fail-open,
fresh-install default, far 64/128/64 flips, first-run clear-on-
login, first_login vs first-run separation, serialize/parse
round-trip + corrupt-file behaviour); T3 Swift source pins
(model + adapter + view + app wiring + session view); T4 scope
(no iOS code, no base-seed writes, no invented menus); T5 Swift
balance with the proper mode-stack scanner over all Swift files;
T6 pbxproj (ids resolve, disk == project, the three new files in
Sources + group, next id pairs BB/BC, BD/BE, BF/C0); T7 spec +
record + README, diff is only this cycle's files (+ 4
pre-existing untracked records); T8 OpenSim HTTP 404 = grid
listening (no new grid call in this chunk). No live leg — no live
`ViewerSession` in the shell yet; the mode reaches the grid only
after the session cycle lands. No Xcode compile here — Apple
proof pending.

Base live leg (from the U-56 landing record, 2026-11-30):
LIVE-LEG-OK — production login as Linkpoint Tester, 13 caps;
fresh install Simplified, first-run cleared on login; AgentUpdate
far 64 m in Simplified, 128 m after flip to Extended, 64 m back;
per-account file text round-trips. OpenSim does NOT send
`first_login` — the flag surfaces as null, exactly as designed.

## FIRST XCODE BUILD pins

- The generated header's module name (`LinkpointBase` vs
  `linkpoint_base`) — see `ViewerModeSessionAdapter.swift`.
- `LinkpointBase.ViewerMode.simplified` / `.extended` (enum
  entry spellings) — correct ONLY `coreMode(_:)` if they differ.
- `LinkpointBase.ViewerModeState` (`mode`, `firstRun`) visibility.
- `session.viewerMode.value` (`StateFlow<ViewerModeState>`) and
  `session.loginFirstLogin.value` (`StateFlow<Boolean?>` →
  `NSNumber?`, nil when absent, never false).
- `session.setViewerMode(mode:)` / `session.loadViewerMode(text:)`
  / `session.viewerModeText()` argument labels.
- `ViewerModeSettingsView`'s `loginFirstLogin` wiring from
  `loginViewModel.session?.firstLogin` (already the
  `SessionView` shape — `session.firstLogin == true`).
- The Window-menu `if` gating re-renders when
  `viewerModeStore.state.mode` flips (the store is a
  `@StateObject` in the App struct — confirm the menu picks the
  change up without relaunch; if it does not, the trim falls
  back to the Scenegate startup rule and the pane text changes
  with it).

## Honest limits

- Apple proof pending: no Xcode on this VM, no compile, no run.
- No live leg in the shell: no live `ViewerSession` yet, so the
  sheet, the pane flip, and the menu trim are verified by
  vectors + source pins only — the live leg is the session
  cycle's, once it attaches a session.
- The mode file is per-account, not per-grid: two grids under
  one account share one mode file (the U-51 blacklist precedent
  — a per-grid split is a follow-up if Joe wants it).
- The camera tuning in the defaults bundle is carried, not
  applied: the shell's camera applies it only when the U-61
  camera work lands — the pane says so, and nothing here claims
  a live camera change.
