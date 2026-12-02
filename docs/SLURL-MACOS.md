# SLurl links + coordinates — macOS (mirror cycle 74)

## Target

The trunk landing on Kaleaon/Linkpoint-Android remote main
`9fc18230` (Merge PR #4, 2026-12-02T19:23:16Z; parent
`cb2c91d2`, tree `d451ccf20ad5a5c4c2890678ce10e66672903d84`):
"Parse SLurl links and coordinates in login and teleport
flows". Focal blobs (all SHA-verified by recomputation from
the remote tree):

- `core/tools/SlurlParser.kt` (NEW) —
  `f7bc67808c29c96a9247809cf05f33bb62a702c9`, 262 lines
- `core/ToolsTest.kt` (+100) —
  `d32a71d61d182d35ef81cc8369397f04ea9fccb0`, 147 lines
- `core/login/GridSplashInfo.kt` (+5/−52) —
  `931470d5ab1e1ac5f1f4eb3d8b14a0b34e7dc71f`, 94 lines
- `ui/LoginScreen.kt` (+101/−6) —
  `fa22fba9294f2c79089473e1467c744df7b5fc1e`, 563 lines
- `ViewerHost.kt` (+50) —
  `7722b71ba799d80babc0a0e46f7c300bdf072e28`, 410 lines
- `ui/Root.kt` (+61) —
  `fc2772fc3c4f2277e44d7255e84b98599e861ace`, 1270 lines
- `MainActivity.kt` (+14/−2) —
  `7b6e477ad8ade5871189c61e45c696e30cd9173a`, 84 lines
- `AndroidManifest.xml` (+18) —
  `0003090599e6b9971135ea5f7e3e7d4b5e90f5c5`, 75 lines
- `ui/MapScreen.kt` (+46/−16) —
  `3104ff857b455b7eb081f27467cdece4992837db`, 154 lines
- `ui/GridSplashPanel.kt` (+3/−3) —
  `2bca3c59b8f08055e14146308614072c17784360`, 343 lines
- `SlurlManifestAndFlowTest.kt` (NEW) —
  `a6a52cdf3e9aa9ecc0eee9997a551a0a12587a26`, 109 lines

## 1. The parser — `Linkpoint/MacSlurlParser.swift`

A pure-Swift translation of `SlurlParser.kt`, modeled after the
official viewer `llslurl.cpp` — the same forms, the same clamps,
the same rejections. No SLurl form is invented here: every
accepted and rejected shape comes from the trunk file or its
tests.

Accepted by `parseUrl` (strict — genuine links only, so an
external deep link never fires on a plain region name):

- `secondlife://Region/x/y/z`, `sl://Region/x/y/z`
- `secondlife:///app/teleport/Region/x/y/z` and
  `secondlife:///app/worldmap/Region/x/y/z` (also the
  `secondlife://app/…` single-slash spelling)
- grid-qualified viewer links:
  `secondlife://util.aditi.lindenlab.com/secondlife/Region/x/y/z`
  (grid host kept as `gridHost`)
- `hop://grid.osgrid.org:8002/Region/x/y/z` (host authority +
  optional port, `app/teleport/` and `app/worldmap/` too)
- `https://maps.secondlife.com/secondlife/Region/x/y/z`,
  `https://(www.)slurl.com/secondlife/Region/x/y/z`

Accepted additionally by `parse` (the login / map field):

- `uri:Region&x&y&z` login start URIs (1 part = region only,
  4 parts = region + coords)
- `Region/x/y/z` coordinate strings, percent-decoded
- plain region names (defaults 128/128/30)

