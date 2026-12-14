# Mirror cycle 573 (macOS) — AO docked non-modal alignment

PRIMARY gap from cycle 572: macOS still classified Animation
Override as a modal sheet (`MacDockedViewport569`, cycle 569)
while Android head classifies AO as `DOCKED_VIEWPORT`
(WorldScreen; PR #531 body's modal claim stale, reconciled
cycle 570) and iOS + Linux moved AO modal -> docked in cycle
572. AO set/cycle selection is a live-preview task; a modal
sheet dims/blocks the viewport being previewed and implies an
Apply/Cancel transaction the AO engine does not have.

Landed in Kaleaon/linkpoint-mac only:
`Linkpoint/MacAoDocked573.swift` +
`MacAoDocked573TestVectors.swift` (pbxproj 310/311), and the
classification edit in `Linkpoint/MacDockedViewport569.swift`
(`.ao` modal -> docked live-preview, header note updated) so
there is one source of truth. Contract/policy slice over the
569 detent host + existing AnimationOverride/MacClientAo
stores (credited, not replaced). UNVERIFIED-ON-APPLE (no
Xcode; balance + python replica only).

macOS parameters: bottom inspector dock in each resizable
window (peek/compact/expanded detents, mouse divider drag,
double-click cycle, header chevron); View menu > Animation
Override toggle (Command-Option-A) + 569 detent items
(Command-Option-1/2/3, Toggle Peek Command-Option-0) mirroring
the key window; per-window dock state, account-global AO
selection, closing dock/window never disables the AO; ordered
Escape (text field -> collapse to peek -> close with focus
return to invoker/viewport, never window close/logout); Tab
header -> controls -> viewport, no focus trap; viewport live
and un-dimmed at every detent incl. peek, selection applies
immediately; zen/pick/snapshot suppression collapses to peek
and restores the prior detent.

Defects not copied: modal sheet for a live-preview tool; stale
classification left as a second source of truth; reopening
collapsed (open/relaunch restore last non-peek); Escape
closing everything with focus lost; decorative drag pill;
shared dock state across windows/tools.

Catch-ups: G-573-mac-1 live wiring (dock host adoption in
SessionView/LinkpointApp, View-menu items + checkmarks, focus
return + VoiceOver executors, per-window persistence);
G-573-mac-2 Xcode/Appetize proof. Still owed, not folded in:
#540 transactions/offline/routes remainder, #573, #487.
