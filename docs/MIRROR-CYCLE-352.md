# Mirror cycle 352 (macOS) — MoreScreens hub 4-pack style branches

Target: R4 = the `MoreScreens.kt` hunks (+431/−34) from
Android `a60b1d1c` ("feat(viewer): add new UI layout packs
and movement preferences", v2.0.0.106), remote Android head
`d7557524`. The More-hub rewrite ONLY — profile card,
quick-tiles grid, three sectioned lists, per-pack shape /
surface / border whens — for the 4 new packs (PIP_BOY /
STARGATE_COMMAND / LIQUID_GLASS / M3_EXPRESSIVE), plus the
CRT call site in `SettingsScreen` (verified-already on
macOS). Fourth bounded piece of the §1c remainder (R1 done
cycle 349; R2 done cycle 350; R3 done cycle 351; R4 this
cycle; R5 DesignPackShells + Root dispatch + CRT riders).
Depends on R1 (`MacSettingsThemeStyle`, cycle 349) and R2
(`MacAppearancePicker` + CRT store default, cycle 350).

Remote macOS sha: `d3788f4e36d10916b77955f68ca906cbeb2521f1` (local twin
`d976a902d176204e9a8a32fa3be53e51fc2bdd90`; remote head verified fresh after
the PATCH — tree `4d98935d266b00d4757fd524d86752fa869363ab` == local target tree,
parent `5f6649e232ea6f90300b6bc84b737642fdc3f56a`).

## Android source (verified this cycle, not trusted from the brief)

- Compare `cea65f1a...a60b1d1c` read fresh (STATUS 200, 46
  files): `MoreScreens.kt` +431/−34. Patch in
  `hidden_files/c352/MoreScreens.kt.patch`.
- Blob at `a60b1d1c`, SHA-verified locally (git-blobs API +
  base64-to-bytes, recomputed `blob <len>\0` SHA-1 == tree
  entry): `MoreScreens.kt`
  `4af3a13174960ac511ec1173c9be0203259113f9` (63,386 B,
  1,293 lines). Parent blob
  `74613d7bafe38a77a1e54ac8d8372d81c9adc744` (43,455 B,
  896 lines). Tree at `a60b1d1c`: 761 entries, NOT truncated.
  Local diff recomputed from the two blobs: +431/−34 exactly.
- All seven hunks live inside `MoreScreen(host)` (:212) and
  `SettingsScreen` (:711), plus the enum rework (:87–:210);
  no other function in the file is touched.
- `AppearancePicker.kt` also moves +279/−5 in the same commit
  — that is R2's file (live preview card + CRT switch,
  `LocalCrtEffectsEnabled` default true), already mirrored in
  cycle 350. The R4 hunk there is the call site only
  (`:808–:817`).

## Files

- `Linkpoint/MacMoreHub.swift` (new): `MacMoreSection` (3
  sections) + `MacMoreDestination` (17 destinations: label /
  shortTitle / subtitle / SF Symbol / section / quick-tile
  flag) + `MacMoreHubStyle` (pure tables + geometry: profile /
  tile / section corner radii, surfaces with alphas, shared
  card border, hub spacing, presence dot / title / label,
  tile title via R1 `formatTitle`, all geometry constants) +
  `MacMoreHubView` (SwiftUI hub: profile card + 2-column
  quick-tiles grid + three sectioned lists; UNMOUNTED —
  D-C352-11).
