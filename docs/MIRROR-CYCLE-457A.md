# Mirror cycle 457A (macOS) — localization catalog / coverage / plurals policy

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. Sub-chunk A only; call-site rewiring is 457B.

## Target

Android PR #115, feature `188999315f0a0a76770556d2035a2c4719290bd8`
(merge e3216501), read exactly via PAT (GH_LIMIT=1000000):
five domain catalogs — strings_shell 226, strings_world 154+4
plurals, strings_settings 159, strings_social 157+3 plurals,
strings_commerce 58+1 plural (754 strings + 8 plurals = 762
entries); `UiLocalizationCoverageTest` guardrail (>=95% localized,
exempt technical tokens/units, duplicate-free, numbered positional
`%1$s`/`%1$d` only, every plurals entry defines one+other);
debug pseudo-locales (`isPseudoLocalesEnabled = true`, en-rXA).

## macOS audit (remote head 9f304172 = local record)

Existing i18n credited: `LanguageSettings.swift` (preference,
`MacLanguageResolver` en/fr/ja ladder, per-account persistence,
Settings LANGUAGE pane, `macLocalizedString`) over
`Localizable.xcstrings` (357 keys = 346 core en/fr/ja + 11 macos.*
en-only; zero plural variations). No coverage guardrail, no
plural/format policy, no pseudo-locale on mac before this chunk.

## Fix

- `MacLocalizationPolicy.swift` (new): domain inventory pinned to
  PR #115 counts; the 8 plurals verbatim except "tap play" ->
  "click play" (macOS mouse parameters, never a copy); quantity
  rule (one iff count == 1); positional-format validation +
  substitution (`%%` escape, missing arg stays visible); fallback
  exact -> parent -> English -> key itself; deterministic en-XA
  pseudo-localization (specifiers untouched); >=95% coverage
  guardrail with Android's exempt token/unit lists; duplicate-id
  and plural-issue checks.
- `MacLocalizationPolicyTestVectors.swift` (new):
  `pinnedVectors457A()`, 24 vectors. pbxproj IDs …204/…205
  (verified free; …202/…203 were cycle 456); next …206.
  Audit: 305 Swift = 305 buildFiles.

## Verification

- Python mirror of inventory/coverage math: PASS.
- `swift_balance` (vectors.py import) `([], 0)` x2.
- No live-socket tests; no protocol behaviour invented.

## Gaps

- G-457A-1: 457B call-sites — import the 762-entry catalog into
  Localizable.xcstrings (fr/ja translations owed; en first) and
  rewire macOS `Text("…")` literals through the catalog until the
  >=95% guardrail passes on the real tree; wire pseudo-locale QA
  into the Debug configuration.
- G-457A-2: first Xcode run must execute `pinnedVectors457A()` —
  Apple proof pending.

Remote: 484c9b39d541f3e40bd6299e9bf7b8fb19f4b8a2, tree f25a7164cc56b045a8b3ac8ff32d1f9ab517fff2 (verified equal local/remote, parent 9f304172, 4 files read back). Vectors 24 python-mirror PASS; swift_balance ([],0) x2. Apple proof pending — UNVERIFIED-ON-APPLE.
