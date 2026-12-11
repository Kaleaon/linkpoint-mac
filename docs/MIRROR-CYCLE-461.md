# Mirror cycle 461 (macOS) — PR #117A core streaming/CRC/buy

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. Builds on remote 74002b95 (459 record).

## Target

Android PR #117A core of feature
c99b1162bce17093b26f8553a67c8a32b4bda3db "Stream live
inventory packets with dedicated shopping sheets and safe
unpacking" (12 files, +2015/-122 overall; read exactly via
PAT gh.py, GH_LIMIT=1000000, STATUS 200). Core only:
Models.kt, Messages.kt, Wire.kt, ViewerSession.kt,
InventoryStreamingAndShoppingTest.kt. The 117B shopping
sheets / safe-unpack UI is not in this chunk.

Credited first: MacInventoryItem/Folder/State,
MacWireWriter/MacWireReader, MacPaymentNotice,
MacInventoryShoppingTools (117B shells). Missing: live
packet decoders, merge + delivery event, buy core, RezObject
authentic packing, AIS permissions/sale parsing; mac had no
saleType/salePrice at all.

## macOS translation

Pure value/wire core for resizable session windows; no
touch/safe-area/lifecycle parameters, no iOS copy.

- `MacInventory.swift`: MacInventoryItem gains creator/
  owner/lastOwner/group ids, groupOwned, five masks, sale
  type/price, creationDate, crc32 — Android defaults, so
  existing constructors keep their meaning — plus
  effectiveCrc32 / computeCrc32 (LLInventoryItem::getCRC32,
  LLUUID word-sum, saleType low byte x 0x07073096).
  resolveLinkedItemSession copy preserves metadata.
- `MacRadarWire.swift`: MacWireReader.s8().
- `MacInventoryStreaming.swift` (new): UpdateCreate
  InventoryItem (Low 267) and BulkUpdateInventory (Low 281)
  decoders (callback-ID position differs; signed types;
  null asset -> nil); mergeLiveInventoryUpdate (folder
  preserve rules, item move/sort/crc-fill, touched-folder
  delivery event, empty = no event);
  receivedItemsOrObjectsFolderId (50 -> 6 -> root -> null);
  buyObjectPlan / buyObjectAsyncPlan (disconnected, invalid
  sale, insufficient balance with exact notice text, sync
  Contents returns Sent(base, nil) + folder-creation flag,
  async Contents dest = created folder or base fallback,
  Copy/Original dest = Objects, payment notice, ObjectBuy
  Low 102 + MoneyBalanceRequest Low 313 sends, exact system
  text); saleFieldsAfterObjectUpdate (117A unconditional
  overwrite); rezObjectMessage / rezInventoryItemMessage
  (authentic metadata, null creator/owner -> agent, CRC
  computed pre-substitution as Android passes it);
  parseSaleType / parseCreationDate / aisItemMetadata
  (Android defaults, parsed CRC kept else computed).
- `MacInventoryStreamingTestVectors.swift` (new):
  pinnedVectors461(), 94 checks transcribing the Android
  core test (rez fixture CRC pinned exact 0x7AAD497A,
  UCI/Bulk fixtures, buy assertions) plus merge/AIS/sale.
- pbxproj IDs …210/…211 (verified free, no duplicate def
  IDs among 645).

## Gaps

- G-461-1: live session wiring — base ViewerSession owns
  the socket/SharedFlow (64, DROP_OLDEST) and AIS fetch;
  mac shell must route decoded deliveries + buy plans and
  the Contents folder creation through the session adapter
  once base exposes them. Sync buy disconnected is a plan
  value here; Android sync throws (requireConnected).
- G-461-2: 117B shopping sheets / safe unpack UI is the
  next chunk, not this one.
- G-461-3: first Xcode run must execute pinnedVectors461();
  Apple proof pending.

Verification: swift_balance ([],0) x4 (both new files +
both edited files) via fixed vectors.py import; python
mirror CRC 0x7AAD497A and packet sizes UCI 199 / Bulk 249 /
ObjectBuy 74 / MoneyBalanceRequest 48 PASS; vectors pinned
not executed, no Xcode. Disk 67 GB.

Remote: 7e5678d364e95975cea39e283e90c883d4cad81b, tree
18208d78180e51121ba639d08f308fb45a486604 (verified equal
local/remote, parent 74002b95, 6 files).
