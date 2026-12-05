# PR #23 — On-device Local Region, macOS leg (mirror cycle 180)

- **Target:** Android PR #23, merge `b9b7629c` (first parent
  `e70ddb41`, second parent `1b814082`), "Add on-device local
  region simulator" — 4 commits (`c17f8943` server + UI,
  `0e342456` CI fix, `1b814082` UDP handshake stabilisation),
  11 files +1103/−27. Verified read-only this cycle via
  `gh.py` compare `e70ddb41...b9b7629c` (ahead_by 4, behind_by
  0; merge_base `e70ddb41…`) and a commit readback of
  `b9b7629c` (parents exactly `e70ddb41…` + `1b814082…`).
- **Result:** LANDED (shell surface + parity spec; the server
  itself is base work — see F180-B1).
- **Date:** 2026-12-05 ~14:15–14:45 CST.
- **STATE.md:** NOT edited — the shared Apple STATE.md's last
  marker is Session 669 START ~14:10 CST (Appetize verdict
  watch, read-only w.r.t. the tree, in flight at cycle start).
  Per the brief, the macOS leg records the cycle in
  `docs/MIRROR-CYCLE-180.md` instead; the loop session does
  not write mac-seed files, so no locked file was touched.
  Base-seed untouched (read-only grep only; U-67 in flight,
  Session 2 flag — no WORK-QUEUE claim). The stranded macOS
  cycle-88 record commit `c40ef47` was NOT pushed. No Xcode
  compile — Apple proof pending.

## What PR #23 is (trunk source, read from the compare)

A deliberately small, single-region OpenSimulator-compatible
runtime hosted by the app itself — XML-RPC login, seed
capabilities, a small inventory tree, one UDP region,
prim/avatar updates, nearby chat. Scripts, physics, uploads,
and region crossings are NOT implemented.

- `core/.../sim/LocalGridServer.kt` (new, 655 lines): the
  server. HTTP on 19000 (`DEFAULT_HTTP_PORT`), UDP on 19001
  (`DEFAULT_UDP_PORT`); region "Linkpoint Local" at 1000,1000
  (`REGION_X`/`REGION_Y`); flat terrain 24 m (`TERRAIN_HEIGHT`),
  water 20 m (`WATER_HEIGHT`); spawn 128/128/25; 4 starter
  prims (`SCENE_OBJECTS`); `/get_grid_info`,
  `POST /login` (`login_to_simulator`), `/seed/<token>`,
  `/eq/<token>` (8 s long poll), `/inv/<token>`; deterministic
  resident/inventory UUIDs
  (`UUID.nameUUIDFromBytes("linkpoint-local:<key>")` /
  `"linkpoint-inventory:<key>"`, key = lowercase
  `"first last"`); names normalised (`[^A-Za-z0-9' -]`
  stripped, 31 chars, defaults Resident/Visitor); invite
  code checked as `MessageDigest.isEqual(md5-hashed passwd,
  hashPassword(code))`; inventory skeleton My Inventory /
  Objects (6, "Starter cube") / Notecards (7, "Welcome") /
  Textures (0, "Local texture"); UDP `UseCircuitCode` →
  `CompleteAgentMovement` → `AgentMovementComplete` +
  `RegionHandshake` + 256 `LayerData` patches +
  `ObjectUpdate` prims + avatar updates; `ChatFromViewer`
  broadcast as `ChatFromSimulator` (1024-char cap);
  `AgentUpdate` movement (0x1/0x2 ±x, 0x4/0x8 ±y, step 1.0
  run / 0.35 walk, clamp 1..255, z pinned to terrain+1);
  `LogoutRequest` → `LogoutReply` + peer removal.
- `app/.../LocalGridService.kt` (new, 158 lines): the Android
  foreground service — `dataSync` type, persistent
  notification, `Starting` / `Hosting(loginUrl, shareable,
  inviteCode)` / `Failed` status flow, LAN address picked
  from private ranges only (10/8, 172.16/12, 192.168/16).
- `core/.../login/Login.kt`: `Grid.LOCAL` (key `local`,
  label "On-device Local Region",
  `http://127.0.0.1:19000/login`), `LEGACY_MOCK_KEY =
  "mock"`, `byKey("mock")` → LOCAL, `ALL` gains LOCAL.
- `core/.../login/XmlRpc.kt`: new `methodResponse` +
  `parseMethodCall` (+ shared `parseDocument` refactor).
