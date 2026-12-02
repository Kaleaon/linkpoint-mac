# U-54 Cross-device chat history — macOS shell side (mirror cycle 55)

Mirror target: **U-54 Cross-device chat history (design §14)** — CORE
LANDED 2026-11-30 in linkpoint-base remote main `e014f7cc` (suite
1004; the core side is at base remote main `f251ca87`, the head
this cycle read it from). Official viewer 26.5: 1:1 DMs follow the
resident between desktop and mobile; history survives relog. The
capability PINS CLEANLY from the official viewer 26.5.1 sources
(`llchatservicehistory` + `llchatservicehistorycore` @ cf586871)
— the "no capability is known yet" line is retired, and U-39 is
not a prerequisite.

## What landed (macOS shell side)

- `Linkpoint/ChatHistory.swift` — the Swift mirror of the core
  model (`im/ChatHistory.kt`, base `f251ca87`): all constants,
  `MacTimeUuidKey` (UUIDv1 parse/format in Cassandra order),
  `macDirectConversationId`, `macNormalizeCreatedAt` /
  `macCreatedAtUnix`, `macCleanText`, `macParseDecimalDialog`,
  `MacServiceChatRow`, the CSV format (`MacChatHistoryCsv`:
  quote/row/parse with torn-tail drop/`rowFromFields`), the dedup
  (`macSameOccurrence`, `macFilterDuplicates` with the DP local
  matching), `macMergeHistoryRows`, and `macInterleaveHistory`
  over the shell's `MacChatHistoryLine`. Every constant carries
  its core pin; where the core and this file disagree, the core
  wins and this file is the bug.
- `Linkpoint/ChatHistoryArchive.swift` — the shell-owned files:
  per-resident `chat_service_<uuid>.csv` plus
  `chat_service_index.csv` and `chat_service_state.xml` (the
  deletion cutoff), under
  `~/Library/Application Support/Linkpoint/ChatHistory/<account>/`
  (the MacroSettings/TextMode Application Support precedent).
  Rows are written oldest-first and read back newest-first; a
  torn tail is dropped, never half-read; a record that fails
  validation against the current account and resident is dropped,
  never repaired. The transcript-consent setting lives here too
  (`MacChatHistoryConsent`, UserDefaults, default true).
- `Linkpoint/ChatHistorySessionAdapter.swift` — the adapter over
  the live `ViewerSession`: attach/detach, 1 s polling of the
  core's stitched view, conversation list (core histories map +
  archive directory), `requestOlder()` (the explicit
  `requestChatHistory` call), and archive persistence from the
  core store's `ResidentHistory.rows`. The FIRST XCODE BUILD
  banner pins every export spelling it touches.
- `Linkpoint/ChatHistoryView.swift` — the history window: a
  resizable desktop window (WindowGroup `chat-history`, Chat menu
  ⌃⌘H) with a conversation picker, search (⌘F), "Load older",
  day separators, History-tagged service rows, keyboard-first
  navigation (↑/↓, Escape closes), and the transcript-consent
  toggle in the status bar.
- `LinkpointApp.swift` — the adapter as a `@StateObject`, its
  account following the login onChange, the `chat-history`
  WindowGroup, and the Chat menu entry.
- `Linkpoint.xcodeproj/project.pbxproj` — the four new Swift
  files in the group and the Sources phase (ids `9F`/`A0`,
  `A1`/`A2`, `A3`/`A4`, `A5`/`A6`, the next pairs after
  PhotoToolsSettings `9D`/`9E`).

## The core surface this shell wires against (base f251ca87, read-only)

