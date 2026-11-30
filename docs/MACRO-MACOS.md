# U-59 Lua scripting / automation — macOS shell side (Nov 30, 2026)

Mirror target: **U-59 LUA SCRIPTING / AUTOMATION (design §14)**,
CORE LANDED in linkpoint-base remote main `e951b6f7` (landing
record 17:09 CST; core `a3d63f06`, local base-seed `e33eb54`).
No base work this cycle — base-seed is U-60-locked (another agent
landing U-60 there right now) AND flag-blocked (Windows-loop
Session 2 flag: base-seed ops blocked pending Joe's plain-words
go), so base-seed was read-only reference. No WORK-QUEUE claim.

This doc is the parity spec for the macOS shell-side piece: the
automation-script file store + the `/lua` console UI. It is a
translation to macOS parameters, never a copy of the iOS shell
(the iOS console is a touch-first sheet; this one is a resizable
desktop window with a menu bar, mouse + keyboard first).

## The core surface (read-only, base-seed HEAD e33eb54)

| Core symbol | Where | What the shell uses it for |
|---|---|---|
| `MacroSource` | `core/macro/MacroDsl.kt` | `LOCAL_FILE` (automation script), `CONSOLE` (console lines), `CHAT_LINE` (chat bar, later), `LSL` / `DBUS` (unsafe — never sent by the shell) |
| `MacroCommand` | `MacroDsl.kt` | Say (chatType 0/1/2) / Im / Teleport (defaults 128/128/30) / Home / Sit / Stand / MoveItem / Wait (> 0 s, costs 1 step) / Print / Stop |
| `MacroCallbackKind` | `MacroDsl.kt` | `CHAT`, `IM` — the only callback kinds in v1 |
| `MacroCallback` | `MacroDsl.kt` | kind + optional `fromId` filter + command + registering source's trust |
| `MacroScript` | `MacroDsl.kt` | sequential commands + hoisted callbacks |
| `MacroError` | `MacroDsl.kt` | `ParseError(line, message)` / `UnknownCommand(line, command)` / `BudgetExceeded` / `Denied(action, reason)` / `ActionFailed(action, cause)` — all parse errors carry 1-based line numbers, and the parser collects every error rather than stopping at the first |
| `MacroOutcome` | `MacroDsl.kt` | `COMPLETED` / `STOPPED` / `FAILED` |
| `MacroRunResult` | `MacroDsl.kt` | outcome + `stepsUsed` + `log` + first `error` |
| `MacroParser` | `MacroDsl.kt` | one command per line, `#` comments, blank lines ignored, double-quoted strings with `\"` / `\\` escapes, `on chat` / `on im` with optional `from` filter; callbacks do not nest |
| `MacroSettings` | `core/macro/MacroEngine.kt` | `automationScriptName` ("automation.macro") / `commandPrefix` ("/lua") / `acceptLslCommands` (false) / `lslCommandPrefix` ("/lua") / `maxStepsPerRun` (1000); `serialize()` writes `# linkpoint-macro-settings v1`; `parse()` is tolerant and fails safe (LSL off, steps clamped 1...100000) |
| `MacroEnforcement` / `AllowAllMacroEnforcement` | `MacroEngine.kt` | the RLVa gate hook, checked before every viewer action, fail closed; today the only implementation is AllowAll — no real RLVa gate exists in any tree yet |
| `MacroActions` | `MacroEngine.kt` | say / im / teleport / teleportHome / sit / stand / moveItem / sleep / log |
| `MacroEngine` | `MacroEngine.kt` | `parse` / `executeText` / `execute` / `fire` / `clear`; 1000-step budget; unsafe sources may only print + chat and may not register callbacks; LSL refused outright while the channel is OFF |
| `ViewerSession.macros` | `core/ViewerSession.kt:249` | the session's engine; callbacks live here until `clear()` on connect |
| `ViewerSession.macroSettings` | `ViewerSession.kt:512-514` | `StateFlow<MacroSettings>` — per-account, NOT cleared on connect/disconnect |
| `ViewerSession.updateMacroSettings` | `ViewerSession.kt:4612` | replaces the settings (the shell persists them) |
| `ViewerSession.setMacroEnforcement` | `ViewerSession.kt:4617` | installs the RLVa gate — U-42 plugs the real gate here later; the shell does not touch it |
| `ViewerSession.runMacro` | `ViewerSession.kt:4629` | `suspend fun runMacro(text, source = CONSOLE): MacroRunResult` |
| `ViewerSession.runMacroCommand` | `ViewerSession.kt:4639` | `suspend fun runMacroCommand(line, source): MacroRunResult` — strips the configured prefix when present; LSL lines refused while OFF |
| `ViewerSession.addChat` hook | `ViewerSession.kt:4754-4757` | inbound non-outgoing non-SYSTEM non-history entries fire callbacks (`macros.fire` on the session scope) |
| `ViewerSession` disconnect | `ViewerSession.kt:625` | `macros.clear()` — a fresh login starts with no callbacks |
| `macroActions` (private) | `ViewerSession.kt:520-534` | say → `sendChat`, im → `sendInstantMessage`, teleport → `teleport`, home → `teleportHome`, sit → `sitOnGround`, stand → `standUp`, moveItem → `moveInventoryItem` — every macro action IS the manual action's own call, through the same enforcement point |

