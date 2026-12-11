# Mirror cycle 464 (macOS) — PR #118 parcel/event/group search actions + group modal

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. Builds on remote cc218f49 (463 record).

## Target

Android PR #118 feature 2c0aea4cd85c9b740b06e7dcfaaa337c1ebf2e4c
"feat(search): wire parcel/event/group search actions and
align group modal" (5 files +262/-38, parent abbdd3dd, read
exactly via PAT gh_file.py at feature + parent and diffed):
ViewerHost.kt host-scope teleportByRegionHandle/
teleportToParcel, GridSearchScreen.kt group-modal alignment
+ 48dp result actions, ViewerSession.kt teleportToParcel
(RLVa-gated, 8s ParcelInfo) + awaitGroupProfile alias,
ProfileIntegrationTest.kt identifier contract,
SplashGestureSearchParcelTest.kt Parcel/Event/JoinGroup
fixtures.

Credited, not duplicated: cycle-433 MacWorldMap433
(directory coordinates, maturity flags, wire ids) and
MacRlvaPolicy.canTeleportLocation(). Gap was policy+modal:
no teleportToParcel plan, no host-scope survival, no
inspector sheets on macOS.

## macOS translation

Resizable sheets in the session window, mouse + keyboard
(Return default, Escape cancel), menu/context-menu
presentable, SF Symbols, system semantic colours,
accessibility identifiers keeping Android testTag names,
48dp floor kept as the established 48pt
MacAccessibleControls row floor, "Tap" -> "Click". Never
an iOS copy.

- `MacGridSearchActions.swift` (new): parcel/event/group
  models; MacGridSearchPolicy464 (8s ParcelInfo/EventInfo/
  GroupProfile/JoinGroup timeouts, destination label,
  RLVa-first teleportToParcel plan with handle/sim-name/
  exact-error resolution, parcel/event inspector copy,
  group subtitle without role count, insignia description,
  member-title/roles lines, CHARTER heading + fallback,
  fee banner visible pre-confirm + confirm copy, founder
  visibility hidden while confirming, "Join Group (L$…)"
  label); MacGridSearchTeleportHost464 (session-window-owned
  launch retention so sheet dismissal cannot cancel, zero
  handle no-op, failures swallowed as Android runCatching);
  parcel/event/group inspector sheets (56pt insignia card,
  360pt group scroll cap, fee banner, Founder/Activate/
  Chat/Join/Confirm/Invite-Only actions, callback-driven).
- `MacGridSearchActionsTestVectors.swift` (new):
  pinnedVectors464(), 28 checks transcribing the Android
  fixtures (Builders Plaza local 128/64 Moderate, Mesh
  Workshop 140/90) and identifier contract.
- pbxproj IDs …214/…215 (fresh, beyond …195; duplicate-
  definition audit clean, 653 definitions, no dups).

## Gaps

- G-464-1: base exposes no shell verb for requestParcelInfo,
  requestEventInfo, requestGroupProfileAsync/awaitGroupProfile,
  joinGroup, or teleportToParcel — sheet callbacks and the
  host launcher wait on that surface (U-67); nothing faked.
- G-464-2: no macOS grid-search window or profile presenter
  yet, so the inspector sheets have no live presenter;
  insignia texture fetch likewise callback-supplied.
- G-464-3: first Xcode run must execute pinnedVectors464();
  Apple proof pending.

Verification: swift_balance ([],0) x2 via fixed vectors.py
import form; python mirror of label/traffic arithmetic
PASS; vectors pinned not executed, no Xcode. Disk 66 GB.

Remote: a159a825ca52082d4cacdbea05df898f94b24384, tree
13d21d5c4244ad42380f7a1ba5be281708fe07cd (verified equal
local/remote, parent cc218f49, 4 files).
