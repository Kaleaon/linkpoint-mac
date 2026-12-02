# U-79 Live minimap + waypoints — macOS parity spec (mirror cycle 44)

## §0 — What was read

- The U-79 shell spec (Windows loop session 222),
  `u79-shell-spec.md` (790 lines, §§0–17) — the control spec
  this file translates to macOS parameters, never copies.
- Design passage: `NEW-VERSION-DESIGN.md` §14 U-79 (the design
  lead line is still wrong — K-U79-1, O380.1: "Shell over the
  U-25 map data + the U-14 radar surface" mis-numbers both;
  the map data is core-net `MapBlocks` + `MapTiles` and the
  radar feed is `_nearby` / CoarseLocations; landing owns the
  one-line fix, this spec is the record).
- Apple survey: session 353 (`session353-u79-survey.md`,
  F353.1–F353.10, T1–T7, O353.1–O353.8) + companion
  session 380 (`session380-u79-companion.md`, F380.1–F380.9,
  T1–T21) — carried, not re-derived.
- Base pins re-verified live this cycle at base-seed local
  HEAD `9ab9dd4` (remote main `f251ca87` is the U-67 claim,
  unchanged since cycle 43 — U-67 still IN PROGRESS, mirror
  must not claim it):
  - `net/Messages.kt:405` MapBlocks / `:411` MapBlockInfo /
    `:1667` CoarseLocationUpdate / `:1713` MapBlockReply
    (decode `:1717`).
  - `tools/MapTiles.kt:8` around() / `:20` tileUrl /
    `WATER_COLOR 0xFF1B3A5C`.
  - `ViewerSession.kt:113-114` `_nearby` / `nearby` /
    `:3109` applyCoarse / `:2654` avatarRootPosition
    (PRIVATE) / `:5058` teleport(regionName, …) / `:5080`
    teleportHome / `:5132` bodyYawRadians.
  - `model/Models.kt:60` SEE_ON_MAP / `:69` givenSeeOnMap /
    `:75` hasSeeOnMap / `:80` NearbyAvatar.
  - ZERO waypoint / marker / ping / beacon types in
    `commonMain` (re-grepped this cycle — the only "ping"
    hits are the circuit start-ping, `pingFrame`, and the
    Ping RTT diagnostics string; no ping model).
- No U-79 queue item exists (WORK-QUEUE.md 0 mentions —
  G-U79-10). No U-79 base half exists. Do NOT claim one.
- macOS shell state read live: NO U-75 ping surface and NO
  U-78 party surface exist in the macOS shell yet (word-boundary
  grep for `ping`/`party` finds only PingInterpolate); NO map
  surface at all (no MAP tab, no `lp_map`/`lp_nearby`/
  `lp_region`/`lp_ping` consumption anywhere). The U-79 piece
  is therefore model + adapter + window + persistence + spec +
  vectors, with feed seams for U-75/U-78 — it invents no feed.

## §1 — What U-79 is on macOS

The same layer as the WinUI spec (§1): a persistent waypoint,
a party marker distinct from a friend dot, a ping pin (U-75),
a route/bearing line, off-region dots on the minimap itself —
on top of the SL Mini-Map floater's shape (View > Mini-Map,
Ctrl+Shift+M): realtime position, yellow dot + cone of light
for self, zoom Close/Medium/Far, green dots for other
residents with altitude shape, yellow dots for nearby friends,
hover for a name, right-click a dot for the profile,
double-click to teleport, cyan/fuchsia/dark-grey object
blocks, red when the region is offline.

