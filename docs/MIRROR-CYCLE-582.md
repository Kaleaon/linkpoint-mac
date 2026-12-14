# Mirror cycle 582 (macOS) — Android PR #645 docked-panel overlay gating

Target: newest Android landing in e63c6fe3..906752ac =
PR #645 "fix(world): exclude non-modal docked panels
from overlayOpen gating", merge 906752ac, head f96e0097,
4 files +133/-4 (WorldScreen.kt +1/-2, three test
files). The same range also contains PR #619 (merge
377ad177, login draft + language a11y) — a separate
target, still owed, not folded into this chunk.
Shipped status at read time: merged to Android main;
no workflow run for the merge head, no release
containing it verified.

Origin semantics: `anyOverlayOpen` drops
`activeTool != NONE` and `camControlsExpanded`, gating
tools only on `presentationMode == MODAL_SHEET`.
Docked-viewport tools (QUICK_PREFS, AO, PHOTOTOOLS,
EEP_EDITOR, POSER, BODY_SHAPE, BUILD_STUDIO) and
expanded camera controls no longer set
`worldInput.overlayOpen`, so hardware locomotion
(keyboard + gamepad) stays live while they are open
and the viewport holds focus. Modal-sheet tools
(TOOLS_MENU, VOICE_MIXER, RLVA_AUDIT, LOVENSE_CONTROL,
AVATAR_HEALTH) and the thirteen blocking surfaces
(pick, shared media, HUD menu, HUD edit, chat feed,
snapshot, 360 capture, teleport/chat prompts, group/
parcel inspectors, active teleport, active error)
still gate. Focus remains a separate gate: panel focus
clears held axes and takes Tab/Shift-Tab/Return/Space/
Escape/arrows; text focus suppresses keyboard and
gamepad; viewport refocus restores movement. Escape/
Back dismissal unchanged.

macOS translation (mouse+keyboard, multi-window
resizable, menu bar; Swift+SwiftUI, Filament/Metal;
never an iOS copy): per-window gate state — a docked
panel in one window never gates the key window's
viewport, inactive windows report overlayOpen false,
Command chords stay menu-bar property. Credited
MacActiveWorldTool472/MacHudOverlayState472 (tool set,
Escape order), MacWorldInputFocus (focus gates),
MacWorldMovementDispatch (overlay gate).

- `Linkpoint/MacDockedPanelGate582.swift` —
  presentation-mode table, per-window overlayOpen,
  keyboard/gamepad input decisions, panel keys,
  held-key clearing.
- `Linkpoint/MacDockedPanelGate582TestVectors.swift` —
  golden checks: full tool table, thirteen blockers,
  PR #645 input sequence.
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...328/329), additions only.

Defects/gaps not copied: Android's proof is a
source-string test plus a hand-set controller flag, not
end-to-end wiring proof — live wiring stays catch-up.
Mac tool enum drift: AREA_SEARCH/MCP_CENTER/
DIAGNOSTICS/GESTURES unclassified in Android's current
table (fail closed here), AVATAR_HEALTH missing on mac.

Verification: python replica PASS, swift_balance
([],0) both files via vectors.py import, pbxproj diff
vs remote head additions only. No Xcode —
UNVERIFIED-ON-APPLE.

Catch-up: G-582-mac-1 live wiring (world view feeds
MacOverlayGateInputs582 per window, modal sheets set
overlayOpen, docked panels do not; classify legacy
tools + AVATAR_HEALTH enum), G-582-mac-2 Xcode proof.
PR #619 still owed its own cycle. Parked c511/c519
untouched; base untouched.
