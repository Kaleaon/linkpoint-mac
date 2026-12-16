# Mirror cycle 680 — macOS leg

Newest landings checked: Android 124577fc..07351bd1
(57 commits, merge-heavy Stitch trains; genuine small
slice 285b678f restricts saved-outfit item removal to
ASSET_LINK entries, but macOS has no saved-outfit
contents host yet — MacOutfitAction493 is action policy
only — so that guard has nothing to attach to and is
queued, not faked). Apple d755a055..f4762078 is parcel
verbs / ExtEnvironment / HRTF sound / Dependabot —
iOS-internal, nothing copied (repo rule). Advanced the
queued parity item G-679-mac-1 instead.

Landed on Kaleaon/linkpoint-mac only:

- `MacEventNotificationAction680.swift` — pure action
  policy (only our category; only the explicit Teleport
  action teleports, only with a valid native SLURL —
  secondlife:// / sl:// / hop:// plus region host;
  default tap opens the app, dismiss/foreign/invalid
  never teleport) plus the UNUserNotificationCenter
  delegate (registers the category with a foreground
  Teleport action, banner+sound presentation while
  frontmost, idempotent install).
- Wiring: cycle-679 scheduler stamps the category on
  scheduled content; the app holds the delegate at app
  level (center holds it weakly), installs on main-window
  appear, and routes the validated SLURL through the
  existing external-SLURL flow — confirm sheet when
  connected, login start-location prefill when not.
  The action never teleports silently.
- macOS parameters: Notification Center action is the
  desktop surface; no iOS shell/settings copied.
- `MacEventNotificationAction680TestVectors.swift`,
  pbxproj ids 514/515.

Gaps (catch-up): G-680-mac-1 Xcode run (delegate +
category delivery on a real Mac), event source feed +
EventKit sync (G-678-mac-1 remainder), G-677-mac-1 host
wiring, saved-outfit contents host + ASSET_LINK removal
guard (Android 285b678f), Find Original (#1086).
UNVERIFIED-ON-APPLE. Disk 42 GB, below the 55 GB floor
— no downloads taken.
