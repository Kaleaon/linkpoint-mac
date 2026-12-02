# HUDs on macOS (HUD contract, Joe's directive Dec 1, 2026)

Mirror target: **the shared HUD contract** —
`HUD-CONTRACT.md` (the continual-development goal's hidden
files), normative sources in priority order: Lumiya (the
behaviour Joe named), the official viewer where the two agree,
linkpoint-base as already landed. Where Lumiya and the desktop
viewer disagree, **Lumiya wins** (contract §8). This doc records
what the macOS shell wires against, what it owns, and what is
still the next chunk — in macOS parameters, as a translation of
the shared behaviour, never a copy of the iOS shell (separate
repo, separate parameters throughout).

## Base API surface wired against (read-only; base-seed untouched)

Files read at base-seed HEAD during this cycle, none modified:

- `core/scene/Attachments.kt` — `AttachmentPoint` (56 points,
  ids 0–55; HUD points 31–38, joint `mScreen`, group 9;
  `isHud` = id in 31–38, :83; `HUD_FIRST`/`HUD_LAST` :86-87);
  `AvatarAttachment` (`agentId`, `point`, `objectId`,
  `objectLocalId`, :110-113); `AttachmentStore` (:177) —
  `hudAttachments(agentId:)` (:194) / `worldAttachments(agentId:)`
  (:198) are the core's HUD/world split; `applyObject` (:235)
  consumes the root's decoded point from `SimObject.state`.
- `core/scene/Objects.kt:60` — `SimObject.state`: the update's
  State byte. The point arrives nibble-swapped on the wire —
  `point = ((state & 0xF0) >> 4) | ((state & 0x0F) << 4)`
  (contract §1; verified pairs 31 ↔ 0xF1, 35 ↔ 0x32, 38 ↔ 0x62,
  55 ↔ 0x73). The shell-side decode pin lives in
  `HudSessionAdapter.swift` (`hudAttachPoint(fromStateByte:)`);
  records read back through the store are NOT swapped a second
  time.
- `core/ViewerSession.kt` — `attachments: AttachmentStore`
  (:234), `selfId` (:719), and the U-60 touch surface:
  `touchObject(localId:surface:)` (:2703 — ObjectGrab then
  ObjectDeGrab 50 ms later on the live circuit),
  `grabObject` (:2719) / `moveGrabbedObject` (:2730) /
  `releaseGrab` (:2739).
- `core/net/Messages.kt` — `GrabSurfaceInfo` (:818: uvCoord /
  stCoord / faceIndex / position / normal / binormal, all
  LLVector3 except the face; exactly one entry per grab),
  `objectGrab` (Low 117, :860), `objectGrabUpdate` (Low 118,
  :883), `objectDeGrab` (Low 119, :906). GrabOffset is (0,0,0)
  for a plain click.
- Contract §10 base follow-up (OWED, not landed): base
  `core/scene/Hud.kt` (point defaults, §5 fit, §6 touch, display
  state) — base-seed carries an in-flight item, so this round
  the shells pin the math locally and adopt the base
  implementation when it lands.

## What this cycle landed (macOS shell)

- `Linkpoint/HudPlacement.swift` — framework-free pure Swift
  (the EnvironmentLight pattern): `HudPrimNode` / `HudBounds` /
  `HudFit` / `HudPlacement` —
  - bounds by matrix-stack walk (per prim: translate by
    position, multiply rotation; root transform included;
    ±scale/2 corners accumulated);
  - fit: `size = max(extentY, extentZ)`; if `size > 0.001`,
    `s = userScale / size` on **y/z only** (x unscaled);
    translate(−minPos.x, −centreY + offsetX, −centreZ + offsetY)
    — offsetX → local Y, offsetY → local Z;
  - axis map (x, y, z) → (−y, z, −x); ortho x ∈ [−aspect,
    aspect], y ∈ [−1, +1];
  - the eight HUD points' default positions (contract §1) and
    the §6 touch conversion (viewport **width** normalizes both
    axes, deliberate).
- `Linkpoint/HudSettings.swift` — framework-free settings +
    SwiftUI pane: `MacHudSettings` (`showHudAttachments`,
    contract §7 "Show HUD Attachments", default **true**),
    `HudSettingsStore` (per-account UserDefaults JSON — the
    AnimeshSettings pattern), `HudSettingsView` (a pane of the
    menu-bar Settings window).
