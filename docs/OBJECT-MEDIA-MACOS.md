# ObjectMedia (per-face media / MoaP) — macOS shell side

Mirror cycle 63 (Dec 2, 2026). The producer landed Dec 2, 2026
in Linkpoint-Android remote main `c36b5ac6` (local `a7c818b`,
sessions 265/266, tree `373eb9e0` — the capture note is at
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/object-media-s265.md`).
This is the first ObjectMedia mirror. The trunk side is pinned
against Android remote main `c36b5ac6` per file, not assumed:
the blob SHAs below are the remote files' at that ref, fetched
live via the GitHub API, and the vectors re-fetch them every run.

## The spec fact (design §6, Phase 5, resolved session 265)

There is NO ObjectMedia UDP message — no entry of that name
exists in `message_template.msg` (pinned official viewer
`cf58687`). ObjectMedia is an HTTP capability
(`LLObjectMediaDataClient`, `indra/newview/llmediadataclient.cpp:
64–66`). The trigger is the ObjectUpdate `MediaURL` field, which
carries the media-version string `"x-mv:<10-digit version>/
<update uuid>"`; the viewer pulls the cap when the version is
newer than the last one it fetched. The RequestGet payload sends
`object_id` + `media_version`; the response carries
`object_media_data` (an LLSD array, one `LLMediaEntry` per face,
in texture-index order) + `media_version`. `LLMediaEntry`
(`indra/llprimitive/llmediaentry.h`, `.cpp:36–54` keys):
`home_url` / `current_url` (no single media_url key),
`auto_loop` / `auto_play` / `auto_scale` / `auto_zoom`,
`controls` (STANDARD 0 / MINI 1), `width_pixels` /
`height_pixels` (U16, max 2048), `alt_image_enable`,
`first_click_interact`, `whitelist_enable` / `whitelist`,
`perms_interact` / `perms_control`. There is NO MediaType field
(that exists only in parcel media). The media texture id is NOT
server-supplied and NOT asset-fetched:
`LLMediaEntry::getMediaID` (`llmediaentry.cpp:585–594`) lazily
generates a viewer-local random UUID, used as the key for the
media texture the plugin writes frames into. OpenSim
(MoapModule) registers the ObjectMedia + ObjectMediaNavigate
caps on region entry; fetch returns `FaceMedia`
(`MediaEntry[]`, one per face, null where the face has no media)
+ `Version = part.MediaUrl`; an update stores the FaceMedia,
bumps the version (`"x-mv:{D10}/{updateId}"`), and the changed
MediaURL rides the next full ObjectUpdate. OpenSim never pushes
media data itself.

## The trunk surface (Android remote main `c36b5ac6`)

| Trunk symbol | File | Blob | Lines | What the shell mirrors |
|---|---|---|---|---|
| `MediaEntry` (15 fields) | `core/scene/ObjectMedia.kt` | `f9699b6f…` | :25-45 | `MacMediaEntry` — same fields, same defaults, same order; no media-type field |
| `MediaVersion` | `core/scene/ObjectMedia.kt` | `f9699b6f…` | :47 | `MacMediaVersion` (`version: Int64`, `updateId: UUID`) |
| `ObjectMedia` | `core/scene/ObjectMedia.kt` | `f9699b6f…` | :49-134 | `MacObjectMedia` — the pure surface |
| `VERSION_PREFIX` / `NULL_ID` | `core/scene/ObjectMedia.kt` | `f9699b6f…` | :50-51 | `versionPrefix = "x-mv:"`, `nullId` = the zero UUID |
| `parseMediaVersion` | `core/scene/ObjectMedia.kt` | `f9699b6f…` | :54-67 | Same rule: prefix, slash, integer, UUID; garbage is nil; the digit count is NOT enforced |
| `isNewerVersion` | `core/scene/ObjectMedia.kt` | `f9699b6f…` | :69-71 | Strictly newer only — an equal version is a re-delivery, not an update; only the version number is compared |
| `bool` / `int` / `str` | `core/scene/ObjectMedia.kt` | `f9699b6f…` | :72-85 | `boolValue` / `intValue` / `stringValue` — same coercions, including `NSNumber` (Kotlin `Number`) and the `"1"` / `"true"` string forms |
| `parseEntry` | `core/scene/ObjectMedia.kt` | `f9699b6f…` | :88-109 | Same keys, same defaults; an unknown key (including `media_type`) is ignored |
| `parseResponse` | `core/scene/ObjectMedia.kt` | `f9699b6f…` | :111-117 | `object_media_data` array + `media_version`; a non-map entry is no media for that face |
| `mediaTextureIdsFor` | `core/scene/ObjectMedia.kt` | `f9699b6f…` | :125-129 | Same rule: keep the id a face already had, fresh random id for a face gaining media, null id for no media |
| `requestPayload` | `core/scene/ObjectMedia.kt` | `f9699b6f…` | :132-133 | `{object_id, media_version}` — the UUID as a UUID, the version as the raw `x-mv:` string |
| `SimObject.mediaVersion` | `core/scene/Objects.kt` | `a5c405aa…` | :99 | The trigger string, or null when the simulator sent none; NOT a playable URL |
| `SimObject.mediaTextureIds` | `core/scene/Objects.kt` | `a5c405aa…` | :90 | Per-face media texture ids in face order; empty until the producer populates it |
| `SceneStore.pendingMedia` | `core/scene/SceneStore.kt` | `28e78ded…` | :31-33 | `MacPendingMedia` — entries + version, keyed by full id |
| `SceneStore.applyObjectMedia` | `core/scene/SceneStore.kt` | `28e78ded…` | :44-48 | Cache pending when the object is unknown, else rebuild the ids |
| `SceneStore` Full arm | `core/scene/SceneStore.kt` | `28e78ded…` | :86-92 | Pending applies only when its version matches the Full update's version |
| `SceneStore.clear` | `core/scene/SceneStore.kt` | `28e78ded…` | :22 | Clears objects, overrides, AND pending media |
| Full decode: MediaURL | `core/scene/ObjectDecoder.kt` | `f17943ed…` | :67, :88 | `mediaUrl` field read, empty → null |
| Compressed decode: 0x200 | `core/scene/ObjectDecoder.kt` | `f17943ed…` | :149-150, :180 | `flags and 0x200` → MediaURL cstring, empty → null |
| `Caps.WANTED` += `ObjectMedia` | `core/net/Caps.kt` | `05ee9bda…` | :12 | 12th of 12 names in the Android trunk |
| `MAX_MEDIA_FETCHES_PER_SYNC` 8 | `core/ViewerSession.kt` | `d3723474…` | :54 | `MacObjectMediaSessionAdapter.maxFetchesPerBatch` |
| `MEDIA_FETCH_COOLDOWN_MS` 30_000 | `core/ViewerSession.kt` | `d3723474…` | :57 | `fetchCooldown` 30 s |
| `checkObjectMedia` | `core/ViewerSession.kt` | `d3723474…` | :205-219 | Same batch rule: newer-only, skip in-flight, skip cooldown, cap 8 |
| `fetchObjectMedia` | `core/ViewerSession.kt` | `d3723474…` | :221-242 | POST, parse, strictly-newer guard, apply, 30 s cooldown on failure, in-flight mark removed in `finally` |
| Region-switch clear | `core/ViewerSession.kt` | `d3723474…` | :582-583 | `resetOnRegionChange`: last-fetched, jobs cancelled, cooldowns cleared |
| `ObjectMediaTest` 13/13 | `core/src/test/kotlin/app/linkpoint/core/ObjectMediaTest.kt` | `e5cb86a7…` | :1-212 | Transliterated in Python in the vectors script (T2); the session-level fetch is not unit-tested in the trunk either (it needs a live cap endpoint) |

Full blob SHAs: ObjectMedia.kt
`f9699b6f18683dd2b34be0be3a99015e282be7d4`,
Objects.kt
`a5c405aa18efad5524018609e6663266a40f15b8`,
SceneStore.kt
`28e78ded8974f788191cc267525bc662a905191c`,
ObjectDecoder.kt
`f17943edf883a4c324aabd104f9bb3a5c1b55f90`,
ViewerSession.kt
`d3723474f0e3b9503c7a5be61cae5230a45b8ba7`, Caps.kt
`05ee9bda78be2d720c031169c6c1cea13bfba1c7`,
ObjectMediaTest.kt
`e5cb86a7df2ac65b5f0b394a5feb37504d7ddba2`.

## The base state (linkpoint-base remote main `f251ca87`) — what the shell does NOT have yet

| Base symbol | File | Blob | Lines | State |
|---|---|---|---|---|
| `SimObject.mediaTextureIds` | `core/scene/Objects.kt` | `5644f235…` | :70 | PRESENT (the s195 seam) — the field exists, empty until a producer populates it |
| `SimObject.mediaVersion` | `core/scene/Objects.kt` | `5644f235…` | — | ABSENT — no `mediaVersion` field anywhere in base |
| `SceneStore.applyObjectMedia` / pending | `core/scene/SceneStore.kt` | `7ff0376c…` | — | ABSENT — 0 matches for `applyObjectMedia` / `fetchObjectMedia` / `checkObjectMedia` in base |
| Compressed decode 0x200 | `core/scene/ObjectDecoder.kt` | `577169d6…` | :149 | SKIPS the MediaURL cstring (`if (flags and 0x200 != 0L) c.cstring()`) instead of capturing it |
| `Caps.WANTED` | `core/net/Caps.kt` | `3087309a…` | :35 | 29 entries, NO `ObjectMedia` |
| `ViewerSession` fetch/check | `core/ViewerSession.kt` | `1188ea69…` | — | ABSENT — 0 matches for `fetchObjectMedia` / `checkObjectMedia` |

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
assumed — and NO WORK-QUEUE claim was made. The three gaps
below are base follow-ups, recorded here so the next cycle that
touches base can claim them; the shell never re-implements the
decoder or the cap fetch in Swift to work around them.

## Base follow-ups (recorded, not landed)

- **Base follow-up 1 — decode + export the version string:**
  base `ObjectDecoder` captures the MediaURL (full path field
  + compressed `0x200` cstring, empty → null, exactly as the
  trunk does) and base `SimObject` gains `mediaVersion:
  String?`. Then the session cycle can call the adapter's
  `noteFullUpdate(fullId:mediaVersion:)` with a real version
  instead of nothing, and the base `SceneStore` can populate
  `mediaTextureIds` the way the trunk's does.
- **Base follow-up 2 — the cap fetch verb:** base
  `Caps.WANTED` gains `ObjectMedia`, and base `ViewerSession`
  gains the fetch/check surface (or the shell's
  `MacObjectMediaTransport` gets its base-backed
  implementation: POST `{object_id, media_version}` as LLSD XML
  via the core's `Llsd.toXml`, parse with
  `MacObjectMedia.parseResponse`). Until then the adapter
  attaches with no transport, tracks versions, and fetches
  nothing — and says so.
- **Base follow-up 3 — the `capabilities.value` shape:** the
  adapter reads the `ObjectMedia` cap URL from the attached
  session's `capabilities` flow as an `NSDictionary` (a Kotlin
  `Map` through the framework header). The FIRST XCODE BUILD
  confirms or corrects that read in
  `ObjectMediaSessionAdapter.swift` only.

