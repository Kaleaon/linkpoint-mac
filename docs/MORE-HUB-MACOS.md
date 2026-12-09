# More hub — macOS parity spec (mirror cycle 352, Android a60b1d1c)

Target: R4 = the `MoreScreens.kt` hunks (+431/−34) from Android
`a60b1d1c` ("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106). Fourth bounded piece of the §1c
remainder (D348-18; R1 cycle 349, R2 cycle 350, R3 cycle 351).

## §1 Android source (verified this cycle, not trusted from the brief)

- Compare `cea65f1a...a60b1d1c` read fresh (STATUS 200, 46 files):
  `MoreScreens.kt` +431/−34. Patch in
  `hidden_files/c352/MoreScreens.kt.patch`.
- Blob at `a60b1d1c`, SHA-verified locally (git-blobs API +
  base64-to-bytes, recomputed `blob <len>\0` SHA-1 == tree
  entry): `MoreScreens.kt`
  `4af3a13174960ac511ec1173c9be0203259113f9` (63,386 B, 1,293
  lines). Parent blob
  `74613d7bafe38a77a1e54ac8d8372d81c9adc744` (43,455 B, 896
  lines). Tree at `a60b1d1c`: 761 entries, NOT truncated.
  Local diff recomputed from the two blobs: +431/−34 exactly.
- All seven hunks live inside `MoreScreen(host)` (:212) and
  `SettingsScreen` (:711), plus the `MoreScreen` / `MoreSection`
  enum rework (:87–:210). No other function in the file is
  touched: `ContactsScreen`, `ContactEditor`, `CalendarScreen`,
  `shareCalendarIcs`, `LocalRegionSettingsPanel`,
  `DiagnosticsScreen`, `BlockedListScreen`, `AddBlockDialog`
  are byte-identical to the parent.

## §2 What R4 is

The old flat `ListItem` More list becomes a hub:

1. **Enum rework** (`:90–:210`). New `MoreSection`
   (AVATAR_CREATION "Avatar & Creation", WORLD_SOCIAL "World &
   Social", VIEWER_SYSTEM "Viewer & System"). `MoreScreen`
   drops `showInMoreList` and gains `shortTitle`, `subtitle`,
   `icon`, `section`, `isQuickTile`; entries reordered.
   Quick tiles: INVENTORY, OUTFITS, GROUPS, GRID_SEARCH.
   Sections: AVATAR_CREATION = GESTURES, ASSET_UPLOAD,
   CONTROLS; WORLD_SOCIAL = AREA_SEARCH, OBJECTS, PARCEL,
   SOUND, CONTACTS, BLOCKED, CALENDAR; VIEWER_SYSTEM =
   SETTINGS, DIAGNOSTICS. DEVELOPER_SETTINGS has
   `section = null` and `isQuickTile = false` — it appears
   nowhere in the hub (the parent hid it with
   `showInMoreList = false`; same outcome, new mechanism).
   17 entries total, same set as the parent.
2. **Hub rewrite** (`:212–:530`). Profile card (presence dot +
   resident name + "My profile · Bio, picks, classifieds &
   notes"), 2-column quick-tiles grid (`chunked(2)`), three
   sectioned lists headed by `ThemedSectionTitle`.
3. **4-pack whens** (`:242–:284`). `profileShape` /
   `tileShape` / `sectionShape` (corner radii),
   `profileSurfaceColor` / `tileSurfaceColor` /
   `sectionSurfaceColor`, one shared `cardBorder` — see §3.
4. **CRT call site** (`:808–:817`, inside `SettingsScreen`).
   `host.crtEffectsEnabled` is read and passed to
   `AppearanceSettingsPanel` as `crtEffectsEnabled` +
   `onToggleCrtEffects = host::setCrtEffectsEnabled`. The
   panel's own new params live in `AppearancePicker.kt`
   (R2's file, +279/−5 in the same commit) — the R4 hunk is
   the call site only.

## §3 Numbers ported verbatim (Android `MoreScreens.kt` :241–:530)

| Item | PIP_BOY | STARGATE_COMMAND | LIQUID_GLASS | M3_EXPRESSIVE | else |
|---|---|---|---|---|---|
| profileShape | 3 | 4 | 26 | 24 | shapes.large |
| tileShape | 2 | 4 | 20 | 18 | shapes.medium |
| sectionShape | 3 | 4 | 22 | 20 | shapes.medium |
| profileSurface | background | surfaceContainer | surfaceContainerHigh α0.78 | surfaceContainerHigh | surfaceContainerHigh |
| tileSurface | background | surfaceContainerLow | surfaceContainer α0.74 | surfaceContainer | surfaceContainer |
| sectionSurface | background | surfaceContainerLow | surfaceContainerLow α0.72 | surfaceContainerLow | surfaceContainerLow |
| cardBorder | 1.25 primary α0.70 | 1.25 primary α0.48 | 1 onSurface α0.20 | 1 outlineVariant α0.7 | borderWidth / outlineVariant, else null |

Geometry (dp == pt): content padding 12/12; hub spacing =
`SettingsThemeStyle.listSpacing(layout)` coerced ≥ 10
(`:241, :294–295`); profile card padding 14/12, row spacing
12, avatar box 44, avatar icon 28, presence dot 8
(`:327–:336`); quick-tile grid spacing 8, tile min height 68,
tile padding 12/10, row spacing 10, icon box 36, icon 20
(`:400–:431`); section list spacing 6, row min height 56,
row padding 14/10, row spacing 12, icon 22, chevron 20,
divider `outlineVariant` α0.55 with start inset 48
(`:477–:517`).

Profile card (`:297–:373`): presence dot ONLINE → primary,
AWAY → tertiary, BUSY → error; PIP_BOY resident title is
`"[ LABEL ]"` uppercased in primary, other packs verbatim in
onSurface; presence label uppercased when
`layout.uppercaseHeaders`; avatar box corner 4 on PIP_BOY /
STARGATE, circle otherwise; avatar box fill
`primaryContainer`, icon tint `onPrimaryContainer`; chevron
tint primary on PIP_BOY / STARGATE, `onSurfaceVariant`
otherwise. Quick-tile icon box (`:414–:431`): corner 12 on
LIQUID / M3, `shapes.small` otherwise; fill PIP_BOY primary
α0.16, otherwise `primaryContainer` α0.72; icon tint PIP_BOY
primary, otherwise `onPrimaryContainer`; title via
`SettingsThemeStyle.formatTitle(shortTitle, layout)` (R1).

## §4 R1 / R2 / R3 consumption — verified by grep, not assumed

- **R1: CONSUMED.** R4 calls `SettingsThemeStyle.listSpacing`
  (`:241`, hub spacing) and `SettingsThemeStyle.formatTitle`
  (`:436`, quick-tile titles). Both exist on macOS as
  `MacSettingsThemeStyle.listSpacing` / `.formatTitle`
  (cycle 349, R1). No new R1 work.
- **R2: CONSUMED (call-site only).** R4 imports
  `ThemedSectionTitle` and passes the CRT preference into
  `AppearanceSettingsPanel`. On macOS the section title is
  the `MacMoreHubSectionTitle` shape (same as the private
  `MacQuickPrefsSectionTitle`), and the CRT call site is
  VERIFIED-ALREADY: `AppearanceSettingsView` already passes
  `store.settings.crtEffectsEnabled` into
  `MacLiveDesignPreviewCard` and already shows the Pip-Boy-only
  CRT toggle bound to the same store (cycle 350, R2). The R4
  CRT hunk adds nothing macOS does not already have.
- **R3: NOT CONSUMED.** Zero occurrences of `PeopleScreens`,
  `RadarScreen`, `RadarScope` or `PresetGroupHeaderStrip` in
  `MoreScreens.kt` (head or parent). The hub styles itself
  from `NavChrome` whens + `SettingsThemeStyle`, like R3's
  radar did from raw `MaterialTheme` values — the R1/R2
  consumption the R1..R5 split assumed does not exist in
  either file. (Same correction as cycle 351 finding 2.)

## §5 Decisions (D-C352-*)

- D-C352-1 Destination table authored whole: all 17 entries
  with verbatim labels / subtitles / section / quick-tile
  flags; Android `Icons.Filled.*` translated to SF Symbol
  names (`archivebox`, `tshirt`, `person.3`,
  `magnifyingglass`, `waveform`, `icloud.and.arrow.up`,
  `gamecontroller`, `scope`, `cube`, `map`,
  `speaker.wave.2`, `person.text.rectangle`, `nosign`,
  `calendar`, `gearshape`, `stethoscope`, `hammer`).
  Symbol names are unchecked until the first Xcode build
  (D-C352-12).
- D-C352-2 `else` arms preserved: shapes fall back to the
  pack's own `cornerLarge` / `cornerMedium` (macOS
  `MacLayoutPack` fields) for Android's theme-level
  `shapes.large` / `shapes.medium`; the border `else` arm
  returns nil when `borderWidth` is 0 (Android's `else null`).
- D-C352-3 Surfaces follow D-C350-6 (`surfaceContainer` →
  `surface`, `surfaceContainerLow` → `surface2`,
  `surfaceContainerHigh` → `surfaceHigh`), like R2/R3.
- D-C352-4 Presence is an init parameter
  (`MacPresenceStatus`), NOT a base read: base has no
  `presenceConfig` / `setPresence` (live presence BLOCKED ON
  BASE), so the mount supplies it from
  `MacPresenceSessionAdapter.config.status` (local store).
  Dot colours primary / tertiary / error; label via
  `MacPresenceStatus.label`, uppercased when
  `layout.uppercaseHeaders`.
- D-C352-5 Account label + profile action are init
  parameters (`accountLabel: String`,
  `onOpenOwnProfile: (() -> Void)?`): macOS has no
  `activeAccountLabel()` / `openOwnProfile()` symbols, so
  nothing is guessed — the mount supplies them.
- D-C352-6 `LazyColumn` → `ScrollView` + `LazyVStack`;
  `clickable(role = Role.Button)` rows → `Button` +
  `PlainButtonStyle` (Return/Space activates, Tab moves in
  order); `testTag`s → `accessibilityLabel`s;
  `HorizontalDivider` → `Divider` with leading inset 48.
- D-C352-7 No destination bodies in this file: the 17
  destinations are a table only. Wiring a destination to its
  panel is the mount's work (R5).
- D-C352-8 CRT: no new wiring (see §4 — verified-already).
  The macOS CRT stance stays: overlay ported as an R2-local
  equivalent with default true (D-C350-5); R4 reads it, adds
  no call site, leaves it untouched. R5 reconciles the
  cross-shell divergence.
- D-C352-9 (OPEN) Surface-slot disagreement: D-C350-6 says
  `surfaceContainerLow` → `surface2`, while
  `MacNavChromeGeometry.swift`'s slot map says
  `surfaceContainerLow` = `surfaceLow`; and in
  `MacTheme.swift` `surface2 == surfaceHigh == rawSurf2`, so
  D-C350-6 collapses Low and High to the same value. This
  file follows D-C350-6 like R2/R3; R5 reconciles.
- D-C352-10 Scope negatives: no `setMovement`, no
  forward/back, no pad, no joystick, no `DesignPackShells`
  port, no Root dispatch, no iOS code, no base-seed touch.

## §6 New gaps (D-C352-*)

- D-C352-11 (MOUNT, R5): `MacMoreHubView` is UNMOUNTED — no
  More surface exists on macOS. The mount needs the session
  feed (account label, presence status) plus the 17
  destination → panel wirings; R5 Root dispatch work owns
  it. Deliberately NOT grafted onto the docked session
  window's MORE · LEGACY strip (that strip lists unmigrated
  panels — a different surface).
- D-C352-12 (VERIFY, first Xcode build): the 17 SF Symbol
  names + the `RoundedRectangle` / `Circle` avatar-corner
  branch + the `Button` + `PlainButtonStyle` row form are
  unchecked until Xcode; all are checklist items in the file
  banner.
- D-C352-13 (TRANSLATION, open): `else`-arm shapes use the
  pack's own `cornerLarge` / `cornerMedium` for Android's
  theme-level `shapes.large` / `shapes.medium` (D-C352-2).
  Same class as D-C351-12 (frame shape); revisit if M3 shape
  tokens are ever pinned.

## §7 Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only turning.
This leg changes NO forward/back behaviour on macOS: it adds
a hub destination table + style tables + an unmounted
SwiftUI view; there is no live forward/back path on macOS
today (no viewport, no dispatch loop, no prior `setMovement`
call site), and none is added. When the world view lands,
forward/back will MOVE via the cycle-346 dispatch adapter.

## §8 Stale stick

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

## §9 V-910.1 — not regressed

The LCARS chat-bar inputShape 20/10/20/10 and feed shape
16/8/8/8 live in `MacNavChromeGeometry.swift` (:503, :529),
untouched by this leg; vectors Part D re-asserts both values
still hold.

## §10 Base gaps

None new (pure theme/UI dressing + an already-wired CRT call
site; base-seed untouched, head `f251ca87`). The pre-existing
presence gap stands: base has no `presenceConfig` /
`setPresence` — the hub reads presence from the local macOS
store, never from base (D-C352-4).

## §11 Verification

- Android source re-verified from SHA-matched `a60b1d1c`
  blobs (line pins in §1–§3).
- Independent Python re-implementation (`/tmp/c352-vectors.py`,
  log `hidden_files/c352/c352-vectors.log`) — see
  `docs/MIRROR-CYCLE-352.md` for counts.
- `vectors.py` `swift_balance` on the new Swift file (module
  import — no CLI mode).
- pbxproj referential validation: new IDs `…163` present in
  all four places; sole duplicate the pre-existing `…12E`
  collision (untouched).
- No Xcode compile — Apple proof pending. No Swift test file
  (no test target exists — established precedent).
- Disk 55 GB free at start — AT the floor (source-only, no
  downloads).
