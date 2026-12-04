# Mirror cycle 139 — macOS verification record (be19cf5b slice 2: chat modernisation)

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
folded in here (see "NOT landed" below).
Spec: `docs/CHAT-MODERNISATION-MACOS.md`.

## Remote verification (fresh reads, 2026-12-04 ~13:35–14:00 CST)

- macOS remote head at cycle start: `c9045426` (cycle-138 fill),
  tree `cc6c59f8` == local HEAD `b5f5892` tree — exact match, no
  drift. Re-read fresh immediately before pushing (see below).
- Lock: Apple session 605 complete ~13:18 CST — clear. No loop
  session in flight in the mac-seed tree (working tree clean
  except the 8 pre-existing untracked old
  `docs/MIRROR-CYCLE-*.md` files, left exactly as they are, not
  this cycle's to push). Base-seed untouched (U-67 in flight,
  Windows-loop Session 2 flag blocks base-seed ops). Disk 65 GB
  free — above the 55 GB floor. OpenSim up (HTTP 404 probe).
- The stranded macOS cycle-88 record commit `c40ef47` is still
  NOT pushed and NOT re-reported as new — same standing flag,
  Joe's go-ahead owed.

## What landed (macOS parameters throughout)

Code push sha: `b819b4642fa8fdcf799cbf4e3455da970a7b3871`
Local commit: `22946525c858a6c1d55dd232ebff764e5acd71f1`
Parent: `c9045426` (re-read fresh before pushing)
Tree: `f69a83423eb7dd98df796e8c38a876e29b4547c5` (remote tree == local tree — verified after the PATCH)

Files (9):

- `Linkpoint/ChatModernisation.swift` (new) — pure logic:
  `MacMentionDetector` (line-for-line port of the trunk's
  `MentionDetector`: name forms, whole-token case-insensitive
  match, longest-first, outgoing/history/self exclusions),
  `macMentionAttributedText` (mention runs strongly emphasised
  in the accent colour), `MacMentionCompletion` (keyboard-first
  `@token` completion: token at caret, first-name-first
  candidates capped at 8, apply replaces the token with
  "@Full Name ") + `MacMentionCompletionList` (arrow keys /
  Return / Tab / Escape, never takes focus),
  `MacGroupSnooze` (pure port: 1h / 8h / indefinite, prune,
  v1 serialize/parse) + `MacGroupSnoozeStore` (per-account
  UserDefaults JSON, `setAccount` follows the login),
  `MacTornOffConversations` (pure set logic) +
  `MacTornOffIMWindowManager` (one real `NSWindow` per detached
  partner: `NSHostingController`, 480×560, min 320×240, frame
  autosave per partner, `isReleasedWhenClosed = false`,
  close keeps the conversation detached) + placeholder view.
- `Linkpoint/ChatModernisationSessionAdapter.swift` (new) —
  the only file touching the framework: `attach(session:
  fullName:)`, `isMention`, `mentionAttributedText`,
  `shouldNotify` (false for history / outgoing / snoozed),
  snooze verbs, torn-off verbs, `detach()` closes every
  torn-off window. FIRST XCODE BUILD banner with the base
  pins (`ViewerSession.chat`, `ChatEntry` fields).
- `Linkpoint/LinkpointApp.swift` — app-level
  `chatModernisationAdapter` (@StateObject, account follows
  the login), Groups window passes its snooze store, new
  Conversations menu lists the detached partners (Bring to
  Front / Reattach).
- `Linkpoint/MacGroupChatView.swift` — "Snoozed" capsule on
  list rows (the trunk's `" [snoozed]"` tag, `Main.kt:1987`)
  + context menu (Snooze for 1 hour / 8 hours / until I turn
  it back on; Turn snooze back on) + Snooze menu in the detail
  header, sharing one `snoozeMenuItems` helper.
- `Linkpoint/DockedLocalChatView.swift` — @mention completion
  list above the composer (arrow keys move, Return / Tab
  accept, Escape dismisses until the draft changes;
  candidates from the transcript's senders) + mention
  highlighting in transcript lines when the session cycle
  supplies the full name (`mentionFullName`, nil until then).
- `Linkpoint.xcodeproj/project.pbxproj` — ids `...12D`
  (ChatModernisation.swift) and `...12E`
  (ChatModernisationSessionAdapter.swift) in build files,
  file references, group children, and the Sources phase.
- `docs/CHAT-MODERNISATION-MACOS.md` (new) — parity spec
  (F139.1–F139.9, D139-1–D139-9, V-CMM-1..10, base-surface
  pins, open items, scope guard).
- `README.md` — cycle-139 status paragraph.

## Verification

Vectors R48 in the fixed Apple `vectors.py` (no per-cycle
script file — the fixed-name rule): **29/0/0 tree-mode**
(5 trunk pins re-read from pc `c257520` + 3 mention goldens
+ 2 snooze goldens + 1 torn-off golden + 2 completion
goldens + 1 highlight check + store/manager/adapter/app/
views pins + 5 balance scans + pbxproj refs / uniqueness /
next-free id + spec + scope guard + meta-check). Two
first-run failures were harness arithmetic mistakes, not
file bugs: the apply-caret golden said 23 where the
inserted "@Kaleaon Resident " is 18 chars (caret 22), and
the highlight-span golden put the second "Kaleaon" at 17–24
where the text puts it at 18–25; corrected checks re-run
ALL PASS. Record-tree `--landed` (R48L) run after the fill
push — see the run log.

- OpenSim probe: HTTP 404 (grid listening).
- No Xcode compile — Apple proof pending (O139-1).
- No live session yet — no live mention, snooze, or torn-off
  leg is claimed; the adapter's `attach` is the session
  cycle's call (O139-2).

## Push verification (fill after push)

- Remote head re-read immediately before pushing:
  `c90454263162552d5000529ec9b35594384becb5`, tree
  `cc6c59f880d71f515e8e9ac6334ccc3e2a4d245a` == local parent tree
  — gate held, no race.
- Remote commit `b819b4642fa8fdcf799cbf4e3455da970a7b3871` created via the Git Database API
  (8 blobs, tree `f69a8342` == local tree, verified by the
  script before committing); ref-create 422 expected (branch
  exists), then PATCH 200.
- Remote head after PATCH re-verified: `b819b464`, tree
  `f69a8342`, parent exactly `c9045426`.
- Record commit sha: `377af390a8c1204dbd5a78e4a400a11a7f1f8328`
  (filled in the fill commit below).
- Fill commit sha: TBD.
