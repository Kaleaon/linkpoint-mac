# Mirror cycle 43 — U-74 Accessibility pack (macOS leg)

## Target

U-74 Accessibility pack (design §14, Tier 2, Medium — ABSENT),
spec mirror. The base half does not exist (no queue item, only a
base-claim pre-stage); this leg lands the macOS shell-side piece:
the Settings-window ACCESSIBILITY pane (13th tab), the keyboard
remap editor, the colourblind cue-swap resolver, the per-account
settings file, and the comfort-FOV editor. Full parity spec in
`docs/ACCESSIBILITY-MACOS.md`.

## What landed

Remote code commit `df75fab0` (tree `776aac9e`, parent `97b631b2`,
verified from the remote head/tree readback).

- `Linkpoint/MacAccessibility.swift` (new): settings model (five
  fields, `# linkpoint-accessibility-settings v1` serialize/parse,
  fail-safe), per-account file store
  (`Accessibility/<account>/accessibility-settings.txt`), Okabe-Ito
  cue-swap resolver at the `MacResolvedTheme` adapter level, text
  scale 1.0 / 1.25 / 1.50.
- `Linkpoint/AccessibilityRemap.swift` (new): 14-action Avatar-mode
  keyboard table (exact `GameControlAction` labels), hold↔toggle
  column (6 toggleable), conflict detection + Swap/Replace/Cancel
  banner, JSON mappings store
  (`Controller/<account>/controller-mappings.json`, diffs only),
  capture editor view (`NSEvent` local monitor, Escape cancels).
- `Linkpoint/AccessibilitySettings.swift` (new): the ACCESSIBILITY
  pane — text size (live preview), colourblind preset (cue-swap
  preview), high contrast disabled, reduce motion LIVE, remap
  editor section, comfort FOV (Standard only), honest captions +
  screen-reader rows, VoiceOver labels/hints on every control.
- `Linkpoint/LinkpointApp.swift`: app-level accessibility +
  remap stores (account follows login) + the Accessibility tab.
- `Linkpoint.xcodeproj/project.pbxproj`: three new files (fresh
  ids `...80/81/82`).
- `docs/ACCESSIBILITY-MACOS.md` (new parity spec, D-A11Y-1–14,
  O-A11Y-1–12, T-A11Y-1–4) + this record + README paragraph.

## Verification

Vectors `cycle43-macos-a11y-vectors.py` (Apple goal
`hidden_files/test-vectors/`): 122 pass, 0 failed. Swift structural
balance on all touched files; pbxproj referential validation
clean (Sources == disk, ids unique, 0 dangling); local OpenSim
answering HTTP 404.

## Honest limits

- No Xcode compile here — Apple proof pending (O-A11Y-1).
- No M2 host renders a cue yet on macOS (no chat view) — the
  cue-swap resolver is defined + verified; it applies per cue as
  its host lands (D-A11Y-3).
- Remap editor is LIVE; the effect waits for the keyboard
  movement handler (O-A11Y-3). Toggles are verified on device,
  never trusted from the settings screen.
- Captions stay unavailable (no audio tap); high contrast stays
  disabled (no Ktheme variant minted); narrow FOV unpinned.
- No live leg — Joe-gated.

## Locks

No macOS loop session in flight at leg start (shared Apple
STATE.md newest markers sessions 390–394, all complete; memory
log clean). mac-seed HEAD `da341d4` (cycle-42 record) at start;
remote head re-read fresh before pushing.
