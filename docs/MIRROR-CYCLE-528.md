# Mirror cycle 528 — macOS leg

Origin: Android PR #347 "Measure Compose HUD layout slots and add
compact phone controls" (merge 0b6df8fa; 6 files, +928/-170).
Contract: measured top-end width reserves top-start trailing padding
(max(measured,56)+8, replacing hardcoded 64); banner-aware minimap
top clearance in compact widths (banner min 48 + 8 gutter); compact
minimap 168/140 below 420 vs standard 196/160; bottom-center seated
Stand band above the taller bottom cluster + 8; compact action-row
stacking below 430; compact chat stacked range+channel pill (48)
below 420 leaving 182pt input at 360; pure HudRect top/bottom slot
solvers (LEFT/RIGHT/AUTO_HIDE) + chrome-coverage helper.

Existing macOS MacHudSlotCoordinator (cycle 472) carried only
topClearance + overlay state, so the PR #347 geometry was missing.

Landed: `Linkpoint/MacHudMeasuredSlotPolicy528.swift` +
`MacHudMeasuredSlotPolicy528TestVectors.swift` (pinnedVectors528)
+ pbxproj entries (IDs ...2B6/...2B7, defs unique verified).

macOS translation: compact-phone thresholds become narrow-window
widths for resizable multi-window desktop use (mouse+keyboard, menu
bar); no iOS shell/settings copied. Policy only.

Origin quirks pinned, not copied as defects: chat input width drops
234 -> 172 at the 420 boundary when wide chrome returns; minimap
solver heights 236/256 are assumed constants; coverage helper
returns 1 for a zero viewport.

Catch-up: G-528-1 live SwiftUI wiring (measured top-end/banner/
cluster sizes feeding the policy in the world window);
G-528-2 Xcode/Appetize verdict. UNVERIFIED-ON-APPLE.
