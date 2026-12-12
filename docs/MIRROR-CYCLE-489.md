# Mirror cycle 489 (macOS): reconcile cycle-488 divergence

Canonical pin, independently from Android `f9413493`
(read-only via PAT `gh.py`, contents API) and the viewer
definitions Android cites:

- Baked slots: `AvatarTextureSlots` HEAD_BAKED 8,
  UPPER_BAKED 9, LOWER_BAKED 10, EYES_BAKED 11,
  SKIRT_BAKED 19, HAIR_BAKED 20, LEFTARM_BAKED 40,
  LEFTLEG_BAKED 41, AUX1_BAKED 42, AUX2_BAKED 43,
  AUX3_BAKED 44. This matches LLAvatarAppearanceDefines
  ETextureIndex order (…17 lower underpants, 18 skirt,
  19 skirt baked, 20 hair baked, BoM left-arm/leg/aux
  appended at 40–44). EBakedTextureIndex 0…10 therefore
  maps to `[8,9,10,11,19,20,40,41,42,43,44]`.
- Height: `VisualParams.IDX_HEIGHT = 25 // id=33` — wire
  byte index 25 in the ID-sorted group="0" array (249
  synced params); 33 is the avatar_lad param id, not the
  index.

## macOS verdict: slots right in policy, wrong elsewhere; height wrong

- `MacAppearanceWirePolicy488.bakedIndexToSlotTable`
  already `[8,9,10,11,19,20,40,41,42,43,44]` — verified,
  unchanged.
- Older `MacAvatarTextureSlots`
  (MacPredictiveTexturePreloader) still carried the
  compact `[…,12,19,20,21,22,23,24]` values, so BoM
  sentinel resolution, fallback slots, preloader and
  background-cache baked-slot lists disagreed with the
  policy. Corrected to 19/20/40/41/42/43/44.
- `MacAppearanceWirePolicy488.idxHeight` was 33 (the
  param id). Corrected to wire index 25;
  `heightParamId = 33` added to keep the distinction
  explicit. Test vectors now pin idxHeight/paramId,
  drive size from byte 25, prove byte 33 does not, and
  cross-check the policy table against
  MacAvatarTextureSlots slot for slot.

iOS/Windows `[8,9,10,11,12,19,20,21,22,23,24]` is the
wrong side on slots; iOS/Linux IDX_HEIGHT 25 is right.
Those legs own their repos — not touched here.

UNVERIFIED-ON-APPLE (no Xcode); swift_balance + python
mirror vectors only. Base untouched (U-67).

Remote: a455a44b4d3d1a9845465b814d6981fd145165ce, tree 27088fd850b8059d8d2b1ee7207db50e06082b74 (verified equal local/remote, parent 63b85559, 4 files, tmp ref deleted 404).
