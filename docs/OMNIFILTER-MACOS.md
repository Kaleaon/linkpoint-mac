# U-65 Omnifilter + CmdLine — macOS shell side (Dec 1, 2026)

Mirror target: **U-65 OMNIFILTER + CmdLine (design §14)**,
CORE LANDED in linkpoint-base remote main `679aebeb` (local
`aeda00d`, tree `d71b5b92`; landing record
`~/workspace/linkpoint-repos-work/base-seed/docs/WORK-QUEUE.md:2339–2415`;
suite 1306 → 1362, +56 @Test; LIVE-LEG-OK vs local OpenSim).
No base work this cycle — base-seed is U-66-locked (claim
`d865c2c2` in flight there; Windows-loop Session 2 flag blocks
base-seed ops), so base-seed was read-only reference. No
WORK-QUEUE claim.

This doc is the parity spec for the macOS shell-side piece:
the Omnifilter settings model + rule editor + filter log +
CmdLine chat-bar dispatch + Settings toggles. It is a
translation to macOS parameters, never a copy of the WinUI
shell spec (`u65-omnifilter-spec.md` §§0–12, Session 189
sweep) or the iOS form. Where the WinUI spec and the landed
core disagree, the LANDED CORE governs (the Session 189
sweep already corrected the spec in several places — those
corrections are carried here, not re-argued).

## The core surface (read-only, base-seed HEAD aeda00d)