Rejected (the trunk's test list, verbatim):
empty / blank input; `secondlife:///app/agent/…`,
`sl:///app/chat/…` (non-location `app/` actions);
`hop://host/` with no region; `hop:///Region/…` (no host);
`https://example.com/secondlife/…` and
`https://evil.example/?next=maps.secondlife.com/…` (wrong host
— the host check runs on the authority, never on a substring);
`javascript:…` and every other non-SLurl scheme (any `:` in a
non-`uri:` input is rejected rather than misread as a region);
`Region/notacoord`; `Region/1/2/3/4` (5 segments); `<script>`.

Rules, verbatim from the trunk:

- Region names match `[\w .'-]{1,64}` after strict
  percent-UTF-8 decoding (malformed `%` sequences fail the
  whole parse; `+` stays a literal `+`).
- Coordinates parse as integers, else as doubles rounded half
  away from zero (`127.6` → `128` — the trunk's Kitely vector,
  `hop://login.kitely.com:8002/Kitely%20Welcome%20Center/127.6/64.2`
  — Kitely Welcome Center, 127.6 → 128, 64.2 → 64),
  then clamp: x/y 0...255, z 0...4095. Out-of-range doubles are
  clamped before `Int` conversion (Swift `Int` traps on
  out-of-range doubles where Kotlin saturates — same observable
  result, no crash).
- Query strings and fragments are stripped before parsing
  (`?title=Bay` on a web-map link is ignored).
- `matchKnownGridKey`: `osgrid.org` → `osgrid`, `kitely.com` →
  `kitely`, `aditi.lindenlab.com` → `aditi`,
  `agni.lindenlab.com` / `*.secondlife.com` → `agni`. The keys
  are the trunk's `Grid.byKey` keys, which macOS
  `LinkpointGrid.key` mirrors.
- `toStartLocationUri()` is `uri:Region&x&y&z` — the exact form
  base `LoginClient.normalizeStart` validates
  (`Login.kt:189-199`: `uri:` + region + `&`-joined coords,
  defaults 128/128/30, region regex, 1-or-4-part rule).
  `toDisplayLabel()` is `Region (x, y, z)`;
  `toCoordinatePath()` is `Region/x/y/z`.

## 2. Login flow — custom start location

The trunk's `LoginScreen` custom-start mode, translated to the
macOS login window (design B.3):

- The Start picker gains a third segmented option, "Custom"
  (Last / Home / Custom). Selecting it opens the field;
  selecting Last/Home clears the custom mode and destination.
- The field label is the trunk's: "Region, Region/x/y/z, or
  SLurl". Typing parses live through `MacSlurlParser.parse`:
  a valid parse shows "Destination: Region (x, y, z)" and sets
  the login `start` to the `uri:` form (plus the grid hint
  when the link names a known grid); an invalid non-empty
  input shows the trunk's error copy, "Enter a valid region
  name, Region/x/y/z, or SLurl", and leaves `start`
  untouched — the trunk's behaviour, not a new gate.
- Tab order: grid → first name → last name → password →
  custom-start field → Log In. Return in the field submits
  the login, like the password field.
- `LoginViewModel.applySlurlDestination(_:)` is the external
  entry point: grid hint + custom destination. A saved account
  whose start is a `uri:` restores the custom mode with its
  destination on select — grid untouched, the account's grid
  is authoritative there.
- The login call itself is unchanged: `startLocation` (now
  possibly a `uri:` string) is passed straight to
  `CoreLoginService.login`, and base `normalizeStart` accepts
  it. No live-login leg: the cycle-1 login spec still governs,
  and no shell has run a live login from its own code.

Known parity edge (shared with the trunk): custom mode with
an empty or invalid field leaves `start` at its previous
value (Last/Home), so the login goes to the previous start
while the picker reads "Custom". The trunk has the same shape;
no gate was invented here.

## 3. Teleport flow — confirm, then the adapter

The trunk's `ViewerHost.handleExternalSlurl` /
`confirmPendingTeleport` + `Root.ExternalTeleportConfirmDialog`,
translated:

- `MacSlurlDeepLinkHandler` (`Linkpoint/MacSlurlDeepLink.swift`)
  holds the trunk's `pendingLoginDestination` /
  `pendingTeleportPrompt` pair. `handleExternalSlurl(_:isConnected:)`
  parses with the strict `parseUrl` (plain regions never reach
  the prompt), prefills login while disconnected, queues the
  prompt while connected, returns false for non-SLurl URLs.
- The confirm is a sheet on the main window
  (`MacExternalTeleportConfirmView`): "Teleport to SLurl?",
  "External link" / "External link · <host>", the destination
  label, the grid-host line, the trunk's explainer copy.
  Keyboard-first: Escape cancels, Return teleports.
- Confirm calls `MacTeleportSessionAdapter.launchSlurlTeleport(_:)`,
  which mirrors `retry()` exactly: it starts the session
  (INITIATING, destination = the coordinate path, fresh attempt
  id), then hands the re-issue to the attached handler or parks
  it in `pendingReissue`. The re-issue carries the parsed
  `MacSlurlDestination` (`MacPendingTeleportReissue.slurl`), so
  the session cycle re-issues from the exact region +
  coordinates instead of re-parsing the path. The teleport
  window opens so the progress shows.
- No live teleport leg: today no session cycle is attached, so
  the re-issue parks and the panel shows its existing "waiting
  on the session cycle — nothing has been sent yet" line. The
  wiring that delivers a parked SLurl re-issue through the live
  `ViewerSession.teleport(regionName:x:y:z:)` (the export the
  Area Search adapter already calls) is the session cycle's
  job, not this cycle's.
- The teleport window's destination display
  (`MacTeleportSessionAdapter.destinationDisplay`) now shows
  the parsed label ("Region (x, y, z)") for coordinate paths
  and `uri:` starts. A plain region name is NOT dressed up
  with default coordinates — the label would imply a
  coordinate teleport the user never asked for.

## 4. Deep-link registration — `Info.plist`

macOS registers custom URL schemes in the Info.plist — never
an AndroidManifest copy. `Linkpoint/Info.plist` (new) declares
`CFBundleURLTypes` with role Viewer, name
`app.linkpoint.mac.slurl`, schemes `secondlife`, `sl`, `hop`
(the trunk's three intent-filter schemes). The app receives
them through `.onOpenURL` on the main window
(`LinkpointApp.handleSlurlURL`).

The project previously generated its Info.plist
(`GENERATE_INFOPLIST_FILE = YES`). Both configs (Debug +
Release) now set `GENERATE_INFOPLIST_FILE = NO` and
`INFOPLIST_FILE = Linkpoint/Info.plist`; the build system
still fills in the bundle identifier, version, and executable
keys, and `INFOPLIST_KEY_*` entries still merge. The plist is
a file reference in the project (`...E4`); it is NOT in the
Sources build phase.

NOT registered, honestly: `https://maps.secondlife.com/…`
links. An https link reaches an app only via Associated
Domains (applinks), which needs an Apple App Site Association
file on Linden's servers — outside this repo's control. No
associated-domains entitlement was added (without the AASA
file it does nothing). The web-map form is still parseable by
`MacSlurlParser.parseUrl` when pasted or clicked in-app; the
OS just won't route the https link to the viewer.

## 5. Map / Grid Splash equivalents

- The trunk's `MapScreen` teleport field ("Teleport to region
  or SLurl") has no macOS counterpart yet: the macOS minimap
  (U-79) deliberately offers no teleport button until the
  direct-handle verb lands (D-U79-8), and no teleport field
  was added to it here. The teleport window's destination
  display (§3) is this cycle's map-side surface: a SLurl
  destination in flight shows its parsed label there.
- The trunk's `GridSplashPanel` (destinations guide, SLurl
  tap-to-select, `GridSplashInfo` live grid metadata) has no
  macOS counterpart: there is no Grid Splash / destinations
  panel on macOS. The login custom-start field (§2) is the
  macOS destination-selection surface. `GridSplashInfo.kt`'s
  re-export of the parser (`typealias SlurlParser`) is noted
  only — the macOS file is the parser itself, not a re-export.
- `SlurlManifestAndFlowTest.kt`'s manifest assertions map to
  the vectors script's R1c checks (schemes in `Info.plist`,
  handler + confirm-view wiring in `LinkpointApp`, parser use
  in the login field and the teleport display).

