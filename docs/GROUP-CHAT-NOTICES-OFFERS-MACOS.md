# Group chat sessions, group notices, and pending offers — macOS

Mirror cycle 82 — the macOS shell-side piece of Android PR #5
("feat: group chat sessions, group notices, and interactive
pending offer cards", merged on Linkpoint-Android main as
`0637ec86`, parents `1440e2c4` + `92215f6c`, 2026-12-02
14:37:27 CST; 13 files, +2467/−108). It had never been mirrored
to any shell before this cycle.

## What PR #5 is

Three linked pieces, all in the Android trunk:

1. **Group chat sessions** — a `Groups` tab beside `Local` /
   `Messages`; sessions start lazily on demand when a group
   conversation is opened, group messages stay separate from
   1-to-1 resident IMs, at most 16 active sessions (LRU
   eviction), 500 lines kept per session.
2. **Group notices** — received notices (`IM_GROUP_NOTICE`,
   dialog 32) as cards with sender / subject / body, one-tap
   inventory-attachment accept/decline (dialogs 33/34), and
   `.ics` calendar export for event-like notices; archived
   notice summaries per group (`GroupNoticesListReply`, Low 59)
   with per-notice fetch (dialog 37).
3. **Interactive pending offer cards** — the banner for teleport
   lures (22), friend requests (38), inventory offers (4 / 9)
   and group invitations (3, with the L$ enrollment fee shown
   upfront), each with Accept / Decline.

## The core half lives in the trunk, not in base

PR #5's core half is in the ANDROID TRUNK core
(`core/.../ViewerSession.kt`, `model/Models.kt`,
`net/Messages.kt`), not in linkpoint-base commonMain. NO base
work this cycle (U-67 in flight; Windows-loop Session 2 flag
blocks base-seed ops). The macOS piece wires against the base
surface that ALREADY exists — which, for this feature, is
nearly complete (the PC bridge already calls the group-notices
API). Where the trunk core has no base equivalent, the
divergence is recorded below as a base follow-up — NOT claimed
or landed as base work, NOT re-implemented in Swift.

### Base surface used (all verified in base-seed, read-only)

| Base symbol | Location | Used for |
|---|---|---|
| `ViewerSession.groups` | ViewerSession.kt:165 | our groups (`GroupInfo`) |
| `ViewerSession.chat` | ViewerSession.kt:110 | group lines: entries whose `sessionId` is a group id |
| `ViewerSession.offers` | ViewerSession.kt:169 | pending offers queue |
| `ViewerSession.groupStore` | ViewerSession.kt:261 | `chats` / `notices` / `noticeLists` / `invites` flows |
| `GroupStore.chats` | GroupStore.kt:50-52 | joined sessions (`GroupChatSession`) |
| `GroupStore.notices` | GroupStore.kt:32 | full notices, dedup by id |
| `GroupStore.noticeLists` | GroupStore.kt:37 | archived summaries |
| `GroupStore.invites` | GroupStore.kt:53-55 | chat-session invitations |
| `openGroupChat` | ViewerSession.kt:3736 | lazy session start (dialog 15) |
| `sendGroupChat` | ViewerSession.kt:3743 | send (dialog 17) |
| `leaveGroupChat` | ViewerSession.kt:3753 | leave (dialog 18) |
| `acceptGroupChatInvite` / `dismissGroupChatInvite` | ViewerSession.kt:3765 / 3788 | invitations |
| `requestGroupNotices` / `requestGroupNotice` | ViewerSession.kt:3793 / 3799 | archived list / one full notice |
| `sendGroupNotice` | ViewerSession.kt:3810 | post a notice (dialog 32, `subject\|body`) |
| `setGroupAcceptNotices` | ViewerSession.kt:3934 | notices on/off + list-in-profile |
| `acceptOffer` / `declineOffer` | ViewerSession.kt:4823 / 4856 | offer answers |
| `respondToGroupNoticeAttachment` | ViewerSession.kt:4897 | notice attachment (dialogs 33/34) |
| `GroupInfo` / `GroupNoticeSummary` / `GroupNoticeAttachment` / `GroupNotice` / `GroupChatSession` / `GroupChatInvite` / `PendingOffer` | Models.kt:147 / 191 / 197 / 204 / 210 / 217 / 288 | the models the adapter maps |

### Trunk symbols mirrored (merge 0637ec86, files in /tmp/c82-ref/android/)

