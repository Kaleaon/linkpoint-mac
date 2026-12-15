# Mirror cycle 600 (macOS)

Target: newest substantive Android landing ending
`eddd26e63f157a4f02712bd42535b6a83c792b6e`
"fix(ci): clear Publish #582 verify failures from
Dec 14 merge sweep" (parent b16983bf, 24 files
+75/-60, direct commit, unshipped — v2.0.0.582
direct-tag lookup 404). Fallback #776 not needed.

Semantics mirrored (the three production gaps; the
rest is stale test expectations and wall-clock
polling removal in Android tests):

1. AreaSearch beacon chip: `checked = isBeaconActive`
   — toggle semantics, not just active tint.
2. Radar census header: stacked header over a
   wrapping flow row (6/4 pt), replacing the
   horizontally scrolling chip row.
3. Script-dialog text box: explicit over-limit
   error message on the field.
4. Unused `inventory_library_read_only_badge`
   string removed from all 11 Android locales.

macOS translation (own repo, own parameters —
mouse/keyboard, multi-window, menu bar; never iOS):

- `MacPublishGate600` + test vectors: beacon
  checked/VoiceOver/menu-checkmark contract, chip
  flow-wrap layout (never horizontal scroll, order
  preserved for Tab/VoiceOver), single-surface
  over-limit message with localization key,
  unused-catalog-key guard, deterministic-wait rule.
- Live wiring: `ScriptDialogSheetView` now shows
  the policy's over-limit message once, in red,
  with an accessibility label, when the reply
  exceeds the UTF-8 byte cap. Previously only the
  byte count turned red.
- No beacon control or radar census view exists in
  the mac shell yet, so 1+2 are contract-only; the
  badge key was already absent from the mac catalog.

Defects not copied: Android's hardcoded English
error literal duplicated across field errorMessage
and supporting text (double announcement,
`orEmpty()` blank); here one surface, one key.

Verification: swift_balance clean on both new files
(vectors.py import), python replica of the policy
logic PASS. UNVERIFIED-ON-APPLE (no Xcode here).

Catch-up: G-600-mac-1 beacon/radar-header live
surfaces when those views land; G-600-mac-2 Xcode
compile + on-mac run; localize the over-limit key
in Localizable.xcstrings (en/fr/ja).
