# Mirror cycle 24 — macOS: U-63 i18n (English / French / Japanese UI)

**Date:** 2026-12-01 ~04:25–04:50 CST
**Target:** U-63 i18n (design §14), mirroring the core landing in
linkpoint-base remote main `b72d1104` (local base-seed `821856c`,
record `765ee1ff`).
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Shared-core result

NO base work — U-63 is LANDED in the base (core side). base-seed
NOT touched (U-64 in flight there, tree dirty, flag-blocked). No
WORK-QUEUE claim (U-63's queue item is LANDED). Base-seed tracked
files verified unmodified by this cycle (vectors D10).

## Lock

Apple session 363 COMPLETE 04:18 CST (U-47 survey, design-only) —
clear. Shared Apple STATE.md NOT edited (the iOS subagent owns
that edit this cycle); this note is the macOS cycle record.

## What landed

- `Linkpoint/Localizable.xcstrings` (new, generated — never
  hand-transcribed): the full 346-key inventory in en/fr/ja from
  the U-63 core (`StringKeys.kt` + `StringsTable.kt`, fr/ja
  consumed verbatim, D63.5) + 8 `macos.language.*` supplement keys
  (en-only) for the Language pane's own chrome; `sourceLanguage`
  en, 354 keys total. Generator:
  `hidden_files/test-vectors/cycle24-macos-u63-generate-xcstrings.py`
  (Apple goal) — asserts 346 keys × en/fr/ja + `{var}` parity
  before writing.
- `Linkpoint/LanguageSettings.swift` (new, framework-free):
  `MacLanguagePreference` (byte-identical serialize/parse vs the
  core), `MacLanguageResolver` (the ladder mirror: normalize /
  mapRegional / resolve / gridCode / nativeName), `macSystemLanguage()`
  (same source as the core's Apple actual),
  `MacLanguagePreferenceStore` (per-account file
  `Language/<account>/language-preference.txt`, D56.5, plus
  `syncFromSessionText` so the core-set purge flag survives
  relogin), `macLocalizedString` (the shell's `t()` seam),
  `MacLanguageAdapter` (once-per-login push seam: notPushed /
  staged / pushed), `LanguageSettingsView` (Settings LANGUAGE
  pane, seventh tab: radio-group picker — System language + en /
  fr / ja native names — keyboard-first Tab order with
  Return/Escape, public-to-scripts toggle, resolved-language
  preview, purge-pending section with its honest line, reset
  button). All labels come from the catalogue.
- `Linkpoint/LanguageSessionAdapter.swift` (new, framework-
  touching): `LinkpointBaseLanguageAdapter` — `applyPreference`
  → `session.updateLanguagePreference` (the core launches the
  `updateAgentLanguage` POST itself), `loadStoredPreference`,
  `currentPreference`, `resolvedLanguage`, `preferenceText`,
  `purgePending`, `markPurged` — with the FIRST XCODE BUILD
  banner listing every export spelling to confirm. The shell
  NEVER calls `updateAgentLanguage()` directly (suspend; core-
  launched from `updateLanguagePreference` + `startCaps`).
- `Linkpoint/LinkpointApp.swift`: store + adapter at app level,
  account follows the login, LANGUAGE tab wired (seventh).
- `Linkpoint.xcodeproj/project.pbxproj`: both Swift files in
  Sources, catalogue in Resources, `knownRegions` gains fr + ja.
  New ids `...30`–`...35`, above the verified section maxima,
  zero prior occurrences.
- `docs/I18N-MACOS.md`: the macOS landing doc, including the
  EXT-8308 purge rule (no inventory-name cache yet — the flag
  stays set until the cache lands, `markPurged` stays uncalled).

## What was NOT built (by design)

- No live session attach yet: no live `ViewerSession` exists in
  the shell (cycle 1 standing fact) — the adapter is constructed
  by the session cycle when one exists. Until then the push is
  STAGED and the preference persists only.
- No `updateAgentLanguage` POST from the shell (core-owned). No
  live login leg, no live language leg (Joe-gated).
- No re-translation of fr/ja (D63.5 stands); no German catalogue;
  no appearance-parameter names; no EventQueue error strings.
- No per-shell catalogue beyond this one file. No iOS code. No
  base-seed, design, or Linkpoint-Apple writes. No §12 open item
  decided.

## Verification

- Test vectors: `hidden_files/test-vectors/cycle24-macos-u63-vectors.py`
  (Apple goal) — catalogue cross-checks against the base files
  (346 keys × en/fr/ja byte-equal, `{var}` parity), resolver
  ladder cases mirrored from `LanguageResolverTest` (48 checks),
  preference round-trip cases mirrored from
  `LanguagePreferenceTest` (13 checks), pane/adapter honesty
  checks, pbxproj Resources/knownRegions checks, base-seed
  untouched, OpenSim liveness: **137/137 PASS**. Two harness
  fixes in-session (comment-line stripping for the purge check,
  comment-marker stripping for the collapsed-phrase check) and
  one real consistency fix (the tab title now goes through
  `macLocalizedString` like the pane labels, instead of a direct
  `String(localized:)` call).
- Balance + pbxproj: `hidden_files/test-vectors/cycle24-macos-check.py`
  — proper mode-stack scanner over all 43 Swift files, **0
  errors**; pbxproj **108 definitions / 108 unique ids, 0
  duplicated, 0 dangling references**; 86 Sources entries, every
  file on disk has a Sources entry and vice versa.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening) — liveness check only. No live login leg
  (Joe-gated). No live language leg claimed.
- No Xcode compile here — Apple proof pending.

## Push

- Local commit: "Mirror cycle 24: U-63 i18n — English / French /
  Japanese UI (macOS)" (`fc04ea9`, tree `f974f10d`).
- Remote head re-read into a variable immediately before pushing:
  `f027d7034085a0035adbf65ef5cf4f9bcd4ba062` (main), tree
  `534e36e3` == local parent tree — no clobber.
- Pushed via PAT + Git Database API
  (`api_push_linkpoint_mac.py` — the per-repo pusher; the brief's
  `api_push_generic.py` name does not exist in the push dir):
  6 blobs, remote tree `f974f10d` == local tree, remote commit
  `cbe89b28`; ref PATCHed after the expected 422 (PATCH status
  200).
- Remote main re-verified after: head `cbe89b28`, tree `f974f10d`
  == local, parent `f027d703` correct.
- Record commit (this note's sha lines) pushed the same way:
  remote head `7161aeec53a703c64c3ef5721f0b44fa8a61b1b3`, tree
  `33a10ccd` == local. Gate note for the 20-min loop:
  remote head is now `7161aeec` (re-created commit; local HEAD
  `e278381` has the same tree) — next session must re-read remote
  head before any push, per the push-race rule.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the Settings pane + app-level wiring
  are structurally valid by the checks above, but Xcode itself
  has not loaded them. First Xcode build must confirm: the
  `LinkpointBase` module name, the `LanguagePreference`
  data-class init spelling, the six session verbs, the
  `StateFlow.value` read, and that `Localizable.xcstrings`
  resolves through `String(localized:)` for fr/ja at runtime.
  Apple-side status UNVERIFIED-ON-APPLE.
- No live session attach, no live `updateAgentLanguage` POST
  observation (needs a grid that offers the cap — OpenSim
  0.9.3.0 does not — plus a live login, Joe-gated).
- The inventory-name cache purge action (lands with the cache).

## Notes

- Base-seed untouched (U-64 in flight, flag-blocked) — read-only
  reference only. No WORK-QUEUE edit (U-63's queue item is
  LANDED).
- Disk: 54 GB free at start and end (BELOW the 55 GB floor; no
  downloads — source-only work, ~180 KB catalogue).
- Drift found: none in the macOS tree this cycle. One generator
  note: the core inventory is 346 keys — the first generator run
  reported 345 because its const-name regex missed
  `SCREEN_WORLD3D` (a digit in the name); fixed to `[A-Z0-9_]+`,
  and the vectors now assert the count against the core files.
- Catch-up: none for macOS this cycle — the U-63 piece landed.
  Next mirror target: whatever cycle 25 picks (spot shadows per
  the coordinator's note, or the next newest landing).