## What landed in linkpoint-mac

- `Linkpoint/MacroSettings.swift` — framework-free. `MacMacroSettings`
  (Swift mirror of base `MacroSettings`, field for field, default
  for default, with `serialize()` / `parse()` reproducing the core's
  v1 file format line for line, including the fail-safe parse rules)
  + `MacroSettingsStore` (per-account: settings file
  `macro-settings.txt` + automation script file in
  `~/Library/Application Support/Linkpoint/Macros/<account>/`;
  account name sanitised so it can never escape its directory;
  script file is the source of truth — the console saves, then
  runs what it saved; Reveal in Finder via `NSWorkspace`) +
  `MacroSettingsView` (the Settings-window pane: script name,
  command prefix, LSL opt-in toggle + LSL prefix, max-steps
  stepper, reset to viewer defaults).
- `Linkpoint/MacroSessionAdapter.swift` — framework-touching,
  FIRST XCODE BUILD banner. `LinkpointBaseMacroAdapter` takes the
  live `ViewerSession`: `applySettings(_:)`,
  `runScript(_:source:)` (async, `LOCAL_FILE` / `CONSOLE`),
  `runCommand(_:source:)` (async, `/lua` line), `registeredCallbacks()`
  (plain-Swift list for the console status). Plain-Swift result
  types (`MacMacroRunResult`, `MacMacroCallback`) — the console
  never sees Kotlin types. Errors render with the core's own
  `toString` (which already carries the line number) until the
  generated header names the five `MacroError` subclasses — the
  banner says so; the typed switch is a first-Xcode-build item.
- `Linkpoint/MacroConsoleView.swift` — framework-touching (holds
  the adapter type). `MacroConsoleViewModel` + `MacroConsoleView`:
  the `/lua` console as its own resizable desktop window —
  automation-script editor (multi-line, monospaced) with Save /
  Run Script / Reveal in Finder; output log (`print` lines +
  outcome line, failures in red with the core's error text and
  line number); registered-callbacks status (refreshed after
  every run and on attach); one-line command field (Return
  submits, `/lua` prefix optional — the core strips it when
  present); Close on Escape. The model is app-level
  (`LinkpointApp`), so the session cycle can `attach(adapter:)`
  once a `ViewerSession` exists — until then the console opens in
  its honest not-connected state (editor and settings work, Run
  disabled and says why) and never fakes a run.
- `Linkpoint/LinkpointApp.swift` — `WindowGroup(id:
  "macro-console")` + Window menu → Macro Console (Ctrl+Opt+L —
  Cool VL's console shortcut, translated to macOS modifier
  names), disabled until logged in.
