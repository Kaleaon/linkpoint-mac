# Mirror cycle 497 (macOS): PR #268 live regions + panel focus

Android PR #268 "Extend local live regions and non-modal
panel focus across Compose UI" (merge f3131b1c, head
4495b736, base 5bdff57c, 20 files +1455/-92), read exactly
via PAT gh.py (pulls/268 + pulls/268/files, GH_LIMIT large).
PR #237 is tooling-only, not this target; #268 was not yet
mirrored on macOS, so #257 was not taken.

Body vs patch: body says 17 NavChrome packs / 67 callers;
added test says 21 packs. Neither count pinned — contract
is per-panel paneTitle = title, nested panels reset the
ambient header-focus target.

Credited, not duplicated: cycle 90 MacAccessibleControls
(polite/assertive helpers, chat formatting, 1500 ms
chat-only coalescer, merged rows), MacShellChromePolicy,
existing login/teleport/inventory live regions.

## Landed (macOS translation)

- `MacLiveRegionFocus497` + vectors (pbxproj 272/273,
  52 checks): group-chat coalescing (per-group marks,
  exact Incoming wording), suppress/discardPending,
  slash-command result (Ignored/ChatSent/Status/Error,
  clearInput, polite vs assertive, exact status/error
  strings), MCP approval request + single 10 s expiry
  warning + kill-switch assertive + pending-count polite,
  transition-keyed Auto-Pilot/waypoint announcements
  (distance ticks silent, arrived/stopped wording),
  non-modal panel descriptors (paneTitle/heading for
  themed panel, Mini-Map, hover, MCP approval, script
  dialog, teleport banner) + window-scoped focus
  transfer/restore, per-window chat-visibility refcount
  suppressing chat speech while input focused or chat
  window visible, surface catalog (post-crash/SLURL/
  local-grid assertive; loading, render-engine merged,
  quick banner polite; local-region transitions +
  clipboard; silent-local teleport; script dialog).
- Desktop: menu-bar/toolbar triggers are restore targets,
  Escape/Cmd-W closes non-modal panels, multi-window
  refcounts, VoiceOver live regions + headings. No iOS copy.

## Defects not copied

1. Suppress clears all pending across channels — scoped.
2. High-water assigned in iteration order — monotonic max,
   queue sorted by id.
3. Mixed flush drops group label — kept.
4. Dispose-restore steals focus from another window —
   restore only if still inside panel, same window.
5. Negative pending count — clamped to zero wording.
6. Blank follow/look name — "Unknown".
7. Global chat-visible suppress — per-window refcount.
8. Repeat announcement text never re-fires — sequenced
   postings.

Catch-up: live VoiceOver/@FocusState wiring in chat,
minimap, MCP and drawer views (base U-67), Xcode
build/vector run.

UNVERIFIED-ON-APPLE (no Xcode); swift_balance ([],0) x2
(vectors.py import form); python mirrors PASS. Disk 65 GB
free. Base untouched.

Remote: db2b32b431949d8651692c294b70381c08a752ae, tree 55e67272cc9e92cbd9c6ac543b15fecacdbbe8fb verified equal to local 03d2254 tree, PATCH main 200, parent c2f34c90, tmp ref deleted 404.
