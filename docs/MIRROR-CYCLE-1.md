# Mirror cycle 1 — macOS login screen (Nov 30, 2026)

Mirror target: **LOGIN-SCREEN PARITY MILESTONE** — the first macOS shell
code: a login screen over linkpoint-base, mirroring the login milestone
shipped on Windows (linkpoint-pc 6.0.1) and live on Android.

## What landed

- `Linkpoint/LinkpointApp.swift` — `@main` app: multi-window
  `WindowGroup`, full menu bar (File > New Window, Account > Log Out),
  centered fixed-size login window per design B.3.
- `Linkpoint/LoginView.swift` — the login screen (design B.3 macOS
  form): grid picker, first/last name, password with show/hide,
  start-location picker, save-account toggle, error display, MFA as a
  sheet attached to the login window, add-custom-grid as a popover,
  saved accounts as a source-list sidebar.
- `Linkpoint/LoginViewModel.swift` — form state machine; drives
  `CoreLoginService`; saved-account profiles in UserDefaults.
- `Linkpoint/CoreLoginService.swift` — the base API surface wired
  against, documented from the read-only base tree (see below).
- `Linkpoint/LinkpointBaseLoginService.swift` — the Kotlin/Native
  adapter: base `LoginClient.login` over the Apple `createHttp()`
  actual, plus the macOS Keychain store for the login hash.
- `Linkpoint/SessionView.swift` — post-login scaffold showing the
  login result + Log Out (local teardown this cycle).
- `Linkpoint/Linkpoint.entitlements` — App Sandbox + network
  client/server + user-selected file access.
- `Linkpoint.xcodeproj/project.pbxproj` — Xcode project linking the
  base framework (expected at `Frameworks/LinkpointBase.xcframework`).
- `Frameworks/README.md` — how to build/drop in the framework.

## Base API surface wired against (read-only; base-seed untouched)

Base HEAD at this cycle: `9942442` "U-58 Animesh core side" (U-58 in
flight, main session's). Files read, none modified:

- `login/Login.kt` — `Grid` (AGNI/ADITI/OSGRID/KITELY; MOCK is the
  Android-emulator address 10.0.2.2 and is NOT used on macOS),
  `LoginRequest`, `LoginResult`, `LoginClient.login(http, req)`,
  `hashPassword` (16-char truncation only for Second Life servers;
  OpenSim hashes the whole password; `$1$` values pass through),
  `parseName`, `buildParams`, `LoginFailure` codes.
- `ViewerSession.kt` — `connect(result)`, `logout()` (5 s grace).
  Wiring deferred to the session cycle (see below).
- `net/Http.kt` + `appleMain/net/HttpNSURLSession.kt` —
  `createHttp(): Http` (NSURLSession, ephemeral, no cookies).
- `ViewerIdentity.kt` — channel "Linkpoint Viewer", version "2.0.0".
- `build.gradle.kts` — Apple targets `macosArm64()` / `macosX64()`;
  no explicit framework `baseName` set — the generated module name
  is the first thing the first Xcode build must confirm.

## Verification performed

- **Live login against the local OpenSim (127.0.0.1:9000), the
  exact request the base builds** (Python re-implementation of
  `LoginClient.buildParams` + `XmlRpc.methodCall`, platform
  "Mac OS X", whole-password hash, device-id-derived id0/mac):
  first attempt with the wrong last name failed `key` (expected);
  second attempt answered `presence` (stale presence from another
  session); after ~60 s the retry succeeded — `login: true`,
  "Welcome, Avatar!", agent + session ids present, first/last
  "Linkpoint Tester", sim 127.0.0.1:9000, region (256000, 256000),
  seed capability present, circuit code present, inventory-root
  present. The contract the Swift code calls is live-proven.
- **No live-socket MockGrid tests** — excluded per the mirror rules.
- **Swift review (no Swift toolchain on this VM):** brace/paren
  balance checked mechanically on all six Swift files; entitlements
  plist parsed as XML; project.pbxproj generated with referential
  validation (33 objects, every reference resolves). Two review
  fixes applied before commit: `GridRow` title+content form, and
  custom-grid `ForEach` identity by login URL (all custom grids share
  the key "custom").
- **Disk:** 55 GB free at start and end — exactly at the floor; no
  downloads, no clones, no installs.

## Pending (honest, not hidden)

- **Apple proof pending — no Xcode on this VM.** Nothing in this
  repo has been compiled. The first Xcode build on a Mac must:
  1. Build linkpoint-base macosArm64/macosX64 frameworks and drop
     the `.xcframework` into `Frameworks/` (see its README).
  2. Confirm the generated module name (`LinkpointBase` vs
     `linkpoint_base` — derived from the base project name
     `linkpoint-base`) and correct the `import` in
     `LinkpointBaseLoginService.swift`.
  3. Confirm every Kotlin/Native export spelling against the
     generated `*-Swift.h` (listed in that file's FIRST XCODE BUILD
     banner: `HttpKt.createHttp()`, `LoginClient.shared`,
     `login(http:req:completionHandler:)`, `Grid`/`LoginRequest`
     initialisers, `LoginResult` properties, and how a thrown
     `LoginFailure` crosses the suspend boundary as NSError).
- **`ViewerSession.connect` / `logout` not wired yet.** The login
  half (XML-RPC `login_to_simulator`) is done; the UDP circuit +
  handshake + `logout()` (LogoutRequest, 5 s grace) is the next
  cycle, once the framework header confirms the CoroutineScope and
  circuit-factory spellings. Until then `disconnect()` tears down
  local state only, and the app never claims a grid-side logout it
  did not perform. No UDP circuit is opened by this cycle's code.
- **Base Apple targets unverified** — `HttpNSURLSession.kt` itself
  notes it has never been compiled; the first Apple compile is owed
  on a real Mac.

## macOS parameters honoured (translation, not a copy of iOS)

- Mouse + keyboard first: tab order grid → first → last → password
  → Log In; Return submits; Escape dismisses the add-grid popover;
  no touch targets, no safe areas.
- Centered, fixed-size login window (design B.3), system-drawn
  traffic lights; multi-window at app level (File > New Window);
  full menu bar (iOS has none).
- Saved accounts as a source-list sidebar (B.3); MFA as a sheet
  attached to the login window; add-custom-grid as a popover.
- `platform` login field "Mac OS X" (official viewer's value) —
  never the base default "Android" (MESSAGE-DIGEST-SEAM-DESIGN §8).
  `platform_version` from the running Mac
  (`ProcessInfo.operatingSystemVersionString`).
- Local OpenSim grid is macOS's own 127.0.0.1:9000 entry — base
  `Grid.MOCK` (10.0.2.2) is the Android emulator loopback and is
  wrong on macOS. The one-time local-network prompt is explained
  in-line with the design's rationale copy.
- App Sandbox entitlements: network client + server (the UDP
  circuit listens), user-selected file access only; credentials in
  the Keychain, per-account data in the container's Application
  Support.
- Credential handling: only the base's `"$1$"+md5` hash is stored,
  in the Keychain, only with the save-account toggle (explicit
  consent, TPV policy design §1.6); the raw password is never
  persisted, never logged, never written to a plist.

## Session lock

Apple STATE.md re-checked at cycle start: last session 275
completed Nov 29 15:57 CST — no 20-minute-loop session in flight.
Per the mirror brief, the shared Apple STATE.md was NOT edited this
cycle (the iOS subagent owns its appends); this file is the macOS
cycle record in linkpoint-mac's own repo.
