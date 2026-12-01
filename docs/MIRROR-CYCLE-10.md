# Mirror cycle 10 — macOS E-1 verification (Nov 30, 2026)

Mirror target: **E-1 sun/moon light at night (design §6), VERIFY ONLY**.
macOS landed E-1 in cycle 3 (remote `54653226`:
`Linkpoint/EnvironmentLight.swift` +
`docs/E1-SUN-MOON-LIGHT-MACOS.md`). This cycle's landing work is
on Windows; this cycle re-verifies the macOS E-1 piece still
stands in the current tree after cycles 4–9 landings (U-59 macro,
voice gate, E-3 punctual lights, U-60 text mode, GPU texture
eviction, U-61 camera).

## Result: VERIFIED-ALREADY — no regression, no new code

- Cycle note pushed to remote main `63816f43393858f3d0cb94f7aa7d38c3ea885472`
  (local `e3dddb8`, tree `0c270b58`, parent remote head `b51d4afb`
  read into a variable immediately before pushing — remote tree
  `0c270b58` == local tree, no clobber; ref updated by the
  pusher, no 422; remote head re-verified after the push).

## Evidence checked

- **Lock:** Apple loop Session 342 COMPLETE 18:35 CST (STATE.md);
  sessions 343/344/346 were mirror entries. No loop session in
  flight in mac-seed; verification proceeded. STATE.md NOT edited
  this cycle (iOS subagent owns it).
- **Git log on the E-1 paths:** only one commit ever touched
  `Linkpoint/EnvironmentLight.swift` /
  `docs/E1-SUN-MOON-LIGHT-MACOS.md` — `a9a3ff9` (cycle 3). No
  cycle 4–9 commit touched them (`git log --oneline -- <paths>`
  returns exactly that one line; `--since="2026-11-30 17:00"`
  returns nothing). Working tree clean at local HEAD `69b0894`.
- **Local == remote:** remote main head `b51d4afb9e79c9b6ba670e8de923a2df2fd12816`
  (read via `gh_head.py` immediately before this check) is the
  API-push recreation of local `69b0894` — same message
  ("Mirror cycle 9: record pushed sha in cycle note"), same tree
  `1d922a8a41e5c453f1635d9ca07be0bcc3c0bc4d`, parent `96526d9c`
  (the cycle-9 code push). No divergence, no landing on remote
  since cycle 9.
- **Swift review of `EnvironmentLight.swift`** (no Swift toolchain
  on this VM): proper mode-stack scanner (strings with
  `\(...)` interpolation + line/block comments handled) — brace/
  paren/bracket balance OK. E-1 rule intact, line by line:
  sun-up → sunDiffuse, moon-only → moonDiffuse, neither-up →
  black `(0, 0, 0)` + direction `(0, 0, -1)`; both-up == sun-up;
  `sunIntensity = 3.0` as a constant (declaration only — no
  application site in the file); `backlightDivisorOverhead = 3.5`
  / `backlightDivisorNight = 1.5` recorded, NOT applied to this
  light; `waterAmbient` = sun ambient while sun up, moon ambient
  otherwise. No haze symbol, no SH-ambient symbol, no `0.7`
  factor, no `sceneLightStrength` multiplication, no `0.001`
  fallback in code — the only hits for those strings are in
  comments describing what must NOT be done / the pre-E-1 shape.
- **Test vectors V1–V6 re-run** (faithful Python port of
  `resolve(...)`, `DEFAULT_SKY` moonBrightness 0.5,
  `up = (0.3, 0.2, 0.9)`, `norm(up) ≈ (0.3094, 0.2063, 0.9283)`
  recomputed independently): V1 sun-up `lightDiffuse =
  (0.586745, 0.583480, 0.605664)`, sum > 1.0, glow 1.0 ✓; V2
  moon-only `lightDiffuse = sunDiffuse × 0.5`, glow 0.125 ✓;
  V3 neither-up black + `(0, 0, -1)` exactly, glow 0.0 ✓; V4
  both-up == V1 ✓; V5 water feed from the same resolve value,
  `waterAmbient` sun/moon as specified ✓; V6 backlight divisors
  recorded only, sun never divided ✓.
- **Project file:** `Linkpoint.xcodeproj/project.pbxproj`
  referentially validated — all ids resolve (the one
  "used-not-defined" hit from a naive scan was the main-group
  object, which is defined without a trailing comment);
  `EnvironmentLight.swift` file ref
  `A1B2C3D4000300030000000B` present, its BuildFile entry
  `A1B2C3D4000100010000000B` in the Sources build phase, and the
  file ref in the Linkpoint group children.
- **Doc accuracy:** `docs/E1-SUN-MOON-LIGHT-MACOS.md` still
  describes exactly what is in the file (fields, branch,
  constants, test vectors, non-gaps). Its base-status paragraph
  is cycle-3-dated ("Base HEAD `e7c58b0`, U-59 in flight") — a
  historical record of cycle 3, not a live claim; it gets
  refreshed when base E-1 lands, not by this verify-only cycle.
- **Live grid:** local OpenSim (127.0.0.1:9000) up at cycle time
  (HTTP 404, the expected signature). No live E-1 leg possible
  or claimed — no live ViewerSession in the shell yet.
- **Disk:** 54 GB free at start and end — BELOW the 55 GB floor;
  no downloads, no clones, no installs, source-only work.

## What was NOT done (by design)

- No code change — no regression found, so nothing to fix.
- base-seed untouched (U-62 in flight there; Session 2 flag
  blocks base-seed ops). No iOS code written or touched.
- No Xcode compile on this VM — Apple proof still pending.

## Pending (honest, not hidden)

- **Apple proof pending — no Xcode on this VM.** First Xcode
  build must confirm the items in `EnvironmentLight.swift`'s
  FIRST XCODE BUILD banner (base `SkyState.lightDiffuse`
  landing, export spellings, Z-up / Metal axis mapping).
- **Base E-1 landing is the blocker for the renderer chunk**
  (the macOS renderer cannot consume a `lightDiffuse` the
  framework does not yet export) — Windows is doing the E-1
  landing work this cycle; the macOS renderer chunk follows
  once base lands it.
- **Renderer remainder** (directional-light entity, water feeds,
  IBL intensity from ambient, forward backlight) — specified in
  `docs/E1-SUN-MOON-LIGHT-MACOS.md`, none landed.
- **No live session yet** — `ViewerSession.connect` is the
  session cycle's work; until it lands, no environment sync
  reaches the shell.
