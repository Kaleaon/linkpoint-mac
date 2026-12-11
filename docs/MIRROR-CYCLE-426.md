# Mirror cycle 426 (macOS) — background session / notifications / auto-relogin

Target: Android `e2584fd5bd8072965afb53e2838e0ac2734b96fa`
sub-chunk A only (Lumiya-model background session, message
notifications, auto-relogin; crash-fix half is other
sub-chunks), read exactly via PAT gh.py (STATUS 200, 18 files;
A = ViewerHost/ViewerService/Prefs/GraphicsSettingsSection/
MainActivity/AndroidManifest/LocalGridService) onto cycle 425
record (remote `7805e551`, tree `04326147` == local HEAD
tree). Disk 67 GB free.

## Contract (exact, Android A)

- Prefs: `auto_reconnect` default ON, `notify_im_group`
  default ON, `notify_local_chat` default OFF, `keep_wifi_on`
  default ON. Settings toggles for auto-reconnect + both
  notification classes (titles/summaries/test tags pinned).
- Background: ViewerService START_STICKY, task removal keeps
  the session, WiFi lock while connected (pref-gated), status
  text ("Connected" / "Reconnecting…"), clean stop on the
  Android 15 dataSync onTimeout; explicit logout stops it.
- Notifications only while backgrounded (MainActivity
  onStart/onStop foreground flag, initial true): IM/object-IM
  and group chat under `notify_im_group`, local chat under
  `notify_local_chat`, SYSTEM and outgoing never. First chat
  emission is history (watermark only); group first-seen
  counts as seen. Title fromName (blank -> "Linkpoint"),
  group "Group · from", body 240 / expanded 1000 chars,
  channel "messages", id `2000 + (hash & 0x3FF)`, auto-cancel.
- Auto-relogin, final fallback behind PR72 handover (cycle
  424): on unexpected DISCONNECTED (wasConnected &&
  userWantsConnected && pref on, no job running), retained
  grid/name/secret (memory-only; secret falls back to saved
  password; blank name / empty secret = no schedule), up to
  10 attempts, 3 s delay before each, login at start "last"
  (remember, no MFA token, ToS accepted, save-password pref),
  resolve-wait 45 s polling 500 ms; stop on success, MFA
  demand, logout, or pref off; FAILED+DISCONNECTED or the
  45 s cap moves to the next attempt; give up after 10.
- Logout and alt-switch clear userWantsConnected + retained
  secret and cancel the job (grid/name retained, as Android).

## Landed (macOS translation, not a copy)

`Linkpoint/MacViewerSession.swift` (+cycle-426 section, file
already in the Xcode project — no pbxproj change):

- `MacBackgroundSessionPrefs426` + UserDefaults store with
  the exact Android keys/defaults (absent key -> default).
- Toggle descriptors for the Settings window (Android's
  three rows verbatim + a desktop keep-connection row).
- macOS foreground = app active AND a session window
  visible; window close / resign-active never logs out
  (multi-window desktop, session per window); WiFi lock ->
  ProcessInfo activity-assertion acquire/release policy;
  ongoing notification -> Dock/menu-bar status text.
- Notification planner + chat/group watermarks, pinned
  exactly as above.
- `RetainedLogin` + schedule/attempt/wait policy for
  auto-relogin (10 x 3 s, "last", MFA stop, 45 s/500 ms
  resolve-wait), gated behind cycle-424 handover (runs only
  from DISCONNECTED).
- 32 pinned vectors (`MacBackgroundSession426TestVectors`).

## Verification

- swift_balance (vectors.py import) `([], 0)`.
- No Xcode/swiftc — Apple proof pending,
  UNVERIFIED-ON-APPLE; vectors pinned, not executed.
- Live wiring honestly NOT claimed: no
  UNUserNotificationCenter posting, NSApp-active/window
  feed, activity assertion, Settings pane rows, or base
  login/connect verb exists to wire into yet.

## Catch-up

- Wire Settings pane rows to the prefs store; post via
  UNUserNotificationCenter (request authorization, open the
  session window on click); feed app-active/window-visible
  and chat/group streams from the base session; hold the
  ProcessInfo assertion while connected; drive auto-relogin
  from the login service once base connect/login verbs land.
- Android 15 dataSync onTimeout has no macOS equivalent;
  app termination is the clean-stop path.

Landed: remote `5a4257a2f8b51bffc88663820fd96ef417b752ac`
(parent `7805e551`, tree
`688bce7a3925fbad5f02eb67dabe96dfd941580e`), verified by
fresh commit readback (2 files).