| Core symbol | Base pin | Shell use |
|---|---|---|
| `ChatHistoryProtocol.LIST_CAP` / `HISTORY_CAP` | `ChatHistory.kt` | Caps the session fetches over; the shell never touches a cap URL directly |
| `CHAT_HISTORY_PAGE_LIMIT` 100, `LIST_LIMIT` 10000, `MAX_PASS_ROWS` 50000, `MAX_PASS_BYTES` 64 MB | `ChatHistory.kt` | Mirrored as `macChatHistory*` constants; the pass bounds are enforced in the core's session pass, not re-checked here |
| `CHAT_HISTORY_REQUEST_SPACING_MS` 2100, `HTTP_TIMEOUT_MS` 30000, `RETRY_DELAY_MS` 5000, `RATE_LIMIT_DELAY_MS` 120000, `LIST_INTERVAL_MS` 3600000, `ACTIVITY_REFRESH_DELAY_MS` 15000 | `ChatHistory.kt` | Transport discipline, core-side (`ChatHistoryClient`); mirrored for the spec and the status text |
| `MAX_LOCAL_CLOCK_SKEW_SEC` 59, `MAX_DELIVERY_DELAY_SEC` 60, `MAX_SERVICE_LEAD_SEC` 5 | `ChatHistory.kt` | The dedup windows in `macSameOccurrence` |
| `PERSISTED_DIRECT_DIALOGS` {0,3,4,20,22,26,38} | `ChatHistory.kt` | `macPersistedDirectDialogs`; dialog 21 is NOT persisted |
| `TimeUuidKey` / `parseTimeUuid` / `formatTimeUuid` | `ChatHistory.kt` | `MacTimeUuidKey` / `macParseTimeUuid` / `macFormatTimeUuid` |
| `directConversationId` | `ChatHistory.kt` | `macDirectConversationId` (min-UUID + "_" + max-UUID) |
| `normalizeCreatedAt` / `createdAtUnix` | `ChatHistory.kt` | `macNormalizeCreatedAt` / `macCreatedAtUnix` (offset-less = UTC, second precision, year 0 / impossible dates rejected) |
| `ChatHistoryCsv` (header, index header, quote, row, parse, rowFromFields) | `ChatHistory.kt` | `MacChatHistoryCsv` (verbatim rules) |
| `sameOccurrence` / `filterDuplicates` / `mergeHistoryRows` / `interleaveHistory` | `ChatHistory.kt` | `macSameOccurrence` / `macFilterDuplicates` / `macMergeHistoryRows` / `macInterleaveHistory` |
| `ChatHistoryStore` (`histories`, `transcriptConsent`, `historySuppressed`, `deletedBeforeTicks`, `historyAllowed()`) | `ChatHistory.kt` | The adapter pushes consent + cutoff into the store on attach; reads `histories.value` for sync state and store rows |
| `ResidentHistory` (`rows`, `syncing`, `lastSyncMs`, `advertisedToken`, `newest`, `coveredToken`) | `ChatHistory.kt` | Archive persistence reads `rows`; the picker reads `syncing` |
| `ViewerSession.chatHistoryStore` | `ViewerSession.kt:323` | The adapter's store handle |
| `ViewerSession.selfId` | `ViewerSession.kt:719` | The agent id for archive validation (nil until login) |
| `ViewerSession.requestChatHistory(residentId:)` | `ViewerSession.kt:3411` | `requestOlder()` — no-op when caps absent or gated |
| `ViewerSession.chatHistoryEntries(residentId:limit:)` | `ViewerSession.kt:3425` | The stitched view (limit 200 passed explicitly) |
| `ChatEntry` (`id`, `fromId`, `fromName`, `text`, `timestampMs`, `history`, `outgoing`) | `Models.kt:9-38` | The stitched lines the view shows |
| `syncChatHistoryAtLogin` (private, at login) | `ViewerSession.kt:3328` | The core syncs at login; the shell never triggers it |

## Behaviour (the viewer rules, as the shell expresses them)

- **Conversation id** = min-UUID + "_" + max-UUID, canonical
  lowercase strings. The archive's `rowFromFields` rejects any
  record whose conversation id is not the id for the current
  account + resident.
