# Mirror cycle 661 (macOS): reopen-chip host wiring

No new landing this cycle (heads unchanged from
c660 close). Queued parity: c660 landed the
collapsed docked-pane reopen consumer as policy +
vectors only — "live toolbar/Window-menu wiring in
the cockpit host" was its named remainder.

## Landed

- `MacDockedPaneReopenHost661.swift` (+ vectors,
  pbxproj 477/478): pure host seam. Pane-to-panel
  mapping (people = Friends panel; sound has no
  registry panel yet, nil — never a substitute,
  no Chat default), collapse eligibility, stale
  retention, focus-request sequencing.
- M661-1 only an open panel closing out of a dock
  slot (left/right/bottom) retains; floating
  closes keep their window handle, hidden/base/
  top and already-closed retain nothing.
- Store wiring (`DockedSessionWindow`): retained
  `State660` on the docked store, collapse
  recorded in `closePanel` before HIDDEN, zen
  synced and stale retention cleared on every
  transition (reopened elsewhere = chip gone),
  host docked/handler facts follow the root's
  appear/disappear, pane retained across host
  loss.
- Header chip in the docked root (c660 label,
  48x28pt, identifier, VoiceOver label) shown
  only on the Shown verdict; Window-menu item
  (`CommandGroup(after: .windowList)`) mirrors
  label/enabled, hidden = disabled generic
  "Reopen Pane" with no stale pane name.
- Activation raises the exact panel exactly once
  (`raisePanel`) and moves keyboard focus into
  the reopened panel container (`@FocusState`,
  side stacks + bottom chat focusable).

## Not fixed here

- Sound pane has no registry panel to raise.
- Renderer begin/complete sites still queued.
- UNVERIFIED-ON-APPLE: no Xcode on this VM;
  balance + replica proof only. First Xcode
  build runs the vectors and confirms the chip,
  Window-menu item, and focus move live.
