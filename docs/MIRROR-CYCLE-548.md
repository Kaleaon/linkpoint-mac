# Mirror cycle 548 (macOS) — split cockpit routing, badges, voice status, shell chrome

Origin: Android PR #353 "Fix split cockpit routing, badges, voice
status, and shell chrome" (merge 685a4ab4, head bc7d1fff, base
bfc2a50d, 9 files +280/-15; shipped in the .414/.433 line per the
coordinator brief). Full patch read via the GitHub PAT API compare
bfc2a50d...bc7d1fff before authoring.

## Landed (policy + vectors, API-only)

- `Linkpoint/MacSplitCockpit548.swift`
- `Linkpoint/MacSplitCockpit548TestVectors.swift`
- pbxproj IDs 2DC/2DD (unique; verified absent before insert)

Semantics, translated to macOS parameters (mouse + keyboard,
resizable multi-window, menu bar/toolbar; no Compose, no bottom
sheet, no touch targets, no iOS code):

1. Routing: SEARCH pane mounts grid search, OBJECTS keeps area
   search — never collapsed. World area-search chip opens OBJECTS
   when the split cockpit is docked, else the AREA_SEARCH More
   destination (also when no docked opener exists).
2. Badges: only CHAT/PEOPLE panes map tab unread counts; all
   others badge 0. Pill text delegates to the credited cycle-485
   `MacChatUnreadState485.badgeText` (nil hides, 99+ caps), 16pt
   minimum pill in the chip trailing slot, selected/unselected
   tones, pill hidden from VoiceOver with the plural count on the
   tab state description ("1 unread message" / "N unread
   messages"). Identifiers `split_pane_tab_<pane>` /
   `split_pane_tab_badge_<pane>` preserved.
3. Reopen: themed "Cockpit" chip, accessibility label "Open
   split-screen cockpit", identifier `split_cockpit_expand`,
   visible only on world destination, non-zen, >= 840pt, cockpit
   disabled. Android 48dp touch target translated to a 48x28pt
   pointer chip with menu/keyboard equivalents at wiring time.
4. Header voice status: no host/session = no button, menu item,
   or controls. Expanded = toolbar button
   (`topbar_voice_status_button`); collapsed secondary = overflow
   menu item (`topbar_voice_status_menu_item`, "Voice (<status>)").
   Label precedence connected: call label > mod-muted >
   listen-only > push-to-talk waiting > live speakers > muted >
   live; idle/connecting/closing/failed/closed pinned. Tone
   live/failed/neutral. Controls open in a macOS popover
   (`topbar_voice_controls_sheet` identifier kept), never a
   bottom sheet.
5. Shell chrome: PipBoy telemetry footer retained on wide
   windows (macOS shell showed it narrow-only; no IME bar exists
   to hide it for, so always visible,
   `shell_pipboy_telemetry_bar`). Win95 menu-bar text flexes,
   one line, tail-truncates beside fixed-size header actions.

Credited, not duplicated: MacWorldCockpit (cycle 347),
MacChatUnreadState485 badge formatter (485), MacPipBoy shell and
telemetry cells, mac voice engine family.

Defects not copied: negative unread/speaker counts reaching
formatters (clamped), blank call label winning (falls through),
call icon hiding an effective mute (mute wins the icon while the
call label still wins the text).

## Verification

swift_balance ([], 0) on both Swift files via vectors.py import;
python replica of routing/badge/voice-precedence goldens PASS.
No Xcode on this VM — UNVERIFIED-ON-APPLE.

## Catch-up

- G-548-mac-1: live SwiftUI wiring — split-pane mounts
  (grid search vs area search), docked tab badge pills, themed
  reopen chip + menu/keyboard equivalent, toolbar voice button /
  overflow item + popover voice controls, PipBoy wide telemetry,
  Win95 menu flex in the live shells.
- G-548-mac-2: Xcode/Appetize compile + test verdict.

mac-seed flag-held c511+c519 material untouched; landing was
API-only against the fresh-read remote head.

Record-fill: code commit c484a71f7143ddf2ff46b9360cce3efacec11007 (parent 68982dd03e3397bfa6747a29c6502cadfcb46c78), tree 8bdad97f44eefd6a7c21296621d93f3727d6ad45 verified by head readback + compare ahead 1/behind 0.
