# Mirror cycle 4 — macOS U-59 Lua scripting / automation (Nov 30, 2026)

Mirror target: **U-59 LUA SCRIPTING / AUTOMATION (design §14)**,
CORE LANDED in linkpoint-base remote main `e951b6f7` (landing
record 17:09 CST; core `a3d63f06`, local base-seed `e33eb54`).
Shell-side remainder (this chunk): the automation-script file
store + the `/lua` console UI.

## What landed

- Pushed to remote main `(pending — recorded in the follow-up
  note commit after the push)` (local chunk commit `(pending)`,
  parent remote head `54653226`, tree `(pending)` — chain
  verified, no clobber).
- `Linkpoint/MacroSettings.swift` — framework-free Swift mirror
  of base `MacroSettings` (field for field, default for default)
  with `serialize()` / `parse()` reproducing the core's
  `# linkpoint-macro-settings v1` format line for line, +
  `MacroSettingsStore` (per-account settings file +
  automation-script file in `~/Library/Application Support/
  Linkpoint/Macros/<account>/`, account name sanitised) +
  `MacroSettingsView` (Settings-window pane: script name,
  command prefix, LSL opt-in + prefix, max-steps stepper,
  reset to viewer defaults).
- `Linkpoint/MacroSessionAdapter.swift` — `LinkpointBaseMacroAdapter`
  taking the live `ViewerSession`: `applySettings(_:)`,
  `runScript(_:source:)`, `runCommand(_:source:)`,
  `registeredCallbacks()`, plain-Swift result/callback types, FIRST
  XCODE BUILD banner (module name, suspend completion-handler
  shape, `MacroRunResult` bridging, the five `MacroError`
  subclass names for the typed switch).
- `Linkpoint/MacroConsoleView.swift` — `MacroConsoleViewModel` +
  `MacroConsoleView`: the `/lua` console as its own resizable
  desktop window (automation-script editor + Save / Run Script /
  Reveal in Finder, output log with errors in red, registered-
  callbacks status, one-line command field with Return submits
  and Escape dismisses, Ctrl+Opt+L shortcut). App-level model so
  the session cycle can `attach(adapter:)` once a `ViewerSession`
  exists; until then the honest not-connected state.
- `Linkpoint/LinkpointApp.swift` — `WindowGroup(id:
  "macro-console")` + Window menu → Macro Console (Ctrl+Opt+L).
- `Linkpoint/SessionView.swift` — Macro Console button beside
  Log Out.
- `Linkpoint.xcodeproj/project.pbxproj` — the three new files in
  Sources + group.
- `docs/MACRO-MACOS.md` — parity spec: base-surface table with
  file/line pins, macOS parameters, honest limits, test vectors
  V1–V11, verification, pending.
- README status updated.

## Verification

- Swift brace/paren/bracket balance checked mechanically on all
  twelve Swift files with a proper scanner (strings with
  interpolation + comments handled); the Swift reviewed line by
  line against the base surface in `docs/MACRO-MACOS.md`.
- pbxproj referentially validated; the three new files in Sources.
- Local OpenSim (127.0.0.1:9000) up at cycle start (HTTP 404,
  the expected signature); no live leg claimed — the macro surface
  is session-local and no live `ViewerSession` exists in the macOS
  shell yet (the core's own live leg, LIVE-LEG-OK, already proved
  say-macro + on-chat callback + LSL refusal on the live circuit).
  No live-socket MockGrid tests.
- Disk 54 GB free at start (below the floor; no downloads).
- Base-seed untouched (U-60 landing in flight there; flag-blocked).

## Pending

- Apple proof pending (no Xcode here); FIRST XCODE BUILD items
  in the adapter banner.
- No live session yet (`ViewerSession.connect` is the session
  cycle's work); the console attaches when one exists, and the
  chat bar's `/lua` interception lands with the chat cycle.
- The Settings window itself does not exist yet — the macro pane
  waits for it, same as the animesh pane.
- Base follow-up (standing): a public core clock accessor
  (`animationNow()` is private, ViewerSession.kt:2861).

## Session lock

Apple loop session 341 started 17:14 CST, no completion line —
in flight in the base tree / design doc, not in mac-seed (clean,
HEAD `e64f12b`). Per the mirror brief, the shared Apple STATE.md
was NOT edited this cycle; this file is the macOS cycle record in
linkpoint-mac's own repo. The login screen's start-location control
is untouched, and no animesh or E-1 file was modified.
