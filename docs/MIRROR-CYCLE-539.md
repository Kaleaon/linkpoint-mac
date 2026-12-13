# Mirror cycle 539 (macOS) — overlay pane semantics + alert toast live regions

Android PR #358 "Standardize overlay pane semantics and alert toast
live regions" (merge b3e4fddb, head f48c0f82, base bfc2a50d, 5 files
+261/-19; Android head aaf71c41), read exactly via PAT gh.py
(GH_LIMIT=1000000). Mirrored to Kaleaon/linkpoint-mac ONLY.

## What Android did

- `accessibleOverlayPane(title)` = `paneTitle` + `isTraversalGroup`
  on PlacesDrawer, SnapshotPreviewSheet, NotificationCenterDrawer,
  titles from the same localized strings as their visible headings.
- `AlertToastAccessibility`: assertive live region iff
  `requiresCaution || modal || RegionRestartAlertDetector` (12
  substring patterns, simulator-alert kind only, case-insensitive
  title+body), polite otherwise, on every AlertToastHost card.
- Semantics/source-contract tests for both.

## macOS translation

`MacOverlayAlert539.swift` + pinned vectors
(`pinnedVectors539`), pbxproj IDs 2CA/2CB:

- The three panes as window-scoped traversal groups: heading =
  pane title, descendants never cleared/merged; blank localized
  title falls back to the default title.
- Per-window overlay stack: duplicate open re-focuses, Escape
  closes the top pane of its window only, focus restores to the
  menu-bar/toolbar trigger only when focus is still inside and
  the window is still key.
- VoiceOver announcements scoped to the owning window: pane
  announcement only while key; toasts announce once per
  presentation, held while their window is not key, flushed
  assertive-first when it becomes key; dismissal re-arms.
- Toast politeness exact: caution/modal/region-restart assertive,
  routine polite; modal record already presented as a dialog does
  not double-announce; distinct "Dismiss alert" VoiceOver action.

Credited, not duplicated: cycle 90 MacAccessibleControls
(macPoliteStatus/macAssertiveAlert), cycle 497 live-region/focus
policy (panel descriptors, window-scoped restore, sequencing),
cycle 492 snapshot preview, cycle 510 focus ring.

Policy only — SwiftUI wiring (accessibilityElement(children:
.contain) + label/heading on panes, live-region helpers on toast
cards) is catch-up G-539-1. UNVERIFIED-ON-APPLE (no Xcode);
G-539-2 Xcode/Appetize verdict owed.

Landed: 575edc7b410369c34c4fef6b2011de2ce1717798 (parent 439a0a87,
tree 2d9e5621, 4 files +475/-0, PATCH 200, readback verified);
record-fill docs + pbxproj line-order/trailing-blank tidy only.
