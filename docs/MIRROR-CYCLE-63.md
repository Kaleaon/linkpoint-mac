# Mirror cycle 63 — macOS Phase 5 ObjectMedia producer (Dec 2, 2026)

Mirror target: **Phase 5 ObjectMedia producer (design §6)** —
LANDED Dec 2, 2026 on Linkpoint-Android remote main `c36b5ac6`
(sessions 265/266, local `a7c818b`, tree `373eb9e0`; capture
note at
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/object-media-s265.md`).
This is the first ObjectMedia mirror. The trunk side is pinned
against Android remote main `c36b5ac6` per file, not assumed:
the blob SHAs in `docs/OBJECT-MEDIA-MACOS.md` are the remote
files' at that ref, fetched live via the GitHub API, and the
vectors re-fetch them every run.

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`6570cf48deb73534f84d36053cec1b1c52372578`**
  (local `35324d2309e1cf319fe317e85d11d4da77b6d59c`, tree
  `81f58f1bde51261ab1b476399717f3b72f767f4e` == remote,
  parent `5a9711599380a335b1e500fd9b5401845df33656` re-read fresh
  immediately before pushing; remote tree verified ==
  local parent tree `b75a819265cb77620cdbfac64e1f82ad093eb0cd`
  before pushing), message "Mirror cycle 63: Phase 5 ObjectMedia producer (macOS shell)".
- This record (`docs/MIRROR-CYCLE-63.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50,
  51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61 and 62.
- Lock: Apple session 437 COMPLETE ~05:20 CST (gate
  re-verification, verify-only) — clear. Per the brief, the
  shared Apple STATE.md is NOT edited (the iOS leg owns it);
  this file is the record.
- The session-407 execution-risk flag is an iOS-tree matter —
  it does NOT block mac-seed landings; landed normally in the
  macOS repo. The iOS tree was not touched. Base-seed was not
  touched (U-67/U-52-AO-locked, Session-2-flag-blocked;
  read-only reference, verified per file; NO WORK-QUEUE claim).
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads).

## What landed (8 files)

- `Linkpoint/ObjectMedia.swift` (new) — the Swift mirror of the
  whole trunk `ObjectMedia.kt` surface: `MacMediaEntry` (all 15
  fields, same defaults, same order — no media-type field),
  `MacMediaVersion` (`version: Int64`, `updateId: UUID`),
  `MacObjectMedia` (`versionPrefix = "x-mv:"`, `nullId` = the
  zero UUID, `parseMediaVersion` / `isNewerVersion` /
  `boolValue` / `intValue` / `stringValue` / `parseEntry` /
  `parseResponse` / `mediaTextureIdsFor` / `requestPayload`).
  The parse rules are the trunk's exactly — garbage version
  strings are nil, the digit count is NOT enforced, an equal
  version is a re-delivery (not an update), a non-map entry is
  no media for that face, the viewer-local ids are stable
  across re-fetches. The one documented edge: a Swift `Bool`
  bridges to `NSNumber` in `intValue` (1 / 0), where the
  trunk's `int` returns 0 for a Boolean — no real LLSD map
  sends a boolean for an integer field (D63.6).
- `Linkpoint/ObjectMediaSessionAdapter.swift` (new) — the
  session half: `MacObjectMediaTransport` +
  `MacObjectMediaFetchResult` (the cap POST contract — the
  base-backed implementation is base follow-up 2, so no
  adapter can be attached with a transport until it exists),
  `MacObjectMediaSessionAdapter` (attach / detach /
  `resetOnDisconnected` / `resetOnRegionChange`,
  `noteFullUpdate`, `applyObjectMedia`,
  `mediaTextureIds(for:)`, `checkObjectMedia(now:)` with the
  cap-8 / newer-only / skip-in-flight / 30 s cooldown rule,
  `fetchNextBatch(now:)` with the strictly-newer guard and the
  in-flight mark removed in `defer`, the `statusLine`
  read-out), `MacPendingMedia` (entries + version). The FIRST
  XCODE BUILD banner pins the two export spellings to confirm
  (`capabilities.value` as `NSDictionary`,
  `LinkpointBase.ViewerSession`) and the two base follow-ups
  (decode the MediaURL; offer the cap verb).
- `Linkpoint/LinkpointApp.swift` — the adapter at app level
  (`@StateObject`), passed to `SessionView`.
