# Mirror cycle 132 — macOS

Cycle 132, 2026-12-04 ~07:43–08:10 CST. Two parts, in order.

## Part 1 — Cycle-131 O5 leg: LANDED (commit + push of stranded work)

The macOS O5 work was complete locally at cycle-131 close but
never committed/pushed (prior subagent timed out). This leg
committed + pushed exactly the seven O5 files — no other file
touched, no rebase, no other files staged:

- Modified: `Linkpoint/DockedSessionWindow.swift`,
  `Linkpoint/LayoutModel.swift`, `Linkpoint/LinkpointApp.swift`,
  `Linkpoint/SessionView.swift`, `README.md`
- New: `docs/O5-LAYOUT-PACK-SWITCHER-MACOS.md`,
  `docs/MIRROR-CYCLE-131.md`
- Left untracked and untouched, as instructed (pre-existing,
  not this leg's): `docs/MIRROR-CYCLE-38/40/41/49/65/68/79.md`

Local commit `b5509b5` ("Mirror cycle 131: O5 layout-pack
switcher (macOS)", parent `062cd0f`, tree `f548d567`, 7 files
+713/−22). Remote head re-read fresh immediately before
pushing: `418cf769` (tree `dfb60740` == local parent tree
`dfb60740` — gate holds, no divergence). Push via the PAT +
Git Database API route (`api_push_linkpoint_mac.py`):
remote tree `f548d567` == local tree, remote commit
`6db3f8d0` created; ref creation 422'd as expected (main
exists), then `patch_ref_linkpoint_mac.py` PATCHed main to
`6db3f8d0` (200). Chain verified after the push: remote main
head `6db3f8d05af89da33e1654dcdd14c1465df04421`, tree
`f548d567`, parent `418cf7698c99c718c17b19e6231ec2b417469f48`,
message "Mirror cycle 131: O5 layout-pack switcher (macOS)".
Tracking entry logged on goal_a00b6e7ea298.

## Part 2 — Tone-mapping / refraction-pass post-processing fix: LANDED (spec + seam)

Target: trunk `6d1e7a7f` ("fix(water): disable post-processing
on the refraction pass", parent `e5839404`, tree `2c6867fd`,
committed 2026-12-04T11:59:21Z = 05:59:21 CST; 3 files
+41/−9), read in full from the GitHub API by this leg. The
refraction View ran Filament defaults (post ON, ACES_LEGACY)
while the main View runs post OFF (LINEAR when glow is on);
the fix disables post-processing on the refraction pass so
the refraction sample matches the main view's linear
pipeline.

macOS shell-side piece (this leg):

- New `Linkpoint/MacRefractionToneMapping.swift` — the
  contract (`MacRefractionToneMapping`: refraction View post
  OFF, effective operator LINEAR, main-view parity with
  `MacGlowSessionAdapter`, per-eye parity via
  `MacStereoRefractionPassBackendFactory`) + the observed
  state (`MacRefractionViewPostState`, incl. `correct` /
  `preFixDefaults` / `linearAloneWrongFix` negative pins) +
  numbered test vectors V-132-TM-1..7 as the seam for the
  render-target pass. Hook named, not faked:
  `MacRefractionPassBackend.createRefractionView()` (mono +
  per-eye); the scaffold file itself is untouched.
- New `docs/TONE-MAPPING-REFRACTION-MACOS.md` — trunk refs,
  contract, vector table, macOS parameters (per-window
  desktop, menu-bar/keyboard-first, never an iOS copy),
  and what is NOT done.
- This record (`docs/MIRROR-CYCLE-132.md`).

Status: LANDED as spec + seam. The macOS shell has the
refraction scaffold (cycles 117–119) but no live Filament
View yet (O87-1 world view pending; no `.mat` / `.filamat`
in mac-seed), so no vector runs and no pixel changes until
the world view lands — recorded, not faked. No Xcode
compile exists on this VM — Apple proof pending.

## Verification / environment

- Part 1: remote head re-read fresh twice before pushing
  (unchanged `418cf769`); tree match printed by the push
  script; chain re-read after the PATCH (head/tree/parent/
  message all verified above).
- Part 2: trunk commit + both patches read via the GitHub
  API; macOS seams cited from the files themselves
  (`MacRefractionPass.swift`, `MacGlowSessionAdapter.swift`,
  `MacStereoRefractionPass.swift`).
- Disk: 52 GB free at leg start and 52 GB free at close
  (below the 55 GB floor) — source-only work, no downloads,
  no clones.
- OpenSim at http://127.0.0.1:9000/ unreachable at leg time
  (curl http=000) — no live leg attempted or needed; no
  socket tests, no MockGrid.
- Base untouched (U-67 in flight; Session 2 flag stands);
  no WORK-QUEUE claim. No shared Apple STATE.md edit (avoids
  the append race with the iOS subagent) — both parts are
  recorded here, per the brief.