- **Row validation**: `msg_id` must parse as UUIDv1 (version 1,
  variant `10xx`); `from_id` must be the agent or the resident;
  `from_name` ≤ 256 UTF-8 bytes, `message` ≤ 1024, both NUL-free;
  `dialog` in {0,3,4,20,22,26,38}; `created_at` must normalize
  to `YYYY-MM-DDTHH:MM:SSZ`. A whole page invalidates on any bad
  row (core-side); a bad archive record is dropped (shell-side).
- **Deletion cutoff**: rows at or below the cutoff are suppressed,
  not flagged — the core's page parser ends the pass there, and
  the archive reader does not resurrect them (the cutoff is
  pushed into the store on attach, so the core's suppression and
  the shell's read agree). The cutoff lives in
  `chat_service_state.xml`, one atomic write.
- **Dedup**: by service ID first (the archive append skips known
  `msg_id`s; the merge drops fresh rows with a held id), then by
  plaintext occurrence with the clock windows — receipt delay in
  [−5 s, +60 s], local skew ±59 s with the after-key exclusion,
  sent exact to the second. The display-time merge between
  archive lines and the core's stitched view uses the RECEIPT
  window (same sender, same body, within 60 s) because the
  stitched view does not surface the service id.
- **Merge** = union by service ID, loaded rows win identity,
  newest-first by key. **Interleave** = by timestamp, service
  rows first on a tie.
- **Pacing / backoff** (core-side, never re-implemented): 2.1 s
  between requests, 30 s timeout, one retry after 5 s for
  retryable statuses, 429 gates 120 s, list refresh hourly.
- **Scope**: 1:1 direct only — group/adhoc rows validate and are
  ignored (core-side); the shell never shows a group conversation
  in the history picker.
- **Muted residents never sync** (the session checks the mute list
  before fetching, failing closed, and an unloaded mute list
  fails closed too). The adapter never overrides that; a muted
  resident simply never gains rows.
- **Transcript consent gates presentation, not capture** — the
  viewer's `servicePresentationAllowed()` (rollout && consent &&
  !suppressed). Off means the window shows the gate message; the
  archive is not deleted and live capture continues.
- **The store is cleared per login** (core-side); the CSV archive
  is the durable half and is read back after login. The archive
  write path reads the core store's `ResidentHistory.rows` —
  full service rows with ids — never display lines: a line
  without a service id is never archived as a service row.

## macOS parameters (translation, never an iOS copy)

- Files live in the sandboxed Application Support container
  (`~/Library/Application Support/Linkpoint/ChatHistory/<account>/`),
  per account, with the account segment sanitized (no path
  escape) — the MacroSettings precedent.
- The UI is a resizable desktop window with a menu-bar entry
  (Chat menu, ⌃⌘H), a conversation picker, search, and a "Load
  older" button — keyboard-first (↑/↓ selection, ⌘F search,
  Escape close), mouse optional. No touch gestures, no
  safe-area handling, no single-window constraint.
- The transcript-consent toggle sits in the window's status bar
  (the Settings CHAT pane owns the same setting; both write the
  one UserDefaults key).
- The "History" tag and dimmed timestamp are the viewer's history
  styling, rendered as a macOS capsule + tertiary text — history
  lines never notify and never count as unread.

## Caps-absent leg (local OpenSim)

The grid offers neither cap, so nothing is fetched when the caps
are absent: the core's live leg (WORK-QUEUE U-54 record) proves
login + caps fetch + no-fetch — after 25 s the store is empty,
the stitched view is empty, an explicit `requestChatHistory` is
a no-op, and 0 `PersistentChat` URLs were requested. The shell
expresses the same leg: `requestOlder()` calls the core's
no-op, the adapter's `capsAbsent` turns true once the list has
refreshed with no conversation listed, and the window says "This
grid does not offer cross-device chat history — nothing was
fetched" instead of showing an empty list as if the resident had
never written. Before the first refresh the window says "No
history yet" — "no history yet" is not "the grid has no history".

