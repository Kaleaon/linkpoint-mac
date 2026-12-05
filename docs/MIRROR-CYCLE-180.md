# Mirror cycle 180 — macOS leg: on-device local region (Android PR #23)

- **Target:** Android PR #23, merge `b9b7629c` (first parent
  `e70ddb41`, second parent `1b814082`), "Add on-device local
  region simulator" — 4 commits, 11 files +1103/−27. Read
  from the compare `e70ddb41...b9b7629c` re-verified read-only
  this cycle (ahead_by 4, behind_by 0; merge_base
  `e70ddb41…`) plus a commit readback of `b9b7629c`
  (parents exactly `e70ddb41…` + `1b814082…`).
- **Result: LANDED** (shell surface + parity spec; the server
  itself is base work — see F180-B1).
- **Date:** 2026-12-05 ~14:13–14:25 CST.
- **STATE.md:** NOT edited — the shared Apple STATE.md's last
  marker is Session 669 START ~14:10 CST (Appetize verdict
  watch, read-only w.r.t. the tree, IN FLIGHT at cycle start).
  Per the brief, the macOS leg records the cycle here
  instead; the loop session does not write mac-seed files,
  so no locked file was touched. Base-seed untouched
  (read-only grep only; U-67 in flight, Session 2 flag — no
  WORK-QUEUE claim). The stranded macOS cycle-88 record
  commit `c40ef47` was NOT pushed (needs Joe's go-ahead on
  the flagged fetch; not re-asked, not re-reported as new).
  No Xcode compile — Apple proof pending.

## Files landed

- `Linkpoint/LocalRegion.swift` (new) — `LocalRegion`
  constants + `isPrivateLANAddress` + `lanAddress()` +
  `residentsFileURL`; `LocalRegionStatus` (stopped /
  waitingOnBase / starting / hosting / failed);
  `LocalRegionStore` (UserDefaults intent + Keychain invite
  code + `setHosting` seam); `LocalRegionSettingsView`
  (Settings "Local Region" tab).
- `Linkpoint/CoreLoginService.swift` — `.localRegion` case
  (key `local`, label "On-device Local Region", login URL
  `http://127.0.0.1:19000/login`) + `builtIn`.
- `Linkpoint/LoginViewModel.swift` — `knownGridKeys` gains
  `"local"`; `sanitized` maps legacy `"mock"` → `"local"`.
- `Linkpoint/LoginView.swift` — `.localRegion` caption on
  the login screen.
- `Linkpoint/LinkpointBaseLoginService.swift` — generic
  `MacKeychainStore` secret helpers (`storeSecret` /
  `secret` / `removeSecret`).
- `Linkpoint/LinkpointApp.swift` — app-level
  `localRegionStore` + Settings "Local Region" tab (after
  Updates, before About).
- `Linkpoint.xcodeproj/project.pbxproj` —
  `LocalRegion.swift` registered, ids `...00000135`
  (build file `A1B2C3D40001000100000135`, file ref
  `A1B2C3D40003000300000135`; live max was `...00000134`).
- `README.md` — cycle-180 status line.
- `docs/PR23-LOCAL-REGION-MACOS.md` (new) — parity spec
  (decisions D180-1..10, vectors V180-1..8, findings
  F180-1..8, base follow-ups F180-B1..B4, open items
  O180-1..5).
- `docs/MIRROR-CYCLE-180.md` (this file) — cycle record.

## Push shas (verified by API readback)

- Code: local `d3cac6d` → remote
  `c9feefb78391cb7c5695e813ee60208c909ae496`, parent exactly
  `b3878712d1d652097a129c006a2e7733fe519816`, tree
  `ff93dbdce2dfb05b71f7c23acedf8b9f466d0225` == local
  (9 files; remote head re-verified after the ref PATCH).
- Record: local `9725c4f` → remote
  `ed0def19f48df5959fab9838d4ff85bac6ce0463`, tree
  `77f22f2d2ae6111d1b93a0a333649db14ed603ab` == local
  (this file).

