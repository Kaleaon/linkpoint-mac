# Mirror cycle 67 — macOS ObjectMedia PLAYBACK (Dec 2, 2026)

Mirror target: **Phase 5 ObjectMedia playback** — the media
playback resolver mirror + media-texture registry semantics +
session adapter section (impl registry + frame queue +
play/pause/stop/seek/navigate + onMediaLocationChanged +
postMediaNavigate + startObjectMedia + prune/clear) +
ObjectMediaNavigate cap + mediaAutoPlayEnable /
mediaTentativeAutoPlay prefs (both default true), against the
trunk landing in Linkpoint-Android remote main `5c7f4e60`
(sessions 267/268/269, tree `62bbec66`).

## Result: LANDED

- Lock: Apple loop session 443 COMPLETE ~07:05 CST — clear. No
  gate session in flight at cycle start; no mac-seed files
  touched by it. The Android loop's Phase 5 voice work is
  in-flight in the local Android tree (uncommitted
  `ViewerSession.kt` / `Caps.kt` edits + new `voice/` dirs) —
  not mine, not touched; all trunk pins below are against remote
  `5c7f4e60` blobs, verified via the GitHub API, never the dirty
  working copy.
- The shared Apple STATE.md was NOT edited (the iOS leg owns
  it).
- Base-seed was not touched (read-only reference via the GitHub
  API; its local HEAD `9ab9dd4` is a local-only chain). No
  WORK-QUEUE claim. The iOS tree was not touched.
- Disk: 52 GB free at start and end — BELOW the 55 GB floor;
  source-only work, no downloads (already reported once, do not
  re-report).

## Remote pins (all re-read fresh this cycle)

- Android remote main `5c7f4e60a94e7566af0ce5622de6dc022a9e372d`
  (commit message: "Phase 5 ObjectMedia playback: frame updates
  into the media texture + play/stop/pause/navigate"), tree
  `62bbec66d39fc801c7c3c14d84ee18e4b025c504`.
- Base remote main `f251ca87a89b69c7da27cfa7a76bf99fa6dc918c`
  (commit message: "Add linkpointMainScope() shell helper (Apple
  shell cannot construct a CoroutineScope from Swift)").
- Mac remote main `949bc88c921337c77e70cbc6f81c667bbebcb9b7` at
  cycle start (read immediately before the push; the push
  section below records the landing).
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening) — liveness only, no live leg.

## What landed

- `Linkpoint/MediaPlayback.swift` (new) — the pure mirror of
  `MediaPlayback.kt` (blob `bfef0841…`): constants, plugin/state
  enums, all 17 resolvers, `MediaImplState`, all 12 state
  transitions, `MediaFrame` / `MediaFrameEvent`.
- `Linkpoint/MediaTextureRegistry.swift` (new) — the pure
  mirror of the `GpuTextures` media half (blob `35f52243…`):
  register on first frame, background-colour fill description,
  dirty-rect upload decision, 30 s prune, media-first lookup,
  byte-exact accounting.
- `Linkpoint/MediaPlaybackSettings.swift` (new) — the mirror of
  `Prefs.mediaAutoPlayEnable` + `mediaTentativeAutoPlay` (blob
  `bd83188c…`, both default true): settings struct + UserDefaults
  store (trunk key names) + the Media tab of the Settings window.
- `Linkpoint/MediaPlaybackSessionAdapter.swift` (new) — the
  mirror of the trunk's `ViewerSession` playback surface (blob
  `3233294b…`, lines pinned in
  `docs/OBJECT-MEDIA-PLAYBACK-MACOS.md`): impl registry, frame
  queue (bounded 256, drop-oldest), controls, navigate,
  onMediaLocationChanged (bounce-back / Allowed / Failed),
  postMediaNavigate, startObjectMedia, prune, connect /
  region-switch clear, texture registry, status line.
- `Linkpoint/ObjectMedia.swift` — the s267 PERM_ALL correction:
  perms defaults 0 → `permAll` (0x07), `parseEntry` uses the new
  `intOr` with the PERM_ALL default (D67.6 Bool-first edge).
- `Linkpoint/ObjectMediaSessionAdapter.swift` — the playback
  seam: `appliedEntries` table, `onEntriesApplied` hook,
  `knownObjectIds`, `appliedEntries(for:)`,
  `applyNavigateResponse` (strictly-newer guard).