- `app/.../data/Prefs.kt`: `localGridEnabled`,
  `localGridShareable`, `localGridAccessCode` (8-digit,
  generated once, secure storage); `gridKey` migrates
  `"mock"` → `"local"` on read.
- `app/.../ui/MoreScreens.kt`: `LocalRegionSettingsPanel`
  ("Settings & appearance → Your Local Region") — toggle,
  Device only / Share on Wi-Fi/LAN radios, login URL +
  invite code with Copy buttons, trusted-network warning.
- `app/.../ui/LoginScreen.kt`: the debug-only MOCK preset is
  gone; `Grid.ALL` (now incl. LOCAL) is the preset list in
  all builds.
- Tests: `LocalGridServerTest` (3 tests — XML-RPC round-trip,
  stable resident + persistence across restarts, LAN invite
  code + full UDP handshake with terrain/object decode) and
  `LoginTest.onDeviceGridReplacesLegacyMockPreset`.

## Decisions (macOS parameters, translation never copy)

- **D180-1 — Grid preset is a new case, not a rename of
  `.localOpenSim`.** `LinkpointGrid.localRegion` (key
  `local`, label "On-device Local Region", login URL
  `http://127.0.0.1:19000/login`) joins `builtIn`, so the
  login screen's `ForEach(LinkpointGrid.builtIn)` picker
  offers it with no picker change — the trunk's
  `Grid.ALL`-gains-LOCAL parallel. `.localOpenSim`
  (127.0.0.1:9000, the dev OpenSim) is a DIFFERENT grid and
  stays: different process, different ports, different
  purpose. A login-screen caption names the region and the
  invite-code-as-password rule, the `.localOpenSim`
  caption's precedent.
- **D180-2 — Legacy `"mock"` maps to the local region.**
  `SavedAccount.sanitized` maps gridKey `"mock"` → `"local"`
  (trunk `Grid.byKey` + `Prefs.gridKey` migration parity);
  `knownGridKeys` gains `"local"`. A `"mock"` profile lands
  on the local region, never on Agni; `"local-opensim"`
  profiles are untouched.
- **D180-3 — Hosting is in-process, not a foreground
  service.** macOS has no Android foreground service: the
  base server runs in-process while the app runs, and
  hosting ends when the app quits. The pane's status line
  is the visible surface (a menu-bar status item is O180-4).
  No new entitlement is needed — `network.server` (incoming
  UDP) and `network.client` (login RPC) are already in
  `Linkpoint.entitlements`.
- **D180-4 — The toggle persists intent; nothing fakes
  hosting.** Until base lands the server surface (F180-B1),
  `LocalRegionStore` derives status `.waitingOnBase` from the
  stored intent and `.hosting` is reachable only through
  `setHosting`, which only the wiring cycle calls from a
  live base server. The pane says so in plain words.
- **D180-5 — Settings tab, keyboard-first.** The pane is a
  tab of the app's Settings window (⌘,), a `Form` like the
  other panes — Toggle + radio-group Picker + Copy buttons,
  Tab-ordered, Space-activated. No sheets, no touch
  targets, no safe areas. The trunk's foreground
  notification has no macOS equivalent and is not
  imitated.
- **D180-6 — LAN sharing never advertises a public
  address.** `LocalRegion.lanAddress()` (getifaddrs,
  non-loopback IPv4, preferring `en0`) returns nil when no
  private LAN address exists, and the pane falls back to
  the loopback URL — the trunk throws instead of sharing
  publicly, and this shell does the same by construction.
  The private-range check is the trunk's
  `isPrivateLanAddress`, value for value.
- **D180-7 — The invite code is a Keychain secret.**
  8 digits, generated once with `SecRandomCopyBytes`,
  stored via new generic `MacKeychainStore.storeSecret` /
  `secret` / `removeSecret` (same service as the password
  hashes, `WhenUnlockedThisDeviceOnly`). Never in
  UserDefaults, never in a plist, never in a log — the
  password-hash precedent. In device-only mode no code is
  set and any password logs in (trunk `login()` checks the
  code only when one is configured).
- **D180-8 — Resident identities live in Application
  Support.** `LocalRegion.residentsFileURL` names
  `Application Support/Linkpoint/local-region/
  residents.properties` — the Android
  `filesDir/local-grid/residents.properties` translated.
  The base server owns the file's format; the shell only
  names the path so the pane can say where identities live.