## Decisions carried (D63.1–D63.6)

- **D63.1** — the shell mirrors the trunk, not the base, for
  this cycle: the producer landed in Linkpoint-Android, and
  linkpoint-base has none of it (see the table above). The
  Swift model is a transliteration of `ObjectMedia.kt`, and
  the adapter is a transliteration of the trunk's
  `checkObjectMedia` / `fetchObjectMedia` /
  `applyObjectMedia` state machine — with the decode half and
  the cap half held as documented seams, never faked in Swift.
- **D63.2** — the version table is the shell's own registry:
  base `SimObject` has no `mediaVersion`, so the adapter keeps
  its own `[UUID: String]` table, fed by `noteFullUpdate`.
  A Full update with no media version removes the object from
  the table and drops its pending response — the trunk's
  wholesale-`SimObject`-replace behaviour, where a fresh
  object carries `mediaVersion = null` and empty ids.
- **D63.3** — batch selection order is first-seen: the trunk
  iterates a `ConcurrentHashMap` snapshot with no order
  guarantee, so the shell's deterministic first-seen order is
  a shell choice, not a trunk deviation. The cap-8 cut is
  what matters, and it is the same 8 either way.
- **D63.4** — the adapter is per-session, not per-window (the
  macOS parameters rule): one version table per session,
  shared by every window of that session. A second window's
  session gets its own adapter; one window's region change
  never clears another window's media.
