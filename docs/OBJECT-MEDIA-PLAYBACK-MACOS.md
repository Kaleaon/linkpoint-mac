# ObjectMedia playback (per-face media / MoaP) — macOS shell side

Mirror cycle 67 (Dec 2, 2026). Playback landed Dec 2, 2026 in
Linkpoint-Android remote main `5c7f4e60` (local `36ff396`,
sessions 267/268/269, tree `62bbec66` — the capture note is at
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/object-media-playback-s267.md`).
This is the second ObjectMedia mirror: cycle 63 mirrored the
producer (cap pull + mediaVersion + per-face media ids), this
cycle mirrors the playback (frame updates into the media texture
+ play/stop/pause/navigate). The trunk side is pinned against
Android remote main `5c7f4e60` per file, not assumed: the blob
SHAs below are the remote files' at that ref, fetched live via
the GitHub API, and the vectors re-fetch them every run.

## The spec fact (design §6, Phase 5, resolved sessions 267–269)

One impl per (object, face): `LLViewerMedia::newMediaImpl`
(`llviewermedia.cpp:274`) creates it, `addMediaImpl`
(`llvovolume.cpp:3008`) attaches it to the face; a navigate
reuses the existing impl, it is NOT removed and the texture is
NOT cleared. Frames arrive on the idle tick (`onIdle` `:634` →
`updateMedia` `:640` → every impl's `update()` `:2925`);
uploads are DIRTY-RECT only (`preMediaTexUpdate` `:3057` →
`doMediaTexUpdate` `:3107`, plugin shared memory, no copy). The
texture is created empty, then cleared to the background colour
on the first valid update (`updateMediaImage` `:3150`); the face
is only switched to the media texture by `setPlaying(true)` —
before the first frame it shows its own diffuse texture
(`switchTexture`, `llviewertexture.cpp:3571`). `play` (`:2058`)
inits the source if null, loads the URI and starts; `stop`
(`:2078`) stops the plugin only (the source is kept);
`pause`/`start`/`seek` (`:2088/:2101/:2114`) save the previous
state/time when there is no source yet, and `loadURI` resumes it.
Auto-play is a three-way AND (`isAutoPlayable` `:4091–4096`):
the entry's auto_play AND `ParcelMediaAutoPlayEnable != 0` AND
`MediaTentativeAutoPlay != 0` (settings.xml defaults: both 1).
Texture size: entry w/h are U16, MAX 2048
(`llmediaentry.h:187–188`) enforced by REJECTION, not clamping
(`setWidthPixels` `:570–576`); the GL texture is always
power-of-two (`getTextureWidth/Height` return nextPowerOf2,
`llpluginclassmedia.cpp:297/:302`); LOW/SLIDESHOW priority halves
until ≤ 256; the texture is re-created only when mNeedsNewTexture
is set or the plugin's used size changed (`updateMediaImage`
`:3150`). Navigation posts to the ObjectMediaNavigate cap with
exactly `{object_id, current_url, texture_index}` — NO verb field
(`llmediadataclient.cpp:1049`); it is blocked when the URL fails
the whitelist or the actor lacks MEDIA_PERM_INTERACT
(`mediaNavigated`, `llvovolume.cpp:2835`), and a blocked
navigation bounces back to the current URL, else the home URL,
else fails + unloads. One plugin API for everything:
`LLPluginClassMedia`; text/html → media_plugin_cef, video/audio
(glob) → media_plugin_libvlc (`mime_types.xml`); there is NO
separate video-only path. PERM_NONE 0x0 / OWNER 0x1 / GROUP 0x2 /
ANYONE 0x4 / ALL 0x7 (`llmediaentry.h:326-336`); the viewer's
`LLMediaEntry` ctor sets mPermsInteract/mPermsControl to PERM_ALL.

## The trunk surface (Android remote main `5c7f4e60`)

| Trunk symbol | File | Blob | Lines | What the shell mirrors |
|---|---|---|---|---|
| `ObjectMediaPlayback` (constants + resolvers + state machine + frame) | `core/scene/MediaPlayback.kt` | `bfef0841…` | :1-418 | `MacMediaPlayback` — same constants, same resolvers, same impl state machine, same frame type |
| `MAX_TEXTURE_SIZE` 2048 / `LOW_PRIORITY_MAX_SIZE` 256 / `MAX_INACTIVE_MS` 30_000 / `DEFAULT_TEXTURE_SIZE` 1024 | `core/scene/MediaPlayback.kt` | `bfef0841…` | :47-67 | `maxTextureSize` / `lowPriorityMaxSize` / `maxInactiveMs` / `defaultTextureSize` — the 1024 default is the trunk's choice, not the viewer's (not pinned at cf58687) |
| `PERM_OWNER/GROUP/ANYONE/ALL` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :70-74 | `permOwner/permGroup/permAnyone/permAll` |
| `MediaPlugin` WEB/VIDEO/UNKNOWN | `core/scene/MediaPlayback.kt` | `bfef0841…` | :77-78 | `MediaPlugin` web/video/unknown |
| `MediaPlaybackState` IDLE/LOADING/PLAYING/PAUSED/STOPPED | `core/scene/MediaPlayback.kt` | `bfef0841…` | :81-82 | `MediaPlaybackState` idle/loading/playing/paused/stopped |
| `nextPowerOfTwo` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :85-90 | Same rule |
| `isValidEntrySize` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :97-99 | Same rule: 0 means unset, over 2048 rejected, never clamped |
| `resolveTextureSize` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :112-128 | Same rule: entry, else natural, else default; low-priority halves to ≤ 256; always PoT, clamped to 2048 |
| `isAutoPlayable` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :135-137 | Same three-way AND |
| `shouldNavigateOnEntry` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :146-160 | Same rule: never from self, empty URL never navigates, new impl needs auto-playable, loaded impl navigates on URL change |
| `effectiveUrl` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :163-164 | current URL, else home URL |
| `resolvePlugin` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :175-195 | Same rule: content-type first (text/html → WEB, video/audio → VIDEO), else scheme (data/file/about → WEB, libvlc → VIDEO, http/https with no type → UNKNOWN) |
| `navigatePayload` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :202-204 | `{object_id, current_url, texture_index}` — NO verb field |
| `permitsInteract` / `passesWhitelist` / `isNavigationAllowed` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :207-226 | Same rules; whitelist entries are prefixes (trunk choice, not pinned at cf58687) |
| `firstClickShouldInteract` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :235-237 | Same rule: focused, or first-click flag AND setting allows |
| `MediaImplState` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :240-271 | `MediaImplState` — same fields; background colour is `UInt32` in Swift (Kotlin `Int` is 32-bit, so the bit pattern is identical) |
| `newImpl` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :274-290 | Same rule: IDLE, empty current URL, resolved PoT size, needsNewTexture |
| `onEntryArrived` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :299-324 | Same rule: nil (unload) when the entry has no URL; refresh + re-resolve + navigate when the rule says so |
| `play` / `pause` / `start` / `stop` / `seek` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :327-344 | Same rules, including pause/start-without-source only remembering |
| `navigateTo` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :352-362 | Same rule: LOADING, plugin change needs a new texture, old frame cleared to background on next update |
| `onFrameArrived` / `onTextureCreated` / `unload` / `onPluginExited` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :365-385 | Same rules |
| `bounceBack` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :393-400 | Same rule: current URL, else home URL, else fail + unload |
| `MediaFrame` / `MediaFrameEvent` | `core/scene/MediaPlayback.kt` | `bfef0841…` | :403-417 | `MediaFrame` (RGBA8 dirty rect, `isValid`) / `MediaFrameEvent` — `rgba` is `Data` in Swift |
| `MAX_MEDIA_FRAMES_QUEUED` 256 | `core/ViewerSession.kt` | `3233294b…` | :66 | `maxMediaFramesQueued` — drop-oldest, like soundEvents' 256 |
| `parcelMediaAutoPlayEnabled` / `tentativeAutoPlay` ctor params, both default true | `core/ViewerSession.kt` | `3233294b…` | :104-110 | Read adapter-side from the stored settings (`applySettings`) — base has no such ctor params (base follow-up 4) |
| `mediaImpls` / `mediaFrameQueue` | `core/ViewerSession.kt` | `3233294b…` | :287-289 | The adapter's `mediaImpls` / `mediaFrameQueue` |
| `mediaImplFor` / `mediaImplsSnapshot` | `core/ViewerSession.kt` | `3233294b…` | :292-295 | Same names |
| `submitMediaFrame` | `core/ViewerSession.kt` | `3233294b…` | :304-315 | Same rule: false when no impl, invalid frame, or impl not loading/playing; applies `onFrameArrived`, drop-oldest past 256 |
| `drainMediaFrames` | `core/ViewerSession.kt` | `3233294b…` | :317-321 | Same rule: drain all, once per frame, render thread |
| `markMediaTextureCreated` | `core/ViewerSession.kt` | `3233294b…` | :324-327 | Same rule |
| `play/pause/stop/seekObjectMedia` | `core/ViewerSession.kt` | `3233294b…` | :330-340 | `playObjectMedia` / `pauseObjectMedia` / `stopObjectMedia` / `seekObjectMedia` |
| `navigateObjectMedia` | `core/ViewerSession.kt` | `3233294b…` | :349-354 | Same rule: resolves the plugin, navigates; does NOT post the cap here |
| `onMediaLocationChanged` | `core/ViewerSession.kt` | `3233294b…` | :367-380 | Same rule: Failed with no impl/entry, bounce-back when blocked, Allowed + cap post when allowed |
| `MediaNavigateResult` Allowed/BounceBack/Failed | `core/ViewerSession.kt` | `3233294b…` | :383-387 | `MacMediaNavigateResult` allowed/bounceBack/failed |
| `postMediaNavigate` | `core/ViewerSession.kt` | `3233294b…` | :389-410 | Same rule: POST, parse, strictly-newer guard, apply like a fetch, failed post keeps the current entry |
| `startObjectMedia` | `core/ViewerSession.kt` | `3233294b…` | :417-430 | Same rule: faces with media get/keep an impl, empty entry loses it, then prune |
| `pruneMediaImpls` | `core/ViewerSession.kt` | `3233294b…` | :433-435 | Same rule: drop impls for objects that left the region |
| Connect clear `:481` / region-switch clear `:756` | `core/ViewerSession.kt` | `3233294b…` | :481, :756 | `resetOnDisconnected` / `resetOnRegionChange` clear impls + queue + registry |
| `Caps.WANTED` += `ObjectMediaNavigate` (13th of 13) | `core/net/Caps.kt` | `3ff1761d…` | :12 | The cap name is pinned; the shell reads it from the session's capabilities like the trunk (`_capabilities.value["ObjectMediaNavigate"]`) |
| `SimObject.mediaEntries` parallel to `mediaTextureIds` | `core/scene/Objects.kt` | `07ec98cd…` | :96-99 | The producer adapter's `appliedEntries` table (base `SimObject` has neither field populated yet) |
| `SceneStore.applyObjectMedia` stores `mediaEntries` | `core/scene/SceneStore.kt` | `3e4b4504…` | :50-56 | The producer adapter's `applyMediaTo` stores entries parallel to ids + fires `onEntriesApplied` |
| `MediaEntry` perms defaults → PERM_ALL; `intOr` | `core/scene/ObjectMedia.kt` | `acbbb16a…` | :42-47, :85-91, :116-117 | `MacMediaEntry.permsInteract/permsControl` default `permAll`; `MacObjectMedia.intOr` with PERM_ALL default in `parseEntry` |
| `GpuTextures` media registry | `app/.../world/GpuTextures.kt` | `35f52243…` | :46-57, :65-66, :93-143, :171-172 | `MacMediaTextureRegistry` — the pure decision + bookkeeping half; the Metal upload is the renderer cycle's |
| `WorldRenderer` drain after `beginFrame` | `app/.../world/WorldRenderer.kt` | `1f21f9f5…` | :345-350 | The renderer cycle drains `drainMediaFrames()` the same way; a face shows its diffuse texture until its first frame lands |
| `Prefs.mediaAutoPlayEnable` + `mediaTentativeAutoPlay`, both default true | `app/.../data/Prefs.kt` | `bd83188c…` | :69-80 | `MacMediaPlaybackSettings` + `MacMediaPlaybackSettingsStore` (UserDefaults, trunk key names) + the Media Settings pane |
| `ViewerHost` wires the prefs into the session | `app/.../viewer/ViewerHost.kt` | `e6a5f2f0…` | :46-50 | The app applies the stored settings to the playback adapter (`applySettings`) on change and on attach |
| `MediaPlaybackTest` 27/27 | `core/src/test/kotlin/app/linkpoint/core/MediaPlaybackTest.kt` | `4cbeef12…` | :1-237 | Transliterated in Python in the vectors script (T2); the session-level fetch/post is not unit-tested in the trunk either (it needs a live cap endpoint) |

Full blob SHAs: MediaPlayback.kt
`bfef08417058aa745ac563d7295fba73fa9c69e4`,
ViewerSession.kt
`3233294bac577f018fd2460405c3e2676c203e29`,
Caps.kt
`3ff1761d618985e5a77bee62514a704d71985608`,
Objects.kt
`07ec98cdc55251e462756db53bb1eb7b360a9093`,
SceneStore.kt
`3e4b450439221c5002d290c34928a823c5fdeaec`,
ObjectMedia.kt
`acbbb16a3a750dcb1ef5876d27ea0f41b50b0f1d`,
GpuTextures.kt
`35f522433b58489f96caba13c51a17883efa6f42`,
WorldRenderer.kt
`1f21f9f5e7fa9481362a3073cc94009556de643e`,
Prefs.kt
`bd83188c44505c490822f15eecd24012ebd2a7a3`,
ViewerHost.kt
`e6a5f2f031cfbc9891682e305a4a411646191a7d`,
MediaPlaybackTest.kt
`4cbeef12ff8213606ecda5d94ee0cb3672aa4501`.

## The base state (linkpoint-base remote main `f251ca87`) — what the shell does NOT have yet

| Base symbol | File | Blob | Lines | State |
|---|---|---|---|---|
| `SimObject.mediaTextureIds` | `src/commonMain/kotlin/app/linkpoint/core/scene/Objects.kt` | `5644f235…` | :70 | PRESENT (the s195 seam) — the field exists, empty until a producer populates it |
| `SimObject.mediaVersion` | `src/commonMain/kotlin/app/linkpoint/core/scene/Objects.kt` | `5644f235…` | — | ABSENT — no `mediaVersion` field anywhere in base |
| `SimObject.mediaEntries` | `src/commonMain/kotlin/app/linkpoint/core/scene/Objects.kt` | `5644f235…` | — | ABSENT — no `mediaEntries` field anywhere in base |
| `SceneStore.applyObjectMedia` / pending | `src/commonMain/kotlin/app/linkpoint/core/scene/SceneStore.kt` | `7ff0376c…` | — | ABSENT — 0 matches for `applyObjectMedia` / `fetchObjectMedia` / `checkObjectMedia` in base |
| Compressed decode 0x200 | `src/commonMain/kotlin/app/linkpoint/core/scene/ObjectDecoder.kt` | `577169d6…` | :149 | SKIPS the MediaURL cstring (`if (flags and 0x200 != 0L) c.cstring()`) instead of capturing it |
| `Caps.WANTED` | `src/commonMain/kotlin/app/linkpoint/core/net/Caps.kt` | `3087309a…` | :35 | 29 entries, NO `ObjectMedia`, NO `ObjectMediaNavigate` |
| `ViewerSession` fetch/check/playback | `src/commonMain/kotlin/app/linkpoint/core/ViewerSession.kt` | `1188ea69…` | — | ABSENT — 0 matches for `fetchObjectMedia` / `checkObjectMedia` / `mediaImpls` / `submitMediaFrame` / `startObjectMedia` |
| `ViewerSession` auto-play ctor params | `src/commonMain/kotlin/app/linkpoint/core/ViewerSession.kt` | `1188ea69…` | — | ABSENT — no `parcelMediaAutoPlayEnabled` / `tentativeAutoPlay` params |

Full blob SHAs: Objects.kt
`5644f2356be21dd694b199db6b8a9bfccb27eec0`,
SceneStore.kt
`7ff0376cc86b1686cb7fe090bb4dfc4856b9c87e`,
ObjectDecoder.kt
`577169d6e2ab0004bcf7a2a33e7d0359a4c857ab`,
Caps.kt `3087309ae796ea7407315d684ce6fe570d1278e0`,
ViewerSession.kt
`1188ea6930f66cf9f14aa1bc5eb89e7f1bd8a09b`.

Base-seed is U-67/U-52-AO-locked and Session-2-flag-blocked
this cycle: read-only reference, verified per file above, not
assumed — and NO WORK-QUEUE claim was made. The gaps below are
base follow-ups, recorded here so the next cycle that touches
base can claim them; the shell never re-implements the decoder
or the cap fetch in Swift to work around them.

## Land order (dependency — recorded, not hidden)

1. **Base ObjectMedia** (base follow-ups 1–2 from cycle 63):
   base `ObjectDecoder` captures the MediaURL, base `SimObject`
   gains `mediaVersion`, base `Caps.WANTED` gains `ObjectMedia`,
   base `ViewerSession` gains the fetch/check surface.
2. **Cycle-63 leg** (LANDED): the macOS producer — version
   table, pending cache, batch selection, cap-fetch seam.
3. **This playback leg** (LANDED this cycle): the macOS playback
   piece — resolver mirror, impl registry + frame queue +
   controls, media-texture registry semantics, navigate cap
   seam, auto-play prefs.
4. **Base playback half** (base follow-up 4, new this cycle):
   base `ViewerSession` gains the playback surface
   (`mediaImpls`, `submitMediaFrame`, `startObjectMedia`,
   `onMediaLocationChanged`) + the auto-play ctor params, and
   base `Caps.WANTED` gains `ObjectMediaNavigate`. Until then the
   shell's adapter is the playback surface, the session cycle
   cannot construct a base session with auto-play wired in, and
   the navigate POST has no base-backed transport.

## Base follow-ups (recorded, not landed)

- **Base follow-up 1 — decode + export the version string:**
  (cycle 63, unchanged) base `ObjectDecoder` captures the
  MediaURL (full path field + compressed `0x200` cstring, empty
  → null, exactly as the trunk does) and base `SimObject` gains
  `mediaVersion: String?`.
- **Base follow-up 2 — the cap fetch + navigate verbs:** (cycle
  63, extended) base `Caps.WANTED` gains `ObjectMedia` AND
  `ObjectMediaNavigate`, and base `ViewerSession` gains the
  fetch/check surface plus `postMediaNavigate`. Until then the
  playback adapter attaches with no navigate transport, tracks
  impls, and posts nothing — and says so in `lastNote`.
- **Base follow-up 3 — the `capabilities.value` shape:** (cycle
  63, unchanged) the adapter reads the `ObjectMediaNavigate` cap
  URL from the attached session's `capabilities` flow as an
  `NSDictionary` (a Kotlin `Map` through the framework header).
  The FIRST XCODE BUILD confirms or corrects that read in
  `MediaPlaybackSessionAdapter.swift` only.
- **Base follow-up 4 — the playback surface + auto-play params
  (NEW this cycle):** base `ViewerSession` gains the trunk's
  playback surface (`mediaImpls` / `mediaFrameQueue` /
  `submitMediaFrame` / `drainMediaFrames` /
  `markMediaTextureCreated` / play-pause-stop-seek / navigate /
  `onMediaLocationChanged` / `postMediaNavigate` /
  `startObjectMedia` / `pruneMediaImpls` / the connect +
  region-switch clears) and the two auto-play constructor
  params (`parcelMediaAutoPlayEnabled`, `tentativeAutoPlay`,
  both default true). Until then the shell's
  `MacMediaPlaybackSessionAdapter` IS the playback surface, and
  it reads the stored settings itself (`applySettings`) instead
  of the session constructor receiving them.
- **Public core clock accessor follow-up (STILL STANDING, from
  the brief — recorded, not landed):** core `animationNow()` is
  private (`ViewerSession.kt:2861` in the trunk). Whatever
  follow-up owns the core clock needs a public accessor before
  the shell can read it; this cycle does not land it and does not
  work around it.

## Decisions carried (D67.1–D67.6)

- **D67.1** — the shell mirrors the trunk, not the base, for
  this cycle: playback landed in Linkpoint-Android, and
  linkpoint-base has none of it (see the table above). The Swift
  model is a transliteration of `MediaPlayback.kt`, and the
  adapter is a transliteration of the trunk's `ViewerSession`
  playback surface — with the decode half, the cap half, and the
  base playback half held as documented seams, never faked in
  Swift.
- **D67.2** — the auto-play settings are per-INSTALL
  (UserDefaults), not per-account: the trunk's `Prefs` is one
  `SharedPreferences` per install, and the shell mirrors that
  with `UserDefaults.standard` (the animesh-settings precedent:
  plain values with no core file format get UserDefaults). The
  adapter reads its own stored settings (`applySettings`) because
  base has no ctor params to receive them through (base
  follow-up 4) — the wiring is adapter-side, not
  constructor-side, until base lands them.
- **D67.3** — the media-texture registry is pure bookkeeping,
  not a Filament wrapper: the macOS shell has no GPU texture
  upload path yet (no renderer cycle), so
  `MacMediaTextureRegistry` decides (re)create-vs-dirty-rect,
  tracks sizes/bytes/last-used, and hands the renderer a
  `MacMediaFrameUpload` describing exactly what to do. The
  renderer cycle (Filament on Metal, M3) owns the `MTLTexture`
  creation, the fill, the dirty-rect upload, and the destruction.
  The registry never touches Metal, so it compiles without the
  Filament framework.
- **D67.4** — the background colour is `UInt32`, not `Int`:
  Kotlin `Int` is 32-bit, Swift `Int` is 64-bit, so the trunk's
  `0xFFFFFFFF.toInt()` (-1) would read as 4294967295 in Swift.
  Holding it as `UInt32` keeps the bit pattern identical, and
  the registry extracts the RGBA bytes from the `UInt32`
  directly. The vectors assert the `UInt32` value, flagged here
  rather than presented as the trunk's signed value.
- **D67.5** — the producer adapter gains exactly three things
  for playback, and nothing else changes in it: the
  `appliedEntries` table (the shell-side `SimObject.mediaEntries`),
  the `onEntriesApplied` hook (the playback adapter installs it
  at attach), and `applyNavigateResponse` (the strictly-newer
  guard for navigate responses, so the guard lives in one place).
  The producer's batch/fetch/pending rules are untouched.
- **D67.6** — the `intOr` Bool edge: a Swift `Bool` bridges to
  `NSNumber`, so `MacObjectMedia.intOr` checks `Bool` first and
  returns the default — matching the trunk's `intOr`, where
  Kotlin `is Number` is false for Boolean (unlike the plain `int`,
  which returns 0 for a Boolean — D63.6, unchanged).

## What landed (mirror cycle 67)

- `Linkpoint/MediaPlayback.swift` (new) — `MacMediaPlayback`
  (constants, `MediaPlugin`, `MediaPlaybackState`,
  `nextPowerOfTwo` / `isValidEntrySize` / `resolveTextureSize` /
  `isAutoPlayable` / `shouldNavigateOnEntry` / `effectiveUrl` /
  `resolvePlugin` / `navigatePayload` / `permitsInteract` /
  `passesWhitelist` / `isNavigationAllowed` /
  `firstClickShouldInteract`, `MediaImplState`, `newImpl` /
  `onEntryArrived` / play / pause / start / stop / seek /
  `navigateTo` / `onFrameArrived` / `onTextureCreated` / unload
  / `onPluginExited` / `bounceBack`, `MediaFrame` /
  `MediaFrameEvent`).
- `Linkpoint/MediaTextureRegistry.swift` (new) —
  `MacMediaFrameUpload` + `MacMediaTextureRegistry` (register on
  first frame, background-colour fill description, dirty-rect
  upload decision, 30 s prune, media-first lookup, byte-exact
  accounting, destroy bookkeeping).
- `Linkpoint/MediaPlaybackSettings.swift` (new) —
  `MacMediaPlaybackSettings` (both flags default true) +
  `MacMediaPlaybackSettingsStore` (UserDefaults, trunk key
  names) + `MediaPlaybackSettingsView` (the Media tab of the
  Settings window).
- `Linkpoint/MediaPlaybackSessionAdapter.swift` (new) —
  `MacMediaNavigateTransport` +
  `MacMediaNavigateResult` + `MacMediaPlaybackSessionAdapter`
  (attachProducer / attach / detach / resetOnDisconnected /
  resetOnRegionChange / applySettings, impl registry + frame
  queue + controls + navigate + onMediaLocationChanged +
  postMediaNavigate + startObjectMedia + prune, the texture
  registry, the one-line status read-out).
- `Linkpoint/ObjectMedia.swift` — the s267 PERM_ALL correction:
  `MacMediaEntry.permsInteract/permsControl` default to
  `permAll` (0x07) instead of 0, and `parseEntry` uses the new
  `MacObjectMedia.intOr` with the PERM_ALL default.
- `Linkpoint/ObjectMediaSessionAdapter.swift` — the playback
  seam: `appliedEntries` table, `onEntriesApplied` hook,
  `knownObjectIds`, `appliedEntries(for:)`,
  `applyNavigateResponse` (strictly-newer guard).
- `Linkpoint/LinkpointApp.swift` — the playback store +
  adapter at app level, the producer attach + settings apply,
  the Media tab in the Settings window, the adapter passed to
  `SessionView`.
- `Linkpoint/SessionView.swift` — the playback adapter
  parameter, the playback status line, `resetOnDisconnected()`
  in the Log Out path.
- `Linkpoint.xcodeproj/project.pbxproj` — ids CC/CD
  (`MediaPlayback.swift`), CE/CF
  (`MediaPlaybackSessionAdapter.swift`), D0/D1
  (`MediaTextureRegistry.swift`), D2/D3
  (`MediaPlaybackSettings.swift`).
- `docs/OBJECT-MEDIA-PLAYBACK-MACOS.md` (this file) +
  `docs/MIRROR-CYCLE-67.md` (the record) + the README entry.
  Vectors: `cycle67-macos-objectmedia-playback-vectors.py`
  under the Apple goal's `hidden_files/`.

## Honest limits

- No live playback leg: no impl has ever started (no entries
  have been applied — no transport exists until base follow-up
  2, no version string has been observed until base follow-up
  1), no frame has ever been submitted, and no live OpenSim
  MoapModule proof was attempted. The resolvers, the state
  machine, the queue bound, the registry decision, and the
  navigate rule are pinned by the 27 trunk vectors
  transliterated in Python — the trunk's own
  `MediaPlaybackTest` 27/27, run against the Swift semantics —
  plus the adapter/registry vectors. The session-level
  fetch/post is not unit-tested in the trunk either (it needs a
  live cap endpoint).
- No video decoding yet: frames arrive through the queue from
  the plugin layer, and the CEF/libvlc plugin is not in the
  trunk — the resolver + registry + controls are the seam a
  decoder plugs into. On-screen look unverified (no device);
  failed-map retry has no back-off (the trunk's honest limit,
  carried over).
- No Metal texture is created by this cycle: the registry is
  pure bookkeeping, and the renderer cycle (Filament on Metal,
  M3) owns the upload. The dirty rect's V orientation is
  unpinned (see `MediaPlayback.swift`).
- No Xcode compile here: no Xcode on this VM — Apple proof
  pending, as always. The FIRST XCODE BUILD banner in the
  adapter pins the three export spellings to confirm
  (`capabilities.value` as `NSDictionary`,
  `LinkpointBase.ViewerSession`, the navigate POST's
  `Llsd.toXml` shape).
- The `int` coercion Bool edge (D63.6) and the first-seen batch
  order (D63.3) are documented shell choices, not trunk
  deviations; the `UInt32` background colour (D67.4) and the
  per-install settings (D67.2) are the same.
