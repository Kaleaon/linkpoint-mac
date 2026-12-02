# Mirror cycle 74 — macOS leg (SLurl link + coordinate parsing in login and teleport flows)

## Target

The Android landing on Kaleaon/Linkpoint-Android remote main
`9fc18230` (Merge PR #4, committed 2026-12-02T19:23:16Z =
13:23:16 CST; parents `cb2c91d2` + `e8b2af0c`,
tree `d451ccf20ad5a5c4c2890678ce10e66672903d84`): "Parse SLurl
links and coordinates in login and teleport flows" — new
`core/tools/SlurlParser.kt` (262 lines) + `SlurlManifestAndFlowTest.kt`,
login custom-start + pending-login-destination in
`LoginScreen.kt` / `ViewerHost.kt`, external-teleport confirm
dialog in `Root.kt`, deep-link intent filters in
`AndroidManifest.xml`, map teleport field in `MapScreen.kt`,
destination display in `GridSplashPanel.kt`. All eleven focal
blobs SHA-verified by recomputation from the remote tree:

- `SlurlParser.kt` — `f7bc67808c29c96a9247809cf05f33bb62a702c9`
- `ToolsTest.kt` — `d32a71d61d182d35ef81cc8369397f04ea9fccb0`
- `GridSplashInfo.kt` — `931470d5ab1e1ac5f1f4eb3d8b14a0b34e7dc71f`
- `LoginScreen.kt` — `fa22fba9294f2c79089473e1467c744df7b5fc1e`
- `ViewerHost.kt` — `7722b71ba799d80babc0a0e46f7c300bdf072e28`
- `Root.kt` — `fc2772fc3c4f2277e44d7255e84b98599e861ace`
- `MainActivity.kt` — `7b6e477ad8ade5871189c61e45c696e30cd9173a`
- `AndroidManifest.xml` — `0003090599e6b9971135ea5f7e3e7d4b5e90f5c5`
- `MapScreen.kt` — `3104ff857b455b7eb081f27467cdece4992837db`
- `GridSplashPanel.kt` — `2bca3c59b8f08055e14146308614072c17784360`
- `SlurlManifestAndFlowTest.kt` — `a6a52cdf3e9aa9ecc0eee9997a551a0a12587a26`

Trunk has since moved to `4917ec97` ("feat: improve stream
reliability and error handling", 2026-12-02T19:50:39Z, parent
`5d46e3ea`) — the cycle-74 target `9fc18230` stands as the
anchor; the stream work is the next cycle's business, not this
leg's. All other remotes unchanged since cycle 73 closed (base
`f251ca87`, pc `a5fbd04c`, Apple `41e07feb`, mac `82f07775`,
linux `c8ce0713`).
U-67 NOT landed in base — not claimed; base-seed untouched
(read-only reference: `LoginClient.normalizeStart`, `Login.kt:189`).

Remote heads re-read fresh at leg start via gh.py (STATUS 200):
Android `9fc18230` (tree `d451ccf2`, message + date match the
brief), mac `82f07775` (tree `09bcbe14` == local HEAD tree —
local HEAD `022ad4e` is the same content, recreated-sha from
the API push). Lock: shared Apple STATE.md session 463
COMPLETE ~13:20 CST — clear at leg start; no mac-seed flag.
The shared Apple STATE.md was NOT edited this cycle (avoids
an append race with the parallel iOS leg); this record is the
cycle log.

## What landed (2 Swift files + Info.plist + 2 docs, pbxproj E2/E3/E4)

### 1. SLurl parser — `Linkpoint/MacSlurlParser.swift` (new)

Pure-Swift translation of the trunk's landed `SlurlParser.kt`
(blob `f7bc67808c29c96a9247809cf05f33bb62a702c9`), modeled
after the official viewer `llslurl.cpp` — the same forms, the
same clamps (x/y 0...255, z 0...4095), the same defaults
(128/128/30), the same rejections (the trunk's `ToolsTest.kt`
list, verbatim in docs/SLURL-MACOS.md). `parseUrl` is strict
(genuine links only); `parse` additionally accepts `uri:` starts,
coordinate strings, and plain region names, and rejects any
other URI scheme. Percent-decoding is strict UTF-8 (malformed
sequences fail the parse, `+` stays literal). `matchKnownGridKey`
maps hop/grid hosts to the trunk's grid keys (`osgrid` /
`kitely` / `aditi` / `agni`), which `LinkpointGrid.key` mirrors.
`toStartLocationUri()` is `uri:Region&x&y&z` — the exact form
base `normalizeStart` validates.

macOS-only findings, recorded not hidden:

- **Swift `Int` traps where Kotlin saturates.** A huge double
  coordinate (`1e300`) crashes `Int(dbl)` in Swift; Kotlin's
  `roundToInt` saturates. The parser clamps the magnitude to
  ±1,000,000 before conversion — same observable result (the
  caller clamps to 0...255 / 0...4095 anyway), no crash.
- **The parser belongs in base commonMain (F74.1).** The trunk
  keeps it in shared core; this copy is shell-local only
  because base-seed is read-only this cycle (U-67 in flight,
  Session 2 flag). Moving it in is a base follow-up, not done
  here.

### 2. Login flow — custom start location (`LoginViewModel.swift` + `LoginView.swift`)

