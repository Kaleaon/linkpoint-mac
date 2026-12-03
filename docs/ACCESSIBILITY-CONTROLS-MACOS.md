# Accessible form controls + live-region semantics — macOS

Mirror cycle 90 — trunk: Linkpoint-Android merge `6f17fea9`
(PR #12 "feat(a11y): add accessible form controls and live-region
semantics across Compose UI", parents `0fb524a8` + `b3a47522`,
merged 2026-12-03T03:27:03Z; 19 files, +1815/−651, 8 commits).
Trunk refs (SHA-verified): `hidden_files/c90-ref-android/`
(`compare.json`, `AccessibleControls.kt`,
`AccessibleControlsTest.kt`, `ChatScreen.kt`,
`LinkpointLoadingState.kt`, `LoginScreen.kt`,
`TeleportModalSheet.kt`).

WCAG 2.2 SC 4.1.2, 1.3.1, 3.3.2 + SC 4.1.3, 3.3.1, 1.4.1,
1.4.3, 1.4.11 govern; the trunk diff governs the contract;
this doc is the translation record. RESTRICTION (s287): PR #6's
merge `9d206282` is a FLAGGED fetch — no PR #6 content anywhere
in this tree. The XR push is untouched.

## What landed this cycle (macOS)

`Linkpoint/MacAccessibleControls.swift` (NEW) — the trunk's
`AccessibleControls.kt`, translated:

- `MacSliderValueUnit` + `MacAccessibleControls.formatSliderValue`
  — the trunk's seven formats, transliterated exactly (`75%`,
  `15°`, `256 MB`, `64.0 mm`, `4.5 m`, `1.25x`, `120000`).
  PERCENT takes a normalized 0...1 value; the rest take domain
  values.
- `MacSwitchRow` / `MacCheckboxRow` / `MacRadioRow` — one merged
  VoiceOver focus stop per row (title + summary + indicator),
  48 pt row floor, full keyboard operability (Tab to focus,
  Space toggles / selects). Switch = native `Toggle` +
  `.switch` style; checkbox = native `Toggle` (the macOS
  default style IS a checkbox); radio = a plain `Button` with
  the `.isSelected` trait + "Selected"/"Not selected" value
  (SwiftUI has no native radio row on macOS).
- `MacLabeledSlider` — label as the accessibility label, the
  domain-formatted value as the accessibility value.
