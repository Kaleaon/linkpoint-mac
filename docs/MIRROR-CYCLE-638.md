# Mirror cycle 638 — macOS leg

Target (a): Android #853 (`c2e53bad` + test-trim
`22137145` on `8003e9d5`, PAT compare read exactly).
Apple `c0c125db..731aaa60` (and successor `8a145f84`)
are Apple-internal compile fixes — nothing to mirror.

Semantics: Friends own-name header stacked
unconditionally (full panel width, one line, ellipsis,
blank -> "Friends", Conference/My Profile actions flow
underneath); segmented sub-view bar scrolls by panel
width (`requested || pivot || adaptive || width < 360`),
whole labels when scrolling, equal-share otherwise.

macOS: `MacFriendsHeaderPolicy638` + test vectors.
No live FriendsScreen exists on linkpoint-mac yet
(code search at `2da58dc5`), and
`MacLookPrimitives544.segmentedChrome` takes no width
input — this policy is the binding layout contract for
that surface: resizable sidebar width (not window),
trackpad/shift-wheel/arrow-key tab scroll, 28pt desktop
min height, full name as tooltip/accessibility.
Degenerate (non-finite/non-positive) width scrolls —
labels stay whole. UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: live Friends view wiring when it lands;
@Observable batch 20 (~21 stores remain, 75/96);
first Xcode vectors run.
