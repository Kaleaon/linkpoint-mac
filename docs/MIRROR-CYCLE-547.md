# Mirror cycle 547 — macOS leg (PR #356 inventory multi-select + bulk actions)

Origin: Android PR #356 "feat(inventory): add
multi-select mode and bulk actions" (merge
`b281bbdf`, head `e39e1992`, base `bfc2a50d`,
7 files +2054/-641). macOS head before: `cbf50890`
(cycle-546 record-fill). Flag-held staged c511+c519
items untouched; local mac-seed untouched
(API-only landing).

Android semantics: immutable
`InventorySelectionState` (enter/exit/toggle/
selectAll/clear/retainValid; toggle forces the
mode, clear keeps it, exit clears), bulk
capabilities as the intersection of per-target
actions (Move / Delete to Trash / Wear-Add /
Detach / Share, no-copy transfer flag only when
share is allowed, protected-selection flag),
protected guard for system folders, root, Trash
root (`typeDefault` 14) and Lost & Found root
(`typeDefault` 16), eligible bulk-move
destinations excluding the Trash subtree and every
selected folder's subtree, `BulkInventoryResult`
partial-failure tracking, five sequential bulk ops
(folders before items for move/trash/share) with
progress callbacks and 50 ms pacing (move/trash
only on the UDP fallback when InventoryAPIv3/AIS
is unavailable; wear/detach/share always), one
destructive confirm for bulk trash, verbatim
completion summary, partial failure keeps the
failed ids selected and full success exits.

Credited, not duplicated: cycle 461 inventory
streaming/CRC, 463 buy sheet + safe unpack, 473
tabs/filters/sharing guards, 483 parent-batch
sort, 490 confirm-destructive, 499 Recent/Give,
500 batch fetch. No multi-select state, bulk
intersection, bulk plan/result or menu bulk
actions existed on macOS — that is the gap.

Landed: `MacInventoryMultiSelect547` + pinned
vectors (pbxproj 2DA/2DB) + this doc,
Kaleaon/linkpoint-mac ONLY. macOS translation,
never an Android/iOS copy: plain click replaces,
Command-click toggles, Shift-click selects the
visible range from the anchor, Command-Shift
unions it, Command-A/Escape/Space keyboard
selection, ordered (click-order) selection,
menu-bar/context bulk items present-but-disabled
when not capable, one trash confirm never the
default button, busy gate disables re-entry
synchronously, progress in the key window.

Origin defects not copied: unordered `Set`
selection making resolve/bulk order
nondeterministic (ordered here); busy flag set
inside the launched coroutine so a double-tap can
race a second bulk run; unbounded retained error
list (capped at 20, count exact); session-level
trash guard missing the root-folder check and
bulk move/share with no protected guard at all
(capability gate here covers all five).

Verification: swift_balance ([],0) x2 via
vectors.py import, python replica PASS.
UNVERIFIED-ON-APPLE (no Xcode here).
Catch-up: G-547-mac-1 live SwiftUI/menu wiring +
base bulk verbs; G-547-mac-2 Xcode/Appetize
verdict. Policy only.

Landed on main as `663c522b730ca6b4374eddc9cd49aad74c688feb`
(tree `1e2905a7922b129ff4853e9b1ff77dbe88b9bcf7`, parent `cbf50890`).
