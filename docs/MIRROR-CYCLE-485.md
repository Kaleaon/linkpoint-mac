# Mirror cycle 485 (macOS): inline chat links + read-cursor unread badges

Android PR #276 (merge
`657a6a795310dd338934bfc2f67d0953744fc1b6`, feature head
`938f199d8da6d16181adf295cb8ba5a883e06536`, base
`d92d55df7a0a33e9bc695bebff4e8322c852df00`; 10 files —
ChatLinkParser +116, ChatLinkText +102, ViewerSession
+151/-29, Models ChatUnreadState +11, ViewerHost +26,
ChatScreen/Root wiring, ChatLinkParserTest +97,
ChatReadCursorTest +203, ChatLinkRenderingTest +89),
read exactly via gh_fetch.py. PR #246 (`b28b84cb`,
Spotless) is tooling-only, so #276 is the target; #223
(localization restore) not needed this cycle.

## Semantics (exact)

- `ChatLinkParser.parse`: `secondlife://`/`sl://`/`hop://`,
  `maps.secondlife.com/secondlife/…` and
  `(www.)slurl.com/secondlife/…` with or without scheme
  (bare form normalized to `https://`), and `http(s)://`
  web links validated by `LoadUrlValidator`. SLURLs go
  through the one `SlurlParser.parseUrl`. Trailing
  `. , ! ? ; : > " '` trimmed; `)`/`]` trimmed only when
  unbalanced (balanced-paren URLs survive).
- Click routing: SLURL → external-teleport confirmation,
  web → LoadURL caution modal. Wired into local/IM/group
  transcripts and the world chat mini-feed.
- `ChatUnreadState(local, imCounts, groupCounts)` derived
  from per-channel message-ID read cursors (local, per-IM
  session, per-group), recomputed on append/mute/mark-read.
  Excludes outgoing, self-echo, muted senders (mute is
  retroactive), and system lines (`trackUnread=false`).
  Legacy `unreadLocalChat`/`unreadImCounts`/
  `unreadGroupCounts` kept in sync. Badges on chat tab,
  sub-tabs, conversation rows.

## Landed (macOS translation, not a copy)

- `Linkpoint/MacChatLinkUnreadPolicy485.swift` — inline
  link parser (UTF-16 spans for NSTextView, segments
  covering the message), routing to teleport-confirm /
  web-caution / refuse, context-menu titles, hover
  tooltips, per-channel read cursors + unread state,
  sidebar/Dock badge text (99+ cap), auto-mark-read
  window policy. Desktop parameters: selectable text,
  pointer cursor + tooltip, right-click menu, keyboard
  focus + Return, VoiceOver link trait, sidebar + Dock
  badges, key-window auto-read — no tab bar, no Compose.
  Credited: cycle-74 `MacSlurlParser`,
  `MacSlurlDeepLink` confirm view,
  `MacNotification434.validateLoadUrl`/caution records.
- `Linkpoint/MacChatLinkUnreadPolicy485TestVectors.swift`
  — 10 pinned vector groups mirroring the Android tests.
- pbxproj IDs 250/251. UNVERIFIED-ON-APPLE (no Xcode);
  swift_balance `([],0)` x2 via vectors.py import form;
  python mirror of the parser PASS (9 cases).

## Defects recorded, not copied

1. `ViewerHost.openWebLinkCaution` falls back to the raw
   URL when validation fails, bypassing the validator it
   just ran. Mac: refuse.
2. Scheme regex matches mid-word (`xhttps://…` links the
   suffix); only the bare-host form has a boundary guard.
   Mac: boundary required for both.
3. Root badge is `maxOf(chatUnread.totalCount,
   unreadChatCount)` — two sources for one number can
   disagree and the larger wins silently. Mac: one
   derived state.
4. System-line exclusion lives in a side set
   (`nonUnreadLocalIds`) pruned on recompute; trim to
   1000 entries silently drops unread. Mac: flag on the
   entry; trim behaviour is host wiring to pin.
5. Cursors are session-only (reset on reconnect) and
   recompute is O(history) per message. Mac policy is
   value-typed so the host can persist cursors per
   account; persistence itself is catch-up.
6. Rendering test asserts source strings
   (`LinkifiedMessageText(`, `handleViewerUri`) that do
   not match the PR body's names — brittle; mac vectors
   pin behaviour instead.

## Catch-up

Host wiring: NSTextView/SwiftUI link styling + click/
context-menu/keyboard activation, teleport-confirm and
caution-sheet presentation, sidebar/Dock badge updates,
cursor persistence per account, Xcode vector run. Base:
ChatLinkParser + read-cursor model are shared-core
candidates (U-67).
