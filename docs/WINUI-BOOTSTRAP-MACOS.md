# WinUI 3 shell bootstrap — macOS parity spec (mirror cycle 143)

**Date:** 2026-12-04 (mirror cycle 143)
**Target:** linkpoint-pc remote main `9c58556e` — "WinUI 3 shell —
CI-first hello-world (blueprint pass 3)", committed
2026-12-04T22:09:25Z, parent `5beafcae`, tree `2e26023d`.
16 files, +550/−0 (the brief said 15 files — the commit itself
carries 16: `.github/workflows/winui-ci.yml` + 15 files under
`winui/`). Unpackaged, self-contained C++/WinRT app (App +
MainWindow) + `winui-ci.yml` (windows-latest: MSBuild restore +
Release x64 build + output verification + artifact upload).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** VERIFY-ONLY — no code landed. The macOS shell is
ahead of the WinUI hello-world on app entry and strings
infrastructure, and the WinUI target itself is RED CI (see
"Red-CI warning" below) — nothing of it is copied. The one
genuine gap found (login-screen strings not wired through the
catalogue) is base-first work and is recorded as catch-up item
C143-1, not landed here. Full cycle record:
`docs/MIRROR-CYCLE-143.md`.

## Target files cited (read from GitHub via gh.py, tree 2e26023d)

- `winui/LinkpointWinUI/App.xaml` (blob `b1129c7a`, 595 B),
  `App.xaml.cpp` (`cca8ed73`, 1,260 B), `App.xaml.h`
  (`3efabc27`, 297 B), `App.idl` (`87b7189a`, 133 B).
- `winui/LinkpointWinUI/MainWindow.xaml` (`6e273daf`, 1,261 B),
  `MainWindow.xaml.cpp` (`f0d52788`, 2,780 B),
  `MainWindow.xaml.h` (`ac1b4262`, 326 B), `MainWindow.idl`
  (`73b15856`, 142 B).
- `winui/LinkpointWinUI/LinkpointWinUI.vcxproj` (`f663b7db`,
  6,868 B), `.vcxproj.filters` (`253a1a13`, 1,907 B),
  `LinkpointWinUI.sln` (`8d602ee0`, 945 B), `pch.h`
  (`e7f6a0f2`, 1,014 B), `pch.cpp` (`1d9f38c5`, 17 B),
  `app.manifest` (`0cb5a832`, 721 B), `winui/.gitignore`
  (`21a81d30`, 171 B), `winui/README.md` (`1b8b1b2e`, 2,498 B).
- `.github/workflows/winui-ci.yml` (`9b9bc5c3`, 1,942 B).
- **Correction to the brief:** Strings files DO exist in tree
  `2e26023d` — `winui/Strings/en/Resources.resw`
  (`3bdc3a94`, 34,449 B), `winui/Strings/fr/Resources.resw`
  (`378ae28b`, 36,745 B), `winui/Strings/ja/Resources.resw`
  (`ce84fc91`, 38,147 B) + `winui/generate_resw.py`
  (`628dd4df`, 8,852 B). They are NOT in the `9c58556e`
  diff (pre-existing, blueprint passes 1–2); the commit
  message's "loading the Strings/en catalogue via PRI" refers
  to those pre-existing files. `MainWindow.xaml.cpp` tries
  MRT Core `ResourceLoader.GetString("screen.login")` then
  `("screen/login")` and falls back to the hardcoded `"Login"`
  (the known en value of `screen.login`, read from the
  catalogue file itself), with `StatusText` naming which
  source won — an honest fallback, not a silent one.

## Red-CI warning — do NOT copy a broken pattern

- winui-ci run `47439887394` on `9c58556e`: **completed /
  FAILURE**, created 2026-12-04T22:38:03Z (verified via the
  GitHub API). The failing step is step 5, "Build
  LinkpointWinUI (Release, x64)" (per the coordinator brief;
  the Windows leg owns the diagnosis).
- Consequence for macOS: no WinUI build pattern, project
  setting, or PRI-loading idiom is copied this cycle. The
  macOS shell's own build state is unchanged: no Xcode
  compile exists or is claimed here — Apple proof pending
  (O143-2). The WinUI failure is the Windows leg's to fix;
  this leg records it only so no later cycle treats
  `9c58556e` as a green reference.

## Pinned fact 1 — app entry (macOS, VERIFIED-ALREADY)

`Linkpoint/LinkpointApp.swift` — `@main struct LinkpointApp:
App` (line ~40). The macOS entry is a full desktop shell,
not a hello-world:

- `WindowGroup(id: "main")` with `.windowResizability
  (.automatic)`, `.defaultSize(width: 680, height: 480)`,
  `.defaultPosition(.center)` — login window, resizable +
  fullscreen-capable (cycle 137, O3 spec §7).
- 15 further `WindowGroup` scenes (macro-console, text-mode,
  teleport, minimap, area-search, voice-moderation, director,
  camera, live-material-editor, message-rules, chat-history,
  groups, inventory, asset-upload, docked-floating) + single-
  instance `Window(id: "create-account")` + a `Settings`
  scene with 20+ panes.
