# Mirror cycle 660 (macOS): collapsed docked-pane reopen chip

No new landing this cycle (heads unchanged from
c659 close). Queued parity: the mac consumer of the
reopen-chip contract was absent. Apple s1371 fixed
the iOS reopen-pane call site (the old
`reopenPane ?? .chat` default is gone) and Linux
c659 landed `DockedPaneReopenPolicy` D-C659-1..4;
macOS carried only the c548 split-cockpit EXPAND
chip (`split_cockpit_expand`, cockpit off), a
different control — a pane collapsed while the
cockpit stays docked had no typed way back.

## Landed

- `MacDockedPaneReopen660.swift` (+ test vectors,
  pbxproj 475/476), translated to macOS parameters:
  per-window retained state, pointer chip (48x28pt,
  c548 sizing) mirrored by a Window-menu item with
  the same label/enabled state, keyboard-focusable,
  activation moves focus into the reopened pane.
  No iOS shell/settings copied.
- M660-1 verdict in Apple && order (zen >
  not-docked > no collapsed pane > no handler),
  each hidden reason typed; a missing collapsed
  pane is never defaulted to Chat.
- M660-2 collapse retains the pane across zen/dock/
  handler loss; only a Shown activation consumes
  it, exactly once, returning the exact pane;
  re-collapse replaces.
- M660-3 presentation: label is the pane's own
  label, VoiceOver "Reopen <label> pane" via the
  `cockpit.reopen.accessibility_format` catalogue
  key (unknown keys empty), identifier
  `world_cockpit_reopen_button`; hidden carries no
  stale pane name.
- M660-4 expand/reopen mutual exclusion pinned
  against c548, plus per-field notify plan.

## Not fixed here

- Live toolbar/Window-menu wiring in the cockpit
  host (policy + vectors only this cycle).
- Renderer begin/complete sites still queued (no
  engine creation site in this shell yet).
- UNVERIFIED-ON-APPLE: no Xcode on this VM;
  balance + replica proof only. First Xcode build
  runs the vectors and confirms host wiring.
