# Mirror cycle 7 — macOS U-60 text-only client mode (Nov 30, 2026)

Mirror target: **U-60 TEXT-ONLY CLIENT MODE**, the core side
landed in linkpoint-base remote main `f6c88047` + record
`b061ecda` (suite 1161 → 1189, +28; live leg LIVE-LEG-OK vs
local OpenSim; the same push restored the U-59 macro code that
the voice-gate commit dropped while keeping the WebRTC gate —
F341.6 repair DONE, seesaw resolved).

## What landed

- Pushed to remote main `(recorded by the follow-up commit —
  see git log "Mirror cycle 7: record pushed sha in cycle
  note")` (local chunk sha below; parent remote head `a1fec4d4`
  read into a variable immediately before pushing, remote tree
  verified == local parent tree — chain verified, no clobber;
  ref PATCH after the expected 422; remote head + tree
  re-verified after the push).
- `Linkpoint/TextModeSettings.swift` — framework-free Swift
  mirror of base `TextModeSettings` (`noAssetFetch`, default
  false): `serialize()` reproduces the core's
  `# linkpoint-text-mode-settings v1` format line for line
  (byte-identical for the same value); `parse()` reproduces the
  core's tolerant rules and fails safe to false.
  `TextModeSettingsStore` — per-account file persistence in
  `~/Library/Application Support/Linkpoint/TextMode/<account>/
  text-mode-settings.txt` (D56.5 pattern, same account sanitiser
  as the macro store), `setAccount(_:)` reloads on login change.
  `TextModeSettingsView` — the Settings-window pane.
- `Linkpoint/TextModeSessionAdapter.swift` —
  `LinkpointBaseTextModeAdapter` taking the live `ViewerSession`:
  `applySettings` / `currentSettings`; touch / grab / move /
  release (ObjectGrab 117 / GrabUpdate 118 / DeGrab 119, surface
  is the core's `GrabSurfaceInfo.ZERO`, passed explicitly);
  mouse-drag bookkeeping the shell owns (`timeSinceLastMs`
  measured here, clamped to the sim's 100 ms cap);
  `landmarksFolderId` / `createLandmark` / `landmarks` /
  `teleportToLandmark` (CreateInventoryItem 305, AT/IT_LANDMARK
  3, zero transaction id; TeleportLandmarkRequest 65);
  `startAnimation` / `stopAnimation` / `stopAllAnimations` /
  `playGesture` / `playGestureAsset` (AgentAnimation High 5, v2
  gesture playback); `nearbyObjects()` from
  `session.scene.snapshot()` + `fullId(forLocalId:)` (the move
  verb's resolution step — false when no full id yet, never a
  guessed id). Plain-Swift `MacLandmark` / `MacNearbyObject`.
- `Linkpoint/TextModeView.swift` — `TextModeViewModel` (app
  level: `configure(account:)`, `attach(adapter:)`,
  `resetOnDisconnected()`, three honest states) +
  `TextModeView`, the verb UI as its own resizable desktop
  window: nearby-object list (select to fill the touch field),
  Touch & grab (local-id field + Touch / Grab / Release +
  drag-position fields + Move while holding), Landmarks (create
  here + list + Teleport), Animations & gestures (animation UUID
  + Start / Stop / Stop All, gesture item UUID + Play). Every
  verb button disabled until a live session is attached; every
  refusal reported in plain words.
- `Linkpoint/LinkpointApp.swift` — `WindowGroup(id:
  "text-mode")` (Ctrl+⌘+T) + Window-menu "Text Mode" entry +
  `Settings` scene (the menu-bar Settings window, ⌘,) holding
  the text-mode pane — the FIRST pane of the Settings window.
  The text-mode store's account follows the login via
  `onChange`.
- `Linkpoint/SessionView.swift` — "Text Mode" button beside the
  Macro Console button; Log Out resets the text-mode model too.
- `Linkpoint.xcodeproj/project.pbxproj` — all three new files in
  Sources + group.
- `docs/TEXT-MODE-MACOS.md` — parity spec: base-surface table
  with file:line pins against base-seed `608cccb`, macOS
  parameters, traps not copied, test vectors V1–V12, pending.
- README status updated.

## Verification

- Base symbols read at local base-seed HEAD `608cccb`
  (remote main `b061ecda`, tree clean) — read-only; base-seed
  untouched, no WORK-QUEUE claim.
- All 19 Swift files brace/paren/bracket-balanced by a proper
  scanner (strings with interpolation + comments + `#if`/`#endif`
  handled — the first pass misfired on `\(` interpolations
  before the scanner was fixed to scan interpolation content as
  code; the multiline-string pre-check was then removed as a
  misfiring belt-and-braces); pbxproj referentially validated
  (58 ids, 0 missing; all three new files in Sources + group;
  19 sources == 19 files on disk).
- Vectors V1–V7 + V12 + the V8 move-timing clamp checked by
  Python transliteration of the exact Swift functions — all
  pass; the Swift was reviewed line by line against the base
  pins.
- Two review fixes before committing: `TextModeSettingsStore`
  kept `directory` / `settingsURL` as computed properties,
  which Swift forbids touching in init before every stored
  property is assigned — made them stored properties set
  alongside the account (the MacroSettingsStore shape); the
  adapter's `landmarks()` / `nearbyObjects()` cast the core
  `List` straight to a Swift array — switched to the
  established NSArray + compactMap pattern from the macro
  adapter.
- Local OpenSim answering on http://127.0.0.1:9000/ (HTTP 404 =
  grid listening). No live leg claimed — no live
  `ViewerSession` exists in the macOS shell yet, and every verb
  in this chunk is session-local until the session cycle wires
  `ViewerSession.connect`. No live-socket MockGrid tests.
- Disk 54 GB free (below the 55 GB floor; source-only, no
  downloads).

## Pending — Apple proof (first Xcode build)

FIRST XCODE BUILD items in the adapter banner (correct in
`TextModeSessionAdapter.swift` only): the module name;
`MessagesGrabSurfaceInfo.zero` (flattened nested-class
spelling); the `KotlinFloatArray` constructor + `setIndex`
accessor; `Uuid.parse(text:)` returning `Uuid?`;
`session.scene.snapshot()` NSArray bridging + `SimObject`
field spellings; `InventoryItem` field spellings;
`textModeSettings.value` StateFlow read;
`requireConnected()` crossing as an NSException (the view
model gates every verb on `isAttached` until a safer shape is
confirmed). No Xcode compile here; no Simulator/device run.

## Follow-up (not this chunk)

- The full SwiftUI text shell (Chat / Friends / Groups /
  Inventory / Search / Map tabs, File + World menus).
- Live session attach (the session cycle wires a live
  `ViewerSession`, calls `attach(adapter:)`, re-applies the
  stored text-mode settings on connect).
- Wire the animesh (U-58) and macro (U-59) panes into the new
  Settings window when their stores gain a `setAccount` like
  this one's.
- Surface-pick grab offsets; chat-bar verb entry; the
  Kotlin/JVM CLI shell.
- Standing base follow-up: a public core clock accessor —
  `animationNow()` is still private (`ViewerSession.kt:3085`;
  the line moved from :2861 in earlier trees as the file grew).
  Do NOT land it — record it.
