# Mirror cycle 608 — macOS leg

Target: newest Apple landing `3654c92f..7cb45eae` in
Kaleaon/Linkpoint-Apple — one commit, `7cb45eae`
"Fix SwiftPM test-compile errors": `bindSession`
gains `agentId: UUID()` at two test sites and
`Transferable.exported(as:)` is availability-guarded
(2 test files, +6/-4). Non-substantive, nothing to
mirror. Fallback taken: Apple PR #187 daily-driver
localization ratchet (iOS origin, merge `b55a251c`,
head `6b287404`, 17f +9747/-1478; Windows c607
`bc78b0c1` local). Prior macOS catalog/coverage/
call-sites/restore/locale-catalog/localized-context
(457A/486/572/586) credited, not re-landed.

## Landed (macOS parameters)

- `Linkpoint/MacDailyDriverLocalization608.swift` —
  13-surface daily-driver registry (local chat,
  messages, friends, inventory, outfits, voice mixer,
  minimap, world map, grid search, design-pack shells,
  docked session window, app shell + menu bar, login),
  each exactly once, >=1 localized call, zero
  hardcoded, zero unscoped lookups; empty registry
  fails. Per-surface and total coverage in permille,
  hardcoded offenders uncapped and sorted, ratchet
  (hardcoded may only fall, coverage >=950 permille
  and never below previous, 0/0 never passes).
  Swift source scan over UI constructs (Text/Button/
  Label/Toggle/Picker/TextField/Menu/CommandMenu/
  Section/.navigationTitle/.help/.accessibilityLabel
  etc., incl. verbatim:) with comment stripping that
  respects ordinary/multiline/raw strings, markers
  inside literals never counted, unscoped
  `NSLocalizedString` (no table/bundle in the call)
  banned. Catalog parity: dotted duplicate-free keys,
  every referenced key registered, non-empty en/fr/ja
  plus extra locales, placeholder parity for ordinary
  keys, full CLDR plural categories (fr many/one/
  other, ja other) with count placeholder in every
  form. Locale resolution exact -> parent -> en,
  never the key; ar/he/fa/ur RTL.
- `Linkpoint/MacDailyDriverLocalization608TestVectors.swift`
  — golden checks for every rule above.
- pbxproj registration (ids 382/383), additions only.

macOS parameters, distinct from iOS — translation,
never a copy: mouse + keyboard, menu bar, multi-window
resizable desktop, macOS sandbox. Surfaces carry a
window kind (main/auxiliary/Settings/menu-bar/login);
the app-global menu bar follows the key window's
locale, login uses the system locale pre-auth (not an
account locale), auxiliary windows keep their own
locale context while not key, and the catalog bundle
is read-only — locale packs write only to the app
container. Policy only; no call-site rewiring faked.

## Defects not copied

Claimed-but-unmigrated views (LocalChat/Friends
claimed in #187, absent from its diff — here named by
`claimedButUnmigrated`); 16-vs-14-vs-11 guarded-view
counts (registry is exactly 13, missing/duplicates
named); markers counted inside string literals;
raw/multiline strings breaking comment stripping;
scan missing literal forms (verbatim: included);
parity only for extractor-visible keys (all referenced
keys checked); plural test over/under-constraining;
no placeholder parity for ordinary keys; capped
offender sampling.

## Verification

UNVERIFIED-ON-APPLE: no Xcode on this VM. Swift
balance via fixed Apple `vectors.py` import
(`swift_balance` ([],0) both files), Python replica
of the policy logic, pbxproj diff vs remote head
additions-only. Disk 43 GB, below the 55 GB floor —
source-only, no downloads.

## Gaps / catch-up

- G-608-mac-1: live call-site rewiring of the 13
  surfaces behind this contract + guardrail in CI.
- G-608-mac-2: Xcode compile + vector run on
  macosArm64/macosX64.