- `Linkpoint/HudSessionAdapter.swift` — the only HUD file that
  touches the framework (FIRST XCODE BUILD banner): the State
  byte decode pin; `ownHudAttachments()` /
  `ownWorldAttachments()` mapped from the base store's two
  lists onto `MacHudAttachmentRef` (plain Swift, `isHud` read
  from the base record itself); `HudDisplayState` (the §3
  Lumiya selection model); the §6 click-routing model
  (`MacHudPick` → `MacHudSurfaceInfo` → `MacHudGrabPayload`,
  HUD-first, toggle-gated).
- `Linkpoint.xcodeproj/project.pbxproj` — all three files added
  (file refs + Sources build phase + Linkpoint group), fresh
  ids …70/…71/…72 in the tree's existing id scheme.

## Display model as landed (§3)

- One displayed HUD (linkset root local id) or none. An
  unselected worn HUD renders nowhere.
- '#'-named HUDs are hidden from the selection list (never
  auto-selected, never selectable). Names come from the
  caller's scene/properties layer — the base `AvatarAttachment`
  record carries no name (FIRST XCODE BUILD item); an unknown
  name is treated as visible, never hidden on a guess.
- One visible candidate → auto-selected on refresh. Selecting
  (including re-selecting) resets pan offsets to 0 and scale
  to 1.0. Zoom clamps to [0.4, 1.9]. Detaching the displayed
  HUD clears the selection; detaching any HUD drops it from
  the candidates and the next refresh recomputes bounds from
  what remains.
- Own vs others: the adapter only ever queries the store with
  the session's own agent id. Other avatars' HUD attachments
  are never built, never rendered, never pickable (contract
  §1 — HUD joints exist only for the local agent).

## Click routing as landed (§6)

- `routeClick` runs BEFORE any world/camera handling. Toggle
  OFF (§7) → `.passedToWorld`, no hit-testing at all. A pick
  against the displayed HUD → `.consumedByHud(payload)` and the
  caller must not orbit/drag/world-pick for that click; a miss
  → `.passedToWorld`.
- The payload is exactly one SurfaceInfo:
  `{ FaceIndex, Position = (0, hx, hy), UVCoord = (u, v, 0),
  STCoord = (s, t, 0), Normal = (0,0,0), Binormal = (0,0,0) }`,
  GrabOffset (0,0,0), for ObjectGrab (Low 117) +
  ObjectDeGrab (Low 119).
- After a consumed click the picked HUD's local id is recorded
  in the adapter's session state (`pickedHudLocalId` +
  `lastGrabPayload`) — contract §6's "surface the picked
  object" duty, recorded because this tree has no inspector UI
  yet. No hover tips on HUDs (§6).

## Pinned vectors (checked by computation, contract §5–§6)

- Bounds y ∈ [−0.25, 0.25], z ∈ [−0.5, 0.5] → size 1.0,
  s = userScale; at scale 1.0, zero offsets, the bounds centre
  lands at screen (0, 0) and its z-extent spans NDC [−0.5, +0.5] —
  i.e. the largest side fills exactly half the screen height at scale
  1.0 in the [−1, +1] view (contract §5, corrected 2026-12-01: an
  earlier draft said "full NDC height" — the macOS leg caught the
  discrepancy against §5's own formula; the formula and every other
  vector are unchanged). The implementation follows the pinned
  formula (`s = userScale / size`, y/z only), and the fitted
  z-extent is extentZ × s = 1.0, spanning [−0.5, +0.5]; the
  full-height claim would have needed an extra factor of 2.
    (Settled — no longer an open contract question.)
- Point 35 Center (y 0, z 0), viewport 1080×1920, click at the
  centre (540, 960) → hx = 0, hy = (540 − 960)/1080 = −0.3889.
- Point 32 Top Right (y −0.5, z +0.5), click at (0, 0) →
  hx = −0.5 + 0.5 = 0.0, hy = 0.5 + 0.5 = 1.0.
- State byte: 0xF1 → 31, 0x32 → 35, 0x62 → 38, 0x73 → 55,
  0x00 → 0.

## macOS parameters honoured (translation, not a copy of iOS)

