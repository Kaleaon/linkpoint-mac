# Mirror cycle 486 (macOS): localization restore + guardrail expansion

Android PR #223 "Restore localized UI strings and expand
localization unit test guardrail" (merge
`47ac9a4cd8fc40869419410c1b33a12edc70d389`, feature head
`0b3f86ed7a0e4e0420a8c0c20b716e82e4ad4709`, base
`8741f096f50939599249590c0d18e82c3193a3e1`; final diff 6 files:
InfoScreens.kt 1/1, ObjectBuySheet.kt +46/-16, UpdateGate.kt
+23/-25, strings_commerce.xml +21, strings_shell.xml +20,
UiLocalizationCoverageTest.kt +175/-15), read exactly via the
PR files API.

## Semantics (exact)

- Object purchase copy extracted to `commerce_object_buy_*`:
  close-preview contentDescription, contents
  loading/unavailable/plural-count (`one`/`other`), empty-
  contents pair (saleType 3 vs other), delivery trio (1 original
  / 3 contents into named folder with Purchased Contents
  fallback / else Received Items), cancel, processing, confirm
  (`%1$s`), purchased (`%1$s`/`%2$s`), insufficient-short
  (`L$%1$d`/`L$%2$d`), disconnected, failed. Numbered positional
  specifiers throughout; feedback via `resources.getString`.
- Self-update copy extracted to `shell_update_*`: available /
  downloading (`%1$d%%`, indeterminate) / install-permission /
  failed dialogs + Settings row (check / checking / up-to-date).
- Landmark-teleport confirm repointed
  `commerce_grid_search_teleport` -> `social_info_teleport`.
- Guardrail: coverage scan widened `viewer/ui` -> whole
  `viewer` tree, >= 95% floor (body: 97.89% = 881/900); zero
  non-exempt hardcoded `Text` literals on InfoScreens /
  GridSplashPanel / ObjectBuySheet / UpdateGate; `<= 488`
  ratchet on hardcoded literals in ThemedSwitchRow/RadioRow/
  SectionTitle/HudChip, `contentDescription`, `showSnackbar`
  via new extractCallArgs/splitTopLevelArgs.

## Credited / genuine gap

457A `MacLocalizationPolicy` + 458 `MacLocalizationCallSites`
(PR #115) already carry the catalog, 95% floor, plurals and
99.94% coverage — not duplicated. The real mac gap: buy sheet
and update gate landed after the 458 extraction, so their
SwiftUI literals were absent from the catalog and their
helper-returned strings reach `Text(String)` verbatim.

## Landed (macOS translation, not a copy)

- `Linkpoint/MacLocalizationRestorePolicy486.swift` — pinned
  restored set (10 literal + 19 dot keys + contents-count
  plural), entry guardrail (duplicates / unnumbered specifiers /
  argument mismatch), contents-state, delivery, confirm/feedback
  key policy, update-surface titles/buttons/dismissibility
  (macOS: Open Installer / Show in Finder, no Android
  install-permission copy), whole-tree coverage scope,
  zero-hardcoded surfaces, ratchet kinds + monotonic-ceiling
  verdict, extractCallArgs/splitTopLevelArgs scanner,
  hardcoded-offender check. Desktop parameters: menu bar,
  multi-window alerts, Settings pane (Cmd-,), .help tooltips,
  accessibilityLabel/Hint, CommandMenu, status messages.
- `Linkpoint/Localizable.xcstrings` — 1,858 -> 1,887 keys
  (29 added: 9 literal keys wiring existing SwiftUI sites with
  no code change, 19 dot keys, 1 plural variation; the
  downloading-progress literal was already catalogued). en
  source; fr/ja owed, English fallback never blank.
- `Linkpoint/MacLocalizationRestorePolicy486TestVectors.swift`
  — 12 pinned vector groups. pbxproj IDs 252/253.
- UNVERIFIED-ON-APPLE (no Xcode); swift_balance `([],0)` x2 via
  vectors.py import form; python mirror PASS incl. real-surface
  scan: MacObjectBuySheet + MacUpdateGateView now have zero
  uncatalogued plain literals.

## Defects recorded, not copied

1. PR body describes InfoScreens/GridSplashPanel restores that
   are absent from the final diff (already landed elsewhere);
   only the teleport key repoint remains. Body is stale.
2. Contents header: count wins over a contents error, hiding it
   behind a stale list. Mac: error wins.
3. `commerce_object_buy_cancel` duplicates the shared Cancel
   key. Mac: one shared "Cancel".
4. Feedback strings via `LocalContext.resources.getString` in
   composition — not locale-reactive. Mac: String(localized:)
   dot keys at the host seam.
5. Coverage numerator counts every stringResource call while
   the denominator only adds hardcoded `Text` literals —
   repeated keys inflate it; non-Text surfaces needed the
   separate ratchet. Mac pins kinds explicitly.
6. Ratchet ceiling 488 is a snapshot, not a derivation, and
   only first/named title/summary/label/message args count.
   Mac: ceiling may only move down; kinds pinned.
7. extractCallArgs ignores comments and triple-quoted strings.
   Mac scanner skips both.
8. Plural one/other is the English floor only; other locales
   need their CLDR categories in the catalog (fr/ja owed).

## Catch-up

Host wiring: MacObjectBuySheetLogic helpers + update-gate
concatenated messages adopt the dot keys via String(localized:);
fr/ja translations for the 29 new keys; measured ratchet
count/ceiling from a whole-tree host scan; Xcode vector run.
Base: restored key set is a shared-core candidate (U-67).

Remote: e7050df1e9dbc13b736ccb6bddbba3ca8502c83d, tree fb0cc6c373123b352bb8d16e4020d63563d41bcb (verified equal local/remote, parent 0e83cfac, 5 files).
