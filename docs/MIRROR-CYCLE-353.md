# Mirror cycle 353 (macOS) — DesignPackShells + Root dispatch + CRT riders

Target: R5 = the `DesignPackShells.kt` hunks (NEW file,
+991/−0) + `Root.kt` (+340/−41, 4-shell dispatch) + the
CRT riders from Android `a60b1d1c` ("feat(viewer): add new
UI layout packs and movement preferences", v2.0.0.106).
Fifth and LAST bounded piece of the §1c remainder (R1
done cycle 349; R2 done cycle 350; R3 done cycle 351; R4
done cycle 352). The §1c remainder is now fully mirrored
on macOS at shell level.

Remote macOS sha: `54df3d37b3acd4ef570fbe1fe52a2e0f796bb867` (local twin
`b26c8e4624f01829a41e4a915a649bb9f4023f8e`; remote head verified fresh after
the PATCH — tree `d179ccb205b1785c317858d6638dca113740c3df` == local target
tree, parent `c6ebfa479f89f972058ccac6066c53bac5193e48`).

## Android source (verified this cycle, not trusted from the brief)

- Compare `cea65f1a...a60b1d1c`: `DesignPackShells.kt`
  +991/−0 (991 lines), `Root.kt` +340/−41 (2,401 lines
  at `a60b1d1c`, 2,102 at the parent). Blobs in
  `hidden_files/c353/DesignPackShells.kt` + `Root.kt` +
  `Root-parent.kt` + `Root.diff`.
- Blob at `a60b1d1c`, SHA-verified locally (git-blobs API
  + `git hash-object`, recomputed == tree entries):
  `DesignPackShells.kt`
  `81229d7db40b39538e3f6b672070401302a99d48`;
  `Root.kt` `18fa1635f1171abffbc2b5e452f6180025ac969a`;
  parent `Root.kt`
  `11a3bd14b40b4e5e97cb753623b5e0200623df77`. Local diff
  recomputed from the blobs: +991/−0 and +340/−41 exactly.
- `DesignPackShells.kt` is 7 composables:
  `CrtScanlineOverlay` (public), `PipBoyConsoleShell`,
  `PipBoyTelemetryCell`, `StargateCommandShell`,
  `StargateChevronStrip`, `LiquidGlassShell`,
  `M3ExpressiveShell`. `Root.kt` diff: CRT collect +
  provide into `LinkpointTheme`, the four `when
  (navChrome)` arms, `HeaderActionIcons` rewritten as the
  unified Account Hub (`private` → `internal`),
  `rememberImeVisible` + `keyboardSafeScaffoldBody`
  `private` → `internal`.

## Files

- `Linkpoint/MacDesignPackShells.swift` (new, 1,431
  lines): `MacDesignPackTab` (6 tabs, SF Symbols) +
  `MacCrtScanlineOverlay` (canonical definition, moved
  here) + `MacDesignPackShellStyle` (pure geometry) +
  `MacDesignPackHeaderActions` (balance pill, appearance,
  account + presence dot) + the four shells
  (`MacPipBoyConsoleShell` incl. notched-tab `Path` +
  telemetry cells, `MacStargateCommandShell` incl.
  7-chevron `Canvas` strip, `MacLiquidGlassShell`,
  `MacM3ExpressiveShell`) + `MacDesignPackShellView`
  (the dispatch: 4 arms + default passthrough).
  UNMOUNTED — D-C353-11.
- `Linkpoint.xcodeproj/project.pbxproj`: new file, IDs
  `…164` (next after cycle 352's `…163`), all four places.
- `Linkpoint/MacAppearancePicker.swift`: the
  `MacCrtScanlineOverlay` definition MOVED to
  `MacDesignPackShells.swift` (D-C353-2; the preview card
  uses it unchanged); featured-combo tile
  `surface2` → `surfaceLow` (D-C353-1); banner mapping
  corrected.
- `Linkpoint/MacRadarScopeStyle.swift`: `surfaceFill`
  LIQUID_GLASS + default arms `surface2` →
  `surfaceLow` (D-C353-1); banner mapping corrected.
- `Linkpoint/MacMoreHub.swift`: `tileSurface`
  STARGATE + `sectionSurface` (4 arms) `surface2` →
  `surfaceLow` (D-C353-1); banner mapping corrected.
- `docs/DESIGN-PACK-SHELLS-MACOS.md` (new): parity spec
  (D-C353-1..D-C353-15, §2 geometry pins, §3 dispatch,
  §4 CRT rule, §5 surface proof, §6 consumption,
  §7 mounts, §8 forward/back, §9 decisions).
- `docs/MIRROR-CYCLE-353.md` (this file).

## Decisions (D-C353-*) — full text in DESIGN-PACK-SHELLS-MACOS.md

- D-C353-1 (DECIDED) Surface-slot reconciliation:
  `surfaceContainerLow` → `surfaceLow`,
  `surfaceContainerHigh` → `surface2` (= `surfaceHigh`).
  D-C350-6 SUPERSEDED (it mapped Low → `surface2`,
  collapsing Low and High). Proof: Android `Theme.kt`
  :125–128 + :174–178 at `a60b1d1c` — `surfLow =
  blend(rawBg, rawSurf, 0.55)`, `surfHigh = rawSurf2`,
  `surfaceContainerLow = surfLow`. Fixes: picker combo
  tile, radar `surfaceFill` (2 arms), hub `tileSurface`
  + `sectionSurface` (5 arms). The wireframe's
  `surface2` is `surfaceVariant` and stays.
- D-C353-2 (RECONCILED) CRT rule: ONE store-owned
  boolean, default `true`, persisted per account
  (`MacAppearanceStore.setCrtEffectsEnabled`); the
  overlay is the single definition in this file; the
  Pip-Boy shell draws it when `crtEnabled`; the radar
  reads it at crosshair / ring / cone (wired cycle 351);
  the toggle is Pip-Boy-only. Android's chain agrees at
  every link (`Theme.kt:56` default true, `Prefs`
  default true, `ViewerHost` flow, `Root.kt` provide).
- D-C353-3 Header actions: `onOpenMyProfile` +
  `onLogout` collapse into `onOpenAccountHub` (D-C345-1);
  presence dot green / orange / red (cycle-343 macOS
  mapping).
- D-C353-4 Tab model: `MacDesignPackTab` mirrors
  Android's `Tab` (same six, same order, same labels);
  SF Symbols are a first-Xcode-build check.
- D-C353-5 No snackbar (notices stay on the
  diagnostics path). D-C353-6 No IME (narrow bottom bars
  always show). D-C353-7 No system-bars padding.
  D-C353-8 Elevation dropped (no `.shadow` precedent).
  D-C353-9 M3 rail / bar built from buttons with the
  56×32 pill indicator. D-C353-10 `isWide`: mount
  derives it from window width ≥ 680pt.
- D-C353-11 (MOUNT, open) Shells + dispatch unmounted:
  the mount needs the tab→panel mapping decision +
  title / subtitle / balance feeds + the presence
  adapter for the hub popover.
- D-C353-12 (VERIFY, first Xcode build): six SF Symbol
  names, `UnevenRoundedRectangle` (macOS 14 target),
  `LinearGradient` rim border, notch `Path`, chevron
  `Canvas`.
- D-C353-13 R1 NOT consumed (zero `SettingsThemeStyle`
  refs; the one `layout.borderWidth` read in the `Root`
  diff has no macOS counterpart).
- D-C353-14 R2 consumed (CRT store + overlay move);
  R3 / R4 not consumed by the shells.
- D-C353-15 Account Hub rework VERIFIED-ALREADY
  (cycle 345, `MacAccountHubView`, from `Root.kt` blob
  `18fa1635` at `a60b1d1c`); its Teleport History section
  stays honestly omitted (D-C345-6).

## New gaps (D-C353-x)

- D-C353-11 (MOUNT, open): see above. The §1c
  remainder is fully mirrored at shell level; the mount
  is the remaining work, and it needs a product
  decision (tab→panel mapping), not another port.
- D-C351-11 (MOUNT, still open): `MacRadarScopeView`
  unmounted — `MacRadarSessionAdapter` publishes NO
  nearby / region / yaw state today (only teleport
  history, auto-pilot, teleport requests); the mount
  still needs that feed + `MacRadarMap.resolveTap`
  wiring + the selected-avatar bar.
- D-C352-11 (MOUNT, still open): `MacMoreHubView`
  unmounted — needs the session feed (account label,
  presence status) + the 17 destination → panel wirings;
  deliberately NOT grafted onto the MORE · LEGACY strip.
- D-C353-12 (VERIFY, first Xcode build): see above.
- D-C353-16 (TRANSLATION, open): the M3 rail / bar
  pill indicator (56×32, corner 16) is the author's
  reading of `NavigationRailItem` / `NavigationBarItem`
  indicator geometry — Android's indicator is the
  Material default; revisit if the trunk ever pins its
  size.
- D-C353-17 (CARRIED): the `…12E` pbxproj collision is
  untouched (coordinator's call, 10 occurrences).

## Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only
turning. This leg changes NO forward/back behaviour on
macOS: R5 touches no movement dispatch — the `Root.kt`
diff only MOVES the teleport Back/Forward buttons (same
calls, same testTags) from the header into the Account
Hub sheet. There is no live forward/back path on macOS
today (no viewport, no dispatch loop, no prior
`setMovement` call site), and none is added. When the
world view lands, forward/back will MOVE via the
cycle-346 dispatch adapter.

## Stale stick

This leg adds no joystick state and no style-change call
site. The cycle-347 pad model (`MacWorldMovementPadModel`)
already observes the cycle-338 store and resets joystick
state to NEUTRAL on EVERY movement-style change from any
path; a layout-pack change is not a movement-style change
and does not alter the stick's meaning, so no new reset
call site is needed. The shells take no style input and
mount no pad.

## V-910.1 — not regressed

The LCARS chat-bar inputShape 20/10/20/10 and feed shape
16/8/8/8 live in `MacNavChromeGeometry.swift`
(`chatBarInputShape` / `chatBarFeedShape`), untouched by
this leg; vectors Part D re-asserts both values still hold.

## Base gaps

None new (pure theme/UI dressing + reconciliations;
base-seed untouched, head `f251ca87`). The pre-existing
presence gap stands: base has no `presenceConfig` /
`setPresence` — the shells take presence as an init
parameter from the local macOS store, never from base
(D-C353-2 / D-C352-4 pattern).

## Verification

- Android source re-verified from SHA-matched `a60b1d1c`
  blobs (line pins in the spec §1–§2).
- Independent Python re-implementation
  (`hidden_files/c353/c353-vectors.py`, log
  `hidden_files/c353/c353-vectors.log`) — **172/172 PASS**
  (Part A ~109 Android numbers re-parsed from the Kotlin
  blobs: blob SHAs, numstat, overlay / Pip-Boy /
  Stargate / Liquid / M3 geometry, Root dispatch + CRT
  chain, Theme/Prefs defaults, surface-slot proof,
  PeopleScreens CRT reads, MoreScreens surfaces,
  consumption verdicts; Part B structure ~20: 12
  types present, dispatch 4 cases + default, overlay
  exactly one definition, preview-card use intact,
  proper-scanner balance on all four Swift files;
  Part C pbxproj ~10: IDs `…164` in all four places,
  259 Sources entries / 258 unique IDs, sole duplicate
  the pre-existing `…12E` collision, 0 missing fileRef;
  Part D scope negatives + V-910.1 + neighbours ~20).
  One script bug caught by running it (a nested-call
  paren miscount on the Root-arms check) — fixed in the
  script; staged code unchanged by the script fix. The
  first script draft lived in `/tmp` and vanished between
  exec calls — the script now lives in `hidden_files/c353/`
  with the rest of the evidence.
- `vectors.py` `swift_balance` on the new + edited Swift
  files (module import): `([], 0)` on all four.
- pbxproj referential validation: new IDs `…164`
  present in all four places; 259 buildfiles, 0 missing
  fileRef; 259 Sources entries, 258 unique IDs (the one
  duplicate Sources entry is the pre-existing `…12E`
  collision, also at HEAD); the `…12E` collision
  untouched (10 occurrences).
- Base-seed untouched (U-67 in flight). No WORK-QUEUE
  claim. No iOS code. Shared Apple STATE.md NOT edited
  (per brief).
- No Xcode compile — Apple proof pending. No Swift test
  file (no test target exists — established precedent).
- Disk 55 GB free at start — AT the floor (source-only,
  no downloads). Disk at end: 55 GB — unchanged.
- Memory ~694 MB available at leg start — no builds
  attempted.
- Lock: no Apple loop session in flight at leg start
  (sessions 917/918 complete); this leg works in
  mac-seed, a separate repo/tree; STATE.md not edited.
- Push: remote head re-read fresh immediately before
  pushing (`c6ebfa479f89f972058ccac6066c53bac5193e48`);
  its tree `4ed2c4175f79cef7b9f793e33d39069cb5c7446e` ==
  local HEAD tree — sync gate holds. Pushed via
  `push/api_push_linkpoint_mac.py` +
  `patch_ref_linkpoint_mac.py` (literal shas, no
  substitution, no chaining). Remote commit
  `54df3d37b3acd4ef570fbe1fe52a2e0f796bb867` (tree verified == local target
  tree). Record-fill commit below is the second push of
  this leg.