- `Linkpoint/SessionView.swift` — Macro Console button beside
  Log Out (same shortcut).
- `Linkpoint.xcodeproj/project.pbxproj` — the three new files in
  Sources + group (ids `...0C` / `...0D` / `...0E`).
- `docs/MIRROR-CYCLE-4.md` — the cycle record. README status
  updated.

## macOS parameters (translation, never an iOS copy)

- A resizable desktop WINDOW with a menu bar, not a sheet: the
  console is a `WindowGroup` of its own, opened from the Window
  menu or the session screen. The iOS console is a touch-first
  sheet; this one is keyboard-first desktop UI.
- Mouse + keyboard first: Tab moves editor → Save → Run Script →
  command field → Run → Close in visual order; Return submits
  the command field (and is the default action on Run); Escape
  dismisses the window (standard macOS behaviour, via
  `.keyboardShortcut(.cancelAction)` + `.onExitCommand`).
- File access is Application Support, the macOS convention for
  app-owned per-account data: no new sandbox entitlement, no
  security-scoped bookmark, no open-panel dance for these two
  files. Choosing a script file OUTSIDE that directory is a
  follow-up (needs the user-selected read/write entitlement +
  bookmark persistence).
- The LSL prefix is NOT stored in the Keychain: it is a command
  filter string, not a credential — it only has to match the
  start of an `llOwnerSay` line, it grants nothing on its own,
  and the real protection is the channel being OFF by default
  with an explicit opt-in. Storing it in the Keychain would be
  security theatre. (There is no secret anywhere in this chunk:
  prefix strings, booleans, numbers, and the user's own script
  text.)
- Ctrl+Opt+L is Cool VL's console shortcut, translated to macOS
  modifier names — the same key the Cool VL manual teaches.

## Honest limits (from the core landing record — carried, not fixed here)

- No variables, conditionals, or loops in the v1 grammar; no
  teleport/region callbacks; scripts are NOT portable to/from
  Cool VL Lua (D59.1 chose the Kotlin-native DSL because Lua is
  C and cannot live in KMP common code); no D-Bus input; no
  background threads — the core runs macros on the session's own
  coroutine scope, and the shell adds no thread of its own.
- No real RLVa gate yet: `MacroEnforcement` is AllowAll today
  (U-42 duty, §15 R-07). The gate hook exists in the core and the
  U-42 cycle plugs the real gate into
  `setMacroEnforcement` — the shell does not install a fake one.
- RLVa/no-bypass is a design constraint: every macro action
  routes through the same enforcement points as the equivalent
  manual action (the core's `macroActions` delegate to
  `sendChat` / `sendInstantMessage` / `teleport` / `sitOnGround` /
  `standUp` / `moveInventoryItem` — the manual calls themselves).
  User-driven macros, NOT unattended botting.
- The console validates by RUNNING: there is no offline parse
  check in the shell — the parser lives in the core, and the
  shell never re-implements it. A bad script fails in the core
  and the console shows the error with its line number.
- Core `animationNow()` is private (ViewerSession.kt:2861) —
  the same base follow-up the iOS + macOS animesh cycles found:
  a macro `wait` is a core-side suspension, so this chunk needs
  no clock, but any future shell-side timed display (e.g. a
  run-duration readout) must not be handed wall-clock time. A
  public core clock accessor remains the honest base follow-up.
- The chat-bar `/lua` interception is NOT in this chunk: no chat
  bar exists in the macOS shell yet. When it lands it calls
  `runMacroCommand(line:source: .chatLine)` through this same
  adapter — the hook is specified, not built.

## Test vectors (spec — no live run exists yet, because no live session exists in the shell)

The core's own suite covers these (42/42 macro tests in
isolation per the landing record; the shell adds no test harness
of its own). Each vector is written as a console run with its
expected console output:

