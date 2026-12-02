# Mirror cycle 52 — macOS U-52 Animation Override shell side (Dec 1, 2026)

Mirror target: **U-52 Built-in multi-track Animation Override
(design §14)** — core LANDED in linkpoint-base Nov 30 (remote main
`33a45459`; suite 905→955, +50: 44 AnimationOverrideTest + 6
AnimationOverrideSessionTest; live legs A+C green vs local
OpenSim). Verified present on current remote base main `f251ca87`:
`src/commonMain/kotlin/app/linkpoint/core/scene/AnimationOverride.kt`
(66,013 bytes, blob `d2fe9000` — fetched live via the GitHub API
this cycle; the local base-seed is READ-ONLY and was not touched,
no WORK-QUEUE claim). Remote heads at cycle start (verified fresh
via the gh.py refs endpoint): base `f251ca87`, Android `8a01681ab`,
pc `092874db5`, Apple `f795623c7`, mac `1e0af15aa`, linux `fbe26817`.
U-67 NOT landed; U-53 Photo studio core is cycle 53's target, NOT
this one.

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`66bf4ef241e906780ecdfb45724de291fd3c5bb7`** (local
  `5ed4f37`, tree `c0a2cd27bb1d4afe5c6229595e7c8fab9e882ede` ==
  remote, parent `1e0af15aa` re-read fresh immediately before
  pushing), message "Mirror cycle 52: U-52 Animation Override
  (macOS shell)".
- This record (`docs/MIRROR-CYCLE-52.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50
  and 51.
- Lock: shared Apple STATE.md session 415 carries a completion
  line (~23:14 CST) — no loop session in flight. Shared STATE.md
  NOT edited (this file is the record, per the brief).
- Remote head re-read fresh at cycle start: mac `1e0af15aa`
  (tree `3d6d9b0580db2e695487b2a8265803527c113c27` == local HEAD
  tree — no sync commit needed; the chain starts on the current
  remote head). Local HEAD `de50a8d` ("Mirror cycle 51: record")
  is the same tree under its local SHA — the API push recreates
  commits, so trees were compared, not SHAs.
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads).

## What landed (7 files)

- `Linkpoint/AnimationOverride.swift` (new, pure Swift, no
  framework import) — the 26-state table (`MacAoState`, enum
  order + remap ids + display names + ZHAO-II alternates +
  `byRemapId` / `byName`), the 37-UUID built-in table
  (`MacBuiltInAnimations` + variant lists + `TRANSIENT`), the
  `CLEANUP_STATES` set (20 states, a plain static — the core's
  eager-init trap cannot occur here), the set model
  (`MacAoAnimation` / `MacAoStep` / `MacAoTrack` /
  `MacAoStateConfig` / `MacAoSet` — pure data, runtime cursors
  live in the core engine), the folder-name encodings
  (`MacAoInventoryLayout` + two-decimal `:CT` formatting), the
  pure cycle-index rules (`macAoCycleStepIndex` — the off-by-one,
  first play is step 1 — + uniform random with repeats;
  `macAoManualNextIndex` / `macAoManualPreviousIndex`), and
  the per-account file layout (`MacAoSetFile` — sanitised
  account directory, sanitised file names, set-name listing).
- `Linkpoint/AnimationOverrideSessionAdapter.swift` (new,
  `import LinkpointBase`) — `MacAnimationOverrideSessionAdapter`:
  `attach` / `detach` / `resetOnDisconnected` (the Area Search
  attach pattern), `setAccount` + `applySettings` (the LOD push
  seam — guarded, so a no-change push is a no-op; the core's
  `selectSet` restarts everything), the verbs (`setEnabled`,
  `selectSet(named:)`, `updateState`, `cycleNext`,
  `cyclePrevious`, `reassertAlways`), the read-out
  (`currentState`, `playing`, `isConnected`, `lastError`), and
  persistence (`loadSet` / `saveSet` via the core's
  `AoSet.fromLlsdXml` / `toLlsdXml` — no Swift LLSD writer, the
  one-format-owner rule). The FIRST XCODE BUILD banner pins
  every export spelling to confirm.
- `Linkpoint/AnimationOverrideSettings.swift` (new) —
  `MacAnimationOverrideSettings` (enabled + selected set name,
  per-account UserDefaults — the Animesh precedent) +
  `AnimationOverrideSettingsStore` (the TextMode store shape)
  + `AnimationOverrideSettingsView` — the minimal set picker:
  enable toggle, set picker, Previous/Next stand buttons,
  current-state + playing read-out. Keyboard-first; the toggle
  and picker persist without a session and apply on connect.
- `LinkpointApp.swift` — app-level `aoStore` + `aoAdapter`,
  the login onChange (`aoStore.setAccount` /
  `aoAdapter.setAccount` / `aoAdapter.applySettings`), and the
  ANIMATION OVERRIDE tab in the Settings window after the Glow
  tab (the fifteenth pane).
- `Linkpoint.xcodeproj/project.pbxproj` — the three new files
  (build-file ids `…91` / `…93` / `…95`, file-ref ids `…92` /
  `…94` / `…96`).
- `docs/ANIMATION-OVERRIDE-MACOS.md` (new) — the spec: D-AO-1…
  D-AO-10 (26 states; Always one step; built-in stopped ONLY
  on enable; off-by-one; uniform random; TYPE overlay;
  transient pass-through; sit cover-up + smart-sit; one format
  owner; shell owns the file), the core surface §3 (all pins
  read at base `f251ca87`), O-AO-1…O-AO-7.
- `README.md` — the cycle-52 entry.

## Verification

Vectors `hidden_files/cycle52-macos-ao-vectors.py` (Apple goal)
— **336 passed, 0 failed** (run before the push; first run
332/336 — four harness/source nits fixed in-session: the UUID
table is 37, not 38; two T6 checks used a regex as a literal
substring; the enable():796 pin had a backtick in the way.
Sources were right in all four except the count, which the
live core file settled).
T1 26-state table vs the live core file; T2 37-UUID table
value-for-value vs the live core file; T3 cycle rules
(off-by-one, manual wrap, uniform random with repeats); T4
Always one-step + enable-only stop (no Swift-side engine, no
Swift-side STOP); T5 LLSD serial-form round-trip (exact golden
XML + parse-back + unknown-key tolerance + missing-key
defaults); T6 folder-name encodings; T7 per-account isolation;
T8 traps (no Swift LLSD writer, no engine, no Filament, no
ZHAO-II import, base-seed clean, mac-seed diff only this
cycle's files); T9 pbxproj (91 Swift files, ids resolve);
T10 Swift balance with the proper mode-stack scanner over all
91 Swift files; T11 spec + README + record + app wiring;
T12 OpenSim HTTP 404 = grid listening. No live leg — no live
`ViewerSession` in the shell yet; the core's own LIVE-LEG-OK
covers the verbs. No Xcode compile here — Apple proof pending.

## What remains

- First Xcode build (O-AO-1): module name, the eight session
  verbs, the five data-class constructors, `AoState` case
  spellings, the `AoSet` companion, `Uuid.companion.fromString`,
  the `Map`/`Set` bridging.
- Live session attach (O-AO-2): the session cycle calls
  `aoAdapter.attach(session:)` then `applySettings`.
- Editor / floater (O-AO-3), ZHAO-II import (O-AO-4),
  Firestorm sets in place (O-AO-5), underwater transitions
  (O-AO-6), sex-based remap (O-AO-7) — all follow-up, all
  recorded in `docs/ANIMATION-OVERRIDE-MACOS.md` §8.
