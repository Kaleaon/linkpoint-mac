# Mirror cycle 144 — macOS record (whole-UI font scaling, slice 6)

Target: linkpoint-pc remote main `be19cf5b` (local twin
`c257520` in `~/workspace/linkpoint-repos-work/pc-seed` —
READ-ONLY reference), "Modernization pass 2: O7-a slice 1",
slice 6 (slices 1–5 mirrored in cycles 138–142). Spec:
`docs/UI-FONT-SCALING-MACOS.md`. Slice 7 (O4 panel
migrations + PANELS launcher) is a LATER cycle — NOT folded
in.

## Preliminary — cycle-143 push (owed, hold cleared)

The cycle-143 execution-risk hold is CLEARED this cycle:
git reads inside mac-seed ran fine from the start
(`git status` / `git log` / `git rev-parse` all exit 0),
`heads.py` re-read all six remotes fresh, and the
`api_push` route loaded the local git objects without
objection. The hold was an execution-risk flag on tree
reads, not a tree problem — nothing in the tree changed
to clear it, it simply no longer applies.

- Gate re-verified fresh: remote mac head `913c7e93`
  (tree `fafb235b…`), local HEAD `f18390f` tree
  `fafb235b…` — local parent tree == remote head tree.
- Cycle-143 docs pushed as local `9bdc731` → remote
  `b557933f9c8c4c8027a01971c5cefbd743d3faa8`
  (tree `70022c3a…` == local tree; parent `913c7e93`;
  ref PATCHed, read back: remote main `b557933f`).
- Fill commit local `9ee6fb9` → remote
  `3eac41cb1543b8264b76aa12ec2f8f3c1ff1d133`
  (tree `765a94ce…` == local tree; parent `b557933f`;
  ref PATCHed, read back: remote main `3eac41cb`).
- Remote mac head entering the slice-6 work: `3eac41cb`,
  tree `765a94ce`. The cycle-143 record doc now names its
  own push shas (filled in the fill commit).
- The stranded cycle-88 record commit `c40ef47` is still
  NOT pushed and NOT re-reported as new — same standing
  flag, Joe's go-ahead owed. The other untracked
  `MIRROR-CYCLE-*.md` docs (38/40/41/49/65/68/79/134)
  were NOT scooped up — only the cycle-143 docs were this
  leg's preliminary, per the brief.

## Lock + environment

- Lock: the shared Apple STATE.md's last marker is Session
  616 COMPLETE ~17:17 CST — the lock did not apply; no
  20-min Apple loop session in flight. Per the brief, the
  shared Apple STATE.md was NOT edited (the iOS leg owns
  that edit to avoid an append race) — this record doc is
  the cycle record instead. Base-seed untouched (U-67 in
  flight). No WORK-QUEUE claim. Disk 63 GB free — above
  the 55 GB floor. OpenSim up (HTTP 404 probe on
  127.0.0.1:9000). No downloads.
- No Xcode compile here — Apple proof pending (O144-4).

## What landed (macOS parameters throughout)

**LANDED — `MacUiFontScale`, the pc's `PcUiFontScale` in
macOS parameters** (one new file, `Linkpoint/MacUiFontScale.swift`):

- Pure `scaledSize(_:scale:)` — 12 pt LARGE → 15, SYSTEM →
  12, EXTRA_LARGE → 18 (the pc's SelfTest goldens, R52
  V-FS-1).
- `applyToView` walks the NSView subtree; `applyToWindow`
  roots at the window's `contentView`; `applyToAllWindows`
  roots one walk per window (multi-window parameter).
  Fonted views: `NSControl.font`, `NSTextView.font`, each
  `NSTableView` column's header + prototype data cell.
- Originals captured on first pass into an associated
  object keyed `"linkpoint.baseFontSize"` (the pc's key) —
  repeat EXTRA_LARGE stays 18, SYSTEM restores 12 exactly
  (R52 V-FS-2).
- Wiring (three sites in `LinkpointApp.swift`): main
  WindowGroup `.onAppear` (login window build), the
  login-change `.onChange` after
  `accessibilityStore.setAccount` (session window build —
  the login window becomes the session window in place),
  and the ACCESSIBILITY pane's `onChange` (previously
  unwired — the pane persisted but applied nothing live),
  so a scale pick applies to every open window at once.
- Settings UI (`AccessibilitySettings.swift`): the Text
  size row keeps its segmented picker and gains a
  `Stepper("Text size step"` over the same three scales
  (`textScaleIndexBinding`), both bound to the one
  `textScale` binding — arrow keys step, Return commits,
  Escape closes the Settings window.
- Persistence is the existing per-account store — no new
  field, no second copy (`MacAccessibilitySettings.textScale`
  + `MacAccessibilitySettingsStore`).
- pbxproj: new refs `0x131` in all four sections (R51 pins
  `0x130` absent, so `0x130` was NOT free — the next claim
  is `0x132`).

## Findings this cycle

