# Mirror cycle 493 (macOS): PR #149 link-aware outfit actions

Also landed first: cycle 492 push (local 8bbba9e on
record-fill parent; remote was 56402be8 with tree equal to
local parent tree b7101eab — clean chain). Pushed via PAT
GitDB: remote 71fe1816, tree 9003746d verified equal,
PATCH main, heads.py readback; record-fill commit 0319f73
pushed as remote 4f3e4556, tree e2a66763, readback clean.

Android origin read fresh via PAT (PR #149, merge
bc68a81b): Models.kt OutfitActionResult, ViewerSession
typed *Result methods, InventoryActionLogic helpers,
OutfitBomDialogs picker/BoM card. Typed results replace
requireConnected throws: Success(itemCount, detail),
NotConnected, BlockedByRlva, MandatoryBodyPart,
UnsupportedItem, NotWorn, Failed; Boolean methods remain
isSuccess delegates. Mesh (49) joins attachable; links
resolve via target or invType fallback (6/17 -> 6,
22 -> 49); encodeAttachmentPoint masks 0x7F then Add
sets 0x80; picker defaults Add with verbatim helper copy;
BoM removable layers are take-off controls, mandatory
SHAPE/SKIN/HAIR/EYES are non-clickable badges; outfit
folders offer Wear (Replace) and Add.

## macOS credit (already present, not duplicated)

MacWearableType slots/labels/mandatory, MacInventory
resolveItem/linkTargetId/effectiveAssetType incl. invType
fallbacks, MacInventoryAction447 labels, MacOutfitBom447
entries, 449 wear plans, RLVa attach bit.

## Gap landed this cycle

- `MacOutfitAction493` + vectors (pbxproj 264/265): typed
  result + isSuccess, format copy verbatim (blank/whitespace
  fallback), isWearable/isAttachableObject split with mesh,
  findWornWearable link-target match, encodeAttachmentPoint,
  wear/take-off gate precedence (NotConnected > unsupported
  > RLVa; mandatory before RLVa), folder Wear/Add modes +
  success/failure detail strings, picker model, BoM chip
  classification.
- Fix: MacInventoryAction447.isWearableOrAttachable now
  includes mesh 49 (was clothing/bodyPart/object only).
- Live wiring: docked OUTFITS panel renders
  `MacOutfitActionView493` (segmented Add/Replace picker,
  helper copy, Wear (Replace)/Add present-but-disabled,
  mandatory-badge rule, NotConnected copy). macOS
  translation: window-attached sheet + segmented control +
  context menus, never bottom sheet/chips copy.
- Honesty: base has no typed wear/attach/rez verbs (U-67),
  so execution ships disabled; policy is complete for
  when they land.

Catch-up: base typed outfit verbs + live Inventory/Outfits
context menus, attachment point list sheet, BoM take-off
wiring, Xcode build proof.

UNVERIFIED-ON-APPLE (no Xcode); swift_balance clean on all
4 changed Swift files (vectors.py import), python mirror
8/8 vector groups. Base untouched (U-67), iOS repo
untouched, shared Apple STATE.md untouched (iOS leg owns
it this cycle). Disk 65 GB free.

Remote: PENDING.
