# Mirror cycle 458 / 457B (macOS) — localization call-site migration

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. Builds on 457A MacLocalizationPolicy
(remote 484c9b39, record 499610bf).

## Target

Android PR #115 sub-chunk B: rewire macOS call sites through
the catalog until the >=95% coverage guardrail passes on the
real tree. macOS parameters (menu bar, multi-window, Settings,
mouse + keyboard), String(localized:)/xcstrings — a
translation, never an iOS copy.

## Scan (457A guardrail analogue)

Exempt technical tokens/units excluded; *TestVectors.swift and
MacLocalizationPolicy.swift excluded as non-UI. 1,817 call
sites: Text 563, .help 445, Button 342, Section 112, Toggle
91, TextField 86, accessibilityLabel 70, Picker 54,
accessibilityHint 21, navigationTitle 14, CommandMenu 12,
Label 5, SecureField 2. Non-exempt literal sites 1,741;
exempt 75; macLocalizedString key calls 11. Coverage before:
11/1,752 = 0.63%.

## Fix

- `Localizable.xcstrings`: 357 -> 1,858 keys. 1,493 unique
  extracted en source keys (170 interpolated as %@ format
  keys, literal % as %%) + the 8 PR #115 plurals as en plural
  variations (one/other, %lld, "click play" mac wording).
  SwiftUI literals are LocalizedStringKey lookups, so
  extraction wires Text/Button/Toggle/Picker/Section/
  TextField/SecureField/Label/CommandMenu/.help/
  .navigationTitle/.accessibilityLabel/.accessibilityHint
  without rewriting 305 files; missing fr/ja falls back to
  English, never blank. Coverage after: 1,752/1,753 = 99.94%
  (>= 95% floor). The 1 remaining hardcoded site is a
  deliberately escaped interpolation in a .help string,
  counted, not extracted as a broken key.
- `MacLocalizationCallSites.swift` (new): pinned scan
  manifest, menu-bar titles (11; MCP exempt), coverage math
  via MacLocalizationPolicy, String(localized:) wrapper for
  non-SwiftUI menu/keyboard surfaces, plural(key:count:)
  over 457A pinned entries, pseudo-locale QA helper.
- `MacLocalizationCallSitesTestVectors.swift` (new):
  `pinnedVectors458()`, 17 vectors. pbxproj IDs …206/…207
  (verified free; next …208).

## Gaps

- G-458-1: fr/ja translations for the 1,493 extracted keys
  and 8 plurals are owed (en source only this chunk);
  long .help prose extracts as full-sentence keys and may
  want dot-key shortening during translation.
- G-458-2: first Xcode run must execute pinnedVectors458()
  and confirm catalog extraction matches Xcode's own —
  Apple proof pending.

Remote: c59deec37a244ffc2d8220f305c5f670ea925a8f, tree d7aa4193b62172849f5e24bc75060710093949ac (verified equal local/remote, parent 499610bf, 5 files). Vectors 17 python-mirror PASS; swift_balance ([],0) x2; 307 Swift = 307 buildFiles. Apple proof pending — UNVERIFIED-ON-APPLE.
