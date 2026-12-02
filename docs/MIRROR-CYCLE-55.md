# Mirror cycle 55 — macOS U-54 cross-device chat history shell side (Dec 2, 2026)

Mirror target: **U-54 CROSS-DEVICE CHAT HISTORY (design §14)** — CORE
LANDED 2026-11-30 in linkpoint-base remote main `e014f7cc` (suite
1004). Official viewer 26.5: 1:1 DMs follow the resident between
desktop and mobile; history survives relog. The capability PINS
CLEANLY from the official viewer 26.5.1 sources
(`llchatservicehistory` + `llchatservicehistorycore` @ cf586871).
Read from remote base main `f251ca87` via the GitHub API this
cycle (the local base-seed clone is STALE at `9ab9dd4` — read-only
reference only, no WORK-QUEUE claim, base-seed untouched; U-67 +
U-52 AO overhaul in flight there, Session 2 flag blocks base-seed
ops). The U-54 landing record is at `docs/WORK-QUEUE.md:1728`
(core `im/ChatHistory.kt` 1030 lines + `im/ChatHistoryClient.kt`
125 lines, suite 986 → 1004, live leg green against the local
OpenSim: the grid offers neither cap, store empty, stitched view
empty, explicit request a no-op, 0 `PersistentChat` URLs).

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`5e1451dede6496947b949d4db96544126e2a6440`** (local
  `56da5a3a361f5a66301ce063434a8ea4ff9a50f4`, tree
  `97801553992e65f5a3e204d7090cca985dcace2d` == remote, parent
  `9f8bd692` re-read fresh immediately before pushing),
  message "Mirror cycle 55: U-54 chat history (macOS shell)".