| Core symbol | Where | What the shell uses it for |
|---|---|---|
| `MessageSourceType` | `core/filter/MessageRule.kt` | 13 types, Firestorm ordinals 0–6, 8–13 (7 ScriptError dropped, D65.2) |
| `FieldMatchKind` | `MessageRule.kt` | Exact 0 / Substring 1 / Regex 2 |
| `MessageRule` | `MessageRule.kt` | One needle: sender/content/region/owner/types + 3 reply fields + delay 0–3000 ms; `replyDelaySeconds` |
| `MessageHaystack` | `MessageRule.kt` | `forDialog` (`\nbutton_name=<label>` lines); `parseOfferRegion` (SLURL 7 tokens, region token −4; OpenSim `located at <region> <`) |
| `MessageRuleEngine` | `MessageRule.kt` | First enabled rule in user order wins, one match per message; sender regex FULL, content regex SEARCH; empty content matches anything; empty type set = ANY; invalid regex never matches |
| `OmnifilterSettings` | `core/filter/OmnifilterSettings.kt` | LLSD XML, `# linkpoint-omnifilter` v1, `enabled` + `selected` + `rule_sets`; "Default" always exists, cannot be removed; parse tolerant, fails safe to OFF |
| `OmnifilterRuleSet` | `OmnifilterSettings.kt` | Named set; `withRuleSet` / `withoutRuleSet` |
| `FilterLogEntry` | `OmnifilterSettings.kt` | (`timestampMs`, `ruleName`, `action`-sentence), 200-row cap |
| `OmnifilterImportResult` | `OmnifilterSettings.kt` | `Imported(ruleSet)` / `Rejected(reason)` |
| `OmnifilterNotecard` | `core/filter/OmnifilterNotecard.kt` | Header `omnifilter_rule_set`, version ≤ 4; name `[Omnifilter] <name>`; owner always read (D65.12); duplicate names rejected by the session verb |
| `CmdLine` | `core/cmdline/CmdLine.kt` | 20 v1 words (Firestorm 7.2.5 defaults); `firstWord` / `argsAfter` / `parsePosition` / `parseDice` (1d6, dice 1..100, faces 2..1000) / `evaluateCalc` / `formatNumber` / `parseCameraSpec` / `formatCameraSpec` (`pos\|focus\|roll`) |
| `CmdLineResult` | `CmdLine.kt` | `Consumed(report)` / `NotACommand` / `Disabled` |
| `CmdLineSettings` | `CmdLine.kt` | `# linkpoint-cmdline v1` + `enabled=` + `word.<id>=<word>`; empty word disables that command |
| `ViewerSession.omnifilterSettings` | `core/ViewerSession.kt:541-542` | `StateFlow<OmnifilterSettings>` (per-account, NOT cleared on connect/disconnect) |
| `ViewerSession.cmdLineSettings` | `ViewerSession.kt:545-546` | `StateFlow<CmdLineSettings>` (same) |
| `ViewerSession.filterLog` | `ViewerSession.kt:554-555` | `StateFlow<List<FilterLogEntry>>` (session-scoped, cleared on logout) |
| `ViewerSession.updateOmnifilterSettings` | `ViewerSession.kt:5259` | Replaces the settings (the shell persists them) |
| `ViewerSession.loadOmnifilterSettings` | `ViewerSession.kt:5265` | Loads from the shell's file text (null = defaults, OFF) |
| `ViewerSession.omnifilterSettingsText` | `ViewerSession.kt:5269` | The settings as file text (the core's own serialize) |
| `ViewerSession.importOmnifilterRuleSet` | `ViewerSession.kt:5278` | Parses a notecard body, stores under the given name; duplicate rejected |
| `ViewerSession.exportOmnifilterRuleSet` | `ViewerSession.kt:5290` | One set as a notecard body, or null |
| `ViewerSession.clearFilterLog` | `ViewerSession.kt:5294` | Clears the visible log |
| `ViewerSession.updateCmdLineSettings` | `ViewerSession.kt:5460` | Replaces the CmdLine settings |
| `ViewerSession.loadCmdLineSettings` | `ViewerSession.kt:5466` | Loads from the shell's file text (null = defaults, ON) |
| `ViewerSession.cmdLineSettingsText` | `ViewerSession.kt:5470` | The settings as file text |
| `ViewerSession.setDrawDistance` | `ViewerSession.kt:5480` | `dd`, clamped 16..1024 m, AgentUpdate push (D65.10) |
| `ViewerSession.setBandwidthKbps` | `ViewerSession.kt:5495` | `bw`, clamped 50..3000 KBPS, AgentThrottle push (D65.11) |
| `ViewerSession.clearChat` | `ViewerSession.kt:5505` | `clrchat` — clears the transcript view |
| `ViewerSession.sendChatLine` | `ViewerSession.kt:5547` | Channel-0 interceptor: consumed → system report; else sent as chat; non-zero channels bypass CmdLine (D65.15) |
| `ViewerSession.runChatCommand` | `ViewerSession.kt:5574` | The 20 arms (gtp/gth/flr/tph/mapto/dd/key2name/offertp/calc/cpcampos/pstcampos/rolld/bw/cao/clrchat/tp2cam/tp2//touch//siton//standup); malformed commands consumed with a usage report, never sent as chat |
| `ViewerSession.offerTeleport` | `ViewerSession.kt:2898` | `offertp` (internal report flag) |
| RLVa gate | `ViewerSession.kt:5319-5323` | `macroEnforcement.check("omnifilter-reply")` beside the match, fail closed; denial logged, message surfaces normally (D65.8) |

Deferred in the core (D65.14 — the shell does not wire
them): take/package family, `/media`, `/music`, `rezplat`,
`/zoffset*`, `trkpos`. TP Request (dialog 26) has a model
type but no v1 hook (D65.4). ScriptPermissions NEVER
auto-answered (D65.5). Group notices auto-answer the
attachment ONLY, notice always lands (D65.6).

## What landed in linkpoint-mac

- `Linkpoint/Omnifilter.swift` (new, framework-free) —
  `MacMessageSourceType` (13, Firestorm ordinals + JSON
  snake_case names + editor labels), `MacFieldMatchKind`,
  `MacMessageRule` (mirror of the core needle, incl.
  `hasTextBoxReply` presence, `editorAction` /
  `setEditorAction`, `actionChip`, `matchesEverything`,
  `canTeleport`, `fresh(order:)` new-rule defaults),
  `MacRuleAction` (one-action picker), `MacMessageRuleValidation`
  (editor-side UX guards: owner UUID shape, ≥1 source type,
  empty button label; warnings: match-everything, can-teleport,
  drop consequence, blank-submit), `MacOmnifilterRuleSet`
  (+ `renumbered()`), `MacOmnifilterSettings` (+ `selected()` /
  `selectedRules()` / `withRuleSet` / `withoutRuleSet` /
  `renamingRuleSet`), `MacFilterLogEntry` (timestampMs /
  ruleName / verbatim action sentence + HH:mm:ss + display-only
  chip), `MacOmnifilterNotecard` (header/version/name),
  `MacOmnifilterStore` (per-account file
  `Omnifilter/<account>/omnifilter.xml`, `setAccount`,
  corrupt-file fail-safe with the file left on disk).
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
  `MacCmdLineCommand` (20, dispatch order, Firestorm default
  words, summaries, `needsConnection`),
  `MacCmdLineSettings` (enabled + words, `serialize()` /
  `parse()` reproducing the core's `# linkpoint-cmdline v1`
  format line for line), `MacCmdLineStore` (per-account file
  `CmdLine/<account>/cmdline-settings.txt`),
  `MacChatComposer` (pipeline classify: trim → empty → `/lua`
  macro → chat; `firstWord` / `argsAfter` for the composer's
  own UI only), `MacCmdLineResult`.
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
  (Ctrl+⌘+R, enabled without a session — rule editing works
  offline; the log/notecards need one).
- `Linkpoint.xcodeproj/project.pbxproj` — 5 new sources
  (52 Swift files total).

## macOS translation decisions

- **D-U65-M1 (no Swift LLSD writer).** The rule file's
  format is LLSD XML and the core IS the format owner.
  The shell never serializes LLSD itself: the store
  persists through `macOmnifilterSettingsText` /
  `macOmnifilterSettingsFromText`, which call the core data
  class directly. A second Swift LLSD serializer would be
  a second format owner that could drift from the core's
  `Llsd.toXml`. The CmdLine line format IS reproduced in
  Swift (like MacroSettings) because it is trivially
  line-based and verified by round-trip vectors.
- **D-U65-M2 (per-account file).** The rule file is
  per-account — `Linkpoint/Omnifilter/<account>/omnifilter.xml`
  — following the core session's own wording
  ("per-account preference; the shell persists them",
  ViewerSession.kt:5259) and the macOS MacroSettingsStore
  precedent. This DIVERGES from the WinUI spec §8
  (per-machine, Firestorm parity); the per-machine vs
  per-account question is the survey's O-U65-6, still open,
  and macOS follows the core's per-account wording until
  Joe/design rules otherwise.
- **D-U65-M3 (one action per rule, editor-side).** The core
  model carries three reply fields and derives the action
  from the hook path — empty `chatReplace` DROPS on
  chat/IM paths, a set `buttonReply` answers by label on
  dialogs/offers, a present `textBoxReply` (even "") submits
  a textbox reply. The editor presents one action picker
  and writes only the picked field. There is NO
  "actionless" state in the landed core (Session 189 sweep):
  empty Chat Replace IS the DROP action, and the editor
  shows it as DROP with the inline warning, never as an
  error. An imported rule CAN carry several fields set; the
  editor shows the effective one and rewrites the others
  only when the user picks an action.
- **D-U65-M4 (no Swift dispatch).** The shell never matches
  a word, never evaluates `calc`, never rolls `rolld`,
  never parses a position — `sendChatLine` does all of it
  in the core, including the offline local verbs and the
  "Not connected" reports. The composer's `classify` does
  steps 1–2 only (trim, `/lua`); steps 3–4 (chat-type
  triggers, gesture expansion) are reserved gaps
  (G-U65-13 / G-U65-20); steps 5–6 are the core.
- **Textbox-reply presence.** The core stores no presence
  flag for `textBoxReply` — its dialog hook decides by the
  DIALOG's shape (zero buttons → always answer with
  `textBoxReply`, empty submits blank; button dialog →
  `buttonReply` only). The Swift `hasTextBoxReply` is
  therefore derived as "text is non-empty" on
  `init(base:)`; an imported rule whose only action is an
  empty textbox reply reads back as DROP in the editor,
  and picking Text Box Reply restores the blank-submit
  meaning without changing the file (the core writes the
  key always, so the round-trip is exact either way).
- **Filter-log Action column.** The WinUI spec's 4-way enum
  (DROPPED / REPLACED / REPLIED / TEXT REPLY) is superseded
  by the core's verbatim action sentence (Session 189
  sweep). The Swift view shows the sentence verbatim and
  derives a short chip from its prefix for display only.
  The log never carries the original message body.
