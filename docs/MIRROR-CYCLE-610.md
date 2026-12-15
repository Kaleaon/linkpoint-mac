# Mirror cycle 610 — macOS leg

Target: adversarial probe of the three iOS-origin
(Apple PR #167) defect classes in the macOS contract,
beyond the cycle-609 policy file that already guards
them there: (1) invalid saleType > 0 counted for-sale,
(2) area-kind reverse-substring matching, (3)
localAssetDerender defaulting true. Remote mac head
at start `8fbb43cc` (cycle 609).

## Probe results

1. **saleType — PRESENT, fixed.** No `saleType > 0`
   consumer exists in the mac tree, and labels
   (MacObjectBuySheet, MacInventoryTabsPolicy473),
   the buy guard (`(1...3).contains`), and cycle-609
   `isForSale` all treat 4+ as not-for-sale. But the
   entry points passed invalid values through
   unchanged, ready for any `> 0` consumer to count:
   `parseSaleType(rawNumber: 4/99)` returned 4/99,
   `parseSaleType(rawString: "4"/" 7 "/-2)` returned
   4/7/-2 (Python replica of the pre-fix logic), and
   `saleFieldsAfterObjectUpdate` returned an incoming
   4/500 listing verbatim. Fix in
   `Linkpoint/MacInventoryStreaming.swift`: both
   `parseSaleType` overloads normalize out-of-range
   (outside 0...3, LLSaleInfo EForSale) to 0;
   `saleFieldsAfterObjectUpdate` maps an invalid
   incoming type to (0, 0) and clamps a negative
   price to 0. Wire/CRC paths untouched — inventory
   item saleType still carries the wire byte for CRC.
   Vectors added in
   `MacInventoryStreamingTestVectors.swift`:
   `parseSaleInvalid`, `saleMergeInvalid`,
   `saleMergeNegPrice`.
2. **Area-kind reverse-substring — verified already
   clean.** The only kind-word matching in the tree
   is cycle-609 `areaMatches` (whole tokens only;
   query "a" does not match an avatar entry, "avatar"
   does — replica + 609 vectors
   `area-no-reverse-substring`). Older AreaSearch
   delegates filtering to the base query
   (`includeAvatars`/`includeAttachments` booleans);
   no `"avatar".contains(query)`-style reverse
   substring exists anywhere in `Linkpoint/`.
3. **localAssetDerender default true — verified
   already clean.** No hardcoded-true derender
   outside the 609 defect comment: 609
   `derenderEnabled(storePresentInContainer:)`
   requires the local store, `Capabilities` defaults
   to the empty set, and `MacAreaHit.isDerendered`
   has no default (set from the core DerenderStore).

macOS parameters unchanged — translation, never an
iOS copy: this is shell policy in the existing
inventory-streaming surface, no UI or entitlement
change. #540 remainder: already closed on macOS at
cycle 577 (recorded cycle 598); not touched, scope
not expanded.

## Verification

UNVERIFIED-ON-APPLE: no Xcode on this VM. Swift
balance via fixed Apple `vectors.py` import
(`swift_balance` ([],0) both edited files), Python
replica probe pre-fix (defect reproduced) and
post-fix (all assertions pass), pusher asserts the
pre-fix anchors against the remote head text before
patching. Disk 42 GB, below the 55 GB floor —
source-only, no downloads.

## Gaps / catch-up

- G-610-mac-1: Xcode compile + vector run on
  macosArm64/macosX64 (carries G-609-mac-2).
- G-609-mac-1 unchanged: live wiring of the four
  tool windows + menu bar behind the 609 contract.
