# Area Search + permanent derender — macOS (design §14 U-51)

Mirror target: **U-51 AREA SEARCH + PERMANENT DERENDER (design
§14)** — CORE LANDED Nov 30, 2026 in linkpoint-base (remote main
`cdd5a778`, local `57b2364`, tree `03b9858d`). Mirror cycle 50
(Dec 1, 2026) lands the macOS shell side.

## Result

Shell side landed in this cycle (see `docs/MIRROR-CYCLE-50.md`
for the landing record): the search floater + the Asset
Blacklist manager + teleport-to / derender / blacklist actions
— the full Firestorm menu is NOT this chunk, by design.

## What the core gives the shell (verified at base f251ca87)

All pins below were re-read from the live base remote
(`f251ca87`) via the GitHub API this cycle — the brief's
`cdd5a778` line numbers have shifted slightly since the core
landed, and the numbers here are the `f251ca87` ones:

- `scene/AreaSearch.kt` (blob `cbcad200`): `AreaQuery` (:22,
  defaults rootOnly=true, includeAvatars=false,
  includeAttachments=false), `AreaHit` (:58), `isAreaCandidate`
  (:75), pure `searchArea` (:96), `DerenderStore` (:141),
  `AssetBlacklist` (:183) with tolerant `serialize()` (:217) /
  `deserialize()` (:232), `candidateAssets` (:261 — sculpt/mesh
  first, then textures, then PBR materials; deduped; sound is
  NOT a candidate).
- `scene/ObjectProperties.kt`: `ObjectProperties` (:19 —
  fullId, ownerId, groupId, masks, name, description) and
  `ObjectPropertiesStore` (:47).
- `ViewerSession.kt` (blob `1188ea69`): `propertiesStore`
  (:673), `derenderStore` (:686), `assetBlacklist` (:696),
  `PROPERTIES_TIMEOUT_MS` 15 s (:84), `MAX_PROPERTIES_IN_FLIGHT`
  762 (:91), `requestObjectProperties` (:2085),
  `searchArea` (:2128), `derender` / `underender` /
  `isDerendered` (:2149–2155), `blacklistAsset` /
  `unblacklistAsset` / `isBlacklisted` (:2163–2169),
  `isHidden` (:2179), `loadAssetBlacklist` (:2183),
  `assetBlacklistText` (:2188), `blacklistedAssets` (:2191).
  `connect()` clears the properties store + the requested set
  + the derender store — NEVER the blacklist (the shell loads
  it after login).
- `net/Wire.kt`: `Msg.RequestObjectPropertiesFamily` (medium 5)
  + `Msg.ObjectPropertiesFamily` (medium 10); `net/Messages.kt`:
  `requestObjectPropertiesFamily` builder + the
  `Incoming.ObjectPropertiesFamily` decode arm. Deliberate
  divergence: properties come via RequestObjectPropertiesFamily,
  NOT Firestorm's ObjectSelect (no selection disturbance).

## Shell scope (this chunk only)

- `Linkpoint/AreaSearch.swift` — pure shell model: `MacAreaQuery`
  (the floater's query, core defaults), `MacAreaHit` (display
  hit — name/owner/description nil when the properties never
  arrived), `MacAreaSearchSort` (name / distance / owner — the
  core returns snapshot order, the shell sorts), and
  `MacAssetBlacklistFile` (the per-account file — see below).
- `Linkpoint/AreaSearchSessionAdapter.swift` — `@MainActor`
  `ObservableObject`: attach/detach, `setAccount`, `search`,
  per-row `fetchProperties`, `teleportTo`, `derender` /
  `underender`, `blacklistAsset` / `unblacklistAsset`, and the
  blacklist persistence. It owns no session state of its own.
- `Linkpoint/AreaSearchView.swift` — the floater window: query
  form, results list with the three actions + per-row fetch,
  and the Asset Blacklist manager. Window menu → Area Search
  (Ctrl+⌘+A); Return submits, Escape dismisses.
- `LinkpointApp.swift`: the `areaSearchAdapter` at app level,
  the `area-search` window, the Window-menu button, and the
  account hook in the login `onChange` (same pattern as the
  minimap adapter).

## The per-account blacklist file (shell-owned)