## Must-not-copy list

- Do NOT re-implement the fetch, pacing, retry, 429 gate, dedup,
  merge, or mute gate in Swift — shared behaviour travels via
  linkpoint-base, always. The shell reads the core's stitched
  view and hands the core the explicit request.
- Do NOT archive live lines as service rows — a display line
  without a service `msg_id` has no service identity, and
  writing one as dialog 0 would invent a row the service never
  stored. (The adapter's archive write reads the core store's
  rows, which carry ids.)
- Do NOT present a group/adhoc conversation in the picker — scope
  is 1:1 direct only, even though the list validates group rows.
- Do NOT treat the archive as a second fetch path — it is the
  durable half of the same store, read back after login and
  appended from the core's rows.
- Do NOT copy the iOS shell's history UI or its storage path —
  iOS and macOS have different parameters; the macOS window,
  menu, and Application Support layout are this platform's own.
- Do NOT guess the agent id for archive validation — without a
  self id the load is skipped, never run unvalidated (an
  unvalidated load could admit another account's rows).
- Do NOT delete the archive when consent is turned off — consent
  gates presentation, not the file.

## Open items

- **O-U54-1 — FIRST XCODE BUILD**: the adapter banner pins every
  export spelling (`chatHistoryStore`, `selfId`, `histories`
  Map bridging, `ResidentHistory.rows`/`syncing`,
  `ServiceChatRow` fields, `transcriptConsent` /
  `historySuppressed` / `deletedBeforeTicks` (ULong → UInt64),
  `requestChatHistory` / `chatHistoryEntries` labels and the
  `Int` → `Int32` limit, `ChatEntry` fields, `Uuid.fromString`
  vs `Uuid.companion.fromString`). The module name itself is
  the first thing to confirm.
- **O-U54-2 — caps-available accessor**: the core does not export
  a `chatHistoryCapsAvailable()` — the adapter infers caps-absent
  from "list refreshed with no conversation listed", which is
  correct on the local OpenSim but conflates "no conversations"
  with "no caps" on a grid that offers the caps. A public core
  accessor is the honest fix (base follow-up); until then the
  window's wording stays hedged ("no history yet" before the
  first refresh).
- **O-U54-3 — live leg**: a live fetch against a grid that offers
  the caps is unproven anywhere (the core's server half rests on
  the protocol tests + the scripted-socket session test); the
  shell-side live leg waits on a grid with the caps and a live
  `ViewerSession.connect` in the shell.
- **O-U54-4 — session attach**: `ViewerSession.connect` is the
  session cycle's work; the adapter attaches once a session
  exists and the app wires the adapter's account, window, and
  menu now. The history window's "Load older" and the archive
  persistence are live only after that attach.
- **O-U54-5 — dialog surfacing**: `chatHistoryEntries` does not
  surface the service row's dialog, so history lines from the
  core render with no dialog tag (dialog 0 in the shell model).
  A core `ChatEntry` carrying the dialog — or a store-row-based
  stitched view — is the honest fix; the shell must not guess a
  dialog from the text.

## Verification

Vectors `hidden_files/cycle55-macos-u54-vectors.py` (Apple goal)
— run before the push; see `docs/MIRROR-CYCLE-55.md` for the
count. T1 core-surface pins vs remote base `f251ca87`; T2 golden
recomputation (conversation id, UUIDv1 round-trip, `created_at`
normalization, CSV quote/parse + torn tail, dedup windows, merge,
interleave); T3 Swift balance with the proper scanner over all
Swift files; T4 pbxproj (ids resolve, disk == project, the four
new files in Sources + group); T5 spec + record + README, diff
is only this cycle's files, no iOS code, base-seed untouched;
T6 OpenSim HTTP 404 = grid listening (caps-absent leg). No live
leg — no live `ViewerSession` in the shell yet; no Xcode compile
here — Apple proof pending.