- This record (`docs/MIRROR-CYCLE-55.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50,
  51, 52, 53 and 54.
- Lock: shared Apple STATE.md session 421 carries a completion
  line (~00:53 CST) — no loop session in flight. Per the brief,
  the shared Apple STATE.md is NOT edited (an iOS subagent may
  be writing it concurrently); this file is the record.
- The session-407 execution-risk flag is an iOS-tree matter —
  it does NOT block mac-seed landings; landed normally in the
  macOS repo.
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads).

## What landed (9 files)

- `Linkpoint/ChatHistory.swift` (new) — the Swift mirror of the
  core model: all constants (page 100, list 10000, pass 50000 /
  64 MB, pacing 2100 ms, timeout 30 s, retry 5 s, 429 gate 120 s,
  hourly refresh, skew 59 s / delivery 60 s / lead 5 s),
  `MacTimeUuidKey` (UUIDv1 parse/format, Cassandra order),
  `macDirectConversationId`, `macNormalizeCreatedAt` /
  `macCreatedAtUnix`, `macCleanText`, `macParseDecimalDialog`,
  `MacServiceChatRow`, `MacChatHistoryCsv` (quote/row/parse with
  torn-tail drop/`rowFromFields`), `macSameOccurrence`,
  `macFilterDuplicates` (DP local matching), `macMergeHistoryRows`,
  `macInterleaveHistory` over `MacChatHistoryLine`.
- `Linkpoint/ChatHistoryArchive.swift` (new) — the shell-owned
  files: per-resident `chat_service_<uuid>.csv` +
  `chat_service_index.csv` + `chat_service_state.xml` (deletion
  cutoff), under
  `~/Library/Application Support/Linkpoint/ChatHistory/<account>/`
  (the MacroSettings/TextMode precedent). Rows written
  oldest-first, read back newest-first; torn tail dropped; bad
  records dropped; append skips known `msg_id`s; transcript
  consent in UserDefaults (default true).
- `Linkpoint/ChatHistorySessionAdapter.swift` (new) — the adapter
  over the live `ViewerSession`: attach/detach, 1 s polling of
  `chatHistoryEntries(residentId:limit: 200)`, conversation list
  (core histories map + archive directory), `requestOlder()`
  (the explicit `requestChatHistory`), archive persistence from
  the core store's `ResidentHistory.rows` (never from display
  lines), consent + cutoff pushed into the store on attach.
  FIRST XCODE BUILD banner pins every export spelling.
- `Linkpoint/ChatHistoryView.swift` (new) — the history window:
  resizable desktop window (WindowGroup `chat-history`, Chat menu
  ⌃⌘H) with conversation picker, search (⌘F), "Load older", day
  separators, History-tagged service rows, keyboard-first
  navigation (↑/↓, Escape closes), transcript-consent toggle in
  the status bar, and the caps-absent empty state ("This grid
  does not offer cross-device chat history — nothing was
  fetched").
- `Linkpoint/LinkpointApp.swift` — the adapter as a `@StateObject`,
  its account following the login onChange, the `chat-history`
  WindowGroup, and the Chat menu entry.
- `Linkpoint.xcodeproj/project.pbxproj` — the four new Swift files
  in the group and the Sources phase (ids `9F`/`A0`, `A1`/`A2`,
  `A3`/`A4`, `A5`/`A6`, the next pairs after PhotoToolsSettings
  `9D`/`9E`).
- `docs/U54-CHAT-HISTORY-MACOS.md` (new) — the parity spec: the
  core-surface table with base pins, the viewer rules, the macOS
  parameters, the caps-absent leg, the must-not-copy list, and
  the open items (O-U54-1 first Xcode build, O-U54-2
  caps-available accessor, O-U54-3 live leg, O-U54-4 session
  attach, O-U54-5 dialog surfacing).
- `README.md` — the cycle-55 entry.
- `docs/MIRROR-CYCLE-55.md` — this cycle record (second commit).

## Verification

Vectors `hidden_files/cycle55-macos-u54-vectors.py` (Apple goal)
— **117 passed, 0 failed** (run before the push; first run
112/117 — five harness nits fixed in-session, sources right in
all five: the Python UUIDv1 ticks shift was 8 bits low (the
Swift matches the core), the view's empty-state title is "No
history yet" (not the adapter's status line), the 429 check
tripped on a doc comment, and the scope check looked for
"Scope:" where the doc writes "**Scope**"; second run 116/117
— one more harness nit, the `120_000` rate-limit constant is a
deliberate mirror, pinned by T1). T1 core-surface pins vs remote base
`f251ca87` (constants, dialog set, caps, store + session entry
points, `ChatEntry.history`); T2 goldens recomputed in Python
(conversation id, UUIDv1 round-trip incl. the
`6ba7b810-9dad-11d1-80b4-00c04fd430c8` ticks golden
`0x1d19dad6ba7b810`, `created_at` normalization incl. Feb 29 /
year 0 rejection, CSV quote/parse + torn tail, dedup windows,
merge, interleave) + the Swift source pins for the same rules;
T3 branch table (whole-page invalidation, inclusive cutoff,
group/adhoc ignored, caps-absent hedging); T4 archive
separation (Application Support path, oldest-first write /
newest-first read, known-id skip, atomic state file, no live
line ever archived); T5 scope (1:1 direct only, no UIKit, no
shell-side cap fetch, no re-implemented core rule); T6 gate
wiring (consent + cutoff pushed into the store, `historyAllowed`
= consent && !suppressed, muted fail-closed in the core); T7
Swift balance with the proper mode-stack scanner over all Swift
files; T8 pbxproj (ids resolve, disk == project, the four new
files in Sources + group, next id pairs); T9 spec + record +
README, diff is only this cycle's files, no iOS code, base-seed
untouched; T10 OpenSim HTTP 404 = grid listening (caps-absent
leg). No live leg — no live `ViewerSession` in the shell yet;
the archive persistence and the fetch are live only after the
session attach. No Xcode compile here — Apple proof pending.

## What remains

- First Xcode build (O-U54-1): module name, `chatHistoryStore`
  / `selfId` / `histories` Map bridging,
  `ResidentHistory.rows` / `syncing`, `ServiceChatRow` fields,
  `transcriptConsent` / `historySuppressed` /
  `deletedBeforeTicks` (ULong → UInt64), `requestChatHistory` /
  `chatHistoryEntries` labels and the `Int` → `Int32` limit,
  `ChatEntry` fields, `Uuid.fromString` vs
  `Uuid.companion.fromString`.
- Base follow-up (O-U54-2): a public `chatHistoryCapsAvailable()`
  accessor — the adapter infers caps-absent from "list refreshed
  with no conversation listed", which conflates "no
  conversations" with "no caps" on a grid that offers the caps.
- Live leg (O-U54-3): a live fetch against a grid that offers the
  caps is unproven anywhere; the shell-side live leg waits on a
  grid with the caps and a live `ViewerSession.connect`.
- Session attach (O-U54-4): `ViewerSession.connect` is the
  session cycle's work; the adapter attaches once a session
  exists.
- Dialog surfacing (O-U54-5): `chatHistoryEntries` does not
  surface the service row's dialog, so history lines from the
  core render with no dialog tag; the shell must not guess one.
