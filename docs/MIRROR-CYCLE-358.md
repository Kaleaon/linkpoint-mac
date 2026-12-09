# Mirror cycle 358 (macOS) — Login headers + form containers + CRT mount

Target: the last unmirrored `a60b1d1c` remainder — the
`LoginScreen.kt` NavChrome login headers (+87) + form
containers (+60) + CRT overlay mount (+3) from Android
commit `a60b1d1ce7477f1946cd67cc0c63a1fc678f0500`
("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106), parent
`cea65f1af32c09f2a428309244150adcc2b96224`.

Remote macOS sha: `9108c1ac1a18122337264b398c50986d4f505f2b`
(local twin `fd95fa8fec8aca5ecee60a7d2f66b208d1448ba7`;
remote head verified fresh after the PATCH — tree
`dacdf66c4803b3e6cbb5f8a0f5cd790e7532428d` == local
target tree, parent
`804acc2709c0ff47dea24de853a4b0452373f6c6`).

## Android source (verified this cycle, not trusted from the brief)

- `LoginScreen.kt` at pinned rev `a60b1d1c`, blob
  `1c75ea8fae77a5dd0171a593657753d2eeff7c86`
  (56,521 B, 1,219 lines — SHA recomputed locally from
  the pinned rev, not the brief's 8-char prefix);
  parent rev `cea65f1a…` has 1,014 lines; the diff is
  +205/−0, all additions.
- Header `when (layout.navChrome)` at new `:275`:
  PIP_BOY "[ LINKPOINT OS // SIGN IN ]" + "CRT:ON" /
  "CRT:OFF" badge + 1.5 dp divider, primary alpha 0.72;
  STARGATE_COMMAND 7-chevron row (centre 6 dp, others
  4 dp; primary at idx 0/3/6, secondary alpha 0.55) +
  "SGC DIALING CONSOLE // GRID LINK"; LIQUID_GLASS
  999 dp pill, primaryContainer alpha 0.52, 1 dp border
  onSurface alpha 0.18, "Liquid Glass · Grid Access";
  M3_EXPRESSIVE 999 dp pill, primaryContainer,
  "EXPRESSIVE VIEWER". The 8 legacy chromes keep their
  existing header (`else -> Unit`).
- Container `when (layout.navChrome)` at new `:819`,
  wrapping `formContent`: PIP_BOY 3 dp / 1.5 dp border
  primary alpha 0.78 / padding 20 dp; STARGATE_COMMAND
  4 dp / 1.5 dp alpha 0.60 / 20 dp; LIQUID_GLASS 28 dp /
  1 dp border onSurface alpha 0.22 / padding 22 dp;
  M3_EXPRESSIVE 24 dp / 1 dp border outlineVariant
  alpha 0.75 / padding 22 dp. Inner spacing 12 dp.
  (A third `Modifier.padding(20.dp)` at `:912` is the
  pre-existing legacy `else`-arm surface, not a new
  pack.)
- CRT mount at new `:1086`: `if (layout.navChrome ==
  NavChrome.PIP_BOY) CrtScanlineOverlay(enabled =
  crtEnabled)` — Pip-Boy ONLY, `crtEnabled` from
  `LocalCrtEffectsEnabled` (`:96`, import `:49`).

## Files

- `Linkpoint/LoginView.swift` (only code file touched):
  `MacLoginPackHeader` (new) — the 4-arm header switch
  with verbatim strings, the 7-chevron row, the two
  999 pt pills; `hasHeader(for:)` true only for the 4
  new packs, so legacy chromes render no new Section
  and their header is unchanged. `MacLoginFormContainer`
  (new) — the 4-arm container switch (radii 3/4/28/24,
  borders 1.5/1.5/1/1, alphas 0.78/0.60/0.22/0.75,
  padding 20/20/22/22), wrapping the form column
  INSIDE the 480 pt cap; legacy chromes pass the
  content through untouched. The header mounts as the
  first Section of the form, above LOGIN · 4010; the
  CRT overlay mounts in a ZStack over the login window,
  gated on `navChrome == .pipBoy &&
  crtEffectsEnabled`, using the canonical
  `MacCrtScanlineOverlay` (D-C353-2) — no second
  overlay definition. No new file, no pbxproj change.
- `docs/MIRROR-CYCLE-358.md` (this file).

## Decisions (D-C358-*)

- D-C358-1 Token mapping is the established one
  (`MacDesignPackShells.swift:45-46`,
  `MacMoreHub.swift:72-77`): `surfaceContainerLow` →
  `surfaceLow`, `onSurface` → `ink`,
  `onSurfaceVariant` → `ink2`, `surface` → `surface`.
  The container fills are `background` (Pip-Boy),
  `surfaceLow` (Stargate, M3), `surface` at 0.86
  (Liquid Glass).
- D-C358-2 The header sits ABOVE the LOGIN · 4010
  title, matching Android (pack header above the logo
  lockup + brand header). The title itself is
  untouched; legacy chromes get no new section.
- D-C358-3 The 12 pt inner spacing is the grouped
  Form's own section spacing — SwiftUI Form has no
  spacing parameter, and Android's 12 dp Column
  spacing is the same section-to-section rhythm. No
  spacing is invented or claimed.
- D-C358-4 The container's background + border wrap
  the grouped Form column. First-Xcode-build visual
  pin (O-THEME-1 class): whether the grouped Form's
  section backgrounds show through the container fill
  as intended on macOS.
- D-C358-5 NOT in scope, untouched: login button, MFA
  flow, checkboxes, footer, error handling. The
  50-line saved-accounts chip row is cycle 341 (done)
  and is not re-touched here. No behaviour change.

## Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only
turning. This leg changes NO forward/back behaviour on
macOS: it adds a login header, a login form container,
and a CRT overlay mount. There is no live forward/back
path on macOS today (no viewport, no dispatch loop, no
prior `setMovement` call site), and none is added.
When the world view lands, forward/back will MOVE via
the cycle-346 dispatch adapter.

## Stale stick

This leg adds no joystick state and no style-change
call site, so no new reset is owed. The cycle-347 pad
model (`MacWorldMovementPadModel`) already resets
joystick state to NEUTRAL on EVERY movement-style
change from any path. No `MacWorldMovementPadModel`
code is touched.

## V-910.1 — not touched

The LCARS chat-bar inputShape 20/10/20/10 and feed
shape 16/8/8/8 live in `MacNavChromeGeometry.swift`,
untouched by this leg; no geometry file is in the
diff.

## Base gaps

None new (pure login UI; base-seed untouched — U-67
still in flight there). No WORK-QUEUE claim. No iOS
code. No live-socket tests; OpenSim answers on
`http://127.0.0.1:9000/` (HTTP 404 = grid listening).

## Verification

- Android source re-verified from the SHA-matched
  `a60b1d1c` blob (line pins above).
- Inline vector checks (no new script file, per the
  fixed-scripts rule) — **44/44 PASS** (Part A
  Android pins: blob SHA/size/lines, header/container/
  CRT line numbers, all 6 strings, divider, chevrons,
  radii, borders, paddings; Part B macOS code: all 6
  strings verbatim, divider/chevron/pill numbers,
  container radii/borders/paddings/fills, `hasHeader`
  4-packs-only, container default pass-through, CRT
  gate, header-first ordering, container-inside-cap;
  Part C scope negatives: diff touches
  `LoginView.swift` only, no `setMovement` / pad /
  geometry / MFA / checkbox / footer lines).
- `vectors.py` `swift_balance` (fixed helper, module
  import) on ALL 262 Swift files in `Linkpoint/`:
  balanced, 0 errors.
- pbxproj: no new file, no pbxproj change; the
  pre-existing `…12E` collision untouched.
- No Xcode compile — Apple proof pending. No Swift
  test file (no test target exists — established
  precedent).
- Disk 56 GB free at start — above the 55 GB floor
  (source-only, no downloads).
- Lock: Apple session 929 COMPLETE ~08:57 CST — no
  loop session in flight at leg start; shared Apple
  STATE.md edited by this leg.
- Push: remote head re-read fresh immediately before
  pushing (`804acc2709c0ff47dea24de853a4b0452373f6c6`);
  its tree `fb8a1b89d0e51036afc72f39039ae2ff1160a5db` ==
  local parent tree — sync gate holds. Pushed via
  `push/api_push_linkpoint_mac.py` +
  `patch_ref_linkpoint_mac.py` (literal full shas, no
  substitution, no chaining). Remote commit
  `9108c1ac1a18122337264b398c50986d4f505f2b`
  (tree verified == local target tree, parent ==
  prior remote head). Record-fill commit below is the
  second push of this leg.
