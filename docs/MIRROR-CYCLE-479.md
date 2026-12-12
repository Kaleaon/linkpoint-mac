# Mirror cycle 479 — macOS leg

Android PR #304 "Save edited shapes to SSA grids with live bake
status" (merge 259a70ea1466eed53c544404cff69161e2b1552f, feature
ba4a1e32, 11 files +1831/-81; read exactly via PAT compare
f79265aa...dc38899c; HEAD form at 5bdff57c — later
ViewerSession/Models/OutfitsAppearanceScreen touches are the
#259 COF-batch and #280 inventory bursts, not this contract;
PERM_MODIFY/canModify verified at HEAD Models.kt:98/170).

## Semantics mirrored

- Caps: `UpdateAgentInventory` joins WANTED beside
  `NewFileAgentInventory`.
- `AppearanceSyncState`: idle / uploading / baking / succeeded /
  failed(message, requiresSaveAsNew, retryable), `isActive` =
  uploading|baking, defaults verbatim; reset on connect/logout;
  clear only when settled; disconnected save/sync/rebake emit
  Failed("Not connected to a grid.", retryable) instead of
  throwing.
- LLWearable codec: parse preserves version (default 22),
  permissions and sale_info blocks (tab re-indent), counted
  parameters/textures, null-UUID textures dropped; serialize
  Shape type 0, editable sliders overwrite preserved parameters,
  sorted ids, `%.4f`, name sanitized/truncated to 63, default
  permissions base/owner 7fffffff + next-owner 00082000,
  sale_info not/10.
- Save flow: non-SSA -> AgentSetAppearance; SSA + no-modify worn
  Shape -> refuse (requiresSaveAsNew, not retryable); in place
  via UpdateAgentInventory two-step (item_id LLSD 30s, uploader
  POST 45s, state complete, new_asset/asset_id) when item + cap
  present; else NewFileAgentInventory create (bodypart/wearable,
  asset 13, inv 18, folder 13, "Edited in Linkpoint Body Shape
  Studio"), wear + COF link replacing old Shape; then await
  server bake before Succeeded; bake failure after upload is
  retryable with verbatim copy. ViewerAsset fetch bodypart_id /
  clothing_id, 15s.
- Bake coordinator: Baking on request, Succeeded "Appearance
  baked on grid", all failures retryable (HTTP / blank-message
  fallbacks verbatim).
- UI: progress/success/error banners, Retry vs Save-as-New by
  requiresSaveAsNew, duplicate-tap guard while active, Rebake
  disabled "Rebaking…" while baking, worn-chip quick actions
  (slot line, BoM badge, Modifiable/No-modify, required-body-part
  line, Edit in Body Shape Studio for Shape only, Take Off for
  non-mandatory only), Save-as-New dialog copy verbatim.

## macOS translation

`Linkpoint/MacShapeSaveBakePolicy.swift` +
`MacShapeSaveBakePolicyTestVectors.swift` (pbxproj IDs …238/…239).
Desktop parameters: popover/inspector instead of bottom sheet,
Return/Escape in the dialog, no 48dp/CrystalLoader copy, keyboard
paths share the isActive guard. `canModify` is live on the real
`MacInventoryItem` (cycle 461 metadata). Session verbs (caps,
ViewerAsset fetch, upload POSTs, COF sync, bake request, slider
table) are base-owned (U-67) — policy + pure codec landed,
host wiring owed. Credited: 461 metadata, 473 sharing guards,
420 wearable resolution, 469 transport security (uploader URL
gate).

## Defects recorded, not copied

- Save-as-new inherited the existing permissions/sale blocks
  verbatim — a copy of a no-modify Shape stayed no-modify. mac
  drops preserved blocks on saveAsNew (fresh modifiable defaults).
- Failed ViewerAsset fetch silently dropped unedited
  parameters/textures (host must surface; plan/codec note).
- Missing UpdateAgentInventory silently created + wore a
  duplicate in-place; mac plan names it `duplicateOfInPlace`.
- Coordinator bake events could clobber Uploading/terminal
  states; mac reducer ignores those.
- Missing upload-reply `state` accepted as success on Android;
  name truncation is Characters not bytes; Android UI tests
  assert source strings (mac pins behaviour vectors).

## Verification

swift_balance ([], 0) x2 via vectors.py import; python mirror of
parse/serialize/plan table PASS; pbxproj duplicate-ID scan clean.
No Xcode on this VM — UNVERIFIED-ON-APPLE, vectors pinned not
executed.

Landed: remote 2c1d1bacf6309efdbc60c74edd4e711f9840c31b (parent 8c9399f2, tree 6ebfc779 == local, PATCH 200, readback 5 files incl. cycle-478 record-fill, tmp ref deleted 404).

## Catch-up

- G-479-1: base session verbs (saveAndSyncShape, caps, COF,
  bake) + Body Shape Studio / BoM card host wiring on macOS.
- G-479-2: first Xcode run executes pinnedVectors479().
