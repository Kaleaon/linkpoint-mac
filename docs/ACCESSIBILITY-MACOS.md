# U-74 Accessibility pack — macOS shell side (mirror cycle 43)

## §0 — Status, sources, and what this doc is

**Status: LANDED (mirror cycle 43, Dec 1, 2026).** The macOS
shell-side piece of U-74 (design §14, Tier 2, Medium — ABSENT):
the Settings-window ACCESSIBILITY pane (13th tab) with the M2
rows, the keyboard remap editor, the colourblind cue-swap
resolver, the per-account settings file, and the comfort-FOV
editor. Spec + shell-side pieces that need NO base half — the
base half does not exist yet (no queue item; only a base-claim
pre-stage, Windows loop session 194). No base work in this chunk,
no WORK-QUEUE claim, no base-seed touch.

**What U-74 is.** Design §14: "full input remapping (keyboard +
controller, hold↔toggle), UI text scaling, colourblind presets
(protan/deutan/tritan) that recolour cues rather than filtering
the screen, high-contrast outlines, live voice captions, reduced
motion. Shell. Medium as a whole; the individual settings are
quick. No viewer has this as a pack. U-60's text client is the
screen-reader half; this is the in-client half. Pairs with U-56
(onboarding)."

**Sources (all read live this session, read-only).**
- Survey: Apple session 347 (`session347-u74-survey.md`, 288
  lines, F347.1–F347.11, T1–T7, O347.1–O347.7).
- Windows WinUI 3 shell spec (`u74-accessibility-spec.md`, §§0–15
  — the M2 row shape this doc translates).
- U-74 base-claim pre-stage (`u74-base-claim-prestage.md`, 545
  lines — the five-field core format this file recommends, §6.1;
  the claim governs when it lands).
- U-74 C-ABI claim pre-stage (`u74-cabi-claim-prestage.md` —
  `lp_accessibility_get_settings` /
  `lp_accessibility_set_settings`, PROPOSED-ONLY, +2 freeze).
- Design §14 U-74 (:3761, still the pre-survey one-liner — the
  fold is owed, O-U74-S1; this doc works from the survey file,
  not the one-line entry, K-U74-8).
- Base `GameControl.kt` (`GameControlAction` — the viewer's exact
  action labels; read at the local base-seed HEAD).
- macOS shell patterns: `TextModeSettings.swift` (D56.5 file
  pattern), `MacTheme.swift` (resolved-scheme builder — the
  token-role adapter level), `CameraPresets.swift`
  (`defaultFovRadians` 1.047197551, the `CameraPresetStore`).

## §1 — Files

| File | What it is |
|---|---|
| `Linkpoint/MacAccessibility.swift` | Settings model (five fields, v1 format serialize/parse, fail-safe), per-account file store, Okabe-Ito cue-swap resolver |
| `Linkpoint/AccessibilityRemap.swift` | Keyboard remap table (14 Avatar-mode actions, exact labels), hold↔toggle column, conflict detection, JSON mappings store, editor view with capture + conflict banner |
| `Linkpoint/AccessibilitySettings.swift` | Settings-window ACCESSIBILITY pane (13th tab) + comfort-FOV editor |
| `Linkpoint/LinkpointApp.swift` | App-level stores (account follows login) + the Accessibility tab |
| `Linkpoint.xcodeproj/project.pbxproj` | Three new files (ids `...80/81/82`) |
| `docs/ACCESSIBILITY-MACOS.md` | This file |
| `docs/MIRROR-CYCLE-43.md` | Cycle record |

## §2 — The ACCESSIBILITY pane rows (M2 shape, macOS reading)