## Divergences and follow-ups

- **F74.1 — the parser belongs in base commonMain.** The trunk
  keeps `SlurlParser` in shared core; this cycle's copy is
  shell-local only because base-seed is read-only this cycle
  (U-67 in flight, Session 2 flag). Moving it into
  linkpoint-base commonMain (and deleting the shell copy) is
  a base follow-up, not done here.
- **F74.2 — no live teleport leg.** Confirm → adapter start →
  parked re-issue. The session-cycle delivery through the live
  `ViewerSession` is still owed, like every other live
  teleport in this shell.
- **F74.3 — no associated-domains registration** (§4): needs
  Linden's AASA file; not claimable from this repo.
- **F74.4 — no minimap teleport field** (§5): gated on the
  direct-handle verb (D-U79-8).
- **F74.5 — no Grid Splash panel** (§5): a destinations guide
  is a separate chunk, not this one.
- **F74.6 — first Xcode build.** The `.onOpenURL` wiring, the
  `.sheet(item:)` confirm presentation, the static-Info.plist
  switch (`GENERATE_INFOPLIST_FILE = NO` + `INFOPLIST_FILE`),
  and the LoginView segmented-picker binding are first-Xcode-build
  items: correct in the source only, Apple proof pending (no
  Xcode on this VM).
- **F74.7 — no iOS copy.** Nothing here was copied from the
  iOS shell, and nothing in this leg goes to it: iOS writes
  its own parser, its own login field, and its own URL-type
  registration in its own repo, under its own parameters.
