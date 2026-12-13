# Mirror cycle 518 (macOS) — Android PR #393 presence surfaces

Android PR #393 "Add Jetpack Glance presence widget and
Quick Settings tiles" (merge bf74eede, head f4815721,
base 671b9b4e; 19 files, read exactly via PAT gh.py
GH_LIMIT=1000000; gradle verification churn not mirrored).

Mirrored slice, translated to macOS parameters (menu-bar
extra + WidgetKit/Control Center surfaces, mouse +
keyboard, multi-window — not an iOS/Glance copy):
MacPresenceSurfaces518 + 42 vectors (pbxproj 2A6/2A7).
Snapshot/OFFLINE normalization, 750 ms throttler
(duplicate suppression, trailing coalescing, immediate
bypass for connection/region/voice/mute/status and
unread-IM increases only), presentation strings
(Offline/—/"1 friend online"/99+), World/Chat/People
wire values with open-or-focus-existing window action,
voice/away control tables (Offline/Voice off/Mic live/
Muted; Online/Away/Busy, nextAway online→away,
away/busy→online), menu-bar model, push-only reload
(periodic interval 0).

Prior mac credit, untouched: MacPresence /
MacPresenceSessionAdapter / MacPresenceViews (cycle 343
presence status + auto-reply), voice/mute surfaces.
Cycle-511 staged queue untouched.

Defect not copied: Android's persisted widget snapshot
can render "connected" after process death (only tiles
re-check isRunning) — here every surface renders
OFFLINE when the app is not running. Counts only on
system surfaces (no IM sender/content); region
redactable for screen-visible menu bar/widget.

Policy-only, UNVERIFIED-ON-APPLE. Catch-up: MenuBarExtra
+ widget/control extension targets, App Group suite
entitlement, live session publish wiring, first Xcode
vectors run.

Landed: commit 19c05eab20781abeb32fe71b0e90cf1726e7eddc, tree ac20499b459466f67e228eda57c2fa7bb8d2d5d6,
parent d5cda4e204266fe4911d6fe2a9400ec6a9c642da (API-only landing on fresh
remote head; local mac-seed lagged). swift_balance
([],0) x2 via vectors.py import, python replica PASS,
pbxproj 837 defs unique. UNVERIFIED-ON-APPLE.
