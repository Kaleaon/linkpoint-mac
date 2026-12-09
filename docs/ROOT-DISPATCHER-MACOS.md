# Root dispatcher — macOS parity spec (mirror cycle 357)

Target: the Apple mount decision (coordinator cycle 357,
D-MOUNT-1..4) — author the macOS dispatcher mirroring
Android's `activeContent`, and mount through it the radar
scope (D-C351-11), the More hub (D-C352-11), and the
design-pack shells + dispatch host (D-C353-11).

## §1 — Android source (verified this cycle, not trusted from the brief)

- `Root.kt` at pinned rev `a60b1d1c` (full
  `a60b1d1ce7477f1946cd67cc0c63a1fc678f0500`), blob
  `18fa1635f1171abffbc2b5e452f6180025ac969a`
  (110,022 B, 2,401 lines — SHA recomputed locally,
  `hidden_files/c357/Root.kt`).
  - `Tab` enum (`:62–:69`): CHAT / PEOPLE / RADAR / MAP /
    WORLD / MORE, labels Chat / People / Radar / Map /
    World / More.
  - `activeContent` (`:222–:286`): `movableContentOf {
    currentTab, isZen, toggleZen -> ... }` — banners
    unless zen (OffersBanner; AutoPilotStatusBanner
    unless RADAR; ScriptPermissionBanner;
    ScriptDialogCard); `BoxWithConstraints` → split
    cockpit when WORLD + width >= 840.dp +
    splitCockpitEnabled; else `when (currentTab)`:
    CHAT → `ChatScreen`, PEOPLE → `FriendsScreen`,
    RADAR → `RadarScreen`, MAP → `MapScreen`, WORLD →
    `worldViewport`, MORE → `MoreScreen`. `keepWorldReady`
    keeps the world viewport in the background when the
    tab is not WORLD (`:256`).
  - Shell dispatch (`:307–:510`): `when
    (layout.navChrome)` with TWELVE arms — all twelve
    chromes have shells on Android (eight legacy:
    LcarsSplitFrameShell, MetroPivotShell,
    RuleAndRailShell, TerminalWireframeShell,
    PressEditorialShell, PolishedGlassShell,
    OrbitalHudShell, CompactDockShell; four new:
    PipBoyConsoleShell, StargateCommandShell,
    LiquidGlassShell, M3ExpressiveShell). There is NO
    default / passthrough arm on Android — the macOS
    `MacDesignPackShellView` default arm (content bare)
    is the macOS translation's honest state: the eight
    legacy shells were never ported to macOS, and the
    dispatch grows an arm when one lands (D-C357-29).
  - `isWide` is Android's own rule too (`:302`): `val
    isWide = maxWidth >= 680.dp`.
- `PeopleScreens.kt` at the same rev, blob
  `4f540701fcd24eb4fc0d0ec661bd0d05b0dad377`
  (61,276 B, 1,182 lines — SHA recomputed locally,
  `hidden_files/c357/PeopleScreens.kt`).
  - `RadarScreen(host)` (`:462–:1010`): nearby / region /
    friends / mutedIds / autoPilot from the session;
    `selectedAvatarId` (`:483`), `tapToTeleportMode`
    default TRUE (`:485`), `showMapBackdrop` (`:484`);
    selected avatar = tapped, else first nearby
    (`:514–:516`); header chips Map Backdrop +
    "Tap Radar: Teleport / Walk To" (`:527–:537`);
    frame shape medium for LIQUID_GLASS / M3 else small
    (`:540–:543`); frame surface PIP_BOY background /
    LIQUID_GLASS surfaceContainerLow 0.78 / M3
    surfaceContainer / else surfaceContainerLow
    (`:544–:549`); frame border PIP_BOY 1.5 primary 0.78
    / STARGATE 1.5 primary 0.58 / LIQUID_GLASS 1.0
    onSurface 0.22 / M3 1.25 primary 0.45 / else 1.0
    outline (`:550–:556`); tap → hit-test (24dp) →
    select, else teleportLocal / startAutoPilotTo at
    self z else 30 (`:584–:614`); dots friend → ok,
    muted → outline, else primary; halo 9, dot 7;
    selected ring 13 secondary, 3 stroke; self halo 11,
    fill 7.5 (`:842–:874`); primary action row Teleport /
    Offer / Request / Follow (`:930–:985`); secondary
    row Look-At / Walk To / IM / Friend / Pay L$ /
    Profile / Block (`:986–:`).

## §2 — Decisions (D-C357-*)

- D-C357-1 (DECIDED, D-MOUNT-1) Adopt `activeContent`:
  the dispatcher owns the selected tab, the wide/narrow
  rule, and the shell selection; shells take a content
  slot only. The tab model is `MacDesignPackTab`,
  REUSED — the shells already take it as `selectedTab`;
  no second six-case enum.
- D-C357-2 (DECIDED, D-MOUNT-2) The scope canvas is a
  NEW host view, `MacRadarScreenView` — NOT a MinimapView
  reconciliation (D-C351-4 stands: the scope was never
  grafted onto MinimapView).
- D-C357-3 (DECIDED, D-MOUNT-3) The More hub mounts as
  the dispatcher's MORE arm → `MacMoreHubView`.
- D-C357-4 (DECIDED, D-MOUNT-4) The design-pack shell
  host mounts through the dispatcher: the dispatcher
  owns wide/narrow + shell selection; legacy chromes
  render content bare plus the dispatcher's standard
  tab strip; the four new packs render their shell,
  which owns its tab UI.
- D-C357-5 (DECIDED) WORLD arm = the O2 docked root.
  The docked layout IS the macOS world screen (3D base
  + docks + chat bar + minimap corner). The docked
  store is an App-owned `@StateObject`, so it survives
  tab switches — the macOS equivalent of Android's
  `movableContentOf` keeping the world alive. The
  docked root itself still has no tab strip (V-O2-2
  updated in place to record the supersession).
- D-C357-6 (DECIDED) CHAT / PEOPLE / MAP arms are
  host-supplied closures: the docked local-chat view
  (LOCAL / IM / GROUP in one panel), the groups view
  (`MacGroupChatView`, snooze store nil — the snooze
  controls hide, per the view's own contract), the
  minimap view. The dispatcher does not own those
  adapters.
- D-C357-7 (DECIDED) The radar feed comes from the
  MINIMAP adapter: `nearbyAvatars` (new public accessor,
  same `lastFeed` pattern as `regionName` /
  `radarSummary`), `selfPosition`, `cameraBearing` (the
  yaw provider — degrees, `-yaw * 180/π` normalized,
  the same convention as the scope's
  `yawDegrees(bodyYawRadians:)`). The radar adapter
  publishes NO nearby / region / yaw — D-C351-11's
  feed requirement is satisfied by the minimap adapter,
  not by growing one on the radar adapter.
- D-C357-8 (DECIDED) `MacRadarSessionAdapter`'s FIRST
  owner is the dispatcher (`@StateObject`). It was
  never instantiated at app level
  (`MacAccountHub.swift:30-31`). The adapter is now
  `ObservableObject` with `@Published` history /
  autoPilot / teleportRequests, so the radar screen
  reads Auto-Pilot live. Hoisting it to the App level
  (hub Teleport History section + menu bar + minimap
  window) is a session-cycle follow-up.
- D-C357-9 (DECIDED) Tap-to-teleport defaults TRUE
  (Android `:485`); safeZ = self z, else 30 (Android
  `:603–:605`); hit radius 24pt (Android `:594`).
- D-C357-10 (DECIDED) Selected avatar defaults to the
  first nearby avatar when nothing is selected
  (Android `:514–:516`).
- D-C357-11 (DECIDED) Dot colours: friend → ok, else
  primary; the muted arm is OMITTED —
  `MacMinimapNearbyAvatar` carries no muted flag. Selected
  ring 13pt secondary, 3pt stroke; self halo 11pt,
  fill 7.5pt. All geometry verbatim from Android
  `:842–:874` (radii, not diameters).
- D-C357-12 (DECIDED) The action bar mounts the PRIMARY
  row only (Teleport / Offer / Request / Follow). The
  secondary row (Look-At, Walk To, IM, Friend, Pay L$,
  Profile, Block) is NOT mounted — each needs a verb the
  dispatcher does not own yet (camera focus, IM
  composer, payment adapter, profile window, mute verb).
- D-C357-13 (DECIDED) Action buttons render ONLY when
  the host supplies an outbound sink
  (`onRadarOutbound != nil`). Without one the bar shows
  name + position and the screen carries the honest
  no-session line; no dead buttons. `SessionView`
  passes nil this cycle — no `ViewerSession` sender
  exists yet; the session cycle wires the sink. Stop
  (Auto-Pilot) is always available while Auto-Pilot is
  active: it clears local state, and forwards the halt
  outbound to the sink when one exists.
- D-C357-14 (DECIDED) The fresh Offer message is the
  adapter's own verbatim offer message — "Here is a
  teleport to my location"
  (`MacRadarSessionAdapter.swift:334`, from
  `acceptTeleportRequest`) — reused, not invented.
- D-C357-15 (DECIDED) More destinations — the
  resolution table (§5). Windows are the real surfaces
  today; panels are the session-window surfaces where
  no window exists, and open their honest placeholder
  until O4 migrates them to dock width (D-O2-3). When
  O4 migrates a panel, its row flips from window to
  panel. Approximations are marked; no row is dead.
- D-C357-16 (DECIDED) Keyboard: Cmd+1..Cmd+6 switch
  tabs (`.onKeyPress`, handled ONLY for Cmd+digit,
  `.ignored` otherwise); Tab / Return work natively on
  the buttons; Escape is NOT handled by the dispatcher
  — sheets and dialogs own it. The dispatcher swallows
  no key.
- D-C357-17 (DECIDED) `isWide` = window width >= 680pt
  (D-C353-10), measured by the dispatcher's own
  GeometryReader — the session window's width. Android's
  own rule, verbatim (`Root.kt:302`): `val isWide =
  maxWidth >= 680.dp`.
- D-C357-18 (DECIDED) The Map Backdrop chip is OMITTED
  — no map-backdrop layer exists on macOS yet
  (D-C351-3); the chip would toggle nothing.
- D-C357-19 (DECIDED) The Account Hub popover attaches
  to the dispatcher view in the docked branch
  (SessionView). Anchoring it to the shell's account
  button is a follow-up.
- D-C357-20 (DECIDED) Shell header feeds: title =
  minimap region name, or "Linkpoint" before the first
  feed (never a guessed name); subtitle = session full
  name; balance = "L$ N" / "L$ —" (the established
  SessionView pattern); presence = the presence
  adapter's config status.

## §3 — The dispatcher contract

- Arms: six, in `MacDesignPackTab` order — CHAT →
  host chat screen; PEOPLE → host people screen;
  RADAR → `MacRadarScreenView`; MAP → host map screen;
  WORLD → host world screen (the docked root); MORE →
  `MacMoreHubView`.
- Slot rule: each arm renders its screen in the
  dispatcher's content slot, inside
  `MacDesignPackShellView`. A shell takes only the slot
  + the tab → screen switch.
- Host inputs per mount:
  - Radar: `minimapAdapter` (feed), `radarAdapter`
    (dispatcher-owned), `selfId` (session agent id as
    UUID, or nil), `onRadarOutbound` (sink, or nil).
  - More: `accountLabel` (session full name),
    `presenceStatus` (presence adapter config status);
    destinations resolve via §5.
  - Shells: `layout` + `theme` + `crtEnabled` (from the
    appearance store), `title` / `subtitle` / `balance`
    (§2 D-C357-20), `presenceStatus`,
    `onOpenBalance` (payment adapter),
    `onOpenAccountHub` (SessionView's hub state),
    `onOpenAppearance` (wired to the SETTINGS
    destination, §5).
- Wide rule: `isWide` = window width >= 680pt
  (D-C357-17).
- Keyboard: Cmd+1..6 switch tabs; Tab order and
  Return submit natively; Escape dismisses sheets /
  dialogs and is never swallowed (D-C357-16).
- First paint: selectedTab starts at `.world`; the
  default pack (polished) is a legacy chrome, so the
  shell passes content through bare — first paint is
  exactly today's docked root.

## §4 — The RadarScreen host

- Frame: `RoundedRectangle`, radius cornerMedium for
  LIQUID_GLASS / M3 else cornerSmall; surface PIP_BOY
  background / LIQUID_GLASS surfaceLow 0.78 / M3
  surface2 / else surfaceLow; border PIP_BOY 1.5
  primary 0.78 / STARGATE 1.5 primary 0.58 / LIQUID_GLASS
  1.0 ink 0.22 / M3 1.25 primary 0.45 / else 1.0 outline
  (Android `:540–:556`; surfaceContainerLow →
  surfaceLow per D-C353-1).
- Canvas (6pt inset, Android `:576`): the R3 scope
  view (frame + crosshairs + reticles + say/shout rings
  + cone, centred on `selfPoint`, gated on `me !=
  null`), the avatar dots, the self dot.
- Tap: `MacRadarMap.resolveTap` with the minimap
  feed's nearby list, the tap-mode flag, and self z
  (else 30). Hit → select; miss → teleportLocal or
  walk-to outbound (walk-to via
  `radarAdapter.startWalkTo`, which clamps the
  destination to the region and the stop distance).
- Bar: name + "(x, y, z) · NN m" (+ " · Friend");
  distance is the 3D distance from self, "— m" while
  self has no position. Primary row gated on the sink
  (D-C357-13). Follow shows Stop while following this
  avatar.
- Auto-Pilot line while active, with Stop. No-session
  line while the sink is nil.

## §5 — More destinations (D-C357-15)

| Destination | Resolves to | Note |
|---|---|---|
| INVENTORY | window "inventory" | real surface today |
| OUTFITS | panel "outfits" | placeholder until O4 |
| GROUPS | window "groups" | real surface today |
| GRID_SEARCH | panel "search" | placeholder until O4 |
| GESTURES | panel "animation_override" | APPROXIMATE — the in-world animation surface; a dedicated Gestures panel is owed |
| ASSET_UPLOAD | window "asset-upload" | real surface today |
| CONTROLS | window "quick-prefs" | APPROXIMATE — movement pad, camera & shortcuts live there |
| AREA_SEARCH | window "area-search" | real surface today |
| OBJECTS | panel "objects" | placeholder until O4 |
| PARCEL | panel "parcel" | placeholder until O4 |
| SOUND | window "voice-moderation" | APPROXIMATE — the voice surface |
| CONTACTS | panel "friends" | APPROXIMATE — the friends panel is the saved-residents surface; placeholder until O4 |
| BLOCKED | panel "mute_list" | placeholder until O4 |
| CALENDAR | window "groups" | APPROXIMATE — the .ics export lives in the Groups notices view |
| SETTINGS | panel "settings" | placeholder until O4; the menu-bar Settings window (⌘,) is the real surface — opening it programmatically (the `showSettingsWindow:` AppKit action) is a first-Xcode-build check |
| DIAGNOSTICS | diagnostics sheet | the dispatcher's own sheet, fed by the host's lines closure |
| DEVELOPER_SETTINGS | panel "grid_console" | APPROXIMATE — the developer surface; placeholder until O4 |

Panel opens select the WORLD tab first when the panel
is not floating (docked panels are only visible inside
the WORLD arm); floating panels open their own window
from any tab. `onOpenOwnProfile` (the hub's profile
card) opens panel "profile" — placeholder until O4
migrates a profile view (no profile window exists on
macOS yet).

## §6 — Consumption verdicts (R1–R5)

- R1 (settings theme style): NOT consumed by the
  dispatcher — the tab strip uses theme tokens
  directly, not `MacSettingsThemeStyle`.
- R2 (appearance picker + CRT store): consumed — the
  dispatcher reads `crtEnabled` from the appearance
  store and hands it to the shell + the radar scope.
- R3 (radar scope): consumed — the scope view is the
  radar canvas's dressing; D-C351-11 CLOSED by the
  mount.
- R4 (More hub): consumed — the hub is the MORE arm;
  D-C352-11 CLOSED by the mount.
- R5 (design-pack shells + Root dispatch): consumed —
  the shell view frames the dispatcher's slot;
  D-C353-11 CLOSED by the mount. The `Root.kt` diff's
  teleport Back/Forward move (header → Account Hub
  sheet) is NOT consumed here: Back/Forward stay on
  the History menu (⌘[ / ⌘]), and the hub's Teleport
  History section stays omitted (D-C345-6).

## §7 — Mounts (what is still open)

- D-C357-21 (MOUNT, session cycle): the radar outbound
  sink — `SessionView` passes nil; the session cycle
  wires a sender once a live `ViewerSession` exists,
  and the no-session line + the missing action buttons
  go away with it.
- D-C357-22 (MOUNT, session cycle): hoist
  `MacRadarSessionAdapter` to the App level — the hub's
  Teleport History section, the menu bar, and the
  minimap window read it from there.
- D-C357-23 (MOUNT, follow-up): the secondary action
  row (Look-At, Walk To, IM, Friend, Pay L$, Profile,
  Block) — one verb at a time, as each lands.
- D-C357-24 (MOUNT, follow-up): the Map Backdrop chip
  + layer, when the map-backdrop layer lands.
- D-C357-25 (MOUNT, follow-up): the muted-dot arm,
  when the nearby feed carries a muted flag.
- D-C357-26 (MOUNT, follow-up): a Friends view for the
  PEOPLE arm — the groups view is the interim people
  surface; the docked "friends" panel has no view yet.
- D-C357-27 (MOUNT, follow-up): the Account Hub
  popover anchor (shell's account button, not the
  dispatcher view).
- D-C357-28 (VERIFY, first Xcode build): `Cmd+1..6`
  key handling, the six SF Symbol names (shared with
  the shells), `showSettingsWindow:` for the Settings
  scene, the `UUID(uuidString:)` agent-id parse.
- D-C357-29 (TRANSLATION, open): the legacy tab strip
  is the dispatcher's own chrome — Android HAS a shell
  for every one of the eight legacy chromes (Root.kt
  :308–:426), so when a legacy pack's shell is ported
  to macOS, its arm of `MacDesignPackShellView` grows
  and the strip stops rendering for that pack.

## §8 — Forward/back

This leg changes NO forward/back behaviour on macOS:
it adds a dispatcher, a radar host, and a destination
table; there is no live forward/back path on macOS
today (no viewport, no dispatch loop, no prior
`setMovement` call site), and none is added. When the
world view lands, forward/back will MOVE via the
cycle-346 dispatch adapter. The Back/Forward History
menu (⌘[ / ⌘]) is untouched.

## §9 — Stale stick

This leg adds no joystick state and no style-change
call site, so no new reset is owed. The cycle-347 pad
model (`MacWorldMovementPadModel` in
`MacWorldCockpit.swift:702`, `joystickState = .neutral`
on every movement-style change at :738,
`resetJoystickState()` at :757) already resets to
NEUTRAL on EVERY movement-style change from any path;
a tab switch is not a movement-style change and does
not alter the stick's meaning, so no new reset call
site is needed. The dispatcher and the radar screen
mount no pad.

## §10 — V-910.1

HELD. The LCARS chat-bar inputShape 20/10/20/10 and
feed shape 16/8/8/8 live in
`MacNavChromeGeometry.swift` (`chatBarInputShape` /
`chatBarFeedShape`), untouched by this leg; vectors
Part D re-asserts both values still hold.

## §11 — Base gaps

None new (pure UI mounting + reconciliations;
base-seed untouched by this leg — head `c7a163f2` at
cycle time, moved on from `f251ca87` by the base
sessions' Accept-In landing). The pre-existing
presence gap stands: base has no `presenceConfig` /
`setPresence` — the hub and the shells take presence
as an init parameter from the local macOS store, never
from base (D-C353-2 / D-C352-4 pattern). The outbound
sink gap (§7 D-C357-21) is a session-cycle gap, not a
base gap: the outbound values are computed, the sender
is what is missing.

## §12 — Scope negatives

No `setMovement`, no forward/back path, no pad, no
joystick, no world viewport, no iOS code, no
base-seed touch, no WORK-QUEUE claim, no live-socket
tests, no `TODO` / `FIXME`. No Xcode compile — Apple
proof pending. No Swift test file (no test target
exists — established precedent).
