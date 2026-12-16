# Mirror cycle 678 (macOS leg)

Origin: Android `400e4663..9319d16e` (75-commit burst).
Genuine user-facing delta taken: PR #1098 (`7eaa86ef`)
scheduled event teleport reminders. macOS had no
calendar/reminder surface at all.

## Landed

- `Linkpoint/MacEventReminders678.swift` — lead times
  15/30/60 (fallback 15), trigger clamped to now + 5 s,
  end floor start + 15 min, load sanitization (blank
  id/title or non-positive start dropped, lead floor 1),
  upsert dedupe-by-id sorted by start, expiry prune
  (end <= now), due ordering, snooze 10 min (floor 1),
  canonical `secondlife://<region>/<x>/<y>/<z>` SLURL
  with stored-SLURL precedence; `@Observable` store
  persisted as UserDefaults JSON; auxiliary-window list
  (Return teleports via the existing SLURL confirm
  prompt, Delete removes, context menu Teleport /
  Snooze 10 Minutes / Delete).
- `Linkpoint/MacEventReminders678TestVectors.swift` —
  policy vectors.
- `Linkpoint/LinkpointApp.swift` — app-level store,
  `event-reminders` WindowGroup (640×440), Teleport-menu
  "Event Reminders" entry (Cmd-Opt-E).
- pbxproj ids 510/511.

## Not copied / queued

Rest of the burst: cellular data saver + Game Mode
(Android-only), GLES media drain, PBR terrain, probe GGX
prefilter, texture-usage mipmaps, outfit inline actions
(PR #1149, mac outfit host is policy-only), mesh/animesh
size-cull exemption (PR #1191, mac has no screen-size
culler yet), RLVa COF sync, gradle heap. Queued mac
parity unchanged: G-677-mac-1 share-picker host wiring,
Find Original (#1086), Places adapter verb/feed
(G-675-mac-1), Settings-search localization
(G-676-mac-1).

## Catch-up

G-678-mac-1: event source feeding the store (search /
group notices), trigger-time system notification
(UserNotifications entitlement + scheduling), EventKit
calendar sync, Xcode run. UNVERIFIED-ON-APPLE.
