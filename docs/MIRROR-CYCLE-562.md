# Mirror cycle 562 (macOS) — inventory give consolidation

Android PR #508 "Consolidate inventory sheet actions and
ViewerSession give paths" (merge e00c5c5b, 21 files
+163/-122) mirrored to Kaleaon/linkpoint-mac only.

## Origin semantics
- One give path: `shareInventoryItem` canonical,
  `giveInventoryItem` delegates, duplicate `giveInventory`
  (notice-and-return-false, force-unwraps) deleted.
- Fresh transaction UUID per offer; the old path reused the
  item id as the IM session id.
- Guards: connected, null/self recipient, link,
  owner-mask transfer, trash, explicit circuit check.
- No-copy removal after send keyed on `!canOwnerCopy`
  (owner mask), not next-owner/base.
- `fromName`: login full name, else self name, else "".
- Localised copied-UUID notice in 9 locales; adaptive nav
  brings the selected/focused item into view when scrollable;
  sheet vs picker attach-label ownership split.
- Prefs-key reorder and test-hygiene files: no behaviour,
  verified no-op for macOS.

## macOS translation
`MacInventoryGiveConsolidation562` + test vectors
(pbxproj 2F4/2F5): menu-bar/context-menu/drag/shortcut
entry points all resolve to the one canonical plan;
transaction minting is bounded and rejects item-id/null/
prior ids so freshness is guaranteed; post-send removal
clears selection only in the sending window; Edit > Copy
UUID (Cmd-C, NSPasteboard.general) with single-pass
localised notice; toolbar/sidebar overflow reveal honours
Reduce Motion. Cycle-499 give decision/suggestions and
cycle-473 masks credited — 499's `sessionIdForIm = item.id`
is superseded by this cycle. Never iOS code/settings.

Defects not copied: blank login name shadowing self name,
probabilistic-only transaction freshness, label
re-substitution in the copied notice, Android dp sizing.

## Verification
swift_balance ([],0) on both new files via vectors.py
import; python replica of the vector logic. No Xcode on
this VM — UNVERIFIED-ON-APPLE.

Catch-up: G-562-mac-1 live wiring (session send dispatch,
menu/context-menu/drag entry points, pasteboard write,
string-catalog entries, nav scroll-into-view in the shell);
G-562-mac-2 Xcode/Appetize verdict.