- **Settings toggles + M2.** In M2 nothing Omnifilter/
  CmdLine exists (D-U65-1 / D-U65-4). The core half HAS
  landed, so the M2 condition does not currently hold —
  but the shell has no live session attached yet, so the
  master toggles are visible-but-disabled until a session
  attaches, with the honest line "Message rules apply once
  a session is connected." They never look live before
  they are live, and they are never hidden. (The WinUI
  M2 line "Message rules arrive with the U-65 core." is
  not used: the core HAS arrived; what is missing is the
  session attach.)
- **Editor window vs Settings pane.** Both, per the task:
  the full editor is the separate resizable window
  (WindowGroup "message-rules"); the Settings CHAT pane
  carries the two master toggles + the word list + the
  "Open Message Rules…" button. The chat panel's FILTER
  button (WinUI spec §1.1) waits on the chat panel itself
  — no chat composer exists in the mac shell yet, so there
  is no header to put it in; the Window menu + Settings
  pane are the entry points until then.
- **Notecard import/export.** Via NSOpenPanel/NSSavePanel
  (one-shot file access — no security-scoped bookmark
  needed, none kept). Export writes a FILE; the inventory
  write (creating the notecard item in-world) is a
  follow-up, as is persisting a default import/export
  folder (which WOULD need a bookmark). The shipped
  export-description typo "Omnifiler" is NOT reproduced
  (K-U65-5); the import quirk (owner read only when
  `enabled` is present) is NOT reproduced (K-U65-6/D65.12).
