# Mirror cycle 534 (macOS) — world-tool host split

Origin: Android PR #370, merge `f342236a2f2bed6162186dde506cda40664b8666`
(head `8cf88b10`, base `5486102b`, 17 files +1056/-769), "Split world
tools into dockable viewport and flat modal sheet hosts". Spec derived
from the PR diff itself via gh.py.

## Mirrored slice (macOS parameters)

`Linkpoint/MacWorldToolHost534.swift` + pinned vectors
(`MacWorldToolHost534TestVectors.swift`, 30 checks):

- Tool → presentation-mode classification: live visual editors
  (bodyShape, phototools, eepEditor, poser, buildStudio) →
  non-modal docked inspector; utility drawers (toolsMenu,
  quickPrefs, ao, voiceMixer, rlvaAudit, lovenseControl) →
  window-attached modal sheet; none → none.
- Host state: exactly one host visible, select replaces, toggle
  closes (menu-bar/keyboard parity), Esc closes, View-menu toggle,
  collapse only while docked.
- Suppression by zen mode / object pick / snapshot preview is
  explicit state with a recorded reason and deterministic restore.
- Interaction: docked has no scrim, viewport stays interactive
  (orbit while editing), functional resize edge; modal blocks.
- Single-chrome embedded panel (no outer surface/border/shadow/
  padding; header, pane title, focus, scrollable body retained;
  close label default "Close <title>", overridable; 28pt macOS
  pointer collapse target, keyboard-focusable).
- No fixed height caps (six formerly capped drawers scroll).
- Viewport-relative sizing: docked 56%, system sheet 65%, 240pt
  floor, 480pt unknown-viewport fallback, 560pt docked width cap
  with narrow-window margin, 44pt collapsed header.
- Insets in macOS parameters: window safe area, toolbar avoidance,
  keyboard-overlap avoidance; no navigation-bar/IME padding.

## Defects / bundled slices not copied

- Android `coerceAtLeast(240.dp)` can exceed a short viewport;
  macOS heights clamp to the viewport itself.
- Android docked drag pill is decorative; macOS resize edge and
  collapse toggle are functional plans.
- Android suppression hides an active tool silently; macOS records
  the suppression reason.
- Bundled SharedMediaSheet rewrite (+489/-512) and
  SnapshotPreviewFlowTest tweak are not host-split semantics and
  were not mirrored.

## Catch-up

- Live SwiftUI wiring: inspector dock, sheet presentation,
  View-menu commands, per-tool panels embedded in hosts.
- SharedMediaSheet single-chrome alignment (separate slice).
- macOS #373 part-1 sit-latch monotonic still owed (cycle 533
  landed parts 2+3 only).
- Shared-core candidate for linkpoint-base once U-67 lands:
  tool → presentation-mode classification. Base untouched this
  cycle (U-67 in flight, no WORK-QUEUE claim).
- UNVERIFIED-ON-APPLE: no Xcode on this VM; balance + replica
  vectors only. mac-seed and staged queues untouched; API-only
  landing.

Remote commit `82e780a04ef84e29fa41e332fdacb5c9ede4dea2`, tree `9867b4b86752058c2eea2c7be3dc650734c1ccc8`, parent `d2574bca92f38004f36eb96ae50a37779365462d`.
