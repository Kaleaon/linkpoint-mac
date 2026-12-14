# Mirror cycle 574 (macOS)

Origin: Linkpoint-Apple `1eaece17a0f908d160c6c0f10b1f3e5c22431b08`
(parent `8fd942da`, tree `20b682f8ca2397e17211677815c95c0be535891a`,
5 files +89/-4, read via PAT API): SwiftPM runtime test-layer fix —
(1) both `extractTypedKeyMap` copies ignored
`extension LocalizedStrings.Shell {`, recording zero `Shell.*`
typed keys; (2) visionOS fallback hardcoded
"Linkpoint Spatial World" / "Return to Window", now catalog keys
`shell_xr_spatial_world` / `shell_xr_return_to_window` (en/fr/ja)
resolved with the environment locale injected into the
ImmersiveSpace; (3) binaural head-quaternion inverse expectation
-1 corrected to +1.

macOS gap at `0581b9a3`: no `shell_xr_*` catalog keys, no
extension-aware typed-key audit, and `MacBinauralHrtf559` vectors
covered the inverse rotation at identity only.

Landed (linkpoint-mac only):

- `MacShellKeyAudit574.swift` — pure extension-aware typed-key
  extraction (nested enums + `extension <Root>.<Path>`, brace-depth
  pop, duplicates reported with first value kept), required-key
  catalog audit, `MacSpatialFallback574` descriptor (catalog keys
  only, resolve via `macLocalizedString` at the call site,
  per-window state, non-modal resizable window, View-menu
  Cmd-Opt-W return, Escape never closes the app window), and
  `MacBinauralSign574` pinning front -> +x under the inverse
  head turn against the existing 559 implementation.
- `MacShellKeyAudit574TestVectors.swift` — self-check vectors.
- `Localizable.xcstrings` — `shell_xr_return_to_window` +
  `shell_xr_spatial_world` in en/fr/ja (1887 -> 1889 keys).
- `project.pbxproj` — build refs 312/313.

Translation notes: macOS has no ImmersiveSpace; the fallback is a
desktop window + menu bar, never an iOS copy. Defects not copied:
extension-blind extraction, hardcoded fallback literals, wrong-sign
inverse expectation, locale not propagated to the fallback.

Verification: swift_balance `([], 0)` x2 via vectors.py import;
python replica of the parser PASS (extension, nested, duplicate,
stray-after-close cases); binaural replica (1, ~0, 0); catalog JSON
re-parsed, +2 keys, all locales non-empty. No Xcode:
UNVERIFIED-ON-APPLE.

Catch-up: G-574-mac-1 live wiring (fallback window scene + View
menu item + locale re-render), G-574-mac-2 Xcode/Appetize verdict.
Still owed, not folded in: #540 remainder, #487.
