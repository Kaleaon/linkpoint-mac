# Mirror cycle 27 — macOS: LANGUAGE section spec (U-63 i18n shell layer)

**Date:** 2026-12-01 ~06:00–06:30 CST
**Target:** WinUI 3 LANGUAGE section spec (U-63 i18n shell layer) —
Windows loop session 184, file
`~/workspace/goals/linkpoint-viewer-for-windows-continual-development/hidden_files/language-section-spec.md`
(661 lines, §§0–12, COMPLETE ~05:45 CST). Read in full first.
The U-63 core already landed in base (`b72d1104`) and was mirrored
in cycle 24 — this cycle mirrors the native-shell section spec,
not the core.
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Shared-core result

NO base work — U-63 is LANDED in the base (core side). base-seed
NOT touched (U-65 in flight there, tree dirty, flag-blocked). No
WORK-QUEUE claim (U-63's queue item is LANDED). Base-seed tracked
files verified unmodified by this cycle: the only tracked
modification is the known pre-cycle U-65 one
(`M src/commonMain/kotlin/app/linkpoint/core/ViewerSession.kt`,
recorded before any cycle-27 edit).

## Lock

Mirror cycle 26 macOS complete; Apple session 365 complete 05:04
— clear. Shared Apple STATE.md NOT edited (the iOS subagent owns
that edit this cycle); this note + `docs/LANGUAGE-SECTION-MACOS.md`
are the macOS cycle record.

## What landed

- `Linkpoint/LanguageSettings.swift` — the Apply model
  (D-LANG-3): picker + toggle edit a `@State draft`, never the
  store; Apply persists the per-account file FIRST, then pushes,
  then the status line (spec §5 order). Return submits Apply
  (`.keyboardShortcut(.defaultAction)`); Escape closes the
  Settings window (standard macOS behaviour, no custom handler).
  Spec status line via `MacLanguageAdapter.noteApplied`:
  "Interface language saved for this account — \<native name>
  (\<resolved code>). The grid is told now. / when you connect."
  (split on `pushState`; launch-only variant with no account).
  "System language" row shows the resolved native name in
  parentheses (T5). Honest lines 1 + 2 as catalogue keys
  (D-LANG-4 macOS wording — the core switches live, the pane
  re-renders at once, the rest of the chrome follows the system
  language until the locale seam lands). Shell-side capabilities
  key `let macLanguageAvailable: Bool = true` (D-LANG-7).
  Reset still applies at once and clears the draft.
- `Linkpoint/LanguageSessionAdapter.swift` — public-only flip
  re-POST (D-U63-C4 / K-LANG-9): `applyPreference` captures the
  old preference + old resolved code before applying; same
  resolved language + changed `languageIsPublic` →
  `repostAgentLanguage()` → `session.updateAgentLanguage()`
  (suspend, completion ignored — silent by design). The ONLY
  direct shell call of `updateAgentLanguage`; the bridge gap is
  named, not reproduced. TODO(first-Xcode-build) pin for the
  suspend export spelling (`KotlinBoolean?` vs `Bool?`).
- `Linkpoint/Localizable.xcstrings` — regenerated: 346 core keys
  × en/fr/ja (byte-equal to the core, unchanged) + 11
  `macos.language.*` supplement keys (en-only) = 357 keys. Three
  new keys: `apply`, `honest_line_1`, `honest_line_2`.
- `docs/LANGUAGE-SECTION-MACOS.md` (new) — the parity spec:
  D-LANG-1..10, K-LANG-1..10, G-LANG-1..12, T1–T20 with macOS
  verdicts.
- `docs/I18N-MACOS.md` — one correction: the "OpenSim 0.9.3.0
  does not offer the cap" claim is now recorded as STALE
  (K-LANG-3 — the live leg proved the cap IS offered once
  requested); the base-seed KDoc fix is not this shell's to do.
- Test vectors: `hidden_files/test-vectors/cycle27-macos-language-section-vectors.py`
  (Apple goal, new — 36 checks) + `cycle27-macos-check.py`
  (copy of the cycle-26 balance/pbxproj check, re-run); the
  cycle-24 vectors script + the catalogue generator were updated
  to the new counts (357 keys, 11 supplement) and the new D2/D10
  rules.

## What was NOT built (by design)

- No live session attach yet: no live `ViewerSession` exists in
  the shell (cycle 1 standing fact) — the adapter is constructed
  by the session cycle when one exists. Until then the push is
  STAGED and the preference persists only.
- No live login leg, no live language leg (Joe-gated). No live
  `updateAgentLanguage` POST observation.
- No app-level locale seam (D-LANG-4 follow-up): the rest of the
  shell chrome still follows the system language; honest line 1
  states this. No locale-aware lookup was added — the pane's own
  labels are en-only supplement keys, so it would change nothing
  visible today.
- No re-translation of fr/ja (D-LANG-10 stands); no German
  catalogue; no appearance-parameter names; no EventQueue error
  strings.
- No login-screen language row (D-LANG-8 — verified absent, no
  edit needed).
- **NOT done here:** the LinkpointGrid.isSecondLife truncation fix
  (cycle-26 finding — gate/truncation disagree on evil hosts).
  The one-line fix is owed to its own session — recorded as still
  owed, not done here.
- No iOS code. No base-seed, design, or Linkpoint-Apple writes.
  No §12 open item decided.

## Verification

- Test vectors: `hidden_files/test-vectors/cycle27-macos-language-section-vectors.py`
  — Apply/draft/status-line/re-POST/picker-row/capabilities/
  login-screen/honest-lines checks + OpenSim liveness:
  **36/36 PASS**. `cycle24-macos-u63-vectors.py` (regression,
  updated counts + D2/D10 rules) — **137/137 PASS**. Four
  harness fixes in-session (all check-string fixes, no code
  changes: applyDraft scoping, comment-marker stripping,
  raw-string row label).
- Balance + pbxproj: `hidden_files/test-vectors/cycle27-macos-check.py`
  — proper mode-stack scanner over all 44 Swift files, **0
  errors**; pbxproj **110 definitions / 110 unique ids, 0
  duplicated, 0 dangling references**; 88 Sources entries, every
  file on disk has a Sources entry and vice versa. No new files,
  so the pbxproj is untouched by this cycle.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening) — liveness check only. No live login leg
  (Joe-gated). No live language leg claimed.
