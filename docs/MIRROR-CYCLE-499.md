# Mirror cycle 499 (macOS): PR #280 Recent tab + asset-type chips + Give to resident

Android PR #280 "Add inline Recent tab, asset-type filter
chips, and Give to resident sheet" (merge ef4e9a3c, head
96f4ae43, base d92d55df, 14 files +1459/-271;
merge-vs-first-parent 7 files), read exactly via PAT
gh.py (pulls/280, GH_LIMIT=100000) + gh_file.py at the
merge (InventoryActionLogic, Models, ViewerSession).
Android head 9173f6b6 at cycle start.

Origin semantics: inline All/Recent toggle; time windows
Since login / 24h / 7d / 30d (loginTimestampSec set on
connect, cleared on teardown); A-Z / Newest sort;
nine multi-select chips Clothing5 Object6 Landmark3
Notecard7 Texture0 Animation20 Gesture21 Script10
Sound1; unloadedFolderCount + manual-refresh indicator
(zero background crawl); Recent rows with folder
breadcrumb + relative age; canGive/isNoCopy; Give sheet
(nearby/friends/directory/UUID suggestions, no-copy
destructive confirm) over giveInventoryItem
(ImprovedInstantMessage INVENTORY_OFFERED,
encodeInventoryOfferBucket, PERM_TRANSFER 0x2000,
PERM_COPY 0x8000, links/Trash excluded, no-copy removed
locally after send); RLVa @showinv lock preserved.

Credited, not duplicated: cycle-473 scope tabs, single
asset-family filter, permission chips, share guards;
cycle-420 link resolution; MacInventoryState helpers.

## Landed (macOS translation)

- `MacInventoryRecentGive499` + vectors (pbxproj
  276/277): view mode, time-window cutoffs, sort orders,
  nine chips + toggle, unloaded count/indicator,
  recentItems, resolveVisibleEntries, relative age,
  Recent row plan, Give decision + post-send transition,
  resident-suggestion plan, @showinv lock, per-window
  state.
- Desktop: toolbar segmented All/Recent per inventory
  window (multi-window), filter menu/popover with
  checkmarked chips, Table column sort, context-menu +
  menu-bar "Give to Resident..." (Cmd-Shift-G) opening a
  desktop sheet, Escape clears filters. No iOS copy, no
  bottom sheet. Wire send is base/session-owed.

## Defects not copied

1. Since-login with no login timestamp fell back to
   cutoff 0 = all-time — unknown cutoff, no recency claim.
2. Core recentItems included links while the tab path
   excluded them — links excluded consistently.
3. Sort ties fell to iteration order — id tiebreak.
4. No-copy item removed locally unconditionally after
   queueing, no rollback — removal only after a
   successful send.
5. Future-dated items showed "Just now" — nil beyond a
   5-minute clock skew.
6. Blank item names rendered blank — "Untitled item".

Kept as origin semantics (not widened): Clothing chip
is asset type 5 only (not body part 13), Object is 6
only (not mesh 49).

Catch-up: live SwiftUI toolbar/filter/Table wiring +
Give sheet + session send (base U-67), Xcode build /
vector run, directory-search debounce wiring.

UNVERIFIED-ON-APPLE (no Xcode); swift_balance via
vectors.py import; python mirrors in heads.py. Disk 65 GB.

Remote: e6292bca2dfba09bd2fd581129734811a6cc5161, tree
a9d7b7d10a24a4ca8882410786612481a9180e96 verified equal
to local 3df5e4d9 tree, PATCH main 200, parent e5562fe7,
tmp ref deleted 404.
