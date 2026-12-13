# Mirror cycle 531 (macOS): unified shape editor + reactive PBR BoM

Android PR #379 "Unify shape editor state, wearable load
safety, and reactive PBR BoM layers" (merge 531c9dc7,
head 6a5890a4, base 5486102b, 15 files +1069/-298),
read exactly via PAT gh.py (GH_LIMIT=1000000,
STATUS 200); Android head aaf71c41, mac bebfa1fe,
base ecf69357 (untouched).

Semantics (diff, not PR body): per-slot WearableLoadState
(Loading/Loaded/LoadFailed) with no createDefault
fallback on grid load failure (banner + Retry, in-place
Save disabled, dirty draft retained); shared editor state
(saved/draft per slot, dirtySlots, syncPending) where
clean editors rehydrate on appearanceRevision and dirty
clears only on AppearanceSyncState.Succeeded in flight;
slider derivation keyed by (slot, category, query,
isMale) with sex filtering (105 female-only, 678
male-only, 33/11001 both); hover PARAM_ID 11001 /
IDX 248, byte 127/128 neutral, preview preserved on
unrelated edits; structuralRevision + material
completionRevision bump on attachment/override/material
change, never pure motion; BoM hidden classic slots from
glTF PBR BASE_COLOR (override wins) + PBR overrides;
per-itemId take-off for stacked layers. Stray
SharedTextureCacheCoordinator clockNs slice already
mirrored cycle 524 — credited, not duplicated.

Prior mac credit, untouched: MacShapeEditorPolicy487,
MacShapeSaveBakePolicy479, MacAppearanceWirePolicy488,
MacWearableCodecPolicy530, MacTextureUploadBudget524.
c511+c519 staged untouched; shared Apple STATE not
edited (race).

Landed: MacShapeBomPolicy531 + 44 pinned vectors
(pbxproj 02BC/02BD, unique), translated to macOS
parameters: one shared state across Appearance window,
detached Shape inspector and menu bar; sidebar
slot/category counts, Cmd-F search, slider+stepper
pairs, Cmd-S / Cmd-Shift-S, Cmd-R retry, document-edited
dot, VoiceOver polite banner status. Policy-only; no
SwiftUI wiring faked, no entitlement change.

Defects recorded, not copied: (1) onWearableSaved
baseline polluted by other dirty slots — baseline moves
only when none remain; (2) onWearableDiscarded losing
other slots' edits — refused while others dirty;
(3) onWearableLoaded clobbering a dirty draft — draft
kept; (4) PR-body Save-As claim vs actual active-
wearable gate — explicit canSaveAsCopy; (5) non-atomic
structuralVersion++/assign-after-increment revision
races — single-value bump, no regression; (6) hover
neutral-byte discontinuity kept exactly, pinned.

Verification: swift_balance via vectors.py import
(both files clean); python mirror of hover/sex logic
PASS; pbxproj IDs unique against remote tree.
UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: live wiring (shared ObservableObject across
windows, sidebar/search/save/retry surfaces, revision
publishers from scene/material caches, BoM card +
per-item take-off in outfit window, menu-bar items);
first Xcode run executes pinnedVectors531().

Remote: cd735f42 (tree 1672ae17), parent bebfa1fe verified.
