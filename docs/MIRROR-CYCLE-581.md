# Mirror cycle 581 (macOS) — Android PR #640 progress track tokens

Target: newest substantive Android landing in
b576dba4..e63c6fe3 = PR #640 "Add progress track tokens to
LookResolver and migrate shared kits to ThemedCard", merge
e63c6fe3, head 0219763a, 8 files. Queued delta PR #589
stays queued. Shipped status at read time: merged to
Android main 2026-12-14T17:27Z; Publish run pending, no
release containing it verified yet.

Origin semantics: `trackShapeFor` by look.card (FLAT
rectangle; CAP/TONAL pill 999; CHAMFER cut
max(cornerSmall,4); BOX/RULE/QUIET rounded(cornerSmall)
or rectangle at 0; SOFT pill at cornerSmall>=10 else
rounded(max(cornerSmall,6))) exposed as
`progressTrackShape`; `controlBorderWidth =
max(borderWidth,1)`. ThemedLinearTrack (h6) /
ThemedStackedTrack (h16, min segment 3) default to that
shape + border, explicit override wins, call-site
MaterialTheme.shapes overrides removed. Shared state
kits, async failure/banner, and 6 destination cards
migrated raw Surface -> ThemedCard (badgeShape icon/
severity boxes, tileShape detail boxes, progressTrackShape
skeleton bars, semantic banner colours, one-line ellipsis
on inflow/outflow amounts).

macOS translation (mouse+keyboard, multi-window resizable,
menu bar; Swift+SwiftUI, Filament/Metal; never an iOS
copy): pure stateless token/geometry contract shared by
every window; tracks are non-interactive VoiceOver meters,
retry/dismiss stay Tab/Cmd-R/Esc per MacAsyncState571.
Credited MacLookPrimitives544 (card chrome),
MacAsyncState571, MacLayoutPacks (17 packs, no look.card
field — pack->card mapping still owed, none invented).

- `Linkpoint/MacProgressTrack581.swift` — shape tables,
  control border, linear/stacked geometry, kit surfaces,
  banner chrome, amount-card rule.
- `Linkpoint/MacProgressTrack581TestVectors.swift` —
  golden checks for every card style + geometry edges.
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...326/327), additions only.

Origin defects not copied: NaN progress/fraction/corner
sanitised (origin propagated NaN); negative sizes clamped;
stacked truncation reported instead of silently hiding
segments.

Verification: python replica PASS, swift_balance ([],0)
both files via vectors.py import, pbxproj diff vs remote
head additions only. No Xcode — UNVERIFIED-ON-APPLE.

Catch-up: G-581-mac-1 live SwiftUI wiring (state kit,
destination windows, cache/teleport sheets, pack->card
registry), G-581-mac-2 Xcode proof. Parked c511/c519
untouched; base untouched.
