# Mirror cycle 546 — macOS leg (PR #383 notifications/connection settings split)

Origin: Android PR #383 "Split Notifications and
Connection panels with drawer shortcut" (merge
`e6185205`, 10 files +538/-249). References for
behaviour only: iOS `2fc6ad31`, Linux `cd5795d1`,
Windows local `beb5241a` (all cycle 545). macOS head
before: `4a590b17` (cycle-545 record-fill for
`e617dd9b`, PR #371). Flag-held staged c511+c519
items untouched; local mac-seed untouched
(API-only landing).

Android semantics: messaging and connectivity
preferences leave `GraphicsSettingsPanel` for
top-level Notifications and Connection & Background
panels in `SettingsScreen` (live active-channel and
reconnect/battery subtitles, four category rows with
Android channel shortcuts, auto-reconnect /
keep-Wi-Fi / battery-optimization rows refreshed
ON_RESUME, `Keep 3D World Ready` stays in
Graphics); `SettingsSectionRole` gains
NOTIFICATIONS/CONNECTIVITY accents per palette
family; the notification drawer gains a 48dp header
gear that closes the drawer, opens Settings on the
More destination and scrolls to the Notifications
panel via a one-shot target key.

Credited, not duplicated: `MacSettingsThemeStyle`
(cycle 349, shape/spacing, no section roles),
`MacDisconnectOrdering507` (auto-reconnect),
`MacIceRestart545` (NWPathMonitor/sleep-wake).
No split panes, four-category split, section-role
accents, drawer gear or one-shot target existed on
macOS — that is the gap pinned here.

Landed: `MacNotificationsConnection546` + pinned
vectors (pbxproj 2D8/2D9) + this doc,
Kaleaon/linkpoint-mac ONLY. macOS translation,
never an iOS/Android copy: roles are Settings-window
sidebar panes (single Settings scene, resizable),
menu-bar Settings… on Command-comma always enabled,
gear only in the key window's drawer with tooltip
label, Escape closes the drawer first, one-shot
target consumed once session-wide, no per-category
system channel (one row to System Settings >
Notifications), no WifiLock/battery exemption
(keep-Wi-Fi = network-activity assertion; power =
Low Power Mode / App Nap eligibility, refreshed on
become-active and wake from sleep).

Origin defects not copied: hardcoded LazyColumn
scroll indices 3/4 (index derived from pane order
by key identity); plural quantity passed as TOTAL
so the singular "1 of 4 channel active" never
renders (quantity keys on the active count).

Verification: swift_balance ([],0) x2 via
vectors.py import, python replica PASS.
UNVERIFIED-ON-APPLE (no Xcode here).
Catch-up: G-546-mac-1 live SwiftUI/menu wiring of
the split panes + drawer gear; G-546-mac-2
Xcode/Appetize verdict. Policy only.

Landed on main as `a57a46888f016d50ad8d64893ccc13351c7d630b`
(tree `6a4494c3e3c790ebe10786650d3d0a7a4750e233`, parent `4a590b17`).
