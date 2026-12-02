# Mirror cycle 66 — macOS U-63 i18n RE-VERIFICATION / DELTA (Dec 2, 2026)

Mirror target: **U-63 i18n (English/French/Japanese UI) — RE-VERIFICATION,
NOT a first mirror.** U-63 was already mirrored in cycle 24 (Dec 1) +
cycle 27 (LANGUAGE section follow-up, re-POST path landed on macOS).
This cycle re-verifies those landings against current base remote main
`f251ca87` and closes any drift/gaps. Do NOT read this as U-63 never
having been mirrored.

## Result: LANDED (delta) — one real drift fixed + pins corrected

One real drift found and fixed (F-C66-1): the core's Apple actual for
`systemLanguage()` moved off `NSLocale.preferredLanguages` to CFLocale
(the Kotlin 2.4.21 `platform.Foundation` binding exposes `NSLocale`
with no usable members — Appetize CI, 2026-12-01), and the macOS
shell's `macSystemLanguage()` still read the old source, so the pane's
resolved-language preview and the session could disagree. Fixed by
moving the mirror to the same CFLocale source. Everything else
re-verified clean against remote `f251ca87` (346-key catalogue
byte-equal, re-POST path intact, D-LANG-7 key present, K-LANG-3
position re-recorded).

- Lock: Apple loop session 443 COMPLETE ~07:05 CST — clear. No gate
  session in flight at cycle start; no mac-seed files touched by it.
- The shared Apple STATE.md was NOT edited (the iOS leg owns it).
- Base-seed was not touched (read-only reference via the GitHub API;
  its local HEAD `9ab9dd4` is a local-only chain — see F-C66-3).
  The iOS tree was not touched. No WORK-QUEUE claim.
- Disk: 52 GB free at start and end — BELOW the 55 GB floor;
  source-only work, no downloads.

## Remote pins (all re-read fresh this cycle)

- Base remote main `f251ca87a89b69c7da27cfa7a76bf99fa6dc918c`
  (commit message: "Add linkpointMainScope() shell helper (Apple
  shell cannot construct a CoroutineScope from Swift)").
- Mac remote main `2636ec2c13b28832be7d2d6eb396dec0272fb0e8` at cycle
  start (cycle-64 record; code `719d4daa`). Local mac-seed HEAD
  `1dfe48a` is the local twin of the same record commit — tree
  `ff3b14dd42ab4fa00a1b604b895889d8f98cb6fd` verified EQUAL to remote
  `2636ec2c`'s tree via the API before any work.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening) — liveness only, no live leg.

## Re-verification (all against remote base f251ca87, fetched via the
authenticated GitHub API route — `hidden_files/test-vectors/gh_read.py`
+ `fetch_base_blobs.py`, snapshots in
`hidden_files/cycle66/base-f251ca87/`)

### Base surface pinned

- `core/i18n/` — `LanguagePreference.kt` (blob `699ba86b`),
  `LanguageResolver.kt` (`3e2cb276`), `StringKeys.kt` (`8650680c`,
  346 keys), `StringsTable.kt` (`140f08a9`, FR 346 / JA 346),
  `Locale.kt` (`c70cbf53`), `LocaleApple.kt` (`02c0f61a`,
  CFLocale actual), `Caps.kt` (`3087309a`, WANTED 29 caps incl.
  `UpdateAgentLanguage`), `ViewerSession.kt` (`1188ea69`),
  `docs/LANGUAGE.md` (`f6480331`).
- Session verbs at their current lines: `resolvedLanguage()` :2322,
  `updateLanguagePreference()` :2334, `loadLanguagePreference()`
  :2344, `languagePreferenceText()` :2351,
  `markLanguageCachePurged()` :2354, `updateAgentLanguage()`
  (suspend) :2368, `startCaps` call :1077, `languagePreference`
  StateFlow :537-538. Core posts only on a resolved-language change
  (`updateLanguagePreference` :2334-2343) — the shell's re-POST path
  covers the public-only flip (unchanged).
- `LanguagePreference` data class at :21; `LanguageResolver`
  ladder unchanged (exact → parent → same-language region → en;
  `zh-CN` → `zh-Hans`, `zh-TW` → `zh-Hant`, `pt-PT` reads `pt-BR`,
  `no`/`nn` → `nb`, `en-AU` → `en-GB`, `en-CA` → `en`; `gridCode`
  first subtag; `COMMUNITY` list present, `SUPPORTED` en/fr/ja).
  The macOS `MacLanguageResolver` mirrors it field for field
  (verified by the cycle-24 vectors, re-run green).

### F-C66-1 — THE DRIFT (fixed this cycle)

