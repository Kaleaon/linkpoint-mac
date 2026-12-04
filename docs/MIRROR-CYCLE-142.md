# Mirror cycle 142 — macOS verification record (be19cf5b slice 5: adaptive quality / DeltaFPS)

Target: pc `be19cf5b` "Modernization pass 2: O7-a slice 1
(TOGGLE_HUD rename + alias, atomic layout save, saved viewport),
chat modernisation (@mentions, group snooze, torn-off IM),
inventory favourites + filter tabs, minimap range rings + camera
wedge, adaptive quality (DeltaFPS), whole-UI font scaling, O4 panel
migrations + PANELS launcher" (local twin `c257520` in
`~/workspace/linkpoint-repos-work/pc-seed`; 13 files, +1169/−40,
a 7-feature bundle). **This leg mirrors ONLY the adaptive-quality
(DeltaFPS) slice named fifth** — O7-a slice 1 landed in cycle
138, chat modernisation in cycle 139, inventory favourites +
filter tabs in cycle 140, minimap range rings + camera wedge in
cycle 141, and whole-UI font scaling + O4 panels are queued for
later cycles and are NOT folded in here (see "NOT landed" below).
Spec: `docs/ADAPTIVE-QUALITY-MACOS.md`.

## Preliminary: cycle-141 follow-up re-push — ALREADY DONE, nothing re-pushed

