# Chat modernisation — macOS parity spec (mirror cycle 139)

Target: pc `be19cf5b` "Modernization pass 2: O7-a slice 1
(TOGGLE_HUD rename + alias, atomic layout save, saved viewport),
chat modernisation (@mentions, group snooze, torn-off IM),
inventory favourites + filter tabs, minimap range rings + camera
wedge, adaptive quality (DeltaFPS), whole-UI font scaling, O4 panel
migrations + PANELS launcher" (local twin `c257520` in
`~/workspace/linkpoint-repos-work/pc-seed`; 13 files, +1169/−40,
a 7-feature bundle). **This leg mirrors ONLY the chat
modernisation slice named second** — O7-a slice 1 landed in cycle
138, and inventory favourites, minimap, adaptive quality, font
scaling, and O4 panels are queued for later cycles and are NOT
folded in here.

Slice-2 source (all read from local twin `c257520`):

| Piece | Trunk file:line (pc `c257520`) |
|---|---|
| `ChatModern.kt` (190 lines, the whole slice) | `ChatModern.kt:1-190` |
| Mention detection (`MentionDetector`) | `ChatModern.kt:41-107` |
| Group snooze (`GroupSnooze`) | `ChatModern.kt:112-176` |
| Torn-off IM (`TornOffConversations`) | `ChatModern.kt:184-190` |
| Snooze state load + button | `Main.kt:1292-1295`, `:2009` |
| Snoozed tag in group list | `Main.kt:1987` |
| Snooze dialog (1h / 8h / indefinite) | `Main.kt:3726-3748` |
| Mention gate on render | `Main.kt:4326`, `:4458`, `:5735` |
| Torn-off render + detach/reattach | `Main.kt:4406`, `:4477`, `:4510-4539` |
| Trunk vectors | `SelfTest.kt:17629-17679` (V-CM-1..6) |

## Findings

- F139.1 — The trunk's pure logic needs NO base change: mention
  detection runs over the core's existing `ChatEntry` fields
  (sender name, text, outgoing/history flags), snooze is a
  bridge notification preference (the base pushes no
  notifications of its own), and the torn-off registry is window
  bookkeeping. The macOS leg likewise needs no base change —
  base-seed is read-only this cycle (U-67 in flight;
  Windows-loop Session 2 flag blocks base-seed ops).
- F139.2 — Mention semantics (official viewer 26.5 / Firestorm):
  whole-token, case-insensitive, against the resident's name
  forms (full name, first name, last name unless the generic
  "Resident"), bare or '@'-prefixed, longest form first;
  substrings inside a longer word never count ("Kaleaons" is not
  a mention of "Kaleaon"); a mention may only start at a token
  boundary. `isMentionFor` excludes outgoing, history, and
  self lines. Ported field for field into
  `MacMentionDetector` (`ChatModernisation.swift`).
- F139.3 — The trunk has NO composer completion: the bridge
  renders mentions, it does not complete them. Keyboard-first
  completion is the macOS form of the feature, built on the same
  detector: typing `@ka` offers the nearby residents whose
  names start with the token (first-name matches first, then
  full-name matches, at most 8). Candidates come from the local
  transcript's senders — real nearby residents, never invented.
  The caret is taken at the end of the draft (the typing case);
  editing mid-draft offers no completion.
- F139.4 — Snooze durations are the Catznip pattern: 1 hour, 8
  hours, until turned back on. The trunk persists per account in
  a properties file (`linkpoint-group-snooze-<grid>-<user>
  .properties`, v1 format `# linkpoint-group-snooze v1` +
  `uuid=untilMs` lines, fail-open load, atomic save). The macOS
  leg persists per account in UserDefaults JSON
  (`app.linkpoint.mac.groupSnooze.<account>`, the
  AnimeshSettingsStore pattern) but keeps the trunk's v1
  `serialize` / `parse` as the interchange shape, so a snooze
  file written by the PC bridge reads identically here.
- F139.5 — Snooze silences the surface, not the chat: a snoozed
  group's lines still render in the transcript; they raise no
  unread / notification surface. The trunk shows the tag
  `" [snoozed]"` in the group list (`Main.kt:1987`); macOS shows
  a "Snoozed" capsule in the Groups list row plus the label
  ("Snoozed until 14:32" / "Snoozed until turned back on").
- F139.6 — Torn-off IM on the trunk is a detached Swing frame
  rendering the same transcript (`Main.kt:4406-4539`); on macOS
  it is a REAL separate `NSWindow` per detached partner (the
  desktop form of the feature, not a sheet): own frame autosave
  name (per-window state), own Conversations-menu entry (Bring
  to Front / Reattach), own close. Closing a window keeps the
  conversation detached — reattach is an explicit menu act.
