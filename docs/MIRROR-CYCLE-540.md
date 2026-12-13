# Mirror cycle 540 (macOS) — PR #329 texture slot registry / BoM baking

Android PR #329 "Unify avatar texture slot registry with
on-demand BoM legacy baking" (merge 7041e78b, head
f06b32f0, base 9173f6b6, 6 files +639/-95), read exactly
via PAT gh.py (GH_LIMIT=1000000). Mirrored to
Kaleaon/linkpoint-mac ONLY.

## What Android did

- Canonical registry of all 45 `ETextureIndex` slots
  (0...44): 34 wearable slots across 15 textured wearable
  types + 11 baked slots; lookups by TE index, wearable
  type, baked layer, and (baked, type).
- Wearable editor catalog derived from the registry,
  fixing shifted SOCKS (12), JACKET (13/14), GLOVES (15),
  UNDERSHIRT (16), UNDERPANTS (17), ALPHA (21...25),
  TATTOO (26...28), UNIVERSAL (29...39) indices.
- Legacy baking 6 -> 11 channels: BoM-only LEFTARM /
  LEFTLEG / AUX1 / AUX2 / AUX3 (6...10), UNIVERSAL on
  every channel, per-channel TE slots derived in
  contributing order, hash prefix
  `linkpoint-legacy-bake-v1` -> `-v2`.
- Scoped slot resolution per (channel, wearable type)
  with per-slot `isAlphaMask`; on-demand BoM composite /
  upload only when a worn UNIVERSAL supplies a valid
  (set, non-invisible) texture — empty BoM channels
  resolve to `IMG_INVISIBLE` with no encode/upload;
  skirt presence counts a valid universal skirt texture;
  missing BoM / no-skirt faces default to `IMG_INVISIBLE`.

## macOS translation

`MacTextureSlotRegistry540.swift` + pinned vectors
(`pinnedVectors540`), pbxproj IDs 2CC/2CD:

- Same registry, derived editor catalog, channel table
  (contributing order pinned — the v2 hash iterates it),
  scoped input planner (contributing -> worn -> slot
  order, unset skipped, alpha-mask flag per slot),
  on-demand BoM decision (reuse-last / invisible-no-
  upload / composite-upload), skirt + missing-face rules.
- macOS parameters: one immutable registry shared across
  windows; Appearance window + detached Texture Slots
  inspector sidebar grouped by baked channel, search
  field, arrow-key navigation clamped at list ends,
  VoiceOver row labels (label, slot, bake channel, alpha
  mask); Avatar menu / menu-bar BoM status and Rebake
  enablement (connected + an active BoM channel). Mouse +
  keyboard, multi-window resizable; no file IO, no
  entitlement/sandbox change.

Credited, not duplicated: cycle 531 MacShapeBomPolicy531
(shape editor + reactive BoM PBR), cycle 536
MacAppearanceBakeCas536 (bake debounce/serializer/CAS),
cycle 538 BoM/bake work, cycle 530 wearable codec,
cycle 488 appearance wire policy.

## Defects not copied

- HEAD lists HAIR as contributing but no hair slot maps
  to the head bake (dead entry). Kept in contributing
  order for v2 hash parity and pinned; scoped head/hair
  resolution is empty, as Android's collect step skips it.
- Android fetches/decodes known-transparent textures as
  composite inputs for ordinary slots; the scoped plan
  drops invisible non-alpha inputs (alpha masks kept).
- Android re-scans validity per channel (fetching
  wearable assets); here validity is one pure pass over
  already-parsed texture maps.

Policy only — SwiftUI wiring (inspector sidebar, search,
Avatar menu status) is catch-up G-540-1; live bake
execution under the cycle-536 serializer is G-540-2.
UNVERIFIED-ON-APPLE (no Xcode); G-540-3 Xcode/Appetize
verdict owed. mac-seed and staged queues untouched;
API-only landing on remote head 4e072512.

Landed: 6bf76cc109ec0bfa8c597d2192190bf01abbc224 (parent
4e072512, tree abf3338f, 4 files +794/-0, PATCH 200,
compare ahead 1/0 readback verified); record-fill docs
Landed line + pbxproj trailing-blank tidy only.