- Full menu bar via `.commands`: `CommandGroup(replacing:
  .newItem)` ("New Window", ⌘N) + `CommandMenu("Account")`,
  `("Conversations")`, `("Voice")`, `("GPU")`, `("View")`,
  `("Teleport")`, `("Moderation")`, `("Camera")`,
  `("Director")`, `CommandGroup(after: .help)` ("Send Bug
  Report Now…", ⇧⌘B).
- Mouse + keyboard first; sandboxed (`Linkpoint.entitlements`
  — network client + server for the UDP circuit,
  user-selected file access); per-account data in the
  container's Application Support, credentials in the
  Keychain.

Parity verdict: macOS app entry is AHEAD of the WinUI
hello-world (single window, no menu bar, no settings). No
entry work owed by this target.

## Pinned fact 2 — strings catalogue (macOS, EXISTS but login screen unwired)

`Linkpoint/Localizable.xcstrings` EXISTS: 181,148 bytes, 357
keys, locales `en` / `fr` / `ja`. It is in the Xcode project:
`PBXFileReference A1B2C3D40003000300000035` (pbxproj line
283), `PBXBuildFile A1B2C3D40001000100000034` (line 56), in
the Resources build phase (line 766) — 4 references total.
The catalogue is the U-63 shell piece (cycle 24, spec
`docs/I18N-MACOS.md`), generated from the base's
`StringKeys.kt` 346-key canonical inventory; fr/ja are the
base's hand-written first-pass translations, consumed
verbatim, never re-translated here. The lookup helper is
`macLocalizedString(_:vars:)` at
`Linkpoint/LanguageSettings.swift:461-467` (`String(localized:
String.LocalizationValue(key))` + `{name}` substitution) —
the only `String(localized:)` use in the whole Swift tree
(1 file).

BUT the login screen does not consume it:

- `Linkpoint/LoginView.swift` (28,073 B) and
  `Linkpoint/LoginViewModel.swift` (23,848 B): **0**
  `NSLocalizedString` / `String(localized:)` uses.
- All 22 login literals checked against the 357 catalogue
  keys are ABSENT as keys: "Grid", "First name", "Last
  name", "Password", "Log In", "Logging in…", "Save account
  (store the login hash in the Keychain)", "Create Account",
  "Forgot Password?", "LOGIN · 4010", "Saved accounts",
  "No saved accounts yet.", "Save profile", "Remove selected
  profile", "Add custom grid…", "Start at", "Last location",
  "Home", "Custom", "Terms of Service", "Multi-factor
  authentication", "Send bug report".
- No Swift file anywhere references a `"login.*"` catalogue
  key. The catalogue's login-ish keys (`login.password`,
  `login.save_profile`, `screen.login`, …) belong to the
  language-preference surface, not to `LoginView`.
- Net effect: SwiftUI `Text("Password")` looks up the
  literal, finds no key, and falls back to the literal — the
  login screen renders English always, on every locale.
  This is a wiring gap, not a missing catalogue.

Parity verdict: the catalogue infrastructure is AHEAD of
the WinUI target (which has en/fr/ja `.resw` but whose
hello-world only probes one key with a hardcoded fallback);
the login screen's wiring is BEHIND the WinUI probe (the
WinUI window at least attempts the catalogue load; the
macOS login screen never attempts one). See C143-1.

## Pinned fact 3 — build state (macOS, NOTHING COMPILED)

- No Xcode compile here — Apple proof pending. Nothing was
  built, no Mac run is claimed, no live login leg was run.
- Verification this cycle is read-only: file reads + API
  reads + the local OpenSim HTTP probe (404 = grid
  listening). No Swift scanner run over the tree this cycle
  (execution-risk hold — see cycle record); the pins above
  are literal file reads with line numbers, not scanner
  output.
- The WinUI target's own build is RED CI (see above) — no
  green build is claimed anywhere in this mirror.

## Gap decision

- The brief's anticipated gap ("no strings catalogue → add
  Localizable.strings and wire LoginView through
  NSLocalizedString") does NOT exist: the catalogue exists
  (`.xcstrings`, 357 keys, wired into the project). No
  catalogue file was added and no login literal was changed
  — inventing that gap would have duplicated real
  infrastructure.
- The REAL gap (C143-1) is login-screen catalogue wiring.
  It is NOT landed this cycle, because wiring needs NEW
  catalogue keys for the login literals (no key exists for
  "Log In", "First name", "LOGIN · 4010", …) with fr/ja
  translations — and the U-63 rule (docs/I18N-MACOS.md)
  says translations are consumed verbatim from the base's
  `StringsTable.kt`, never written in the shell. That makes
  C143-1 base-first work: add the login keys to base
  `StringKeys.kt` / `StringsTable.kt`, regenerate the macOS
  catalogue, then re-point `LoginView`/`LoginViewModel`
  through `macLocalizedString`. Base work is out of scope
  this cycle (no base-seed touch — U-67 in flight, Session 2
  flag blocks base-seed ops; no WORK-QUEUE claim). C143-1 is
  recorded as the next target for a future cycle, not faked
  as done here.

## Catch-up / still owed

- **C143-1 — login-screen catalogue wiring (next target,
  base-first):** add login literals as keys to base
  `StringKeys.kt` + fr/ja to `StringsTable.kt`; regenerate
  `Localizable.xcstrings`; re-point `LoginView.swift` /
  `LoginViewModel.swift` through `macLocalizedString`
  keeping the exact existing English strings; vectors pin
  every literal replaced + every key present in en/fr/ja.
- **O143-2 — Apple proof pending:** no Xcode compile on
  this VM; the shell (including the catalogue wiring when
  it lands) is unverified until a Mac build runs.
- **O143-3 — WinUI red CI:** the Windows leg owns the
  `47439887394` build failure; no later cycle should cite
  `9c58556e` as a green reference until the Windows leg
  reports a green run.
- **O143-4 — push blocked this cycle:** the cycle-143 docs
  are written locally and uncommitted (see cycle record) —
  a later cycle re-verifies remote head/tree and pushes
  them; the README status line is staged with them.
- **Standing:** cycle-88 record commit `c40ef47` still
  unpushed (Joe's go-ahead owed) — unchanged, not
  re-reported as new.
