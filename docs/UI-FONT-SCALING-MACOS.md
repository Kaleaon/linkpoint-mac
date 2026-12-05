# Whole-UI font scaling — macOS parity spec (mirror cycle 144)

Target: linkpoint-pc remote main `be19cf5b` (local twin `c257520`
in `~/workspace/linkpoint-repos-work/pc-seed` — READ-ONLY
reference), "Modernization pass 2: O7-a slice 1", slice 6 of
that commit (slices 1–5 mirrored in cycles 138–142). Slice 7
(O4 panel migrations + PANELS launcher) is a LATER cycle — NOT
folded in.

Design anchor: the official viewer's font scaling covers the
whole UI; accessibility is Linkpoint's lead lane.

## Findings (F144.x — read from the pc diff)

- **F144.1 — `PcUiFontScale` is new** (`AccessibilitySettings.kt`,
  +42 lines in the slice-6 hunk): an object with a pure
  `scaledSize(basePt, scale)` and `applyToTree(root, scale)`,
  which walks the whole component tree and re-derives every
  component's font from the ORIGINAL size captured on first walk
  (client property `"linkpoint.baseFontSize"`), so switching
  scales repeatedly never compounds; SYSTEM (1.0x) restores the
  originals exactly. Returns the count of components whose font
  was (re)set.
- **F144.2 — the call site widened.** `Main.kt`
  `applyTextScaleToChatPanes` now calls
  `PcUiFontScale.applyToTree(frame, accessibilitySettings.textScale)`
  — the whole session frame, not just the three chat panes.
  Before this chunk, TextScale reached only the three chat
  panes. The chat-pane code below it still runs (it owns the
  panes' base-size bookkeeping).
- **F144.3 — TextScale is pre-existing** (SYSTEM / LARGE /
  EXTRA_LARGE, multipliers 1.0 / 1.25 / 1.5): LARGE = 1.25x
  (12 pt → 15 pt), EXTRA_LARGE = 1.5x (12 pt → 18 pt).
- **F144.4 — SelfTest vectors** (`SelfTest.kt`, slice-6 hunk):
  `scaledSize(12f, LARGE) == 15f`, `SYSTEM == 12f`;
  `applyToTree` EXTRA_LARGE → 18f, repeat → no compounding,
  SYSTEM restores 12f.
- **F144.5 — macOS already has the scale.** `MacAccessibilityTextScale`
  (system / large / extraLarge, factors 1.0 / 1.25 / 1.50) and
  `MacAccessibilitySettings.scaledFontSize(_:)` (cycle 43) plus the
  per-account `MacAccessibilitySettingsStore` (persisted per
  account, D56.5) — slice 6 adds the whole-window WALK and its
  wiring, not a new scale. The Settings pane's Text size row was
  preview-only for the whole UI: the preview scaled live, the
  shell text sites scaled at their call sites, but nothing
  walked a window.

## Decisions (D144-x)

- **D144-1 — one new file, `MacUiFontScale`.** `enum MacUiFontScale`
  mirrors `PcUiFontScale` statement for statement in macOS
  parameters: pure `scaledSize(_:scale:)`; `applyToView(_:scale:)`
  (the recursive walk); `applyToWindow(_:scale:)` (rooted at the
  window's `contentView`); `applyToAllWindows(scale:)` (one walk
  per window — the multi-window parameter). The private
  `rescaleFont(of:get:set:scale:)` is the per-font step: capture
  the original point size on first pass into an associated
  object, re-derive, count every fonted view visited whether or
  not its size moved (the pc counts the same way).
- **D144-2 — originals live in associated objects.** The pc's
  client property has no AppKit equivalent on NSView, so the
  original size is an `NSNumber` associated object on the
  fonted view/cell, keyed `"linkpoint.baseFontSize"` — the same
  key string the pc uses, so the two halves name the same
  concept. No dictionary, no weak-key bookkeeping: the
  associated object dies with its view.
- **D144-3 — what the walk scales.** `NSControl.font`
  (NSTextField, NSButton, NSComboBox, NSPopUpButton, …),
  `NSTextView.font`, and each `NSTableView` column's header +
  prototype data cell (`NSTextFieldCell.font`). Everything else
  in the subtree is reached by recursion through `subviews`
  (scroll views, clip views, stack views, hosting views).
- **D144-4 — three wiring sites in `LinkpointApp`.** (a) The
  main WindowGroup's `.onAppear` applies the stored scale when
  the window first appears (the login window is built here;
  SYSTEM is a no-op walk that still primes the base-size
  capture). (b) The login-change `.onChange` applies the new
  account's stored scale as the session window builds — the
  login window becomes the session window in place, so the walk
  covers it. (c) The ACCESSIBILITY pane's `onChange` (previously
  unwired — the pane persisted but applied nothing live) now
  applies the pick to every open window at once.
- **D144-5 — SwiftUI Text keeps its call-site scaling.**
  SwiftUI-native Text bakes `.font(.system(size:
  scaledFontSize(n)))` at view build (live since cycle 43);
  the walk is the net for AppKit-backed controls (the
  NSTextField / NSButton instances the hosting view creates,
  torn-off windows, NSView-hosted content). SwiftUI
  re-applies its own font on the next view update, so a walked
  SwiftUI control can be re-set by SwiftUI afterwards — the
  walk never fights that: it re-derives from the captured
  original on every pass, so the two paths agree on the size.
- **D144-6 — keyboard-first settings UI.** The Text size row
  keeps its segmented picker and gains a Stepper over the same
  three scales (System → Large → Extra Large), both bound to
  the one `textScale` binding through `store.update` +
  `onChange`, so they never disagree. Arrow keys step the size,
  Return commits the pick at once, Escape closes the Settings
  window (standard macOS behaviour). No touch targets, no safe
  areas — macOS parameters throughout.
