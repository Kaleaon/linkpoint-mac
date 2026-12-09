# Mirror cycle 340 — ChatLogStore chat-log filter + plain-text export (macOS)

The ChatLogStore half of Android `a60b1d1c`
("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106 "Linkpoint 2.0.4"). Cycle 337
mirrored its theme data (remote mac `b6b3b394`
record); cycle 338 mirrored its movement half
(remote mac `29206c3c`); cycle 339 mirrored its D261
AO half (remote mac `1c5cac4b` + record `5322db51`);
this cycle takes the ChatLogStore half only — the
per-account chat transcript with filter + plain-text
export. The rest of `a60b1d1c` (SavedAccountProfiles
list codec, shopping tools, QuickPrefsDrawer, login
changes, WorldScreen rework, core ViewerSession
changes) is NOT mirrored here — queued follow-ups
for cycles 341+. The AO half is NOT re-mirrored
here (cycle 339). D243 NOT landed — untouched, as
directed. The D307 gap is NOT claimed.

## Android source (verified this cycle, not trusted from the brief)

- `app/.../data/ChatLogStore.kt`, blob
  `5e2ffc127fba47783de2d6144c3b14450d3e5b0a`
  (168 lines, 6,392 B) — fetched fresh from the
  `a60b1d1c` tree (`ac97d8af`) via the GitHub API
  this cycle and read in full. `ChatLogRecord`,
  `ChatLogStore` (append / loadAll / clear,
  `sanitizeKey`, 4 MiB / 8,000-line retention),
  companion `CHANNEL_ALL` / `CHANNEL_LOCAL`,
  `encodeRecord` / `decodeRecord` (tab-delimited,
  escapes verbatim), `channels()`, `filter()`,
  `formatPlainTextExport()`.
- `app/.../ui/ChatScreen.kt`, blob
  `f69abc416388ece3e06478932d94e6b0844f89ca`
  (34,021 B) — fetched fresh; the "Logs" chip +
  `ChatLogHistorySheet` entry point (sheet, not a
  window — the macOS window is the translation).
- `ViewerHost.kt`, blob
  `a545103611e0f825089b4340a1482bfd01ddaf7e`
  (85,979 B) — fetched fresh; the append wiring
  (lines 490–557): `session.chat` collector with
  `lastRecordedChatId` high-water mark,
  `chatLogsEnabled` gate, SYSTEM skip, channel map
  (IM → `im_<sid>` / "IM · <partner>", LOCAL /
  OBJECT_IM → `local` / "Local Chat"), the separate
  `session.groupChat` collector (lines 530–557,
  `group_<gid>` / "Group · <name>", per-group size
  dedup), `loadChatLogs()` / `clearChatLogs()`
  (lines 1625–1629), `activeAccountKey()` =
  `"<grid>_<name>"` (line 1610).
- `data/Prefs.kt` chat-log half (line 571 of blob
  `10a46f9e9f8f4fd48556c54624927d67a1461fd9`,
  31,367 B) — fetched fresh:
  `chatLogsEnabled`, default true.
- Base `ChatEntry` (`Models.kt:9-38`, read from the
  local base-seed — read-only, U-67 in flight):
  `id`, `kind` (`LOCAL, IM, OBJECT_IM, SYSTEM`),
  `fromId`, `fromName`, `text`, `chatType`,
  `sessionId` (null for local chat), `outgoing`,
  `timestampMs`, `offline`, `history`.

## What landed

- `Linkpoint/MacChatLogStore.swift` (new):
  `MacChatLogRecord`, `MacChatLogFile` (per-account
  file under `~/Library/Application
  Support/Linkpoint/ChatLogs/<account>/transcript.log`),
  `MacChatLogConsent` (UserDefaults
  `chatLogsEnabled`, default true),
  `MacChatLogStore` (NSLock-guarded append /
  loadAll / clear, 4 MiB / 8,000-line retention,
  `sanitizeKey`, `encodeRecord` / `decodeRecord`,
  `channels()`, `filter()`,
  `formatPlainTextExport()` — the codec transcribed
  verbatim from the trunk; see D-C340-1/2/3).
- `Linkpoint/MacChatLogSessionAdapter.swift` (new):
  `MacChatLogSessionAdapter` (attach/detach,
  `setAccount`, 1 s poll of `session.chat.value`,
  high-water-mark dedup, channel map, partner-name
  cache, `chatLogsEnabled` gate, `loadLogs()` /
  `clearLogs()` / `exportText()` /
  `transcriptFileURL()`).
- `Linkpoint/MacChatLogView.swift` (new):
  `MacChatLogView` — the desktop chat-log window
  (channel picker + search, day separators,
  Export… via `NSSavePanel`, Reveal in Finder,
  Clear with confirmation, "Keep chat logs"
  toggle, keyboard-first: Tab order, Return
  submits the search, ⌘F focuses search, Escape
  closes).
- `Linkpoint/LinkpointApp.swift`: app-level
  `chatLogAdapter`, login follow (`setAccount` on
  the login change), the "chat-log" `WindowGroup`
  (720×560), and the Chat menu "Chat Log…"
  entry (⌃⌘L).
- `Linkpoint.xcodeproj/project.pbxproj`: three new
  files (IDs `...151` / `...152` / `...153`, next
  after the `...150` max): PBXBuildFile +
  PBXFileReference + group children + Sources
  phase.
- This record (`docs/MIRROR-CYCLE-340.md`).

## macOS decisions (D-C340-*)

- D-C340-1: persistence is a per-account FILE, not
  UserDefaults: `~/Library/Application
  Support/Linkpoint/ChatLogs/<sanitized-account>/transcript.log`,
  whose bytes ARE the trunk's tab-delimited line
  records (`timestampMs\tchannelKey\tchannelLabel\tsenderName\toutgoing\tmessage`;
  escaping verbatim `\`→`\\`, tab→`\t`,
  newline→`\n`, CR dropped; decode drops blank
  lines / <6 fields / bad timestamps, takes
  `parts[5]` and ignores extra fields). A
  transcript.log copied from Android decodes as-is;
  a file written here decodes on Android.
- D-C340-2: the account KEY is the macOS login
  fullName (like every other mac store — the AO /
  Macro / TextMode precedent); the directory NAME
  uses the trunk's `sanitizeKey` (lowercase,
  `[^a-z0-9._-]`→`_`, blank→`default`) — NOT the
  `MacAoSetFile.sanitizedAccount` rule (that one
  keeps case and only strips `/`, `\`, and control
  characters), so the same account maps to the same
  ChatLogs directory on both platforms. The trunk's
  `"<grid>_<name>"` account key is NOT used: the
  mac shell has no grid-keyed account string, and
  every mac store keys by fullName.
- D-C340-3: `channels()` is last-label-wins for a
  repeated key (the trunk's `LinkedHashMap`
  overwrites the value while keeping the first-seen
  position). Caught by the test vectors this cycle:
  the first draft kept the FIRST label — fixed in
  the code, not the check.
- D-C340-4: SYSTEM lines are skipped (the trunk's
  rule) and service-history rows (`history == true`)
  are skipped too: they are already durable in the
  ChatHistory per-resident archive, and the
  transcript log is the live-arrival log — skipping
  them also means a relog never re-appends service
  history into the transcript.
- D-C340-5: the outgoing-IM partner label uses a
  shell-side cache (filled from incoming IMs,
  `fromName` keyed by `sessionId`): the trunk's
  `session.knownName` helper does NOT exist in
  linkpoint-base (0 hits in the remote base tree),
  so there is no core call to make. An outgoing IM
  with no cached name falls back to "IM" — the
  trunk's own fallback.
- D-C340-6: `chatLogsEnabled` defaults true (the
  trunk's `Prefs` default), UserDefaults-backed
  (the `MacChatHistoryConsent.transcriptConsent`
  precedent). Off stops capture; the file already on
  disk is NOT deleted, and the window still shows
  what is stored. The watermark still advances
  while off, so turning it back on logs only NEW
  arrivals — the trunk's exact behaviour.
- D-C340-7: the window is a desktop `WindowGroup`
  + Chat menu entry (⌃⌘L) — the ChatHistory window
  precedent — not a sheet (the trunk's
  `ChatLogHistorySheet` has no macOS equivalent).
  No Simplified-mode hiding entry exists for it yet
  (a `MacViewerModeWindowEntry` case is follow-up),
  so it stays visible in both modes. Export writes
  the trunk's plain-text format through a Save
  panel (the asset-upload view's `NSSavePanel`
  precedent); Reveal in Finder selects the
  account's `transcript.log`. Clear deletes the
  file after confirmation; the live feed is
  untouched, so new arrivals log again at once.
- D-C340-8: group chat is resolved from the SAME
  `session.chat.value` poll (entries whose
  `sessionId` names a joined group per
  `groupStore.chats`) — the mac GroupChat adapter
  precedent — not a second collector over a
  `groupChat` flow (Android has one; the mac shell
  has no such flow, and the group adapter already
  reads group lines from `chat.value`). Kind is not
  checked for group membership, only `sessionId`
  (the GroupChat adapter precedent).

## Call point (specified, not faked)

No call site for ANY adapter's `attach` exists in
this tree yet (the `DockedLocalChatView` header
says so) — the session cycle is the future caller.
The session cycle attaches this adapter when a live
session exists, like the other adapters; until then
the window shows the file's contents only, and the
adapter holds no records. No call site is claimed.
`detach`/`resetOnDisconnected` clear the published
records with the session; the file stays on disk.

## Verification

- Android source re-read in full this cycle from
  fresh `a60b1d1c`-tree blobs (`ChatLogStore.kt`,
  `ChatScreen.kt`, `ViewerHost.kt` wiring,
  `Prefs.kt` chat-log half); the codec + channel
  map + watermark + gate were transcribed
  line-for-line against `ChatLogStore` /
  `ViewerHost.kt:490-557` / `Prefs.kt:571`.
- `swift_balance` (fixed Apple `vectors.py`,
  cycle-73 stack machine) BALANCED on all four
  touched Swift files (`MacChatLogStore.swift`,
  `MacChatLogSessionAdapter.swift`,
  `MacChatLogView.swift`, `LinkpointApp.swift`).
- Test vectors: an independent Python
  re-implementation of the KOTLIN codec + filter +
  export (`/tmp/c340-chatlog-vectors.py`, written
  from the Kotlin source, not from the Swift) — ALL
  31 PASS: sanitizeKey (8 cases incl. blank,
  `!!!`, mixed case, slashes), escape round-trip
  with backslash/tab/newline/CR (CR dropped, as
  the trunk does), unknown-escape and trailing-
  backslash unescape, malformed-line decode
  (blank / 5 fields / bad timestamp / 7 fields /
  non-`1` outgoing), channels order +
  last-label-wins + blank-label-falls-back-to-key,
  filter (case-insensitive, channel, combined,
  no-match), export header / count / line shape /
  `You` direction / trailing newline. Three
  first-draft failures were the CHECK's own errors
  (a round-trip expectation that kept the dropped
  CR, a swapped tuple order, a `bob`-matches-
  `Robert` assumption) — fixed in the check, not
  the code. One first-draft failure was REAL: the
  Swift `channels()` kept the FIRST label for a
  repeated key (D-C340-3) — fixed in the code.
- The Swift was traced against the vector battery
  by hand (no Swift compiler on this VM):
  `sanitizeKey` order (trim → lowercase en_US →
  replace → blank→`default`), `esc` replacement
  order (backslash first), `unesc` scan (unknown
  escape keeps the char, trailing backslash kept),
  decode (blank check, ≥6 fields, `parts[5]`,
  extras ignored), `filter` (trim + en_US
  lowercase, channel-then-query), export (header
  + count + blank line + one line per record,
  `en_US_POSIX` `yyyy-MM-dd HH:mm:ss`, system
  timezone like the trunk's `SimpleDateFormat`
  default). Every base symbol the adapter touches
  (`session.chat.value`, `ChatEntry.id/kind/
  fromId/fromName/text/sessionId/outgoing/
  timestampMs/history`, `groupStore.chats.value`,
  `GroupChatSession.name/joined`) is already used
  by an in-tree adapter — no new export shape is
  guessed; the adapter header lists them as the
  first-Xcode-build confirmation checklist.
- pbxproj referential validation: parens/braces
  balanced; new IDs `...151` / `...152` /
  `...153` present in all four places (build-file
  def + file-ref def + group child + Sources phase
  entry); 241 PBXBuildFile defs / 241 Sources
  phase entries with no missing fileRefs and no
  missing defs; 243 referenced fileRefs, 246 defs,
  no missing defs. The `...12E` lines were NOT
  touched (0 lines in the diff) — the pre-existing
  id collision (shared by `AdaptiveQuality.swift`
  and `ChatModernisationSessionAdapter.swift` in
  the remote head itself) stands exactly as
  before; coordinator's call, out of this chunk's
  scope.
- Base-seed untouched (U-67 in flight) — read-only
  verification of `ChatEntry` / `ChatKind` only.
  No WORK-QUEUE claim. No iOS code written or
  copied. Lock: Apple session 897 COMPLETE ~23:05
  CST — the shared Apple STATE.md was NOT edited
  by this leg (per convention) and the iOS
  checkout was not touched; all work is confined
  to mac-seed.
- No Xcode on this VM — Apple proof pending, as in
  prior cycles. No live-socket tests; no OpenSim
  leg needed (no session exists to drive). No
  downloads. Disk: 55 GB free at cycle start — AT
  the 55 GB floor. Source-only, nothing to clean
  from this leg's side.
- Disk at close: 55 GB free — AT the 55 GB floor, unchanged from cycle start. Source-only, nothing to clean from this leg's side.

## Pending / not claimed

- Session-cycle `attach` call site (see "Call
  point" above) — the world-view/session-cycle
  chunk's job; the adapter contract is specified.
- `MacViewerModeWindowEntry` case for the Chat Log
  window (Simplified-mode hiding) — follow-up.
- Day-separator polish is in; per-line date in the
  list is export-only.
- Xcode compile + on-device run — Apple proof
  pending (no Xcode on this VM).
- D243 NOT landed — untouched, as directed. The
  D307 gap is NOT claimed. The pre-existing
  `...12E` pbxproj id collision — coordinator's
  call, not fixed here.
- Base-seed untouched (U-67 in flight).

## Landing

- Local commit: `6dfd413e3d69b9c27c026bd3780e791b29edcde1`
  (tree `3cc1744b3bc3b371cda1239ede30192ce7bc33ca`)
- Remote commit: `cbf949dd4d0a1f63c36c561bdb8c916380babae7`
  (tree `3cc1744b3bc3b371cda1239ede30192ce7bc33ca` ==
  local tree; parent exactly `5322db51`; branch main
  now at `cbf949dd` — verified by fresh readback).
- Remote head before push: `5322db51` (tree
  `03e372152f5a42807a88d9b7b806ecbac339a8cd` ==
  local parent tree — push gate satisfied, re-read
  fresh immediately before pushing).
