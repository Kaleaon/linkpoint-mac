# Mirror cycle 565 (macOS): shared state kit (state block + skeletons)

Origin: Android head `16c066df` is PR #573 (Robolectric /
managed-device test infrastructure — no user-facing contract, not
mirrored as app behaviour). Newest substantive landing since cycle
564 is PR #540 (merge `7cbeceea`) "Add shared state kit, live
SimStats telemetry, and 22-screen canonical parity". This leg
mirrors one bounded chunk: `StatePrimitives.kt` (483 lines) —
`LinkpointStateBlock` (empty/loading/error/offline) plus
`SkeletonCardList` / `SkeletonTree` / `SkeletonDetail`.

Landed: `Linkpoint/MacStateKit565.swift` +
`Linkpoint/MacStateKit565TestVectors.swift` (pbxproj FA/FB).

macOS translation only (Kaleaon/linkpoint-mac): mouse + keyboard
(Return = primary action, Escape = secondary, focus ring),
multi-window resizable UI (block centred in its window/panel,
520 pt cap, shrinks with the window), menu-bar mirroring of the
actions, sandbox diagnostic handling (display-only; export via
save panel). No iOS touch/single-window/safe-area parameters, no
Android shell code.

Contract: four kinds with default SF Symbol, accent role
(primary/primary/error/warning), container/border treatment;
loading shows loader when indeterminate and a clamped 6 pt track
when determinate; optional title, message with localised fallback,
capped monospace diagnostic, primary/secondary actions gated on
label + handler; error announces assertively, other kinds and
skeletons politely, identifiers `linkpoint_state_block_<kind>` /
`skeleton_*`; skeleton card/tree/detail bar plans with the origin
fractions, indents and alpha steps; shimmer 0.32–0.78 over
1050 ms reversing, reduced-motion midpoint 0.55.

Origin defects not copied: NaN progress surviving `coerceIn`;
progress track on non-loading kinds; blank message rendering
empty; unbounded title/message/diagnostic; unbounded skeleton
count/rows; NaN skeleton bar fraction; 48 dp touch targets
(macOS uses 28 pt controls + keyboard equivalents); shimmer
running in occluded/background windows.

Verification: swift_balance via fixed Apple vectors.py import;
Python replica of the vector logic. No Xcode here.

UNVERIFIED-ON-APPLE. Catch-ups: G-565-mac-1 live wiring (SwiftUI
state block + skeleton views in windows/panels, menu items,
VoiceOver announcements, localised strings); G-565-mac-2
Xcode/Appetize compile + on-device check. Not folded in: #537
wearable UDP persistence, #573 test infrastructure, #540
SimStats/screen-parity remainder, macOS #487 gyro catch-up
(cycle 561, flag-blocked) still owed.