- F139.7 — No 1:1 IM transcript view exists in the mac tree yet
  (only history + group chat). The torn-off window therefore
  opens with an honest placeholder body ("the 1:1 IM transcript
  view lands with the session cycle") and the session cycle
  swaps in the real transcript when the IM view lands. The
  Detach action itself lives in that IM view, not in the menu —
  the menu only lists, fronts, and reattaches.
- F139.8 — Group ids in the mac shell are canonical lowercase
  UUID strings (`MacGroupChatSession.id`); the trunk's `Uuid`
  snooze keys are the same ids in string form. Snooze parse
  validates them with the existing `macIsCanonicalUuid`
  (`ChatHistory.swift`).
- F139.9 — The session cycle owns `attach` for every adapter in
  this tree (no call site exists yet, D126-O2-10). The
  modernisation adapter follows the same rule: `attach(session:
  fullName:)` takes the live `ViewerSession` and the resident's
  full name, and `detach()` drops the session and closes every
  torn-off window. The snooze store and the torn-off manager
  work per account WITHOUT a session, so the Groups list and the
  Conversations menu are live before login.

## Decisions

- D139-1 — @mentions: `MacMentionDetector` is a line-for-line
  port of the trunk's `MentionDetector` (same name forms, same
  boundary rule, same longest-first order, same exclusions).
  Kotlin `regionMatches(ignoreCase:)` becomes a lowercased
  character-array compare; Kotlin UTF-16 offsets become Swift
  character offsets converted back to `String.Index` at the
  boundary. The trunk's six selftest vectors (V-CM-1..6) are
  re-expressed as the R48 Python mirrors below.
- D139-2 — Mention completion is macOS-only (no trunk
  counterpart): `@token` at the caret, candidates from the
  transcript's senders, arrow keys move, Return / Tab accept,
  Escape dismisses (suppressed until the draft changes). Tab
  accepts when the list is visible and otherwise moves focus —
  standard macOS behaviour, never trapped in the list. The list
  never takes focus.
- D139-3 — Mention highlight: `macMentionAttributedText`
  returns the text with mention runs strongly emphasised in the
  accent colour. The local transcript renders through it when
  the session cycle supplies the full name; until then it
  renders unstyled (nil full name = no highlight, never a
  guessed name).
- D139-4 — Snooze: `MacGroupSnooze` ports the trunk's pure
  functions (`isSnoozed` / `snooze` / `unsnooze` /
  `pruneExpired` / `serialize` / `parse`) with String group ids;
  `MacGroupSnoozeStore` owns per-account UserDefaults JSON
  persistence with `setAccount` following the login (the
  AnimeshSettingsStore pattern). The snooze gate lives in the
  adapter (`shouldNotify` — false for history / outgoing /
  snoozed, true otherwise).
- D139-5 — Snooze UI: the Groups list row carries the "Snoozed"
  capsule + a context menu (Snooze for 1 hour / 8 hours / until
  I turn it back on; Turn snooze back on when snoozed), and the
  detail header carries a Snooze menu with the same items. The
  store is injected from the app level; nil store hides the
  controls rather than acting on nothing.
- D139-6 — Torn-off IM: `MacTornOffIMWindowManager` opens one
  real `NSWindow` per detached partner
  (`NSHostingController`, 480×560, min 320×240, frame autosave
  `linkpoint-torn-off-im-<sanitized-partner-id>`), tracks the
  detached set per account in UserDefaults JSON
  (`app.linkpoint.mac.tornOffIM.<account>`), and closes windows
  on log out while keeping the set (the menu offers them back
  after the next login). Closing a window does NOT reattach.
- D139-7 — The Conversations menu (app menu bar) lists the
  detached partners with Bring to Front / Reattach. It never
  claims a live transcript: the window body is the honest
  placeholder until the IM view lands (F139.7).