| Row | Control | State on macOS |
|---|---|---|
| Text size | Picker: System / Large / Extra Large | LIVE. Multiplier 1.0 / 1.25 / 1.50 (D-A11Y-1). The pane's preview row scales live (16 pt → 20.0 / 24.0; chat 14 → 17.5 / 21.0; caption 12 → 15.0 / 18.0 — spec T2/T3). |
| Colourblind preset | Picker: Off / Protanopia / Deuteranopia / Tritanopia | LIVE as a stored setting + the cue-swap preview (the four M2 cue colours with their redundancy labels). No M2 host renders a cue yet (D-A11Y-3) — the preset applies per cue as its host lands. |
| High contrast | Toggle, disabled | DISABLED in M2 — no Ktheme variant minted. Honest line: "High-contrast theme arrives with the Ktheme mint." No file is written while disabled. |
| Reduce motion | Toggle, default OFF | LIVE (UI half). Fresh-install initial value from the system setting (D-A11Y-6). The Director smoothing gate is the U-66 follow-up (D-A11Y-10), not this pane. |
| Input remapping | Editor section (keyboard table) | LIVE as editor (D-A11Y-5, D-A11Y-14); effect gated on the keyboard movement handler (O-A11Y-3). |
| Comfort field of view | Picker: Standard only | LIVE as editor (Standard writes 60° into the active preset via `CameraPresetStore`, D-U74-12). Narrow not offered until pinned (G-U74-6). |
| Live captions | Text, honest-unavailable | NEVER a toggle (D-U74-S5). Fallback cited: System Settings → Accessibility → Hearing → Live Captions (D-A11Y-8). |
| Screen reader | Text, informational | No toggle. VoiceOver reads native SwiftUI controls; U-60 text mode is the screen-reader half (D-A11Y-9). |

## §3 — Colourblind cue table (spec §3, macOS reading)

One Okabe-Ito mapping for all three presets (D-A11Y-2). The
swap happens at the `MacResolvedTheme` adapter level (D-A11Y-3):
`MacAccessibilityCueColors.color(for:preset:theme:)` returns the
Okabe-Ito value when the preset is on, the theme role when off;
the system cue is never recoloured (its redundancy is italic
type). The palette (Wong 2011): black `#000000`, orange
`#E69F00`, sky blue `#56B4E9`, bluish green `#009E73`, yellow
`#F0E442`, blue `#0072B2`, vermillion `#D55E00`, reddish purple
`#CC79A7`.

| Cue | Host | Milestone | Redundancy | Default (theme role) | Preset |
|---|---|---|---|---|---|
| Chat name, other avatar | Chat | M2 | Name text itself | `primary` (Accent) | `#0072B2` blue |
| Chat outgoing (self) | Chat | M2 | "You" prefix / outgoing role | `ok` (Success) | `#009E73` bluish green |
| Chat object (scripted) | Chat | M2 | Object name + object role | `primary` (Accent) | `#E69F00` orange |
| Chat system | Chat | M2 | Italic type style (never colour) | `ink2` (Muted) | Unchanged (muted) |
| Radar friend dot | Radar / 3D view | M3 | Filled circle + friend label | `ok` | `#009E73` + filled circle |
| Radar stranger dot | Radar / 3D view | M3 | Hollow diamond + name | `warn` | `#D55E00` + hollow diamond |
| Speaking indicator | Voice participants list | M4 | Speaker icon + "speaking" label | `primary` | `#E69F00` + icon |
| Voice level meter | Voice participants list | M4 | Segmented bar (level = segments) | `info` | `#56B4E9` segments |
| Name-tag colour | 3D nameplates | M3 | Trust-rank glyph + label | `primary` | `#0072B2` + glyph |
| Camera-preset active marker | Camera presets UI | M3 | "ACTIVE" text (never colour alone) | `ok` | `#009E73` + text |
| Minimap markers | Minimap (U-79) | Future | Shape + label per marker | `primary` | `#0072B2` (when U-79 lands) |