- `Linkpoint.xcodeproj/project.pbxproj`: new file, IDs
  `…163` (next after cycle 351's `…162`), all four places.
- `docs/MORE-HUB-MACOS.md` (new): parity spec
  (D-C352-1..D-C352-10, §2–§3 line pins, §4 R1/R2/R3
  consumption verdicts).
- `docs/MIRROR-CYCLE-352.md` (this file).

## Decisions (D-C352-*) — full text in MORE-HUB-MACOS.md

- D-C352-1 Destination table authored whole (17 entries,
  verbatim labels/subtitles; Material icons → SF Symbols).
- D-C352-2 `else` arms: shapes fall back to the pack's own
  `cornerLarge` / `cornerMedium`; border `else` returns nil
  when `borderWidth` is 0.
- D-C352-3 Surfaces follow D-C350-6 (established R2/R3
  mapping).
- D-C352-4 Presence is an init parameter (`MacPresenceStatus`)
  — base has no `presenceConfig` / `setPresence`; the mount
  supplies it from the local store.
- D-C352-5 Account label + profile action are init
  parameters — macOS has no `activeAccountLabel()` /
  `openOwnProfile()`; nothing guessed.
- D-C352-6 `LazyColumn` → `ScrollView` + `LazyVStack`;
  clickable rows → `Button` + `PlainButtonStyle`; testTags →
  accessibility labels; divider with 48pt leading inset.
- D-C352-7 No destination bodies in this file — table only;
  wiring is the mount's work (R5).
- D-C352-8 CRT: no new wiring — verified-already (R2).
- D-C352-9 (OPEN) Surface-slot disagreement: D-C350-6 says
  `surfaceContainerLow` → `surface2`, the NavChromeGeometry
  slot map says `surfaceLow`; `surface2 == surfaceHigh` in
  `MacTheme.swift`. R5 reconciles.
- D-C352-10 Scope negatives: no `setMovement`, no
  forward/back, no pad, no joystick, no `DesignPackShells`
  port, no Root dispatch, no iOS code, no base-seed touch.

## New gaps (D-C352-x)

- D-C352-11 (MOUNT, R5): `MacMoreHubView` is unmounted — no
  More surface exists on macOS. The mount needs the session
  feed (account label, presence status) plus the 17
  destination → panel wirings; R5 Root dispatch work owns
  it. Deliberately NOT grafted onto the docked session
  window's MORE · LEGACY strip (different surface).
- D-C352-12 (VERIFY, first Xcode build): the 17 SF Symbol
  names + the avatar-corner branch + the `Button` +
  `PlainButtonStyle` row form are unchecked until Xcode;
  all are checklist items in the file banner.
- D-C352-13 (TRANSLATION, open): `else`-arm shapes use the
  pack's own `cornerLarge` / `cornerMedium` for Android's
  theme-level `shapes.large` / `shapes.medium` (D-C352-2).
  Same class as D-C351-12; revisit if M3 shape tokens are
  ever pinned.

## Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only turning.
This leg changes NO forward/back behaviour on macOS: it adds
a hub destination table + style tables + an unmounted
SwiftUI view; there is no live forward/back path on macOS
today (no viewport, no dispatch loop, no prior `setMovement`
call site), and none is added. When the world view lands,
forward/back will MOVE via the cycle-346 dispatch adapter.

## Stale stick

This leg adds no joystick state, so there is nothing to
reset here. The cycle-347 pad model (`MacWorldMovementPadModel`)
already observes the cycle-338 store and resets joystick
state to NEUTRAL on EVERY movement-style change from any
path; a layout-pack change is not a movement-style change
and does not alter the stick's meaning, so no new reset call
site is needed. `MacMoreHubView` takes no style input and
mounts no pad. (R4 adds no style-change call site on any
shell — the hub only READS `layout`; the CRT toggle it wires
on Android is a preference, not a layout-pack change.)

## V-910.1 — not regressed

The LCARS chat-bar inputShape 20/10/20/10 and feed shape
16/8/8/8 live in `MacNavChromeGeometry.swift` (:503, :529),
untouched by this leg; vectors Part D re-asserts both values
still hold.

## Base gaps

None new (pure theme/UI dressing + an already-wired CRT call
site; base-seed untouched, head `f251ca87`). The pre-existing
presence gap stands: base has no `presenceConfig` /
`setPresence` — the hub reads presence from the local macOS
store, never from base (D-C352-4).

## Verification

- Android source re-verified from SHA-matched `a60b1d1c`
  blobs (line pins in the spec §1–§3).
- Independent Python re-implementation
  (`/tmp/c352-vectors.py`, log
  `hidden_files/c352/c352-vectors.log`) — **230/230 PASS**
  (Part A Android numbers ~150: every 4-pack branch value,
  border, geometry constant, label and subtitle re-parsed
  from the Kotlin blob and matched against the Swift file;
  Part B structure ~20: view/enum presence, exhaustive
  4-pack + default arms, code-only scope negatives,
  proper-scanner balance; Part C pbxproj ~9: IDs `…163` in
  all four places, 258 Sources entries / 257 unique IDs
  with the sole duplicate the pre-existing `…12E`
  collision; Part D scope negatives + V-910.1 + neighbours
  ~25). Seven script bugs caught by running it (comment-text
  false positives on the movement/CRT checks, scanner
  return shape, Sources-list regex counting def lines,
  section-enum regex) — all fixed in the script; staged code
  unchanged by the script fixes.
- `vectors.py` `swift_balance` on the new Swift file
  (module import — no CLI mode): `([], 0)`.
- pbxproj referential validation: new IDs `…163`
  present in all four places; 258 buildfiles, 0 missing
  fileRef; 258 Sources entries, 257 unique IDs (the one
  duplicate Sources entry is the pre-existing `…12E`
  collision, also at HEAD); the `…12E` collision
  untouched (10 occurrences).
- Base-seed untouched (U-67 in flight). No WORK-QUEUE
  claim. No iOS code. Shared Apple STATE.md NOT edited
  (per brief).
- No Xcode compile — Apple proof pending. No Swift test
  file (no test target exists — established precedent).
- Disk 55 GB free at start — AT the floor (source-only,
  no downloads). Disk at end: 55 GB — unchanged.
- Lock: no Apple loop session in flight at leg start (sessions
  917/918 complete); this leg works in mac-seed, a separate
  repo/tree; STATE.md not edited.
- Push: remote head re-read fresh immediately before
  pushing (`5f6649e232ea6f90300b6bc84b737642fdc3f56a`);
  its tree `04d9148fc8d45f771516642c1aeeff16d8bea6fd` ==
  local HEAD tree — sync gate holds. Pushed via
  `push/api_push_linkpoint_mac.py` +
  `patch_ref_linkpoint_mac.py` (literal shas, no
  substitution, no chaining). Remote commit
  `d3788f4e36d10916b77955f68ca906cbeb2521f1` (tree verified == local target
  tree). Record-fill commit below is the second push of
  this leg.
