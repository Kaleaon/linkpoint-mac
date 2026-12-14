# Mirror cycle 583 (macOS) — HUD overlay layout settings

Target: newest substantive Android landing in
906752ac..764e98e0 = direct commit 764e98e0
"feat(viewer): add HUD overlay layout settings and
padding configuration" (40 files +3734/-282; range
also contains PR #615/#637 PlanetRenderer merges).
The commit bundles unrelated BoM layer manager, chat,
voice-APM and stream work — only its titled
HUD-layout contract is mirrored here; the rest stays
queued. PR #619 (login draft / language a11y) remains
owed its own cycle. Unshipped at read time: direct
v2.0.0.578 tag lookup 404.

Origin semantics: global HUD scale 0.50–1.75
(default 1.0), horizontal/top/bottom edge padding
0–0.30, non-finite resets, clamping, presets
none/compact/comfortable/safe_inset matched within
0.006, persisted hud_global_scale /
hud_padding_horizontal / hud_padding_top /
hud_padding_bottom, effective per-HUD scale =
per-HUD × global, no-op global update does not bump
revision, anchor padding pulls edge HUDs inward and
recentres centred HUDs, zero padding = legacy anchor,
slider steps 0.05 scale / 0.02 padding, 2D inset =
padding × 80 capped 24.

macOS translation (mouse+keyboard, multi-window
resizable, menu bar; Swift+SwiftUI, Filament/Metal;
never an iOS copy): per-account UserDefaults keys
(HudSettings pattern credited), insets in points,
top inset below the titlebar (menu bar not
double-counted), per-window inset clamp preserving a
480×320 usable viewport, Command-0 reset / preset
menu commands. Credited HudPlacement (anchors 31–38),
MacHudSlotCoordinator, MacWorldHudSlotHubPolicy484.

- `Linkpoint/MacHudOverlayLayout583.swift` — settings,
  presets, snapping, effective scale, window insets,
  anchor math, revision state.
- `Linkpoint/MacHudOverlayLayout583TestVectors.swift`
  — golden checks incl. Android test values.
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...330/331), additions only.

Defects not copied: Android anchor shift 2×padding
has no overshoot guard — at maximum padding a
top/left HUD crosses the centre to −0.1/+0.1; here
the shift caps at |anchor|. Android isDefault reads
raw fields (negative padding counts as default);
here it reads normalized values.

Verification: python replica PASS, swift_balance
([],0) both files via vectors.py import, pbxproj diff
vs remote head additions only. No Xcode —
UNVERIFIED-ON-APPLE.

Catch-up: G-583-mac-1 live wiring (Settings pane
sliders/presets, renderer + picking consume layout
per window), G-583-mac-2 Xcode proof. PR #619 and
the bundled BoM/chat/voice remainder of 764e98e0
still owed. Parked c511/c519 untouched; base
untouched.