- No Xcode compile here — Apple proof pending.

## Push

- Local commit: "Mirror cycle 27: LANGUAGE section spec — own
  Apply button + public-only re-POST (macOS)" (`9534a92`, tree
  `0a64aecd`).
- Remote head re-read into a variable immediately before pushing:
  `ff1038c98cbaa34f9471fbd87d5fe9fda1ea64bd` (main), tree
  `fb946ad7` == local parent tree — no clobber.
- Pushed via PAT + Git Database API
  (`~/workspace/linkpoint-design-work/push/api_push_generic.py`):
  3 blobs, remote tree `0a64aecd` == local tree, remote commit
  `e39959ea44c3b40be6139fa4f11adbe54bba8447`; ref PATCHed
  (status 200, no 422).
- Remote main re-verified after: head `e39959ea`, tree
  `0a64aecd` == local, parent `ff1038c9` correct.
- Record commit (this note + `docs/LANGUAGE-SECTION-MACOS.md` +
  the `I18N-MACOS.md` correction): local `4e252be`, tree
  `ff2889f7`; remote head re-read before pushing `e39959ea`,
  tree `0a64aecd` == local parent tree — no clobber; pushed the
  same way (3 blobs, remote tree `ff2889f7` == local tree),
  remote commit `97bd28f52008aba057517eeaa3e797821bd19aaa`;
  ref PATCHed (status 200). Remote main re-verified after:
  head `97bd28f5`, tree `ff2889f7` == local, parent `e39959ea`
  correct.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the Settings pane + adapter are
  structurally valid by the checks above, but Xcode itself has
  not loaded them. First Xcode build must confirm: the
  `LinkpointBase` module name, the `LanguagePreference`
  data-class init spelling, the six session verbs, the
  `StateFlow.value` read, the `updateAgentLanguage` suspend
  export spelling (`KotlinBoolean?` vs `Bool?` in the
  completion), and that `Localizable.xcstrings` resolves through
  `String(localized:)` for fr/ja at runtime. Apple-side status
  UNVERIFIED-ON-APPLE.
- No live session attach, no live `updateAgentLanguage` POST
  observation (needs a grid that offers the cap — OpenSim
  0.9.3.0 DOES offer it once requested, per the spec's live leg
  — plus a live login, Joe-gated).
- The inventory-name cache purge action (lands with the cache).

## Notes

- Base-seed untouched (U-65 in flight, flag-blocked) — read-only
  reference only. No WORK-QUEUE edit (U-63's queue item is
  LANDED).
- Disk: 54 GB free at start and end (BELOW the 55 GB floor; no
  downloads — source-only work, ~40 KB catalogue delta).
- Drift found: none in the macOS tree this cycle. One stale-doc
  find: `docs/I18N-MACOS.md` repeated the stale "OpenSim does
  not offer the cap" claim (K-LANG-3) — corrected in place with
  the pointer to the base-seed KDoc fix.
- Catch-up: none for macOS this cycle — the LANGUAGE section
  spec is landed. Next mirror target: whatever cycle 28 picks.
