# Animesh on macOS (U-58, design §14)

Mirror target: **U-58 ANIMESH** — the shell-side half for macOS.
The core half landed in linkpoint-base (remote main `2fe32317`,
local `9942442`, tree `6799cbda`; landing record in base
`docs/WORK-QUEUE.md` lines 1983–2045). This doc records what the
macOS shell wires against, what it owns, and what is still the
next chunk — in macOS parameters, as a translation of the shared
behaviour, never a copy of another platform's shell.

## Base API surface wired against (read-only; base-seed untouched)

Base HEAD at this cycle: `e7c58b0` (U-59 claim, main session's —
U-58 code identical to `9942442`). Files read, none modified:

- `core/scene/Animesh.kt` — `ExtendedMeshParams` (0x70,
  `ANIMATED_MESH_ENABLED_FLAG` bit 0); `AnimeshSettings`
  (`allowLeftClick` false, `maxLegalOffset` 3.0, `maxLegalSize`
  64.0, `debug` false — the viewer defaults this shell mirrors);
  `AnimeshObject` (`objectId`, `rootLocalId`, `rig`,
  `rigResolved` — the settled/never signal); `AnimeshStore`
  (flip-only on the root flag; `isAnimesh`, `isAnimeshPart`,
  `noteObject`, `applyRoot`, `removeObject`, `setRig`,
  `markRigResolved`, `clear`).
- `core/scene/Objects.kt:81,96` — `SimObject.extendedMeshFlags`,
  `isAnimeshRoot` (flag bit 0).
- `core/scene/SceneStore.kt:114` — `linkRoot` (walks the linkset,
  stops at an avatar parent; an attached animesh root resolves to
  itself, never to the avatar).
- `net/Wire.kt:44` — `ObjectAnimation = high(30)`, the pose feed.
- `net/Messages.kt:210-217,1676-1679` — `ObjectAnimation` decode
  arm (Sender + AnimationList).
- `core/render/AvatarComplexityGatherer.kt:155` —
  `controlAvatarCost` (the viewer's
  `calculateControlAvatarComplexity`; goldens 2770 — ARC +1250
  base term + 1000 surcharge + 20 child).