- **F144.1 — pre-existing pbxproj id collision (O144-1).**
  `A1B2C3D4000300030000012E` is the file ref for BOTH
  `AdaptiveQuality.swift` AND
  `ChatModernisationSessionAdapter.swift` (pbxproj lines
  440 + 442), and the build-file id
  `A1B2C3D4000100010000012E` is likewise shared (lines 213
  + 215). Two distinct files share one PBXFileReference id.
  Found while claiming 0x131; NOT fixed here (out of this
  cycle's bounded chunk — it touches two other files' refs
  and needs its own repair cycle). Flagged to the
  coordinator.
- **F144.2 — shared `vectors.py` race with the iOS leg.**
  The parallel cycle-144 iOS leg edited the same fixed
  `vectors.py` while this leg worked: it added R53i and
  rewrote the summary line, which then read "R52 cycle-143
  macOS" — no cycle-143 macOS R52 function exists (cycle
  143 macOS was verify-only). This leg's R52 IS the
  cycle-144 macOS slot (the next number after R51); the
  summary label was corrected to "R52 cycle-144 macOS".
  No function or check name collided (macOS owns R52/R52L,
  iOS owns R53i); `vectors.py` parses clean.
- **F144.3 — the ACCESSIBILITY pane's `onChange` was
  unwired.** `AccessibilitySettingsView` supports
  `onChange`, but `LinkpointApp` never passed one — pane
  changes persisted and applied nowhere live. Slice 6
  wires it (the font-scale live apply); other rows still
  rely on their own apply paths.

## Files changed this cycle

- `Linkpoint/MacUiFontScale.swift` (new) — the walk.
- `Linkpoint/AccessibilitySettings.swift` — stepper +
  index binding + Text-size row comment.
- `Linkpoint/LinkpointApp.swift` — three wiring sites.
- `Linkpoint.xcodeproj/project.pbxproj` (+4) — refs 0x131.
- `docs/UI-FONT-SCALING-MACOS.md` (new) — parity spec
  (D144-1..8, V-FS-1..8, O144-1..4).
- `docs/MIRROR-CYCLE-144.md` (new) — this record doc.
- `README.md` — cycle-144 status line.
- `~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/vectors.py`
  (outside the repo) — R52 tree + R52L landed + dispatch
  + summary label.

## Verification

- R52 tree-mode run: **16/0/0** (full suite 2579 passed / 26
  failed / 2 pending — all 26 failures are iOS-tree checks
  (R3/R4/R43/R45T/R47T/R53iT) from the parallel iOS leg's
  in-flight cycle-144 work in `~/workspace/linkpoint-apple`;
  zero macOS failures; R51 still green).
- pbxproj referential validation (independent of R52):
  0x131 build-file id ×2 + file-ref id ×3 (incl. the
  `fileRef` clause), file on disk, all 209 build fileRefs
  resolve to a PBXFileReference, 0x132/0x130 absent.
- Swift balance clean on all three touched Swift files
  (fixed scanner, depth 0).
- OpenSim probe: HTTP 404 (grid listening,
  127.0.0.1:9000).
- Disk: 63 GB free — above the 55 GB floor. No downloads.
- No Xcode compile — Apple proof pending (O144-4).
- No live session — no live login claimed.

## Apple proof pending (first Xcode build items)

- Module: the `Linkpoint` app target (SwiftUI + AppKit).
  New symbol: `enum MacUiFontScale` (internal).
- Export shapes: none new outside the module — all
  `MacUiFontScale` members are internal statics; the three
  `LinkpointApp` call sites and the
  `AccessibilitySettingsView` stepper are in-module.
- First-build watch items: `objc_getAssociatedObject` /
  `objc_setAssociatedObject` need `import ObjectiveC`
  (present); `NSFont.withSize(_:)` availability;
  `NSControl.font` setter on the controls the walk
  reaches; the Stepper's `Binding<Int>` against
  `MacAccessibilityTextScale.allCases` ordering (system,
  large, extraLarge — declaration order).

## Push verification (filled after push)

- Remote head re-read immediately before pushing:
  `3eac41cb1543b8264b76aa12ec2f8f3c1ff1d133`, tree
  `765a94ce2034edeb42bb7228aba54ab6fa79ae4b` — identical to
  the cycle-start pin; local parent tree == remote head
  tree, so the gate held. Local code commit `a53c46a`
  recreated remotely as
  `7b20c3356f97a7eb5e5e28718ef5fcfc1d4a16a7`
  (tree `e8910f49e491163d0014b2ce660c39479a57f943` ==
  local tree; parent `3eac41cb`); ref PATCHed, read back:
  remote main `7b20c335`, tree `e8910f49`.
- Code commit sha: `7b20c3356f97a7eb5e5e28718ef5fcfc1d4a16a7`
  (local twin `a53c46aa59b98b5c67d2519d6e136a2796c0448b`,
  tree `e8910f49e491163d0014b2ce660c39479a57f943`).
- Record commit sha: `cf38c777e4c7d2159937e92577db5b5d3d87db2d`
  (local twin `a14bbc0abb84f34ea988387e59405a295cf14567`,
  tree `148efff637af633b5eb79488341c5099c7441136`,
  parent `7b20c335`).
- Fill commit sha: this commit (below).
