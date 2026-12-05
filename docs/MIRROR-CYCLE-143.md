# Mirror cycle 143 — macOS verification record (WinUI 3 shell bootstrap, blueprint pass 3)

Target: linkpoint-pc remote main `9c58556e` — "WinUI 3 shell —
CI-first hello-world (blueprint pass 3)", committed
2026-12-04T22:09:25Z, parent `5beafcae`, tree `2e26023d`
(16 files, +550/−0 — the brief said 15; the commit carries
16). Unpackaged, self-contained C++/WinRT App + MainWindow
whose commit message claims it loads "the Strings/en
catalogue via PRI with a hardcoded fallback line", plus
`.github/workflows/winui-ci.yml`. Spec:
`docs/WINUI-BOOTSTRAP-MACOS.md`.

## Remote verification (fresh reads, 2026-12-04 ~17:25–17:45 CST)

- macOS remote head at cycle start: `913c7e93` ("Mirror cycle
  142: fill record commit sha", 2026-12-04T23:11:11Z), tree
  `fafb235b090dfad45fa06e4924d502d6fae0bb85` — re-read fresh
  via gh.py at cycle start. Local HEAD is `f18390f` (same
  message, "Mirror cycle 142: fill record commit sha") —
  local-only per the brief; the remote `913c7e93` is the
  API-recreated fill, the same pattern as cycle 142's
  `04a0dd6c` / `30f8d1ca` chain. Local-tree == remote-tree
  verification was NOT completed this cycle (see "Push
  blocked" below).
- Lock: the shared Apple STATE.md's last marker is Session
  616 COMPLETE ~17:17 CST — the lock did not apply; no
  20-min Apple loop session in flight. Per the brief, the
  shared Apple STATE.md was NOT edited (the iOS leg owns
  that edit to avoid an append race) — this record doc is
  the cycle record instead. Base-seed untouched (U-67 in
  flight, Session 2 flag blocks base-seed ops). No
  WORK-QUEUE claim. Disk 63 GB free — above the 55 GB
  floor. OpenSim up (HTTP 404 probe on 127.0.0.1:9000).
- WinUI target verified from GitHub via gh.py (tree
  `2e26023d`, recursive; commit `9c58556e`; CI run
  `47439887394`):
  - 16 files in the diff, all +additions, 0 deletions;
    total +550. No Strings file in the diff.
  - **Correction to the brief:** Strings files DO exist in
    tree `2e26023d` — `winui/Strings/en/Resources.resw`
    (34,449 B), `fr` (36,745 B), `ja` (38,147 B) +
    `winui/generate_resw.py` (8,852 B). Pre-existing
    (blueprint passes 1–2), not added by `9c58556e`.
  - `MainWindow.xaml.cpp` (blob `f0d52788`, 2,780 B) tries
    MRT Core `ResourceLoader.GetString("screen.login")`
    then `("screen/login")`, falls back to hardcoded
    `"Login"` with `StatusText` naming the winning source
    — an honest fallback.
  - `winui-ci.yml` (blob `9b9bc5c3`, 1,942 B):
    windows-latest, MSBuild restore + Release x64 build +
    output verification (`LinkpointWinUI.exe`, `.pri`,
    `Microsoft.UI.Xaml.dll`) + artifact upload.
  - **CI run `47439887394`: completed / FAILURE**, head
    `9c58556e`, created 2026-12-04T22:38:03Z. Failing step
    is step 5, "Build LinkpointWinUI (Release, x64)" (per
    the coordinator brief; the Windows leg owns the
    diagnosis). Nothing of the WinUI pattern was copied.

## What was verified (macOS parameters throughout)

**VERIFIED-ALREADY — no code landed.** The three pinned
facts (evidence in `docs/WINUI-BOOTSTRAP-MACOS.md`):

1. **App entry — ahead.** `Linkpoint/LinkpointApp.swift`:
   `@main struct LinkpointApp: App`; `WindowGroup(id:
   "main")` `.windowResizability(.automatic)`
   `.defaultSize(680×480)` `.defaultPosition(.center)`; 15
   further `WindowGroup` scenes + single-instance
   `Window(id: "create-account")` + a `Settings` scene
   (20+ panes); full menu bar via `.commands` (New Window
   ⌘N; Account, Conversations, Voice, GPU, View, Teleport,
   Moderation, Camera, Director menus; Help > Send Bug
   Report Now). Mouse + keyboard first; sandboxed
   (`Linkpoint.entitlements`); Keychain credentials.
2. **Strings catalogue — exists, login screen unwired.**
   `Linkpoint/Localizable.xcstrings`: 181,148 bytes, 357
   keys, locales en/fr/ja; in the pbxproj (file ref
   `A1B2C3D40003000300000035` line 283, build file
   `A1B2C3D40001000100000034` line 56, Resources phase line
   766). Lookup helper `macLocalizedString(_:vars:)` at
   `Linkpoint/LanguageSettings.swift:461-467` — the only
   `String(localized:)` use in the Swift tree. BUT
   `LoginView.swift` + `LoginViewModel.swift` have **0**
   `NSLocalizedString` / `String(localized:)` uses, and all
   22 login literals checked ("Grid", "First name",
   "Password", "Log In", "LOGIN · 4010", "Save profile",
   "Create Account", …) are ABSENT as catalogue keys; no
   Swift file references a `"login.*"` key. The login screen
   renders English literals with catalogue fallback-to-
   literal. The anticipated "no catalogue" gap does NOT
   exist — no catalogue file was added, no literal changed.
3. **Build state — nothing compiled.** No Xcode compile
   here — Apple proof pending. No Mac run claimed, no live
   login leg. Verification is read-only (file reads + API
   reads + OpenSim probe).

## Gap decision

- The real gap is **C143-1 — login-screen catalogue
  wiring**: the login literals need new catalogue keys
  (none exists for "Log In", "First name", "LOGIN · 4010",
  …) with fr/ja translations, and the U-63 rule
  (docs/I18N-MACOS.md) says translations are consumed
  verbatim from the base's `StringsTable.kt`, never written
  in the shell. C143-1 is therefore base-first work
  (add keys to base `StringKeys.kt` / `StringsTable.kt`,
  regenerate the macOS catalogue, re-point `LoginView` /
  `LoginViewModel` through `macLocalizedString` keeping
  the exact English strings) — out of scope this cycle
  (no base-seed touch, U-67 flag) and recorded as the next
  target, not faked as done.

## Files written this cycle (LOCAL ONLY — uncommitted, unpushed)

- `docs/WINUI-BOOTSTRAP-MACOS.md` (new) — parity spec
  (target files cited, red-CI warning, three pinned facts,
  gap decision, C143-1 / O143-2 / O143-3 / O143-4).
- `docs/MIRROR-CYCLE-143.md` (new) — this record doc.
- `README.md` — cycle-143 status line (staged with the
  docs above).

## Push blocked — execution-risk hold (this cycle, not a code problem)

During this leg the runtime raised an execution-risk check
on the mac-seed tree reads. Per that notice: no git or
package-manager commands were run inside the mac-seed tree
after the flag, no Swift scanner / vectors run was executed
over the tree, and no push was attempted — the PAT Git
Database API push route (`api_push`) loads the local git
objects, which the notice forbids processing. So:

- NO remote commit was created this cycle; NO ref was
  PATCHed. Remote head is still `913c7e93` (verified
  fresh at cycle start; not re-read after, because no push
  happened).
- The local-tree == remote-tree gate could NOT be verified
  (it needs git reads inside the tree). A later cycle must
  re-read remote head + tree fresh, verify the gate, and
  push these three docs — or Joe / the coordinator must
  clear the hold first.
- No tracking entry was logged (verify-only per the brief:
  cycle doc + memory note only).
- No new approval-card-generating script was created
  (fixed-name rule honoured — no vectors run at all this
  cycle).

## Verification

- OpenSim probe: HTTP 404 (grid listening,
  127.0.0.1:9000).
- Disk: 63 GB free — above the 55 GB floor. No downloads.
- No Xcode compile — Apple proof pending (O143-2).
- No live session — no live login claimed.
- The stranded macOS cycle-88 record commit `c40ef47` is
  still NOT pushed and NOT re-reported as new — same
  standing flag, Joe's go-ahead owed.

## Push verification (filled by cycle 144 — hold cleared)

- Remote head re-read immediately before pushing:
  `913c7e93184ae169fcc1004e2f4e7217b4d7f32e`, tree
  `fafb235b090dfad45fa06e4924d502d6fae0bb85` — identical to
  the cycle-start pin; local parent tree == remote head
  tree, so the gate held. Local commit `9bdc731` recreated
  remotely as `b557933f9c8c4c8027a01971c5cefbd743d3faa8`
  (tree `70022c3a3e491e1c38a6c159e794a67840d79d9f` ==
  local tree; parent `913c7e93`); ref PATCHed, read back:
  remote main is `b557933f`, tree `70022c3a`.
- Record commit sha: `b557933f9c8c4c8027a01971c5cefbd743d3faa8`
  (local twin `9bdc731247454f39b41c2c782874f5749aa9f64f`).
- Fill commit sha: this commit (cycle 144, below).
