# Mirror cycle 30 — macOS: U-65 Omnifilter + CmdLine shell side

**Date:** 2026-12-01 ~07:26–08:05 CST
**Target:** U-65 Omnifilter + CmdLine (design §14), CORE LANDED
in linkpoint-base remote main `679aebeb` (local `aeda00d`, tree
`d71b5b92`; landing record
`~/workspace/linkpoint-repos-work/base-seed/docs/WORK-QUEUE.md:2339–2415`;
suite 1306→1362, +56 @Test; LIVE-LEG-OK vs local OpenSim),
TRANSLATED to macOS parameters (never iOS code, never the
WinUI form).
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Shared-core result

NO base work — the core half is landed (remote `679aebeb`).
base-seed NOT touched (U-66 claim `d865c2c2` in flight there;
Windows-loop Session 2 flag blocks base-seed ops). NO
WORK-QUEUE claim.

## Lock

Apple session 371 COMPLETE 07:22 CST; mirror cycle 29 macOS
COMPLETE ~07:20 CST — clear. Shared Apple STATE.md NOT edited
(the iOS subagent owns it this cycle); this note +
`docs/OMNIFILTER-MACOS.md` are the macOS cycle record.
mac-seed tree was clean at start (HEAD `5c44b68`).

## What landed

- `Linkpoint/Omnifilter.swift` (new, framework-free) —
  `MacMessageSourceType` (13, Firestorm ordinals 0–6/8–13,
  JSON snake_case names, editor labels), `MacFieldMatchKind`,
  `MacMessageRule` (mirror of the core needle, incl.
  `hasTextBoxReply`, `editorAction` / `setEditorAction`,
  `actionChip`, `matchesEverything`, `canTeleport`,
  `fresh(order:)`), `MacRuleAction` (one-action picker),
  `MacMessageRuleValidation` (owner UUID shape, ≥1 source
  type, empty button label; warnings: match-everything,
  can-teleport, drop consequence, blank-submit),
  `MacOmnifilterRuleSet` (+ `renumbered()`),
  `MacOmnifilterSettings` (+ `selected()` /
  `selectedRules()` / `withRuleSet` / `withoutRuleSet` /
  `renamingRuleSet`), `MacFilterLogEntry` (timestampMs /
  ruleName / verbatim action sentence + HH:mm:ss +
  display-only chip), `MacOmnifilterNotecard`,
  `MacOmnifilterStore` (per-account file
  `Omnifilter/<account>/omnifilter.xml`, `setAccount`,
  corrupt-file fail-safe, file left on disk).
- `Linkpoint/OmnifilterSessionAdapter.swift` (new, imports
  LinkpointBase) — `LinkpointBaseOmnifilterAdapter` (apply /
  current / load / settingsText / import / export /
  filterLog / clearFilterLog / attachStore / pushStore),
  `MacOmnifilterImportResult`, the `init(base:)` /
  `toBase()` mapping for all five model types, and the
  store's file round-trip free functions
  (`macOmnifilterSettingsText` /
  `macOmnifilterSettingsFromText` — D-U65-M1).
- `Linkpoint/OmnifilterView.swift` (new, framework-free) —
  `OmnifilterEditorModel` (app-level, session attach via
  closures, 1 s log poll while open, detach clears),
  `OmnifilterSettingsView` (Settings CHAT pane: two master
  toggles + word list + Open Message Rules…),
  `OmnifilterEditorView` (separate resizable window: master
  toggle + rule-set manager + rule list + one-rule editor +
  filter-log tab + import/export via open/save panels +
  Close; Escape dismisses; invalid rule cannot be left),
  `MacMessageRuleEditor` (one-rule pane: name/enabled,
  sender/content + kind + Aa, region/owner, 13 type
  checkboxes, action picker + per-action field, delay
  slider 0–3 s / 0.1 s steps for reply actions only,
  errors/warnings section), `OmnifilterFilterLogView`
  (time / rule / chip / verbatim sentence; Refresh / Clear
  Log; session-scoped).
