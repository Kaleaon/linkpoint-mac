# Mirror cycle 463 (macOS) — PR #117B shopping sheets / safe unpacking

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. Builds on remote 53906a17 (461 record).

## Target

Android PR #117B shell half of feature
c99b1162bce17093b26f8553a67c8a32b4bda3db "Stream live
inventory packets with dedicated shopping sheets and safe
unpacking" (12 files, +2015/-122 overall; shell files read
exactly via PAT gh_file.py at feature + parent abbdd3dd and
diffed). Shell only: ObjectBuySheet.kt (new, 478),
ViewerHost.kt unpack verification, InventoryShoppingToolsUi
Unconfirmed banner, WorldActionSheet buy/pay entry points,
InfoScreens refresh + Rez in World, BuildStudioSheet
CONTENTS copy actions, ShoppingSheetsAndUnpackTest.kt.

Credited, not duplicated: cycle-461 macOS core landing
(remote 53906a17; MacInventoryStreaming buyObjectPlan/
buyObjectAsyncPlan, inventoryDeliveries event, CRC) and the
cycle-342 MacInventoryShoppingTools unpack banner/state.
Mac had no buy sheet, no Unconfirmed state, no contents-copy
policy, and no forced folder refresh.

## macOS translation

Resizable desktop sheet, mouse + keyboard (Return confirms,
Escape cancels), menu/context-menu entry points, system
semantic colours, SF Symbols, accessibility identifiers
keeping Android's testTag names, polite live regions. Never
an iOS copy; no 48pt touch floor.

- `MacObjectBuySheet.swift` (new): MacObjectBuySheetLogic
  (formatLinden US grouping, remaining/affordability,
  next-owner perms Copy/Modify/Transfer, delivery summary,
  contents/empty/insufficient/confirm/purchased copy,
  feedback mapping over cycle-461 MacBuyObjectResult,
  asset-type symbols); MacSafeUnpackPolicy (60 ms copy step,
  8 s verify / 250 ms poll / 3 stable ticks, confirmedIds
  filtering pre-existing + wrong-folder deliveries,
  verifying label, zero-confirmed Unconfirmed outcome keeping
  the box, partial-confirmed Done summary, delete-box plan);
  MacContentsCopyPolicy (50 ms copy step, 3 s/200 ms wear
  wait, container-name Prim fallback, copy/copy-and-wear/
  per-item labels, delete-confirm copy, forced-refresh guard,
  Rez in World + unpack detail copy); MacObjectBuySheet view
  (balance strip, contents preview with perms, delivery line,
  insufficient-balance block, Cancel/Confirm Buy) taking
  adapter callbacks for task-inventory/balance/buy.
- `MacInventoryShoppingTools.swift`: MacUnpackProgressState
  gains `.unconfirmed(itemName:reason:boxLocalId:)`; banner
  shows "Copy unconfirmed — box kept in-world" + reason +
  Delete Box button (inventory_unpack_banner_delete_box).
- `MacInventorySessionAdapter.swift`: forceRefreshFolder
  bypassing the loaded guard (fetchFolder extraction);
  deleteUnpackedBox returning the send/idle plan.
- `MacInventoryView.swift`: banner Delete Box wired to the
  adapter; Refresh button (⌘R, inventory_refresh, hidden in
  global search, disabled while mutating) live over the base
  fetch verb; object rows gain disabled Rez in World
  (inventory_sheet_rez_in_world) with its base-verb reason;
  unpack row detail updated to the verify-before-cleanup copy.
- `MacObjectBuySheetTestVectors.swift` (new):
  pinnedVectors463(), 81 checks transcribing
  ShoppingSheetsAndUnpackTest plus the unpack loop, contents
  policy, and refresh guard.
- pbxproj IDs …212/…213 (verified free; the only duplicate
  definition ID remains the pre-existing group …060006…01).

## Gaps

- G-463-1: no macOS world-action / object-details surface
  yet, so the buy sheet (and Android's object_dialog_buy /
  object_dialog_pay entry points) has no live presenter;
  the sheet is callback-driven and ready to present.
- G-463-2: base exposes no shell verb for
  requestTaskInventory, buyObjectAsync dispatch,
  deleteObject, copyTaskInventoryToFolder, or
  rezInventoryItem — onOpen/onConfirmBuy fulfilment, the
  Delete Box send, contents copy, and Rez in World wait on
  that surface (U-67); nothing is faked live.
- G-463-3: no macOS build-studio CONTENTS surface yet;
  MacContentsCopyPolicy is the pinned contract for it.
- G-463-4: first Xcode run must execute pinnedVectors463();
  Apple proof pending.

Verification: swift_balance ([],0) x5 (both new files +
three edited files) via fixed vectors.py import form; python
mirror of formatLinden + verifyTick PASS; vectors pinned not
executed, no Xcode. Disk 66 GB.

Remote: 332c9d2221b5bb71758cac37b800e133477b576e, tree
20912da2b56f290cce92c0278f73acb054fa6155 (verified equal
local/remote, parent 53906a17, 7 files).