The brief said the cycle-141 macOS follow-up commit `d77278e`
("Mirror cycle 141: follow-up — 96-vs-100 as-shipped note
(O141-4)") was created locally but never pushed. The fresh
remote-head read at cycle start proved that premise stale:
remote main is already `3769ecae2f7316f40c3a915e65be34690f99abbd`
(the follow-up, pushed by the parent ~16:26 CST after the
cycle-141 coordinator timed out), tree
`bfa6d26131eab60aedd29877e31d26042bce345c` == local HEAD
`d77278e` tree — exact match, no drift. **Nothing was
re-pushed** (re-pushing onto `3769ecae` would 422: not
fast-forward). The cycle-142 code commit is built on
`3769ecae` as its parent.

## Remote verification (fresh reads, 2026-12-04 ~16:30 CST)

- macOS remote head at cycle start: `3769ecae` (cycle-141
  follow-up), tree `bfa6d261` == local HEAD `d77278e` tree —
  exact match, no drift. Re-read fresh immediately before
  pushing (see below).
- Lock: the shared Apple STATE.md's last marker is the cycle-141
  macOS completion (~16:26 CST, parent recovery) — the lock did
  not apply; no 20-min Apple loop session in flight. Per the
  brief, the shared Apple STATE.md was NOT edited (avoids an
  append race with the parallel iOS leg) — this record doc is
  the cycle record instead. Base-seed untouched (U-67 in flight,
  Windows-loop Session 2 flag blocks base-seed ops). Disk 64 GB
  free — above the 55 GB floor. OpenSim up (HTTP 404 probe).
- The stranded macOS cycle-88 record commit `c40ef47` is still
  NOT pushed and NOT re-reported as new — same standing flag,
  Joe's go-ahead owed.
- The Windows leg's authoritative slice spec + vectors were not
  yet delivered when this leg ran (parallel legs); the
  implementation pins against the PC diff itself (`c257520`)
  and the spec in `docs/ADAPTIVE-QUALITY-MACOS.md` records the
  diff as authority — if the Windows spec disagrees with the
  diff, the diff wins.

## What landed (macOS parameters throughout)

Code push sha: `04a0dd6c156c71bf75d934f8a4e8eb5562931385`
Local commit: `ad96466`
Parent: `3769ecae` (re-read fresh before pushing)
Tree: `af16614f9f3e414b335d1f18d4d20c97a3417978` (remote tree == local tree — verified after the PATCH)

Files (8):

- `Linkpoint/AdaptiveQuality.swift` (new) —
  `MacAdaptiveQualityDecision` (targetLevel + reason) +
  `MacAdaptiveQualityController` (the pc's
  `PcAdaptiveQualityController` verbatim where portable:
  same constants 24/55/6/20/10/0, same counting, same
  increment-before-check order, same reasons, same
  `onUserPreset` re-pin) + `MacFpsSampleSource` (the FPS
  sampling seam mirroring `View3DPanel.onFpsSample`: a
  nullable `((Int) -> Void)?` hook + `emit(fps:)`, no timer,
  no synthetic feed).
- `Linkpoint/AdaptiveQualitySessionAdapter.swift` (new) —
  owns one controller + the seam for the session; publishes
  ceiling/current/last-reason/last-FPS; applies decisions
  through the graphics-quality store (persisted, D116-3
  scope); re-pins only via `onUserPreset` on explicit manual
  picks; status text names ceiling · applied · last sample ·
  last reason. `isEnabled` is a live read of the store flag —
  no copy kept.
- `Linkpoint/GraphicsQualitySettings.swift` (+11) —
  `MacGraphicsQualitySettings.adaptiveQualityEnabled`
  (default true) + per-account UserDefaults key
  `adaptive_quality_enabled` in the cycle-116 load/save
  pattern.
- `Linkpoint/GraphicsQualitySettingsView.swift` (+30) —
  "Adaptive quality (DeltaFPS)" section in
  `GraphicsQualitySettingsSections` (after "Quality and
  speed"): Toggle bound to `adaptiveQualityEnabled` + status
  line + thresholds line; `onUserPreset` wired at the four
  manual-pick sites (quality slider, tier chips, saved-preset
  apply via `nearestPresetLevel` of the clamped snapshot,
  Reset to Recommended). The sections struct gains a custom
  init (same call signature) holding the adapter as a
  `@StateObject`, so both the standalone pane and the
  Settings window's GRAPHICS tab show it — no control
  duplicated.
- `Linkpoint.xcodeproj/project.pbxproj` (+8) — refs
  0x12E (`AdaptiveQuality.swift`) + 0x12F
  (`AdaptiveQualitySessionAdapter.swift`) in all four
  sections (live max was 0x12D).
- `docs/ADAPTIVE-QUALITY-MACOS.md` (new) — parity spec
  (F142.1–F142.6, D142-1–D142-8, V-AQ-1..V-AQ-8, O142-1–O142-4,
  scope guard).
- `docs/MIRROR-CYCLE-142.md` (new) — this record doc.
- `README.md` — cycle-142 status paragraph.

## Verification

Vectors R51 in the fixed Apple `vectors.py` (no per-cycle
script file — the fixed-name rule): **18/0/0 tree-mode**
(2 trunk pins + pc hook pin + pc SelfTest pin + drop/restore
goldens + cooldown/mid-band/no-sample edges + logic pins +
adapter pins + view pins + settings pins + 4 balance scans +
pbxproj + spec + scope guard + meta-check). The full-suite run
was 2457 passed / 27 failed / 2 pending; the 27 failures are
all pre-existing stale checks outside this leg (R3 line-count
pins on iOS-repo files the parallel iOS leg changed, R4/R45T/
R47T/R50iT iOS-repo tree checks reflecting the parallel iOS
leg's uncommitted cycle-142 work, R43 trunk pins) — except
one R51 failure in that run, which was this leg's own vector
bug: the pbxproj occurrence count was pinned at 4, but the
string occurs 6 times (comment + path on the file-ref line,
comment + fileRef comment on the build-file line). Fixed in
the script, targeted re-run **18/0/0 ALL PASS** — no R51 check
failed. Record-tree `--landed` (R51L) run after the fill push
— see the run log.

- OpenSim probe: HTTP 404 (grid listening).
- No Xcode compile — Apple proof pending (O142-3).
- No live session yet — no live adaptive step is claimed (O142-2).
  The sampler stays unwired until the 3D view lands (O142-1):
  no FPS sample is ever fabricated, the level stays at the
  user's preset meanwhile.

## Push verification (fill after push)

- Remote head re-read immediately before pushing:
  `3769ecae2f7316f40c3a915e65be34690f99abbd`, tree
  `bfa6d26131eab60aedd29877e31d26042bce345c` == local parent tree
  — gate held, no race.
- Remote commit `04a0dd6c156c71bf75d934f8a4e8eb5562931385` created via the Git Database API
  (7 blobs, tree `af16614f9f3e414b335d1f18d4d20c97a3417978` == local tree, verified by the
  script before committing); ref updated to main by the script
  (PATCH path — the branch already existed).
- Remote head after PATCH re-verified: `04a0dd6c`, tree
  `af16614f`, parent exactly `3769ecae`.
- Record commit sha: `30f8d1caae4488c170dbd8f39c44b1bcbccf2f2c`
  (filled in the fill commit below).
- Fill commit sha: TBD.