- `Linkpoint/CmdLine.swift` (new, framework-free) —
  `MacCmdLineCommand` (20, dispatch order, Firestorm
  default words, summaries, `needsConnection`),
  `MacCmdLineSettings` (enabled + words, `serialize()` /
  `parse()` reproducing the core's `# linkpoint-cmdline
  v1` format line for line), `MacCmdLineStore`
  (per-account file `CmdLine/<account>/cmdline-settings.txt`),
  `MacChatComposer` (pipeline classify: trim → empty →
  `/lua` macro → chat; `firstWord` / `argsAfter` for the
  composer's own UI only), `MacCmdLineResult`.
- `Linkpoint/CmdLineSessionAdapter.swift` (new, imports
  LinkpointBase) — `LinkpointBaseCmdLineAdapter`
  (`sendChatLine` / `runChatCommand` / apply / current /
  load / settingsText / `drawDistanceMeters` /
  `setDrawDistance` / `bandwidthKbps` / `setBandwidthKbps`
  / `clearChat` / attachStore / pushStore),
  `CmdLineAdapterError`, the `init(base:)` / `toBase()`
  mapping.
- `Linkpoint/LinkpointApp.swift` — app-level
  `omnifilterStore` / `cmdLineStore` /
  `omnifilterEditorModel` (accounts follow the login);
  `WindowGroup(id: "message-rules")` (720×560); Settings
  CHAT pane (10th tab); Window menu "Message Rules"
  (Ctrl+⌘+R, enabled without a session — rule editing
  works offline; the log/notecards need one).
- `Linkpoint.xcodeproj/project.pbxproj` — 5 new sources
  (52 Swift files total).
- `docs/OMNIFILTER-MACOS.md` (new parity doc).

## Corrections caught in-session

- **No "actionless" state.** The first draft of
  `MacMessageRuleValidation` refused to save a rule with
  no action field set — wrong against the landed core
  (Session 189 sweep): empty `chatReplace` IS the DROP
  action, and an empty Text Box Reply submits blank. The
  validation now errors only on bad owner UUID / no
  source type / empty button label, and warns on the drop
  consequence instead.
- **Textbox-reply presence.** The first draft of
  `init(base:)` derived `hasTextBoxReply` from "empty
  textbox AND empty chatReplace AND empty buttonReply" —
  wrong: the core's dialog hook decides by the DIALOG's
  shape (zero buttons → always answer with
  `textBoxReply`, empty submits blank), and a pure-drop
  rule (all fields empty) would have read back as a
  textbox rule. Presence is now "text is non-empty" only;
  the file round-trip is exact either way (the core
  writes the key always).
- **Swift file count.** The vector script first expected
  54 Swift files — the tree has 47 Swift files + 5 new =
  52 (the earlier count had included the entitlements +
  xcstrings files). The script and the parity doc now say
  52.

## Decisions (macOS translations, in docs/OMNIFILTER-MACOS.md)

- **D-U65-M1 (no Swift LLSD writer):** the rule file
  round-trips through the core data class only; the shell
  never writes LLSD itself. The CmdLine line format IS
  reproduced in Swift (trivially line-based, verified by
  round-trip vectors).
- **D-U65-M2 (per-account file):** `Linkpoint/Omnifilter/<account>/omnifilter.xml`,
  following the core session's "per-account preference"
  wording — DIVERGES from the WinUI spec §8 (per-machine,
  Firestorm parity); O-U65-6 stays open.
- **D-U65-M3 (one action per rule, editor-side):** the
  picker writes only the picked field; an imported rule
  can carry several fields set and the editor shows the
  effective one.
- **D-U65-M4 (no Swift dispatch):** the shell never
  matches a word or evaluates `calc` — `sendChatLine`
  does it in the core. The composer's `classify` does
  steps 1–2 only; steps 3–4 (triggers, gesture
  expansion) are reserved gaps.
- **Settings toggles + M2:** the core HAS landed, so the
  M2 condition does not currently hold — but the shell
  has no live session attached yet, so the master toggles
  are visible-but-disabled until a session attaches, with
  the honest line "Message rules apply once a session is
  connected." (The WinUI M2 line "Message rules arrive
  with the U-65 core." is not used: the core HAS arrived;
  what is missing is the session attach.)

## Verification

- Test vectors: `hidden_files/test-vectors/cycle30-macos-u65-vectors.py`
  — the core's 56 tests mirrored (27 OmnifilterTest + 11
  CmdLineTest + 18 OmnifilterSessionTest as dispatch-model
  expectations) + WinUI spec T1–T20 + the Swift-side
  vectors (CmdLine settings round-trip + tolerant parse,
  composer classify, editor validation, store path
  sanitization, source pins, OpenSim liveness):
  **302/302 PASS** (first run 301/302 — the Swift-file
  count expectation was wrong, the tree was right).
- Balance + pbxproj: `hidden_files/test-vectors/cycle30-macos-check.py`
  (copy of the cycle-29 check, re-run) — proper mode-stack
  scanner over all 52 Swift files, **0 errors**; pbxproj
  **126 definitions / 126 unique ids, 0 duplicated, 0
  dangling references**; 104 Sources entries, every file on
  disk has a Sources entry and vice versa.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP
  404 = grid listening) — liveness check only. No live login
  leg (Joe-gated). No live filter leg claimed.
- No Xcode compile here — Apple proof pending.

## Push

- Code commit: "Mirror cycle 30: U-65 Omnifilter + CmdLine shell side (macOS)" — local `9456853`, tree `58c9aeca`.
- Remote head re-read into a variable immediately before pushing: `10bb5313` (main) — a re-created cycle-29 record commit (same message, same tree `4b6f54a5` == local parent tree — no clobber, no rebase needed); parent correct.
- Pushed via PAT + Git Database API (`~/workspace/linkpoint-repos-work/push/api_push_linkpoint_mac.py`): 8 blobs, remote tree `58c9aeca` == local tree, remote commit `f03f373bac5500adc60282cd4aae21920a85ddcd`; ref PATCHed (422 on create first, as expected for an existing branch).
- Remote main re-verified after: head `f03f373b`, tree `58c9aeca` == local, parent `10bb5313` correct.
- Record commit (this note): local `RECORD_LOCAL`, tree `RECORD_TREE`; remote head re-read before pushing (`RECORD_REMOTE_HEAD`, tree `RECORD_REMOTE_TREE` == local parent tree — no clobber); pushed the same way (N blobs, remote tree `RECORD_TREE` == local tree), remote commit `RECORD_REMOTE`; ref PATCHed (422 on create first, as expected). Remote main re-verified after: head `RECORD_REMOTE_SHORT`, tree `RECORD_TREE` == local, parent `RECORD_REMOTE_HEAD_SHORT` correct.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the model, the views, the
  adapters, and the app wiring are structurally valid by
  the checks above, but Xcode itself has not loaded them.
  First Xcode build must confirm: the `LinkpointBase`
  module name; the `ViewerSession` StateFlow `.value`
  reads; the data-class initializer labels + order and
  Int → Int32 mappings; `Uuid.fromString` /
  `uuid.description`; `MessageSourceType` /
  `FieldMatchKind` / `CmdLine.Command` case names; the
  `OmnifilterImportResult` / `CmdLineResult` sealed-class
  subclass names; the suspend-fun completion-handler
  shapes (`sendChatLine` / `runChatCommand`); the
  `Set`/`List`/`Map` → NSSet/NSArray/NSDictionary bridging.
  Every one is pinned TODO(first-Xcode-build) in the
  adapter banners. Apple-side status UNVERIFIED-ON-APPLE.
- No live session attach, no live filter leg (Joe-gated):
  the editor works on the store offline, but no rule has
  filtered a live line and no auto-answer has fired from
  this shell. The core's own live leg (LIVE-LEG-OK) is the
  proof the hooks work; the shell leg belongs to the
  session cycle once the adapter attaches.
- No chat composer yet — `MacChatComposer` is the future
  composer's call site, not a live text field.

## Notes

- Base-seed untouched (U-66 in flight, flag-blocked) —
  read-only reference only. No WORK-QUEUE edit. No §14
  open item decided. No iOS code written,
  Linkpoint-Apple untouched.
- Disk: 54 GB free at start and end (BELOW the 55 GB
  floor; no downloads — source-only work, ~90 KB).
- No drift found in the macOS tree this cycle.
- Catch-up: none for macOS this cycle — the U-65 shell
  piece is landed. Next mirror target: whatever cycle 31
  picks (U-66 Director, once its core half lands).
- Cycle-26 hazard, still owed to its own session (NOT
  fixed here): `LinkpointGrid.isSecondLife` substring
  check still used for the 16-char password truncation in
  `LinkpointBaseLoginService.hashPassword` — gate and
  truncation disagree on evil hosts.
