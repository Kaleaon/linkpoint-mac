# Mirror cycle 530 — macOS leg

Origin: Android PR #332 "Unify wearable codecs and avatar_lad.xml
slider bounds" (merge 629029d6, 9 files +682/-654). One canonical
`LLWearable` v22 codec replaces the duplicate parsers/serializers:
parse versions 16..22 with BOM/trailing-NUL stripping, optional
description line that never consumes a section header, typed
permissions/sale_info, insertion-order parameters and textures
including `NULL_UUID` and unknown IDs, serialize v22 with no extra
blank line before `\tpermissions` and true `avatar_lad.xml` range
floats; `ShapeSliderSpec` keeps a single canonical
`valueMin`/`valueMax` pair, curated non-shape sliders are hydrated
from `wireParams` bounds, editable shape sliders win flat lookup on
shared IDs 656/675/676/678, and lookup is type-aware. This closes
the corruption class where 64 of 83 shape parameters (the non-unit
ones) were written as normalized 0..1 floats.

Existing macOS coverage credited: cycle 479 `MacShapeSaveBakePolicy`
(old duplicate codec — drops `NULL_UUID`, blank line before
permissions, sorted `%.4f` output, opaque permission blocks, any
version accepted, no description) and cycle 487
`MacShapeEditorPolicy487` (bounds conversion). Neither had the
canonical typed codec, hydration, or shared-ID precedence.

Landed: `Linkpoint/MacWearableCodecPolicy530.swift` +
`MacWearableCodecPolicy530TestVectors.swift` (pinnedVectors530)
+ pbxproj entries (IDs ...2BA/...2BB, defs unique verified).

macOS translation: value-type codec for the Appearance inspector
(resizable window, slider + numeric stepper pairs, Cmd-S /
Cmd-Shift-S, menu-bar items sharing one state). No iOS/Android
shell copied. Head 15287d5a checked first: it is only the
cycle-529 record-fill (1 doc file), nothing duplicated; the
c511+c519 staged queue was not touched.

Origin defects recorded, not copied: malformed parameter/texture
lines and duplicates are dropped/overwritten silently while still
counting toward the declared total (here: `issues` list on the
parse result); an invalid permission mask silently keeps
`PERM_ALL`, widening rights (here: fail closed to 0 + issue);
negative sale price and unknown sale type pass verbatim (here:
clamped/flagged); `applyToVisualParams` truncates the byte while
`writeSlider` rounds (here: rounding everywhere); normalized NaN
passes `coerceIn` into the asset (here: default fallback);
unhydrated non-shape sliders silently keep unit bounds (here:
`hydrated` flag for the host to surface).

Shared-core candidate (base untouched, U-67): the canonical codec
+ slider table belong in linkpoint-base commonMain once U-67
lands; this shell policy is the macOS contract until then.

Landed head: e1394af47620407eb085bda1302414c5ec048d73
(record-filled; Xcode/Appetize verdict still owed,
G-530-2 open on macOS).

Catch-up: G-530-1 live wiring (retire the cycle-479 codec call
sites onto this contract, Appearance inspector save/save-as,
baking call site filtering `NULL_UUID`, base slider-table
hydration); G-530-2 Xcode/Appetize verdict. UNVERIFIED-ON-APPLE.