- `Linkpoint/SessionView.swift` — the adapter parameter, the
  one-line object-media status text, `resetOnDisconnected()`
  in the Log Out path.
- `Linkpoint.xcodeproj/project.pbxproj` — the two new files in
  Sources + group, next id pairs C8/C9, CA/CB (after C5/C6).
- `docs/OBJECT-MEDIA-MACOS.md` (new) — the parity spec: the
  trunk surface table with file:line pins + blob SHAs, the base
  state table (what base has / has not — `mediaTextureIds`
  present at `Objects.kt:70`, everything else absent), the
  three base follow-ups, the decisions carried (D63.1–D63.6),
  macOS parameters, FIRST XCODE BUILD pins, honest limits.
- `README.md` — the cycle-63 entry.
- `docs/MIRROR-CYCLE-63.md` — this cycle record (second commit).

## Verification

Vectors `hidden_files/cycle63-macos-objectmedia-vectors.py`
(Apple goal) — **102 passed, 0 failed** (run before the push;
first run clean — no failures to fix).
T0 trunk files live from Android remote main `c36b5ac6` + base
files live from remote base main `f251ca87` (blob SHAs
re-computed from the decoded bytes and compared with the
contents API); T1 the trunk-surface pins (the 15 entry fields,
the version rule, the coercions, the id-stability rule, the
payload, the decoder lines, the cap-8 / 30 s constants, the
session fetch/check lines, the region-switch clear, the base
absence pins); T2 the trunk's `ObjectMediaTest` 13/13
transliterated in Python against the Swift mirror semantics,
plus the adapter state-machine vectors (pending apply/drop,
batch selection, cooldown, region clear, status line); T3
Swift source pins (model + adapter + app wiring + session
view); T4 scope (no iOS code, no base-seed writes, diff is
only this cycle's files (+ 4 pre-existing untracked records));
T5 Swift balance with the proper mode-stack scanner over all
Swift files; T6 pbxproj (ids resolve, disk == project, the two
new files in Sources + group, next id pairs C8/C9, CA/CB); T7
spec + record + README; T8 OpenSim HTTP 404 = grid listening
(no new grid call in this chunk). No live leg — no live
`ViewerSession` in the shell yet, no transport exists until
base follow-up 2, and no version string reaches the shell until
base follow-up 1. No Xcode compile here — Apple proof pending.

## Traps held (from the brief + the landing record)

- **There is NO ObjectMedia UDP message.** The starting
  premise session 265 corrected (pinned `cf58687`): no entry
  of that name exists in `message_template.msg`. ObjectMedia
  is an HTTP capability (`LLObjectMediaDataClient`) — the
  shell pulls it, the simulator never pushes media data.
  Pinned in the spec, in the model header, and in the vectors.
- **The media texture id is NOT server-supplied.** It is a
  viewer-local random UUID (`LLMediaEntry::getMediaID`),
  generated once per (object, face) and kept stable across
  re-fetches. No asset fetch ever runs for it. Pinned in
  `mediaTextureIdsFor` and in the Python transliteration.
- **Equal version is a re-delivery, not an update.**
  `isNewerVersion` is strictly greater on the version number
  only — never the update id. Pinned in the model and in the
  vectors (T2: `v1` vs `v1` is false).
- **Pending applies only on a version match.** A cap response
  that arrived before the object did is applied when the Full
  update carries the same version, and dropped on a mismatch
  or when the object carries no version at all. Pinned in the
  adapter and in the vectors (T2: the three pending vectors).
- **The trunk is the mirror source this cycle, not the base.**
  Base remote `f251ca87` has none of the producer — the shell
  mirrors Android `c36b5ac6` and records the three base gaps
  as follow-ups, instead of silently assuming base has them
  or re-implementing the decoder in Swift.
- **No playback mirrored.** Video frame updates into the
  texture are session 267's in-flight Android chunk — the
  brief excludes it, and the shell claims no texture is
  playing (the status line says so).
- **Batch order is first-seen (D63.3).** The trunk iterates
  an unordered snapshot; the shell's deterministic order is a
  shell choice, documented, not a trunk deviation — the cap-8
  cut is the same 8 either way.
- **The session-407 flag does not block this landing.** It is
  an iOS-tree matter; the mac-seed landing went through the
  normal PAT + Git Database API route with the mac-specific
  pusher.
