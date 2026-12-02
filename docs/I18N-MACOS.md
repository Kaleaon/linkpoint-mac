# i18n — English / French / Japanese UI (U-63) — macOS shell side

**Date:** 2026-12-01 (mirror cycle 24); re-verified + drift-fixed
2026-12-02 (mirror cycle 66 — see `docs/MIRROR-CYCLE-66.md`)
**Target:** U-63 i18n (design §14), mirroring the core landing in
linkpoint-base remote main `f251ca87` (cycle-24 pin was `b72d1104`;
local base-seed `9ab9dd4` carries byte-identical i18n blobs — only
`LocaleApple.kt` differs there, and the shell now mirrors the
remote CFLocale actual).
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — the macOS U-63 shell piece (see the cycle note
`docs/MIRROR-CYCLE-24.md` for the push shas).

## Shared-core result (read-only)

NO base work this cycle — U-63 is LANDED in the base (core side).
base-seed NOT touched (U-64 in flight there, tree dirty,
flag-blocked). No WORK-QUEUE claim (U-63's queue item is LANDED).

Core surface consumed (base `core/i18n/`, remote main `f251ca87`):

- `StringKeys.kt` — the 346-key canonical inventory (`en` source
  text). Keys are stable identifiers; shells generate their
  platform files from this list.
- `StringsTable.kt` — the fr/ja translations, hand-written
  first-pass (D63.5). Consumed VERBATIM by the catalogue generator;
  never re-translated or "fixed" here. Native-speaker review is
  owed, not this cycle's to do. Lookup falls back request →
  English → the key itself (never blank); variables are `{name}`
  placeholders with parity asserted by the core's
  `StringsTableTest`.
- `LanguagePreference.kt` — `# linkpoint-language-preference v1`,
  stored catalogue code, `"default"` = system language;
  `languageIsPublic` (what scripts read via `llGetAgentLanguage`);
  `purgeCacheOnNextStartup` (EXT-8308).
- `LanguageResolver.kt` — exact → parent → same-language region →
  English; `zh-CN` → `zh-Hans`, `zh-TW` → `zh-Hant` (scripts never
  swapped), `pt-PT` reads `pt-BR`, `no`/`nn` → `nb`, `en-AU` tries
  `en-GB` before `en`, `en-CA` selects `en`; `gridCode` is the
  first subtag. The ladder takes the available set as a parameter
  and never hardcodes three languages — German joins by being
  added, with no code change.
- `ViewerSession.kt` — `resolvedLanguage()` (:2322),
  `updateLanguagePreference()` (:2334 — sets the preference, sets
  the purge flag when the resolved language changes, launches the
  cap POST on the session scope), `loadLanguagePreference()`
  (:2344), `languagePreferenceText()` (:2351),
  `markLanguageCachePurged()` (:2354), `updateAgentLanguage()`
  (:2368 — suspend; POSTs `{language, language_is_public}` to the
  UpdateAgentLanguage cap after login / region change from
  `startCaps` (:1077) and on preference change; returns false
  when the region does not offer the cap or the POST fails; a
  failed POST is silent by design). [Correction, mirror cycle 27
  (K-LANG-3): the cycle-24 text here said "OpenSim 0.9.3.0 does
  not [offer the cap]" — STALE. The U-63 live leg proved OpenSim
  0.9.3.0 DOES offer `UpdateAgentLanguage` once requested (14
  caps; the old 13-cap baseline was a request gap). The stale
  sentence lives on in the base KDoc
  (`ViewerSession.kt:2363–2365`, the `updateAgentLanguage` KDoc
  :2358–2367 — re-verified at its current position in mirror cycle
  66, base remote main `f251ca87`); the KDoc fix is the main session's
  (base-seed write, Session 2 flag), not this shell's.]
  `languagePreference` is a public `StateFlow<LanguagePreference>`
  (:537-538).
- `LocaleApple.kt` — the Apple actual for `systemLanguage()`:
  the current locale's identifier from CoreFoundation
  (`CFLocaleCopyCurrent` + `CFLocaleGetIdentifier`, `_` normalised
  to `-`), with the KDoc's note that the Kotlin 2.4.21
  `platform.Foundation` binding exposes `NSLocale` with no usable
  members (Appetize CI, 2026-12-01) — which is why the actual
  moved off `NSLocale.preferredLanguages`. [Cycle-66 correction:
  the cycle-24 text here pinned the old `NSLocale` actual at
  `LocaleApple.kt:16`; the remote actual is CFLocale now, and the
  shell's `macSystemLanguage()` moved with it.]
  UNVERIFIED-ON-APPLE (no Xcode/macOS SDK in this sandbox).

## What landed

### 1. The String Catalog — `Linkpoint/Localizable.xcstrings`

The full 346-key inventory in en/fr/ja, generated mechanically
from the core files — never hand-transcribed — by
`hidden_files/test-vectors/cycle24-macos-u63-generate-xcstrings.py`
(Apple goal). The generator asserts exactly 346 keys with en/fr/ja
each and `{var}` parity across the three languages before writing;
it fails loudly otherwise. Re-run it to regenerate after any core
inventory change. `sourceLanguage: en`, `version: 1.0`, 357 keys
total: 346 core + 11 macOS supplement keys (cycle 27 added three:
honest lines + purge-pending; the cycle-24 "354 / 8" count is
superseded).

The eleven `macos.language.*` supplement keys are the Language
pane's own chrome (title, picker label, System-language row + help,
public-to-scripts toggle + help, purge-pending line, reset button,
honest lines 1–2).
There is no core inventory entry for a Settings pane's labels, so
these live here with ENGLISH ONLY — fr/ja fall back to the English
value (the core rule, and how String Catalogs behave when a
localization is absent). They are prefixed `macos.` so a future
core key can never collide with them silently. Native-speaker
translation of these eight is owed, not this cycle's to do.

The catalogue is the position the shell grows into: the Language
pane consumes its own keys today; future screens (chat, inventory,
...) consume the core keys through the same `macLocalizedString`
API, with the core fallback rule. The project file lists `fr` and
`ja` in `knownRegions` and the catalogue in the Resources phase.

### 2. The preference + the ladder — `Linkpoint/LanguageSettings.swift`

Framework-free (Foundation + SwiftUI only):

- `MacLanguagePreference` — Swift mirror of core
  `LanguagePreference`, field for field, default for default.
  `serialize()` is byte-identical to the core's for the same
  value (same header, key order, trailing newline); `parse()`
  follows the core's tolerant rules (unknown codes kept verbatim,
  empty `language=` → `"default"`, unparseable bools fail safe
  per key).
- `MacLanguageResolver` — Swift mirror of the core ladder
  (`normalize` / `mapRegional` / `resolve` / `gridCode` /
  `nativeName`, `supported` + `community`). The core is the
  authority; any drift is a bug in the mirror, and the vectors
  check every case in `LanguageResolverTest` against both.
- `macSystemLanguage()` — `CFLocaleCopyCurrent` +
  `CFLocaleGetIdentifier`, `_` → `-`, `"en"` fallback — the same
  source the core's Apple actual reads, so the pane's
  resolved-language preview and the session agree. [Cycle-66
  correction: the cycle-24 text here pinned
  `Locale.preferredLanguages.first`; the core actual moved to
  CFLocale (see above) and this mirror moved with it.]
- `MacLanguagePreferenceStore` — per-account file
  `~/Library/Application Support/Linkpoint/Language/<account>/language-preference.txt`
  (D56.5: shell owns the file, core owns the format). Init only
  reads; the file appears on first change. `setAccount` reloads
  per login; `syncFromSessionText` writes the session's own
  serialized preference back, so the purge flag the core sets
  survives relogin. Sanitiser shared with the voice-processing /
  macro / text-mode / recording-consent stores.
- `macLocalizedString(_:vars:)` — the shell's `t()` equivalent:
  String Catalog lookup + `{name}` substitution, core fallback
  rule (missing translation → English, missing key → the key
  itself, visible never silent).
- `MacLanguageAdapter` — the app-level push adapter (closure seam,
  mirroring `MacRecordingConsentAdapter`): `pushState`
  notPushed/staged/pushed, a status line, `languagePushHandler`,
  once-per-login `pushOnLogin`, `pushNow`, `noteLoggedOut`. Until
  the session cycle attaches the handler, every push is STAGED,
  never pushed.
- `LanguageSettingsView` — the Settings window's LANGUAGE pane
  (seventh tab). Radio-group picker (System language + en/fr/ja
  native names — proper nouns, never catalogue lookups),
  keyboard-first Tab order with Return/Escape, the
  "Tell scripts my language" toggle (`language_is_public`), the
  resolved-language preview line, the purge-pending section with
  its honest line (see below), reset button, per-account line.
  All labels come from the catalogue via `macLocalizedString`.

### 3. The session adapter — `Linkpoint/LanguageSessionAdapter.swift`

Framework-touching (`import LinkpointBase`):

- `LinkpointBaseLanguageAdapter(session:)` — `applyPreference(_:)`
  → `session.updateLanguagePreference` (the core then launches
  the `updateAgentLanguage` POST itself when the resolved language
  changes); `loadStoredPreference(text:)` → `session.
  loadLanguagePreference`; `currentPreference()` /
  `resolvedLanguage()` / `preferenceText()` reads;
  `purgePending` + `markPurged()` (EXT-8308 pair). The shell
  NEVER calls `updateAgentLanguage()` directly — it is suspend,
  and the core launches it from `updateLanguagePreference` and
  `startCaps`. No completion-handler spelling is given here
  deliberately.
- FIRST XCODE BUILD banner listing every export spelling to
  confirm against the generated header (module name,
  `LanguagePreference` data-class init, the six session verbs,
  the `StateFlow.value` read, and the suspend rule above).

### 4. App wiring — `Linkpoint/LinkpointApp.swift`

- `@StateObject` store + adapter at app level; the store's
  account follows the login (same `onChange` as the other
  stores); the LANGUAGE tab is the Settings window's seventh,
  with `onAppear` account sync and `onChange` → `adapter.
  pushNow`. The tab title itself reads the catalogue
  (`macos.language.title`).

## The purge rule (EXT-8308) — read this before touching the flag

The core sets `purgeCacheOnNextStartup` when the resolved language
changes. The shell clears it (`markLanguageCachePurged`) ONLY after
it has actually purged its inventory-name cache, so default item
names retranslate. **The macOS shell has no inventory-name cache
yet** — there is no inventory UI and no name cache in this tree —
so the flag stays set until the cache lands, and `markPurged` stays
uncalled until then. The pane says so in plain words. Clearing the
flag without a purge would silently drop the retranslation the flag
exists to trigger. The session cycle syncs the flag into the store
file (`syncFromSessionText`) so the intent survives relogin.

## What was NOT built (by design)

- No live session attach yet: no live `ViewerSession` exists in
  the shell (cycle 1 standing fact), so `LinkpointBaseLanguageAdapter`
  is constructed by the session cycle when one exists — the same
  attach point as the text-mode / animesh adapters. Until then the
  push is STAGED and the preference persists only.
- No `updateAgentLanguage` POST from the shell except the
  public-only flip re-POST (D-U63-C4, mirror cycle 27 —
  `LinkpointBaseLanguageAdapter.repostAgentLanguage`; the core
  launches it on every other path). No live login leg, no live
  language leg (Joe-gated).
- No re-translation of fr/ja (D63.5 stands); no German catalogue;
  no appearance-parameter names; no EventQueue error strings.
- No per-shell catalogue beyond this one file — the eight
  `macos.*` keys are the pane's chrome, not a second inventory.
- No iOS code. No base-seed, design, or Linkpoint-Apple writes.
- No §12 open item decided.

## Verification

- Test vectors: `hidden_files/test-vectors/cycle24-macos-u63-vectors.py`
  (Apple goal) — catalogue cross-checks against the base files
  (346 keys × en/fr/ja, byte-equal values, var parity), resolver
  ladder cases mirrored from `LanguageResolverTest`, preference
  round-trip cases mirrored from `LanguagePreferenceTest`,
  pane/adapter honesty checks, pbxproj Resources/knownRegions
  checks, OpenSim liveness. **See `docs/MIRROR-CYCLE-24.md` for
  the count.**
- Balance + pbxproj: `hidden_files/test-vectors/cycle24-macos-check.py`
  — proper mode-stack scanner over all Swift files, 0 errors;
  pbxproj referential validation (definitions / unique ids, 0
  duplicated, 0 dangling; Sources entries match files on disk).
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening) — liveness check only. No live login leg.
- No Xcode compile here — Apple proof pending.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the Settings pane + app-level wiring are
  structurally valid by the checks above, but Xcode itself has not
  loaded them. First Xcode build must confirm: the `LinkpointBase`
  module name, the `LanguagePreference` data-class init spelling,
  the six session verbs, the `StateFlow.value` read, and that
  `Localizable.xcstrings` resolves through `String(localized:)`
  for fr/ja at runtime. Apple-side status UNVERIFIED-ON-APPLE.
- No live session attach, no live `updateAgentLanguage` POST
  observation (needs a grid that offers the cap — OpenSim
  0.9.3.0 DOES offer it once requested, per the U-63 live leg;
  the cycle-24 "does not" here was the stale K-LANG-3 claim —
  plus a live login, Joe-gated).
- The inventory-name cache purge action (lands with the cache).

## Follow-ups (not this cycle)

- F-U63-1: native-speaker review of fr/ja (core D63.5) + the eight
  `macos.*` supplement keys.
- F-U63-2: session-cycle attach — construct
  `LinkpointBaseLanguageAdapter` from the live session, set
  `languageAdapter.languagePushHandler`, call `pushOnLogin` once
  per login + `syncFromSessionText` after attach.
- F-U63-3: inventory-name cache + the real purge action, then
  `markPurged` may be called.
- F-U63-4: German as first community catalogue (core + shell).
- F-U63-5: appearance-parameter names, EventQueue error strings.
- F-U63-6: wire the 346 core keys into the screens as they land
  (chat, inventory, ...) via `macLocalizedString`.
