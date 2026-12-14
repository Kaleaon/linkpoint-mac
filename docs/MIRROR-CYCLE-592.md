# Mirror cycle 592 (macOS) — SurfaceInfo wire order, UV/ST, touch normals

Target: Android PR #815 "Fix SurfaceInfo wire order,
UV/ST mapping, and touch normals" (merge `8390a447`,
head `e5033484`, base `65dcc304`, 17 files
+597/-160): one shared `WireWriter.surfaceInfo` emits
the official 64-byte block UVCoord, STCoord,
FaceIndex, Position, Normal, Binormal for ObjectGrab
(Low 117), ObjectGrabUpdate and ObjectDeGrab
(Low 119), normal/binormal as parameters instead of
hardcoded zeros; uv = TextureEntry-transformed
coordinates (`llDetectedTouchUV`), st = raw surface
coordinates (`llDetectedTouchST`) across HUD/world
picking (triangle, OBB slab, default-centre) and the
HUD coordinators; `computeTriangleSurfaceFrame`
interpolates vertex normals (inverse scale, geometric
fallback) and derives the binormal from the UV
gradient dP/dv orthogonalised against the normal;
`ViewerSession` stores normal/binormal on the active
grab so a replaced grab de-grabs with its own frame.

## Audit

At mac main `d84544a3` (1001 paths) there is no
SurfaceInfo, ObjectGrab or picker-frame contract in
this repo. Mirrored to Kaleaon/linkpoint-mac only; no
iOS shell code/settings copied.

## Landed

`MacSurfaceInfo592` + test vectors (pbxproj ids
350/351; parent moved to `547b789f` mid-leg when the
Apple loop landed PR #619 macOS at ids 348/349, so
this landing is built on that head), contract-level:

- Distinct `MacRawST592` / `MacTransformedUV592`
  wrapper types so the pre-#815 uv/st swap does not
  compile; default-centre hit pins raw st (0.5, 0.5).
- `wireBytes()` = the exact 64-byte template order,
  little-endian; `countedWireBytes()` adds the
  one-block count prefix.
- `MacSurfaceFrame592.triangleFrame` (vertex-normal
  interpolation, geometric fallback, dP/dv binormal,
  tangent-plane fallback, degenerate -> zero) and
  `slabFrame` (the OBB axis/sign table).
- Grab lifecycle plans: begin de-grabs a previous
  active grab with its stored frame first, update is
  owner-only with non-negative elapsed, end clears
  local state even disconnected, tap = grab +
  de-grab with identical SurfaceInfo.

## Defects not copied

- Android serialises caller normal/binormal unchecked
  (NaN/non-unit verbatim) — here the frame is
  sanitised to unit/orthogonal or zero, and a
  non-finite position/uv/st fails closed to no bytes.
- Android divides by prim scale unchecked (zero scale
  -> inf/NaN) — here invalid scale/positions/weights
  yield the zero frame.
- Android uv/st are both bare Vec3 — here distinct
  types.
- Android `endTouchObject` still sends ObjectDeGrab
  for a non-active grab — here a non-owner end sends
  and clears nothing.

## macOS parameters

Mouse + keyboard, resizable multi-window, menu bar:
grab starts by mouse click/drag or the context menu's
Touch item in the key window only; one session-global
active grab owned by its starting window (a sibling
window click de-grabs the previous object first);
Escape or closing the owning window ends it. No touch
gestures or safe-area parameters. Sandbox/entitlements
unchanged — no new entitlement, existing
network.client covers the base circuit.

## Verification / catch-up

swift_balance ([], 0) on both new files via the fixed
vectors.py import (read-only); python replica of the
wire/frame/lifecycle logic PASS. No Xcode here —
**UNVERIFIED-ON-APPLE**.

- G-592-mac-1: live wiring — base session bridge
  consumes the plans and counted wire bytes; world/HUD
  pickers feed triangle/slab frames and TE-transformed
  uv into the contract; context-menu Touch + Escape +
  window-close hooks.
- G-592-mac-2: Xcode build + macOS run.
- #540 remainder: still owed — not claimed by this
  cycle.
