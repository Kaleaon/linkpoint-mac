# Mirror cycle 487 (macOS): shape editor + categorized visual params

Android PR #192 (merge `48c5234575c85df9d58439e7ae7fe68b035681f6`,
head `d1c79096`, base `16132805`, 14 files +2301/-13): LLWearable
v22 shape persistence, categorized visual params, Body Shape
editor. Read exactly via PAT `gh.py` (`pulls/192/files`,
GH_LIMIT=1000000). Linux landed #192 cycle 486; Windows/iOS remain.

## Credited / genuine gap

Cycle 479 `MacShapeSaveBakePolicy` (PR #304) already carries the
v22 codec, SSA route, two-step UpdateAgentInventory and bake
status; 456 RLVa, 422 COF, 420 wearable resolution, 461/473
metadata/permission guards. The #192 residual on macOS:
categorized slider contract, editor decision logic, RLVa shape
gating, UDP-fallback plan, `ShapeSaveResult`. Base untouched
(U-67; slider table + session verbs base-owned).

## Landed (macOS translation, not a copy)

- `Linkpoint/MacShapeEditorPolicy487.swift` — 9 categories
  (SLIDER_CATEGORIES alias), slider spec with wearableParamId
  (default = id) + valueMin/valueMax (missing wire -> 0/1),
  >=80/83 slider pins, unique id/paramIndex, paramIndex in
  [0,249), IDX_EGG_HEAD=102 (id 646), exact-match category
  filter, normalized<->lad float conversion (clamp, negative
  ranges, span<=0/non-finite -> default), dirty = editable
  bytes only (OOB -1), canSaveInPlace, shouldHighlightSaveAs,
  defaultSaveAsName (56+" Copy"/"Custom Shape"),
  sanitizeSaveAsName (63/blank-nil), tab-switch prompt +
  pending-leave resolution, RLVa triple gate
  (canModifyOutfit && canAddOutfit("shape") &&
  canRemoveOutfit("shape")) -> worn item -> modify bit
  (owner+base PERM_MODIFY 0x4000) with exact reason strings,
  Save-As name 63/desc 127/Body Parts folder (typeDefault 13)
  required, create AT_BODYPART -> upload -> equip -> COF
  replace -> appearance sync, upload routes (UpdateAgentInventory
  two-step cap; UDP fallback 333/334/266), cache key
  `wearable_<assetId>`, ViewerAsset `bodypart_id` query,
  outfits sub-view renumbering (appearance 03, studio 04).
  Desktop parameters: resizable Appearance window/inspector,
  category sidebar with counts, slider+stepper pairs, search,
  Cmd-S / Cmd-Shift-S, menu-bar items, unsaved sheet
  (Return/Escape), VoiceOver labels, document-edited dot.
- `Linkpoint/MacShapeEditorPolicy487TestVectors.swift` — 13
  pinned vector groups. pbxproj IDs 254/255.
- UNVERIFIED-ON-APPLE (no Xcode); swift_balance `([],0)` x2 via
  vectors.py import form; python mirror PASS.

## Defects recorded, not copied

1. PR body claims 70 sliders / 11 categories (Arms,
   Extremities); tests pin 9 categories, >=80 sliders. Body wrong.
2. `shouldHighlightSaveAs` logic vs screen's `!canModifyShape`
   only — divergence flagged for host wiring.
3. Unknown category label falls back to Body — mac returns nil.
4. Triple RLVa gate also on Save-As — kept exact, named.
5. Synthetic worn item when inventory lookup misses — mac
   requires a real item.
6. Missing `new_asset` -> old/random UUID fabricated — mac errors.
7. FIFO upload waiter + tx-id asset fallback — mac keys by
   transaction, errors on null.
8. Fetch failure -> fresh default asset silently discards
   unedited params/permissions — mac requires explicit confirm
   (cf. cycle 479).

## Catch-up

Host wiring: Appearance window/inspector adopts the policy
(category sidebar, slider+stepper rows, Cmd-S/Shift-S, unsaved
sheet); base slider table + session verbs (U-67); Xcode vector
run. Windows/iOS #192 legs remain.

Remote: a58b0f2f4fe90c12e35ea449a871356bfe703220, tree df6a86b6e93bbfbf5a2e781295ce90d7c4077705 (verified equal local/remote, parent e6b194e5, 4 files, tmp ref deleted 404).