| Trunk symbol | Location | macOS form |
|---|---|---|
| `MAX_ACTIVE_GROUP_SESSIONS = 16` | ViewerSession.kt:70 | `macMaxActiveGroupSessions` (MacGroupChat.swift) |
| `MAX_GROUP_NOTICES = 100` | ViewerSession.kt:73 | `macMaxGroupNotices` |
| `MAX_GROUP_CHAT_PER_SESSION = 500` | ViewerSession.kt:76 | `macMaxGroupChatPerSession` |
| `PendingOffer` + `InventoryOffer` / `GroupInvitation` | Models.kt:145 / 169 / 187 | `MacPendingOffer` (+ kind enum) |
| `assetTypeLabelFor` | Models.kt:201 | `macAssetTypeLabelFor` (verbatim table) |
| `GroupChatEntry` | Models.kt:223 | `MacGroupChatEntry` |
| `NoticeAttachmentState` | Models.kt:233 | `MacNoticeAttachmentState` |
| `GroupNotice` | Models.kt:236 | `MacGroupNotice` |
| `ImDialog` | Messages.kt:17 | `MacImDialog` |
| `Ics.looksLikeEventNotice` / `fromGroupNotice` | Ics.kt (new in PR #5) | `macGroupNoticeLooksLikeEvent` / `macIcsTextForNotice` |
| `GroupsChat` (lazy join, transcript, notices toggle, Leave) | ChatScreen.kt | `MacGroupChatView` detail |
| `GroupNoticeCard` | InfoScreens.kt | `MacGroupNoticeCardView` |
| `PendingOffersBanner` | InfoScreens.kt | `MacPendingOfferCardView` |
| `GroupsScreen` (rows, notices section, filter) | InfoScreens.kt | sidebar + notices panel |
| `GroupChatAndOffersSourceTest` | app test, 42 lines | the cycle-82 vectors (Part J) |

## macOS translation (DIFFERENT PARAMETERS RULE)

| Android (phone) | macOS (desktop) |
|---|---|
| `Groups` tab beside `Local` / `Messages` | `Groups` window (WindowGroup `groups`, 900×640), Window menu entry (Ctrl+Cmd+G), session-screen button |
| Tap a row to open; Back button to return | Source list + detail (`NavigationSplitView`); Escape closes the session (`.cancelAction`) |
| Composer + send button; 48 dp touch targets | TextField + Send; Return sends (`.onSubmit` / `.defaultAction`); Tab order is the natural focus order |
| Notices toggle inside the session view | Notices toggle in the detail header; filter picker (All / per group); archived summaries in a disclosure group with per-notice Fetch |
| `.ics` share via Android share sheet | `.ics` save via `NSSavePanel` (plain AppKit) |
| Offer banner overlaid in Root | Offer cards at the top of the session detail, paged at 25 (script dialogs stay in the dialog sheet — cycle 37, as in the trunk) |
| `ChatSessionRequest` cap for invites | Same cap, via base `acceptGroupChatInvite` |
| Group profile / charter dialog | Not in this cycle — the Groups window shows name + notices state only (F82-O-1) |

## Files landed

- `Linkpoint/MacGroupChat.swift` (new) — pure models + pure
  logic: caps, `MacImDialog`, asset-type labels,
  `MacGroupChatEntry` / `MacGroupChatSession` / `MacGroupNotice`
  (+ summary) / `MacPendingOffer` (+ kind) / `MacGroupChatInvite`,
  merge/dedup/eviction functions, event heuristic + `.ics`
  builder + file-name slugging. No `LinkpointBase` import.
- `Linkpoint/MacGroupChatSessionAdapter.swift` (new) —
  `ObservableObject`, 1 s poll (the filter-log precedent),
  `attach(session:)` / `detach()` / `resetOnDisconnected()`,
  selection + per-group drafts, all chat / notice / invite /
  offer verbs against the base surface above. FIRST XCODE
  BUILD banner lists every export spelling to confirm.
- `Linkpoint/MacGroupChatView.swift` (new) — `MacGroupChatView`
  (source list + transcript + composer + notices panel +
  offers), `MacGroupNoticeCardView`, `MacPendingOfferCardView`,
  `MacComposeNoticeView`, `macGroupNoticeDate`.
- `Linkpoint/LinkpointApp.swift` — `@StateObject
  groupChatAdapter`, `WindowGroup(id: "groups")`, Window menu
  `Groups` entry (Ctrl+Cmd+G), session-screen wiring.
- `Linkpoint/SessionView.swift` — `groupChatAdapter`
  parameter, `Groups` button (Ctrl+Cmd+G, shows the status
  line in its help), Log Out reset.
- `Linkpoint/ViewerMode.swift` — `MacViewerModeWindowEntry.groups`
  case (the window-entry registry; Groups hides in Simplified
  mode like Chat History).
- `Linkpoint.xcodeproj/project.pbxproj` — the three new files,
  ids `…F4`/`…F5`/`…F6` (build-file `…00010001…`, file-ref
  `…00030003…`; F3 was the live max from cycle 81).
- `docs/MIRROR-CYCLE-82.md` — the cycle record.

## Base follow-ups (NOT landed, NOT worked around)

- **F82-B1 — base `GroupNotice` carries no attachment state.**
  The trunk's `NoticeAttachmentState` (AVAILABLE / ACCEPTED /
  DECLINED, Models.kt:233) has no base equivalent (base
  Models.kt:204 has `attachment: GroupNoticeAttachment?` and
  nothing else). The adapter tracks accept/decline locally in
  `acceptedNoticeIds` / `declinedNoticeIds` — this session only.
  A relogin shows AVAILABLE again, and the card says so. The
  base half is a `GroupNotice` state field (or a store-side
  answered-set) in commonMain.
