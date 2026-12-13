# Mirror cycle 532 (macOS): notification direct reply

Android PR #381 "Add Android RemoteInput inline
direct-reply to IM and group chat notifications"
(merge 3bb6ed93, head d7ea1814, base 5486102b,
7 files +1170/-26), read exactly via PAT gh.py
(GH_LIMIT=1000000, STATUS 200); mac head 4e630cb0
at start. PR body overclaims files not in the final
diff (BackgroundChatNotificationManager,
UnreadNotificationTracker, ChatNotificationDeepLink,
MainActivity) — spec taken from the diff.

Semantics (diff): RemoteInput action (key
key_direct_reply_text, SEMANTIC_ACTION_REPLY,
showsUserInterface=false, generated replies allowed,
mutable PendingIntent API 31+) on private-IM and
group-chat notifications; explicit non-exported
receiver parses target (peer/session/group UUIDs,
title), sanitizes text (trim, blank rejected),
dispatches via session (peer resolved from sessionId
via last matching IM entry), re-posts MessagingStyle
with the outgoing line appended without unread
inflation (recordOutgoingReply, "You: …" inbox
prefix, line cap eviction); disconnected or
requireConnected IllegalStateException re-posts a
failure ("Reply not sent — disconnected. Tap to
reconnect.") whose tap deep-links with reconnect=true;
ViewerHost reconnect: RECONNECTING retries recovery,
DISCONNECTED resets/schedules auto-reconnect, else
no-op. Stray VoiceController detach-session slice
(+27/-7, avoids self-cancelling leave) not mirrored
here — recorded as remainder.

Prior mac credit, untouched: MacBackground-
Notification512 (channels private_im/group_chat,
thread ids, deep-link route), cycle 426/434
notification centre; mac-seed staged queue
(520-524 etc.) untouched, local checkout not used.

Landed: MacDirectReplyPolicy532 + 23 pinned vectors
(pbxproj 02BE/02BF, unique), translated to macOS
parameters: UNTextInputNotificationAction spec
(no foregrounding of any window, authentication
required, no generated-replies equivalent),
category/thread routing instead of PendingIntent,
userInfo round-trip instead of Intent extras.
Policy-only; no UserNotifications wiring faked, no
entitlement/sandbox change, menu bar unclaimed.

Defects recorded, not copied: (1) unresolved
session peer silently Ignored, spinner hangs —
here a failure update; (2) null host reports Sent
— sender availability required; (3) group target
built from channel alone without destination check
— category/destination must agree; (4) sent text
uncapped vs recorded line truncated — one sanitized
text for both; (5) disconnected fallback drops
tracked history — update plan carries history.

Verification: swift_balance via vectors.py import
(both files clean ([], 0)); pbxproj IDs unique
against remote tree. UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: live wiring (UNUserNotificationCenter
categories/delegate, text-input response routing to
session send, notification re-post, reconnect deep
link into window/tab + auto-reconnect); stray
VoiceController detach slice; first Xcode run
executes pinnedVectors532().

Remote: aa78db8b (tree 74b657a7), parent 4e630cb0 verified.