`~/Library/Application Support/Linkpoint/AssetBlacklist/<account>/asset-blacklist-v1.txt`
— the same Application Support + per-account directory
convention as the waypoint file (`Linkpoint/Waypoints/<account>/`)
and the camera presets, and the same account sanitiser. The
format is the core's line format, pinned in
`MacAssetBlacklistFile`: a `# linkpoint-asset-blacklist v1`
header, then one asset UUID per line, sorted. Names, types, and
dates are NOT in the file. The adapter saves the core's own
`assetBlacklistText()` on every change (the core serializes);
the file layer only reads/writes the text, and its tolerant
`parseIds` (blank lines, `#` comments, malformed lines skipped;
a foreign file reads as empty) is the manager list's read when
no session is attached. The core loads through
`loadAssetBlacklist(text:)` when a session is attached — the
core's own `deserialize` is the authority there.

## Behaviour the shell must not get wrong

- Hiding is TWO mechanisms (F289.1): session-only temporary
  derender keyed by object instance UUID (in-memory, cleared
  on login) + permanent Asset Blacklist keyed by asset UUID
  (per-account file). Never swap the keys.
- Query defaults: rootOnly=true, includeAvatars=false,
  includeAttachments=false. Name / owner-name / description
  are case-insensitive substrings; ownerId is exact; min+max
  distance bound the hit, and unknown distance drops a hit
  only when a distance bound is set.
- A search with no property filter does NOT fetch properties
  for the whole region — its hits carry null properties, and
  the view offers a per-row fetch (`requestObjectProperties`
  on one object, as Firestorm fetches on demand).
- `isHidden(obj)` is the Pass-1 draw-loop predicate: derendered
  OR any candidate asset blacklisted. This chunk builds no
  draw list — the world view, when it lands, skips listed ids.
  Derender enforcement is the shell's Pass-1 draw list, not
  the U-27/U-28 particle/grass paths.
- Avatars are NOT searchable by default (the simulator sends
  no ObjectPropertiesFamily for them); the toggle is honest
  about that in its help text.
- Teleport-to is the current region at the hit's position, via
  the core's `teleport(regionName:x:y:z:)` — the core looks
  the region up on the grid map first and throws when it is
  unknown; the error is shown, never swallowed.
- The Blacklist menu offers the core's `candidateAssets` in
  the core's order and nothing else — the core cannot choose
  which asset for the user, and the shell never blacklists a
  whole object on a guess. Asset names are not shown: the core
  carries no name or type for an arbitrary asset, so the menu
  shows the first 8 hex characters and the manager shows the
  full UUID.

## Open items

- **O-U51-1 — terrain has no core exclusion.** The brief's trap
  ("terrain (VO_SURFACE_PATCH) excluded") does not match the
  core as landed: `PCode` (`Objects.kt:28`) defines no
  SURFACE_PATCH value, and `isAreaCandidate` / `searchArea`
  exclude nothing by pcode — the structural gate is avatar /
  root / attachment only. The shell invents no pcode filter:
  a terrain object carries no ObjectPropertiesFamily, so any
  name / owner / description filter drops it, and a no-filter
  search can list it with null properties. If the core ever
  gains a terrain exclusion, the shell follows it; until then
  this is recorded, not worked around.
- **O-U51-2 — first Xcode build.** The adapter banner lists the
  export spellings to confirm in the generated header
  (`LinkpointBase` module name, `AreaQuery` constructor labels,
  `searchArea` / `candidateAssets` / `requestObjectProperties`
  bridging, `region.value`, `teleport` labels). No Xcode
  compile here — Apple proof pending.
- **O-U51-3 — live ObjectPropertiesFamily reply.** The answer
  path is proven by the core's scripted-socket session test +
  the OpenSim source; a live reply success needs a grid whose
  UDP replies reach the viewer — unobservable in this sandbox.
  The local OpenSim answers HTTP 404 (grid listening).

## Verification

`hidden_files/cycle50-macos-u51-vectors.py` in the Apple goal
(112 vectors, `--landed` mode): base pins re-read from the live
base remote, Swift balance on all touched files, pbxproj
referential validation, file-format round-trip (the Swift
writer's output parsed by a Python re-implementation of the
core's tolerant `deserialize`), adapter/view/doc anchor checks,
and the neighbour re-runs. No Xcode compile here.