- D139-8 — No base write, no WORK-QUEUE claim, no iOS code, no
  macOS code in the iOS repo. The stranded macOS cycle-88
  record commit `c40ef47` stays NOT pushed and is NOT
  re-reported as new (same standing flag, Joe's go-ahead owed).
- D139-9 — The group composer does NOT get mention completion
  in this leg: the local chat composer is the wired one. The
  group composer reuses the same `MacMentionCompletionList`
  when the session cycle wires it (same candidates shape —
  group members from the session adapter's roster).

## Base surface (read-only, base-seed HEAD `9ab9dd4`)

| Symbol | Pin |
|---|---|
| `ChatEntry` (`Models.kt:9-38`) | `id` Long, `fromId` Uuid?, `fromName` String, `text` String, `chatType` Int (0/1/2), `sessionId` Uuid? (group id for group chat), `outgoing` Bool, `timestampMs` Long, `offline` Bool, `history` Bool |
| `ViewerSession.chat` (`ViewerSession.kt:110`) | `StateFlow<List<ChatEntry>>` — the flow the local + group adapters already read |
| `ViewerSession.chatHistoryEntries` / `chatHistoryStore` | Unchanged — history rows never count as mentions (the `history` flag) |

## Files

- `Linkpoint/ChatModernisation.swift` (new) — pure logic:
  `MacMentionDetector` + `MacMentionableLine` +
  `macMentionAttributedText`, `MacMentionCompletion` +
  `MacMentionCompletionList`, `MacGroupSnooze` +
  `MacGroupSnoozeStore`, `MacTornOffConversations` +
  `MacTornOffIMWindowManager` + placeholder view.
- `Linkpoint/ChatModernisationSessionAdapter.swift` (new) —
  the only file touching the framework: `attach(session:
  fullName:)`, `isMention`, `mentionAttributedText`,
  `shouldNotify`, snooze verbs, torn-off verbs.
- `Linkpoint/LinkpointApp.swift` — app-level
  `chatModernisationAdapter` (@StateObject, account follows
  the login), Groups window passes its snooze store,
  Conversations menu lists the detached partners.
- `Linkpoint/MacGroupChatView.swift` — "Snoozed" capsule +
  context menu on list rows, Snooze menu in the detail header.
- `Linkpoint/DockedLocalChatView.swift` — @mention completion
  list above the composer (arrow keys / Return / Tab / Escape)
  + mention highlighting when the full name is supplied.
- `Linkpoint.xcodeproj/project.pbxproj` — ids `...12D`
  (ChatModernisation.swift) and `...12E`
  (ChatModernisationSessionAdapter.swift) in build files,
  file references, group children, and the Sources phase.

## Vectors (V-CMM-1..10)

| # | Check |
|---|---|
| V-CMM-1 | @full name, @first name, bare first name match with word boundaries (trunk V-CM-1) |
| V-CMM-2 | Substring of a longer word + generic last name "Resident" never match (trunk V-CM-2) |
| V-CMM-3 | `isMentionFor` excludes outgoing, history, self lines (trunk V-CM-3) |
| V-CMM-4 | Timed snooze live before expiry / dead after; indefinite never expires; unsnooze clears (trunk V-CM-4) |
| V-CMM-5 | Prune drops expired timed snoozes, keeps indefinite; serialize/parse round-trips (trunk V-CM-5) |
| V-CMM-6 | Torn-off detach/reattach/prune set logic (trunk V-CM-6) |
| V-CMM-7 | Completion: token at caret, candidates (first-name first, max 8), apply replaces token with "@Full Name " |
| V-CMM-8 | Completion edge cases: "@" inside a word/email is not a token; empty token lists nobody; Tab/Return accept, Escape dismisses |
| V-CMM-9 | Mention highlight: only mention runs emphasised; no full name = unstyled |
| V-CMM-10 | Snooze store + torn-off manager persistence shape (per-account keys, JSON round-trip, autosave names) |

## Verification

Vectors R48 in the fixed Apple `vectors.py` (no per-cycle
script file — the fixed-name rule): tree-mode + record-tree
`--landed` (numbers filled after the push, in
`docs/MIRROR-CYCLE-139.md`).

- OpenSim probe: HTTP 404 (grid listening).
- No Xcode compile — Apple proof pending.
- No live session yet — no live mention, snooze, or torn-off
  leg is claimed; the adapter's `attach` is the session
  cycle's call.

## Open items

- O139-1 — First Xcode build (O-SL-1): confirm the module
  name, `ViewerSession.chat` export, `ChatEntry` field
  spellings (`fromId` / `sessionId` optional Uuid,
  `history` plain Bool), `Uuid.fromString` form.
- O139-2 — Live session attach: the session cycle calls
  `attach(session:fullName:)` and passes the full name into
  the local chat view (`mentionFullName`) so transcript
  mentions highlight.
- O139-3 — Group composer mention completion (D139-9):
  reuse `MacMentionCompletionList` with group-member
  candidates from the session adapter's roster.
- O139-4 — 1:1 IM transcript view: replaces the torn-off
  placeholder body and owns the Detach action (F139.7).
- O139-5 — Unread badge wiring: `shouldNotify` is the gate;
  the unread-count surface that consumes it lands with the
  session cycle's notification work.
- O139-6 — Snooze expiry refresh: the "Snoozed" capsule is
  evaluated at render time; a timer-driven refresh lands with
  the session cycle's list work if the staleness matters.

## NOT landed (scope guard)

NOT folded in from the `be19cf5b` bundle: O7-a slice 1
(cycle 138), inventory favourites + filter tabs, minimap
range rings + camera wedge, adaptive quality (DeltaFPS),
whole-UI font scaling, O4 panel migrations + PANELS
launcher. None of those files were touched; no iOS code was
written; base-seed was not modified.
