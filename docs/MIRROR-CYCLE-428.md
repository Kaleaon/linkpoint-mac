# Mirror cycle 428 (macOS) — SafeListItem sweep

Target: Android `e2584fd5bd8072965afb53e2838e0ac2734b96fa`
sub-chunk C only (#55), read exactly from the pinned commit
JSON (18 files; C = InfoScreens 22 rows, OutfitsAppearance 2,
Root 1, WorldAoDrawer 1, SafeListItemLayoutTest source-scan
ban) plus SafeListItem.kt at that commit. Sub-chunks A/B
landed cycles 426/427; this closes e2584fd5. Disk 67 GB free.

## Contract (exact, Android C)

- Every remaining raw Material3 `ListItem` row moves to
  `SafeListItem` (Info, Outfits, World AO drawer, Root —
  Root's transparent-container colour is dropped, SafeListItem
  defaults transparent). No behaviour change beyond the row
  component: same headline/supporting/leading/trailing,
  same click targets and test tags.
- Why: Material3's `ListItemMeasurePolicy` can pass a
  negative subtracted width into text layout and throw
  `IllegalArgumentException` (maxWidth >= minWidth) whenever
  leading + trailing + padding exceed the available width
  (#46/#55). `SafeListItemMeasurePolicy` clamps every slot's
  remaining budget to >= 0: available = max(0, width - 2*16);
  leading measured first up to available; trailing up to
  max(0, available - leadingOccupied); content gets
  max(0, available - leadingOccupied - trailingOccupied),
  where occupied = measured width + 12 spacing (absent slot
  occupies nothing). Defaults: horizontal padding 16,
  vertical 10, spacing 12, min height 56; height =
  max(56, tallest + 20) clamped to container constraints;
  trailing right-aligned at max(0, width - 16 - trailing).
  Multi-action rows put a scrollable action row in
  `bottomContent` so text keeps full width.
- Source-scan ban widened: `noRawMaterial3ListItemAnywhereInUi`
  fails on any raw `ListItem(` call (word-boundary regex) or
  `import androidx.compose.material3.ListItem` anywhere under
  `ui/` — previously only ListItem-with-Row-in-trailingContent
  was banned.

## Landed (macOS translation, not a copy)

All in `Linkpoint/MacInventoryView.swift`, already in the
Xcode project — no pbxproj change (duplicate fileRef ...12E
defect untouched):

- `MacSafeListRowPolicy428`: the exact slot-budget math as a
  pure policy (16/10/12/56 defaults, Android measure order,
  unbounded = infinity, negative inputs clamped), plus
  layout-height and trailing-X. 13 pinned vectors
  (`MacSafeListRow428TestVectors`): normal 400/24/28 ->
  content 292; narrow 80/24/60 -> trailing 12, content 0;
  sub-padding container -> all zero; unbounded; bare;
  oversized leading; negative inputs; height floor/clamps;
  trailing placement.
- `MacSafeListRow`: the width-safe row in macOS parameters.
  SwiftUI has no negative-Constraints crash, but a resizable
  window dragged narrow (or large accessibility text)
  squeezes a raw HStack+Spacer+Menu row the same way.
  Leading icon and trailing control keep intrinsic width
  (`fixedSize`), the headline/supporting column takes the
  clamped remainder and truncates (headline 1 line,
  supporting 1-2 lines as Android). Actions stay in the
  trailing Menu / context menu — the macOS analogue of the
  bottomContent rule: never widen the trailing slot with an
  action row.
- Live-wired: the inventory detail list's folder and item
  rows (the direct analogues of Android's InfoScreens
  FolderRow/ItemRow, the largest C surface) now render
  through `MacSafeListRow`, preserving icons, favourite star,
  breadcrumb/subtitle, click action, More menu, and help
  text. Android's other C surfaces have no raw-row analogue
  here: Outfits/AO/root actions already live in menus and
  sheets on macOS, not list rows.
- Source-scan ban, translated honestly: new list rows in
  this shell use `MacSafeListRow`; the raw HStack+Spacer+Menu
  row pattern is banned in MacInventoryView. There is no
  XCTest target in this repo yet, so unlike Android this is
  a documented rule verified by grep, not a shipped test —
  remaining `Spacer()` uses in the file are headers, the
  error line, the empty state, and dialog button rows, not
  list rows.

## Verification

- swift_balance (vectors.py import) `([], 0)` on
  MacInventoryView.swift.
- Budget vectors cross-checked in a Python mirror of the
  policy math (all cases match) — Swift vectors pinned, not
  executed.
- Source scan: `MacSafeListRow` used by both detail rows;
  no raw row pattern remains in the file (grep above).
- No Xcode/swiftc — Apple proof pending,
  UNVERIFIED-ON-APPLE. Row height/padding now follow the
  Android 56/16/10 metrics inside the plain list; visual
  check owed on a real Mac.

## Catch-up

- Adopt `MacSafeListRow` in the other list surfaces
  (presence, camera, gamepad) on their next touch; add an
  XCTest target so the source-scan ban and vectors run in
  CI like Android's; visual pass on row metrics in the
  plain list.

Landed: remote `cd869f2dd3435dcc59bf9b41000e69949aea8260`
(parent `1e82a655`, tree
`6b5cf1d407de20d22c5539d9de4fcf97897a9bad` == local tree),
verified by fresh branch readback.