- **D180-9 — The renderer remainder is the next chunk.**
  The four starter prims and the flat terrain are pinned as
  data (`LocalRegion.starterObjects`, `terrainHeight`) but
  NOT rendered: turning the server's `ObjectUpdate` /
  `LayerData` packets into Filament prims/terrain is O180-2.
  No prim is drawn, no terrain is drawn, and the spec does
  not claim otherwise.
- **D180-10 — Per-install prefs, not per-account.** The
  store is `UserDefaults` per install (the trunk's `Prefs`
  is one `SharedPreferences` per install — the
  media-playback precedent): no `setAccount`, no
  per-account file.

## Files landed

- `Linkpoint/LocalRegion.swift` (new) — `LocalRegion`
  constants + `isPrivateLANAddress` + `lanAddress()` +
  `residentsFileURL`; `LocalRegionStatus` (stopped /
  waitingOnBase / starting / hosting / failed);
  `LocalRegionStore` (UserDefaults intent + Keychain invite
  code + `setHosting` seam); `LocalRegionSettingsView`
  (Settings tab).
- `Linkpoint/CoreLoginService.swift` — `.localRegion` case
  (key / label / login URL) + `builtIn`.
- `Linkpoint/LoginViewModel.swift` — `knownGridKeys` gains
  `"local"`; `sanitized` maps `"mock"` → `"local"`.
- `Linkpoint/LoginView.swift` — `.localRegion` caption on
  the login screen.
- `Linkpoint/LinkpointBaseLoginService.swift` — generic
  `MacKeychainStore` secret helpers.
- `Linkpoint/LinkpointApp.swift` — app-level
  `localRegionStore` + Settings "Local Region" tab (after
  Updates, before About).
- `Linkpoint.xcodeproj/project.pbxproj` — `LocalRegion.swift`
  registered, ids `...00000135` (build file
  `A1B2C3D40001000100000135`, file ref
  `A1B2C3D40003000300000135`; live max was `...00000134`).
- `README.md` — cycle-180 status line.
- `docs/PR23-LOCAL-REGION-MACOS.md` (this file) — parity spec.
- `docs/MIRROR-CYCLE-180.md` — cycle record.

## Test vectors (macOS, no Xcode — what the first build checks)

- **V180-1 — Grid preset.** Login screen grid picker lists
  "On-device Local Region" between the dev OpenSim entry
  and the custom grids; selecting it sets login URL
  `http://127.0.0.1:19000/login` and shows the caption.
- **V180-2 — Legacy mock migration.** A saved profile with
  gridKey `"mock"` loads as the local region (gridKey
  `"local"`, URL :19000); a `"local-opensim"` profile still
  loads as the dev OpenSim at :9000.
- **V180-3 — Device-only intent.** Toggle on, Access =
  Device only: intent persists across relaunch
  (UserDefaults keys
  `app.linkpoint.mac.localRegion.enabled/shareable`);
  status reads waitingOnBase until F180-B1 lands; the pane
  shows the loopback login URL with a working Copy button.
- **V180-4 — LAN intent.** Access = Share on Wi-Fi/LAN:
  the pane shows `http://<private-LAN>:19000/login` when a
  private address exists, else falls back to loopback and
  never shows a public address; the invite code row appears
  with an 8-digit code and a working Copy button.
- **V180-5 — Invite code stability.** The code is identical
  across relaunch (Keychain) and across store instances;
  it is absent from UserDefaults and from any plist.
- **V180-6 — Login against a live local-region server.**
  With a server answering at :19000 (base build or the
  Android host), logging in as any "First Last" succeeds,
  returns region "Linkpoint Local" at 1000,1000, and the
  inventory skeleton (My Inventory / Objects / Notecards /
  Textures). In LAN mode a wrong invite code fails with
  `bad_credentials`.
- **V180-7 — Persistence across restarts.** Logging in
  twice as the same name returns the same agent id (the
  deterministic `linkpoint-local:<key>` derivation, base
  side — the shell asserts the id, it does not derive it).
- **V180-8 — pbxproj referential integrity.** Every
  `PBXBuildFile.fileRef` resolves to a `PBXFileReference`,
  every Sources entry has a build file, the new ids are
  unique and referenced in all four places (validated by
  script this cycle — see the cycle record).

## Findings

- **F180-1 — Base has no local-region surface at all
  (head `c7a163f`).** No `LocalGridServer`, no
  `XmlRpc.parseMethodCall` / `methodResponse`, no
  `Grid.LOCAL` in base-seed (read-only grep). The server,
  the login-grid preset, and the XML-RPC server half are
  all base follow-ups (F180-B1/B2/B3) — the shell half
  landed here does not depend on them except for hosting.
