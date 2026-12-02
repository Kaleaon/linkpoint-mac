# LANGUAGE section — Settings LANGUAGE pane (U-63 i18n shell layer) — macOS

**Date:** 2026-12-01 (mirror cycle 27)
**Target:** the WinUI 3 LANGUAGE section spec (U-63 i18n shell layer,
Windows loop session 184,
`~/workspace/goals/linkpoint-viewer-for-windows-continual-development/hidden_files/language-section-spec.md`,
661 lines, §§0–12, COMPLETE ~05:45 CST) — translated to macOS
parameters. The U-63 core already landed in base (`f251ca87`,
re-verified mirror cycle 66) and
was mirrored in cycle 24; this cycle mirrors the native-shell
section spec, not the core.
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (see `docs/MIRROR-CYCLE-27.md`
for the shas).

## Shared-core result (read-only)

NO base work — U-63 is LANDED in the base (core side).
base-seed NOT touched (U-65 in flight there, tree dirty,
flag-blocked). No WORK-QUEUE claim (U-63's queue item is LANDED).

## What cycle 24 already had, and what this cycle adds

Cycle 24 landed the pane itself (seventh tab of the menu-bar
Settings window), the 346-key catalogue + 8 supplement keys, the
preference + ladder mirror, the per-account store, the session
adapter, and the app wiring — but with WRITE-THROUGH bindings:
moving the picker or the toggle persisted the file and pushed
into a live session at once, with no Apply step, no spec status
line, and no public-only re-POST. This cycle lands the section
spec's Apply model on top of that pane:

- **D-LANG-3** — own Apply button: the picker + toggle now edit a
  draft; Apply persists the per-account file FIRST, then pushes,
  then the status line (spec §5 order).
- **D-U63-C4 / K-LANG-9** — public-only flip re-POST: the adapter
  now forces the `UpdateAgentLanguage` re-POST when the resolved
  language is unchanged but `language_is_public` changed. The
  bridge does NOT do this — the macOS shell must not reproduce
  the bridge gap.
- **Spec §3 status line** — "Interface language saved for this
  account — \<native name> (\<resolved code>). \<grid line>."
  with the told-now / told-when-you-connect split.
- **T5** — the "System language" picker row shows the resolved
  native name in parentheses.
- **D-LANG-7** — the shell-side capabilities key
  `macLanguageAvailable == true`.
- **Honest lines 1 + 2** (spec §3) as three new supplement
  catalogue keys (11 total, 357 keys).

## Decisions (D-LANG-1..10, macOS translation)

- **D-LANG-1 — LANGUAGE is a Settings-window pane.** The WinUI
  eighth category pill translates to the macOS Settings window's
  seventh tab (after Graphics; the Shadows pane is eighth) — the
  spec's natural macOS home, per the brief. No new pill, no new
  tab: the pane landed in cycle 24; this cycle fills it with the
  spec's behaviour. The tab title reads the catalogue
  (`macos.language.title`).
- **D-LANG-2 — LIVE in M2.** The picker, the public toggle,
  Apply, and the file persist are live in M2, pre-login and
  in-session. The cap POST is session-gated (the adapter is
  STAGED until the session cycle attaches the handler) — that
  gates the POST, not the pane.
- **D-LANG-3 — Own Apply button, never piggybacked.** The pane
  has its own Apply (`.keyboardShortcut(.defaultAction)` — Return
  submits; Escape closes the Settings window, standard macOS
  behaviour, no custom handler). There is no SAVE CHANGES in the
  macOS Settings window to piggyback on; the draft model is the
  whole point: picker/toggle edit `@State draft`, Apply calls
  `store.update` then `onChange` (push) then the status line.
  Reset still applies at once (cycle-24 behaviour, kept) and
  clears the draft.
- **D-LANG-4 — Live switch, no restart — with the macOS honesty
  limit.** The core's `t()` re-resolves per call, so routed
  notices arrive in the new language at once (proven by the U-63
  live leg), and the pane re-renders its preview + status line on
  Apply. The REST of the shell chrome still follows the system
  language: `String(localized:)` reads the bundle locale, and the
  pane's own labels are en-only supplement keys until a native
  speaker translates them — so a locale-aware lookup would change
  nothing visible today, and none was added (dead machinery is
  not a translation). Honest line 1 says exactly this: "Sets the
  interface language for the core and the macOS shell. The core
  switches immediately — new notices arrive in the new language.
  This pane shows the new language at once; the rest of the shell
  chrome follows the system language until the locale seam lands."
  No "restart to apply" line is ever shown. Follow-up: the
  app-level locale seam (`String(localized:locale:)` driven by
  the stored resolved language, applied app-wide) + native-speaker
  translation of the eleven supplement keys.
- **D-LANG-5 — Pre-login language rule.** Before any account is
  chosen the store holds the viewer defaults (system language,
  public, no purge) and creates no file (init only reads). Once
  an account is chosen `setAccount` reloads that account's file;
  the pane re-renders on the account change. The preference is
  per-account, never per-machine (two accounts keep different
  languages; the directory sanitiser is shared with the
  voice-processing / macro / text-mode / recording-consent
  stores). With no account, Apply sets the launch-only value and
  the status line says so ("Interface language set for this
  launch — … Sign in to keep it per account.") instead of
  claiming an account save.
- **D-LANG-6 — Purge-flag behaviour.** Unchanged from cycle 24:
  the pane shows the pending line only while
  `purgeCacheOnNextStartup` reads true, and never claims a purge
  happened — the macOS shell has no inventory-name cache yet, so
  the flag stays set until the cache lands and `markPurged`
  stays uncalled. The session cycle syncs the flag into the
  store file (`syncFromSessionText`) so the intent survives
  relogin.
- **D-LANG-7 — The settings capabilities map gains
  `"language": true`.** macOS translation: the shell-side
  constant `let macLanguageAvailable: Bool = true` in
  `LanguageSettings.swift` (the `macMotionInterpolationAvailable`
  precedent — one key for the whole section, `true` in M2). This
  is NOT a base getter: D-U63-C3 forbids
  `lp_language_capabilities_json`; per-call session gating is
  reported by `LP_NOT_LINKED` on the verbs. There is no macOS
  settings-capabilities JSON map to add the key to (no such map
  exists in this tree — each section carries its own constant).
- **D-LANG-8 — No language row on the login screen.** Verified:
  `LoginView.swift` contains no `language` at all (Grid + Start
  at pickers only). The login screen renders in the system
  locale; the LANGUAGE pane is reachable pre-login from the
  menu-bar Settings window. No login-screen edit was needed.
- **D-LANG-9 — `{name}` substitution is shell-side (D-U63-C6).**
  Unchanged from cycle 24: `macLocalizedString(_:vars:)` renders
  placeholders intact from the catalogue and substitutes them at
  render time; an unknown variable stays literal. The pane's own
  copy contains no `{name}` it does not substitute.
- **D-LANG-10 — The shell NEVER re-translates or "fixes" fr/ja.**
  Unchanged from cycle 24: the 346-key fr/ja values are
  byte-equal to the core's `StringsTable` (cycle-24 vectors A3),
  the catalogue is GENERATED (never hand-edited), and the eleven
  supplement keys are en-only by design. Native-speaker review
  is owed at the core before release (O-U63-R4) — a release gate,
  not a landing gate.

## Control map (macOS translation of spec §3)

| Control | macOS shape | Behaviour |
|---|---|---|
| Language picker | Radio group, 4 rows | Row 0: "System language (English (en))" — the resolved native name in parentheses (T5); then `English (en)`, `Français (fr)`, `日本語 (ja)` from `MacLanguageResolver.nativeName`. Stored value is always the catalogue code (`"default"` / `"en"` / `"fr"` / `"ja"`); labels never leak into the store. Unknown stored code falls back to the System row (the resolver fails it to English; the binding reads the stored code verbatim). |
| "Tell scripts my language" | Toggle | `language_is_public`, default true. Label carries the script name in its help ("Scripts can read your language with llGetAgentLanguage."). |
| APPLY | Button (primary, section-local, `.keyboardShortcut(.defaultAction)`) | Spec §5 order. Disabled while the draft is in sync with the store. |
| Honest line 1 | Text, muted | The macOS D-LANG-4 wording (see above). |
| Honest line 2 | Text, muted | Spec §3 verbatim: "Saved for this account; sent to the grid when you connect (UpdateAgentLanguage). The grid keeps your last language if the region does not offer it." |
| Purge line | Text, muted, conditional | Shown only while the flag reads 1: "Language changed — inventory names will retranslate on the next startup." + the no-cache honest line. Hidden when the flag is 0. Never claims a purge happened. |
| Status line | Text, transient (pane footer) | After Apply: "Interface language saved for this account — \<native name> (\<resolved code>). \<grid line>." Grid line "The grid is told now." with a live session (pushState == .pushed), "The grid is told when you connect." pre-login / staged. No-account Apply says "set for this launch" instead. |
| Reset | Button | Restores viewer defaults, applies at once (cycle-24 behaviour), clears the draft, status line updated. |

No other controls. No "Translate incoming chat" row (U-50,
K-LANG-1); no German row (G-LANG-1); no `.ftl` import button
(O-U63-R10); no per-catalogue download.

## Apply semantics (spec §5, macOS)

1. Read the draft (picker row → code; toggle →
   `language_is_public`).
2. Persist the per-account file FIRST (`store.update` — the
   core's v1 format verbatim). A failed write logs and stops —
   the session value is not changed when the file did not
   persist.
3. `onChange` → `adapter.pushNow` → the session cycle's handler
   → `LinkpointBaseLanguageAdapter.applyPreference`. The core
   replaces the stored preference; when the RESOLVED language
   changes it sets `purgeCacheOnNextStartup` itself and fires
   the cap POST. Picking a different code that resolves to the
   same catalogue sets no flag and fires no POST.
4. Public-only flip (D-U63-C4): `applyPreference` captures the
   old preference + old resolved code BEFORE applying; after
   applying, if the resolved code is unchanged but
   `languageIsPublic` changed, it calls `repostAgentLanguage()`
   → `session.updateAgentLanguage()` (suspend, completion
   ignored — a failed POST is silent by design). This is the
   ONLY direct shell call of `updateAgentLanguage`; every other
   path lets the core launch it. TODO(first-Xcode-build): confirm
   the suspend export spelling (`KotlinBoolean?` vs `Bool?` in
   the completion — see the adapter banner).
5. The pane re-renders its preview + status line from the new
   stored preference (D-LANG-4, macOS limit stated above). The
   picker stays on the STORED code; the "System language" row's
   parenthetical shows the newly resolved native name.
6. Status line (table above). The purge line appears while the
   flag is set.

No-session behaviour: steps 1–2 run; the push is STAGED; the
status line says "The grid is told when you connect." — never
"told now" without a session. A failed POST is silent by core
design; a missing cap (`LP_NOT_LINKED`) is not an error state in
the UI — honest line 2 covers it.

## The catalogue position

- `Linkpoint/Localizable.xcstrings`: 346 core keys × en/fr/ja
  (generated, byte-equal to the core) + **11** `macos.language.*`
  supplement keys (en-only) = **357** keys total. The generator
  (`hidden_files/test-vectors/cycle24-macos-u63-generate-xcstrings.py`,
  Apple goal) gained the three cycle-27 keys (`apply`,
  `honest_line_1`, `honest_line_2`) and was re-run; the cycle-24
  vectors were updated to the new counts and still pass 137/137.
- Folder naming stays the core catalogue codes (`en`/`fr`/`ja`).
  A new catalogue (German first) joins by adding its folder and
  regenerating — no code change in the resolver; the picker gains
  a row when the core's `SUPPORTED` gains a code.
- `{name}` placeholders pass through untouched; the shell
  substitutes at render (D-LANG-9).
- Honest limit: UNVERIFIED-ON-APPLE — no Xcode compile has
  consumed the catalogue or the pane. That proof waits on a real
  Mac build.

## Key corrections (which K-LANG items touch macOS)

- **K-LANG-1** (chat translation is U-50, not U-63): no chat row
  in this pane; the two never share a control, a pref key, or a
  capabilities key (`macLanguageAvailable` is the interface key
  only).
- **K-LANG-2** (official viewer applies on next run; Linkpoint
  switches live): macOS translation — the core switches live;
  the pane re-renders at once; the rest of the chrome follows
  the system language until the locale seam lands (D-LANG-4
  above). Never a "restart to apply" line.
- **K-LANG-3** (two stale KDocs still say OpenSim does not offer
  the cap): base-seed KDocs, not this shell's to fix (Session 2
  flag). The spec pins to the tree: the cap IS offered (live leg).
  The macOS doc previously repeated the stale claim ("OpenSim
  0.9.3.0 does not offer the cap") — see the correction note in
  `docs/I18N-MACOS.md` (cycle 27): the claim is now recorded as
  stale, pending the base-seed KDoc fix.
- **K-LANG-4** ("System default" is not a catalogue): the stored
  `"default"` resolves via the ladder at render time; the row
  shows the resolved name, the store keeps `"default"`.
- **K-LANG-5** (bridge status line is the pre-login case only):
  the macOS status line splits on `pushState` — "told now" only
  with a live session, "told when you connect" otherwise. The
  cycle-24 status lines ("pushed to the live session" /
  "stored locally") are replaced by the spec wording.
- **K-LANG-6** (scan's U-63 verdict overturned): design §14 U-63
  is CORE LANDED; the macOS piece landed in cycle 24; this cycle
  lands the shell section spec. Nothing further for macOS.
- **K-LANG-7** (no locale-seam symbol, D-U63-C8): the shell reads
  the host locale itself (`CFLocaleCopyCurrent` — the same source
  as the core's Apple actual; cycle 66 moved this off
  `Locale.preferredLanguages` when the core actual moved) and passes
  the code in. No locale C-ABI call invented.
- **K-LANG-8** (purge flag has no consumer on any shell yet):
  unchanged — the flag stays set until the inventory-name cache
  lands.
- **K-LANG-9** (bridge does NOT re-POST on a public-only flip):
  FIXED on macOS this cycle (D-U63-C4, `repostAgentLanguage`).
  The bridge gap is recorded, not reproduced.
- **K-LANG-10** (fr/ja first-pass hand-written): consumed
  verbatim; never "fixed" here.

## Gaps (G-LANG-1..12, macOS status)

- **G-LANG-1** German catalogue: core follow-up, not this pane's.
- **G-LANG-2** appearance-parameter names: not in the 346-key
  inventory; follow-up.
- **G-LANG-3** EventQueue error strings: not in the inventory;
  follow-up.
- **G-LANG-4** user `.ftl` import: no import surface; follow-up.
- **G-LANG-5** fr/ja native-speaker review owed before release
  (O-U63-R4, D63.5) — now also covers the eleven `macos.*`
  supplement keys (F-U63-1).
- **G-LANG-6** login-screen language before any profile exists:
  decided (D-LANG-5: system language); the login screen's own
  re-render on account-picker change is specified, not built —
  the macOS login screen has no account picker to re-render
  from (it renders in the system locale).
- **G-LANG-7** per-region cap absence: a region that does not
  offer the cap keeps the last language silently; honest line 2
  covers it. No region table invented.
- **G-LANG-8** purge consumer (inventory-name cache): still no
  consumer on any shell; the flag is set/cleared per contract.
- **G-LANG-9** bridge O-U63-C6 follow-up: the bridge's gap
  stands in the bridge's own session — macOS is FIXED this
  cycle and does not wait on it.
- **G-LANG-10** no WORK-QUEUE home for the WinUI wiring chunk:
  not a macOS item.
- **G-LANG-11** WinUI resource-loader acceptance:
  UNVERIFIED-ON-WINDOWS; the macOS twin is UNVERIFIED-ON-APPLE
  (no Xcode compile has consumed the catalogue or the pane).
- **G-LANG-12** `{name}` substitution edge cases: an unknown
  variable stays literal (pinned in code + vectors S6); no test
  vector exists for a key whose catalogue text contains an
  unknown `{name}` — the claim session owns that vector.

## Test vectors (spec T1–T20, macOS verdicts)

T1–T9 (ladder, regional mapping, grid code, picker index, stored
vs resolved, purge condition, POST body, file round-trip, corrupt
fail-safe): covered by the cycle-24 vectors (137 checks — the
resolver + preference references are unchanged by this cycle;
re-run green this cycle). T10 (public-only flip re-POST): NEW —
now covered by the cycle-27 vectors S3 (the adapter captures old
values, compares, and calls `repostAgentLanguage`). T11 (Apply
pre-login): cycle-27 vectors S1/S2 — file written, push staged,
status "told when you connect", no `LP_NOT_LINKED` surfaced.
T12 (Apply in-session, resolved change): S1/S2/S3 — file written,
POST fired via the core, status "told now", purge line appears.
T13 (Apply in-session, cap absent): honest line 2 shown, no error
dialog — by core design (silent POST failure); vector is the
honest-line presence (S6), not a live leg. T14 (live switch
render): the pane re-renders its preview + status on Apply
(S1/S2); the full-chrome re-render is the locale-seam follow-up,
stated honestly in honest line 1. T15 (catalogue check): the
generator re-run asserts 346 × 3 + 11 supplement = 357 keys;
cycle-24 vectors A2–A5 green. T16 (`{name}` intact): S6 — the
shell substitutes at render, unknown stays literal. T17 (two
accounts, two languages): the store reloads per account
(`setAccount`); no shared file (slug rule) — cycle-24 D5, re-run
green. T18 (fresh account): no file created by the load (init
only reads) — cycle-24 D5, re-run green. T19 (capabilities map):
S5 — `macLanguageAvailable == true`; no base capabilities getter
(D-U63-C3). T20 (no re-translation): cycle-24 A3 (fr/ja byte-equal
to the core) + S6 (supplement keys en-only).

## Verification tiers + next chunk

- Tiers: (1) cycle-27 vectors (36 checks) + cycle-24 vectors
  (137 checks) + balance/pbxproj check — all green this cycle;
  (2) no live-socket tests (Session 2 flag); (3) live-OpenSim leg
  L1–L4 still owed (login + preference change against the local
  grid — the grid DOES offer the cap once requested, per the
  spec's live leg; the macOS live leg is landing-session /
  Joe-gated work); (4) Joe-gated live Agni leg + Xcode
  resource-loader acceptance (G-LANG-11 macOS twin).
- Next chunk: whatever cycle 28 picks. macOS follow-ups from this
  spec: the app-level locale seam (D-LANG-4) + native-speaker
  translation of the eleven supplement keys (F-U63-1); the
  session-cycle attach (F-U63-2); the inventory-name cache + real
  purge action (F-U63-3); German as first community catalogue
  (F-U63-4); the LinkpointGrid.isSecondLife truncation fix
  (cycle-26 finding — gate/truncation disagree on evil hosts;
  the one-line fix is owed to its OWN session, NOT this one).
