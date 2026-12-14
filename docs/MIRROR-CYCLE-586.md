# Mirror cycle 586 (macOS) — locale catalog + parity gate

Android PR #649, "Complete 10 locale packs, align BCP-47
tags, and add CI translation parity gate" (head 212ed7bc,
in Android main 73d869cb). Mirrored to Kaleaon/linkpoint-mac
only; iOS shell code/settings not copied.

## Contract mirrored

- 11-language catalog: en + ar, de, es, fr, it, ja, ko,
  pt-BR, ru, zh-CN; Italian/Russian new, autonym native
  names, short codes, search keywords, Arabic RTL.
- Canonical tags pt-BR / zh-CN; legacy pt, pt_BR,
  zh-Hans, zh-Hans-CN migrate without resetting to
  English; empty = system default.
- Parity gate: string/plural key parity, placeholder
  parity (Android %1$s and Apple %1$@ spellings), CLDR
  quantities it one/many/other and ru one/few/many/other,
  1:1 directory-to-tag parity, anti-English-passthrough
  with [global] + per-locale allowlist (Android
  [values-*] sections parse and map), negative test.
- Picker search by native name, English name, code, tag,
  keywords; macOS search folds diacritics.

Android's 2,747 strings / 60 plurals per pack are the
origin audit counts, not macOS claims. macOS catalogs
beyond en/fr/ja do not exist yet: knownRegions stays
en/fr/ja/Base until they land — widening it now would be
fake parity.

## macOS parameters

zh-CN catalog tag maps to zh-Hans.lproj, pt-BR to
pt-BR.lproj; picker in Settings (Cmd-,), Return commits,
Escape cancels; language is app-wide across all windows,
announced once in the key window; AppleLanguages change
requires relaunch and the UI must say so; Arabic flips
per-window layout direction, menu bar follows system.
Sandbox: allowlist/catalog files are bundle resources,
no user-file access needed for the gate.

## Defects not copied

Android primary-language fallback relabels pt-PT as pt-BR
and zh-TW/zh-Hant as zh-CN (script swap) — here those are
explicitly unsupported. Unknown tags collapsing to
system-default — here unsupported is distinct.
Exact-string passthrough comparison — here trimmed and
case-folded, violations sorted deterministically.

## Verification / catch-up

swift_balance ([],0) on both new files via vectors.py
import; python replica of the vector logic PASS.
UNVERIFIED-ON-APPLE (no Xcode here).

- G-586-mac-1: live wiring — ship the eight missing
  catalogs (ar/de/es/it/ko/pt-BR/ru/zh-Hans) into
  Localizable.xcstrings, widen knownRegions, Settings
  picker + AppleLanguages write + relaunch notice, run
  the gate in CI over the real catalogs.
- G-586-mac-2: Xcode build + Appetize/macOS run.