- **F180-2 — The login path is live without base work.**
  Base `LoginClient.login` already sends the
  `login_to_simulator` XML-RPC to whatever grid URL it is
  given, so the `.localRegion` preset logs in against ANY
  local-region server answering at :19000 today — the
  `.localOpenSim`-against-local-OpenSim precedent. Only
  hosting waits on base.
- **F180-3 — The trunk's `Grid.LOCAL` and the PC's
  `"local"` key may collide.** The O3 comment in
  `LoginViewModel` records the PC using key `"local"` for
  its local-OpenSim grid; the trunk (and now macOS) uses
  `"local"` for the :19000 simulator. A saved profile
  moving PC → Mac with key `"local"` would resolve to the
  simulator on macOS. Raised to the coordinator, not
  settled here — the trunk's key wins on macOS because
  this leg mirrors the trunk.
- **F180-4 — No live-socket tests on macOS.** The trunk's
  `LocalGridServerTest` drives a real UDP handshake; the
  macOS shell has no test harness for that and no Xcode
  here. V180-6/V180-7 are first-Xcode-build vectors, not
  run claims.
- **F180-5 — The trunk test pins the wire, not the UI.**
  `lanInviteCodeProtectsLoginAndUdpStreamsRegion` proves
  the invite-code gate + the full UDP handshake (Region
  Handshake, flat 24 m terrain, >0 objects) on the trunk;
  the macOS shell asserts the same behaviour through its
  own login path once a server exists (V180-6).
- **F180-6 — Entitlements already cover hosting.**
  `network.server` was added for the simulator circuit's
  incoming UDP in an earlier cycle; this cycle adds no
  entitlement and no file-access change (residents live in
  the container's Application Support, allowed without an
  entitlement).
- **F180-7 — Menu-bar presence is a follow-up, not a
  gap in this chunk.** Android's foreground notification
  ("Running · visitors can join") has no macOS
  equivalent in this cycle; the pane's status line is the
  surface. A menu-bar item while hosting is O180-4.
- **F180-8 — `vectors.py` NOT extended this cycle.** The
  shared Apple `vectors.py` is append-raced with the
  parallel iOS leg; the brief's verification (Swift
  scanner balance + pbxproj referential validation +
  OpenSim answering check) is what ran. A vectors section
  for this leg is a follow-up for the coordinator, not
  silently skipped work.

## Base follow-ups

- **F180-B1 — `LocalGridServer` in linkpoint-base
  commonMain** (trunk `LocalGridServer.kt`, 655 lines:
  HTTP :19000 / UDP :19001, `/get_grid_info`, login,
  seed/eq/inv capabilities, inventory skeleton, UDP
  region, chat broadcast, deterministic resident UUIDs,
  `residents.properties` persistence) + the framework
  export the macOS shell's `LocalRegionStore.setHosting`
  seam calls. Blocks actual hosting on macOS.
- **F180-B2 — `Grid.LOCAL` in base `Login.kt`** (key
  `local`, login URL :19000, `LEGACY_MOCK_KEY` + `byKey`
  mapping) so the base-side grid list matches the shell
  preset and the trunk.
- **F180-B3 — `XmlRpc.methodResponse` + `parseMethodCall`
  in base `XmlRpc.kt`** (the server half of the login
  RPC; the client half `parseResponse` already exists).
- **F180-B4 — Deterministic UUID derivation in base**
  (`UUID.nameUUIDFromBytes("linkpoint-local:<key>")` /
  `"linkpoint-inventory:<key>"`): the shell must NOT
  reimplement it in Swift — resident identity is the
  server's derivation, and the shell asserts it (V180-7)
  rather than computing it.

## Open items

- **O180-1 — First Xcode build** (standing): the whole
  shell, including this cycle's files, is unverified until
  Xcode compiles it.
- **O180-2 — Renderer remainder:** turn the server's
  `LayerData` (flat 24 m terrain) + `ObjectUpdate` starter
  prims into Filament terrain/prims in the world view.
- **O180-3 — Live login round-trip:** V180-6/V180-7
  against a real local-region server (base build or
  Android host) from the macOS login screen.
- **O180-4 — Menu-bar hosting indicator** while the
  region runs (the Android foreground notification's
  macOS equivalent).
- **O180-5 — `vectors.py` section** for this leg (see
  F180-8) + the coordinator's call on the F180-3 key
  collision (PC `"local"` vs trunk `"local"`).
