# Mirror cycle 2 — macOS animesh shell side (Nov 30, 2026)

Mirror target: **U-58 ANIMESH (design §14)**, landed in
linkpoint-base since cycle 1 (remote main `2fe32317`; local
`9942442`, tree `6799cbda`). Shared-core result read-only from
the landing record (base `docs/WORK-QUEUE.md` lines 1983–2045)
and the base source.

## What landed

- Pushed to remote main `7d3ec766346bc1e4051a0819b8a44c00f5255621`
  (local `6b2a2ed`, same tree `66eb963a`, parent remote head
  `51c78820` — chain verified, no clobber).
- `Linkpoint/AnimeshSettings.swift` — Swift settings model
  mirroring base `AnimeshSettings` (viewer defaults) +
  per-account UserDefaults persistence (D57.9) + the U-57
  warning bar's animesh line formatter + the animesh pane of
  the menu-bar Settings window (keyboard-first).
- `Linkpoint/AnimeshSessionAdapter.swift` — base-service surface
  mapping for the Animesh API (ObjectAnimation feed,
  `requestAnimeshRig` / `animeshPose` / `animeshBounds`,
  control-avatar cost via `renderDecisionInputs` /
  `complexityFor`), mapped onto plain-Swift values; takes the live
  `ViewerSession` as an init parameter.
- `docs/ANIMESH-MACOS.md` — parity spec: base surface with
  file/line pins, macOS parameters, and the renderer-side
  remainder (control-avatar draw, bounds culling, settings
  enforcement, animesh UI, warning-bar line) as the next chunk.
- Review fix: removed the unmatched `#endif` in cycle 1's
  `LinkpointBaseLoginService.swift` (line 140, present since
  `f75a29a`) — it would have failed the first Xcode compile.
- `Linkpoint.xcodeproj/project.pbxproj` — both new files added.

## Verification

- Swift brace/paren/bracket balance checked mechanically on all
  eight Swift files; base API spellings pinned file/line
  (see docs/ANIMESH-MACOS.md).
- pbxproj referentially validated; both new files in Sources.
- Local OpenSim (127.0.0.1:9000) was down at cycle start, restored
  once via `~/workspace/opensim-instance/ensure-running.sh`, active
  + HTTP 404 at end; no new grid call exists in this chunk, so no
  live animesh leg was claimed.
- Disk 55 GB free at start and end (at the floor; no downloads).
- Base-seed read-only (U-59 in flight there).

## Pending

- Apple proof pending (no Xcode here); FIRST XCODE BUILD items
  in the adapter banner + cycle-1 items.
- No live session yet (`ViewerSession.connect` is the session
  cycle's work); the adapter attaches once one exists.
- Renderer remainder is the next chunk (specified in
  docs/ANIMESH-MACOS.md, none landed).

## Session lock

Apple STATE.md re-checked at cycle start: session 335 completed
15:32 CST — no 20-minute-loop session in flight. Per the mirror
brief, the shared Apple STATE.md was NOT edited this cycle; this
file is the macOS cycle record in linkpoint-mac's own repo. The
login screen's start-location control (Last/Home/custom) is
untouched — cycle 1's parity spec still holds.