- **D63.5** — no Settings pane for ObjectMedia: the trunk has
  no media UI (it is a producer, not a preference), and the
  shell adds none. The session screen carries the one-line
  read-out; the per-face ids feed the renderer cycle's s195
  override seam, not a pane.
- **D63.6** — the `int` coercion edge: a Swift `Bool` bridges
  to `NSNumber` in `intValue` (1 / 0), where the trunk's `int`
  returns 0 for a Boolean. No real LLSD map sends a boolean
  for an integer field, and no trunk vector covers it — it is
  documented in `ObjectMedia.swift`, not silently fixed by
  pretending the trunk differs.

## What landed (mirror cycle 63)

- `Linkpoint/ObjectMedia.swift` (new) — `MacMediaEntry` (all
  15 fields), `MacMediaVersion`, `MacObjectMedia`
  (`parseMediaVersion` / `isNewerVersion` / `boolValue` /
  `intValue` / `stringValue` / `parseEntry` / `parseResponse` /
  `mediaTextureIdsFor` / `requestPayload`).
- `Linkpoint/ObjectMediaSessionAdapter.swift` (new) —
  `MacObjectMediaTransport` + `MacObjectMediaFetchResult` +
  `MacObjectMediaSessionAdapter` (attach / detach /
  `resetOnDisconnected` / `resetOnRegionChange`,
  `noteFullUpdate`, `applyObjectMedia`, `mediaTextureIds(for:)`,
  `checkObjectMedia(now:)`, `fetchNextBatch(now:)`, the
  `statusLine` read-out) + `MacPendingMedia`.
