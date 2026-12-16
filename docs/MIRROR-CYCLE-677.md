# Mirror cycle 677 (macOS leg)

Origin: Android `59167024..400e4663` — PR #1178 inventory
share picker (IM / profiles / friends) plus PR #1189
gradle/CI fixes (Android-only, not mirrored). Apple
`60772092..7073195e` is a 62-commit Stitch train in the
iOS repo; nothing copied (repo rule). Find Original mac
and the Places adapter verb/feed remain queued.

Landed in linkpoint-mac only:
`MacInventorySharePicker677` policy + desktop sheet and
test vectors, wired into the Xcode project.

- Recipient gate: connected, non-null, non-self only.
- Browse (blank query) vs global search (folders by name,
  root excluded; items by name/description), name-sorted.
- Item eligibility: transferable, non-link, outside
  Trash / Current Outfit / Library; no-copy confirm flag.
- Folder eligibility: unprotected, outside Trash/COF/
  Library, no link or non-transferable descendant;
  no-copy and unloaded-subtree flags.
- macOS sheet: search field (Return shares first
  shareable row, Esc cancels), double-click / Share
  button, blocked rows disabled with reasons, no-copy
  confirmation. Dispatch is by callback; the session
  adapter owns the offer send.

UNVERIFIED-ON-APPLE (no Xcode on this VM).

Catch-up: G-677-mac-1 host wiring (present sheet from
IM/profile/friends, offer-send adapter, libraryRootId
feed) + Xcode run; queued Find Original, Places adapter
verb/feed G-675-mac-1, settings-search localization
G-676-mac-1.