- `core/ViewerSession.kt` — `animesh: AnimeshStore` (:240),
  `animeshSettings: StateFlow<AnimeshSettings>` (:509-510, NOT
  cleared on connect/disconnect), `setAnimeshSettings` (:4537),
  `animeshPose(rootId, now)` (:4546), `animeshBounds(rootId, now)`
  (:4557 — nil means draw unculled), `requestAnimeshRig(localId)`
  (:4583 — only while `rigResolved` is false),
  `controlAvatarComplexityFor` / `complexityFor` (:4450-4453 —
  the control map is the `complexityFor` fallback, so a control
  avatar's own cap can fire), `renderDecisionFor` (:4490-4491),
  `renderDecisionInputs` (:4502-4524 — `isControlAvatar =
  animesh.isAnimesh(id)`; the U-57 hiding modes exempt control
  avatars, only the too-slow rule applies).
- `core/render/RenderMode.kt:86-91,176-201,213` —
  `RenderDecision` (FULL / IMPOSTER / SILHOUETTE / HIDDEN),
  `RenderDecisionInputs.isControlAvatar`, `isTooComplex`.

Detection rule (core's, never re-implemented in the shell): the
linkset root's 0x70 extended-mesh flag, a single LE U32
(`LLExtendedMeshParams`, official viewer llprimitive.cpp @
cf586871 :2273–2285). An `ObjectAnimation` naming an object is
only the pose feed, never the detector. Attached animesh roots
cost as control avatars and join the owner's total, never the
attachment list; the U-57 only-myself filter exempts them.

## What this cycle landed (macOS shell)

- `Linkpoint/AnimeshSettings.swift` — framework-free:
  `MacAnimeshSettings` (Swift mirror of base `AnimeshSettings`,
  field for field, default for default), `AnimeshSettingsStore`
  (per-account UserDefaults persistence — the D57.9 pattern, the
  shell owns the file, the core owns the format), `AnimeshWarningLine`
  (the U-57 warning bar's animesh line formatter — the bar itself
  lands with the session cycle), `AnimeshSettingsView` (the
  animesh pane of the app's menu-bar Settings window).
- `Linkpoint/AnimeshSessionAdapter.swift` — the base-service
  surface mapping (the only animesh file that touches the
  framework, beside the login service): `applySettings`,
  `controlAvatars`, `isControlAvatar`, `requestRig`, `pose`,
  `bounds`, `controlAvatarComplexity`, `renderDecision` — each
  mapped onto plain-Swift values (`MacControlAvatar`,
  `MacJointPose`, `MacAnimeshBounds`, `MacRenderDecision`) so the
  renderer never touches Kotlin types. Takes the live
  `ViewerSession` as an init parameter; unusable before a session
  exists, by construction.
- Review fix (found while writing the adapter): cycle 1's
  `LinkpointBaseLoginService.swift` carried an unmatched `#endif`
  (line 140, present since commit `f75a29a`) — a stray
  preprocessor directive with no `#if`, which would fail the first
  Xcode compile. Removed; the file now has no preprocessor
  directives at all.
- `Linkpoint.xcodeproj/project.pbxproj` — both new files added
  (file refs + Sources build phase + group).

## macOS parameters honoured (translation, not a copy of iOS)

- Settings live in the menu-bar Settings window (⌘,) — the iOS
  app has no menu bar and no Settings window; its animesh UI is a
  Preferences screen. Keyboard-first throughout: Tab order
  follows the form, steppers take arrow keys, Return commits a
  typed number, Escape closes the window.
- Multi-window desktop app: the Settings window is a separate
  resizable window, not a sheet on a phone screen; saved per
  account, not per device.
- `platform` stays "Mac OS X" (cycle 1) — never the base default
  "Android". No touch targets, no safe areas, no background-mode
  concerns (animesh is a foreground world-view feature).
- Settings are per-account (keyed by full name), stored as JSON in
  UserDefaults — the same consent/per-account shape as the saved
  accounts; the raw values are viewer settings, never secrets, so
  UserDefaults (not the Keychain) is the right store.

## Renderer-side remainder (the NEXT chunk, not this one)

Recorded here so the next cycle — or the mirror coordinator —
can pick it up without re-deriving it. None of it is faked as
done:

1. **Control-avatar draw.** The world view (Filament on Metal)
   must draw each known animesh root as a control avatar: rigged
   mesh, posed by `adapter.pose(rootId:now:)` every frame, with the
   rig resolved once via `adapter.requestRig(localId:)` while
   `rigResolved` is false. An animesh root is NOT also an
   attachment — the core already skips the attachment path for
   animeshes, so the shell must route on `isControlAvatar`, not
   on parentage.
2. **Animesh bounds culling.** Cull with
   `adapter.bounds(rootId:now:)`; nil means draw UNCULED until the
   mesh arrives or the rig resolves — never culled, never hidden.
   The bound is in the animesh's local space; the world transform
   comes from the scene object.
3. **Settings enforcement.** `allowLeftClick` gates click-through
   on animesh objects (off = pass through); `maxLegalOffset` /
   `maxLegalSize` clamp the rendered position per the core's F58.3
   — the shell applies the clamps where it positions the drawn
   mesh, the core owns the numbers. `debug` draws the overlay.
4. **Animesh UI beyond Settings.** A control-avatar list in the
   world view (name, ARC cost from
   `controlAvatarComplexity`, rig state) and the U-57 warning bar
   consuming `AnimeshWarningLine.overLimitLine` when a control
   avatar exceeds `RenderSettings.maxComplexity`. The bar shows
   the control avatar's OWN cost — never its owner's total.
5. **Session-cycle dependencies (open, not invented here).**
   `ViewerSession.connect` wiring (cycle 1's open item) — the
   adapter cannot be constructed until a live session exists, and
   the Settings window's `onChange` has nothing to apply to until
   then. The animation clock: the core's `animationNow()` is
   private (ViewerSession.kt:2861), so the session cycle must
   define how the shell learns the animation origin — the adapter
   takes `now` as a parameter and must never be handed
   wall-clock time. The `StateFlow<Map<…>>` observation shape
   (`animesh.objects.value` as NSDictionary) and the
   `Uuid.toString()` → `description` mapping are FIRST XCODE
   BUILD confirmations, listed in the adapter's banner.

## Verification performed

- **Swift review (no Swift toolchain on this VM):** brace/paren/
  bracket balance checked mechanically on all eight Swift files;
  API spellings checked against the base files listed above with
  file/line pins; the `NSDictionary` bridging in `controlAvatars`
  and `pose` was rewritten from a Swift-dictionary cast to explicit
  NSDictionary iteration after review (a Kotlin `Map` surfaces as
  NSDictionary — the cast was the weaker spelling).
- **Project file:** pbxproj referentially validated (all ids
  resolve; both new files in the Sources build phase and the
  Linkpoint group).
- **Live grid:** local OpenSim (127.0.0.1:9000) was DOWN at cycle
  start (curl 000) — restored once via
  `~/workspace/opensim-instance/ensure-running.sh`, active + HTTP
  404 at end (the expected signature). No new grid call exists in
  this chunk (settings are shell-local; the ObjectAnimation feed
  arrives over the existing circuit once `connect` is wired), so
  no live animesh leg was possible or claimed. No live-socket
  MockGrid tests — excluded per the mirror rules.
- **Disk:** 55 GB free at start and end — exactly at the floor;
  no downloads, no clones, no installs.
- **Base untouched:** base-seed read-only throughout (U-59 in
  flight there, main session's).

## Pending (honest, not hidden)

- **Apple proof pending — no Xcode on this VM.** Nothing in this
  repo has been compiled. The first Xcode build must confirm the
  items in `AnimeshSessionAdapter.swift`'s FIRST XCODE BUILD
  banner (module name, `ViewerSession` constructor, StateFlow
  observation, `Uuid` description, `AnimeshSettings` init labels,
  enum case spellings) plus the cycle-1 items.
- **No live session yet** — `ViewerSession.connect` is the session
  cycle's work; until it lands, the adapter has no session to
  attach to and the Settings window's `onChange` persists only.
- **Renderer remainder** (above) is the next chunk: control-avatar
  draw, bounds culling, settings enforcement, animesh UI, warning
  bar line — all specified here, none landed.
