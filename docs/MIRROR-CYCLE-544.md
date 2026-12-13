# Mirror cycle 544 — macOS leg (PR #345 semantic look primitives)

Origin: Android PR #345 "Wire semantic look
primitives and sync canonical layout tokens"
(merge c13261d7, head 03a2ce76, base 391adaa4,
15 files +702/-414), read exactly via PAT gh.py
(pulls/345 + pulls/345/files) at Android head
aaf71c41.
macOS remote before: 52d78026 (cycle-543
record-fill).

Android semantics: ThemedCard consumes the
resolved look (shape/surface/content/border/
elevation, CAP 10 / FLAT 4 accent bar, RULE top
rule, QUIET bottom rule; clickable >=48dp +
Role.Button, field overrides win);
ThemedContentColumn centres at look.measure and
spaces by listSpacing; the segmented sub-view bar
dispatches on look.seg (FILL filled/bordered,
PIVOT lowercase headline + 3dp underline + forced
scroll, TEXT 2dp underline + 45% divider), labels
uppercase iff uppercaseLabels outside PIVOT,
hideOnLcars and Role.Tab preserved; IM/group
chip strips render only when look.chips and
threads exist; hub screens adopt the primitives.
Canonical sync: retro_os canonical (key win95,
alias retro_os -> win95, RETRO_OS == WIN95,
14 canonical + 7 extension = 21); SWISS head
STACK gap 16; BRUTALIST seg TEXT chips false
gap 4; CYBERPUNK gap 4; METRO void background.

Credited, not duplicated: MacLayoutPacks (pack
geometry incl. win95/metro, no semantic look),
MacPalettes/MacTheme, MacAccessibleControls,
cycle-510 focus tokens, cycle-539 overlay a11y.
Code search on mac main 52d78026: SegStyle /
ThemedCard = 0 hits.

Landed: `MacLookPrimitives544` + pinned vectors
(pbxproj 2D4/2D5) + this doc, Kaleaon/linkpoint-mac
ONLY. macOS translation: 28pt pointer target +
keyboard focus/roving arrow-key segments
(Home/End via roving index), View-menu parity,
one app-scoped look across windows, VoiceOver
button/selected traits; chips-off hides only the
strip — sidebar/menu/keyboard thread switching
stays reachable.

Origin defects not copied: RTL accent bar drawn
trailing while content pads leading (inset now
follows the bar edge; transparent accent insets
nothing); clickable card with no disabled state;
PIVOT lowercasing mangling acronyms and the a11y
label (accessibility label keeps the original);
chips-off removing the only quick switcher;
resolveKey not trimming/case-folding and byKey
silently defaulting unknown keys (unknown -> nil,
display fallback flagged, never persisted);
listSpacing ignoring the synced gap for most
cards (table pinned explicitly, not silently).

Verification: swift_balance ([],0) x2 via
vectors.py import, python replica PASS.
UNVERIFIED-ON-APPLE (no Xcode here).
Catch-up: G-544-1 live SwiftUI wiring (card/
column/segmented/chip-strip adoption in hub
windows + View menu, MacLayoutPacks look fields);
G-544-2 Xcode/Appetize verdict. Policy only.

Landed remote: 7b6834d813e33fb65936d5b37dea4f7ad9bd5882 (tree 5564e2dd1c70d74a6a9196ab1badd49966dc6e55).