- V1 `print "hello"` → log `hello`, outcome line `Done — 1 step(s).`
- V2 `say "Hello, world"` → sends local chat, `Done — 1 step(s).`
- V3 `on chat say "I heard you"` then an inbound chat line → the
  callback fires (its own mini-run, fresh budget); the callback
  list shows `on chat → Say(text=I heard you, chatType=1) (CONSOLE)`.
- V4 `on chat from <uuid> say "only you"` → fires only for that
  sender; the list shows the `from` filter.
- V5 bad line `frobnicate "x"` → `Failed after 1 step(s):
  UnknownCommand(line=1, command=frobnicate)` (1-based line).
- V6 unterminated quote `say "never closed` → `ParseError(line=1,
  message=unterminated quoted string)`.
- V7 `wait 0` → `ParseError(line=1, message=wait takes seconds
  > 0, got 0.0)`; `wait 2` → runs, costs 1 step, outcome
  `Done — 1 step(s).`
- V8 `stop` mid-script → outcome STOPPED, `Stopped after N step(s).`
- V9 LSL line while the channel is OFF → `Denied(lsl, LSL commands
  are not accepted (acceptLslCommands is off))`; after opt-in +
  matching prefix → runs as an unsafe source (print + chat only).
- V10 a 1001-command script → `BudgetExceeded` at step 1000.
- V11 logout → callback list clears; a fresh login starts with
  none (`macros.clear()` on connect).

## Verification

- Swift brace/paren/bracket balance checked mechanically on all
  twelve Swift files with a proper scanner (strings with
  interpolation + comments handled — the naive first pass used in
  cycle 2 misfires on `//` inside strings; the scanner used here
  is the corrected one).
- pbxproj referentially validated; the three new files in Sources
  + group.
- The Swift was reviewed line by line against the base surface
  table above (every symbol pinned file/line at base HEAD
  e33eb54, read-only).
- Local OpenSim (127.0.0.1:9000) up at cycle start (HTTP 404, the
  expected signature). No live leg was claimed: the macro surface
  is session-local, and no live `ViewerSession` exists in the
  macOS shell yet — a live login leg would prove nothing about
  this chunk (the core's own live leg, LIVE-LEG-OK in the landing
  record, already proved say-macro + on-chat callback + LSL
  refusal on the live circuit). No live-socket MockGrid tests.
- Disk 54 GB free at start (below the 55 GB floor; no downloads
  by this cycle — source-only work).
- Base-seed untouched (U-60 landing in flight there; flag-blocked).

## Pending

- Apple proof pending (no Xcode here); FIRST XCODE BUILD items
  in the adapter banner (module name, `runMacro` /
  `runMacroCommand` completion-handler shape, `MacroRunResult`
  field bridging, the five `MacroError` subclass names for the
  typed switch, `MacroCallback` field spellings,
  `StateFlow<MacroSettings>` observation from Swift — push-only
  stands until then).
- No live session yet (`ViewerSession.connect` is the session
  cycle's work); the console attaches when one exists
  (`attach(adapter:)`), and the chat bar's `/lua` interception
  lands with the chat cycle.
- The Settings window itself does not exist yet (same as the
  animesh pane) — `MacroSettingsView` is the pane waiting for it.
- Choosing a script file outside Application Support (open panel
  + bookmark + entitlement) is a follow-up.
- Base follow-up (standing, from cycles 2–3): a public core clock
  accessor (`animationNow()` is private, ViewerSession.kt:2861).

## Session lock

Apple STATE.md re-checked at cycle start: session 341 started
17:14 CST with no completion line — an Apple-loop session in
flight in the base tree / design doc (survey work). It does not
touch mac-seed (the Apple loop has never written there; mac-seed
is clean, HEAD `e64f12b`), and the mirror brief's lock is honoured
for the shared Apple STATE.md, which was NOT edited this cycle —
this file + `docs/MIRROR-CYCLE-4.md` are the macOS cycle record
in linkpoint-mac's own repo. The login screen's start-location
control is untouched, and no animesh or E-1 file was modified.
