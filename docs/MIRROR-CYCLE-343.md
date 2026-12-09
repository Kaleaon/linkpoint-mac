# Mirror cycle 343 — PresenceAndLogsUi presence half + alt switcher (macOS)

The PresenceAndLogsUi half of Android `a60b1d1c`
("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106 "Linkpoint 2.0.4"). Cycle 337
mirrored its theme data (remote mac `b6b3b394`
record); cycle 338 mirrored its movement half
(remote mac `29206c3c`); cycle 339 mirrored its D261
AO half (remote mac `1c5cac4b` + record `5322db51`);
cycle 340 mirrored its ChatLogStore half (remote mac
`cbf949dd` + record `ae3db393`); cycle 341 mirrored
its SavedAccountProfiles half (remote mac `c17397e7`
+ record `5c4aed28`); cycle 342 mirrored its
InventoryShoppingToolsUi half (remote mac `f380fb50`
+ record `e990bd4e`); this cycle takes the
PresenceAndLogsUi half only — Online / Away / Busy
presence + auto-replies + Busy teleport auto-decline
+ the multi-account alt switcher. The ChatLogHistorySheet
third of that file is cycle 340 (MacChatLogView) and
is NOT re-mirrored here. The rest of `a60b1d1c`
(QuickPrefsDrawer, login changes, WorldScreen rework,
core ViewerSession changes) is NOT mirrored here —
queued follow-ups for cycles 344+. D243 NOT landed —
untouched, as directed. The D307 gap is NOT claimed.

## Android source (verified this cycle, not trusted from the brief)

- `core/.../tools/PresenceAndAo.kt`, blob
  `983ef37b09264cc763f6e77f8c6354d93495f57d`
  (454 lines, 17,013 B) — fetched fresh from the
  `a60b1d1c` tree (`ac97d8af`, 761 entries, not
  truncated) via the GitHub API this cycle and read
  in full. `PresenceStatus` (ONLINE / AWAY / BUSY +
  AWAY_ANIM_ID `fd037134-85d4-f241-72c6-4f42164fedee` /
  BUSY_ANIM_ID `efcf670c-2d18-8128-973a-034ebc806b67`),
  `PresenceConfig` (defaults verbatim),
  `PresenceAutoReplyPolicy` (10-minute per-sender
  cooldown, 256-sender cap, suppression rules).
- `core/.../ViewerSession.kt`, blob
  `f43ea556c8de61372c75d2bcd7fb547f9c09f111`
  (287,671 B) — fetched fresh; `presenceConfig`
  (:248-250), `setPresence` (:3617-3636),
  `updatePresenceConfig` (:3638-3652), the auto-reply
  send (:1777-1802, dialog BUSY_AUTO_RESPONSE), the
  Busy lure decline (:1904-1921, dialog DENY_LURE),
  the AgentControl.AWAY flag (:5958-5959).
- `core/.../net/Messages.kt`, blob
  `d32489fcaa114c7511c43e518290b1b5991925df`
  (100,567 B) — fetched fresh; `ImDialog`:
  BUSY_AUTO_RESPONSE = 20, LURE_USER = 22,
  ACCEPT_LURE = 23, DENY_LURE = 24 (the official
  viewer's `EInstantMessage` in `llinstantmessage.h`).
- `app/.../ViewerHost.kt`, blob
  `a545103611e0f825089b4340a1482bfd01ddaf7e`
  (85,979 B) — fetched fresh; `setPresenceStatus` /
  `updatePresenceSettings` (:1585-1605) and the launch
  restore (:459-465, status ONLINE).
- `app/.../data/Prefs.kt`, blob
  `10a46f9e9f8f4fd48556c54624927d67a1461fd9`
  (31,367 B) — fetched fresh; `awayMessage` /
  `busyMessage` / `busyAutoDeclineTp` (:576-590, keys
  `presence_away_message` / `presence_busy_message` /
  `presence_busy_auto_decline_tp`, 500-char cap).
- `app/.../ui/PresenceAndLogsUi.kt`, blob
  `71e9341289f48547fdc7451ec39af423a06b73b0`
  (765 lines, 32,749 B) — fetched fresh and read in
  full: `PresenceStatusChip`, `PresenceSettingsDialog`,
  `ChatLogHistorySheet` (:243-573, cycle 340),
  `AltAccountSwitcherDialog` (+ `SavedAccountRow`),
  and the MoreScreens profile dot (MoreScreens.kt
  blob `4af3a131…`, :234, :298-301, :359).
- Call sites (all five call-site blobs fetched fresh
  and grepped): Root.kt blob `18fa1635…` (110,022 B)
  — AltAccountSwitcherDialog :894,
  PresenceSettingsDialog :901; ChatScreen.kt blob
  `f69abc41…` (34,021 B) — PresenceStatusChip :112,
  PresenceSettingsDialog :140, ChatLogHistorySheet
  :146; WorldScreen.kt blob `005e1121…` (112,775 B)
  and PeopleScreens.kt blob `4f540701…` (61,276 B)
  — no direct mounts (the chip rides the shared
  top bar / ChatScreen there).
- `core/.../PresenceAndAoTest.kt`, blob
  `314f09501426120e3d0b12e7bed0a2e219626d64`
  (8,234 B) — fetched fresh; the policy test
  (:23-57) is the vector source for this cycle's
  check.

## macOS decisions (D-C343-*)

- D-C343-1: `MacPresence.swift` is a verbatim Swift
  port of the trunk's `PresenceStatus` /
  `PresenceConfig` / `PresenceAutoReplyPolicy`
  (the Android CORE module — linkpoint-base has
  NONE of it). Labels, defaults, the 10-minute
  cooldown, the 256-sender cap, and the suppression
  rules are the trunk's, word for word. Trim is
  `whitespacesAndNewlines` (identical to Kotlin
  `trim()` on ASCII).
- D-C343-2: the Away / Busy animation UUIDs come
  from the in-tree `MacBuiltInAnimations` table
  (`away` / `doNotDisturb`), itself verified
  against the official viewer's
  llanimationstates.cpp — the same UUIDs the
  trunk's `PresenceStatus` companions carry. No new
  UUID literal is introduced here. (Base ALSO
  carries them: `BuiltInAnimations.AWAY` /
  `DO_NOT_DISTURB`, AnimationOverride.kt:135-136 —
  the shell table is the verified-in-tree copy.)
- D-C343-3: the LIVE arm — auto-reply sends, Busy
  lure declines, and the AgentControl.AWAY flag on
  agent updates — is BASE-BLOCKED (B343-1..B343-3
  below). The adapter applies what the shell CAN
  do (the Away / Busy animation sync through the
  public `startAnimation` / `stopAnimation` pair,
  guarded on the core's connected state) and says
  plainly what waits on base — it never fakes a
  send. The settings window carries the same note
  in plain words.
- D-C343-4: persistence keys match the trunk's
  `Prefs` keys verbatim in UserDefaults, with the
  trunk's 500-character cap. Status itself is NOT
  persisted — the trunk restores ONLINE on every
  launch, and so does this shell.
- D-C343-5: the ChatLogHistorySheet third of
  PresenceAndLogsUi.kt is cycle 340 (MacChatLogView)
  and is NOT touched here.
- D-C343-6: mounts are macOS parameters, not an
  Android copy: the Presence window + the Switch
  Alt window (Window menu entries, the chat-log
  precedent), and a presence button in the session
  scaffold's window-button row (the trunk's
  ChatScreen chip, translated). The docked-root
  header chip is a follow-up — the docked header
  lives in DockedSessionWindow, out of this chunk's
  scope. Both Window-menu entries need a session
  (the trunk's dialogs need a host); no keyboard
  shortcuts (⌃⌘L is the chat log, ⌃⌘A is Area
  Search — no free chord nearby).
- D-C343-7: the alt switcher reads
  `LoginViewModel.savedAccounts` (cycle 341) and
  calls its `switchToSavedAccount` /
  `removeSavedAccount` — the cycle-341 gates
  (Keychain hash + per-grid ToS) are reused, not
  re-implemented. The key icon means a Keychain
  hash exists (the trunk's `savedPassword`
  non-empty check). Active = saved name + grid
  match the live login, case-insensitive (the
  cycle-341 identity rule).
- D-C343-8: no Swift test file ships in the repo
  (no test target exists — the ENABLE_TESTABILITY-only
  precedent); the policy + config are verified by
  an independent Python re-implementation run
  against the trunk's `PresenceAndAoTest.kt`
  vectors (see Verification).

## Base gaps (B343-*, all read-only — base-seed untouched, U-67 in flight, no WORK-QUEUE claim)

- B343-1: base has NO presence surface at all.
  `presenceConfig` / `setPresence` /
  `updatePresenceConfig` / `PresenceConfig` /
  `PresenceStatus`: 0 hits in base `ViewerSession.kt`
  (local base-seed `c7a163f`, read-only grep) and
  in the whole base tree. The trunk's presence lives
  in its Android core module, not in linkpoint-base.
  Follow-up: a base `presenceConfig` +
  `setPresence` / `updatePresenceConfig` surface
  mirroring the Android core `ViewerSession`
  (:248-250, :3617-3652), including the
  AgentControl.AWAY flag in `sendAgentUpdate`.
- B343-2: base `ImDialog` (Messages.kt) has NO
  BUSY_AUTO_RESPONSE / LURE_USER / DENY_LURE
  constants (the Android core's values are 20 / 22 /
  24), and base `sendInstantMessage(toId:text:)`
  (ViewerSession.kt:3208) hardcodes dialog 0 — so
  the shell cannot send an auto-reply (dialog 20)
  or a lure decline (dialog 24) through any public
  base verb. Follow-up: name the three dialog codes
  in base `ImDialog` + a dialog-parameterised IM
  send (or a `sendPresenceAutoReply` / `declineLure`
  pair), plus the core-side `onInstantMessage` arm
  (auto-reply evaluation + LURE routing) that the
  trunk's core ViewerSession already has.
- B343-3: base `sendAgentUpdate` (ViewerSession.kt:
  6086) and `controlFlags` (:5203) are private —
  the shell cannot set AgentControl.AWAY
  (`Wire.kt:450`, `0x8000000L`) on agent updates.
  Same follow-up as B343-1 (the flag rides the
  base `setPresence` surface, not a shell call).

## Files landed

- `Linkpoint/MacPresence.swift` (+351 lines):
  `MacPresenceStatus` (labels / short labels /
  `fromKey` verbatim), `MacPresenceConfig`
  (defaults verbatim, `activeAutoReplyText`,
  500-char cap), `MacPresenceAutoReplyPolicy`
  (verbatim evaluate: cooldown, 256-cap with
  eldest eviction, suppressions, clock-skew edge),
  `MacPresenceStore` (UserDefaults, trunk keys).
- `Linkpoint/MacPresenceSessionAdapter.swift`
  (+283 lines): app-level ObservableObject —
  `attach` / `detach` / `resetOnDisconnected`,
  `setPresenceStatus` (early return on no-change,
  history clear on Online, animation sync guarded
  on `state == .connected`), `updatePresenceSettings`
  (persist at once, status untouched). First-Xcode-
  build checklist in the header: `startAnimation` /
  `stopAnimation`, `state.value as?
  LinkpointBase.ConnectionState`, `Uuid.fromString`.
- `Linkpoint/MacPresenceViews.swift` (+373 lines):
  `MacPresenceStatusChip` (dot + label, opens the
  Presence window), `MacPresenceSettingsView`
  (segmented status picker, Away / Busy fields,
  decline toggle, Save / Cancel, the honest
  base-pending footnote), `MacAltAccountSwitcherView`
  (presence picker + Auto-Reply button + saved
  accounts with Switch / Remove). Accessibility
  identifiers mirror the trunk's testTags.
- `Linkpoint/LinkpointApp.swift` (+65/−1): app-level
  `presenceAdapter` declaration; `WindowGroup(id:
  "presence")` + `WindowGroup(id: "alt-switcher")`;
  Window-menu "Presence…" + "Presence & Switch
  Alt…" entries (session-gated, chat-log precedent);
  `presenceAdapter` passed to SessionView. No
  setAccount call (presence prefs are viewer-global,
  not per-account — D-C343-4).
- `Linkpoint/SessionView.swift` (+18): `presenceAdapter`
  param + the presence chip in the scaffold's
  window-button row (after the L$ balance button).
- `Linkpoint.xcodeproj/project.pbxproj`: one new file
  each (IDs `...156`, `...157`, `...158`, next after
  the `...155` max): PBXBuildFile + PBXFileReference
  + group child + Sources phase entry.

## Verification

- Android source re-verified via `gh.py` (STATUS 200):
  tree `ac97d8af` recursive, 761 entries, NOT
  truncated; all 8 blobs fetched by full 40-char sha
  (PresenceAndAo, core ViewerSession, core Messages,
  ViewerHost, Prefs, PresenceAndLogsUi, PresenceAndAoTest,
  MoreScreens) and read in full or grepped by line.
- `swift_balance` (fixed Apple `vectors.py`) HUNG
  on this run (76 s, no output, killed — likely the
  2,200-line LinkpointApp.swift); the independent
  crude counter (comments/strings stripped) is the
  verification used instead: parens/braces/brackets
  BALANCED (0, 0, 0) on all five touched Swift files.
  The counter CAUGHT a real first-draft break: a doc
  edit had merged `/// check.` onto the
  `public final class MacPresenceAutoReplyPolicy {`
  line, commenting the class declaration out — fixed
  (lines split), re-balanced 0/0/0, declarations
  re-verified present.
- Test vectors: an independent Python
  re-implementation of the KOTLIN policy + config
  (`/tmp/c343-mac-presence-vectors.py`, written from
  the Kotlin source, not from the Swift) run against
  the `PresenceAndAoTest.kt` vectors + extras —
  **29/29 PASS**: online-no-reply, away first /
  cooldown / other-sender / after-cooldown, busy
  self / group / non-standard suppression,
  activeAutoReplyText defaults + blank fallbacks +
  trim, fromKey lower / mixed / unknown / null /
  blank, clock-skew backwards reply, zero-sender
  suppression, exact-cooldown boundary, 256-cap
  eviction (eldest out, newest kept, evicted
  replies again), clearHistory, 500-char cap.
  The Swift was traced against the same vectors by
  hand (cooldown range, LinkedHashMap insertion
  order, eviction) — no divergence.
- pbxproj referential validation: parens/braces/
  brackets balanced (0/0/0); new IDs `...156` /
  `...157` / `...158` present in all four places
  (2x build-file, 3x file-ref, matching the
  cycle-342 pattern); buildfile defs 247→250,
  fileRef defs 249→252, in-Sources 244→247 (+3
  each — the `...12E` collision still accounts for
  the fileRef defs exceeding unique ids by one,
  as in cycle 342).
- Base read-only check: local base-seed at `c7a163f`
  (its `ViewerSession.kt` ≠ remote); remote base main
  was `f251ca87` at the last heads read — the base
  gaps above (B343-1..B343-3) are stated against the
  local tree + the remote-blob reads of prior cycles,
  and the shell code touches no base symbol beyond
  the already-in-tree precedents. Base-seed untouched
  (U-67 in flight). No WORK-QUEUE claim.
- Lock: Apple session 902 started ~00:50 CST with NO
  completion line at cycle start — the shared Apple
  STATE.md was NOT edited by this leg (per the brief)
  and the iOS checkout was not touched; all work is
  confined to mac-seed. This record
  (`docs/MIRROR-CYCLE-343.md`) is the cycle's record
  instead.
- No Xcode on this VM — Apple proof pending, as in
  prior cycles. No live-socket tests; no OpenSim leg
  needed (no session exists to drive). No downloads.
- Disk: 55 GB free at cycle start — AT the 55 GB
  floor. Source-only, nothing to clean from this
  leg's side; flag if it drops below 55 GiB.
  Memory ~1.6 GB available — no builds at all on
  this leg, per the brief.

## Pending items

- The pre-existing `...12E` pbxproj id collision —
  coordinator's call, not fixed here.
- B343-1..B343-3 (above): the live auto-reply /
  decline / AWAY-flag arm waits on the base
  presence surface. Until it lands, the Presence
  window's messages save but do not send, and the
  adapter's animation sync is the only live effect.
- First-Xcode-build pins: `ViewerSession.state`
  export + `ConnectionState.connected` spelling
  (this file's header checklist); `Uuid.fromString`
  on the built-in anim ids; the `SessionView`
  call-site arity (one new param); the two new
  WindowGroup ids (`presence`, `alt-switcher`).
- Docked-root header chip (D-C343-6 follow-up):
  the presence chip in the docked layout's header,
  mirroring the scaffold button added here.
- Signed-out Switch Alt entry (follow-up): the
  Window-menu entries need a session (the trunk's
  host rule); a signed-out switcher would reuse
  `switchToSavedAccount` directly from the login
  screen's sidebar (cycle 341 already has it in
  the context menu).

## Landing

- Local leg commit: `eb65af76439fead9875e0b7ae1dc6611d437d5a9`
  (tree `6d568258f0d6b4a61648a31e96ae4d34c7830353`,
  parent `7b9c074b58f22484c362467c6fd24385d3144966`).
- Remote head before push (fresh API read this
  cycle): `e990bd4e39bb92d2e3fa828baf33a4419ebaf0ed`
  (tree `72747343cbae6975a7f949e5398cb825d2ef08ed`),
  == local parent tree at push time (gate passed).
- Remote leg commit: `e81af907acfe740f72b197a3101736aecc55dbd0`
  (parent exactly `e990bd4e…`, tree exactly
  `6d568258…` == local tree; read back via API:
  7 files, +1442/−1). Remote main verified at
  `e81af907…` after the ref PATCH (200).
- Record commit: `5d90e87c229199f051e6c4d04244bd9c9a1c5fe6`
  (parent exactly `e81af907…`, tree exactly
  `6f218759…` == local tree; remote main verified at
  this sha by fresh readback after the ref PATCH).
