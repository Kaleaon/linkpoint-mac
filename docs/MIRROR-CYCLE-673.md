# Mirror cycle 673 — macOS leg

Origin: Android 57444d6d..d70978d5; the genuine user-facing
delta taken this cycle is PR #1093 (merge 57444d6d) Places
drawer landmark management (`PlacesUiLogic`). Base
4e6fe177 (rigging/bounds helpers) has no mac shell surface
this chunk; the rest of the range is R8-withdrawal tooling,
GLES shadow/memory/audio work, and localization — queued,
not faked.

Landed on Kaleaon/linkpoint-mac only:

- `MacPlaces673.swift` — Places policy (tabs with
  Destinations gated on a grid URL, selected-tab fallback,
  teleport/favorites-bar gates, pin detection by id/asset/
  name+description, filter, 63/127 sanitize caps, default
  landmark name, save-here gate, trash presence, link-target
  resolution, library read-only gate) plus the Places
  auxiliary window over the shared inventory adapter.
- macOS parameters, not a drawer copy: own resizable
  `WindowGroup(id: "places")` (720×560), Teleport menu item
  Cmd-Shift-P, click select, Return teleport, Delete key
  trash confirmation, right-click context menu, toolbar
  verbs, rename sheet, searchable filter. Mutations route
  through `MacInventorySessionAdapter`
  (teleportToLandmark / rename / moveToTrash); favorites
  links edit through their backing landmark.
- `MacPlaces673TestVectors.swift`, pbxproj ids 500/501,
  LinkpointApp wiring.

Gaps (catch-up): G-673-mac-1 library-root seam (ancestor
named "Library"; no library root id in mac state yet),
History feed + Destinations URL unwired (History shows
pending, Destinations hidden), create-landmark-here and
pin/unpin verbs absent in the mac adapter, favorites-bar
chrome not rendered, Xcode run owed. UNVERIFIED-ON-APPLE.