macOS host gap (honest, not faked): there is NO chat view on
macOS yet — `TextModeView` rows carry no name colours, and the
M2 radar is a text list (K-U74-6). The M2 rows above are the
defined mapping, verified by vectors; they apply the day the
chat surface lands (spec §3 rule: "The preset applies per cue
as its host lands"). The pane's cue preview IS the live
behaviour today.

## §4 — Input remapping (spec §4, macOS reading)

- **Table.** 14 Avatar-mode actions with the viewer's exact
  labels (`GameControlAction`): Advance forward/back, Strafe
  left/right, Turn left/right, Jump, Fly up/down, Toggle
  mouselook, Orbit, Toggle speak (push-to-talk), Toggle sit,
  Stand up. Run/sprint has no label (running is the `isRunning`
  flag in `translateKeyboard`) — no run row (O-A11Y-8).
- **Defaults.** Only the six movement keys are pinned (the §9
  fixture: WASD + QE). Other rows show "Default" (no override
  recorded — the viewer's keyboard handler behaviour applies).
  The remaining defaults are unpinned until sourced from the
  viewer's keyboard handler (O-A11Y-11).
- **Key names (D-A11Y-13).** macOS spellings: a letter key by
  its lowercase character ("w"), specials by name ("space",
  "shift", "escape", "tab", "return", "delete", "up", "down",
  "left", "right", "pageup", "pagedown", "home", "end"). Capture
  reads `NSEvent.charactersIgnoringModifiers` / key code.
- **Hold↔toggle (spec §4.3).** Toggleable: Advance forward/back,
  Fly up/down, Toggle mouselook, Orbit, Toggle speak. Others show
  "Hold only" (disabled) — a toggle on Jump would latch the
  avatar into the air. Default HOLD everywhere. The latch lives
  in the shell adapter beside the keyboard handler when it lands
  (O-A11Y-3) — the editor owns the table, not the latch.
- **Conflicts (spec §4.4).** Action-vs-action only: the banner
  names both actions with Swap / Replace / Cancel — never a
  silent steal. No CmdLine conflict list exists (K-U74-7:
  CmdLine has no keybindings). Composer focus rule + the
  push-to-talk exemption are stated in the pane footer.
- **File (D-A11Y-4).** JSON, shell-owned, diffs only:
  `~/Library/Application Support/Linkpoint/Controller/<account>/controller-mappings.json`
  with `keyboard` (label → key name; `"none"` unbinds) and
  `hold_toggle` (label → "hold" | "toggle") sections. Windows
  uses LLSD-XML — a deliberate divergence; the file is
  shell-owned (K-U74-1 / B8.5 O1), so each shell chooses its
  format. Unknown labels/keys are dropped with a log line; a
  corrupt file falls back to the defaults.
- **Effect gate.** The editor is LIVE; the effect waits for the
  keyboard movement handler (`lp_set_movement` call site) to
  land in mac-seed (O-A11Y-3). Toggles are verified on device,
  never trusted from the settings screen (spec T8 — the Indy
  Jones broken-toggles caution, F347.3).

## §5 — Persistence

- **Settings file:** `~/Library/Application Support/Linkpoint/Accessibility/<account>/accessibility-settings.txt`,
  the recommended `# linkpoint-accessibility-settings v1` format
  (spec §6.1 — five fields, in order: `colourblind`,
  `high_contrast`, `text_scale`, `reduce_motion`,
  `captions_mode`). The base claim governs the format when it
  lands; this file writes the format text so the C-ABI
  getter/setter round-trips through it later. Fail-safe parse
  (TextModeSettings pattern): blank lines, `#` comments and
  unknown keys ignored; bad values fail safe to their defaults.
  No `largeType` migration on macOS — no such key exists here.
- **Mappings file:** as §4 above (JSON, diffs only).
- **Lifecycle (spec §6.2, macOS reading):** row changed → file
  written at once; with no session there is no flag to set (the
  value is pushed at the next login — the `onChange` seam in the
  pane is where the `lp_accessibility_set_settings` call will
  hook in when the base half lands). Logout clears session flags
  with the session (the file persists). Fresh install: no file
  until the first live change (D-U67-6 precedent); reduce motion
  initialises from the system setting (D-A11Y-6).

## §6 — Reduce motion scope (spec §5, macOS reading)

UI motion, NOT light fades: with reduce motion ON, shell UI
transitions become crossfades, parallax and camera bob go away,
interaction feedback stays. The E-3 0.2 s light fade is
renderer-side and is NOT gated. Director lock smoothing (0.15 s,
`Director.swift:1322`, applied at :1156/:1285/:1295) IS camera
motion, so reduce motion gates it — with the setting ON the
smoothing factor is 0 (the lock snaps per step). That gate is a
U-66 follow-up row (D-U74-S1), NOT wired this cycle: it needs
the session's `reduce_motion` flag, which does not exist until
the base half lands (D-A11Y-10). Replay playback speed is NOT
gated (content, not motion — spec T11).

## §7 — Decisions (D-A11Y-*)

- **D-A11Y-1** — Text scale `system` = 1.0 on macOS (no Dynamic
  Type; O347.2 shell multiplier). Large 1.25, Extra Large 1.50.
- **D-A11Y-2** — One Okabe-Ito mapping for all three presets
  (spec D-U74-3 carried).
- **D-A11Y-3** — Cue-swap at the `MacResolvedTheme` adapter
  level (spec D-U74-4 carried); no M2 host renders a cue yet on
  macOS — the preset applies per cue as its host lands.
- **D-A11Y-4** — Mappings file is JSON on macOS (shell-owned;
  Windows uses LLSD-XML — deliberate divergence).
- **D-A11Y-5** — Remap editor inline in the ACCESSIBILITY pane
  (no separate CONTROLLER mapping view exists on macOS yet).
- **D-A11Y-6** — Reduce-motion fresh-install initial value from
  `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`
  (AppKit analogue of spec D-U74-10; first-Xcode-build pin
  T-A11Y-1).
- **D-A11Y-7** — Comfort FOV Standard only until the narrow
  value is pinned (G-U74-6 carried); Standard writes 60°
  (1.047197551) into the active preset via `CameraPresetStore`.
- **D-A11Y-8** — Captions fallback cited as macOS System
  Settings Live Captions (F347.6 path (c), macOS form).
- **D-A11Y-9** — Screen-reader row cites VoiceOver + U-60 text
  mode (F347.4/F347.10, macOS form).
- **D-A11Y-10** — Director smoothing gate is a follow-up (sites
  pinned in §6); NOT wired this cycle.
- **D-A11Y-11** — First-run offer is a U-56 follow-up (no
  onboarding UI yet).
- **D-A11Y-12** — Keyboard action labels are the exact
  `GameControlAction` strings. CORRECTION: the Windows spec §4.5
  example label "Walk forward" is NOT one of them — macOS uses
  "Advance forward" / "Advance back".
- **D-A11Y-13** — Key names are macOS spellings (lowercase
  character / named specials).
- **D-A11Y-14** — Remap editor is LIVE as editor; the effect is
  gated on the keyboard movement handler (O-A11Y-3).

## §8 — Open items (O-A11Y-*)

- **O-A11Y-1** — First Xcode build (Apple proof pending).
- **O-A11Y-2** — Chat host for the cue swap (M3 — no chat view
  on macOS yet).
- **O-A11Y-3** — Remap latch/effect when the keyboard movement
  handler lands (no `lp_set_movement` call site in mac-seed
  yet).
- **O-A11Y-4** — Narrow-FOV pin (G-U74-6).
- **O-A11Y-5** — High-contrast Ktheme mint (G-U74-3).
- **O-A11Y-6** — Captions audio tap (O347.1, core decision).
- **O-A11Y-7** — Director smoothing gate (D-A11Y-10 sites).
- **O-A11Y-8** — Run/sprint remap row (no `GameControlAction`
  label).
- **O-A11Y-9** — First-run offer (U-56).
- **O-A11Y-10** — Per-type colourblind tuning (O-U74-4).
- **O-A11Y-11** — Remaining keyboard defaults unpinned (only
  WASD + QE sourced).
- **O-A11Y-12** — Game-controller remap table (the U-55 surface;
  this cycle ships the keyboard table only).

## §9 — First-Xcode-build pins (T-A11Y-*)

- **T-A11Y-1** — `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`
  reads the System Settings reduce-motion value.
- **T-A11Y-2** — The `NSEvent` local key-down monitor fires
  while the Settings window is key, and removing it stops
  capture cleanly.
- **T-A11Y-3** — The special-key key codes in `MacKeyName`
  (`kVK_*` values) are correct on a real Mac.
- **T-A11Y-4** — `MacComfortFov` select + `CameraPresetStore`
  write path (Standard → 60° into the active preset).

## §10 — Verification

Vectors: `cycle43-macos-a11y-vectors.py` (Apple goal
`hidden_files/test-vectors/`) — the survey T1–T7 translated +
the Windows T1–T20 shell-side subset + macOS pins (format
round-trip + fail-safe parse, text-scale math, Okabe-Ito cue
values, remap defaults + conflicts + hold/toggle table, comfort
FOV 60° = 1.047197551, Director smoothing 0.15 s → factor
0.1052 at 60 fps → 0 with reduce motion, captions row has no
toggle, high contrast disabled, file paths, pbxproj validation,
Swift balance, OpenSim check). No Xcode compile here — Apple
proof pending (O-A11Y-1). No live leg — Joe-gated (remap latch
and the largest text size in fr/ja need a real Mac + the local
OpenSim).
