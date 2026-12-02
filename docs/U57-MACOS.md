# U-57 Render-others-as / avatar-complexity management — macOS shell side

Mirror cycle 62 (Dec 2, 2026). Core landed Nov 30, 2026 in
linkpoint-base remote main `484ee96d` (claim `4e4d1e9d`),
verified by the coordinator as an ancestor of remote base main
`f251ca87` (compare ahead 54, behind 0). This is the first U-57
mirror. The core side is pinned against base remote main
`f251ca87` per file, not assumed: the blob SHAs below are the
remote file's at that ref, fetched live via the GitHub API
(`gh_file.py` / the contents API), and the vectors re-fetch
them every run.

## The core surface (base remote main `f251ca87`)

| Core symbol | File | Blob | Lines | What the shell uses |
|---|---|---|---|---|
| `RenderComplexityMode` 0/1/2 | `core/render/RenderMode.kt` | `86c1e17d…` | :36-49 | The complexity-mode picker (0 limit by complexity, 1 friends always full, 2 only friends) |
| `VisualMuteSettings` 0/1/2 | `core/render/RenderMode.kt` | `86c1e17d…` | :52-64 | The per-avatar exceptions (0 normally, 1 do not render, 2 always render) |
| `RenderOthersMode` (all five) | `core/render/RenderMode.kt` | `86c1e17d…` | :68-84 | The Render-Others-As switch: EVERYONE, IMPOSTERS, SILHOUETTES, SELF_AND_EXCEPTIONS, ONLY_SELF |
| `RenderDecision` | `core/render/RenderMode.kt` | `86c1e17d…` | :86-92 | FULL / IMPOSTER / SILHOUETTE / HIDDEN — the shell draws these |
| `JellyReason` | `core/render/RenderMode.kt` | `86c1e17d…` | :94-101 | DO_NOT_RENDER / MUTE_LIST / TOO_COMPLEX / TOO_SLOW / SIMPLE_IMPOSTER |
| `RenderSettings` (19 fields) | `core/render/RenderMode.kt` | `86c1e17d…` | :110-172 | The settings bundle; `NON_IMPOSTORS_MAX_SLIDER` 66 at :171 |
| `RenderDecisionInputs` | `core/render/RenderMode.kt` | `86c1e17d…` | :176-210 | What `decideRender` consumes |
| `isTooComplex` | `core/render/RenderMode.kt` | `86c1e17d…` | :213-226 | Official `isTooComplex`, verbatim |
| `isTooSlow` | `core/render/RenderMode.kt` | `86c1e17d…` | :228-236 | Official `isTooSlow`, verbatim |
| `isVisuallyMuted` | `core/render/RenderMode.kt` | `86c1e17d…` | :238-246 | Official `isVisuallyMuted`, verbatim |
| `computeTooSlow` | `core/render/RenderMode.kt` | `86c1e17d…` | :262-286 | The ART-feed `mTooSlow` flags |
| `shouldImpostor` | `core/render/RenderMode.kt` | `86c1e17d…` | :288-299 | The rank rule |
| `updateImpostorRendering` | `core/render/RenderMode.kt` | `86c1e17d…` | :305-309 | Slider 66 = unlimited |
| `decideRender` | `core/render/RenderMode.kt` | `86c1e17d…` | :335-372 | The decision, with the Catznip switch layered in |
| `jellyColor` | `core/render/RenderMode.kt` | `86c1e17d…` | :374-418 | `calcMutedAVColor`, verbatim |
| `computeUpdatePeriod` | `core/render/RenderMode.kt` | `86c1e17d…` | :421-452 | The imposter update rates |
| `RenderExceptions` | `core/render/RenderMode.kt` | `86c1e17d…` | :454-495 | `linkpoint-render-exceptions v1` text form |
| `shouldNotifyRegion` | `core/render/RenderMode.kt` | `86c1e17d…` | :500-519 | The region-notice change rule (10% / to-from-zero) |
| ARC calculator | `core/render/AvatarComplexity.kt` | `9feb7781…` | :50-60, :251-320, :357-374, :431-452 | Body parts 200 each; clamp ceiling 1.0e6; particle `burstCount * ceil(partMaxAge / burstRate)`; weighted-mesh ×1.2; +1000 animated-object surcharge |
| Gatherer | `core/render/AvatarComplexityGatherer.kt` | `c2561409…` | :99, :144, :155 | `gather` / `gatherAll` / `controlAvatarCost` |
| Cap client + loop | `core/render/AvatarRenderInfo.kt` | `614bb3cd…` | :72-160 | GET 15 s / POST 60 s + 2 s per avatar; `RenderInfoRegionReport` :44 |
| `Caps.WANTED` += `AvatarRenderInfo` | `core/net/Caps.kt` | `3087309a…` | :35 | 28th of 29 names (27th at landing, before U-63's `UpdateAgentLanguage`) |
| 0x20 light extra param | `core/scene/ObjectDecoder.kt` | `577169d6…` | :145, :215 | Light adds 500 to render cost |
| TextureEntry retains bump/shiny/media/texGen | `core/scene/TextureEntry.kt` | `f3b69759…` | :16-23 | Face flags the ARC multipliers read |
| Session surface | `core/ViewerSession.kt` | `1188ea69…` | :494-510, :634-646, :727, :1093-1101, :5228-5294, :5305-5333 | `renderSettings` / `renderExceptions` / `avatarComplexity` / `reportedComplexity` / `renderInfoRegion` flows; loop starts only when the cap is offered; `setRenderSettings` / `setAvatarRenderSetting` / `clearAvatarRenderSetting` / `loadRenderExceptions` / `renderExceptionsText` / `setAvatarRenderTime` / `complexityFor` / `recomputeAvatarComplexity` / `renderDecisionFor` / `renderInfoEntries` |

Full blob SHAs: RenderMode.kt
`86c1e17d496214b7724a9aae36c61e0201b8df01`,
AvatarComplexity.kt
`9feb7781c2ed723a1d3b85e1fb746c6b1e343576`,
AvatarComplexityGatherer.kt
`c2561409803c405cd7b389bf2ee5ea89b788905a`,
AvatarRenderInfo.kt
`614bb3cd08c67f550244214710bfaffc79de858a`,
Caps.kt `3087309ae796ea7407315d684ce6fe570d1278e0`,
ObjectDecoder.kt
`577169d6e2ab0004bcf7a2a33e7d0359a4c857ab`,
TextureEntry.kt
`f3b69759f1a1596358658756172fcfbf65573952`, ViewerSession.kt
`1188ea6930f66cf9f14aa1bc5eb89e7f1bd8a09b`.

## The ARC formula (what the shell reads, never recomputes)

The core's `AvatarComplexityGatherer` owns the totals
(official-viewer formula verbatim, `AvatarComplexity.kt`):
one defined baked body-part slot costs 200 (`BODY_PART_COST`,
:50); each attachment's cost is clamped to
`DEFAULT_MAX_ATTACHMENT_COMPLEXITY` 1.0e6 (:56); the particle
term is `burstCount * ceil(partMaxAge / burstRate)` — the
PARTICLE max age, not the system max age (F57.11, the real bug
caught before landing); a rigged mesh with size > 0 takes the
weighted-mesh ×1.2 multiplier (:312); an animated object takes
a +1000 surcharge (:374) on top of its streaming-cost base
(15.0 + 1.5 per ktri, :59-60); a light extra param (0x20) adds
500. The shell reads totals through the adapter
(`complexityFor`, `reportedComplexityFor`) and never re-derives
them — a shell-side ARC would drift from the core's the moment
either changed.

## Decisions carried (D57.1–D57.10, `~/workspace/linkpoint-u57/DESIGN.md`)

- **D57.1** — a per-avatar setting beats the mode switch:
  DO_NOT_RENDER still yields a silhouette in IMPOSTERS mode,
  ALWAYS_RENDER still yields full in SILHOUETTES mode. The
  mute list beats everything (a blocked avatar is never
  resurrected as an imposter by a mode switch). Pinned in
  `macDecideRender` and in the pane's help text.
- **D57.2** — ONLY_SELF is absolute for non-self avatars
  (exceptions do not render in it), but control avatars are
  exempt from both hiding modes (SELF_AND_EXCEPTIONS,
  ONLY_SELF), per the U-58 interaction: `RenderAvatarFriendsOnly`
  does not affect in-world control avatars (animeshes), nor self.
  The only-myself filter must exempt animeshes. Pinned in
  `macDecideRender` and in the pane footnotes.
- **D57.3** — POST eligibility proxy: presence in the
  complexity map (gathered from the scene + appearance) is the
  proxy for rezzed-enough-to-report. The shell does not
  second-guess eligibility; the loop's `renderInfoEntries`
  decides.
- **D57.4** — `friendsAlwaysFull` defaults ON (the checkbox
  default is unpinned; the core defaults it on, matching the
  feature's name and the official mode-1 rule it mirrors);
  `nearbyExceptions` defaults OFF (opt-in in Catznip's UI).
  Both defaults are the shell's too.
- **D57.5** — recompute trigger: the core recomputes
  event-driven on appearance/attachment change (no frame clock);
  the adapter exposes `recomputeComplexity()` as a manual
  refresh only, never a per-frame call.
- **D57.6** — skirt proxy: "wearing a skirt wearable" is proxied
  by the skirt local texture being defined. Core-side; the shell
  does not touch it.
- **D57.7** — `tooSlowWithoutShadows` latch: the viewer's shadow
  flag is sticky within a slow episode; the core recomputes it
  from the current render time. The two agree whenever the avatar
  is slow and clear together. Recorded in `macComputeTooSlow`'s
  doc, not smoothed over.
- **D57.8** — colourised jelly: implemented, gated by
  `colorizeJellydolls` defaulting to false — the official-build
  behaviour (the official build does NOT define
  `COLORIZE_JELLYDOLLS`). The pane's toggle says so.
- **D57.9** — settings store: there is no settings store in the
  base; the session holds `RenderSettings` in a flow, the shell
  persists it. The core owns the shape and the official defaults;
  the shell owns the files. The exceptions file is the core's
  exact `linkpoint-render-exceptions v1` format (round-trips
  through core parse/serialize); the settings file is
  shell-owned JSON (the core has no settings serialize format).
- **D57.10** — region notification: the session stores the
  latest reporting/over-limit counts in `renderInfoRegion`; the
  300 s pop-up delay and the "did it change enough" call are
  shell-side, via the pure `macShouldNotifyRegion` helper (the
  adapter keeps its own last-shown values + timestamp).

## Gaps carried (F57.1–F57.10 — recorded, not faked)

- **F57.1** prim triangles: non-mesh volumes cost the viewer's
  4-triangle fallback. Core totals are a lower bound until the
  volume-geometry chunk lands.
- **F57.2** texture sizes: the cost path takes them from
  `ComplexityProviders.textureSizes` (shell's cache) and defaults
  to unknown (256 per texture). The shell has not wired its
  texture cache into `complexityProviders` yet — that wiring is
  a follow-up, not this chunk.
- **F57.3** alpha pool / primary-alpha / animtex: not tracked by
  the base; the face flags pass false.
- **F57.4** animated objects: `SimObject` carries no
  animated-object flag (U-58 detection unpinned); the
  animated-object terms never fire.
- **F57.5** surface area: not computed; the area gate never fires.
- **F57.6** media face count: explicit faces + the default counted
  once (the core does not know a prim's face count).
- **F57.7** skirt: see D57.6.
- **F57.8** visibility rank / camera distance: needs the U-61
  camera model; the shell supplies the rank
  (`MacRenderWarningBar.visibilityRank`: self = 1, visible 2,
  3, 4… in draw order, invisible `maxNonImpostors × 5`).
- **F57.9** ART feed: shell-side profiling only; the session
  takes it via `setAvatarRenderTime`. The adapter exposes the
  seam; the renderer cycle feeds it. Until then no avatar is
  ever slow.
- **F57.10** `LlMesh.costData` reads the header only.

## What landed (macOS shell side)

- `Linkpoint/RenderMode.swift` (new) — the Swift mirror of the
  whole core U-57 decision surface: `MacRenderComplexityMode`
  (0/1/2), `MacVisualMuteSetting` (0/1/2), `MacRenderOthersMode`
  (all five — EVERYONE / IMPOSTERS / SILHOUETTES /
  SELF_AND_EXCEPTIONS / ONLY_SELF, pinned from the file),
  `MacJellyReason`, `MacRenderSettings` (all 19 fields, official
  defaults), `MacRenderDecisionInputs`, the pure functions
  (`macIsTooComplex`, `macIsTooSlow`, `macIsVisuallyMuted`,
  `macComputeTooSlow`, `macShouldImpostor`,
  `macUpdateImpostorRendering`, `macDecideRender`,
  `macJellyColor`, `macComputeUpdatePeriod`,
  `macShouldNotifyRegion`), `MacRenderExceptions` (parse /
  serialize in the core's exact `linkpoint-render-exceptions
  v1` format, byte-identical for the same value), the
  per-account `MacRenderSettingsStore` (files
  `render-settings.json` + `render-exceptions.txt` under
  `~/Library/Application Support/Linkpoint/RenderMode/<account>/`,
  same account sanitiser as the mode / macro / text-mode stores),
  `MacRenderWarningBar` (the regular-avatar over-limit line, the
  "Not Everyone Is Rendered Fully" header, the region-notice
  line, the visibility-rank rule), and `MacRenderDrawAction`
  (the draw mapping, with `drawnByRendererYet` honest about
  what can draw). The shared `MacRenderDecision` type lives in
  `AnimeshSessionAdapter.swift` (cycle 2) and is reused, not
  redefined; the animesh warning line lives in
  `AnimeshSettings.swift` (`AnimeshWarningLine`) and is not
  duplicated here.
- `Linkpoint/RenderModeSessionAdapter.swift` (new) — attach /
  detach, `applySettings` (all 19 fields passed explicitly —
  Kotlin defaults do not cross to Swift),
  `loadStoredExceptions`, `setAvatarSetting` /
  `clearAvatarSetting`, `renderExceptionsText`,
  `setAvatarRenderTime` (the ART-feed seam),
  `recomputeComplexity`, `renderDecisionFor`,
  `complexityFor`, `reportedComplexityFor`,
  `regionNoticeIfDue(now:)` + `acknowledgeRegionNotice(now:)`
  (the 300 s delay + change rule, shell-side), and the
  published read-outs (`currentSettings`, `regionReport`,
  `overLimitCount`). The FIRST XCODE BUILD banner pins every
  export spelling it touches.
- `Linkpoint/RenderModeView.swift` (new) — the RENDER MODE
  Settings pane (seventeenth): complexity mode picker, max
  complexity stepper (0 = disabled), non-impostors stepper
  (66 = unlimited), max render-time stepper, friends toggles,
  nearby exceptions + range, the five-mode Render-Others-As
  radio group, imposter / jelly toggles, the region report
  read-out + acknowledge button, reset to viewer defaults.
  Keyboard-first: Tab order, arrow-key steppers, Return commits
  a typed number, Escape closes the Settings window.
- `Linkpoint/LinkpointApp.swift` — the store + adapter at app
  level, the account following the login, the RENDER MODE pane.
- `Linkpoint/SessionView.swift` — the adapter + store passed in,
  the render-mode status line, and the adapter reset on Log Out.
- `Linkpoint.xcodeproj/project.pbxproj` — the three new files in
  Sources + group, next id pairs C1/C2, C3/C4, C5/C6 (after
  BB/BC, BD/BE, BF/C0).
- `docs/U57-MACOS.md` — this parity spec.
- `README.md` — the cycle-62 entry.
- `docs/MIRROR-CYCLE-62.md` — the cycle record (second commit).

## macOS parameters

- Settings live in a Settings-window pane (menu bar, ⌘,) — the
  iOS app has no menu bar and no Settings window; its render UI
  is a Preferences screen instead.
- Mouse + keyboard first: Tab order, arrow-key steppers, Return
  commits, Escape closes. No touch targets, no safe areas, no
  sheets — a resizable desktop window pane.
- Per-account files live in the app's Application Support
  container — created by the app itself, so no new sandbox
  entitlement and no security-scoped bookmark is needed for
  these two files.
- Multi-window: the pane is one tab of the shared Settings
  window; the warning bar itself belongs to the world view's
  window, not the Settings window.

## FIRST XCODE BUILD pins

- The module name (`LinkpointBase`) and every `LinkpointBase.`
  qualification in the adapter — the first thing to confirm in
  the generated header.
- `RenderSettings`'s 19-field constructor: Kotlin defaults do
  not cross to Swift, so all 19 are passed explicitly; confirm
  the labels and that Kotlin `Float` crosses as Swift `Float`.
- The enum entry spellings (`limitByComplexity`,
  `doNotRender`, `selfAndExceptions`, …) — correct ONLY the
  `core*` / `mac*` helpers in the adapter if the header differs.
- `StateFlow.value` reads (`renderSettings`,
  `avatarComplexity`, `reportedComplexity`, `renderInfoRegion`)
  and the NSDictionary bridging of the two maps — the animesh
  adapter's `session.animesh.objects.value` pattern is the
  precedent; if the header does not expose a map, read it
  through a small Kotlin helper in the base instead of
  re-deriving the set from the scene in Swift.
- Kotlin nullable `Float?` (`setAvatarRenderTime`'s `ms:`) and
  `Long?` / `Int?` (`complexityFor` / `reportedComplexityFor`)
  bridging — nil must read as nil, never 0.
- `Uuid.companion.fromString(string:)` — the AO adapter's
  precedent for building a core `Uuid` from a string.
- `requireConnected()` — the verbs throw when the session is not
  connected (a Kotlin throw crosses as an NSException, which
  Swift cannot catch); the pane gates on `isConnected`.

## Honest limits (what this chunk does NOT do)

- No imposter billboard is drawn and no jelly is tinted: the
  renderer cycle owns those draws. `MacRenderDrawAction.
  drawnByRendererYet` is false for IMPOSTER and SILHOUETTE
  until then, and the world view must fall back to drawing the
  avatar normally (never to hiding it) while a decision it
  cannot draw yet is in force.
- No texture-download suppression for silhouetted avatars
  (Catznip silhouettes prevent avatar texture downloads) — the
  same renderer cycle.
- No ART feed: `setAvatarRenderTime` is exposed, unwired. Until
  the renderer feeds it, no avatar is ever slow.
- No live AvatarRenderInfo leg: the local OpenSim 0.9.3.0 does
  not offer the cap (survey F298.4), so the loop never starts
  there and the region report stays nil; live proof needs a real
  SL region. The loop's GET/POST shape is proven by the core's
  tests and the session test against a stub cap.
- No live leg anywhere: no live `ViewerSession` in the shell
  yet, no Xcode compile here — Apple proof pending.
- The visibility rank is the shell's draw order until U-61
  (F57.8); the own-complexity notice (`showMyComplexityChanges`)
  is carried as data, not shown.
- The animesh adapter's `renderDecisionFor` line pins
  (ViewerSession.kt:4450-4453 in its banner) are now stale — the
  surface moved to :5293-5294 at `f251ca87`. That banner is the
  animesh adapter's to correct on its next touch, not this
  chunk's; this doc pins the current lines.