macOS translation decisions (D-U79-M1–M8 — this spec's own
calls, the mirror's work):

- **D-U79-M1 — host:** the minimap is a resizable desktop
  window (Window menu → Minimap, Ctrl+⌘+N; session-screen
  Minimap button), NOT a floater and NOT a 300×300 px fixed
  strip — the WinUI strip is a fixed-size shape, not a macOS
  one. The M2 strip lives in this window until the MAP tab
  lands; the window IS the minimap surface meanwhile. The
  M3 corner overlay over the 3D view is specified-not-built
  (D-U79-2) — the 3D view does not exist yet.
- **D-U79-M2 — keyboard-first:** Tab walks the controls top
  to bottom; the zoom picker is arrow-key operable; the
  marker list is arrow-key navigable with Return to select
  (the selected row shows the name — the hover name, as a
  row); Return activates the focused button; Escape closes.
  No touch targets, no safe areas, no sheets. Ctrl+⌘+N is
  free (L/T/C/P/M/R are taken by the other windows).
- **D-U79-M3 — the canvas is square and grows with the
  window** (aspect 1:1, min 240×240): the geometry uses the
  smaller dimension, so the north-up mapping, the edge
  circle, and the bearing line hold at every window size.
- **D-U79-M4 — vector background always in M2:** the macOS
  shell has no tile fetch yet (no MAP tab surface owns it),
  so the view draws the vector fallback (water colour +
  border + name label) on every grid, and the status line
  says so honestly. The tile fetch lands with the MAP tab
  (G-U79-8) — the minimap never fetches through the
  GetTexture cap in M2 (map spec §6.4).
- **D-U79-M5 — waypoint persistence:** the per-account file
  is pinned for macOS — `~/Library/Application
  Support/Linkpoint/Waypoints/<account>/waypoint-v1.json`
  (see §6) — the same Application Support + per-account
  directory convention and the same account sanitiser as the
  camera presets (`Linkpoint/Cameras/<account>/`) and the
  controller mappings (`Linkpoint/Controller/<account>/`).
  The claim decides persistence (O353.5, G-U79-4); if it
  decides session-only, the store's save/load call sites are
  removed and the store is session-local — the file, its
  name, and its format stay the record of what was proposed.
- **D-U79-M6 — colours are view-local:** friend filled
  circle `#009E73`, other-resident hollow diamond `#D55E00`
  (the U-74 cue table's radar rows); self yellow dot + white
  ring + `YOU` (the SL legend); party purple double ring +
  `LEADER` word; ping pin orange + type word; waypoint flag
  red. The SHAPE + label carries the meaning, never colour
  alone (U-74 F347.5).
- **D-U79-M7 — no keyboard coordinate entry:** the spec's
  set paths are map tap / full-map tap / chat link /
  promoted ping — no keyboard coordinate entry exists in
  the spec, so none is invented. Keyboard-first means every
  control is reachable and operable from the keyboard, not
  that every mouse path has a keyboard twin.
- **D-U79-M8 — the MARKERS section lives in the text-mode
  window** (TextModeView, after "Nearby objects"), reading
  the same per-session adapter as the minimap window. The
  U-60 text shell's Chat / Friends / Groups / Inventory /
  Search / Map tabs are follow-up, not this chunk.

## §2 — Controls (macOS, translating the WinUI §2 table)

| Spec element | macOS control | Real behaviour |
|---|---|---|
| Minimap canvas | SwiftUI `Canvas` in the minimap window (square, resizable) | Live markers per §5; vector background per §4.6; click sets the waypoint (§6.2); double-click sets only (§6.4) |
| Zoom CLOSE / MEDIUM / FAR | Segmented `Picker` | Fixed spans 64 / 128 / 256 m (D-U79-3); default MEDIUM 128 m; span reads in the status line (`span 128 m`); SL spans unpinned (O353.2 — G-U79-1) |
| ROTATE toggle (north-up / facing-up) | `Toggle` ROTATE, shown disabled | **M3-gated, shown disabled in M2** with `Rotate arrives with the 3D view — no heading source yet.` (D-U79-4; `bodyYawRadians` :5132, compass convention unverified) |
| Self marker | Canvas circle + `YOU` | §5.1: plain dot in M2 (no arrow, no FOV wedge — no heading source); arrow + wedge arrive with the heading in M3 (D-U79-5) |
| Friend / other / party markers | Canvas shapes + name on select | §5.2–§5.4: shapes, never colour-only; altitude `^`/`v` marks (10 m proposal, O353.3) |
| Ping pins | Canvas pin glyph + type word | §9: the U-75 adapter's output; transient 8 s; a person-ping is a snapshot, never a live track |
| Waypoint flag + bearing line + distance | Canvas flag glyph + line + `WAYPOINT · … · <N> m` row | §6: one slot (D-U79-S5); bearing line is a straight line in v1 |
| Edge arrows (off-map markers) | Canvas triangle at the edge circle + `<N> m` label | §5.5: clamped to the edge circle with the distance in the label |
| WAYPOINT row | Text + `CLEAR WAYPOINT` button | §6.5: `WAYPOINT · <sender> <TYPE> <x, y, z> · <N> m`; TELEPORT TO WAYPOINT does not exist until the verb lands (D-U79-8) — the row never offers TELEPORT |
| Minimap status line | Text | Real text only: `live minimap · span 128 m · north-up` when live; `vector grid — no map tiles on this grid` when no tile is available; `Not connected` while disconnected; never a mock count |
| Text mode MARKERS section | Rows in the text-mode window (§10) | The U-60 shape: waypoint + markers with distance + bearing as numbers; no drawing |

The minimap window carries no separate screen code — it is
the U-79 surface, titled "Minimap". No LCARS panel geometry
is invented for it; the window is a plain resizable desktop
window in the shell's existing window family.

## §3 — Data the shell may show — and where each comes from

Same table as the WinUI spec §3, with the macOS feed points
(the adapter's `MacMinimapFeed` — plain-Swift values the
session cycle feeds once a live `ViewerSession` exists):

| Shown | Source | Notes |
|---|---|---|
| Self position `<x, y, z>` | `RegionInfo.position` (`lp_region_json`) | `null` → the self marker is omitted, never `128, 128, 26` by default |
| Current region name + handle | `RegionInfo.name` / `.handle` (`lp_region_json`) | Handle is the waypoint's region key; grid coords derive as `(handle ushr 32)/256`, `(handle and 0xFFFFFFFF)/256` |
| Nearby avatars (id, name, x, y, z, distance) | `_nearby` via `lp_nearby_json` | `NearbyAvatar` :80 — x/y/z ints, z already ×4 to metres; sorted by distance; refreshed on `LP_EVENT_NEARBY` (kind 3) + the 1 s poll (§4.7) |
| Self root position (others' join) | `avatarRootPosition(id)` :2654 | `_nearby`-backed, PRIVATE — the adapter consumes its result via the `nearby` flow, never re-derives it |
| Region tile image | `MapTiles.tileUrl(x, y)` per tile (§4.6) | SL grids only; NOT fetched in M2 (no MAP tab surface owns the fetch — D-U79-M4) |
| Region tile (vector fallback) | `MapTiles.WATER_COLOR` (`0xFF1B3A5C`) + tile border + name label | Always in M2 on macOS; on OpenSim it is the normal rendering |
| Region blocks (name, access, agents, mapImageId) | `MapBlockInfo` via `lp_map_snapshot_json` | `mapImageId` is carried, never fetched — the GetTexture route is out of M2 |
| Own waypoint | `lp_ping_json`'s `waypoint` field (U-75 §8) | One owner per key (audit C10) — the minimap reads the U-75 getter when it lands, it does not mint a second waypoint getter (§12); until then the adapter's store is the only slot |
| Live pings | `lp_ping_json`'s `pings` array (U-75 §8) | Transient slots; expiry from `expires_at_ms` on the 1 s poll |
| Party members + leader | U-78 party snapshot (party getter, U-78 §12 shape) | Positions come from `_nearby` joined on member id — never a second feed (§8) |
| Friend map rights | `Friend.givenSeeOnMap` / `hasSeeOnMap` (`Models.kt:69`/:75) | Bit 2, needs the online bit with it (§8, U-78 §9 rule) |

**No other position data exists in the shell.** There is no
off-region avatar feed — CoarseLocations covers the current
region only. A cross-region waypoint carries a region name +
a bearing line, never a dot (§6.3).

## §4 — The minimap

### 4.1 Geometry (survey F353.6, T1–T3 — carried, not re-derived)

- Region 256×256 m; CoarseLocation axes are u8 (0–255, 1 m
  steps), z ×4 to metres; region handle is
  `((blockX*256)<<32)|(blockY*256)`; local teleport position
  is float x/y/z in region-local metres.
- North-up mapping: `px = centre + dx*scale`,
  `py = centre − dy*scale` (north is +y, screen y flips).
  Rotate mode (M3) rotates the offset by −heading so facing
  is up (survey T2: heading 90° → north marker appears
  screen-right).
- Zoom is a span in metres (whole region 256 m at the widest).
- Bearing is `atan2(dx, dy)` from north, clockwise (survey
  T4: (128,128)→(200,200) = 101.82 m, 45° NE; due-west = 270°).
- Off-map markers clamp to the edge circle with the distance
  in the label (survey T3: span 64 m, marker 100 m east →
  clamped at the edge circle with label "100 m").

### 4.2 Zoom (D-U79-3)

Three fixed spans — CLOSE 64 m, MEDIUM 128 m, FAR 256 m —
as the adapter's constants, default MEDIUM. The exact SL
Close/Medium/Far metre spans are unpinned (O353.2, G-U79-1):
if the claim pins different values, the three steps change
to the SL values and this section is corrected then. The
shell never presents its steps as the SL values. Zoom is a
span change only — it never re-fetches tiles (there is no
tile fetch in M2) and it re-clamps the edge arrows against
the new span.

### 4.3 Rotate (D-U79-4)

North-up only in M2. The ROTATE toggle is shown disabled
with the honest line `Rotate arrives with the 3D view — no
heading source yet.` The heading source is the M3 claim
item: derive a compass heading from
`ViewerSession.bodyYawRadians` (:5132, 0 faces east) and
record the convention then. The shell never rotates the
minimap by a guessed heading, and never shows a north
indicator pointing anywhere but north in M2. The rotate
math (T2) is pinned in `MinimapGeometry.rotate` so the
heading claim has the exact math to verify against — the
M2 view never calls it.

### 4.4 Self marker (D-U79-5)

M2: a plain filled dot + `YOU` label — no arrow, no FOV
wedge. The SL shape is a yellow dot + cone of light for
self (facing + field of view), but the cone needs the
heading M2 does not have; a north-pointing arrow would be a
lie whenever the avatar faces elsewhere. M3: the dot becomes
the SL arrow + FOV wedge when the heading lands. The self
marker is always centred (the minimap follows the self
position; pan is the full-map canvas's job, not the
minimap's).

### 4.5 Altitude marks

`^` above / `v` below per the SL legend, threshold 10 m
proposed (O353.3, G-U79-2): dz ≥ +10 m → `^`, dz ≤ −10 m
→ `v`, inside ±10 m → plain dot (survey T7). The mark rides
the marker shape, never colour alone. The threshold is the
survey's proposal; the claim pins it.

### 4.6 Background (D-U79-13, translated — D-U79-M4)

- **M2 on macOS, every grid:** the vector fallback is the
  rendering — water colour + border + name label, status
  line `vector grid — no map tiles on this grid`. There is
  no tile fetch in the macOS shell yet (no MAP tab surface
  owns it); the minimap never shows a broken-image icon.
- **When the MAP tab lands:** SL grids fetch the current
  region's tile from `MapTiles.tileUrl(x, y)` under the map
  spec §6.3 rules (disk cache, cached tile shown while its
  refresh is in flight, failed fetch shows the vector
  fallback for that tile). The tile host question
  (map.secondlife.com vs the Akamai CDN host, map spec
  §6.2) is the same open item for both surfaces; the
  implementation session decides it once for the map and the
  minimap together.
- **OpenSim:** the vector fallback is the normal rendering,
  not an error state.
- **mapImageId route:** out of M2 (map spec §6.4 — needs the
  texture pipeline, U-27/U-29 area). The minimap never
  fetches through the GetTexture cap in M2.

### 4.7 Refresh

The adapter re-derives on `LP_EVENT_NEARBY` (kind 3),
`LP_EVENT_REGION` (kind 7), `LP_EVENT_PING` (U-75 — "the
waypoint changed" is one of its triggers), and on its 1 s
poll (`refreshTick`, called by the view's timer while
attached — ping expiry from `expires_at_ms`, waypoint
arrival from the live distance, edge-clamp labels from the
live positions). No new event kind is proposed for the
minimap's refresh (§12). The derivation is pure, so
re-running it on a tick cannot invent a marker the feed
does not hold.

## §5 — Markers

Marker kinds, shapes, and rules. Markers are never
colour-only (U-74 F347.5 — shape + label per marker).

### 5.1 Self

Filled circle with a white ring + `YOU` label. Always
centred. M2: no arrow, no wedge (D-U79-5).

### 5.2 Friends

Filled circle + name on select (the U-74 radar friend dot:
`#009E73` + filled circle — the colour is the Ktheme cue,
the shape + label is the differentiator). Yellow in the SL
legend; the macOS cue follows the U-74 table, not the SL
colour.

### 5.3 Other residents

Hollow diamond + name on select (the U-74 radar stranger
dot: `#D55E00` + hollow diamond). Green in the SL legend;
the macOS cue follows the U-74 table. Altitude `^`/`v`
marks ride the diamond (§4.5). Every avatar in the region
is visible by design — that is how the official viewer's
green dots work (F353.9); the shell never hides a
stranger's dot in-region.

### 5.4 Party members (D-U78-S5 — this spec lands it)

Party dots are a U-79 marker kind, distinct from a friend
dot: filled circle with a double ring + name, and the leader
carries the `LEADER` word tag (U-78's leader-tag rule — a
word, never colour alone). A party member who is also a
friend shows the party shape, not the friend shape — one
marker per avatar, the party kind wins. Right-click / 
Ctrl-click a party dot offers the party context (same
actions as the PARTY tab row, U-78 §2.3) — it starts no
teleport and sends no lure by itself. (The PARTY tab does
not exist in the macOS shell yet; the context menu is the
U-78 landing's work — the marker kind is this chunk's.)

### 5.5 Edge arrows

A marker outside the current span clamps to the edge circle
as a triangle pointing outward + a `<N> m` label (WoW /
Forever shape, survey T1/T3). The label is the distance,
not a name — the name appears on select, same as an in-map
marker. Edge arrows exist for every marker kind (friend,
other, party, waypoint, ping pin) — the kind's shape is kept
in miniature where the kind matters (waypoint and ping pin
keep their flag/pin glyph at the edge; avatars keep the
triangle). The adapter stores the true region-local coords
and marks `isEdgeClamped`; the VIEW clamps the drawn point
— the data is never moved.

### 5.6 What is NOT drawn

- Minimap object blocks (cyan/fuchsia/grey SL legend) — no
  feed (G-U79-11, F353.10). Never drawn from invented data.
- Region-offline red — the region is either connected (the
  minimap is live) or the session is disconnected (the
  minimap shows the honest `Not connected` state, §2). No
  red-overlay state.
- A second self marker for the camera — the minimap centres
  on the avatar, not the camera, until spectator mode (§5.7).

### 5.7 Spectator mode (D-U79-9 — the WinUI spec's own call, carried)

While spectating (U-72), the minimap centres on the
spectated subject: the subject marker becomes the centred
marker and the self marker renders as an ordinary
friend/other marker at the self position. The U-72 spec is
silent on the minimap; this is the shell spec's decision,
and the U-72 claim/session may revise it. (No U-72
spectator surface exists in the macOS shell yet — the rule
is recorded, not wired.)

## §6 — The waypoint

One slot, shared by U-75 and U-79 (D-U79-S5 / F-U79-S8). The
U-75 WAYPOINT row IS the own-waypoint row; U-79 adds the
map-tap / chat-link set paths, the minimap + bearing line,
and teleport-to-waypoint around the SAME slot. There is no
second waypoint surface and no per-sender waypoint row.

### 6.1 Model (proposed v1, F353.7 — claim pins it)

One waypoint per session: region handle + x/y/z + source
(map-tap / chat-link / promoted-ping) + created time.
Persists until cleared, replaced, or arrival. Arrival
radius proposed 4 m (SL's world-map beacon clears "within
a few meters" — unpinned, O353.4, G-U79-3): when the live
2D distance from `RegionInfo.position` drops below 4 m, the
waypoint clears and the WAYPOINT row returns to its empty
state (survey T7: 3.61 m → clear, 5 m → keep). Setting a new
waypoint replaces the old one (FFXIV Flag rule — one at a
time, no queue, no history).

### 6.2 Set paths

| Path | How | Rule |
|---|---|---|
| Map tap | Click the minimap canvas | Same-region only: the tapped point becomes region-local (x, y) at the avatar's z. The minimap shows only the current region, so a tap can never set a cross-region waypoint. |
| Full-map tap | Tap a tile on the full-map canvas | Only when the tapped tile is the CURRENT region — otherwise the tap selects the region (map spec §2), it does not set a waypoint. No position data exists for another region. (The macOS shell has no full-map canvas yet — the adapter carries the seam: same-region taps set, other-region taps return false.) |
| Chat coordinate link | Click a `secondlife://<region>/<x>/<y>/<z>` link in chat → context menu → SET WAYPOINT | Any region: the SLURL carries region + coords. The chat line's existing action (open the Teleport screen with the SLURL prefilled, teleport spec §3) stays; SET WAYPOINT is a second menu item, not a replacement. The resolver is the teleport spec's §4 resolver — the shell reuses it, it does not re-implement SLURL parsing. (The macOS shell has no SLURL resolver yet — the adapter takes the RESOLVED values; the chat wiring calls it once the resolver lands.) |
| Promoted ping | PROMOTE TO WAYPOINT from a ping line (U-75 §5.3/§6.1) | A ping becomes a waypoint only when the receiver promotes it; a ping on its own stays transient (8 s). The promoted waypoint keeps its sender + type in the row (`WAYPOINT · <sender> <TYPE> <x, y, z> · <N> m`). (No U-75 ping surface exists in the macOS shell yet — the adapter carries the seam.) |

A waypoint is NOT a landmark (TELEPORT · 1040): landmarks
are inventory items (assetType 3) that teleport; waypoints
are session-local pins that do not teleport — until the claim
lands the verb (§6.5).

### 6.3 Cross-region waypoints

A waypoint in another region shows as a region-name +
bearing line, not a dot (D-U79-S5): the WAYPOINT row reads
`WAYPOINT · <region> · <N> m · <bearing>°` and the minimap
shows the bearing line from the self marker to the edge
circle in the waypoint's direction (bearing from the two
regions' grid positions — the line is a region bearing, not
a position bearing). No position data exists for another
region, so the shell never draws a dot for it, never invents
coordinates, and never shows a distance more precise than
the region-to-region distance. The route line is a straight
bearing line in v1 — GTA's road-following route needs a nav
mesh SL does not have.

### 6.4 Double-click (the SL shape, adapted)

The official viewer double-clicks the minimap to teleport
to that position. In M2, double-clicking the minimap SETS
the waypoint only — the teleport half waits on the
direct-handle verb (§6.5). With the verb landed,
double-click sets the waypoint AND teleports to it (one
gesture, two steps, the teleport progress overlay showing
as usual). The shell never teleports on double-click before
the verb exists: a double-click that silently did nothing
would be a dead control, and one that teleported via a
synthesised `teleport(regionName, …)` would pay a
MapNameRequest round trip the waypoint does not need
(D-U79-S6). On macOS both the single-click and the
double-click gestures set the waypoint — the same action —
so a double-click's single-tap half cannot set a different
waypoint.

### 6.5 Teleport-to-waypoint (D-U79-8)

The WAYPOINT row's TELEPORT TO WAYPOINT button exists in v1
and is enabled only when the claim has landed the
direct-handle teleport verb. Until then the row never offers
TELEPORT (the map spec's U-75 M2 rule stands — K-U79-3).
On macOS the button DOES NOT EXIST in M2 at all (not a
disabled button — the control is absent, so no disabled
control implies a verb that exists). The verb takes the
waypoint's region handle directly — no MapNameRequest round
trip (D-U79-S6; survey F353.7). The shell never synthesises
it from `teleport(regionName, …)`: the handle is already
known, and the round trip would re-resolve a name the
waypoint already resolved. The verb name is the claim's
(O-U79-S4, G-U79-9); this spec records it as a named gap,
never invents it. The teleport uses the standard progress
overlay (session-window §5.7) and the CANCEL rule (map spec
§5.4 — CANCEL is local-only, it never sends TeleportCancel).

### 6.6 Persistence (D-U79-11 — proposed, claim decides; macOS pin)

Per-account file, pinned for macOS (D-U79-M5):

- **File:** `~/Library/Application
  Support/Linkpoint/Waypoints/<account>/waypoint-v1.json`
  — the account name is sanitised the same way as the
  camera presets and controller mappings (strip `/`, `\`,
  control characters; trim; empty → `unknown-account`), so
  an account maps to the same directory name in all stores.
- **Format (v1 JSON):**
  `{"version":1,"regionHandle":1099511628032000,
  "regionName":"Linkpoint Test","x":200,"y":200,"z":25,
  "source":"map-tap","sender":null,"type":null,
  "createdAtUnix":1796169600.0}` — `sender`/`type` present
  only for a promoted ping; `createdAtUnix` is Unix seconds
  (the same epoch the ping expiry is compared against).
  `source` is one of `map-tap` / `chat-link` /
  `promoted-ping`.
- **Behaviour:** written on set/clear (atomic write — a
  half-written file must never parse as a waypoint at half
  coordinates), loaded on login, deleted on clear and on
  arrival-clear (a cleared waypoint must not resurrect on
  the next login). Fail-safe parse: a missing file is no
  waypoint; a corrupt file is no waypoint (rewritten on the
  next set); an unknown `source` word or version is no
  waypoint.
- **Scope:** this is the SHELL's file, not a base format —
  no base format is invented. The claim decides
  persistence (O353.5, G-U79-4); the alternative
  (session-only, U-75's current rule) is the fallback if the
  claim decides against persistence.
- **Privacy (§11):** a waypoint is a navigation aid the
  resident set deliberately — the set action is the consent.
  No position history is written, no marker log is kept.

### 6.7 Beacon (M3)

The SL world-map marker shows a beacon column in the 3D
view. M2 has no 3D view, so there is no beacon in M2. M3
draws the beacon column at the waypoint when it is in the
current region (a vertical light column, the SL shape,
Filament-side). The beacon is display-only — it never moves
the avatar and never sends anything to the grid.

## §7 — Sharing a waypoint

A waypoint is self-only unless shared by an explicit action
(F353.9):

- **Share to the party (U-78):** an explicit share action
  on the WAYPOINT row — the verb is a U-78 verb (the party's
  explicit share), not a U-79 name. The shared waypoint
  arrives at party members as a party marker (§5.4), not as
  their own waypoint — each member's own slot is untouched
  unless they promote it. (No U-78 party surface exists in
  the macOS shell yet — the share action is the U-78
  landing's work.)
- **Send as a ping (U-75):** the waypoint's position can be
  sent as a ping via `lp_ping_send` (target kind 3, coords)
  — the ping is a position snapshot, never a live track
  (F353.9 / F349.8). (No U-75 ping surface exists in the
  macOS shell yet — the send action is the U-75 landing's
  work.)
- **Never automatic:** the shell never broadcasts a waypoint
  on set, never attaches it to a teleport, and never writes
  it to a group or a landmark. A waypoint shared without the
  resident's explicit action would leak a position the
  resident did not consent to share.

## §8 — Party markers (U-78 §9, landed here)

The gating rule was recorded in U-78 §9 so U-79 would not
re-derive it; this section applies it:

- A member is only located on the party's map when we hold
  SEE_ON_MAP over them (bit 2), and the map bit needs the
  online bit with it (bit 1): `rightsHas 3 → located, 1 →
  hidden, 2 → hidden, 0 → hidden` (U-78 T5).
  `Friend.hasSeeOnMap` / `givenSeeOnMap`
  (`Models.kt:69`/:75) is the check; the shell never locates
  a member from the nearby feed without it.
- **Off-region members show no dot, ever** (F353.9): coarse
  locations cover the current region only. They show as "in
  party, elsewhere" with no position (the `Elsewhere` row
  state, U-78 §2.2). Off-region party dots are the O353.7
  open pin — the region lookup path + SEE_ON_MAP gating for
  them is the claim's (G-U79-6).
- A member who has not granted the right shows name + voice
  state but no position — the party must never leak a coarse
  position the member did not grant.
- **Blocked members:** mute/block per member rides the U-67
  mute surface (U-78 §11); U-67 is still IN PROGRESS
  (WORK-QUEUE :2489), so until it lands the shell cannot
  know blocked state and a blocked member's dot renders
  normally — recorded as gap G-U79-14, not faked meanwhile.

## §9 — Ping pins (U-75 §6.3 adapter — landed here)

The ping → minimap-pin adapter takes a `Ping` (position +
sender + type + expiry) and produces a minimap pin at the
ping's region-local position. This spec defines the pin;
U-75 defined the adapter's input.

- **Pin shape:** a pin glyph + the type word (`GOING`,
  `DEFENDING`, … — the U-75 §2.1 enum, 0–6) + the sender's
  name on select. The type is a word, never colour alone.
- **Lifetime:** the pin lives while the ping is live (8 s
  per the U-75 survey) and dies with it — expiry is derived
  from `expires_at_ms` on the 1 s poll, no expiry event
  (§4.7).
- **Person-ping:** a position snapshot, never a live track
  (F353.9 / F349.8) — the pin stays where the ping was sent
  even if the sender moves; the shell never updates it from
  `_nearby`.
- **Own ping:** the sender's own ping pins at the sender's
  position at send time, same rule.
- **Promote:** PROMOTE TO WAYPOINT turns the pin into the
  own waypoint (§6.2) — the pin goes, the flag appears, the
  chat line stays as history (U-75 §10 T11).
- **Minimap-pin capability:** `minimap_pin` in
  `lp_ping_capabilities_json` flips with U-79 (U-75 §8) —
  until this claim lands it reads `false` and the pins are
  not drawn. (No U-75 ping surface exists in the macOS shell
  yet — the adapter's ping list is empty until U-75 lands.)

## §10 — Text mode (U-60 shape)

Text mode has no rendered map (text-mode §10: "no mini-map"
— by design, not by omission). The U-79 text-mode form is a
MARKERS section in the text-mode window — the survey's
F353.8 marker list, as numbers in rows:

- **WAYPOINT row:** `WAYPOINT · <region> · <x, y, z> · <N> m
  · <bearing>°` (same text as the graphical row, §2) +
  CLEAR WAYPOINT action (same gating, §6.5 — and no
  TELEPORT action, same rule).
- **Marker rows:** one row per marker — `<name> — <N> m away
  · <bearing>° <direction>` (direction word from the
  bearing: N/NE/E/SE/S/SW/W/NW) + kind word (FRIEND /
  RESIDENT / PARTY / PING / WAYPOINT) + altitude mark where
  it applies. The rows reuse the nearby list's line format
  (session-window §5.5) — nothing is drawn, nothing is
  invented as ASCII art. The self row reads `YOU — here`
  (the self marker is always centred, so its row carries no
  distance).
- **Elsewhere rows:** `"<name> — in party, elsewhere ·
  PARTY"` for party members with no position (§8).
- **Narrator:** the marker list is a live region; the
  narrator announces the nearest marker + the waypoint
  distance on change (the Apple survey's VoiceOver shape,
  adapted to the macOS VoiceOver — the text-mode spec §16
  owns the live-region mapping; this section is the rows).
- The MARKERS section appears only while connected; while
  disconnected it shows the honest `Not connected` line.

## §11 — Privacy

Consent at every step (F353.9, U-78 §11):

- **In-region dots are SL-canonical.** Every avatar in the
  region is visible on the minimap by design — CoarseLocationUpdate
  carries everyone, friend or not. The friend distinction is
  the shape + the hover name; SEE_ON_MAP does NOT gate the
  in-region minimap (it governs the world-map friend lookup
  across regions, not the minimap).
- **Off-region dots are consent-gated.** No position without
  SEE_ON_MAP + online (§8). A party member who has not
  granted the right shows no dot, ever.
- **A waypoint is self-only unless shared** (§7) — by
  explicit action to the party, or sent as a ping. The shell
  never broadcasts it.
- **A person-ping is a snapshot, never a live track** (§9).
- **Muted avatars (O353.8, G-U79-7 — proposed, claim
  decides):** the shell proposes a setting `muted_dot` with
  hide/dim, default DIM (SL shows the dot; dimming keeps the
  information while honouring the mute — the U-57
  visual-mute precedent). Until the claim decides, muted
  avatars render normally and the setting row shows the
  honest line `Muted-avatar dots arrive with the U-79 core.`
- **Nothing persisted without consent:** the waypoint file
  (§6.6) is per-account and local; no position history is
  written, no marker log is kept, and the minimap keeps no
  record of where anyone has been.

## §12 — C-ABI shape (deferred — 0 names proposed this draft)

**Freeze: unchanged at 173 standalone / 239 standing. Zero
`lp_` names are proposed in this draft (D-U79-S3).** The base
claim pre-stage (next chunk after the shell spec, D-U79-S2)
assigns the names and the freeze arithmetic; this section
records only the shape the pre-stage starts from (survey
F353.7 landing shape: `Waypoint` + `WaypointStore` +
one-slot persistent model + direct-handle teleport verb +
bearing-line route), so the pre-stage does not re-derive it.
The macOS shell mints NO `lp_` name in this chunk — the
provisional +4 shape (0 events + 1 capabilities getter + 3
actions → 177 / 243) is PROPOSED-ONLY, not frozen here.

- **Core model (F353.7, the claim's starting point):**
  `Waypoint` (region handle, x/y/z, source map-tap /
  chat-link / promoted-ping, created time) + `WaypointStore`
  (`StateFlow<Waypoint?>`, one slot, clear on arrival < 4 m /
  replace / explicit clear) + verbs `setWaypoint` (handle +
  coords + source), `clearWaypoint`, `teleportToWaypoint`
  (direct-handle verb — the handle is already known, no
  MapNameRequest round trip). The shell computes a handle
  from a `MapBlockInfo` with the pinned math
  (`((x*256L)<<32)|(y*256L)`, map spec §5.1 step 3) — no new
  lookup verb is needed for chat-link waypoints; the shell
  resolves the name with the existing `lp_map_lookup` first.
  The shell never mints a waypoint id — the base does, if it
  needs one (the U-78 T7 rule: ids are base-minted).
- **Surface shape the pre-stage defines (starting point, not
  proposed):** 0 new events; 1 capabilities getter
  (`lp_minimap_capabilities_json`, flat snake_case booleans
  per audit C7 — keys: `minimap`, `waypoint_set`,
  `waypoint_teleport`, `rotate`, `edge_indicator`,
  `markers`, `party_markers`, `ping_pins`); 3 actions in the
  order the model lists them (set / clear /
  teleport-to-waypoint). Alternative the pre-stage may take:
  fold the minimap keys into `lp_map_capabilities_json`
  (the minimap lives in the MAP tab) instead of a standalone
  getter — one owner per key either way (audit C10); the
  waypoint itself stays owned by `lp_ping_json` and is never
  duplicated into a minimap getter.
- **Names that must NOT be confused with U-79's:**
  `lp_map_snapshot_json` / `lp_map_lookup` (the full-map
  surface; the minimap reads the snapshot, it does not
  replace it); `lp_ping_json` / `lp_ping_promote_waypoint` /
  `lp_ping_clear_waypoint` (U-75 — the waypoint store and
  its promote/clear verbs); `lp_teleport` /
  `lp_teleport_home` / `lp_teleport_to_coords` (name-based
  teleports; the waypoint verb is direct-handle);
  `lp_teleport_to_landmark` (landmarks are inventory items,
  waypoints are not); `lp_spectate_*` (U-72 — SPECTATE
  follows a friend, it does not set a waypoint); `lp_party_*`
  (U-78 — the party snapshot is the member source, the
  minimap is the display).

## §13 — M2 / M3 split table (macOS)

| Piece | M2 (this chunk's ship shape) | M3 / later |
|---|---|---|
| Minimap window (resizable desktop window) | Ships: live markers, vector background, zoom CLOSE/MEDIUM/FAR, WAYPOINT row, edge arrows + distance | MAP-tab strip host when the MAP tab lands |
| Waypoint set (map tap, chat link, promoted ping) | Ships: one slot, clear/replace/arrival-4 m, cross-region region-name + bearing line | — |
| Waypoint persistence | Per-account file `waypoint-v1.json` (D-U79-M5), claim decides (O353.5) | File stays or the call sites are removed |
| TELEPORT TO WAYPOINT + double-click teleport | NOT in M2 — the button does not exist; double-click sets only | Claim verb (§6.5); double-click sets + teleports then |
| ROTATE toggle | NOT in M2 — shown disabled with the honest line (§4.3) | Heading derivation from `bodyYawRadians` + toggle live |
| Self arrow + FOV wedge | NOT in M2 — plain dot (§4.4) | With the heading |
| Beacon column | NOT in M2 — no 3D view | M3 (§6.7) |
| Minimap corner overlay (3D view) | NOT in M2 — specified-not-built | M3 (D-U79-2) |
| Party markers | Ships: SEE_ON_MAP-gated dots, Elsewhere row state (§8) | Off-region dots (O353.7) with the claim |
| Ping pins | Ships: adapter output, transient 8 s (§9) | — |
| Text-mode MARKERS section | Ships: waypoint + marker rows with distance + bearing (§10) | — |
| Muted-avatar dots | Render normally in M2; setting row shows the honest line (§11) | hide/dim setting with the claim |
| Tile image background | NOT in M2 — vector fallback always (D-U79-M4) | With the MAP tab's tile fetch (G-U79-8) |
| Minimap object blocks / multi-region / road-following routes | OUT of v1 (§1) | Not planned |

## §14 — Test vectors T1–T16

Survey vectors T1–T7 (F353.7, 42 checks — carried, not
re-derived; the shell re-checks the ones with a UI face):

- **T1 — north-up mapping:** avatar (128,128), map 200 px,
  span 256 m → marker (192,64) at px (150,150); marker
  (128,192) south at (100,50); self at centre (100,100).
  Catches the y-flip.
- **T2 — rotate-with-heading:** heading 90° (facing east) →
  north marker appears screen-right (150,100); heading 180°
  → screen-bottom (100,150); heading 0° unchanged (100,50).
  Rotation is −heading, verified by matrix. (M3 — the ROTATE
  toggle is disabled in M2; the vector is recorded for the
  heading claim.)
- **T3 — zoom + edge clamp:** span 64 m, map 200 px → marker
  100 m east is off-map, clamped to the edge circle (radius
  100 px) at (200,100) with label "100 m"; marker 20 m east
  stays unclamped at (162.5,100).
- **T4 — waypoint bearing/distance:** (128,128)→(200,200) =
  101.82 m, 45° (NE); due-west waypoint = 270°. Bearing
  `atan2(dx,dy)` from north.
- **T5 — CoarseLocation decode:** bytes [n=2, (128,64,10),
  (200,100,5), you=0, skip, count=2, ids] → avatar1 (128,64,40),
  avatar2 (200,100,20); youIndex 0 skipped; z ×4 verified.
- **T6 — region handle:** block (1000,1000) → handle
  1099511628032000 (`(256000<<32)|256000`); block (0,0) → 0.
- **T7 — waypoint arrival + altitude marks:** waypoint
  (200,200), avatar (198,197) dist 3.61 m < 4 m → clear;
  (195,200) dist 5 m → keep; altitude dz +12 → `^`, −15 →
  `v`, +5 → dot (threshold 10 m proposed, unpinned).

Shell vectors (this chunk — verified by
`cycle44-macos-u79-vectors.py`, 102/102):

- **T8 — waypoint row.** No waypoint → empty state text
  (`No waypoint — promote a ping from chat to set one.`);
  promote a ping → row shows `WAYPOINT · <sender> <TYPE>
  <x, y, z> · <N> m`; CLEAR WAYPOINT → empty state again;
  TELEPORT TO WAYPOINT does not exist — the row never offers
  TELEPORT before the verb lands.
- **T9 — map-tap set.** Tap the minimap at region-local
  (200,200) → waypoint set there, flag + bearing line +
  `101.82 m · 45°` appear; tap a full-map tile of another
  region → the region is selected, no waypoint is set
  (`setWaypointFromFullMapTap` returns false).
- **T10 — chat-link set.** Click a
  `secondlife://Region/200/200/25` link in chat → context
  menu offers SET WAYPOINT beside the Teleport-screen
  prefill; SET WAYPOINT sets a cross-region waypoint → row
  reads `WAYPOINT · Region · <N> m · <bearing>°`, minimap
  shows the region bearing line, no dot.
- **T11 — arrival.** Waypoint (200,200); avatar walks to
  (198,197) → distance 3.61 m < 4 m → waypoint clears, row
  returns to the empty state, flag leaves the minimap. At
  (195,200) (5 m) the waypoint stays.
- **T12 — edge clamp.** Span 64 m; a friend 100 m east
  renders as a triangle on the edge circle with label `100
  m`; at 20 m east the friend renders unclamped as a filled
  circle.
- **T13 — party gating.** Member with rightsHas 3 → party
  dot (double ring + name); rightsHas 1/2/0 → no dot,
  Elsewhere row state; off-region member → no dot, ever.
- **T14 — muted dot (default).** A muted avatar's dot
  renders normally in M2 (no mute surface — U-67 in
  flight); the setting row shows the honest line `Muted-avatar
  dots arrive with the U-79 core.` (the proposed hide/dim
  default is the claim's, not this chunk's).
- **T15 — text mode.** MARKERS section lists the waypoint +
  markers with distance + bearing as numbers
  (`<name> — <N> m away · <bearing>° <direction> · FRIEND`);
  no drawing, no ASCII map.
- **T16 — rotate disabled in M2.** ROTATE toggle shows the
  honest line; the minimap stays north-up; no heading is
  guessed.

Plus: direction-word table (N/NE/E/SE/S/SW/W/NW incl. the
22.5°/337.5° boundaries), region bearing/distance
(east 90° / 256 m, north 0°, NE 45°), tap-inverse math,
waypoint-file round-trip (map-tap + promoted ping with
sender/type) + fail-safe parse (corrupt JSON, wrong version,
unknown source, missing key → no waypoint), account
sanitiser (slash → `-`, blank → `unknown-account`), and
source-level checks (no `teleport(` call in the minimap
files, no `lp_` name minted, ROTATE disabled, party gating
`rightsHas & 3`, party-wins-over-friend, 1 s poll wiring,
vector-fallback + cue colours present, minimap window
registered, session-screen button, logout reset, MARKERS
section wired).

## §15 — Corrections, open items, gaps

### Corrections (this spec — carried from the WinUI spec §15)

- **K-U79-1 — design lead line still wrong (O380.1).**
  "Shell over the U-25 map data + the U-14 radar surface" —
  the map data is core-net `MapBlocks` + `MapTiles`, the
  radar feed is `_nearby` / CoarseLocations. Landing owns
  the one-line fix; this spec is the record.
- **K-U79-2 — u78-shell-spec.md :489 stale (C-U79-S5).**
  "U-79 (still ABSENT, unsurveyed)" — U-79 IS surveyed
  (session 353, Nov 30). The U-78 landing applies the
  one-line refresh.
- **K-U79-3 — the map spec's "Never offers TELEPORT" is a
  claim-gated rule, not a permanent ban (F-U79-S8).** The
  U-75 M2 rule stands until the U-79 claim lands the
  direct-handle verb.
- **K-U79-4 — survey path citations are pre-move (C-U79-S4).**
  `Messages.kt` is now `net/Messages.kt`; line numbers
  :1667 / :1713 / :411 hold exactly at the new path.
- **K-U79-5 — companion helper name (C-U79-S3).** The helper
  is `avatarRootPosition` (`ViewerSession.kt:2654`), not
  "rootPosition" — substance holds.
- **K-U79-6 — the "two waypoint surfaces" point is NOT a
  conflict (F-U79-S8).** The U-75 WAYPOINT row IS the
  own-waypoint row; U-79 adds set paths + minimap +
  teleport-to-waypoint around the same slot.

### macOS corrections in this chunk

- **K-U79-M1 — no MAP tab exists in the macOS shell yet.**
  The WinUI spec's M2 host ("minimap strip at the top of
  the MAP tab") has no macOS home — the strip lives in its
  own resizable window until the MAP tab lands (D-U79-M1).
  This is a host translation, not a scope cut.
- **K-U79-M2 — no tile fetch in M2 on macOS.** The WinUI
  spec's SL tile fetch (§4.6) has no macOS owner yet — the
  vector fallback is the M2 rendering on every grid
  (D-U79-M4). The MAP tab landing owns the fetch.
- **K-U79-M3 — TELEPORT TO WAYPOINT is absent, not
  disabled, on macOS.** The WinUI spec shows the button
  disabled until the verb lands; the macOS view omits the
  button entirely (D-U79-8) — a disabled button would imply
  a verb that exists.

### Open items (carried)

- **O-U79-1 — O353.1–O353.8 (survey open pins, unchanged):**
  map-image fetch path + OpenSim/non-SL background (O353.1);
  SL zoom spans Close/Medium/Far unpinned (O353.2);
  altitude-arrow threshold 10 m proposed (O353.3); arrival
  radius 4 m proposed (O353.4); waypoint persistence across
  sessions — per-account file vs session-only, undecided
  (O353.5); multi-region minimap follow-up (O353.6);
  off-region party dots — region lookup path + SEE_ON_MAP
  gating (O353.7); muted-avatar dots hide vs dim (O353.8).
- **O-U79-2 — O380.1/O380.2 (landing owns):** design
  lead-line one-line fix + passage pin refresh.
- **O-U79-3 — direct-handle teleport verb name (O-U79-S4):**
  claim pins it; this spec records it as a named gap, never
  invents it.
- **O-U79-4 — tile host (map spec §6.2):**
  map.secondlife.com vs the Akamai CDN host — one decision
  for the map and the minimap together, at implementation
  time.
- **O-U79-5 — waypoint persistence (O353.5):** spec proposes
  per-account file (§6.6); claim decides. macOS pins the
  file + format (D-U79-M5).
- **O-U79-6 — muted-avatar dots (O353.8):** spec proposes a
  hide/dim setting, default dim (§11); claim decides.

### Gaps (carried + macOS)

- **G-U79-1 – G-U79-14** — as the WinUI spec §15 (SL zoom
  spans; altitude threshold; arrival radius; persistence;
  multi-region; off-region party dots; muted dots; map-image
  fetch; direct-handle verb name; no WORK-QUEUE home;
  object blocks; heading convention; spectator centring is
  the spec's own call; U-67 in flight).
- **G-U79-M1 — no U-75 ping surface in the macOS shell:**
  ping pins, promote-to-waypoint, and send-as-ping are seams
  until U-75 lands.
- **G-U79-M2 — no U-78 party surface in the macOS shell:**
  the party snapshot, the share action, and the party
  context menu are seams until U-78 lands.
- **G-U79-M3 — no SLURL resolver in the macOS shell:** the
  chat-link set path takes resolved values; the teleport
  spec's §4 resolver is the reuse target.
- **G-U79-M4 — no MAP tab in the macOS shell:** the
  minimap window is the M2 host; the tile fetch and the
  full-map canvas land with the MAP tab.

## §16 — Verification

- Doc: §§0–15 (this file) + `docs/MIRROR-CYCLE-44.md`.
- All §0 base pins re-read live at base-seed local HEAD
  `9ab9dd4`: `net/Messages.kt:405` / `:411` / `:1667` /
  `:1713` (`:1717` decode); `tools/MapTiles.kt:8` / `:20` /
  `WATER_COLOR`; `ViewerSession.kt:113-114` / `:3109` /
  `:2654` / `:5058` / `:5080` / `:5132`;
  `model/Models.kt:60` / `:69` / `:75` / `:80`; zero
  waypoint/marker/ping/beacon types in `commonMain`
  (re-grepped this cycle).
- macOS shell state read live: no U-75 ping surface, no
  U-78 party surface, no MAP tab, no `lp_map` / `lp_nearby` /
  `lp_region` / `lp_ping` consumption (word-boundary greps).
- Vectors: `cycle44-macos-u79-vectors.py` 102/102 (T1–T16
  incl. the carried survey vectors, file round-trip +
  fail-safe parse, sanitiser, source-level checks).
- Swift: all 81 files brace/paren/bracket-balanced by a
  proper scanner (strings with interpolation + `//`/`/* */`
  comments + `#""#` raw strings handled — the naive first
  pass flagged `Diagnostics.swift` on a raw-string `]`;
  the fixed scanner clears it); pbxproj structurally
  checked (185 unique ids; Sources phase 81 == disk 81; all
  three new files in Sources + group).
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP
  404 = grid listening). No live-socket MockGrid tests; no
  live login leg — the minimap surface is session-local and
  the live leg belongs to the session cycle once
  `ViewerSession.connect` is wired.
- Base-seed untouched (U-67 in flight; Session 2 flag still
  blocks base-seed ops). No WORK-QUEUE claim. Disk 52 GB
  (below the 55 GB floor; source-only, no downloads).
- Apple loop session 404 landed on linkpoint-mac main at
  remote `4e661385c` during this leg (docs-only F391.3/F391.4
  close); this leg's parent is that head, verified fresh
  before pushing — no push race, nothing reverted.

## §17 — Next chunk

The renderer remainder in macOS parameters (control-avatar
draw is N/A — the minimap is 2D; the remainder is the
session cycle's feed wiring: `refresh(feed:)` from the live
`ViewerSession`'s `nearby` / region flows + the U-75 ping
feed + the U-78 party snapshot once those land), then the
MAP tab (tile fetch via `MapTiles.tileUrl`, full-map canvas,
the minimap strip docking into it — D-U79-M1's host move),
then M3 (heading from `bodyYawRadians` + ROTATE live + self
arrow/wedge + beacon column + corner overlay over the 3D
view). The U-79 base claim pre-stage (D-U79-S2) is the
base sessions' work, not the mirror's — it claims a
WORK-QUEUE home then (G-U79-10).
