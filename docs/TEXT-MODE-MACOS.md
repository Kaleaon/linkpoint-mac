# U-60 text-only client mode — macOS shell side (mirror cycle 7, Nov 30, 2026)

Mirror target: **U-60 TEXT-ONLY CLIENT MODE** (design §14,
`NEW-VERSION-DESIGN.md:3024`). Core landed in linkpoint-base
remote main `f6c88047` + record `b061ecda` (suite 1161 → 1189,
+28; live leg LIVE-LEG-OK vs local OpenSim). This chunk is the
macOS shell-side piece: a Swift mirror of `TextModeSettings`
(per-account persistence in the core's v1 format) + a session
adapter for the touch/grab, landmark, gesture/animation verbs +
a text-mode pane in the menu-bar Settings window + the verb UI
as its own resizable desktop window.

## The Radegast model (design §14, U-60 survey)

Radegast 2.54 is a full non-graphical client — chat, IM,
inventory, groups, teleports, search, all without 3D — and the
only route to a screen-reader-usable Second Life. Its surface:
tabs Chat (default on login) / Friends / Groups / Inventory /
Search / Map; File menu (upload, second session,
disconnect/reconnect); World menu (fly, always run, ground sit,
stand, stop animations, busy/away, landmark, teleport home,
display name, parcel/region info, sim restart if owner); voice
via the Audio window; TTS/STT + screen-reader navigation. The
second use case is grid admin / script testing / bot accounts.
The flip-phone line means a lightweight client, not an
SMS/Telegram front end.

Two shells, one core: a native SwiftUI text shell (VoiceOver
largely free from native controls — the accessibility point)
plus a Kotlin/JVM CLI shell (headless/admin/bot half, and the
honest verification vehicle on this Linux VM). **This cycle
lands the macOS text-mode piece, not the full SwiftUI text
shell** — the Chat / Friends / Groups / Inventory / Search /
Map tabs are follow-up. What lands here is the piece the full
shell stands on: the settings, the verbs, and the window they
live in.

## What the core already covers (read-only, base-seed 608cccb)

The survey's finding holds: the base already covers nearly the
whole surface in common code — `chat` / `friends` / `nearby`
StateFlows, `sendChat` / `sendInstantMessage`, the full
group-chat surface, search, inventory fetch + AIS,
teleport / teleportHome / offerTeleport, pay verbs,
sitOnGround / standUp, PendingOffer accept/decline, mute /
profile / voice stores. The U-60 landing added the three gaps
the survey found (all small additive session verbs) plus the
no-asset-fetch session option:

| Core symbol | Base file:line (608cccb) | What it is |
|---|---|---|
| `TextModeSettings` | `core/mode/TextModeSettings.kt` (whole file, 58 lines) | `noAssetFetch: Boolean = false`; `serialize()` → `# linkpoint-text-mode-settings v1` + `no_asset_fetch=`; `parse()` tolerant, fails safe to false |
| `ViewerSession._textModeSettings` / `textModeSettings` | `core/ViewerSession.kt:521-522` | `MutableStateFlow` / `StateFlow<TextModeSettings>`, default `DEFAULT` |
| `updateTextModeSettings` | `core/ViewerSession.kt:2079-2081` | Sets the flow; the shell re-applies the stored value on every connect |
| `touchObject` | `core/ViewerSession.kt:2123-2130` | Grab + de-grab 50 ms apart (the click); `requireConnected()` |
| `grabObject` | `core/ViewerSession.kt:2139-2146` | ObjectGrab, Low 117; held until `releaseGrab` |
| `moveGrabbedObject` | `core/ViewerSession.kt:2150-2157` | ObjectGrabUpdate, Low 118; takes the object's FULL id; sim caps `timeSinceLastMs` at 100 |
| `releaseGrab` | `core/ViewerSession.kt:2159-2162` | ObjectDeGrab, Low 119; same surface as the grab |
| `landmarksFolderId` | `core/ViewerSession.kt:2165-2166` | Landmarks folder id, or null until inventory knows it |
| `createLandmark` | `core/ViewerSession.kt:2179-2193` | CreateInventoryItem 305, AT/IT_LANDMARK 3, zero transaction id; false when the folder is unknown or the name is blank |
| `landmarks()` | `core/ViewerSession.kt:2194-2198` | Landmarks in the folder, from inventory state |
| `teleportToLandmark` | `core/ViewerSession.kt:2200-2203` | TeleportLandmarkRequest, Low 65 |
| `startAnimation` / `stopAnimation` | `core/ViewerSession.kt:2211-2228` | One AgentAnimation (High 5) toggle out; remembered in `ownAnimations` |
| `stopAllAnimations` | `core/ViewerSession.kt:2232-2241` | One batched AgentAnimation turning off own + AO + sim-signaled animations — a pulse, not an AO disable |
| `playGesture` | `core/ViewerSession.kt:2248-2265` | Resolves inventory item → asset id → v2 fetch → play; false + notice when not in inventory / no asset |
| `playGestureAsset` | `core/ViewerSession.kt:2267-2286` | False when the fetch cannot start (no-asset-fetch on, or no ViewerAsset cap yet) |
| `Gesture` / `Gesture.parse` | `core/scene/Gesture.kt:30-101` | v2 gesture format: trigger key/mask, trigger, replaceWith, steps (Animation / Sound / Chat / Wait) |
| `GesturePlayer.play` | `core/scene/GesturePlayer.kt:32-...` | Sequential steps; Wait-for-animation capped at 30 000 ms (F60.1 — a never-re-signaled animation must not hang the gesture) |
| `GestureFetcher` gate | `core/scene/GestureFetcher.kt:18,25,40` | `enabled` gate (D60.4): `request` returns null while no-asset-fetch is on |
| `Messages.objectGrab` | `core/net/Messages.kt:856-876` | ObjectGrab, Low 117, zerocoded; `grabOffset` LLVector3, `surface` Variable |
| `Messages.objectGrabUpdate` | `core/net/Messages.kt:879-899` | ObjectGrabUpdate, Low 118, zerocoded; full UUID + two LLVector3 + TimeSinceLast U32 |
| `Messages.objectDeGrab` | `core/net/Messages.kt:902-913` | ObjectDeGrab, Low 119, Unencoded; same surface as the grab |
| `Messages.GrabSurfaceInfo` | `core/net/Messages.kt:814-833` | `ZERO` = all-zero vectors, face 0 — libomv's `ClickObject(localID)` default |
| `Messages.teleportLandmark` | `core/net/Messages.kt:916-917` | TeleportLandmarkRequest, Low 65; null landmark = home |
| `Messages.createInventoryItem` | `core/net/Messages.kt:1456-1466` | CreateInventoryItem, Low 305; `CallbackID` 0, `nextOwnerMask` 0x7FFFFFFF for landmarks |
| `ViewerSession.scene` | `core/ViewerSession.kt:571` | `SceneStore()` — the text shell's world model, no renderer |
| `SceneStore.snapshot()` | `core/scene/SceneStore.kt:27` | All known objects; `findByFullId` at :52 |
| `SimObject` | `core/scene/Objects.kt:54-56` | `localId: Long`, `fullId: Uuid?`, `position: Vec3` (Math.kt:5 — x/y/z Float) |
| `InventoryItem` | `core/model/Models.kt:110-113` | `id: Uuid`, `name: String`, `description: String`, `assetId: Uuid?` |
| `animationNow()` (private) | `core/ViewerSession.kt:3085` | Player-clock seconds, monotonic — **still private** (standing base follow-up; the line moved from :2861 in earlier trees as the file grew) |

No-asset-fetch gates (D60.4 — downloads only): the fetcher
`enabled` lambdas at `ViewerSession.kt:371-383` (Animation /
Material / Mesh / Gesture) plus the TextureData / SoundFetcher /
AssetFetcher early-returns. ObjectUpdate → SceneStore →
`nearby` keeps flowing while downloads are gated; nothing is
replaced with a placeholder asset.

## What landed (macOS, this cycle)

- `Linkpoint/TextModeSettings.swift` — framework-free Swift
  mirror of base `TextModeSettings`, field for field, default
  for default; `serialize()` reproduces the core's
  `# linkpoint-text-mode-settings v1` format line for line
  (byte-identical for the same value — the closing `"""` on its
  own line leaves the trailing newline the core's `appendLine`
  writes); `parse()` reproduces the core's tolerant rules
  (blank / `#` / unknown-key lines ignored; `no_asset_fetch`
  true iff lowercase `true` or `1`; anything else fails safe to
  false). `TextModeSettingsStore` — per-account file persistence
  in `~/Library/Application Support/Linkpoint/TextMode/<account>/
  text-mode-settings.txt` (D56.5 pattern, same account sanitiser
  as the macro store), `setAccount(_:)` reloads on login change,
  signed-out it holds defaults and writes nothing.
  `TextModeSettingsView` — the Settings-window pane: the
  no-asset-fetch toggle, the per-account line, reset to viewer
  defaults, and the D60.4 footer (downloads only; gesture
  playback needs its asset fetched).
- `Linkpoint/TextModeSessionAdapter.swift` — `import
  LinkpointBase`: `LinkpointBaseTextModeAdapter` taking the live
  `ViewerSession`. `applySettings` / `currentSettings`
  (`updateTextModeSettings` :2079, `textModeSettings.value`
  :521-522); touch / grab / move / release (the surface is the
  core's `GrabSurfaceInfo.ZERO`, passed explicitly because Kotlin
  defaults do not cross into Swift); the drag bookkeeping the
  shell owns (grabbed local id, grab offset, last-move time —
  `timeSinceLastMs` measured here and clamped to the sim's 100 ms
  cap); `landmarksFolderId` / `createLandmark` / `landmarks` /
  `teleportToLandmark`; `startAnimation` / `stopAnimation` /
  `stopAllAnimations` / `playGesture` / `playGestureAsset`;
  `nearbyObjects()` from `session.scene.snapshot()` (the text
  shell's world model, sorted by local id) and
  `fullId(forLocalId:)` (the move verb's resolution step — false
  when the object has no full id yet, never a guessed id).
  Plain-Swift `MacLandmark` / `MacNearbyObject` for the window.
- `Linkpoint/TextModeView.swift` — `TextModeViewModel` (app
  level, like the macro console model: `configure(account:)`,
  `attach(adapter:)`, `resetOnDisconnected()`, three honest
  states) + `TextModeView`, the verb UI as its own resizable
  desktop window: status line, nearby-object list (select one to
  fill the touch field), Touch & grab (local-id field + Touch /
  Grab / Release + drag-position fields + Move while holding),
  Landmarks (create here + list + Teleport), Animations &
  gestures (animation UUID + Start / Stop / Stop All, gesture
  item UUID + Play). Every verb button disabled until a live
  session is attached; every refusal reported in plain words
  (not a UUID, no full id yet, Landmarks folder unknown, gesture
  blocked while text mode is on).
- `Linkpoint/LinkpointApp.swift` — `WindowGroup(id:
  "text-mode")` (Ctrl+⌘+T) + Window-menu "Text Mode" entry +
  `Settings` scene (the menu-bar Settings window, ⌘,) holding
  the text-mode pane — the FIRST pane of the Settings window.
  The text-mode store's account follows the login via
  `onChange`; the Settings pane re-points on appear.
- `Linkpoint/SessionView.swift` — "Text Mode" button beside the
  Macro Console button; Log Out resets the text-mode model too.
- `Linkpoint.xcodeproj/project.pbxproj` — all three new files in
  Sources + group.
- `docs/MIRROR-CYCLE-7.md` — the cycle record; README status.

## macOS parameters (translation, never an iOS copy)

- **Multi-window, menu bar:** the verb UI is its own resizable
  desktop window (Window menu, Ctrl+⌘+T), opened beside the
  session window — not a sheet, not a tab inside a phone layout.
  The Settings pane lives in the menu-bar Settings window (⌘,),
  which the iOS app does not have at all.
- **Mouse + keyboard input:** Tab walks the sections top to
  bottom; Return submits each field; Escape closes the window
  (`.cancelAction` on Close); arrow keys move in the nearby list.
  Drag is a mouse drag: click to grab, move the pointer, mouse-up
  to release — the adapter's `timeSinceLastMs` is measured from
  the pointer moves, clamped to the sim's 100 ms cap. No touch
  targets, no safe areas, no long-press.
- **macOS file-access conventions:** per-account settings live in
  the app's Application Support container
  (`~/Library/Application Support/Linkpoint/TextMode/<account>/`),
  created by the app itself — no new sandbox entitlement, no
  security-scoped bookmark, no user-selected-file dance. The
  settings file is a core-format file the user can read, copy,
  or hand-edit.
- **VoiceOver is the point:** the full text shell's
  accessibility comes from native controls, and this window is
  built the same way — labelled sections, real buttons, real
  text fields, status as text. No custom-drawn controls.
- **What was NOT copied from iOS:** there is no iOS text-mode
  piece yet to copy from (the iOS subagent lands its own this
  cycle, in iOS parameters — a Preferences screen, a sheet-based
  console). The macOS window, the Settings scene, and the
  Application Support layout are macOS-only shapes.

## Traps NOT copied

- **Do NOT treat no-asset-fetch as "no world".** D60.4 is
  downloads-only: ObjectUpdate → SceneStore → `nearby` keeps
  flowing. A text-mode window that showed an empty world while
  the setting is on would be inventing a limitation the core
  does not have.
- **Do NOT fake a gesture play while text mode is on.** The core
  refuses the fetch (`GestureFetcher.kt:40` returns null) and
  `playGestureAsset` returns false — the window says so in plain
  words instead of claiming the gesture played.
- **Do NOT invent a landmark id.** The created item's id is
  sim-assigned and arrives via UpdateCreateInventoryItem / the
  folder's next fetch — the window refreshes the list after a
  create and says the id arrives from the grid.
- **Do NOT send a move for an object with no full id.** The move
  verb takes the full UUID per the template; the adapter returns
  false and the window reports "no full id yet".
- **Do NOT guess the grab offset.** A plain grab sends zero
  (libomv's ClickObject shape); a surface-pick offset is a later
  chunk, not this one.
- **Do NOT re-implement the wire messages, the landmark
  creation, the gesture playback, or the download gates in
  Swift.** Shared behaviour travels via linkpoint-base, always.

## Test vectors

V1 — `serialize()` of the default is byte-identical to the
core's: `# linkpoint-text-mode-settings v1\nno_asset_fetch=false\n`.
V2 — `serialize()` with `noAssetFetch = true` writes
`no_asset_fetch=true`.
V3 — `parse()` of a v1 file round-trips: `true` → true,
`false` → false.
V4 — `parse()` accepts `1` as true and `TRUE` / `True` as true
(core: `lowercase() == "true" || == "1"`).
V5 — `parse()` fails safe: a corrupt value (`no_asset_fetch=
banana`), a missing key, an empty file, and a file of only
comments all parse to `false` — a bad file can never silently
blind the client.
V6 — `parse()` ignores blank lines, `#` comments, unknown keys,
lines without `=`, and surrounding whitespace.
V7 — `parse()` is exact on the key: `NO_ASSET_FETCH=true`
does not set the value (the core matches `"no_asset_fetch"`).
V8 — Move timing: elapsed 250 ms clamps to 100 (the sim's cap);
elapsed 37 ms passes through as 37; the first move after a
grab reports 0.
V9 — `moveGrabbedObject` with no full id returns false and sends
nothing.
V10 — `playGesture` while no-asset-fetch is on returns false
(core: the fetcher gate returns null) — the window reports the
refusal, never a silent no-op.
V11 — `createLandmark` with a blank name returns false; with an
unknown Landmarks folder returns false ("fetch inventory
first").
V12 — Account sanitiser: `a/b\c` → `a-b-c`, empty/whitespace →
`unknown-account`, and the directory never escapes
`.../TextMode/<account>/`.

V1–V7 and V12 are verified by Python transliteration of the
exact Swift functions (same inputs, same check order) — see
Verification. V8–V11 are core behaviour pinned by the file:line
table above (the adapter calls the core verbs, it does not
re-implement them); the live leg waits on a live session.

## Verification

- Base symbols read at local base-seed HEAD `608cccb`
  (remote main `b061ecda`, tree clean) — read-only; base-seed
  untouched, no WORK-QUEUE claim.
- All 19 Swift files brace/paren/bracket-balanced by a proper
  scanner (strings with interpolation + comments + `#if`/`#endif`
  handled); pbxproj referentially validated (all ids resolve;
  all three new files in Sources + group; all 19 Swift files on
  disk have refs + build files).
- Vectors V1–V7 + V12 checked by Python transliteration of the
  exact Swift `serialize` / `parse` / `sanitizedAccount`
  functions — 8/8 pass; the Swift was reviewed line by line
  against the base pins.
- Local OpenSim answering on http://127.0.0.1:9000/ (HTTP 404 =
  grid listening).
- No live leg claimed — no live `ViewerSession` exists in the
  macOS shell yet, and every verb in this chunk is session-local
  until the session cycle wires `ViewerSession.connect`. No
  live-socket MockGrid tests.
- Disk 54 GB free (below the 55 GB floor; source-only, no
  downloads).

## Pending — Apple proof (first Xcode build)

FIRST XCODE BUILD items, in the adapter banner (correct in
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
  Inventory / Search / Map tabs, File + World menus) — the
  window here is the verb surface it stands on.
- Live session attach: the session cycle wires a live
  `ViewerSession` and calls `attach(adapter:)` + re-applies the
  stored text-mode settings on connect.
- Wire the animesh (U-58) and macro (U-59) panes into the new
  Settings window when their stores gain a `setAccount` like
  this one's.
- Surface-pick grab offsets (the grab surface beyond ZERO);
  chat-bar verb entry (touch by name, landmark by command);
  the Kotlin/JVM CLI shell (the other named U-60 shell).
- Standing base follow-up: a public core clock accessor —
  `animationNow()` is still private (`ViewerSession.kt:3085`;
  the line moved from :2861 as the file grew).
