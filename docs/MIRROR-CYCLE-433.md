# Mirror cycle 433 (macOS) — grid-aware world map / search teleports / safe slash teleports

Target: Android PR74 merge `d7d605503b313930b84bd6210ff3d46512be83dc`
(parents bc125f74+841262a3, 13 files +2656/-273, read exactly via
PAT gh.py GH_LIMIT=1000000, STATUS 200). Disk 67 GB. Base untouched
(U-67 in flight).

## Contract (PR74, exact bounded chunk)

- MapTiles: ratingName gains 254 Offline / 255 Water (13 General,
  21 Moderate, 42 Adult, else Unknown); isBlockOnline = non-blank
  name and access not 254/255; regionHandle masks low word;
  globalToRegionHandle floors global/256 clamped >=0; globalToLocal
  wraps modulo 256 clamped 1...254.
- tileUrl is grid-aware: built only from login `map-server-url`
  (string or first list element, sanitized http/https, trailing
  slash trimmed); nil for negative coords, blank, non-http(s),
  hostless or userinfo URLs — never falls back to Second Life
  Agni imagery. Zoom clamped 1...8, coords aligned down to
  2^(z-1), path `map-<z>-<x>-<y>-objects.jpg`.
- ParcelDirectoryInfo/EventDirectoryInfo derived grid/local/handle
  (handle 0 when both globals <=0, localZ clamped 0...4096) and
  maturity flags 0x02 Adult > 0x01 Moderate > General.
- Wire ids added: ParcelInfo 54/55, EventInfo 179/180,
  JoinGroup 343/344, MapBlockRequest 407 (Low). requestMapBlocks
  bounds order-normalised, clamped 0...65535.
- Safe slash teleport: async failure -> system message
  `Teleport to "<region>" failed: <reason|Region lookup failed>`
  (cancellation rethrown, never converted); no-scope foreign
  region -> `Teleport to "<region>" could not be started`
  (previously silent).

## Landed (macOS translation)

- `Linkpoint/MacRadarMap.swift` (already in project, no pbxproj
  change): `MacWorldMap433` — all policy above + 10 pinned vector
  groups mirroring Android test values (tile nil/URL/zoom-align,
  handle/local, online, directory, bounds, notices, wire ids).
- `Linkpoint/MacRadarSessionAdapter.swift`: live-wired — new
  `.systemMessage` outbound; dispatch of a foreign-region
  teleportDestination without async scope now returns the exact
  could-not-start notice instead of silent nil. macOS parameters:
  mouse-clicked map window, keyboard search/composer, menu-bar
  chrome; nothing copied from iOS/Android shell.

## Verification

- swift_balance ([],0) x2 via vectors.py import (direct call).
- Python mirror of vector arithmetic pass. No Xcode — Apple proof
  pending, UNVERIFIED-ON-APPLE.

## Catch-up (base-candidate, U-67)

- Wire codecs + session waits (parcel/event/join-group/map
  blocks, mapServerUrl/mapBlocks/terrainVersion flows, sentinel
  handling), procedural terrain tile + PNG, LocalGridServer map
  serving, interactive viewport pan/zoom/LRU + GridSearch
  inspector UI, radar terrain backdrop; then wire mac map/search
  windows to base and compile under Xcode.

Landed: remote `69e13f740c3306e5cb9db03d695e8d3bc727a7ed`
(parent `465861af4203b0cbc86b1c2c4a751df122f5725f`, tree
`8673a3ff0db5f9aa06c7b90ed003c4af64ee5a22` == local tree),
verified by commit readback (3 files).