`LocaleApple.kt` is the ONE U-63-surface file that differs between
local base-seed HEAD `9ab9dd4` and remote `f251ca87`: local still
has the old `NSLocale.preferredLanguages.firstOrNull() ?? "en"`
actual (`3cb5c65b`); remote has the CFLocale actual (`02c0f61a`,
KDoc cites the Appetize CI finding). The macOS shell's
`macSystemLanguage()` mirrored the OLD actual, so its comment claim
("the same source the core's Apple actual reads") was false, and in
edge cases (preferred-languages order vs current locale diverging)
the pane preview and the session could resolve differently.

Fix (this cycle, `Linkpoint/LanguageSettings.swift`):
`macSystemLanguage()` now reads `CFLocaleCopyCurrent()` +
`CFLocaleGetIdentifier()`, `_` → `-`, `"en"` fallback — the same
source and shape as the core actual. Swift ARC owns the
`CFLocaleCopyCurrent` result (no explicit `CFRelease`, unlike the
Kotlin actual). A TODO(first-Xcode-build) pin covers the
`CFLocaleGetIdentifier` Swift spelling (`CFString?` vs `CFString`) —
the guards accept either shape.

### F-C66-2 — stale line pins (corrected this cycle)

Every `ViewerSession.kt` / `LanguagePreference.kt` line pin in the
two Swift files had drifted since cycle 24 (base moved): `:2191`
→ `:2334`, `:2202` → `:2344`, `:2180` → `:2322`, `:535-536` →
`:537-538`, `:2209` → `:2351`, `:2212` → `:2354`, `:2226` →
`:2368`, `startCaps :1005` → `:1077`, `LanguagePreference.kt:20`
→ `:21`, header base pin `b72d1104` → `f251ca87`. Corrected in
`LanguageSettings.swift`, `LanguageSessionAdapter.swift`, and
`docs/I18N-MACOS.md`. The cycle-66 vectors assert every pin
against the fetched remote files, and assert no stale pin remains.

### F-C66-3 — local base-seed vs remote (cross-check)

Local base-seed HEAD `9ab9dd4` tree (`3a5ba5f1`) ≠ remote `f251ca87`
tree (`011150cc`) — the brief's warning holds, it is a local-only
chain. But all eight U-63 i18n blobs + `ViewerSession.kt` +
`Caps.kt` + `LANGUAGE.md` are BYTE-IDENTICAL between the two, so
the cycle-24 A-section (which reads local base-seed) still stands
against remote. Only `LocaleApple.kt` differs (F-C66-1). The
cycle-66 vectors re-check the catalogue against the FETCHED REMOTE
files directly, not local base-seed.

### F-C66-4 — K-LANG-3 (still owed — base-seed fix, record position)