- Settings live in the menu-bar Settings window (⌘,) — the iOS
  app has no menu bar and no Settings window. Keyboard-first:
  Tab order follows the form, Space flips the toggle, Return
  commits, Escape closes the window. No iOS-style sheets, no
  touch targets, no safe areas.
- Mouse-first routing: clicks arrive as viewport pixel
  coordinates from the world view's mouse handling (the §6
  conversion consumes them unchanged); keyboard focus never
  routes a HUD touch — a HUD touch is a mouse click, per the
  contract's "a tap is always script touch" in desktop dress.
- Settings are per-account (keyed by full name), stored as JSON
  in UserDefaults — the AnimeshSettings pattern of this tree;
  the values are viewer settings, never secrets, so
  UserDefaults (not the Keychain) is the right store.

## Wired vs stubbed (honest)

Wired (shell-side, complete against their surfaces):
placement/fit/touch math; the §7 setting + persistence + pane;
the base-store separation reads; the display-state model; the
click-routing model and payload construction; pick recording
in session state.

Stubbed, plainly labelled TODO(first-Xcode-build) in
`HudSessionAdapter.swift`:
- **Live send** — `sendHudTouch` returns false and sends
  nothing. The payload is complete; the send maps onto
  `ViewerSession.touchObject(localId:surface:)` +
  `Messages.GrabSurfaceInfo` once the banner's export
  spellings are confirmed on the first Xcode build.
- **Filament overlay view** — `overlayAvailable = false`; no
  view type exists. This tree has no renderer/world view yet,
  so there is nothing to composite over and no ray picker to
  produce `MacHudPick` (per-face pick + ST is the renderer's).
  The overlay chunk builds: separate Filament View/Scene,
  ortho camera per `HudPlacement`, depth-clear only, displayed
  HUD fitted per §5, clicks fed to `routeClick` first.

## Renderer-side remainder (the NEXT chunk, not this one)

1. **Overlay pass.** The Filament overlay view above; HUD
   prims render ONLY there, world attachments only in the
   world pass (§2); highest detail always, no world-occlusion
   culling for HUD prims. Portrait/narrow aspect: no geometry
   rescale (§4) — pan is the remedy, clamped so part of the
   HUD stays reachable.
2. **Per-face picking.** Ray picking against the HUD linkset
   in HUD space producing `MacHudPick` (face + UV + ST);
   nearest hit wins.
3. **HUD chooser UI.** The affordance when `hasSelectableHuds`
   (list of `visibleCandidates`, pan/zoom controls driving
   `HudDisplayState`) — a desktop popover/floater in macOS
   parameters, not an iOS sheet.
4. **Session-cycle dependencies (open, not invented here).**
   `ViewerSession.connect` wiring (cycle 1's open item) — the
   adapter cannot be constructed until a live session exists.
   The worn-object name source for '#'-hiding (object
   properties in the scene layer). The §10 base `Hud.kt`
   adoption when it lands.

## Verification performed

- **Swift structural scan (no Swift toolchain on this VM):**
  brace/paren/bracket balance with string/comment handling on
  all three new Swift files — see the cycle record for counts.
  API spellings checked against the base files listed above
  with file/line pins.
- **Project file:** pbxproj referentially validated (all ids
  resolve; all three new files in the Sources build phase and
  the Linkpoint group; no id collisions).
- **Vectors:** the §5/§6 pinned vectors above re-derived by
  hand from the landed formulas.
- **Disk:** ~53 GB free at start (below the 55 GB floor) —
  source-only work, no downloads, no clones beyond the local
  seed clone, scratch cleaned.
- **Untouched:** Linkpoint-Android, base-seed (in-flight item),
  the iOS repo/tree, the shared Apple STATE.md, every other
  platform.

## Pending (honest, not hidden)

- **UNVERIFIED-ON-APPLE — no Xcode on this VM.** Nothing in
  this repo has been compiled. The first Xcode build must
  confirm the items in `HudSessionAdapter.swift`'s FIRST
  XCODE BUILD banner (module name, `AttachmentStore` list
  bridging, `AttachmentPoint` property spellings, `selfId`
  optionality, `GrabSurfaceInfo` nested-class spelling,
  `touchObject` labels) plus the cycle-1 items. No live HUD
  leg is claimed: no session, no renderer, no grid leg was
  possible in this chunk.