- **C-ABI position (record only).** Session 189's
  pre-stage: 5 getters (`lp_omnifilter_json`,
  `lp_omnifilter_log_json`,
  `lp_omnifilter_capabilities_json`,
  `lp_omnifilter_settings_text`, `lp_cmdline_json`) + 3
  actions (`lp_omnifilter_set_rules`,
  `lp_omnifilter_load_text`, `lp_cmdline_set_enabled`), 0
  events; freeze 152→160 standalone / 166→174 standing
  order. D-U65-C4 `lp_teleport_to_person` DROPPED (`tp2`
  runs inside the core's `sendChatLine`); D-U65-C6
  rule-object schema = the landed three reply fields;
  D-U65-C10 import/export deferred
  (`lp_omnifilter_import_rules` sketch only). The macOS
  shell does NOT call C-ABI — it calls the Kotlin/Native
  framework directly; the C-ABI names matter to the
  Windows/Linux shells, not here.

## Test vectors

`hidden_files/test-vectors/cycle30-macos-u65-vectors.py` —
the core's 56 tests mirrored (27 OmnifilterTest + 11
CmdLineTest + 18 OmnifilterSessionTest — the session tests
are mirrored as dispatch expectations, not run against a
socket) + WinUI spec T1–T20 + the Swift-side vectors
(CmdLine settings round-trip + tolerant parse, composer
classify, editor validation, store path sanitization,
source pins). See `docs/MIRROR-CYCLE-30.md` for the run
counts.

## NOT verified (needs real Apple tooling)

- No Xcode compile here — the model, the views, the
  adapters, and the app wiring are structurally valid by
  the checks in `docs/MIRROR-CYCLE-30.md`, but Xcode itself
  has not loaded them. First Xcode build must confirm: the
  `LinkpointBase` module name; the `ViewerSession`
  StateFlow `.value` reads; the data-class initializer
  labels + order and Int → Int32 mappings;
  `Uuid.fromString` / `uuid.description`;
  `MessageSourceType` / `FieldMatchKind` /
  `CmdLine.Command` case names; the `OmnifilterImportResult`
  / `CmdLineResult` sealed-class subclass names; the
  suspend-fun completion-handler shapes (`sendChatLine` /
  `runChatCommand`); the `Set`/`List`/`Map` → NSSet/NSArray/
  NSDictionary bridging spelled in the adapters. Every one
  is pinned TODO(first-Xcode-build) in the adapter banners.
- No live session attach, no live filter leg (Joe-gated):
  the editor works on the store offline, but no rule has
  filtered a live line and no auto-answer has fired from
  this shell. The core's own live leg (LIVE-LEG-OK vs local
  OpenSim) is the proof the hooks work; the shell leg
  belongs to the session cycle once the adapter attaches.
- No chat composer yet — the `MacChatComposer` pipeline is
  the future composer's call site, not a live text field.

## Catch-up / follow-ups

- Session-cycle attach: construct
  `LinkpointBaseOmnifilterAdapter` /
  `LinkpointBaseCmdLineAdapter` from the live
  `ViewerSession` on connect, call `attachStore` on both
  stores, wire `OmnifilterEditorModel.attach(...)` and the
  Settings pane's `onCmdLineChange` push (currently an
  intentionally-empty closure). The `MacChatComposer` call
  site lands with the chat composer itself.
- Notecard inventory write (create the `[Omnifilter]
  <name>` item in-world) + default import/export folder
  bookmark.
- CmdLine word-rename UI (the setting exists in the file;
  the pane is display-only).
- Chat panel FILTER button (waits on the chat panel).
- Chat-type triggers (`/me`, `/shout`, `/1` gestures,
  G-U65-13) and gesture expansion (G-U65-20) — the
  pipeline reserves the steps.
- Cycle-26 hazard, still owed to its own session (NOT
  fixed here): `LinkpointGrid.isSecondLife` substring
  check still used for the 16-char password truncation in
  `LinkpointBaseLoginService.hashPassword` — gate and
  truncation disagree on evil hosts.
- The core gaps stay core gaps: D65.4 (TP Request dialog
  26, no v1 hook), D65.14 (take/package, /media, /music,
  rezplat, /zoffset*, trkpos), the U-63 i18n table (CmdLine/
  filter reports not yet in it), camera roll recorded not
  applied (D65.9).