The stale KDoc ("Returns false when the region does not offer the
cap (OpenSim 0.9.3.0 does not)…") is STILL in remote base
`ViewerSession.kt`, now at :2363–2365 (KDoc :2358–2367, function
:2368). Recorded, NOT fixed here — it is the main session's
base-seed fix. Note: the OTHER "OpenSim 0.9.3.0 does" hit at
:1090 is the AvatarRenderInfo comment (a different cap, correct
claim) — not K-LANG-3, do not "fix" it.

### F-C66-5 — catalogue still matches remote (346 + 11)

`Localizable.xcstrings`: 357 keys total — 346 core keys × en/fr/ja
byte-equal to the REMOTE `StringKeys.kt` / `StringsTable.kt`
(re-derived from the fetched files, `{var}` parity holds), + 11
`macos.language.*` supplement keys en-only. No key drift, no value
drift, no re-translation (D63.5).

### F-C66-6 — re-POST path + D-LANG-7 intact

`repostAgentLanguage()` is still the ONLY direct
`updateAgentLanguage` call (D-U63-C4 / K-LANG-9 — public-only flip
re-POSTs via `session.updateAgentLanguage()`); `applyPreference`
still captures old preference + resolved code before applying;
`macLanguageAvailable` still `true` (D-LANG-7, shell-side key).
The adapter's threading comment no longer repeats the stale
"OpenSim does not offer the cap" line — corrected to the live-leg
finding (OpenSim DOES offer it once requested).

### F-C66-7 — Caps WANTED

Remote `Caps.kt` WANTED is 29 caps, still ending in
`UpdateAgentLanguage`.

### F-C66-8 — cycle-26 truncation hazard STILL OPEN (not this cycle)

`LinkpointBaseLoginService.swift:72` still truncates the password
hash on `grid.isSecondLife` (substring check) while the account
gate calls the core — the gate/truncation disagreement on evil
hosts stands. Owed to its own session, per the cycle-26 record;
recorded here, not fixed.

### F-C66-9 — D-LANG-8 holds

`LoginView.swift` still contains no language row.

### F-C66-10 — docs drift corrected

`docs/I18N-MACOS.md`: base pin `b72d1104` → `f251ca87`, all
ViewerSession pins, K-LANG-3 position :2363–2365, LocaleApple
section rewritten to CFLocale, `macSystemLanguage()` line
rewritten, and the supplement count corrected 354/8 → 357/11
(the cycle-27 addition was never counted there).
`docs/LANGUAGE-SECTION-MACOS.md`: base pin → `f251ca87`, K-LANG-7
line → CFLocale. Historical records (`MIRROR-CYCLE-24.md`,
`MIRROR-CYCLE-27.md`) left untouched.

## Files changed (this cycle, Kaleaon/linkpoint-mac only)

- `Linkpoint/LanguageSettings.swift` — `macSystemLanguage()` →
  CFLocale; header base pin; `:2191` / `:2191-2199` pins → `:2334` /
  `:2334-2343`.
- `Linkpoint/LanguageSessionAdapter.swift` — FIRST XCODE BUILD
  banner pins → f251ca87 lines; threading comment K-LANG-3
  correction.
- `docs/I18N-MACOS.md`, `docs/LANGUAGE-SECTION-MACOS.md` — pins +
  counts (see F-C66-10).
- `docs/MIRROR-CYCLE-66.md` — this record.
- Vectors (Apple goal `hidden_files/test-vectors/`, not the repo):
  `cycle66-macos-u63-vectors.py` (new), `cycle24-macos-u63-vectors.py`
  (B10 → CFLocale, code-lines-only; D10 baseline → clean base-seed
  tree — the U-65 WIP was committed, local HEAD `9ab9dd4`; header
  note updated), `cycle24-macos-check.py` / `cycle27-macos-check.py`
  (unchanged, re-run).

## Verification

- `cycle66-macos-u63-vectors.py`: **79 PASS, 0 FAIL** (first run
  76/79 — three harness nits fixed in-session: B10-style
  comment-vs-code strictness, K-LANG-3 line miscount by one, the
  :1090 AvatarRenderInfo hit needing its own check; the Swift was
  right in every case).
- `cycle24-macos-u63-vectors.py` regression: **137 PASS, 0 FAIL**
  (baseline 136/137 — the one FAIL was the stale D10 U-65-WIP
  baseline, superseded by the clean-tree baseline; B10 failed once
  mid-cycle on the comment's historical mention of the old spelling
  — fixed to code-lines-only, Swift right).
- `cycle27-macos-language-section-vectors.py` regression: **36
  PASS, 0 FAIL**.
- Balance checks (`cycle24-macos-check.py`,
  `cycle27-macos-check.py`): 256 definitions / 256 unique ids, 0
  duplicated, 0 dangling; 234 Sources entries == files on disk.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404).
- `/tmp` is wiped between exec calls on this VM — the base fetch
  scripts + snapshots live under the Apple goal's
  `hidden_files/cycle66/` now (`gh_read.py`,
  `fetch_base_blobs.py` in `hidden_files/test-vectors/`), not /tmp.

## PENDING — Apple proof (unchanged)

No Xcode compile here — first-Xcode-build pins still stand (module
name, `LanguagePreference` data-class init spelling, the six
session verbs, `StateFlow.value` read, `Localizable.xcstrings`
resolution for fr/ja at runtime, `updateAgentLanguage` suspend
export spelling `KotlinBoolean?` vs `Bool?`, `CFLocaleGetIdentifier`
Swift spelling). No live session attach (no live `ViewerSession`
in the shell yet — cycle 1 standing fact), push stays STAGED until
the session cycle attaches the adapter; no live
`updateAgentLanguage` POST observation (needs a grid offering the
cap + a live login, Joe-gated); purge flag stays set until the
inventory-name cache lands; `markPurged` stays uncalled. Native-
speaker review of fr/ja + the 11 supplement keys still owed.
LinkpointGrid.isSecondLife truncation fix still owed to its own
session (F-C66-8). K-LANG-3 KDoc fix still owed to the main
session (base-seed write, F-C66-4).

## Push

- Code + docs pushed to Kaleaon/linkpoint-mac main: local `78b59d9`
  → remote `f42e4fd41f0fbeef75527061006bc1d1c5a64bd4`, tree
  `25d3550bc52b2be162abe9e731042416677ea184` verified equal on both
  sides; parent remote head `2636ec2c` re-read fresh immediately
  before pushing, its tree `ff3b14dd` == local parent `1dfe48a`'s
  tree — no push race; ref-create 422'd as expected, existing main
  ref PATCHed 200; remote head + tree + parent re-verified after
  the push (gh_head.py + commit readback).
- This record's push shas were filled in by a follow-up record
  commit: local `c4262f6` → remote
  `fd43869ea3d0c120e388dac021d21bfb090ea5d1`, tree `0c228d23`
  verified equal, parent `f42e4fd4`, ref PATCHed 200, remote head
  re-verified after — final remote main `fd43869e`.
- Tracking entry logged on goal_a00b6e7ea298; run note in
  ~/memory/2026-12-02.md.
