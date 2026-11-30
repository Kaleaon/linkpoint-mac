# Mirror cycle 3 — macOS E-1 sun/moon light at night (Nov 30, 2026)

Mirror target: **E-1 SUN/MOON LIGHT AT NIGHT (design §6)**,
landed in Android (Kaleaon/Linkpoint-Android remote `5ae59cff`,
sessions 225–227; record in the Android goal's
`hidden_files/sun-moon-light-e1-s225.md`). No base work this
cycle — base-seed is pre-E-1 (`SkyState` has no `lightDiffuse`
yet; U-59 in flight, tree dirty) and was read-only reference.

## What landed

- Pushed to remote main `d269c8d6e6db0c3ad4ddcc2e97af145c2b0c6d2f`
  (local `a9a3ff9`, tree `b488293c`, parent remote head
  `49386d4c2128dd86481ebf5965dde3452e0aef19` — the API-recreated
  cycle-2 note commit, tree `6dde8aed` == local parent tree —
  chain verified, no clobber).
- `Linkpoint/EnvironmentLight.swift` — framework-free Swift
  mirror of the E-1 `SkyState` light fields +
  `resolve(...)` (the pure E-1 selection branch) + the 3.0f
  intensity and the 3.5 / 1.5 backlight divisors (recorded,
  not applied to the sun) + `waterAmbient`. Renderer-pending
  by construction: no renderer consumes it yet.
- `docs/E1-SUN-MOON-LIGHT-MACOS.md` — parity spec: base/Android
  surface with file/line pins, macOS parameters, the pinned
  non-gaps (3.0f, no haze on objects, shader-level −z,
  backlight-only divisor, E-6 SH decision pending), test
  vectors 1–5, and the renderer-side remainder (base E-1
  landing first) as the next chunk.
- `Linkpoint.xcodeproj/project.pbxproj` — the new file added.

## Verification

- Swift brace/paren/bracket balance checked mechanically on all
  nine Swift files; the E-1 branch re-checked line by line
  against Android `Env.skyState`; `norm(up)` recomputed
  independently.
- pbxproj referentially validated; the new file in Sources.
- Local OpenSim (127.0.0.1:9000) up at cycle start (HTTP 404,
  the expected signature); no new grid call exists in this
  chunk, so no live E-1 leg was claimed.
- Disk 55 GB free at start (at the floor; no downloads).
- Base-seed read-only (U-59 in flight there).

## Pending

- Apple proof pending (no Xcode here); FIRST XCODE BUILD items
  in the new file's banner + cycle-1/2 items.
- Base E-1 landing blocks the renderer chunk — the macOS
  renderer cannot consume a `lightDiffuse` the framework does
  not yet export.
- No live session yet (`ViewerSession.connect` is the session
  cycle's work); the light state stays a shape + spec until
  then.
- Renderer remainder is the next chunk (specified in
  docs/E1-SUN-MOON-LIGHT-MACOS.md, none landed).

## Session lock

Apple STATE.md re-checked at cycle start: session 275 complete
Nov 29 — no 20-minute-loop session in flight. Per the mirror
brief, the shared Apple STATE.md was NOT edited this cycle; this
file is the macOS cycle record in linkpoint-mac's own repo. The
login screen's start-location control is untouched, and no
animesh file was modified.
