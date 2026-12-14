# Mirror cycle 579 (macOS) — Current Outfit + Trash guards (Android PR #609)

Origin: newest substantive Android landing between 507f9c0c
(PR #588) and head 99cec99f — merge PR #609 (head 912f1198,
"Guard Current Outfit and Trash in core and UI inventory
flows", 8f). The range also carries #589/#591/#592/#594/#595/
#596/#597/#621/#284/#601/#600/#602/#603/#604/#605; #609 is the
newest substantive, the rest queue for later cycles. No prior
mirroring of #609 in MIRROR-STATE.md.

Audit at mac head 4dfcd0ad: code search `isCurrentOutfit` = 0.
Cycles 547/562/577 protect root/Trash(14)/Lost&Found(16); no
Current Outfit (type 46) subtree guard existed. Gap closed in
`MacCofTrashGuard579.swift` (+ vectors, pbxproj 322/323).

- COF folder/subtree + COF items: no create-subfolder, rename,
  move, copy, create-link, restore, move-to-Trash, permanent
  delete, or share; bulk-delete protected; excluded from
  move/bulk-move destinations. Properties stays; active
  wearable actions and bulk detach stay (leaving the outfit is
  the exit, never a raw mutation).
- Active item actions hide in Trash and for links resolving
  into Trash; trashed items keep Restore / Delete Permanently
  / Properties.
- Session gate rejects before any dispatch with the origin's
  verbatim reasons (create-in-COF, COF item/folder mutations,
  COF destinations, wear-outfit on COF/Trash subtree).
- COF sync: base outfit resolving to COF emits no
  self-referential AT_LINK_FOLDER and deletes no existing
  base-outfit link; normal item links still emit.
- Toolbar creation + outfit banner gated on COF/Trash/search/
  recent exactly as origin.
- Defects not copied: source-string UI tests, singular-COF
  assumption, unknown/cyclic parent chains failing open,
  failed link resolution enabling actions.
- macOS parameters: menu-bar/context-menu present-but-disabled
  with spoken reason, per-window selection over account-global
  graph, drag not-allowed cursor onto COF, Command-Delete /
  Return follow the gate, 28 pt pointer rows.

UNVERIFIED-ON-APPLE: no Xcode in this sandbox.
Catch-up G-579-mac-1 live wiring (menus/context menu/drag/
session gate/COF sync), G-579-mac-2 Xcode/Appetize.
