# Mirror cycle 679 — macOS leg

Newest landings checked: Android 9319d16e..124577fc is
PR #1196 native OpenJPEG J2K hardening + cap-increase
re-decode — native-decoder-internal, and macOS has no
J2K decoder yet (MacTextureData header rules only), so
nothing genuine to mirror there this cycle. Apple
75a77924..b85db659 is a 47-commit Stitch train; nothing
copied (repo rule). Advanced the queued parity item
G-678-mac-1 instead (smallest safe).

Landed on Kaleaon/linkpoint-mac only:

- `MacEventReminderNotifications679.swift` — trigger
  notifications for the cycle-678 event reminders:
  pure policy (stable sanitized per-reminder identifier
  under `linkpoint.event-reminder.`, desired set =
  future trigger + unended, soonest first, lead/region
  body, canonical SLURL payload; plan diff cancels
  stale/removed, reschedules on snooze trigger move,
  never touches foreign pending requests;
  authorization action taxonomy) plus a
  UNUserNotificationCenter adapter (lazy authorization
  request only when something is to schedule, denial
  leaves the in-app window as the surface, calendar
  triggers, thread + reminderId/slurl userInfo).
- Store wiring: `MacEventReminderStore678` syncs
  Notification Center on init and on every persist, so
  upsert / snooze / delete / expiry prune all re-plan.
- macOS parameters: Notification Center is the desktop
  surface (sandbox-safe, no EventKit entitlement
  claimed); no Android alarm copy, no iOS code.
- `MacEventReminderNotifications679TestVectors.swift`,
  pbxproj ids 512/513.

Gaps (catch-up): G-679-mac-1 notification-center
delegate with a Teleport action (default tap opens the
app only — not faked), event source feed and EventKit
sync still owed from G-678-mac-1; G-677-mac-1 host
wiring, Find Original (#1086), Xcode run owed.
UNVERIFIED-ON-APPLE. Disk 42 GB, below the 55 GB floor
— no downloads taken.
