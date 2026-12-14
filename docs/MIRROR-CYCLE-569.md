# Mirror cycle 569 (macOS): docked viewport host (Android PR #531)

Origin: Android PR #531, merge
`4f85235d83c64093a18c471a0380b25972631563` (head `8f945567`,
base `e00c5c5b`, 23f +1273/-777). QuickPrefs + Camera Controls
promoted to one non-modal draggable docked viewport host:
peek / compact 36% / expanded 56% detents, velocity snap,
tap-cycle handle with dots + TalkBack, header chevrons synced
to peek, action-sheet height cap; tools menu / AO / voice
mixer / RLVA / Lovense stay modal. Not already on macOS:
DockedSessionWindow (panel homes) and DockedLocalChatView
(chat dock) carry no detent/snap host contract.

Landed: `Linkpoint/MacDockedViewport569.swift` +
`Linkpoint/MacDockedViewport569TestVectors.swift` (pbxproj
302/303).

macOS translation only (Kaleaon/linkpoint-mac): bottom
inspector dock inside each resizable window, mouse divider
drag (pt/sec velocity), double-click cycles detents, header
chevron + View menu (Command-Option-1/2/3, Toggle Peek
Command-Option-0) + VoiceOver adjustable actions drive one
per-window state; multi-window = each window its own tool /
detent / per-tool peek-restore, persisted per window in the
sandbox container. Viewport above stays live, un-dimmed;
modal tools sheet on the key window; Reduce Motion disables
snap animation. No dp/touch/bottom-sheet/IME parameters.

Origin defects not copied: detent floors (240dp) and the
420dp unknown-height fallback could cover a short window
entirely (now clamped to keep a 160pt live viewport strip,
unknown height = peek); NaN height/velocity fell through to
EXPANDED (now typed nil/peek); 600 px/sec fling threshold
was density-dependent (now 500 pt/sec); tap cycle skipped
compact from peek (now peek→compact→expanded→peek); one
shared detent/last-non-peek inherited across tools (now
per-window, per-tool restore); action-sheet cap shared the
floor/fallback defect (now clamped popover cap).

Verification: swift_balance via fixed Apple vectors.py
import; Python replica of vector logic. No Xcode here.

UNVERIFIED-ON-APPLE. Catch-ups: G-569-mac-1 live wiring
(divider drag + double-click, View menu, chevron sync,
per-window persistence, sheet presentation, VoiceOver
adjustable); G-569-mac-2 Xcode/Appetize. Still owed: #540
transactions/offline/routes/screen-parity + LocalGrid
remainder (not folded in — different files), #573 test
infrastructure, #487 gyro.
