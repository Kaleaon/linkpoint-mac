# Mirror cycle 476 (macOS) — shape code zero + link-target fetch gate

Target: Android delta `b1aaaf5a..e8b0e834`, read via PAT
gh.py (GH_LIMIT=10000000 after 1000000 truncated mid-JSON;
STATUS 200, ahead 123, 118 files). The delta is seven PR
merges, not two commits: #144 wearables `51d03681`, #174
notecard/permissions `88a75873`, #212 OpenSim harness
`f79265aa`, #245 lint suppressions `c5ad3e91`, #131 Gradle
verification `d550e35c`, #261 notifications `cbef0480`,
#292 BoM/ARC/VisualParams cache `e8b0e834`. Large, so ONE
bounded sub-chunk: PR #144's classification + fetch gate.
Base untouched (U-67). Disk 65 GB. UNVERIFIED-ON-APPLE.

## Landed (macOS translation, MacInventory.swift)

- `effectiveAssetType`: invType-18 link with body-part code
  incl. SHAPE code 0 -> 13 (was `code != 0` quirk -> 5).
- State `resolveWearableType` = Android's new switch: 13
  body-part code else SHAPE; 5 non-body-part code else
  SHIRT (flags 0 never overwrites SHAPE); unresolved link
  invType 18 code 0...16 (0 IS Shape), else nil.
- `resolveWearableTypeSession` now delegates to
  `resolveWearableSlot` (worn item-or-target first, then
  state), exactly as Android collapsed the two.
- `MacWearableLinkFetch476`: `hasItemFetchCapability`
  (FetchInventory2/InventoryAPIv3 non-blank),
  `needsLinkTargetFetch` (AT_LINK, non-null unloaded target,
  invType not 6/17, not worn with real asset), `wearGate`
  (wearNow / fetchThenWear / couldNotLoad exact notice /
  refuseRlva blanket-first), FetchInventory2 batches of 50
  with top-level agent_id + owner_id=agent.
- Prior vectors that pinned the old quirks updated in place
  (420 slotLinkGoneShape, 421 session/body/take-off/COF);
  new `MacWearableLinkFetch476TestVectors` pinned.
- Desktop parameters: policy for the outfit window / menu
  Wear action (mouse+keyboard, multi-window); no iOS shell
  copied. Live FetchInventory2 POST + async re-wear,
  wearOutfitFolder/wearFolder fetch pre-pass, unresolved-
  link notices/counts, and AgentWearablesRequest-on-null-
  asset transmit remain session/base-owed, not faked.
  PR #59 foundation resolver kept as its historical form.

## Catch-up queued (rest of delta)

- #144 remainder: outfit-folder fetch pre-pass + skipped-
  link notices, wornAttachmentIds reactive set, attachment
  owner/masks on rez, transmit null-asset re-request.
- #174: notecard create timeout (no fabricated item),
  canCopy/canTransfer, giveInventory offer, InfoScreens
  inventory actions (+907/-458), InventoryActionLogic.
- #261: BackgroundNotificationManager (+978) channel/
  deep-link policy -> macOS UserNotifications translation.
- #292: BoM/ARC/VisualParams monotonic version-token cache,
  AvatarAppearance baseColorResolver/hasPbrOverrides scan
  skip, SharedAvatarPoseCoordinator changes.
- #212/#245/#131: OpenSim harness, lint, Gradle PGP/SHA
  verification — Android/CI-specific, no mac shell mirror
  beyond noting; check mac CI equivalents separately.

## Verification

swift_balance ([], 0) via fixed Apple vectors.py import;
git diff --check clean. No Xcode/swift on this VM:
UNVERIFIED-ON-APPLE, vectors pinned not executed.

Landed: linkpoint-mac main `e05533236fed98b83203afb49ddb02356c548f72`
(parent 33a2c737, tree 2b2567be == local, PATCH 200, readback
verified, tmp ref deleted 404-confirmed; includes cycle-475
record-fill lines).
