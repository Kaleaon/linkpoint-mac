# Adaptive quality (DeltaFPS) — macOS parity spec (mirror cycle 142)

Target: pc `be19cf5b` "Modernization pass 2" (local twin
`c257520` in `~/workspace/linkpoint-repos-work/pc-seed`;
13 files, +1169/−40, a 7-feature bundle). **This leg mirrors
ONLY the adaptive-quality (DeltaFPS) slice, fifth in the
bundle** — O7-a slice 1 landed in cycle 138, chat
modernisation in cycle 139, inventory favourites + filter
tabs in cycle 140, minimap range rings + camera wedge in
cycle 141. Whole-UI font scaling (slice 6) and O4 panel
migrations + PANELS launcher (slice 7) are queued for later
cycles and are NOT folded in here (see "NOT landed" below).

The Windows leg (verify-only, source platform) delivers the
authoritative slice spec + vectors; this leg pins its
implementation against the PC diff itself AND that spec — if
they disagree, the diff wins. The diff is the authority used
here: `PcRenderOptimization.kt` (+85), `View3DPanel.kt` (+3),
`SelfTest.kt` V-P2 (two adaptive-quality checks).

## Findings (F142.x — read from the pc diff)

- **F142.1 — the slice is three pieces.** (a) `PcRenderOptimization.kt`
  gains `PcAdaptiveQualityDecision` + `PcAdaptiveQualityController`
  (+85 lines): a pure decision — consumes FPS samples and the
  user's ceiling preset level, emits a target level only when
  the evidence is sustained. (b) `View3DPanel.kt` gains the
  hook `var onFpsSample: ((Int) -> Unit)? = null` (+3 lines
  with the invoke site), called with each computed FPS value
  (~2/sec, 500 ms window). (c) `SelfTest.kt` gains two
  V-P2 checks ("adaptive quality: sustained low FPS steps
  down…" / "…restores toward the ceiling…").
- **F142.2 — the decision logic is mirrored verbatim where
  portable.** Same constants (LOW_FPS 24, HIGH_FPS 55,
  LOW_SAMPLES_TO_DROP 6, HIGH_SAMPLES_TO_RESTORE 20,
  COOLDOWN_SAMPLES 10, MIN_LEVEL 0), same counting, same
  increment-before-check order (`samplesSinceChange` starts
  at COOLDOWN, increments first, then the cooldown gate),
  same reasons ("no sample", "cooldown", "sustained low fps
  (…)", "sustained headroom (…)", "holding"), same
  `onUserPreset` re-pin. The trunk's V-P2 goldens are the
  macOS goldens (V-AQ-1..V-AQ-3).
- **F142.3 — the ceiling is the user's preset on both
  ladders.** Both shells sit on the trunk's 7-step Second Life
  Quality & Speed ladder (levels 0–6, `Mid` recommended);
  level N means the same rung on both. The controller never
  applies a level above the ceiling, and a manual preset pick
  re-pins ceiling + current together.
- **F142.4 — the FPS hook is a ~2/sec nullable closure.**
  The pc invokes it only when a sample was actually computed
  (500 ms window, integer FPS); `fps <= 0` returns "no
  sample" without touching any counter. The macOS seam keeps
  exactly that contract.
- **F142.5 — the ceiling must not drift down.** An adaptive
  step-down applies a lower rung through the store; if the
  adapter re-pinned its ceiling off the store afterwards,
  the step-down would silently become the new ceiling and
  the level could never restore. So the adapter re-pins ONLY
  on explicit manual preset picks, at the pane's call sites —
  never on a store change.
- **F142.6 — Battery Saver cannot fight adaptive quality.**
  Battery Saver caps framerate at 30 FPS; 30 sits inside the
  holding band (24–55), so a capped session reads as
  "holding", never as "sustained low fps". No special-casing
  is needed — and none is added.

## Decisions (D142-x)

- **D142-1 — pure-Swift core, no renderer dependency.**
  `Linkpoint/AdaptiveQuality.swift` holds `MacAdaptiveQualityDecision`,
  `MacAdaptiveQualityController` and the `MacFpsSampleSource`
  seam. No Filament, no C-ABI, no AppKit import beyond what
  the file needs (Foundation only) — the decision is testable
  without a world view, exactly as the pc's is without a panel.
- **D142-2 — adapter is a separate file, house pattern.**
  `Linkpoint/AdaptiveQualitySessionAdapter.swift` owns one
  controller + the seam for the session, publishes
  ceiling/current/last-reason/last-FPS, and applies decisions
  through the graphics-quality store (persisted, D116-3
  scope). It keeps no copy of the enabled flag — the store
  is the source of truth, read live on every feed.
- **D142-3 — the enabled flag is a persisted settings field.**
  `MacGraphicsQualitySettings.adaptiveQualityEnabled`
  (default true), per-account UserDefaults key
  `adaptive_quality_enabled`, in the cycle-116 load/save
  pattern. Default-on: a user who never touches the toggle
  gets the pc's behaviour; off keeps the picked preset always.
- **D142-4 — the pane section sits in the GRAPHICS tab.**
  "Adaptive quality (DeltaFPS)" in `GraphicsQualitySettingsSections`,
  after "Quality and speed": a Toggle (keyboard-first, Tab
  order, standard macOS behaviour — no touch targets, no
  sheets, no modal dialog) + a one-line status (ceiling ·
  applied · last sample · last reason) + the thresholds line.
  The section lives in the shared sections struct, so both
  the standalone pane and the Settings window's GRAPHICS tab
  (menu bar, ⌘,) show it — no control is duplicated.
- **D142-5 — manual picks re-pin at four call sites.**
  Quality slider, tier chips, saved-preset apply, Reset to
  Recommended — each calls `adapter.onUserPreset(level:)`
  with the level actually applied (saved presets via
  `nearestPresetLevel` of the clamped snapshot). No global
  store-change observer: F142.5 forbids it.
- **D142-6 — no VRAM counter is invented.** The pc's note
  stands verbatim on macOS: texture/VRAM discipline is the
  preset ladder itself (each step down lowers draw distance,
  object budget and LOD together — the cycle-116 snapshots);
  there is no separate VRAM counter in the bridge and none is
  invented here.
- **D142-7 — the sampler stays unwired, honestly.** There is
  no 3D view on macOS yet, so `MacFpsSampleSource` has no
  producer: no timer, no synthetic feed, no guessed frame
  rate. The controller never moves, the level stays at the
  user's preset, and the status line says "no FPS sample yet"
  until the world view lands (O142-1).
- **D142-8 — pbxproj ids 0x12E/0x12F.** Live max before this
  leg was 0x12D (`ChatModernisation.swift`, cycle 139);
  `AdaptiveQuality.swift` takes 0x12E and
  `AdaptiveQualitySessionAdapter.swift` 0x12F (file ref +
  build file + children + Sources, appended in landing
  order — the R4 referential check covers all four spots).

## Vectors (V-AQ-x — run as R51 in the fixed Apple `vectors.py`)

| ID | Golden (from the pc's V-P2 checks, via the diff) |
|----|--------------------------------------------------|
| V-AQ-1 | Drop: controller ceiling 3, 60 samples at 10 FPS → drops in 1..3, ends at level 0 (MIN_LEVEL floor). |
| V-AQ-2 | Restore: controller ceiling 4 current 2, 80 samples at 60 FPS → exactly 2 restores, ends at 4 (never above ceiling). |
| V-AQ-3 | Edges: `evaluate(0)` → nil/"no sample" with counters untouched; a mid-band sample (24–55) resets both counters, so 5 low samples then a mid sample never drops; after a drop the next 9 samples cannot change the level (cooldown). |
| V-AQ-4 | Manual preset: `onUserPreset(1)` → ceiling 1, current 1, counters cleared, cooldown reset. |
| V-AQ-5 | Adapter: owns the seam, feeds decisions through the store, re-pins only via `onUserPreset`, status text names ceiling/applied/last sample. |
| V-AQ-6 | View: "Adaptive quality (DeltaFPS)" section with the toggle bound to `adaptiveQualityEnabled`, status line, thresholds line, and `onUserPreset` at the slider / chips / saved-preset / reset sites. |
| V-AQ-7 | Settings: `adaptiveQualityEnabled` field (default true) + `adaptive_quality_enabled` load + save keys in the per-account pattern. |
| V-AQ-8 | pbxproj: refs 0x12E/0x12F in all four sections, no dangling id, no duplicate. |

## Open items

- **O142-1 — FPS feed wiring (3D view).** The Filament world
  view must call `fpsSource.emit(fps:)` with each computed
  FPS (~2/sec, 500 ms window, mirroring `View3DPanel`) once
  it exists. Until then the sampler stays unwired and the
  level stays at the user's preset — by design, not by omission.
- **O142-2 — live observation.** No live adaptive step has
  been observed in a connected session (no 3D view, no live
  session yet). The first live drop/restore needs a session
  with real FPS samples.
- **O142-3 — Apple proof pending.** No Xcode compile on this
  VM; Swift balance + pbxproj referential checks are the
  strongest verification available here. First Xcode build
  still pending (O85-1).
- **O142-4 — queued slices.** Whole-UI font scaling
  (`AccessibilitySettings.kt`, slice 6) and O4 panel
  migrations + PANELS launcher (slice 7) are queued for
  later cycles — not this leg's work.

## NOT landed (NOT folded in)

- O7-a slice 1 (cycle 138), chat modernisation (139),
  inventory favourites + filter tabs (140), minimap range
  rings + camera wedge (141) — already landed, not re-done.
- Whole-UI font scaling / `AccessibilitySettings.kt`
  (queued slice 6), O4 panel migrations + PANELS launcher
  (queued slice 7), `ChatModern`, inventory favourites,
  minimap rings — none of their code, markers, or settings
  appear in this leg's files.
- No base work: adaptive quality is Windows bridge-app
  behaviour (`PcRenderOptimization.kt`); no base-side export
  is needed. Base-seed untouched (U-67 in flight;
  Windows-loop Session 2 flag blocks base-seed ops).
- No iOS code, no combined repo: this leg writes only into
  Kaleaon/linkpoint-mac.

## Verification

Vectors R51 in the fixed Apple `vectors.py` (no per-cycle
script file — the fixed-name rule): tree-mode run + record-tree
`--landed` run — see the run log in `docs/MIRROR-CYCLE-142.md`.

- OpenSim probe: HTTP 404 (grid listening).
- No Xcode compile — Apple proof pending (O142-3).
- No live session yet — no live adaptive step is claimed (O142-2).
