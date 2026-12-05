# Radar parity — macOS

Mirror cycle 184 (2026-12-05). Android target:
`c1c850b5bcc1471af72180ad7959924179673be6`
"feat(chat): add slash command support to composer"
(Joe, 2026-12-05T21:53:03Z). The Radar parity chunk: slash
commands, Teleport Back/Forward, Auto-Pilot + Follow, friend
add/remove + rights, Set Home, Landmark, TeleportRequest
offers, tappable 5×5 Map, radar tap-to-TP. 16 files,
+2227/−111. Shipped GREEN as v2.0.0.100 (CI #89 + Publish
#100 success, published 2026-12-05T22:03:40Z).

Authoritative audit: `s474-c1c850b5-audit.md` (Android goal
hidden_files; patches in `s474-c1c850b5-patch-*.txt`). This
document is the macOS translation of that chunk — portable
Swift units + this spec, in macOS parameters, never an iOS
copy.

## macOS parameters

- Keyboard-first: slash commands are typed into the docked
  local-chat composer; Return submits. No IME action, no soft
  keyboard, no bottom sheet.
- Teleport history lives in the menu / window chrome
  (History-menu items, ⌘[ / ⌘] — the standard macOS history
  shortcuts — plus toolbar buttons), enabled from
  `canGoBack` / `canGoForward`. Never a bottom-sheet chip row.
- The Map is the 5×5 tile grid in the minimap window,
  CLICKED with the mouse (mouse hit-testing, 24 pt radius).
  Radar tap-to-TP becomes click-to-TP; a click on an avatar
  dot selects that avatar, a click on empty canvas teleports
  (tap-to-teleport mode) or walks there (walk-to mode).
- The adapter is per-SESSION, not per-window: one teleport
  history and one Auto-Pilot shared by every world-view window
  of that session (the same rule as the teleport adapter).

## What landed (macOS files)

| Piece | File | Android source |
|---|---|---|
| Slash parser + `/tp` forms + SLurl | `Linkpoint/MacRadarSlashCommands.swift` | `WorldChatBar.kt` (`parseViewerSlashCommand`, `parseTeleportCommandArg`, `parseLocalChatCommand`, `dispatchChatOrSlashCommand`), `SlurlParser.kt` |
| Teleport Back/Forward state machine | `Linkpoint/MacTeleportHistory.swift` | `ViewerSession.kt` (`recordDepartureForHistory`, `teleportBack`, `teleportForward`), `Models.kt` |
| Auto-Pilot + Follow rules | `Linkpoint/MacAutoPilot.swift` | `ViewerSession.kt` (`startFollowAvatar`, `startAutoPilotTo`, `stopAutoPilot`, `stepAutoPilot`, `agentUpdateLoop`), `Models.kt` |
| Wire codecs (builders + decoders) | `Linkpoint/MacRadarWire.swift` | `Messages.kt`, `Wire.kt`, `Models.kt` (`FriendRights`) |
| Map/radar coord mapping + click-to-TP | `Linkpoint/MacRadarMap.swift` | `MapScreen.kt` (`MapScreenAccessibility`), `PeopleScreens.kt` (`RadarAccessibility`) |
| Session adapter (history + Auto-Pilot + offers + menu) | `Linkpoint/MacRadarSessionAdapter.swift` | `ViewerSession.kt`, `Root.kt`, `PeopleScreens.kt` |
| Aurora normal-transform rule | `Linkpoint/MacAuroraNormalTransform.swift` | `GlesShaderLibrary.kt` (`transformNormal`) |
| This spec | `docs/RADAR-PARITY-MACOS.md` | s474 audit |
| Cycle record | `docs/MIRROR-CYCLE-184.md` | — |

## Slash commands

All forms, with the Android check order preserved:

- `/tp` — coords (`128 64 30`, `128, 64`, `128/64/30`),
  `Region/x/y/z`, `Region x y [z]`, SLurl / `hop://`, bare
  region. Two different defaults, preserved verbatim: a
  SLurl with no coordinates defaults to (128, 128, 30)
  (`SlurlParser` DEFAULT_Z); a bare region name or a
  `Region x y` form defaults to z = 25.
- `/home`, `/gth` → Teleport Home. `/sethome` → Set Home.
- `/landmark`, `/lm [name]` → Landmark (name optional).
- `/follow <name>`, `/lookat <name>`, `/stop`.
- `/shout`, `/whisper`, `/say` (range overrides), `/me ...`
  (stays a plain chat message), `/<channel> <text>`.
- Plain text → SendChat on the composer's range.
- Chat types (verbatim): whisper 0, say 1, shout 2.
- Dispatch: a destination teleport runs asynchronously when
  the caller passes a scope (both macOS composers do — the
  null-scope silent-drop branch is unreachable live); with no
  scope and the same region, it falls back to a local jump.
  A local-coords `/tp` with no z uses the current region z,
  else 30.

## Teleport history

- 32-entry cap on both stacks; 1 m dedupe (a departure
  within 1 m on every axis of the last back entry in the same
  region does not push — but still clears the forward stack);
  a new departure clears the forward stack.
- Back / Forward pop/push symmetrically and teleport with
  `recordHistory = false`.
- The history is recorded on every outbound teleport the
  session itself starts (named-region, lure, home, local,
  by-handle, to-avatar).

## Auto-Pilot + Follow

- Tick 100 ms while active (the agent-update loop delays
  100 ms whenever control flags are set OR Auto-Pilot is
  active, else 1 s).
- Manual movement cancels: any non-zero `setMovement`
  (forward / strafe / up / turn) from anywhere but Auto-Pilot
  idles the controller. Teleport cancels (and halts movement
  first).
- Arrival (walk-to): horizontal distance <= stop distance AND
  |dz| <= 3.5 m. Follow within range: face the target and pause
  until they move again. Target gone: stop with
  "<name> is no longer nearby".
- Fly when |dz| > 4 m; climb/descend while flying when |dz| >
  2 m; forward while beyond the stop distance; fast (run) when
  horizontal distance > 8 m.
- Stop distances: walk-to 2.0 m default (clamped 0.8...10),
  follow 2.5 m default (clamped 1...10).

## Friend ops + Set Home / Landmark

Wire codecs pinned VERBATIM (protocol — never re-invented;
byte-exact field order and sizes, little-endian, UUIDs most
significant first, `str1` = length byte + NUL-terminated
UTF-8):

- `TerminateFriendship` Low 300 → 0xFFFF012C: agentData +
  ExFriendID. Decoder reads AgentID, conditionally skips
  SessionID (present when 32+ bytes remain), reads ExFriendID.
- `GrantUserRights` Low 320 → 0xFFFF0140: agentData + u8(1)
  + friendId + s32(mask). Mask clamped to 1|2|4 (online/map/
  modify). The `1` is the Rights block count — Lumiya has no
  AgentRelated block here.
- `ChangeUserRights` Low 321 → 0xFFFF0141: decoder only —
  AgentID + u8 count + (uuid, s32) pairs. Echo maps
  given/has per direction.
- `CreateInventoryItem` Low 305 → 0xFFFF0131: CallbackID /
  FolderID / TransactionID / NextOwnerMask (default
  0x0008E000) / Type / InvType / WearableType / Name /
  Description. Landmark: assetType 3, invType 3.
- `SetStartLocationRequest` Low 324 → 0xFFFF0144: SimName /
  LocationID (default 1 = Home) / LocationPos / LocationLookAt
  (lookAt from bodyYaw; position defaults 128/128/30).
- TeleportRequest IM dialog 26 (0x1a), fresh session UUID per
  request. Accept sends a lure (`offerTeleport`); refusal sends
  NO packet.
- Landmark name falls back to parcel/region + coords
  ("Parcel, Region (x, y, z)" or "Region (x, y, z)").

## Map / radar geometry

- Tile tap: X scales with the tap, Y flipped (north at top),
  both clamped 1...254.
- Radar canvas: region coords 0...256 ↔ canvas offset with Y
  flipped; canvas taps clamp 0...256.
- Region handle: `(gridX * 256 << 32) | (gridY * 256)`.
- Avatar-dot hit test: nearest dot within 24 pt wins; on an
  exact distance tie the LATER avatar in the list wins
  (Android's `dist <= bestDist` — preserved verbatim).
- Teleport-to-avatar: scene position when known, else coarse;
  1.5 m personal-space offset toward the agent; result
  clamps X/Y 1...255, Z 1...4095.
- Tiles never set a waypoint to another region (the
  cross-region waypoint rule, cycle 81).

## Aurora bit

- A normal must be transformed by the INVERSE-TRANSPOSE of
  the model matrix, never by `mat3(model)` directly — a
  non-uniform scale skews normals under a direct multiply.
  (`mat3(skinMat)` bone application to positions is
  legitimate; only normal transforms go through
  `transformNormal`.)
- The transformed normal is normalized, guarded against a
  zero-length result: 7c1b7849's test pins
  `transformedLength > 1e-5` — at or below 1e-5 yields the zero
  vector, never a NaN.
- In Metal: `normalize(inverse(transpose(float3x3(model))) *
  normal)` with the same 1e-5 guard.
- There are NO `.metal` files in the macOS tree yet and no
  lit/rigged Metal shader to patch — the pure rule lands here
  (`MacAuroraNormalTransform.swift`) and the shader call sites
  are the renderer remainder, next chunk (O184-6).

## The 7c1b7849 delta — QUEUED, not ported

PR #24 merge `7c1b7849` (parents `c1c850b5` + `b82d864b`)
carries the two real release-gate fixes, but CI #91 +
Publish #101 FAILED on two merge-resolution artifacts
(s474 audit §3): the `LocalGridServerTest` reference to the
deleted `circuitSentAt`, and the `nrmLen` vs
`transformedLength` name mismatch. The fixes are one-liners
owned by the hourly sweep / Joe. This cycle records the
semantics as the rule and does NOT port the delta:

- The `.let` UDP fix is the rule: the server must resolve the
  stored peer by agent id on `CompleteAgentMovement` and ack
  the FIRST `UseCircuitCode` to the real address — c1c850b5's
  LocalGrid test resend workaround (resend every 400 ms until
  acked) is NOT copied as a design.
- The `transformedLength` name is the rule for the
  normal-transform guard (see Aurora bit above).

## Known follow-ups (s474 audit §4 — recorded, NOT fixed)

- **F184-1** Landmark synthetic item never reconciled:
  `createLandmarkHere` inserts a local InventoryItem with id
  = transaction UUID; nothing handles the sim's
  `UpdateCreateInventoryItem` reply (Low 267 constant exists,
  no decoder anywhere), so the phantom id stands until an
  inventory refresh, and actions on it would target a
  nonexistent item id. Add the decoder + replace txId with the
  real item id.
- **F184-2** `teleportToAvatar` coarse branch: `tz =
  coarseZ.coerceAtLeast(myZ)` — a user flying above the target
  teleports to their own altitude above the target, then falls.
  Should be the target's z (or terrain height), not
  max(target, mine). `computeDistanceToAvatar` uses raw coarse
  z (inconsistent).
- **F184-3** `teleportBack`/`teleportForward` mutate history
  before the attempt; a failed attempt still consumes the step.
  Move the mutation after success (or restore on failure).
  (Corroborated Dec 5 by the side-chat map check: named-region
  `teleport(regionName)` records history before the name
  lookup, so failed lookups pollute Back/Forward — same family.)
- **F184-4** Auto-Pilot has no stall/timeout: an unreachable
  target is walked toward forever. Add a stall detector or a
  timeout.
- **F184-5** `/follow` / `/lookat` with no name match silently
  do nothing (input cleared). Surface a "Resident not nearby"
  notice like `startFollowAvatar` does.

## What this cycle does NOT do

- No base-seed work (U-67 in flight; Session 2 flag blocks
  base-seed ops) — c1c850b5 lives in the Android trunk core +
  app UI, not base commonMain. No WORK-QUEUE claim.
- No XCTest target (none exists in the macOS project — the
  vectors run as the `vectors.py` R63 Python mirror, the
  established macOS-cycle pattern; a test target is
  first-Xcode-build work).
- No Xcode compile — Apple proof pending (Appetize runs on
  the iOS repo do not cover this repo; the macOS proof is the
  first Xcode build, still open).
- No live-socket tests; no localhost server opened (port
  18777 not needed). No downloads.
- No iOS code, no shared-repo writes. Stranded macOS record
  `c40ef47` stays HELD (not pushed, not re-asked).
- The pre-existing pbxproj defect (ID `...0000012E` shared by
  `AdaptiveQuality.swift` +
  `ChatModernisationSessionAdapter.swift`) is left untouched —
  a loop session's fix.

## Verification

- `vectors.py` R63 plain run (standalone
  `run_r63_macos_radar_parity()`): see
  `docs/MIRROR-CYCLE-184.md`.
- `vectors.py` R63 `--landed` run: TBD — fill after the push.
- Swift balance scanner (via `vectors.py`): all 7 new Swift
  files balanced.
- pbxproj referential validation: all build files resolve;
  the 7 new `...0000013A`–`...00000140` pairs resolve in all
  four places (build file, file ref, group child, Sources
  entry).
- Disk 58 GB free (above the 55 GB floor).

## Open (carried)

- O184-1 first Xcode build pins: the History-menu ⌘[ / ⌘]
  shortcuts, the toolbar button shapes, and the session-cycle
  feed points (the `MacRadarOutbound` seam — the cycle performs
  each outbound — the named-region / landmark launch) are correct-in-file-only
  until Xcode opens the project.
- O184-2 renderer remainder: apply `transformNormal` at the
  lit/rigged Metal shader call sites once those shaders exist
  (O184-6); the `.let` UDP semantics land with the LocalGrid
  port when 7c1b7849 is mirrored (cycle 185).
- O184-3 the five follow-ups F184-1..F184-5 above.
- O184-4 no XCTest target exists in the macOS project (see
  above).
- O184-5 prior open items carried from cycle 183 (first Xcode
  build, world-view wiring, session adapter, live night-sky
  check, PhotoTools placement; base follow-ups F181-B1..B6).