- `Linkpoint/LinkpointApp.swift` — playback store + adapter at
  app level, producer attach + settings apply, Media Settings
  tab, adapter passed to `SessionView`.
- `Linkpoint/SessionView.swift` — playback adapter parameter,
  playback status line, `resetOnDisconnected()` in Log Out.
- `Linkpoint.xcodeproj/project.pbxproj` — ids CC/CD, CE/CF,
  D0/D1, D2/D3.
- `docs/OBJECT-MEDIA-PLAYBACK-MACOS.md` (the parity spec) +
  this record + the README entry. Vectors:
  `cycle67-macos-objectmedia-playback-vectors.py` under the
  Apple goal's `hidden_files/`.

## Verification

- Vectors `cycle67-macos-objectmedia-playback-vectors.py`: T0
  trunk + base files fetched live from remote mains
  (`5c7f4e60` / `f251ca87`) with blob-SHA cross-checks; T1 trunk
  playback surface pins; T1b base-state pins (no ObjectMedia
  playback, no ObjectMediaNavigate, no auto-play ctor params);
  T2 the trunk's `MediaPlaybackTest` 27/27 transliterated in
  Python against the Swift semantics, plus adapter + registry
  vectors; T3 Swift source pins; T4 scope (mac-seed diff is only
  this cycle's files + 5 pre-existing untracked records);
  T5 Swift balance (proper scanner — strings with interpolation
  + comments + #if/#endif) over all Swift files; T6 pbxproj
  (new files in Sources + group, disk == project, fileRefs
  resolve); T7 spec + record + README pins; T8 OpenSim HTTP 404
  = grid listening. Result: **ALL PASS — 158 passed, 0 failed**.
- No Xcode compile here: no Xcode on this VM — Apple proof
  pending, as always. The FIRST XCODE BUILD banner in the
  adapter pins the three export spellings to confirm
  (`capabilities.value` as `NSDictionary`,
  `LinkpointBase.ViewerSession`, the navigate POST's `Llsd.toXml`
  shape).

## Land order (dependency — recorded, not hidden)

1. Base ObjectMedia (base follow-ups 1–2 from cycle 63).
2. Cycle-63 leg (LANDED): the macOS producer.
3. This playback leg (LANDED this cycle).
4. Base playback half (base follow-up 4, NEW this cycle): base
   `ViewerSession` gains the playback surface + the auto-play
   ctor params, and base `Caps.WANTED` gains
   `ObjectMediaNavigate`. Until then the shell's adapter IS the
   playback surface and the navigate POST has no base-backed
   transport.

## Pending (not landed, not hidden)

- Base follow-up 4 (above) + base follow-ups 1–3 (cycle 63,
  unchanged) + the public core clock accessor follow-up (core
  `animationNow()` is private, trunk `ViewerSession.kt:2861`).
- No live playback leg: no impl has ever started (no entries
  applied — no transport until base follow-up 2, no version
  string observed until base follow-up 1), no frame submitted,
  no live OpenSim proof attempted.
- No video decoding yet: frames arrive through the queue from
  the plugin layer; the CEF/libvlc plugin is not in the trunk.
- No Metal texture is created by this cycle: the registry is
  pure bookkeeping; the renderer cycle (Filament on Metal, M3)
  owns the upload. The dirty rect's V orientation is unpinned.
- Failed-map retry has no back-off (the trunk's honest limit,
  carried over).

## Push

- Code + docs pushed to Kaleaon/linkpoint-mac main: local `6462a57`
  → remote `67493b2ef8ed75ba020a93fe032b298500d03dd9`, tree
  `3dea43ac4c6ce7d3d055fad96bb9290fd981ece9` verified equal on both
  sides; parent remote head `949bc88c` re-read fresh immediately
  before pushing, its tree `c0b154ab` == local parent `58a48f5`'s
  tree — no push race; ref-create 422'd as expected, existing main
  ref PATCHed 200; remote head + tree + parent re-verified after
  the push (gh_head.py + commit readback).
- This record's push shas were filled in by a follow-up record
  commit: local `ca317a6` → remote
  `fbe9ff6beae5533379dbbd11f93d950a8f6bdbfe`, tree `d41ca938`
  verified equal, parent `67493b2e`, ref PATCHed 200, remote head
  re-verified after — final remote main `fbe9ff6b`.
- Tracking entry logged on goal_a00b6e7ea298; run note in
  ~/memory/2026-12-02.md.