## Trunk source (re-read from the compare, not briefed)

- `LocalGridServer.kt` (new, 655 lines): HTTP :19000 / UDP
  :19001, region "Linkpoint Local" at 1000,1000, flat 24 m
  terrain, water 20 m, spawn 128/128/25, 4 starter prims,
  `/get_grid_info`, `login_to_simulator`, seed/eq (8 s
  poll)/inv capabilities, deterministic resident UUIDs,
  invite-code gate, inventory skeleton (Objects 6 /
  Notecards 7 / Textures 0), UDP handshake + chat broadcast
  (1024 cap) + movement flags + logout.
- `LocalGridService.kt` (new, 158 lines): Android foreground
  service, `dataSync` type, persistent notification, LAN
  address from private ranges only.
- `Login.kt`: `Grid.LOCAL` (key `local`, :19000/login),
  `LEGACY_MOCK_KEY = "mock"`, `byKey("mock")` → LOCAL.
- `XmlRpc.kt`: new `methodResponse` + `parseMethodCall`.
- `Prefs.kt`: `localGridEnabled` / `localGridShareable` /
  `localGridAccessCode` (8-digit, secure storage); `gridKey`
  migrates `"mock"` → `"local"`.
- `MoreScreens.kt`: `LocalRegionSettingsPanel`.
- `LoginScreen.kt`: debug-only MOCK preset gone;
  `Grid.ALL` (now incl. LOCAL) is the preset list.
- Tests: `LocalGridServerTest` (3 tests) +
  `LoginTest.onDeviceGridReplacesLegacyMockPreset`.

## Base read (read-only — base-seed HEAD c7a163f)

- No `LocalGridServer`, no `XmlRpc.parseMethodCall` /
  `methodResponse`, no `Grid.LOCAL` anywhere in
  `src/commonMain` — the server, the grid preset, and the
  XML-RPC server half are all base follow-ups (F180-B1/B2/B3).
  The shell half landed here does not depend on them except
  for hosting; the `.localRegion` login preset is live
  against any server answering at :19000 today (F180-2).

## Verification (actually run)

- Swift scanner balance on all 6 touched Swift files:
  `LocalRegion.swift`, `CoreLoginService.swift`,
  `LoginViewModel.swift`, `LoginView.swift`,
  `LinkpointBaseLoginService.swift`, `LinkpointApp.swift`
  — all balanced (braces/parens/brackets, strings and
  comments stripped).
- pbxproj referential validation: 212 build files, 0
  unresolved fileRefs; 212 Sources entries, 0 missing
  build files; new id `...00000135` present in all four
  places (build file, file reference, group children,
  Sources phase).
- OpenSim answering check: `http://127.0.0.1:9000/` →
  HTTP 404 (up; 404 is its no-route answer).
- Remote head re-read immediately before pushing:
  `b3878712`, tree `440e0a23…` == local parent `bf5dc4d`'s
  tree — push built on the fresh head, never a stale one.
  Post-push API readback: head `c9feefb7`, parent exactly
  `b3878712`, tree `ff93dbdc` == local, all 9 files.
- NOT run (no Xcode here): no compile, no first Xcode
  build, no live login round-trip against a local-region
  server (vectors V180-6/V180-7 are first-build vectors).
- `vectors.py` NOT extended this cycle (shared file,
  append race with the parallel iOS leg — see F180-8 in
  the spec doc); the verification above is what ran.
- Disk 59 GB free at end (above the 55 GB floor; no
  downloads this cycle).

## Open (carried)

- O180-1 first Xcode build; O180-2 renderer remainder
  (starter prims + flat terrain into Filament); O180-3
  live login round-trip; O180-4 menu-bar hosting
  indicator; O180-5 `vectors.py` section + the F180-3 key
  collision (PC `"local"` vs trunk `"local"`) for the
  coordinator. Base follow-ups F180-B1..B4 in the spec doc.