- `Linkpoint/LinkpointApp.swift` — the adapter at app level
  (`@StateObject`), passed to `SessionView`.
- `Linkpoint/SessionView.swift` — the adapter parameter, the
  one-line status text, `resetOnDisconnected()` in the Log Out
  path.
- `Linkpoint.xcodeproj/project.pbxproj` — ids C8/C9
  (`ObjectMedia.swift`), CA/CB
  (`ObjectMediaSessionAdapter.swift`).
- `docs/OBJECT-MEDIA-MACOS.md` (this file) +
  `docs/MIRROR-CYCLE-63.md` (the record) + the README entry.
  Vectors: `cycle63-macos-objectmedia-vectors.py` under the
  Apple goal's `hidden_files/`.

## Honest limits

- No live ObjectMedia leg: no cap fetch has run (no transport
  exists until base follow-up 2), no version string has been
  observed (no decode until base follow-up 1), and no live
  OpenSim MoapModule proof was attempted. The parse rules, the
  id-stability rule, the pending rule, and the batch rule are
  pinned by the 13 trunk vectors transliterated in Python —
  the trunk's own `ObjectMediaTest` 13/13, run against the
  Swift semantics.
- No playback: video frame updates into the texture are
  session 267's in-flight Android chunk — explicitly NOT
  mirrored here, per the brief.
- No Xcode compile here: no Xcode on this VM — Apple proof
  pending, as always. The FIRST XCODE BUILD banner in the
  adapter pins the two export spellings to confirm
  (`capabilities.value` as `NSDictionary`,
  `LinkpointBase.ViewerSession`).
- The `int` coercion Bool edge (D63.6) and the first-seen
  batch order (D63.3) are documented shell choices, not trunk
  deviations.