- **D144-7 — persistence is the existing per-account store.**
  No new field, no new file: the scale is already
  `MacAccessibilitySettings.textScale`, persisted per account
  by `MacAccessibilitySettingsStore` and reloaded on
  `setAccount`. The walk reads `store.settings.textScale` at
  every wiring site — never a copy.
- **D144-8 — pbxproj id 0x131.** Live max before this cycle
  was 0x12F (R51 pins 0x130 absent, so 0x130 is NOT free —
  the R51 guard reserves it). `MacUiFontScale.swift` takes
  0x131 in all four sections (build file, file ref, group
  children, Sources phase); the next claim is 0x132.

## Vectors (V-FS-x — run as R52 in the fixed Apple `vectors.py`)

| ID | Vector |
|----|--------|
| V-FS-1 | Goldens: `scaledSize(12, .large) == 15`, `scaledSize(12, .system) == 12`, `scaledSize(12, .extraLarge) == 18` (the pc's SelfTest goldens, mirrored in Python). |
| V-FS-2 | No compounding + SYSTEM restore: a Python mirror of the walk's capture-on-first-pass rule — EXTRA_LARGE twice still yields 18, SYSTEM restores 12 exactly. |
| V-FS-3 | Logic pins in `MacUiFontScale.swift`: enum + `scaledSize` + `applyToView` + `applyToWindow` + `applyToAllWindows` + `rescaleFont` + associated-object capture (`objc_getAssociatedObject` / `objc_setAssociatedObject`, key `"linkpoint.baseFontSize"`) + `NSControl` / `NSTextView` / `NSTableView` header + data cells + `withSize` re-derive + the 0.01 epsilon + count semantics. |
| V-FS-4 | Wiring pins in `LinkpointApp.swift`: `.onAppear` walk, login-change walk after `accessibilityStore.setAccount`, Settings-pane `onChange` walk — three sites, all reading `accessibilityStore.settings.textScale` / the passed `settings.textScale`. |
| V-FS-5 | View pins in `AccessibilitySettings.swift`: `Stepper("Text size step"` + `textScaleIndexBinding` + the shared `binding(\.textScale)` + the updated Text-size row comment naming the walk. |
| V-FS-6 | Settings pins: no new field — `textScale` remains the persisted per-account field (`MacAccessibilitySettings.textScale`, `MacAccessibilitySettingsStore`); the spec asserts no second copy of the scale exists in the new file. |
| V-FS-7 | Balance + pbxproj: Swift balance clean on the three touched Swift files; refs 0x131 in all four pbxproj sections, `pbx.count("MacUiFontScale.swift") == 6` (build-file line 2 + file-ref line 2 + group 1 + Sources phase 1), 0x132 absent. |
| V-FS-8 | Scope guard: slice 7 (O4 panel migrations + PANELS launcher) NOT folded in — no `PANELS` / `PcDockedWindow` / panel-migration symbols in the new or touched files. |

## Open items

- **O144-1 — PRE-EXISTING pbxproj id collision (not mine).**
  `A1B2C3D4000300030000012E` is the file ref for BOTH
  `AdaptiveQuality.swift` AND `ChatModernisationSessionAdapter.swift`
  (pbxproj lines 440 + 442), and the build-file id
  `A1B2C3D4000100010000012E` is likewise shared (lines 213 +
  215). Two distinct files share one PBXFileReference id, so
  the object graph is corrupt for one of them. Found while
  claiming 0x131 for this cycle; NOT fixed here (out of this
  cycle's bounded chunk — it touches two other files' refs
  and needs its own repair cycle). Flagged to the coordinator.
- **O144-2 — menu bar not scaled.** The menu bar is
  app-level, not a per-window tree, so `applyToAllWindows`
  never reaches it. The official viewer's whole-UI scaling
  covers menus; macOS menu scaling needs an `NSMenuItem`
  font pass over `NSApp.mainMenu`, a separate chunk.
- **O144-3 — attributed titles keep their font.** Controls
  whose titles are attributed strings do not follow a `.font`
  set; the walk sets `.font` only. A chunk that re-derives
  attributed titles from their captured attributes is owed if
  a scaled attributed title is ever wanted.
- **O144-4 — Apple proof pending.** No Xcode compile on this
  VM — module name, export shapes, and first-Xcode-build
  items are in the cycle record's banner. The walk's
  AppKit behaviour (hosting-view NSTextField instances,
  SwiftUI re-application) is verified only by reading, not
  by running.

## NOT landed (NOT folded in)

- Slice 7 (O4 panel migrations + PANELS launcher) — a later
  cycle. No panel-migration code, no launcher code, no
  `PcDockedWindow` mirror in this cycle.
- No base-seed touch (U-67 in flight — the base half of
  nothing here; the scale already exists in the shell).
- No C143-1 (login catalogue wiring) — that stays the next
  target from cycle 143, base-first.
- No menu-bar scaling (O144-2), no attributed-title
  re-derivation (O144-3).

## Verification

- OpenSim probe: HTTP 404 (grid listening, 127.0.0.1:9000).
- Disk: 63 GB free — above the 55 GB floor. No downloads.
- Swift balance check on all touched Swift files via R52
  (fixed Apple `vectors.py`); pbxproj referential validation
  via R52 (refs 0x131 in all four sections, 0x132 absent).
- No Xcode compile — Apple proof pending (O144-4).
- No live session — no live login claimed.