The trunk's `LoginScreen` custom-start mode, translated to
the macOS login window (design B.3): a third segmented Start
option, "Custom", opens the field ("Region, Region/x/y/z, or
SLurl", the trunk's label and error copy); typing parses live;
a valid parse shows "Destination: Region (x, y, z)" and sets
the login `start` to the `uri:` form (plus the grid hint when
the link names a known grid). `applySlurlDestination(_:)` is
the external entry point; a saved account whose start is a
`uri:` restores the custom mode on select (grid untouched —
the account's grid is authoritative). The login call itself is
unchanged. Tab order: … password → custom-start field → Log In;
Return in the field submits. Known parity edge (shared with
the trunk): custom mode with an empty/invalid field leaves
`start` at its previous value.

### 3. Deep-link + teleport flow — `Linkpoint/MacSlurlDeepLink.swift` (new) + `Linkpoint/Info.plist` (new) + `LinkpointApp.swift` + `TeleportSessionAdapter.swift`

- `MacSlurlDeepLinkHandler` holds the trunk's
  `pendingLoginDestination` / `pendingTeleportPrompt` pair;
  `handleExternalSlurl(_:isConnected:)` is the trunk's
  `ViewerHost.handleExternalSlurl` (strict `parseUrl`, prefill
  login while disconnected, queue the prompt while connected).
- `MacExternalTeleportConfirmView` is the trunk's
  `ExternalTeleportConfirmDialog` as a sheet on the main window:
  "Teleport to SLurl?", external-link subtitle, destination
  label, grid-host line, the trunk's explainer copy. Escape
  cancels, Return teleports.
- `LinkpointApp` owns the handler, wires `.onOpenURL` on the
  main window, presents the confirm sheet, applies a
  disconnected link to the login view model, and on confirm
  calls `teleportAdapter.launchSlurlTeleport(dest)` + opens the
  teleport window.
- `MacTeleportSessionAdapter.launchSlurlTeleport(_:)` mirrors
  `retry()` exactly: starts the session (INITIATING,
  destination = coordinate path, fresh attempt id), hands the
  re-issue to the attached handler or parks it in
  `pendingReissue`. The re-issue carries the parsed
  `MacSlurlDestination` (`MacPendingTeleportReissue.slurl`), so
  the session cycle re-issues from the exact region +
  coordinates. The teleport window's destination display shows
  the parsed label for coordinate paths and `uri:` starts; a
  plain region name is NOT dressed with default coordinates.
- `Info.plist` registers the trunk's three schemes
  (`secondlife` / `sl` / `hop`, role Viewer, name
  `app.linkpoint.mac.slurl`). Both configs switch to
  `GENERATE_INFOPLIST_FILE = NO` + `INFOPLIST_FILE =
  Linkpoint/Info.plist`. The `https://maps.secondlife.com/…`
  form is NOT registered: it needs Associated Domains +
  Linden's AASA file — not claimable from this repo, so no
  entitlement was faked.
- No live teleport leg: today no session cycle is attached, so
  the re-issue parks and the panel shows its "waiting on the
  session cycle — nothing has been sent yet" line. The
  session-cycle delivery through the live `ViewerSession` is
  still owed.

### 4. Map / Grid Splash equivalents

- No teleport field was added to the minimap: U-79 forbids a
  teleport button until the direct-handle verb lands (D-U79-8).
  The teleport window's destination display (§3) is this
  cycle's map-side surface.
- No Grid Splash panel exists on macOS; the login custom-start
  field (§2) is the destination-selection surface.
  `GridSplashInfo.kt`'s parser re-export is noted only.

## Verification

Vectors `cycle74-macos-vectors.py` (hidden_files): **95
passed, 0 failed, 3 pending** in plain mode (run before
the push); **97 passed, 0 failed, 1 pending** with
`--landed` after the push (1 pending is R2.7 — the leg-start
head pin, superseded by the push; remote head `9f185d91`,
local `9ac5f33`, tree `9b42e104`, verified after the push).
Balance scanner over all 137 Swift files; pbxproj
referentially validated (build files E2/E3 → file refs E2/E3;
Info.plist ref E4, no build file; no duplicate definitions);
OpenSim probe HTTP 404 (grid listening). No Xcode compile —
Apple proof pending. No live-socket tests. No live teleport leg.

## Landing

- Code commit: `9f185d91` (remote), local `9ac5f33`, tree `9b42e104`
- Follow-up commit (fill landed counts): this commit, on main directly after `9f185d91`
- Remote head before push: `82f07775` (tree `09bcbe14`)
- Remote head after push: `9f185d91`
- Vectors: plain 95/0/3 / --landed 97/0/1
- Disk at close: 54 GB free (53 GB at leg start, below the
  55 GB floor — source-only work, no downloads; already
  reported once, do not re-report)

## Pending

- F74.1 parser → base commonMain (base follow-up, once U-67
  lands and the Session 2 flag clears).
- F74.2 live teleport leg: session-cycle delivery of a parked
  SLurl re-issue through the live `ViewerSession`.
- F74.3 associated-domains registration: needs Linden's AASA
  file; not claimable from this repo.
- F74.4 minimap teleport field: gated on the direct-handle
  verb (D-U79-8).
- F74.5 Grid Splash / destinations panel: a separate chunk.
- F74.6 first Xcode build: `.onOpenURL` wiring, `.sheet(item:)`
  confirm, static-Info.plist switch, segmented-picker binding.
- F74.7 no iOS copy: iOS writes its own parser + login field +
  URL-type registration in its own repo.
- Next target: per the coordinator (cycle 75).