- `macPoliteStatus()` / `macAssertiveAlert()` view modifiers —
  `.accessibilityLiveRegion(.polite/.assertive)`, the macOS
  live-region mechanism (macOS 14 deployment target; the
  `MacInventoryView` precedent already uses it). An explicit
  announcement string replaces the visible text as the spoken
  label (the trunk's `mergeDescendants` announcement form).
- `macDeterminateProgress(percent:description:)` — the trunk's
  "Teleport progress" description + percent value.
- `MacTeleportMilestone` (Resolve 15 / Contact 40 / Prepare 65 /
  Arrive 90) + `resolveTeleportMilestoneState` (transliterated
  verbatim, including the dead-in-practice `clamped >=
  nextThreshold` branch) + `resolveTeleportMilestoneColors`
  (over `MacRGB`) + `MacTeleportMilestoneRow` — one tile per
  milestone, one VoiceOver element ("Milestone Resolve", value
  = state), contrast-safe colors.
- `MacChatAnnouncementLine` + `MacChatAnnouncementCoalescer` —
  the trunk's `ChatEntry` shape + `ChatAnnouncementCoalescer`,
  transliterated: scrollback suppressed on mount, outgoing +
  muted + blank filtered, 1500 ms throttle, "You"/"Incoming"
  prefixes, "(whispers)"/"(shouts)" bodies, coalesced bursts
  ("2 new messages. Latest from Bob: …"). Group chat lines
  announce as IMs.
- `MacAccessibleControls.formatChatRowAnnouncement` — the
  single-stop row announcement ("Incoming · Sam Builder, 12:30
  PM: (shouts) Welcome!").

Applied to the shell this cycle:

- `LoginView` (first — the first screen a VoiceOver user
  meets): the save-account toggle is now a `MacCheckboxRow`
  (title + Keychain summary, 48 pt, one stop); the login error
  is an assertive live region; "Logging in…" is a polite
  live-region status (indeterminate progress + Polite, the
  trunk's `LinkpointLoadingState` rule); the MFA sheet's
  instruction is polite and a failed MFA answer shows its
  error assertively inside the sheet; the custom-start
  validation error is polite.
- `TeleportProgressView` (+ both call sites): determinate
  progress semantics ("Teleport progress", percent value), the
  four-stage milestone row (theme passed in — required, never
  defaulted), status text polite, error assertive.
  `LinkpointApp`'s teleport window passes
  `appearanceStore.resolved`; `SessionView` declares the
  appearance environment object (it lives inside the main
  window group, the `LoginView` precedent) and passes
  `appearance.resolved`.
- `MacGroupChatView` (the one live chat surface on macOS): each
  transcript row is one merged VoiceOver stop with the trunk's
  row announcement; outgoing senders read "You" (visible text
  too — identity is never color alone, WCAG 1.4.1, the
  `ChatHistoryView` precedent); the coalescer ingests
  `adapter.lines` and publishes its announcements as a polite
  live-region status line under the transcript (empty until
  the first incoming message after mount).
- `DirectorView`: the keyframe field-of-view slider is now a
  `MacLabeledSlider` (label "Field of view", 30...120°, step 1,
  spoken value "60°").

Contrast was RE-MEASURED on the macOS surfaces: the Part R
vectors run the 240-combination matrix (30 palettes × 8 layout
packs) through the macOS theme builder + this file's milestone
resolver, asserting ≥ 4.45 text / ≥ 2.95 chrome (the trunk's
thresholds, the Part C convention). The trunk's
240-combination claim is NOT carried over — the macOS numbers
are the macOS run's own.

## Decisions (D-R90-*)

- D-R90-1 — `MacRGB` is opaque-only, so the trunk's
  translucent item background (`surfaceVariant` at 0.5 alpha)
  is composited here as `blend(surface, surfaceVariant, 0.5)`
  — the exact color the eye sees, and the same value as
  `effectiveBackground` when reached; when not reached the
  tile is transparent over the surface, so its background IS
  the surface. Icon/text/border are opaque in the trunk's NEW
  code (PR #12 dropped the old code's 0.5-alpha icon/text
  tints), so no compositing is needed for them.
- D-R90-2 — Kotlin `roundToInt` rounds halves toward +infinity;
  Swift `.rounded()` rounds halves away from zero. The
  formatter uses `floor(x + 0.5)` (`roundHalfUp`) so the two
  agree on every value; they differ only on exact .5
  negatives, which no trunk test exercises.
- D-R90-3 — The trunk's 48 dp row floor is kept as 48 pt on
  macOS (desktop rows have the room; the number is the
  contract's, not a touch target here).
- D-R90-4 — The milestone tiles carry no stage icons: the
  trunk's Material icons (Place / Radio / Description /
  Explore) have no pinned SF Symbol mapping on macOS
  (O-R90-2). Label + state text carries the meaning; the tile
  never relies on color alone.
- D-R90-5 — The group-chat announcement line is a VISIBLE
  status line under the transcript (not a zero-size hidden
  Text): VoiceOver announces it via the polite live region,
  and sighted users see the same latest announcement. No
  hidden-text hack, no unverifiable AppKit announcement API.
- D-R90-6 — The coalescer is a class (like the trunk's), not
  a struct: the view holds it in `@State` and the delayed
  flush task must mutate the shared instance, not a struct
  copy.
- D-R90-7 — `TeleportProgressView.resolvedTheme` is a required
  parameter with no default: the milestone colors are
  contrast-measured against that theme, and an unmeasured
  fallback would break the contract. The appearance store is
  environment for the MAIN window only, so the teleport
  window reads the app's store directly.
- D-R90-8 — `MacRadioRow` is a `Button` (plain style) because
  SwiftUI has no native radio row on macOS; keyboard
  operability is Space/Return on the focused row (standard
  macOS button behavior), and groups of rows are the macOS
  form of the trunk's `selectableGroup`.

## Divergences (recorded, not papered over)

- D90.1 — The trunk migrated 17 screens; macOS migrates the
  login screen, the teleport panel, the group-chat transcript,
  and one slider this cycle. The rest are parity specs below —
  never marked landed.
- D90.2 — macOS has no live local-chat surface yet
  (`SessionView`: "World view (3D, chat, inventory) lands in
  the next cycle"). The coalescer core is landed and wired to
  group chat; the local-chat wiring waits on that surface.
- D90.3 — The trunk's `worldTextInputFocus` (WASD/Space/E/C
  suppression while a text field is focused) has no macOS
  host: no `WorldInputController.textInputFocused` flag exists
  in the macOS shell. Base follow-up BF-R90-1.
- D90.4 — The trunk's grid-probing "Checking grid info…"
  polite status has no macOS host: macOS grids are a static
  list + a popover with no probing step.
- D90.5 — The trunk's `ScriptPermissionBanner` assertive alert
  has no macOS host yet: the script-dialog surface
  (`ScriptDialogView`) carries no permission banner.
- D90.6 — The trunk's milestone tile icons are absent here
  (D-R90-4 / O-R90-2).
- D90.7 — The trunk's `ColorContrast` measures translucent
  colors as objects; macOS composites at the boundary
  (D-R90-1). The 240-combination vectors prove the same
  thresholds hold on the macOS side.
- D90.8 — No live VoiceOver leg: no shell has run one
  (first-Xcode-build + device leg). All VoiceOver claims are
  API-shape claims (`accessibilityLiveRegion`,
  `accessibilityElement(children: .combine)`,
  `accessibilityLabel`/`accessibilityValue`), verified by
  source pins + the Python transliteration, not by a running
  screen reader.

## Trunk screen → macOS host map (parity status)

| Trunk screen (PR #12) | macOS host | Status |
|---|---|---|
| LoginScreen (checkboxes; NeedsMfa Polite; Failed Assertive) | `LoginView` | LANDED this cycle |
| TeleportModalSheet (determinate progress; milestones; polite status; assertive error) | `TeleportProgressView` | LANDED this cycle (milestone row + semantics; no modal sheet on macOS — the panel is a window/section) |
| ChatScreen (coalescer; merged rows; composer label + focus cleanup) | `MacGroupChatView` transcript + composer | LANDED (rows + coalescer + "You"); composer focus cleanup SPEC-ONLY (D90.3) |
| ChatScreen transcript rows | `ChatHistoryView` (history browsing) | SPEC-ONLY — history is scrollback by definition; the coalescer suppresses mount scrollback, so no announcement wiring belongs there |
| SocialAndRlvaUi (ScriptPermissionBanner Assertive; Grant/Deny) | `ScriptDialogView` | SPEC-ONLY (D90.5) |
| MoreScreens + AppearancePicker (7 switches, radios, 4 sliders, FilterChips, validation Polite) | Settings panes (`AppearanceSettings`, `GameControlSettingsView`, `AccessibilitySettings`, `HudSettings`, …) | SPEC-ONLY — one slider migrated as proof (`DirectorView` FoV); the pane-by-pane migration is the follow-up |
| SoundScreen | (no macOS sound pane yet) | SPEC-ONLY — no host |
| VoiceUi | `VoiceModerationView` / voice panes | SPEC-ONLY — no host switch/slider migrated this cycle |
| BugReportUi | `MacCrashReportPopup` / bug-report pane | SPEC-ONLY — no host control migrated this cycle |
| ParcelAdminScreen | (no macOS parcel-admin surface yet) | SPEC-ONLY — no host |
| AreaSearchPanel | `AreaSearchView` | SPEC-ONLY |
| GridSearchScreen | (no macOS grid-search surface yet) | SPEC-ONLY — no host |
| InfoScreens | (no macOS info surface yet) | SPEC-ONLY — no host |
| OutfitsAppearanceScreen | (no macOS outfits surface yet) | SPEC-ONLY — no host |
| PhototoolsDrawer | `PhotoToolsSettings` | SPEC-ONLY |
| WorldActionSheet | (no macOS world-action sheet yet) | SPEC-ONLY — no host |
| LinkpointLoadingState (Indeterminate + Polite) | `LoginView` "Logging in…" | LANDED (login progress); other loading states follow their hosts |
| AccessibleControlsTest (9 tests) | `cycle74-macos-vectors.py` Part R | LANDED (transliterated — see below) |

## Findings (F90-*)

- F90.1 — The trunk's new milestone-color code is fully
  opaque except the item background: PR #12 dropped the old
  code's 0.5-alpha icon/text tints, so the macOS translation
  needs compositing for the item background only (D-R90-1).
- F90.2 — The trunk's `resolveTeleportMilestoneState`
  `clamped >= nextThreshold` branch is dead in practice (if
  the percent reached the next threshold, that milestone
  would be the active one, not this one). Kept verbatim so
  the two implementations stay comparable.
- F90.3 — `MacGroupChatView`'s transcript showed the raw
  `fromName` for outgoing lines and colored it with the
  accent color — identity by color alone. Fixed this cycle:
  outgoing senders read "You" (visible text + announcement).
- F90.4 — The appearance store is environment for the MAIN
  window only; the teleport window is a separate `WindowGroup`
  and does not get it. The milestone-row theme is therefore
  a required parameter, passed from each host (D-R90-7).
- F90.5 — macOS has no grid mute list wired to chat (the
  `RenderMode` mute list is a render exception, unrelated).
  The coalescer takes `mutedIds` as a parameter and the
  group-chat wiring passes an empty set (O-R90-1).
- F90.6 — `SessionView` is instantiated only in
  `LinkpointApp:534`, inside the main window group, so
  declaring the appearance environment object there is safe.
- F90.7 — The trunk's `migratedScreensContainZeroRawControlCalls`
  test (no raw `Switch|Checkbox|RadioButton|Slider(` in the 10
  migrated screens) has a macOS analogue in Part R: the four
  migrated macOS views contain no raw `Toggle(`/`Slider(`
  outside the new component file — except `LoginView`'s
  password-visibility `Button` (not a form control) and the
  `MacCheckboxRow`/`MacLabeledSlider` definitions themselves.
  The raw-control scan is scoped to the migrated call sites,
  not the whole tree (the tree still has raw controls in
  unmigrated panes by design).
- F90.8 — Disk 53 GB free, BELOW the 55 GB floor (already
  reported once — do not re-report). Source-only work; no
  downloads.

## Open items

- O-R90-1 — Wire the grid mute list to chat: the coalescer's
  `mutedIds` is an empty set until a mute list exists on
  macOS. (Needs a base mute-list surface; no such surface in
  base-seed today.)
- O-R90-2 — Pin the SF Symbol mapping for the four teleport
  milestone icons (trunk: Place / Radio / Description /
  Explore).
- O-R90-3 — Migrate the Settings panes + remaining screens
  (table above, SPEC-ONLY rows) to `MacSwitchRow` /
  `MacCheckboxRow` / `MacRadioRow` / `MacLabeledSlider`, one
  surface per cycle.
- O-R90-4 — Live local-chat surface (the `SessionView` world
  view leg): wire the coalescer + merged rows there when it
  lands.
- O-R90-5 — Script-permission banner on macOS
  (`ScriptDialogView`): assertive alert + Grant/Deny rows
  when the surface grows a permission banner.
- O-R90-6 — First Xcode build + live VoiceOver leg (no shell
  has run one). The `TODO(first-Xcode-build)` pins in
  `MacAccessibleControls.swift` cover the SwiftUI view shapes
  (`.accessibilityLiveRegion`, combined elements, Toggle
  styles, Button-based radio rows).

## Base follow-ups (recorded only — no base-seed touch this cycle)

- BF-R90-1 — A macOS world-input focus flag (`textInputFocused`
  analogue) so typing in the chat composer never triggers 3D
  movement keys. U-67 is in flight in base-seed; Session 2 flag
  blocks base-seed ops this cycle.
- BF-R90-2 — A grid mute-list surface for chat (feeds
  O-R90-1).

## Verification

- `cycle74-macos-vectors.py` Part R (fixed name, extended in
  place): trunk pins (merge `6f17fea9`, compare JSON, 6 blob
  SHAs recomputed), Python mirrors of the slider formats,
  milestone resolution, milestone colors across all 240
  palette × layout combinations (re-measured on macOS),
  chat formatting, the coalescer (the trunk's 8th test,
  step for step), Swift view pins (rows, slider, login,
  teleport, group chat), pbxproj 100-claim pins, balance
  pins, and the OpenSim leg. No Xcode compile — Apple proof
  pending.
