# linkpoint-mac

[![Latest release](https://img.shields.io/github/v/release/Kaleaon/linkpoint-mac?label=latest%20release)](https://github.com/Kaleaon/linkpoint-mac/releases/latest)

**Linkpoint Viewer for macOS** — the desktop Mac app.

<!-- LATEST-RELEASE:START -->
**Current release:** none published yet · [Releases](https://github.com/Kaleaon/linkpoint-mac/releases)
<!-- LATEST-RELEASE:END -->

**In-tree build version:** 1.0 (build 1) — `MARKETING_VERSION` /
`CURRENT_PROJECT_VERSION` in `Linkpoint.xcodeproj`, stamped into
`Linkpoint/Info.plist` (`CFBundleShortVersionString` /
`CFBundleVersion`) and read in-app only through
`MacVersionPolicy` (mirror cycle 452). No release is published
yet, so the badge above has nothing to point at.

A SwiftUI shell over [linkpoint-base](https://github.com/Kaleaon/linkpoint-base),
the shared Kotlin Multiplatform core. The base compiles to native macOS
frameworks (`macosArm64`, `macosX64`); this repo holds everything that is
macOS itself: the SwiftUI interface, window and menu behaviour, and macOS
system integration.

## Family

| Repo | Platform |
|---|---|
| [linkpoint-base](https://github.com/Kaleaon/linkpoint-base) | Shared core (all platforms) |
| [Linkpoint-Android](https://github.com/Kaleaon/Linkpoint-Android) | Android |
| [Linkpoint-Apple](https://github.com/Kaleaon/Linkpoint-Apple) | iOS |
| [linkpoint-pc](https://github.com/Kaleaon/linkpoint-pc) | Windows |
| [linkpoint-linux](https://github.com/Kaleaon/linkpoint-linux) | Linux |

Linkpoint-Apple is the iOS app; this repo is the macOS desktop app
(split out Nov 28, 2026). Design authority for everything shown:
[linkpoint-design](https://github.com/Kaleaon/linkpoint-design) — all
design lands there first.

## Stack — the fastest native tools macOS has

- **Language/UI:** Swift + SwiftUI, built with Xcode. Swift compiles to
  native machine code and SwiftUI is Apple's own UI framework — no
  cross-platform UI layer, no web view, no JIT.
- **3D rendering:** Filament on Metal, the same renderer as the other
  platforms, on Apple's native graphics API.
- **Core:** linkpoint-base frameworks (`macosArm64`, `macosX64`),
  called at network rate, never per frame — see linkpoint-base
  `docs/PERFORMANCE.md`.

## Status

Founding (Nov 28, 2026). First app code landed Nov 30, 2026
(mirror cycle 1, `docs/MIRROR-CYCLE-1.md`): a SwiftUI login screen
over linkpoint-base — grid picker, first/last name, password,
saved accounts in a sidebar source list, MFA as a window sheet,
Keychain-stored login hash, menu bar + multi-window app shell, and
the Xcode project linking the base's macOS framework. The login
request the shell builds was verified live against the local
OpenSim (127.0.0.1:9000, "Linkpoint Tester") by re-implementing
the base's `buildParams` + XML-RPC call in Python: `login: true`.
Animesh shell side landed Nov 30, 2026 (mirror cycle 2,
`docs/MIRROR-CYCLE-2.md`, spec in `docs/ANIMESH-MACOS.md`): a
Swift settings model mirroring base `AnimeshSettings` (viewer
defaults) with per-account persistence, the Settings-window pane,
and a session adapter mapping the base Animesh API
(`requestAnimeshRig` / `animeshPose` / `animeshBounds`,
control-avatar cost) onto plain-Swift values; the renderer-side
remainder (control-avatar draw, bounds culling, settings
enforcement, animesh UI, warning-bar line) is specified there as
the next chunk. U-59 macro shell side landed Nov 30, 2026 (mirror
cycle 4, `docs/MIRROR-CYCLE-4.md`, spec in `docs/MACRO-MACOS.md`):
a Swift mirror of base `MacroSettings` with per-account persistence
in the core's `# linkpoint-macro-settings v1` format, the
automation-script file store under Application Support, a session
adapter for `runMacro` / `runMacroCommand` / callback status, and
the `/lua` console as its own resizable desktop window (script
editor, output log with line-numbered errors, callback status,
Ctrl+Opt+L) — wired to attach once the session cycle lands a live
`ViewerSession`; the chat-bar `/lua` interception lands with the
chat cycle. E-3 punctual lights shell side landed Nov 30, 2026
(mirror cycle 5, `docs/MIRROR-CYCLE-5.md`, spec in
`docs/PUNCTUAL-LIGHTS-E3-MACOS.md`): a Swift mirror of the Android
`LightParams` / `LightImageParams` (decode + clamping, spot
projection params) and the `selectNearbyLights` resolver (intensity
gate, selected priority, moving bonus; 6-cap non-deferred only),
plus a session adapter section wiring it to the session's object
updates — decode + selection only, no Filament light entities yet
(the renderer remainder is the next chunk, and the base export of
`SimObject.light` / `lightImage` is still the open item). Fade
hysteresis landed Nov 30, 2026 (mirror cycle 12,
`docs/MIRROR-CYCLE-12.md`): a per-session `MacNearbyLightFader`
(`LIGHT_FADE_TIME` = 0.2 s, translated from the iOS cycle-6
pin — fade is a time in seconds, ~0.4 s non-deferred swap) with
the per-frame `updateFaded` seam the world view's CVDisplayLink
callback drives once it lands; `localLightCount` < 1 clears
(the deliberate deviation from the viewer's stale set). Mesh
LOD policy shell side landed Nov 30, 2026 (mirror cycle 13,
`docs/MIRROR-CYCLE-13.md`, spec in `docs/LOD-POLICY-MACOS.md`):
a pure-Swift `MacMeshLod` resolver (tan formula + 0.01 rounding
+ thresholds {0.03, 0.06, 0.24, 3.0}, `RenderVolumeLODFactor`
1.0 clamped ≥ 0.01, half-to-even rounding pinned), a
download-once / decode-per-LOD `MacMeshFetcher` shape with
injected download starter + decode, and a per-session
`MacMeshLodAdapter` (radius 0.5·|scale|, LOD in the draw
signature, no hysteresis) — the Filament mesh-LOD switch is
the next chunk, and the base `LlMesh` export is still the open
item. LOD UI shell side landed Nov 30, 2026 (mirror cycle 14,
`docs/MIRROR-CYCLE-14.md`, spec in `docs/LOD-UI-MACOS.md`): a
Settings LOD pane (lodFactor slider 0.01–4.0, cap a Linkpoint
choice — MAX_LOD_FACTOR unpinned; RESET to 1.0; avatar factor
disabled at 0.50 shown-not-persisted; draw distance 16–512 m
default 192; overlay toggle default OFF) + a debug overlay
component (per-selected-object card + detail histogram strip,
1 Hz poll, "—" before the first frame, detail number only until
the lodName strings are pinned) — the overlay is NOT attached
to a live 3D view yet (no Filament world view exists in the
shell) and the per-object card shows "No selection" until
selection exists. Retry-teleport race hardening shell side
landed Dec 1, 2026 (mirror cycle 15, `docs/MIRROR-CYCLE-15.md`,
spec in `docs/RETRY-TELEPORT-MACOS.md`): a pure-Swift
epoch-guarded teleport-session model (`MacTeleportSessionStore`
— attempt-id stamping, guarded fail, synchronous disconnected
retry, attempt-id threading on the region-lookup failure paths,
mirroring Android sessions 236/237) — model only, not wired to
a live session, which the wiring chunk owns; the same cycle
settled the LOD rounding rule to the viewer's `ll_round`
floor(x+0.5) half-away-from-zero and re-pinned the T11
display-name table to the canonical lodNames. The teleport
progress UI + session-adapter wiring landed Dec 1, 2026
(mirror cycle 17, `docs/MIRROR-CYCLE-17.md`, spec in
`docs/TELEPORT-UI-MACOS.md`): the cycle-15 store wired to the
shell through `MacTeleportSessionAdapter` (retry gated to
FAILED including the home branch, guarded lookup-failure call
sites, the trunk's 500 ms COMPLETED auto-clear, no auto-clear
for FAILED/CANCELLED — still OPEN) and a teleport progress
panel as its own resizable desktop window (Teleport menu,
Ctrl+⌘+P) and as a session-window section — phase,
destination, attempt id (debug only), elapsed time, Retry /
Cancel / Dismiss — with no live session behind it yet, so no
live teleport leg is claimed. U-62 voice-moderation shell side
landed Dec 1, 2026 (mirror cycle 18, `docs/MIRROR-CYCLE-18.md`,
spec in `docs/VOICE-MODERATION-MACOS.md`): a Swift mirror of the
landed core (base remote main 17c9be78) — the `isNearbyChatModerator`
predicate verbatim, the parcel flags / GP_SESSION_MODERATOR
constants, the four moderation operands, the trust-rank ladder
as a display-only badge, and the voice-processing settings
(echo / AGC / noise 0..4, defaults 1/1/4) in the core's exact
`# linkpoint-voice-processing-settings v1` format, per-account
under Application Support — with the moderation menu UI (the
Nearby-voice participant list, "Moderation options" hidden when
not a moderator, all four actions, status line per action, the
self-mute banner with the PTT cut that is never re-enabled) as
its own resizable desktop window (Moderation menu, Ctrl+⌘+M)
and as a session-window section, plus the fourth Settings pane
(Voice Processing). No live session behind it yet, so no live
moderation leg is claimed and no engine APM is built (Apple
VoiceProcessingIO is U-32's half). E-3 renderer-remainder shell
side landed Dec 1, 2026 (mirror cycle 19,
`docs/MIRROR-CYCLE-19.md`, spec in
`docs/FILAMENT-LIGHTS-MACOS.md`): a Swift mirror of the Android
trunk remainder (remote main 022cacfc) — the Filament light
spec (world-space position, linear RGB, candela calibrated to
the viewer at half the influence size, falloff = radius × 1.5,
spot cone half-angles, projection texture id reserved), the
resolver (cap 256 first, then the viewer render-time skips),
and the sync model (applied-spec tracking by local id,
point↔spot flip destroys + recreates, castShadows false
everywhere, teardown destroys entities, lights count) behind a
backend seam the world view implements once an Engine exists —
with the fade-note pinned (forward scales colour, deferred
gates membership; per-frame entity-intensity scaling is the
future fade chunk) and the known precondition that the base
core decodes no 0x20/0x40 payloads yet, so the shell's light
feed is empty on the live grid until the base E-3 port lands.
U-64 in-viewer account creation shell side landed Dec 1, 2026
(mirror cycle 20, `docs/MIRROR-CYCLE-20.md`, spec in
`docs/ACCOUNT-CREATION-MACOS.md`): a macOS translation of the
Windows session-175 spec — the LINKS row (CREATE ACCOUNT, gated
to Linden system grids, hidden never greyed) on the login form,
a WKWebView JOIN window (1024×768, single instance, Esc + CLOSE)
with the `secondlife:///app/floaterjoin/…` bridge interceptor
(5 actions, no-log — the join password never reaches the log),
ToS/T&C/Privacy sheets, and credential prefill into the login
form only (never stored beyond the form field). Forgot-password
is not built (its URL is unpinned, G-U64-1); no live join leg —
JOE-GATED. No Xcode compile yet; Apple proof pending.
Voice gate shell side landed Nov 30, 2026 (mirror cycle 6,
`docs/MIRROR-CYCLE-6.md`, spec in `docs/VOICE-GATE-MACOS.md`): a
Swift mirror of the base `VoiceAvailability.fromFeatures` rule
(any fetched SimulatorFeatures map selects WebRTC; only a null
map stays Unknown) + the per-parcel join strictness that must not
change, wired into the session window's Voice row and the menu
bar's Voice menu via a per-session adapter — policy only, no voice
engine, no live call claimed. U-60 text-mode shell side landed
Nov 30, 2026 (mirror cycle 7, `docs/MIRROR-CYCLE-7.md`, spec in
`docs/TEXT-MODE-MACOS.md`): a Swift mirror of base
`TextModeSettings` (no-asset-fetch, per-account file in the core's
`# linkpoint-text-mode-settings v1` format under Application
Support) with the first pane of the menu-bar Settings window
(⌘,), plus a session adapter for the touch/grab, landmark, and
gesture/animation verbs (ObjectGrab 117 / GrabUpdate 118 /
DeGrab 119, CreateInventoryItem 305, TeleportLandmarkRequest 65,
AgentAnimation High 5) and the verb UI as its own resizable
desktop window (Window menu, Ctrl+⌘+T — nearby-object list,
touch/grab with mouse-drag moves, landmark create + teleport,
animation start/stop/stop-all, gesture play) — the full SwiftUI
text shell (Chat / Friends / Groups / Inventory / Search / Map)
is follow-up, and no live session exists in the shell yet, so no
live verb leg is claimed. GPU texture memory eviction shell side
landed Nov 30, 2026 (mirror cycle 8, `docs/MIRROR-CYCLE-8.md`,
spec in `docs/GPU-TEXTURE-EVICTION-MACOS.md`): a Swift mirror
of the Android trunk policy (256 MiB default budget,
oldest-first never-used-this-frame victims, exact mip-chain
byte sums) with the cache accounting, diagnostics in the
session window and the menu bar's GPU menu, and a macOS
memory-pressure purge trigger — no Filament scene exists yet,
so the upload/destroy hook is unwired and the cache honestly
reads zero until the world view lands. U-61 camera presets +
LEAP-style camera API shell side landed Nov 30, 2026 (mirror
cycle 9, `docs/MIRROR-CYCLE-9.md`, spec in
`docs/CAMERA-PRESETS-MACOS.md`): a Swift mirror of the landed
core (base `fe95aaba`) — the six value-pinned presets
(Front/Rear/Side + Penny Patton over-the-shoulder L/C/R), the
viewer third-person resolve math, the
`# linkpoint-camera-presets v1` format, and the LEAP getCamera
reply shape — with the camera window as its own resizable
desktop window (Window menu, Ctrl+⌘+C: preset picker, custom
save/apply/delete/reset, live-camera read-out, read-only LEAP
reply), a Camera pane in the menu-bar Settings window (⌘,),
and a session adapter for the preset verbs + live-camera drive.
The camera floater landed in mirror cycle 11
(`docs/MIRROR-CYCLE-11.md`): zoom + FoV sliders as preset
editors, Esc = edit-cancel snapping back to the saved values, a
mode row, and the active-preset sliders in the Settings pane —
the LEAP transport and mouse-drag camera moves are follow-up,
and no live session exists in the shell yet, so no live camera
leg is claimed. U-68 movement prediction + remote interpolation
shell side landed Dec 1, 2026 (mirror cycle 23,
`docs/MIRROR-CYCLE-23.md`, spec in
`docs/MOTION-INTERPOLATION-MACOS.md`): a pure-Swift mirror of
the Windows session-179 spec — the five interpolation settings
under their viewer names (VelocityInterpolate 1 / PingInterpolate
0 / InterpolationTime 3 / InterpolationPhaseOut 1 /
RegionCrossingInterpolationTime 1), the INTENDED phase mapping
(full 0–1 s, tapering 1–3 s, hard stop > 3 s — not the shipped
viewers' crossed assignment), the `predict` formula with the
`0.5·(dt − 1/45)` half-step term, the ping-advance formula, and
the scope guards as one pure predicate — with the MOTION
SMOOTHING sub-section in a new GRAPHICS pane of the menu-bar
Settings window (⌘,), all five rows visible-but-disabled in M2
(shipped defaults as display values only, no file written) and
a frame-contract seam that counts rendered frames and sends no
tick until the core `lp_motion_tick` export lands. No base
surface exists yet (the §8 C-ABI names are proposed-only); no
sim-side toggle message is sent (packet-capture verification
owed); no live interpolation leg is claimed.
Spot shadows shell side landed Dec 1, 2026 (mirror cycle 25,
`docs/MIRROR-CYCLE-25.md`, spec in `docs/SPOT-SHADOWS-MACOS.md`):
a macOS translation of the Android trunk chunk (remote main
5c28af5b) — the 2-map selection rule (projected-area proxy
`(radius/distance)²` at the doubly-offset point, gate
`RenderShadowDetail` ≥ 2, default 2, ties keep input order),
the `radius` gain on the Filament light spec, the session
adapter's once-per-frame specs + winners call, and the sync's
rebuild-on-shadow-slot-flip (Filament has no `setCastShadows`,
so a slot change snaps — no cross-fade), plus the Settings
window's SHADOWS pane (radio rows 0/1/2 under the viewer labels,
level 1 then labelled a no-op — corrected in mirror cycle 39, when the E-7
sun-shadow state landed; see below). Projection texture and
the prim / terrain / dome cast-receive flips are not built (the
projector pass is next; no world view yet); no live shadow-map
leg is claimed.
Sun shadows shell side landed Dec 1, 2026 (mirror cycle 39,
`docs/MIRROR-CYCLE-39.md`, spec in `docs/E7-SUN-SHADOWS-MACOS.md`):
a macOS translation of the Android trunk chunk (remote main
633acd27) — the viewer 4-split CSM formula verbatim (per-split
power law, first plane ×1.25, `BlurHappySize` map size, detail ≥ 1
gate, splits-cap rule), the Filament 1.81 in-place apply
(`setShadowOptions` on the light instance, `setShadowCaster`
toggle, `cascadeSplitPositions` via its setter — with the
instance-vs-entity and setter traps recorded), the 0.02
hysteresis epsilon, the session adapter's sync state + decision
(`sunShadowSync`, applied only on record after a successful
apply), the caster/receiver audit as a lookup (prims + terrain
cast + receive, water receives and never casts, sky / clouds /
stars / discs false/false, particles cast false), and the
Settings pane's level-1 note corrected (Sun/Moon enables the sun
maps only). No world view yet, so nothing casts a shadow on
screen — the Filament Metal shadow-map application is specified
in the doc, not faked; no live shadow-map leg is claimed.
Asset streaming shell side landed Dec 1, 2026 (mirror cycle 28,
`docs/MIRROR-CYCLE-28.md`, spec in `docs/ASSET-STREAMING-MACOS.md`):
the streaming + priority half of U-69 only (the LOD half landed
in cycles 13–14) — a pure-Swift priority model (on-screen pixel
area orders the queue, boost classes ON_DEMAND > AVATAR > UI >
WORLD break ties, discard halving, frame-budget arithmetic,
on-demand cap 1 of the texture gate's 2 slots), a per-session
adapter whose snapshot stays nil until the base claim lands (the
Diagnostics STREAMING card shows "—" on every row, never a fake
zero), the NETWORK pane of the menu-bar Settings window (Maximum
Bandwidth DISABLED, Disk Cache Capacity "—", streaming pointer
lines), and the frame-tick seam for `lp_streaming_tick` (counts
frames, sends nothing). No live queue, no live pump, no
on-demand entry points yet (contract-only in M2 — no 3D view);
the M3 streaming pill is spec-only. One spec-count discrepancy
found and recorded, not resolved: the Windows spec's §8 counts
U-69 as +3 C-ABI names while its §8.3 defines four.
The E-3 material pass landed Dec 1, 2026 (mirror cycle 31,
`docs/MIRROR-CYCLE-31.md`, spec in
`docs/PROJECTOR-MATERIAL-MACOS.md`): the `postLighting` term
as a pure-Swift per-fragment function (diffuse + ambiance,
focus ramp, edge fade, radial falloff — the GLSL pinned
verbatim in the spec, byte-identical to Android's
`prim_lit.mat`), the 18-uniform params builder, a
per-session binding holder driven through a backend seam,
spot-entity suppression in the light sync (the bound
projector's entity is skipped and its stale entity
destroyed), shadow winners selected from the specs minus
the bound id, and decoded-width memory in the texture
cache (closing the cycle-29 open flag). No `.mat` files
yet — those land with the world view — and no live
projector leg is claimed.

The E-4 water fog landed Dec 1, 2026 (mirror cycle 32,
`docs/MIRROR-CYCLE-32.md`, spec in
`docs/WATER-FOG-MACOS.md`): the `WaterFog` resolver as pure
Swift in Double (camera-under-water, modified density,
`waterFogKS`, `getWaterFogViewNoClip`), the five fog
uniforms as one params value with a per-frame builder on
the session adapter (live eye position, once per rendered
frame), and the per-fragment terms for the blend path
(gamma pair) and the masked lit `postLighting` hook — the
GLSL pinned verbatim in the spec, byte-identical to
Android's `prim_blend.mat` / `prim_lit_mask.mat` — pushed
through a per-session refog binding. Fog lands in blend +
masked-lit instances only; opaque lit/terrain/prim get no
term, viewer-faithfully. The `gUnderWaterProgram` surface
variant and the PBR glint were still open after E-4 and
were NOT mirrored in cycle 32 — they landed in mirror cycle
37 (`docs/MIRROR-CYCLE-37.md`, specs in
`docs/SCRIPT-DIALOGS-MACOS.md` and
`docs/WATER-GLINT-MACOS.md`): script dialogs as a
session-window sheet (base offers queue, Low 190/191 — the
trunk's 430/431 are wrong, see F37.1) and the glint resolver
plus underwater variant in pure Swift. No `.mat` files yet
— those land with the world view — and no live fog leg is
claimed.

The U-66 Director landed Dec 1, 2026 (mirror cycle 33,
`docs/MIRROR-CYCLE-33.md`, spec in
`docs/DIRECTOR-MACOS.md`): the keyframed machinima camera as
pure Swift — the track model, Catmull-Rom sampler (canonical
vector (5, 11.25, 0)), playback machine (2 s delay, stop-hold,
1 s end hold, loop restarts with delay), lock resolver with
0.15 s smoothing, orbit controller, roll-aware camera math, and
the `linkpoint-director` v1 persistence — plus its own
resizable timeline window (Director menu, Ctrl+⌘+D) with
keyframe capture/apply, playback controls, per-account track
files under `Application Support/Linkpoint/Director/<account>/`,
format bars + rule-of-thirds preview, undo/redo 100 steps, and
a recorder seam (Apple platform capture note, no encoder).
Track editing and the scrub preview work offline; capture and
playback need a session. No live Director leg is claimed.

Automated bug/log reporting landed Dec 1, 2026 (mirror cycle 34,
`docs/MIRROR-CYCLE-34.md`, spec in `docs/DIAGNOSTICS-MACOS.md`):
the linkpoint-base diagnostics core (remote main `1acf07fd`)
mirrored to macOS parameters — a 300-line log ring with
`MacLog.i/w/e` (also mirrored to `os.Logger`), the BugReport
schema v1 field-for-field (platform `macos`), the redactor
(incl. the quoted-value `api_key "…"` form), a synchronous
capture + 2xx-only flush reporter, one `<id>.json` per report in
`bug-reports/` under Application Support, NSException + signal
crash handlers that persist then chain to the previous handler,
a Settings BUG REPORTS pane (automatic sending default ON,
endpoint override, MANUAL send with an optional note), a Help
menu "Send Bug Report Now…" (⇧⌘B), and flush at launch + after
login. No entitlement changed (Application Support + the
existing network client cover it). The Vercel ingest endpoint
is not deployed yet, so reports queue on-device until it is —
no live delivery leg is claimed.

Layout packs + theme support landed Dec 1, 2026 (mirror cycle 35,
`docs/MIRROR-CYCLE-35.md`, spec in
`docs/LAYOUT-PACKS-THEME-MACOS.md`): the 6 layout packs × 24 colour
packs from Android (`4c7ea6f7`), mirrored to macOS parameters —
WCAG 2.1 contrast math (`MacColorContrast`), all 24 palettes
token-for-token (`MacPalettes`), all 6 packs geometry-for-geometry
(`MacLayoutPacks`), a resolved-scheme builder that enforces WCAG AA
on every pair (`MacThemeBuilder`, 144 combinations verified), and
a Settings APPEARANCE pane (12th) with layout radio groups +
wireframe previews, a family segmented filter, palette rows with
token swatches, and per-account persistence under
`Application Support/Linkpoint/Appearance/<account>/`. The login
window takes the resolved theme (background + tint) and the app
drives `preferredColorScheme` from it. The design doc names 9 layout
packs, but Frutiger Aero, Material3, and Cyberpunk have no landed
geometry on any platform yet, so this leg offers the 6 Android
landed; session screens are not restyled yet. No live recolour leg
is claimed.

Filament 1.81.0 is the macOS renderer target version, pinned Dec 1,
2026 (mirror cycle 36, `docs/MIRROR-CYCLE-36.md`, spec in
`docs/FILAMENT-1-81-MACOS.md`): Android landed the upgrade
(`2199047a1` + `3a8a7df74` + `75933f79c`) and macOS mirrors the pin
plus the material-version rule (all `.mat` sources recompiled with
matc 1.81.0 → material Version 81, zero source changes; v81 blobs
are rejected by a 1.53.4 runtime, so no mixed-version sets are
shipped) and the corrected API-break list (`Scene.removeEntity` →
`Scene.remove` is binding-level — the C++ spelling is pinned at
first build; the FaceOffsets `setImage` overload does not exist in
1.81, so cubemap uploads are per-face from day one). The JNI
double-shift bug that motivated the Android cubemap fix cannot
occur here — there is no JNI layer and no texture-upload code in
the shell yet — and the eight "1.53.4" strings in the tree stay as
provenance, not pins. No Metal backend exists yet, so this is a
spec + verification record, not a version bump; the first Xcode
build must confirm the C++ call spellings and the macOS matc
invocation.

**UNVERIFIED-ON-MAC:** building requires Xcode on a Mac; nothing
in this repo has been compiled yet, and it will say so until it
has. The first Xcode build must confirm the generated framework
module name and the Kotlin/Native export spellings (see the FIRST
XCODE BUILD banner in
`Linkpoint/LinkpointBaseLoginService.swift`), and wire
`ViewerSession.connect` — the login half is done, and the session
half is now part-wired (mirror cycle 42: the session is constructed
with a fresh `linkpointMainScope()` scope per login, and `logout()`
plus the scope cancel are wired through `disconnect()`; `connect()`
still waits on the session cycle, which needs the retained
`LoginResult`).

Dec 1, 2026 (mirror cycle 42, `docs/MIRROR-CYCLE-42.md`, spec in
`docs/LINKPOINT-MAIN-SCOPE-MACOS.md`): the base landed
`linkpointMainScope()` (`f251ca87`) because Swift cannot build a
CoroutineScope, and macOS adopts it at the `ViewerSession`
construction site (`Linkpoint/MacViewerSession.swift`): one fresh
scope per session, per window — never shared across windows, never
reused after logout (a cancelled scope cannot be un-cancelled).
`logout()` awaits the base logout then cancels the scope;
`disconnect()` cancels it directly when there is no goodbye to
send. The seven export spellings the construction uses
(`ShellScopeKt.linkpointMainScope()`, the constructor labels,
`Circuit.companion.to`, `scope.cancel()`, …) are recorded
UNCONFIRMED for the first Xcode build. `connect()` is still the
session cycle's work.

Dec 1, 2026 (mirror cycle 43, `docs/MIRROR-CYCLE-43.md`, spec in
`docs/ACCESSIBILITY-MACOS.md`): the U-74 accessibility pack shell
side — the Settings window's ACCESSIBILITY pane (13th tab): text
size (System / Large / Extra Large, 1.0 / 1.25 / 1.50 — macOS has
no Dynamic Type, so the shell multiplier is the mechanism),
colourblind preset (Off / Protanopia / Deuteranopia / Tritanopia,
one Okabe-Ito cue mapping for all three, resolved at the
`MacResolvedTheme` adapter level), high contrast disabled (no
Ktheme variant minted), reduce motion live (fresh-install value
from the macOS system setting), the keyboard remap editor (14
Avatar-mode actions, exact `GameControlAction` labels, hold↔toggle
column, Swap/Replace/Cancel conflict banner, JSON mappings file,
diffs only — live as an editor, the effect gated on the keyboard
movement handler), comfort field of view (Standard only, writes
60° into the active camera preset; Narrow unpinned), and the
honest captions + screen-reader rows (captions never a toggle —
no audio tap; VoiceOver + U-60 text mode is the screen-reader
half). No M2 host renders a cue yet on macOS (no chat view) — the
preset applies per cue as its host lands. The base half does not
exist yet (no queue item); the session push and the Director
smoothing gate land with it.

Dec 1, 2026 (mirror cycle 44, `docs/MIRROR-CYCLE-44.md`, spec in
`docs/MINIMAP-MACOS.md`): the U-79 live minimap + waypoint slot
shell side — the pure model (`Minimap.swift`: zoom 64/128/256 m,
north-up geometry, marker kinds with shapes-never-colour-only,
one-slot waypoint store with arrival < 4 m, per-account waypoint
file `~/Library/Application Support/Linkpoint/Waypoints/<account>/waypoint-v1.json`),
the per-session adapter (`MinimapSessionAdapter.swift`: feed seams
for nearby / region / pings / party, party gating `rightsHas 3 →
located`, ROTATE always disabled, no teleport call anywhere), and
the resizable minimap window (`MinimapView.swift`: Canvas with
vector background, marker shapes, bearing lines, edge triangles,
zoom picker, WAYPOINT row + CLEAR WAYPOINT, text-mode MARKERS
section in the text-mode window). Window menu → Minimap
(Ctrl+⌘+N) or the session-screen Minimap button. TELEPORT TO
WAYPOINT does not exist until the direct-handle verb lands;
double-click sets the waypoint only. No tile fetch in M2 (the
vector fallback is the rendering); no U-75 ping or U-78 party
surface in the shell yet (seams); no live session yet (the window
reads "Not connected" until the session cycle wires the feeds).
M3 (ROTATE, self arrow/wedge, beacon, corner overlay) is
specified-not-built. Vectors 102/102; no Xcode compile here.

Dec 1, 2026 (mirror cycle 45, `docs/MIRROR-CYCLE-45.md`, spec in
`docs/GLOW-BLOOM-MACOS.md`): the E-5 glow/bloom shell side —
the pure model (`Glow.swift`: the twelve `RenderGlow*` viewer
defaults, the buffer-resolution / blur-pass / blur-delta /
extract resolvers, `resolveGlowBloom` → strength 0.325,
resolution 512, 4 levels, threshold on, ADD blend), the
per-session adapter (`GlowSessionAdapter.swift`: `glowOn` +
settings feed, applied-options-gated `syncGlow()` on the ~1/s
environment cadence, post-processing on iff glow is on, LINEAR
tone mapping while it is on), and the Settings-window Glow pane
(`GlowSettings.swift`: enabled toggle, strength slider,
iterations and resolution steppers; minimum luminance 9999
inert, width with no knob, noise dropped, HDR off, extract
weights — all read-only with honest captions). Filament's
built-in bloom is the decided route — no custom
extract/blur/combine chain; the honest mismatch is recorded
(Filament blooms any pixel over 1.0, the viewer only the glow
alpha; on-device tuning owed). No world view yet (no Filament
Metal application, no `uGlow` in any material), so nothing
blooms on screen. Vectors 109/109; no Xcode compile here.

Dec 1, 2026 (mirror cycle 50, `docs/MIRROR-CYCLE-50.md`, spec in
`docs/AREA-SEARCH-MACOS.md`): the U-51 Area Search + permanent
derender shell side — the pure model (`AreaSearch.swift`: the
floater's query with the core's defaults, the display hit with
nil properties until fetched, name / distance / owner sort, and
the per-account blacklist file
`~/Library/Application Support/Linkpoint/AssetBlacklist/<account>/asset-blacklist-v1.txt`
in the core's line format), the per-session adapter
(`AreaSearchSessionAdapter.swift`: `searchArea` / per-row
properties fetch / teleport-to via the core's region-name
teleport / derender / underender / blacklist / unblacklist,
saving the core's own `assetBlacklistText()` on every change,
loading the file into the core on login — never clearing the
blacklist on connect), and the resizable floater window
(`AreaSearchView.swift`: query form, results list with the
three actions + per-row fetch, and the Asset Blacklist
manager). Window menu → Area Search (Ctrl+⌘+A); Return
submits, Escape dismisses. Hiding stays two mechanisms
(F289.1): session derender by object UUID, permanent blacklist
by asset UUID — never swapped. A no-filter search fetches no
properties for the region; terrain has no core exclusion
(O-U51-1). Vectors 112/112; no Xcode compile here.

Dec 1, 2026 (mirror cycle 51, `docs/MIRROR-CYCLE-51.md`, spec in
`docs/GLOW-BLOOM-MACOS.md` §11): the E-5 remainder —
emissive-alpha + PASS_GLOW, extending the cycle-45 glow/bloom
base. The pure resolvers (`Glow.swift`: `macIsGlowFace` —
`!isAlpha && glowOn && glow > 0`; `macGlowAlphaByte` — the
`(S32)` truncation, 0.5 encodes as 127; `macCanRenderAsMaskGlowLeg`
— `glow == 0`), and the lit routing (`LitMaterial.swift`:
`macLitVariant` — glowing OPAQUE faces stay lit with the
`uGlow` emissive additive, glowing MASK faces go UNLIT where
`prim_blend` already carries `uGlow`, BLEND unchanged,
fullbright still UNLIT; `macLitInstanceKey` — the lit-instance
key with the TE glow first, the MAP_EMISSIVE batching
analogue). The glTF MASK glow-draw question stays open as the
viewer's own unverified corner (O-GLOW-7) — recorded, not
guessed. No world view yet, so no `.mat` has been compiled and
nothing blooms on screen. Vectors 114/114; no Xcode compile here.

Dec 1, 2026 (mirror cycle 52, `docs/MIRROR-CYCLE-52.md`, spec in
`docs/ANIMATION-OVERRIDE-MACOS.md`): the U-52 built-in
multi-track Animation Override shell side, against the core
half landed in linkpoint-base Nov 30 (remote main `33a45459`,
suite 955; live legs A+C green). The model mirror
(`AnimationOverride.swift`: the 26-state table with remap ids
and ZHAO-II alternates, the 37-UUID built-in table, the folder
encodings `:SO`/`:SM`/`:DM` + `:CT`/`:CY`/`:RN` + `:TR`/`:OR`,
the cycle off-by-one — first play is step 1 — and uniform
random with repeats), the session adapter
(`AnimationOverrideSessionAdapter.swift`: enable/disable,
select set, update state, cycle next/previous, reassert Always,
current-state + playing read-out, per-account set files in the
core's LLSD form under
`~/Library/Application Support/Linkpoint/AnimationOverride/<account>/`
— no Swift LLSD writer, the one-format-owner rule), and the
minimal set picker (`AnimationOverrideSettings.swift`: enable
toggle, set picker, Previous/Next stand, now-playing read-out —
the fifteenth Settings pane, keyboard-first, per-account). The
editor/floater + ZHAO-II import + Firestorm-set reading are
follow-up. Vectors 336/336; no Xcode compile here.

Dec 1, 2026 (mirror cycle 53, `docs/MIRROR-CYCLE-53.md`, spec in
`docs/PHOTO-STUDIO-MACOS.md`): the U-53 Photo studio shell side,
against the core half landed in linkpoint-base Nov 30 (remote main
`64bf57bc`, suite 986; live legs A+C green). The bone table
(`Poser.swift`: the 133-bone Bento table incl. all 30 finger bones
plus the 26 collision volumes, verbatim from the core's
`AvatarSkeleton`, with the maya XYZ Euler order and the (90, 90, 0)
audit vector), the session adapter
(`PoserSessionAdapter.swift`: start/stop posing, per-joint
rotation/position/scale, mirror/clone/swap, undo/redo, T-pose,
capture motion states, pose files in the core's `linkpoint-pose`
v1 LLSD form under
`~/Library/Application Support/Linkpoint/Poses/<account>/` — no
Swift LLSD writer, the one-format-owner rule — legacy pose
animation, session presets, and the photo-settings push), the
poser pane (`PoserSettings.swift`: bone picker + precise numeric
steppers, zero-base, mirror/copy/swap, ⌘Z/⇧⌘Z undo/redo, T-pose,
pose files, presets, legacy pose — the sixteenth Settings pane,
keyboard-first, per-account; poses are never auto-applied on
login, because applying a pose moves the avatar), and the photo
tools pane (`PhotoToolsSettings.swift`: DoF / lens flare /
vignette / black & white / motion blur / shadow distance
decoupled from draw distance — the seventeenth Settings pane;
unset fields read "unset", never a zero; motion blur is carried
but not applied, Filament has no built-in). Scale deltas are
saved, not rendered, and the pane says so. The orbit camera,
BVH export, and 3D gimbal editor are follow-up. Vectors 325/325;
no Xcode compile here.

Dec 2, 2026 (mirror cycle 54, `docs/MIRROR-CYCLE-54.md`, spec in
`docs/E6-SH-AMBIENT-MACOS.md`): the E-6 SH ambient split, against
the Android trunk landing (remote main `7e3addba`, session 259).
The scene ambient is now the RAW sky ambient by day
(`EnvironmentLight.swift`: new `rawAmbient` field +
`sceneAmbient` — `sunUp ? rawAmbient : moonAmbient` — feeding
`Lighting.ambient`, so the cloud-shadow raise no longer reaches
the IBL intensity or the reflections fingerprint), while the
water ambient keeps the raised `sunAmbient`
(`waterAmbient`, surface + underwater variants) and the SH
irradiance colours carry no ambient term — the viewer has no SH
irradiance builder at all (irradiance is a cubemap filter), and
the C++ `mSunAmbient` raise is a dead end with no caller outside
`LLSettingsSky`. Golden pinned: sunAmbient 0.4375 raised,
sceneAmbient 0.25 raw at cloudShadow 0.5. The E-1 doc's two stale
E-6 lines are corrected to the closed state. The analytic amblit
remainder is DECIDED in design §6 (session 260: diffuse IBL =
(1-s)·amblit + s²·probe) but NOT wired here — material wiring is
the next chunk, after the trunk lands it. Vectors run before the
push; no Xcode compile here.

Dec 2, 2026 (mirror cycle 55, `docs/MIRROR-CYCLE-55.md`, spec in
`docs/U54-CHAT-HISTORY-MACOS.md`): the U-54 cross-device chat
history shell side, against the base core landing (remote main
`e014f7cc`, suite 1004; core read from remote main `f251ca87`).
The Swift mirror of the core model (`ChatHistory.swift`:
UUIDv1 keys in Cassandra order, conversation id = min-UUID +
"_" + max-UUID, `created_at` normalization, CSV format, dedup
windows receipt −5/+60 s, local ±59 s, sent exact, merge by
service id, interleave service-first on ties), the shell-owned
per-resident CSV archive under `~/Library/Application
Support/Linkpoint/ChatHistory/<account>/` (`chat_service_<uuid>.csv`,
oldest-first on disk, torn tail dropped, known ids skipped),
the session adapter over `ViewerSession.chatHistoryStore` /
`requestChatHistory` / `chatHistoryEntries` (1 s polling, "Load
older", archive persistence from the core store's rows — never
from display lines), and the history window (resizable desktop
window, Chat menu ⌃⌘H, conversation picker, search ⌘F,
keyboard-first ↑/↓, Escape closes, History-tagged service rows,
transcript-consent toggle). On the local OpenSim the caps-absent
leg holds: nothing is fetched, 0 `PersistentChat` URLs, and the
window says so. Vectors run before the push; no Xcode compile
here.

Dec 2, 2026 (mirror cycle 56, `docs/MIRROR-CYCLE-56.md`, spec in
`docs/GAME-CONTROL-MACOS.md`): the U-55 game controller /
joystick shell side, against the base core landing (remote main
`a87bd38f`, suite 1028; core read from remote main `f251ca87`).
The Swift mirror of the core model (`GameControl.swift`:
canonical axes/buttons, semantic slots, calibration rule,
trigger fan-out/merge, run hysteresis, default mode mappings
verbatim, the full 32-bit AgentControl table with ALWAYS_RUN
deleted — bit 19 is NUDGE_AT_POS), the per-account settings
store under `~/Library/Application
Support/Linkpoint/GameControl/<account>/` (sensitivity,
per-axis dead zones + inversion, send-to-server, per-action
rumble toggles, sit target UUID), the GameController-framework
session adapter (60 Hz poll of the Extended Gamepad profile,
SDL-convention normalisation, feed through
`feedGameControlInput`, mode via `setGameControlMode`,
Cursor-mode mouse feed, the one-shot misc dispatch the session
does not consume, sit/stand one-pulse + `requestSitOnObject`,
the GameControlEnabled gate read, CoreHaptics rumble on the
default locality), and the Settings window's GAME CONTROLLER
pane (fifteenth pane, keyboard-first). On the local OpenSim the
gate stays closed and the controller drives the local avatar
only. Vectors run before the push; no Xcode compile here.

Dec 2, 2026 (mirror cycle 57, `docs/MIRROR-CYCLE-57.md`, spec in
`docs/AMBLIT-MACOS.md`): the E-6 remainder — the analytic amblit
term for lit materials, against the Android trunk landing
(remote main `36412dcf`, session 260). The Swift mirror of the
pure resolver (`Amblit.swift`: `tmpAmbient` / `amblitRaw` /
`ambientLightingFactor` / `amblitGreyPerFrame` + classic RGB /
`probeMixWeights` / `mixAmblitProbe` / `probeScaleForAsset` /
`resolveBind`, Double precision matching the trunk), the
per-session adapter (`AmblitSessionAdapter.swift`: per-frame grey
+ both mix weights from one resolver, s² IndirectLight weight,
`postLightingColor` additive spec — accumulating, never
overwriting the projector term), and the `amblitBind` integration
on `MacEnvironmentLight` (scene ambient in, never the raised
sunAmbient). The viewer mixes amblit and probe irradiance —
diffuse IBL = (1−s)·amblit + s²·probe — and at the default probe
scale (s = 1) the additive vanishes and the material is pure
probe. The material wiring (uniforms in `prim_lit.mat` +
masked sibling, `reamblit` bind, `iblIntensity` consequence) is
the next chunk, after Android session 262 lands it. Vectors run
before the push; no Xcode compile here.

Dec 2, 2026 (mirror cycle 59, `docs/MIRROR-CYCLE-59.md`, spec in
`docs/AMBLIT-MACOS.md` §Wiring): the E-6 remainder — the amblit
material wiring, against the Android trunk landing (remote main
`f2016b31`, session 262). The Swift mirror of the wiring surface
(`AmblitMaterial.swift`: `MacAmblitMaterialParams` + the
`MacAmblitApply` conversion, `macAmblitTerm` — the per-fragment
term, verbatim shader math — `MacLitAmblitMaterials.reamblit`
(the `Materials.reamblit` half, lit + lit-masked instances,
per-session, unconditional on the IBL flag),
`macIblIntensity` — the Lumiya base × s² probe weight, the old
0.05 result floor gone — and `macIblFingerprint`, the
probe-scale-aware rebuild fingerprint with wrapping arithmetic
and half-up quantize), plus the adapter banner updated (the
wiring is no longer the "next chunk") and the `.mat` parameter
block + accumulation block pinned verbatim in the doc (the
trunk's `prim_lit.mat` / `prim_lit_mask.mat` at `4e0e4e8` is the
pinned material source — no `.mat` files in this repo). The
−0.0 probeWeight trap is a non-issue in Swift (`Float ==`
treats −0.0 == 0.0); the masked sibling's fog-hook ordering
vs `postLightingColor` stays the s246 open flag, carried. The
`.mat` sources, the Filament `setParameter` calls, the
IndirectLight intensity application, and the live leg wait on
the world-view chunk; `Sky.reflectionProbeAmbiance` is still a
base follow-up (probeScale defaults 1.0 until then). Vectors
run before the push; no Xcode compile here.

Dec 2, 2026 (mirror cycle 60, `docs/MIRROR-CYCLE-60.md`, spec in
`docs/MATERIAL-EDITOR-MACOS.md`): the Phase 4 live material
editor state model, against the Android trunk landing (remote
main `80e6d7ed`, sessions 263/264). The Swift mirror of the
whole editor surface (`MaterialEditor.swift`:
`macBlankMaterialAssetId` — the full UUID, verbatim —
`MacGltfMaterial` with the pinned sDefaults,
`MacMaterialOverride`, `MacResolvedPbr` + `macResolvePbr`,
`MacMaterialFaceState`, the 11 `MacEditorField` dirty bits
with transparency sharing BASE_COLOR, `MacMaterialEdit`,
`macResolveEditorState`, `macApplyEdit`, and
`macBuildOverrideDocument` — nil unless editable + dirty,
else the full merged override document), the session adapter
(`MaterialEditorSessionAdapter.swift`: the live commit verb +
`mOverrideInProgress` guard, taking the live `MacViewerSession`
as an init parameter, selection updates dropped during a
commit), and the floater as its own resizable macOS window
(`MaterialEditorView.swift`: keyboard-first tab order, Return
submits, Escape dismisses, Window menu, Ctrl+⌘+E — every
control commit sends immediately, no Apply/OK, every control
disabled for no-material/blank faces). No base half is faked:
base has no material-editor half, so the adapter commits
through a transport seam whose base-backed implementation is
the session cycle's work once base lands the verb; no
selection model is invented (objectId+side are typed in until
object selection lands) and the Object tab is a later chunk.
Vectors run before the push; no Xcode compile here.

Dec 2, 2026 (mirror cycle 61, `docs/MIRROR-CYCLE-61.md`, spec in
`docs/U56-MACOS.md`): U-56 Simplified / onboarding mode, against
the core landing in linkpoint-base remote main `116c08f4f` (suite
1028 → 1043) — the first U-56 mirror. The Swift mirror of the
whole core surface (`ViewerMode.swift`: `MacViewerMode` with
parse-fails-open-to-Extended and fresh-install default Simplified,
`MacModeDefaults` with Simplified 64 m / mouselook avatar visible /
rear (-2.0, 0, -0.4) / scale 1.3 and Extended 128 m / hidden /
(-3.0, 0, 0.75) / 1.0, `MacViewerModeState` with serialize/parse in
the core's exact `linkpoint-viewer-mode v1` format, the per-account
`MacViewerModeStore` under Application Support), the session
adapter (`ViewerModeSessionAdapter.swift`: attach, `loadStored`,
`setMode`, `viewerModeText`, `refreshAfterLogin`, the first-run
onboarding flag, the grid's `first_login` read separately), the
first-run onboarding sheet (`ViewerModeView.swift`: Return continues
in Simplified, Switch to Extended flips through the adapter, Escape
dismisses keeping Simplified — dismissal never clears the flag),
the VIEWER MODE Settings pane (sixteenth), the Window-menu trim
(Live Material Editor + Chat History leave the menu in Simplified,
everything else stays — Scenegate's Build/Communicate drop, mapped,
with the live re-render deviation stated), and the mode +
draw-distance status line on the session screen. The core pins were
verified per file against remote base main `f251ca87` (both
`ViewerMode.kt` and `ViewerSession.kt` blob SHAs match the remote
exactly). No camera model faked: the first-person default is U-61.
Vectors run before the push; no Xcode compile here.

Dec 2, 2026 (mirror cycle 62, `docs/MIRROR-CYCLE-62.md`, spec in
`docs/U57-MACOS.md`): U-57 Render-others-as / avatar-complexity
management, against the core landing in linkpoint-base remote
main `484ee96d` (verified an ancestor of remote main `f251ca87`)
— the first U-57 mirror. The Swift mirror of the whole core
decision surface (`RenderMode.swift`: `MacRenderComplexityMode`
0/1/2, `MacVisualMuteSetting` 0/1/2, `MacRenderOthersMode` with
all five Catznip modes, `MacRenderSettings` with all 19 fields
and the official defaults, the pure decision functions
`macIsTooComplex` / `macIsTooSlow` / `macIsVisuallyMuted` /
`macComputeTooSlow` / `macShouldImpostor` /
`macUpdateImpostorRendering` / `macDecideRender` /
`macJellyColor` / `macComputeUpdatePeriod` /
`macShouldNotifyRegion`, `MacRenderExceptions` in the core's
exact `linkpoint-render-exceptions v1` format, the per-account
`MacRenderSettingsStore` under Application Support, the
warning-bar lines + visibility rank, and the draw-action
mapping that says honestly the imposter billboard and the jelly
tint cannot draw yet), the session adapter
(`RenderModeSessionAdapter.swift`: attach, `applySettings` with
all 19 fields, `loadStoredExceptions`, per-avatar setting verbs,
`renderExceptionsText`, the ART-feed seam, `renderDecisionFor`,
`complexityFor`, `reportedComplexityFor`, the region notice with
its 300 s delay), the RENDER MODE Settings pane
(`RenderModeView.swift`: mode picker, complexity + non-impostor
steppers, render-time limit, friends + nearby toggles, the
five-mode radio group, imposter / jelly toggles, the region
report read-out — keyboard-first, seventeenth pane), the
session screen's render-mode status line, and the pbxproj ids
C1/C2, C3/C4, C5/C6. The ARC totals are the core's, never
recomputed here; the animesh warning line is reused from cycle
2, not duplicated. Vectors run before the push; no Xcode compile
here.

Dec 2, 2026 (mirror cycle 63, `docs/MIRROR-CYCLE-63.md`, spec in
`docs/OBJECT-MEDIA-MACOS.md`): Phase 5 ObjectMedia producer, the
first ObjectMedia mirror — against the trunk landing in
Linkpoint-Android remote main `c36b5ac6` (sessions 265/266), not
linkpoint-base: base remote main `f251ca87` has none of it (no
`mediaVersion` field, no `applyObjectMedia`, no ObjectMedia in
`Caps.WANTED`, the compressed decoder skips the MediaURL
cstring). The Swift mirror of the whole trunk surface
(`ObjectMedia.swift`: `MacMediaEntry` with all 15 fields,
`MacMediaVersion`, `MacObjectMedia` with `parseMediaVersion` /
`isNewerVersion` / `parseEntry` / `parseResponse` /
`mediaTextureIdsFor` / `requestPayload` — the viewer-local ids
stable across re-fetches, fresh for a face gaining media, null
for no media), the session adapter
(`ObjectMediaSessionAdapter.swift`: the version table, the
pending cache applied on Full arrival only when the version
matches, the batch selection cap 8 / newer-only / skip
in-flight / 30 s failure cooldown, the region-change clear,
the transport seam for the cap POST, the one-line status
read-out), the app-level wiring plus the session screen's
object-media status line, and the pbxproj ids C8/C9, CA/CB. The
decode half (base must capture the MediaURL) and the cap half
(base must offer the verb) are recorded base follow-ups, never
faked in Swift. No playback — video frame updates into the
texture are session 267's in-flight Android chunk, explicitly
not mirrored. Vectors run before the push; no Xcode compile
here.

Dec 2, 2026 (mirror cycle 67, `docs/MIRROR-CYCLE-67.md`, spec in
`docs/OBJECT-MEDIA-PLAYBACK-MACOS.md`): Phase 5 ObjectMedia
playback, the second ObjectMedia mirror — against the trunk
landing in Linkpoint-Android remote main `5c7f4e60` (sessions
267/268/269, tree `62bbec66`), not linkpoint-base: base remote
main `f251ca87` has none of it (no playback surface, no
ObjectMediaNavigate in `Caps.WANTED`, no auto-play constructor
params, no `mediaEntries` field). The Swift mirror of the whole
trunk playback surface (`MediaPlayback.swift`: the pure resolver
+ impl state machine + frame type — `MediaPlaybackTest` 27/27
transliterated in the vectors; `MediaPlaybackSessionAdapter.swift`:
the impl registry, the 256-bounded frame queue, play/pause/stop/
seek/navigate, onMediaLocationChanged with bounce-back / Allowed /
Failed, the ObjectMediaNavigate cap post seam, startObjectMedia +
prune + connect/region-switch clear; `MediaTextureRegistry.swift`:
the media-texture registry semantics — register on first frame,
background-colour fill, dirty-rect upload, 30 s prune, media-first
lookup, pure bookkeeping with the Metal upload left to the
renderer cycle; `MediaPlaybackSettings.swift`: the two auto-play
flags, both default true, in UserDefaults under the trunk's key
names, with the Media tab of the Settings window), the s267
PERM_ALL correction to the producer (`MacMediaEntry` perms
default 0x07, `parseEntry` uses `intOr`), the producer's
playback seam (`appliedEntries`, `onEntriesApplied`,
`applyNavigateResponse`), the app-level wiring plus the session
screen's playback status line, and the pbxproj ids CC/CD, CE/CF,
D0/D1, D2/D3. The land order is recorded, not hidden: (1) base
ObjectMedia, (2) the cycle-63 producer leg, (3) this playback
leg, (4) the base playback half (new base follow-up 4). No live
playback leg, no video decoding yet (the CEF/libvlc plugin is
not in the trunk), no Metal texture created by this cycle.
Vectors run before the push; no Xcode compile here. The PR #20
post-crash GitHub "Send bug report" popup landed Dec 2, 2026
(mirror cycle 84, `docs/MIRROR-CYCLE-84.md`, spec in
`docs/DIAGNOSTICS-POPUP-MACOS.md`): the unacknowledged-crash id
now survives relaunch as a file under the bug-reports store, the
popup is a sheet on the main window group (login and in-session)
with a Send / Share / Copy Markdown / Not now flow opening a
pre-filled `Kaleaon/linkpoint-mac` issue, the sanitizer hardened
to the trunk's (cap URLs, query/XML/LLSD secrets, tokens, email;
stack cap 64k), and the login form gains a "Send bug report"
button into the Settings BUG REPORTS pane; a failed browser open
leaves the report pending rather than claiming it sent. First
Xcode build and the live crash leg are still pending. Frost water-prims render decision landed Dec 2, 2026 (mirror
cycle 85, `docs/MIRROR-CYCLE-85.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): the marker detection + description
parser and the pure render decision (surface faces, water level,
finite-box test + world AABB, displacer cut + wake, description-
over-EEP parameter resolution with face-0 colour/clarity) are
mirrored in pure Swift with a per-session plan cache cleared on
disconnect; mesh/sculpt prims stay NotWater until the LlMesh→
PrimMesh supply lands. The renderer draw (water in place of the
marked prim's faces, finite-box side walls, camera-inside) is
the next chunk, not this one — nothing on screen changes yet.
The PR #18 payment fix landed Dec 2, 2026 (mirror cycle 86,
`docs/MIRROR-CYCLE-86.md`, spec in
`docs/LINDEN-PAYMENT-MACOS.md`): a group-owned vendor now
resolves to "<Group Name> (Group)" in the payment
confirmation once the group name is known, "Group-owned"
before that, and a zero owner id no longer masquerades as an
owner when the pay target is built; the core half
(`UUIDGroupNameRequest` Low 237/238, `requestGroupNames`,
group-owned tracking) is a base follow-up, so group owners
resolve only for objects whose properties Area Search has
fetched until it lands. The Killer Frost water-prims draw half
landed Dec 2, 2026 (mirror cycle 87, `docs/MIRROR-CYCLE-87.md`,
spec in `docs/WATER-PRIMS-MACOS.md`): the surface footprint
(world XY at z = 0, the water material lifts every vertex to
the plan's level), the per-prim water entity reconcile with
its own material instance and per-sync uniforms (face-0 fog
colour/density, fresnel, wave directions rotated by yaw,
normal scale, glint), and the marked-prim face hide — with
the prim staying in the scene graph so picking still hits it;
any sculpt prim is now NotWater, and finite-box side walls,
displacer cuts, the reflections cubemap bind, and the
underwater variant are explicitly not in this chunk, by the
trunk's own design note. Nothing on screen changes yet: the
draw half is pure Swift behind a backend protocol until the
Filament world view lands. The Killer Frost water-prims
displacer cuts landed Dec 2, 2026 (mirror cycle 89,
`docs/MIRROR-CYCLE-89.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): a displacer prim cuts the region
water and other prim water inside its world-XY footprint (the
world AABB of its mesh bounds, with its Z range straddling
the water level), largest cuts first, capped at the 4
water.mat slots, with the wake strength (`k`, 0..10) rippling
the edge — REGION/BOTH cuts feed the region water, PRIMS/BOTH
cuts feed each prim water instance, and the displacer prim's
own faces stay drawn and it stays pickable. Still pure Swift
behind the backend protocol; the reflections cubemap bind and
the underwater variant remain trunk follow-ups. The Killer
Frost water-prims reflections cubemap bind landed Dec 3, 2026
(mirror cycle 91, `docs/MIRROR-CYCLE-91.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): the same reflections cubemap
that feeds the region water now feeds every prim-water
instance — a pure identity-gated resolver
(`MacEnvironmentMapBind.swift`), the bind seam on the
water-prim renderer (teardown restores the white placeholder
and flips the flag back to 0, a rebuild rebinds; a prim
created after the cubemap landed starts bound), and the
session state the world view's environment sync writes on
both branches beside the region bind. Still pure Swift behind
the backend protocol; the underwater variant is the one
remaining trunk follow-up. The Killer Frost water-prims
underwater variant landed Dec 3, 2026 (mirror cycle 92,
`docs/MIRROR-CYCLE-92.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): the eye-inside test
(`isEyeInsideVolume` — ray parity against the mesh plus below
the water level, decided at plan time while the mesh is in
hand) and the per-prim swap of each prim's surface to its own
underwater material instance (the prim's own fog: face-0
colour, clarity density modified by the `u` fog modifier)
while the eye is inside, unless the description sets `U0`,
with the finite-box walls taking the same modified fog density
while underwater. Still pure Swift behind the backend
protocol — the `.mat` half waits on the world view — and with
it the water-prims trunk follow-ups are all closed on both
sides (walls, displacer cuts, cubemap bind, underwater). The
reflections cubemap SOURCE landed Dec 3, 2026 (mirror cycle 93,
`docs/MIRROR-CYCLE-93.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): the cubemap generator
(`MacDynamicCubemap.swift` — face mapping, R11F_G11F_B10F
packing, 2x2 box-average mip chain), the manager that owns the
texture + skybox and rebuilds only when the SH fingerprint
moves (`MacReflectionsManager.swift` — always a fresh texture
object per rebuild, so the cycle-91 identity gate can never
miss), the region-water bind counterpart beside the prim-water
bind (`MacEnvironmentRenderer.swift`), and the session-adapter
method driving both binds on the teardown-null and rebuild
branches (`syncEnvironmentMaps`, closing D91-3). The S/W/O
renderer keys landed Dec 3, 2026 (mirror cycle 94,
`docs/MIRROR-CYCLE-94.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): the pure resolver
(`MacWaterPrimWind.swift` — S scales uTime, O rotates the
wave directions after the prim yaw, W scales their scroll
rate) applied per sync in `MacWaterPrimUniforms.make`, with
no keys reproducing exactly the yaw-only values from before.
The W/O material consumer contract landed Dec 3, 2026
(mirror cycle 95, `docs/MIRROR-CYCLE-95.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): the pure-model contract
(`MacWaterPrimMaterialContract.swift` — uniform names +
types, the normal-map scroll `uWaveDir * t * coeff` with
`t = uTime * 0.5` (0.055 / 0.13 / 0.1), and the
analytic-fallback boundary W/O never enter) the future
Filament water material must satisfy; no water.mat and no
Filament entity on macOS yet.
The T turbulence consumer landed Dec 3, 2026
(mirror cycle 96, `docs/MIRROR-CYCLE-96.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): the pure-model contract
(`MacWaterTurbulenceContract.swift` — `uTurbulence` float
0-1 default 0, the (1 + T) boost on the 0.4/0.6 small-wave
weights and on the analytic slope, T = 0 reproducing
today's surface exactly) fed per sync through
`MacWaterPrimUniforms.turbulence`; the region water never
sets it, and the underwater variant and the walls do not
consume it.
The analytic four-wave fallback port landed Dec 3, 2026
(mirror cycle 97, `docs/MIRROR-CYCLE-97.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): the pure-model contract
(`MacWaterAnalyticFallbackContract.swift` — the wave
tables, footprint fade, four-wave slope loop, (1 + T)
factor, analytic fresnel, and the wake exclusion: wake
AFTER both branches, NEVER scaled by T) the future
Filament water material must satisfy for the
`uUseNormalMap <= 0.5` path; T = 0 reproduces today's
surface exactly.
The mesh/sculpt prim supply landed Dec 3, 2026
(mirror cycle 104, `docs/MIRROR-CYCLE-104.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): sculpt-map and mesh prims
stop returning NotWater — the triangulated LlMesh/Sculpt
supply (`MacWaterPrimMesh.triangulated()`, one face per
triangle with fresh sequential triangle ids) feeds
`planFor` through the cached, request-once
`MacWaterPrimMeshSupply` (mesh assets via
`MacMeshFetcher` at the distance-appropriate LOD,
sculpt maps via the cached single grid face), with the
sculpt guard dropped and only the finite-box rule
staying parametric; a prim whose asset is still
downloading plans on a later sync.
The Y dynamic-waves gate landed Dec 3, 2026
(mirror cycle 105, `docs/MIRROR-CYCLE-105.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): the wave time in both
water.mat paths is gated by `uDynamicWaves`
(`MacWaterDynamicWavesContract.swift`) — Y = 0 freezes
the wave field at its t = 0 shape in the normal-mapped
scroll and the analytic phase, while the displacer wake
keeps animating on raw uTime; the per-sync feed
(`MacWaterPrimUniforms.dynamicWaves`, absent = 1) rides
every sync, and the region water instance sets it to 1
explicitly at creation.
The C caustics shimmer landed Dec 3, 2026
(mirror cycle 109, `docs/MIRROR-CYCLE-109.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): the refracted colour is
brightened where the wave field tilts the surface normal
(`uCaustics`, `MacWaterCausticsContract.swift`) — `caustic =
pow(clamp((1 - normal.z) * 4, 0, 1), 2)`, `refracted *=
1 + C/10 * caustic`, one site after both wave paths from
the final post-wake normal, refracted colour only; C = 0
is today's colour exactly and C = 10 doubles it at full
tilt; the per-sync feed (`MacWaterPrimUniforms.caustics`,
absent = 0) rides every sync, and the region water never
sets it.
The V volumetric lighting landed Dec 3, 2026
(mirror cycle 111, `docs/MIRROR-CYCLE-111.md`, spec in
`docs/WATER-PRIMS-MACOS.md`): the underwater fog is
brightened where the eye looks toward the sun
(`uLightDir` + `uVolumetric`,
`MacWaterVolumetricContract.swift`) — `volumetric =
pow(max(dot(view, normalize(lightDir)), 0), 2)`, the fog
term scaled by `1 + V * volumetric` behind the `V > 0.5`
gate, refracted tint untouched; V = 0 is today's fog
exactly and V = 1 doubles the fog contribution looking
straight at the sun; the per-sync feed
(`MacWaterUnderwaterParams.volumetric`, absent = 0, with
the sun direction beside it) rides every sync on the
prim's underwater instance, and the region water never
sets either uniform.
The R/D/P refraction resolution landed Dec 3, 2026
(mirror cycle 112, `docs/MIRROR-CYCLE-112.md`, spec in
`docs/R-D-P-REFRACTION-MACOS.md`): the description's
R/D/P keys plus the refraction scales a/b resolve into
the plan the future screen-sample pass will consume
(`MacWaterRefractionContract.swift`) — mode R (default
SIMPLE, IOR eta 1/1.33), active offset scale a/b by eye
side (EEP defaults 0.0299 / 0.2), depth D (default 1.0 m),
dispersion P (channel scales 1+P / 1 / 1−P); the
per-sync feed (`macWaterPrimRefractionPlan`, from the
prim's already-resolved params) is the seam the pass
calls every sync. Contract-only: no screen-sample pass
and no `.mat` consumer on the trunk or on macOS yet, so
nothing on screen changes.
The collapsible preset groups landed Dec 3, 2026
(mirror cycle 115, `docs/MIRROR-CYCLE-115.md`, spec in
`docs/COLLAPSIBLE-PRESET-GROUPS-MACOS.md`): the appearance
picker's colour packs are now expandable groups that start
minimized, with an Expand all / Minimize all toggle and an
always-visible active-preset summary strip (five token
swatches + "Active: <name>"), translated to native
macOS `DisclosureGroup`s — same group order, same
verbatim taglines, same preview-swatches rule; the
expanded set is transient pane state, not persisted.
The render-target pass scaffold landed Dec 3, 2026
(mirror cycle 117, `docs/MIRROR-CYCLE-117.md`, spec in
`docs/RENDER-TARGET-PASS-MACOS.md`): the water layer
(bit 1) + the second-View / half-res offscreen-target
shape from Android `9ec76b87` — water entities (region
water, prim-water surfaces, finite-box walls) move onto
the water layer only, the main View shows layer 0 +
water, and the new refraction View shows layer 0 only
into its half-res RGBA8 + DEPTH24 target, rendered
before the main view; the texture is unconsumed by any
shader yet (shader consumption is the next chunk), so
nothing on screen changes.
The screen-space refraction consumption landed Dec 3,
2026 (mirror cycle 118, `docs/MIRROR-CYCLE-118.md`,
spec in `docs/WATER-REFRACTION-CONSUMPTION-MACOS.md`):
the `uRefraction*` uniform contract + the
identity-gated `bindRefractionMap` for both water
kinds + the per-sync R/D/P plan resolution with
eye-side-aware IOR eta (1/1.33 above the surface, 1.33
below it) from Android `11b5e5d2` — the region water
takes the EEP a/b scales with the SIMPLE defaults and
both water kinds bind the RefractionPass texture
beside the cubemap bind, guarded by `uUseRefraction`
0 until the first bind lands, so unbound water renders
exactly as before; the known unverified points (possible
double tone-mapping, the transparent-blend ghost at low
opacity, stereo sampling the last mono-pass texture)
carry over from the trunk. No live world view drives a
bind yet, so nothing on screen changes.
The per-eye refraction pass landed Dec 3, 2026
(mirror cycle 119, `docs/MIRROR-CYCLE-119.md`, spec
in `docs/PER-EYE-REFRACTION-MACOS.md`): two per-eye
passes sharing the mono pass's scene and camera from
Android `e5839404` — each eye renders its own
behind-water scene into its own target at half its
eye viewport and the matching texture is bound before
that eye's main render, a null eye texture leaves the
bind alone, and leaving stereo restores the mono
texture; the cubemap capture still samples the mono
texture. This closes the known point "stereo samples
the last mono-pass texture" (the other two — possible
double tone-mapping, the transparent-blend ghost at
low opacity — stay open). No live stereo preview
exists in the macOS shell yet, so nothing on screen
changes.
The render settings landed Dec 3, 2026 (mirror cycle 116,
`docs/MIRROR-CYCLE-116.md`, spec in
`docs/RENDER-SETTINGS-MACOS.md`): the Second Life–style
Graphics panel from Android `6bb511b5` (render-settings half
only — the asset-upload half, haptics, and world chat bar are
later cycles) — a 7-step Quality & Speed ladder (Low to Ultra,
Mid recommended), user-saved named graphics presets (JSON,
same codec keys as Android), Battery Saver (50–72% scale +
30 FPS cap), an adaptive V-Sync controller (adaptive / strict /
low-latency, live display + power readout), and the custom
General settings — translated to a Settings-window Graphics
tab above the motion-smoothing section, with per-account
UserDefaults persistence; the LOD factor, ARC, shadows, glow
and dynamic sky stay in their own panes, and no renderer
consumes these values yet (no Filament world view on macOS).
The TPV 3-gap fix landed Dec 3, 2026 (mirror cycle 110,
`docs/MIRROR-CYCLE-110.md`, spec in `docs/TPV-MACOS.md`):
a per-grid in-app Terms of Service acceptance gate on the
login screen (`MacTosAcceptanceStore`, persisted in
Application Support, accepting on one grid never accepts
another; Log In stays blocked until accepted and the login
service refuses without it), the not-Linden-Lab disclosure
verbatim on the login window and the Settings About pane,
and the real build version accessor (`MacLoginParameters.
viewerVersion`) ready to wire once linkpoint-base lands the
`LoginRequest` fields — the wire still carries the constant
version and the hardcoded flags until that base follow-up
lands.
The O1 layout-model core landed Dec 3, 2026 (mirror cycle 122,
`docs/MIRROR-CYCLE-122.md`, spec in
`docs/O1-LAYOUT-MODEL-MACOS.md`): a pure-Swift mirror of the Windows
bridge `LpLayoutModel` (linkpoint-pc `6347fa00`) — the 32-entry dock
registry (21 coded design screens plus 11 codeless bridge extras),
the six-pack geometry table, and the pure panel operations
(open/close/minimise/move/float/dock/pack-switch/Zen) with the exact
union-area unobstructed-fraction math and the byte-identical
persistence schema — translated to macOS parameters (points are the
unit, one layout state per window, the system menu bar unmodelled,
orbital/compact resolve to polished geometry for layout). The
spec's 0.85 default budget is not attainable with the spec's own
default-open set — the measured default fraction is 0.558, asserted
as measured, and the 0.85 number is Joe/design's call, not a model
failure. The model is not wired to any view yet (no `LayoutView`,
no app-level layout store); that is the next chunk. The same cycle
also landed the cycle-121 follow-up (asset-upload LinkpointApp
wiring + parity doc + vectors, AK harness 126/0).
The gamepad controller mapping visualizer landed Dec 4, 2026
(mirror cycle 123, `docs/MIRROR-CYCLE-123.md`, spec in
`docs/GAMEPAD-VISUALIZER-MACOS.md`): a macOS translation of
the Android `738b1860` visualizer — the mapping model (16
physical buttons by GameController element key, never Android
KeyEvent codes; 24 world actions; SL Standard + SL Camera &
Flycam presets with rebind/unbind semantics and a
serialization round-trip) plus the interactive diagram in a
new Settings-window Controller Mapping pane (preset picker,
left-stick mode picker, shoulder/D-pad/face/center/stick
clusters as native Buttons, rebind sheet, per-account
persistence). The live GCController binding is the follow-up:
the diagram configures the mapping now and the pressed-button
highlights stay empty until it lands.
The O2 docked session window landed Dec 4, 2026 (mirror cycle
125, `docs/MIRROR-CYCLE-125.md`, spec in
`docs/O2-DOCKED-SESSION-WINDOW-MACOS.md`): a SwiftUI adapter
over the O1 layout model, translating the Windows bridge
`PcDockedSessionWindow` (linkpoint-pc `ee11e998`) — the docked
root (BASE + side docks + bottom Chat with LOCAL/IM/GROUP modes
+ minimap corner + MORE · LEGACY strip of 15 panels), floating
panels as separate desktop windows (one per panel id,
close-to-HIDDEN with the same window on reopen), Zen, and the
per-account `layout.properties` persistence with the O2
float-rect open gate (a closed panel loads no float rect).
(O4 pass 2, mirror cycle 145, `docs/MIRROR-CYCLE-145.md`: the
strip now holds only `asset_upload` — the other 14 panels
migrated to the PANELS launcher, a header-row Menu + a menu-bar
Panels menu, both built live from the migrated set.)
The flag (`dockedLayoutEnabled`, default off, Settings
Appearance pane) is read once at session-window build time and
takes effect at the next login. The 3D view is the honest
"could not start" note until the Filament world view lands;
panels with no embeddable view yet show the honest placeholder.
Still pure Swift behind the backend protocols.
First Xcode build and any live water leg are still pending.
Mirror cycle 126 (Dec 4, 2026, `docs/MIRROR-CYCLE-126.md`)
landed the owed O2 legs on the same trunk (`35962aa1`, same
O2 blobs): floating windows are framed from the model's float
rect through an AppKit applier (model rect, else panel rect,
else the trunk's 100,100,480,360 fallback — a user drag/resize
is never fought); a layout-pack pick in Settings re-geometries
the live docked root (dock widths follow the pack variant:
polished 320, terminal 300, lcars 76→240, metro 320, rule_rail
280, press 300); and the Chat panel's LOCAL mode is now the
real local-chat view in the bottom dock — the core's nearby
transcript (LOCAL / object / system lines) with a whisper/say/
shout composer that sends through the core's `sendChatLine`
(`/lua` lines run as macros). The trunk has no pack-switch call
site, so that wiring is macOS-first.
Mirror cycle 131 (Dec 4, 2026, `docs/MIRROR-CYCLE-131.md`)
landed the O5 layout-pack switcher on the same trunk
(`67d11c48`): `switchPack` loads the target pack's stored state
(each pack remembers its own panels — the C-O5-7 persistence
fix: named-pack loader + merge-save in the one layout file),
the Settings pick now switches instead of re-geometrising the
current pack, and a menu Picker beside ZEN in the docked root
is the header quick-switcher (geometry first, theme second;
Zen and palette carry across the switch). No Xcode compile yet
— Apple proof pending.
Mirror cycle 133 (Dec 4, 2026, `docs/MIRROR-CYCLE-133.md`)
landed the slerp .anim rotation fix on the same trunk
(`8b9d7f38`): `MacSlerpQuat.swift` ports `slerpQuat` verbatim —
shortest arc, nlerp fallback when near-identical (dot >
1 − 1e-6) — plus the `sampleRotation` and blend-accumulation
seams, so a future local player interpolates rotations at
constant angular velocity like the official viewer instead of
the old normalized lerp (22.5° at a quarter of a 90° turn, not
~21.6°). Seam only: macOS has no local `.anim` player yet, so
nothing on screen changes until one lands. The same push
repaired a cycle-132 miss: `MacRefractionToneMapping.swift`
was on disk but absent from the project file. No Xcode compile
yet — Apple proof pending.
Mirror cycle 136 (Dec 4, 2026, `docs/MIRROR-CYCLE-136.md`,
spec in `docs/MEMORY-PRESSURE-TEXTURE-PERF-MACOS.md`)
landed the memory / texture perf mirror of trunk `a3349b9a`:
a DispatchSource memory-pressure source (`MacMemoryPressure.
swift`, graded warning/critical like the trunk's `onTrimMemory`
tiers) wired to purge uploaded textures not used this frame,
a `trimMemory()` on the progressive texture store (preview
mips + raw-J2K ring), the avatar prefetch warming 128 px mips
instead of full-res decodes, the clamp-to-edge linear sampler
for every `uRefractionMap` bind, and the unbind → resize →
rebind ordering for refraction-pass resizes. Joe's OOM bug
report in the same trunk commit is tracked, not copied. No
Xcode compile yet — Apple proof pending.
Mirror cycle 137 (Dec 4, 2026, `docs/MIRROR-CYCLE-137.md`,
spec in `docs/O3-LOGIN-DIAGNOSTICS-MACOS.md`) landed the O3
login + O2 docked-default + G-D1 diagnostics mirror of pc
`e044a841`: the login screen names itself LOGIN · 4010 in the
active pack's header treatment, saved profiles live in the
sidebar source list (Save profile / Remove, Keychain secrets,
fail-open load), the grid picker already carried
Agni/Aditi/OSgrid/Kitely/Local (verified, not re-landed), the
login window is resizable + fullscreen-capable with the form
column capped at 480 pt, the docked window is now the default
(explicit off still honoured), the session window opens zoomed
via the standard traffic light with live resize feeding the
model (0×0 ignored), and a Diagnostics button in both window
shapes opens a sheet with live values and the honest
NOT CONNECTED SimStats line. No Xcode compile yet — Apple
proof pending.
Mirror cycle 138 (Dec 4, 2026, `docs/MIRROR-CYCLE-138.md`,
spec in `docs/O7A-SLICE-1-MACOS.md`) landed the O7-a slice-1
mirror of pc `c257520` (slice 1 only — the other six bundle
slices are queued for later cycles): the HUD toggle is renamed
`TOGGLE_HUD` with the old `TOGGLE_ZEN_HUD` kept as a gamepad-
config parse alias, the View menu gains a "Hide / Show HUD"
item (Ctrl+Option+H, the trunk's Ctrl+Alt+H translated) beside
the in-window ZEN button (Ctrl+Cmd+Z kept), the layout save
stays atomic and now logs failures, the layout file records the
viewport it was saved at so a wide-monitor layout is never
crushed by a small live viewport, and the session window's
position/size/maximised state persists across launches (saved
frame restored, one-shot zoom kept as the fallback). No Xcode
compile yet — Apple proof pending.
Mirror cycle 139 (Dec 4, 2026, `docs/MIRROR-CYCLE-139.md`,
spec in `docs/CHAT-MODERNISATION-MACOS.md`) landed the chat
modernisation slice of pc `be19cf5b` (slice 2 only — the other
five bundle slices are queued for later cycles): @mentions
ported line-for-line from the trunk's detector (whole-token,
case-insensitive, longest form first, outgoing/history/self
excluded) with keyboard-first completion in the local composer
(arrow keys / Return / Tab / Escape, candidates from the
transcript's senders) and mention highlighting in transcript
lines once the session cycle supplies the full name; per-group
snooze (Catznip 1h / 8h / until turned back on, per account,
chat still renders, no unread surface) in the Groups list
("Snoozed" capsule + context menu) and the detail header's
Snooze menu; torn-off IM as real separate `NSWindow`s (one per
partner, frame autosave, Conversations menu to bring to front
or reattach — closing a window keeps the conversation
detached). No Xcode compile yet — Apple proof pending.
Mirror cycle 140 (Dec 4, 2026, `docs/MIRROR-CYCLE-140.md`,
spec in `docs/INVENTORY-FAVOURITES-FILTER-TABS-MACOS.md`)
landed the inventory favourites + filter tabs slice of pc
`be19cf5b` (slice 3 only — the other bundle slices are queued
for later cycles): Firestorm-style filter tabs (All, ★
Favourites, Textures, Objects, Wearables, Sound & Anim,
Scripts, Other — the pc's verbatim asset-family table) as a
segmented control under the inventory search, composed after
the text query, with folders surviving only on a kept item's
path; per-install favourites starred from the item's action
menu (star prefix on the row, saved atomically under
`~/Library/Application Support/Linkpoint/` in the pc's
byte-compatible serial form, fail-open load). No Xcode
compile yet — Apple proof pending.
Mirror cycle 141 (Dec 4, 2026, `docs/MIRROR-CYCLE-141.md`,
spec in `docs/MINIMAP-RANGE-RINGS-CAMERA-WEDGE-MACOS.md`)
landed the minimap range rings + camera wedge slice of pc
`be19cf5b` (slice 4 only — the other bundle slices are queued
for later cycles): the SL chat ranges as concentric rings
around your position (Whisper 10 m, Chat 20 m, Shout 100 m —
Firestorm parity, corrected from 96 m in mirror cycle 146 from
the Firestorm source; a ring larger than the span is never drawn),
with a RINGS toggle beside the zoom picker (default on); and
the camera FOV wedge from the orbit camera's yaw (bearing =
−yaw, ±30° half-angle), drawn only when a camera-yaw provider
is wired — the macOS shell has no 3D view yet, so the provider
stays nil and no wedge is drawn meanwhile, never invented.
No Xcode compile yet — Apple proof pending.
Mirror cycle 142 (Dec 4, 2026, `docs/MIRROR-CYCLE-142.md`,
spec in `docs/ADAPTIVE-QUALITY-MACOS.md`) landed the adaptive
quality (DeltaFPS) slice of pc `be19cf5b` (slice 5 only — the
other bundle slices are queued for later cycles): the pc's
sustained-evidence quality controller mirrored verbatim
(step down after 6 samples below 24 FPS, step back up after
20 samples above 55 FPS, 10-sample cooldown, never above the
preset you picked, manual picks re-pin the ceiling), as a
pure-Swift core + session adapter + a toggle and status line
in the Settings window's GRAPHICS tab (keyboard-first, menu
bar ⌘, — the ceiling is the preset you picked, persisted
per account). The FPS sampling seam mirrors the pc's
`View3DPanel.onFpsSample` hook and stays unwired until the
3D view exists — no sample is ever fabricated, so the level
stays at your preset meanwhile. No Xcode compile yet — Apple
proof pending.

Mirror cycle 143 (Dec 4, 2026, `docs/MIRROR-CYCLE-143.md`,
spec in `docs/WINUI-BOOTSTRAP-MACOS.md`): VERIFY-ONLY
against the WinUI 3 shell bootstrap (linkpoint-pc
`9c58556e`, RED CI run `47439887394` — nothing of it
copied). macOS app entry is ahead (multi-window +
full menu bar in `LinkpointApp.swift`); the strings
catalogue exists (`Localizable.xcstrings`, 357 keys,
en/fr/ja) but the login screen never consumes it (22
login literals absent as keys, 0 `NSLocalizedString` /
`String(localized:)` uses in `LoginView` /
`LoginViewModel`) — wiring is base-first catch-up item
C143-1, not landed. No code changed. The cycle-143
execution-risk hold on tree reads cleared in cycle 144,
which verified the gate (local tree == remote head tree)
and pushed these docs.

Mirror cycle 144 (Dec 4, 2026, `docs/MIRROR-CYCLE-144.md`,
spec in `docs/UI-FONT-SCALING-MACOS.md`): whole-UI font
scaling (linkpoint-pc `be19cf5b` slice 6) LANDED —
`MacUiFontScale` walks every open window's view hierarchy
and re-derives fonts from the original size captured on
first pass (no compounding, SYSTEM restores exactly),
wired at window appear, at login/session-window build, and
live from the Accessibility pane (picker + keyboard-first
stepper, per-account persistence). No Xcode compile yet —
Apple proof pending.

Mirror cycle 145 (Dec 4, 2026, `docs/MIRROR-CYCLE-145.md`,
spec in `docs/O4-PANELS-LAUNCHER-MACOS.md`): O4 panel
migrations + PANELS launcher (linkpoint-pc `be19cf5b` slice 7,
the LAST slice of the bundle) LANDED — the 14 pass-2 panels
(profile, groups, transactions, search, inventory, mute_list,
area_search, blacklist, animation_override, poser, photo_tools,
material_editor, automation, text_mode) leave the MORE · LEGACY
strip (only `asset_upload` stays); the PANELS launcher is a
header-row Menu + a menu-bar Panels menu, both built live from
the migrated set with "Close <title>" / title toggle semantics;
a closed migrated panel's home is the launcher; `mute_list`
defaults to FLOATING so it can be raised; the panel provider is
consulted once per id per provider (nil answers cached as the
honest placeholder). No Xcode compile yet — Apple proof pending.

Mirror cycle 146 (Dec 4, 2026, `docs/MIRROR-CYCLE-146.md`,
spec in `docs/MINIMAP-RANGE-RINGS-CAMERA-WEDGE-MACOS.md`):
Shout range ring corrected 96 m → 100 m — the Firestorm
source says 100 (`lfsimfeaturehandler.cpp` defaults
`mShoutRange` to 100; `llnetmap.cpp` draws the minimap Shout
ring at `shoutRange()`; no viewer source anywhere says 96).
The constant, the parity spec (goldens recomputed: 100 m at
span 64, size 300 = 468.75 pt), and this README now ship
100. No Xcode compile yet — Apple proof pending.

Mirror cycle 151 (Dec 4, 2026, `docs/MIRROR-CYCLE-151.md`,
spec in `docs/CI65-GESTURES-POSE-DIAGNOSTICS-MACOS.md`):
Android CI #65 fix, mirrored in part — `sanitizeFileToken`
now collapses runs of `_` to one (Android `b5d51ec9`), routed
through the bug-report store's file URLs; Gestures wiring,
procedural-pose factoring, and the diagnostics full-scene
heading (`All Objects: N`, `Face N:`) are spec + test vectors
(the macOS shell has no Gestures panel, no live avatar rig,
and no scene-inventory markdown surface yet to land them
into). No Xcode compile yet — Apple proof pending.

Mirror cycle 152 (Dec 4, 2026, `docs/MIRROR-CYCLE-152.md`):
Android D219 canonical layout display names — `lcars`
"Sweep Console" → "LCARS", `rule_rail` "Rule & Rail" →
"Art Deco" (Android `8a5f81cc`); keys unchanged, so stored
appearance choices keep resolving. "Pip-Boy" has no
layout-pack surface on Android (doc-comment mention only),
so nothing renames for it here. Secondary item checked and
unchanged: the macOS diagnostics markdown surface has no
3D scene-attachments section — Android's shipped
`## 3D Scene & Snapshot Attachments` / `3D Scene Scope:`
format (`d2b69dcf`) pins nothing the macOS exporter emits,
and the cycle-151 DIAG-1..3 headings belong to a different,
spec-only scene-inventory surface. No Xcode compile yet —
Apple proof pending.

Mirror cycle 157 (Dec 5, 2026, `docs/MIRROR-CYCLE-157.md`,
spec in `docs/D206-PALETTES-MACOS.md`): Android D206 (W1)
warn-on-surf2 lift + pri escapes — 25 token values across 8
palettes (Android `d8dc1da7`), copied verbatim; warn-on-surf2
now >= 4.55:1 on the 7 lifted palettes and pri-vs-bg >= 4.5:1
on aero + solarpunk, pinned by vectors R58. `onwarn` is not
expressible here either (23-token model, same gap as Android).
Incidental fix in the same file: the 6 cycle-80 palettes had
been stranded inside the `requiredTokens` literal instead of
`all` (a Swift type error no Xcode compile ever caught) — moved
back into `all`, values untouched. No Xcode compile yet —
Apple proof pending.

Mirror cycle 177 (Dec 5, 2026, `docs/MIRROR-CYCLE-177.md`,
spec in `docs/RENDER-BACKEND-MACOS.md`): Android 24c0ee3 3D
render backend selector, translated to macOS parameters —
Metal is the only Apple backend (one-case enum, same
`render_engine_backend` key), the environment probe reads
the real Metal device, and the fallback is graceful
degradation of Metal (no shadows, no glow, reduced draw
distance) instead of a GLES port; Settings GRAPHICS tab
gains the "3D Render Engine" section, the session screen
keys its world container by backend and shows the
degraded-mode banner, and the diagnostics sheet carries the
live backend status. Shared culler / pose-coordinator /
diagnostics concepts translated as pure Swift (light
budgeter caps 24 / 8, pose state-shape half); the full
sweep, snapshot builder and pose stepping wait on the
renderer cycle. Pinned by vectors R59. No Xcode compile yet —
Apple proof pending.

Mirror cycle 178 (Dec 5, 2026, `docs/MIRROR-CYCLE-178.md`,
spec in `docs/FLEXIBLE-PRIM-NORMALS-MACOS.md`): Android PR #21
geometry/rendering parity (merge 81ff505b, v2.0.0.95),
translated to macOS parameters — the flexi normal recompute
as a pure Swift function (`MacFlexiblePrimNormals`, verbatim
mirror of the trunk's `DynamicPrimEffects.kt` rule: deformed
triangles, area-weighted, 1e-12 degenerate fallback to the old
normal), plus the "alternating circle2" doc alignment in
`MacWaterPrimParams`. The PrimVolume path rules, the GLES
inverse-transpose shaders, and the AvatarRig unknown-joint
fallback are base-owned or have no macOS shell surface and are
recorded as verified-already in the spec, not copied. Pinned
by vectors R60. No Xcode compile yet — Apple proof pending.

Mirror cycle 181 (Dec 5, 2026, `docs/MIRROR-CYCLE-181.md`,
spec in `docs/AURORA-GOD-RAYS-MACOS.md`): Android commit
c6c98df0 aurora / god rays, translated to macOS parameters —
the pure-Swift atmosphere solver (`MacAuroraAtmosphere.
evaluate`, line-for-line from `AuroraAtmosphere.kt`: god-ray
envelope, twilight/night aurora curve, height fog, bloom and
exposure), the sky-dome + god-ray pass as a backend protocol
(`MacAuroraPass`, mirroring `updateAurora`'s visibility gates
and uniform pushes), the Settings AURORA pane (god rays, sky
aurora, session-only force-preview, fog density, bloom, and
the stored-but-not-yet-enforced progressive load-in toggle),
and the two `.mat` sources quoted verbatim in the spec. The
live half waits on the world view (no Filament view yet) and
on base follow-ups F181-B1..B5 (the solver belongs in
linkpoint-base; the kitchen-sink adaptive pipeline rides the
next cycle). No Xcode compile yet — Apple proof pending.

Mirror cycle 180 (Dec 5, 2026, `docs/MIRROR-CYCLE-180.md`,
spec in `docs/PR23-LOCAL-REGION-MACOS.md`): Android PR #23
on-device local region simulator (merge b9b7629c), translated
to macOS parameters — the "On-device Local Region" grid preset
(key `local`, `http://127.0.0.1:19000/login`, legacy `mock` key
migrates onto it), the Settings "Local Region" tab (run toggle,
Device only / Share on Wi-Fi/LAN, login URL + invite code with
Copy buttons, live status line), the 8-digit invite code in the
Keychain, and the parity pins (ports 19000/19001, "Linkpoint
Local" at 1000,1000, flat 24 m terrain, 4 starter prims,
starter inventory). Hosting itself waits on linkpoint-base
(F180-B1: no `LocalGridServer` in base yet) — the toggle
persists the intent and the status reads waitingOnBase, nothing
fakes hosting. The renderer remainder (starter prims + terrain
into Filament) is the next chunk. No Xcode compile yet — Apple
proof pending.

Mirror cycle 179 (Dec 5, 2026, `docs/MIRROR-CYCLE-179.md`,
spec in `docs/INVENTORY-CONSISTENCY-MACOS.md`): Android PR #22
inventory consistency/mutations (merge e70ddb41, v2.0.0.96),
translated to macOS parameters — the strict fetch-filing rule
as a pure Swift transition (`MacInventoryState.refreshingFolder`:
validate every record before touching state, purge stale
descendants with their subtree), the Aurora type-name tables,
a sticky folder-load failure with a Retry button (⌘R) in the
inventory error line, and a returned-id != parent check on
folder creation. The UDP folder-copy 501 is verified-already
(the base has no copyFolder verb; the shell has no copy-folder
call site); the trunk's null-sender `"udp-folder-..."` residual
is recorded, not copied. The live leg waits on base
follow-ups F179-B1/B2/B3. Pinned by vectors R61. No Xcode
compile yet — Apple proof pending.

Mirror cycle 185 (Dec 5, 2026, `docs/MIRROR-CYCLE-185.md`,
spec in `docs/ADAPTIVE-OPTIMIZATION-MACOS.md`): the
adaptive-optimization pipeline remainder of Android c6c98df0
(cycle 181 took the aurora/god-rays half), translated to macOS
parameters — a spatial octree + scene-index culler (flat and
indexed 2-pass sweeps), a pooled render-resource pool (LRU
textures + geometry + packed Filament slabs + staging pools),
a texture streamer with a per-frame upload budget and priority
load queue, an adaptive frame governor (EMA + hysteresis, Full /
Balanced / Conserve budgets, Battery Saver forces Conserve),
and a background frame-prep worker, plus a menu-bar Settings
pane (target FPS, tier status line) and a session adapter that
owns the pipeline. The fetcher binding (GetTexture + J2K
decode) and the Metal world-view wiring wait on the first
build; the 7c1b7849 delta was not ported (queued separately).
Pinned by vectors V185-1..14 in the spec. No Xcode compile
yet — Apple proof pending.

Mirror cycle 453 (Dec 11, 2026, `docs/MIRROR-CYCLE-453.md`):
XXE-hardened XML support — Android PR #90 `XmlSupport`
translated to `MacXmlSupport` (prolog DOCTYPE rejection +
external entities off, direct-children traversal, canonical
`escapeXml`); Collada parsing and the asset-upload LLSD-XML
escaper rewired onto it, LLSD/XML-RPC/grid-info pinned as
contract (base-owned, U-67). Pinned by 9 vectors. No Xcode
compile yet — Apple proof pending.

## Licence

MIT — see [LICENSE](LICENSE).