- **F82-B2 — trunk core types have no base equivalent.**
  Trunk `GroupChatEntry` (per-line history, Models.kt:223) vs
  base `ChatEntry` filtered by `sessionId`; trunk
  `GroupNotice` (flat attachment fields + `timestampMs`) vs
  base `GroupNotice` (`timestampSec` + `GroupNoticeAttachment`
  struct); trunk `PendingOffer.InventoryOffer` /
  `GroupInvitation` vs base `PendingOffer.Inventory` /
  `GroupInvite` (same wire dialogs 4/9 and 3, different type
  names; base `GroupInvite` also carries no group name — the
  adapter resolves it from the groups list). The adapter maps
  all of these; the base half is a naming/shape alignment, not
  a shell concern.
- **F82-B3 — base keeps no caps.** Trunk bounds active sessions
  (16, LRU eviction), retained notices (100), and lines per
  session (500). Base `GroupStore` / `chat` are unbounded. The
  shell caps presentation only (`macGroupChatMerge` /
  `macGroupNoticeMerge` / `macGroupSessionEvictionOrder`).
  The base half is bounding the stores.
- **F82-B4 — base has no notice `.ics` export.** The trunk's
  `Ics.kt` (new in PR #5) is trunk-core; the shell builds the
  text pure in `MacGroupChat.swift`. If the base ever gains an
  ICS builder, the shell should use it instead.

## Divergences found while mirroring (recorded, not papered over)

- **D82-1 — leave is 18 under two names.** Trunk
  `SESSION_LEAVE = 18` (Messages.kt); base `SESSION_DROP =
  18` (Messages.kt:44). Same wire byte; the shell sends 18 via
  base `leaveGroupChat`. Both names are kept in `MacImDialog`
  with the note.
- **D82-2 — base `sendGroupChat` appends an optimistic line
  and requires an open session; trunk `sendGroupChat` starts
  the session lazily.** The adapter selects (which opens) before
  sending, so the difference never bites the UI — but a direct
  `sendGroupChat` call on a never-opened group would send into
  a session the simulator never confirmed. Noted here.
- **D82-3 — base `GroupInvite.fee` is the same L$ fee the trunk
  decodes from the binary bucket** (trunk
  `parseGroupInvitationBucket`, Messages.kt) — the banner's
  upfront fee line is the same number on both sides.
- **D82-4 — the trunk's offline-invitation cap path
  (AcceptGroupInvite / DeclineGroupInvite caps) exists in base
  (`PendingOffer.GroupInvite.offline`) but the adapter does not
  special-case it** — base `respondToGroupInvite` handles it.
  No shell work needed.

## Open items

- **O-82-1 — first Xcode build pins.** The adapter's banner
  lists every `LinkpointBase` export spelling to confirm
  (flows, `GroupStore` maps, verb labels, `Uuid.parse`,
  Kotlin Int → Int32). No Xcode on this VM — Apple proof
  pending, as with every macOS cycle.
- **O-82-2 — notice attachment picker (F82-O-2).** Compose
  posts subject + body only; the base `sendGroupNotice` takes
  an optional inventory item id, but there is no picker UI yet.
- **O-82-3 — group profile / charter / members / roles.**
  Android's `GroupsScreen` opens a group detail (charter,
  notices, title tag). The macOS window shows name + notices
  state only; profile/members/roles are a later cycle (base
  already has `requestGroupProfile` / `profiles` / `roles` /
  `members`).
- **O-82-4 — no live group-chat leg.** Needs a live session +
  a group — Joe-gated. Local OpenSim probe only (grid
  answering HTTP 404).
- **O-82-5 — `AreaSearchSessionAdapter`'s `Uuid.fromString`
  with `if let`.** Found while writing the adapter: the
  throwing `fromString` (base Uuid.kt:76) cannot be the
  optional the `if let` expects — the failable `parse`
  (Uuid.kt:80) is the correct call. Flagged for the first
  Xcode build; this cycle's adapter uses `parse` throughout.
- **O-82-6 — session-cycle attach.** Like `dialogAdapter` /
  `chatHistoryAdapter` today, nothing in the tree calls
  `groupChatAdapter.attach(session:)` yet — the session cycle
  (20-min loop / main session) is the caller. Until then the
  window honestly reads no-session.
