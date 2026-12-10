# Mirror cycle 421 (macOS) — wearable reconciliation delta

Target: Android `d5c1e82bdc7207393cae339f0ab0c719db3843a9`
(PR #78 merge, shipped v2.0.0.129; parents f237e525 +
18b1c699; core ViewerSession.kt +19/-7, Models.kt -1 blank
line — read exactly via PAT gh.py, STATUS 200) onto cycle
420 (remote fd460965 + record 0fcba06c). Disk 68 GB free.

## Delta (exact, supersedes cycle-420 where noted)

- Session resolver `resolveWearableType`: full-chain
  `resolveItem` (was single-step `resolveLinkedItem`), plus
  AT_LINK branch — state resolver (unresolved wearable link
  code 1...16), else first worn entry matching link-target
  id only, else nil. Guarded 13->body/SHAPE, 5->non-body/
  SHIRT unchanged.
- `isBodyPartItem`: effective 13 OR state-resolved slot is a
  body part, else worn body-part match. Unguarded state
  clause: clothing flags 0 resolves SHAPE and IS a body-part
  item (pre-refused on take-off); clothing with a body-part
  code likewise. d5c did not fix the cycle-420 unguarded
  step-2 quirk — mirrored exactly.
- `takeOffOrDetachItem`: mandatory-body-part PRE-refusal
  (exact notice, label via resolveWearableSlot) before
  anything; wearable attempts target id, then item id only
  if different (no double take-off); else detach target.
- Applied worn record: still-unresolved AT_LINK always
  assetId NULL_UUID (never link target id); else resolved
  assetId ?? NULL_UUID; name blank -> slot label.
- COF replace sweep reads existing COF from the same
  inventory snapshot as the operation (`inv`), not re-read.

## What landed (macOS)

- `Linkpoint/MacInventory.swift` only (no new file, no
  pbxproj change — shared fileRef ...12E defect untouched):
  `resolveWearableTypeSession`, `isBodyPartItem` state
  clause, `TakeOffDecision.takeOff(attemptIds:)` +
  pre-refusal (supersedes cycle-420 takeOffSlot/notWorn),
  `appliedWornRecord`, `cofReplaceSweep` (one snapshot),
  `macNullUuid`, 17 pinned cycle-421 vectors (420 vectors
  unchanged and still valid under d5c).
- Live wiring unchanged: filter tabs already consume
  effective type (cycle 420); wear/take-off/outfit actions
  remain base-verb-gated, policy ready, not faked live.
  macOS parameters only; no iOS shell copy.

## Verification

- swift_balance (vectors.py import) `([], 0)`; independent
  Python goldens for session/state/body-part logic pass.
- No Xcode — Apple proof pending, UNVERIFIED-ON-APPLE;
  vectors pinned, not executed.

## Catch-up

- Base `InventoryItem.flags` exposure + adapter pass-through.
- Base wear/take-off/attach/detach + COF verbs to live-wire
  outfit window/menu actions; RLVa outfit guards.
- Texture-upload half of d9639795 (separate cycle).
- Android decision on unguarded step-2 quirk (clothing
  flags 0 = Shape/body-part) before any shell divergence.

Landed: remote `676cd108ad7391c0981c0cc073131626103e5514`
(parent `0fcba06c`, tree `226bb839ddc4bd4d08a4ed6178cdd5b9b6a6bf57`),
verified by fresh head + commit readback (2 files).
