# Mirror cycle 50 — macOS U-51 Area Search + permanent derender (Dec 1, 2026)

Mirror target: **U-51 AREA SEARCH + PERMANENT DERENDER (design
§14)** — CORE LANDED Nov 30, 2026 in linkpoint-base (remote main
`cdd5a778`, local `57b2364`, tree `03b9858d`).

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`b048e26eb`** (local `14f350c`, tree `990f7921`
  == remote, parent `b338c3e2f`), message "Mirror cycle 50: U-51
  Area Search + permanent derender (macOS shell)".
- This record (`docs/MIRROR-CYCLE-50.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45.
- The chain also carried the unpushed cycle-48 record commit:
  remote **`b338c3e2f`** (`bc8c2bf` local, tree `ccec34de` ==
  remote, parent `b103acdf`), pushed first because local main
  sat one record-only commit ahead of remote — its tree is a
  strict superset of the remote head tree (adds only
  `docs/MIRROR-CYCLE-48.md`, +71), so the push could not
  revert anything. Push gates passed: remote head re-read
  fresh immediately before pushing (`b103acdf`, unchanged
  from the cycle-start pin); post-push independent
  `gh_commit.py` readbacks (parents + trees + exact file
  lists) for both commits.
- Lock: shared Apple STATE.md session 412 carries a completion
  line (~22:14 CST) — no loop session in flight. Shared
  STATE.md NOT edited (this file is the record, per the brief).

## What landed (7 files, +1269/−0)

- `Linkpoint/AreaSearch.swift` (+347) — pure shell model:
  `MacAreaQuery` (core defaults: rootOnly=true,
  includeAvatars=false, includeAttachments=false),
  `MacAreaHit` (name/owner/description nil until fetched),
  `MacAreaSearchSort` (name / distance / owner — unknown
  distances sort last, never zero), `MacAssetBlacklistFile`
  (per-account file `~/Library/Application
  Support/Linkpoint/AssetBlacklist/<account>/asset-blacklist-v1.txt`
  in the core's line format; tolerant parse mirroring the
  core's `deserialize`).
- `Linkpoint/AreaSearchSessionAdapter.swift` (+413) —
  `@MainActor` `ObservableObject`: attach/detach, `setAccount`
  (loads the file into the core on login), `search` (builds
  the core `AreaQuery`, awaits `searchArea`), per-row
  `fetchProperties` (one object, never the region),
  `teleportTo` (current region at the hit's position via the
  core's region-name teleport), `derender` / `underender`,
  `blacklistAsset` / `unblacklistAsset` (saving the core's own
  `assetBlacklistText()` on every change). First-Xcode-build
  banner lists the export spellings to confirm
  (`LinkpointBase` module name, `AreaQuery` constructor,
  `AreaSearchKt.candidateAssets`, `region.value`, `teleport`
  labels).
- `Linkpoint/AreaSearchView.swift` (+285) — the floater
  window: query form, results list with teleport-to /
  derender / blacklist-asset menu / per-row fetch, and the
  Asset Blacklist manager. Keyboard-first: Return submits,
  Escape dismisses.
- `docs/AREA-SEARCH-MACOS.md` (+160) — the spec: base pins
  re-verified at `f251ca87`, shell scope, the file format,
  the behaviour rules, open items O-U51-1 (terrain — no core
  exclusion; see below), O-U51-2 (first Xcode build),
  O-U51-3 (live ObjectPropertiesFamily reply unobservable
  here).
- `Linkpoint.xcodeproj/project.pbxproj` (+12) — the three new
  files, fresh ids `89/8A`, `8B/8C`, `8D/8E` (max was `88`).
- `Linkpoint/LinkpointApp.swift` (+29) — the
  `areaSearchAdapter` at app level, the `area-search` window,
  the Window-menu button (Ctrl+⌘+A), the account hook.
- `README.md` (+23) — the cycle-50 entry.

## Verification

- **U-51 vectors — `hidden_files/cycle50-macos-u51-vectors.py` in
  the Apple goal: 124/124, exit 0 (staged).** Base pins
  re-read from the live base remote (`f251ca87`,
  `AreaSearch.kt` blob `cbcad200`, `ViewerSession.kt` blob
  `1188ea69` — evidence copies in
  `hidden_files/cycle50/`); Swift balance on all touched
  files (proper scanner: strings / interpolation / comments);
  pbxproj referential validation (all build-file refs and
  Sources entries resolve, no duplicate ids); file-format
  round-trip (the Swift writer's output parsed by a Python
  re-implementation of the core's tolerant `deserialize`,
  including the foreign-file-yields-empty case); adapter /
  view / doc anchor checks. First run 120/124 — the four
  failures were a HARNESS bug (the no-touch check tripped on
  the phrase "no touch assumptions" in the headers), sources
  right; the check now targets real touch APIs only.
- **Neighbours, no drift** — cycle-49 macOS E-1 vectors
  **43/43**; cycle-47 F46.2 vectors **70/71**, the one failure
  being T19 "pbxproj untouched by this cycle" — a stale
  premise, since THIS cycle touched the pbxproj (3 new
  files); frozen evidence left as-is.
- **OpenSim leg** — `http://127.0.0.1:9000/` answers HTTP 404
  (grid listening).
- No Xcode compile here — Apple proof pending. No live-socket
  MockGrid tests (excluded per the brief).
- **Disk:** 52 GB free (BELOW the 55 GB floor; no downloads —
  API + local reads + source-only work).

## Findings

- **F50.1 — O-U51-1 (terrain, recorded not worked around).**
  The brief's trap ("terrain (VO_SURFACE_PATCH) excluded")
  does not match the core as landed: `PCode`
  (`Objects.kt:28`) defines no SURFACE_PATCH value, and
  `isAreaCandidate` / `searchArea` exclude nothing by pcode
  (verified against the live base remote — no SURFACE_PATCH
  anywhere in `AreaSearch.kt` or `ViewerSession.kt`). The
  shell invents no pcode filter: terrain carries no
  ObjectPropertiesFamily, so any name/owner/description
  filter drops it, and a no-filter search can list it with
  null properties. If the core ever gains a terrain
  exclusion, the shell follows it.
- **F50.2 — base line numbers shifted since `cdd5a778`.**
  The brief's pins are the landing commit's; at current base
  `f251ca87` the verbs sit at `ViewerSession.kt:2085`
  (requestObjectProperties), `:2128` (searchArea), `:2149–2155`
  (derender), `:2163–2169` (blacklist), `:2179` (isHidden),
  `:2183` (load), `:2188` (text), `:2191` (list). The doc
  carries the `f251ca87` numbers.
- **F50.3 — teleport-to IS wired.** The core's
  `teleport(regionName:x:y:z:)` (`ViewerSession.kt:5058`)
  looks the region up on the grid map first and throws when
  unknown; the adapter teleports to the current region
  (`session.region.value?.name`) at the hit's position and
  shows the error, never swallowing it. No direct-handle
  verb was needed.
- **F50.4 — U-67 still IN PROGRESS in base** (remote head
  `f251ca87`, unchanged) — no base write, no claim, no suite
  run; base-seed untouched per the brief.

## Still open

- First Xcode build, Simulator/device login, renderer
  remainder (Filament world view replacing ConnectedView);
  O-SD-1/O-SD-2; O-MS-1/O-MS-2; Vercel ingest function deploy
  (bug-reporting delivery); O-U51-1/O-U51-2/O-U51-3 above;
  U-67 IN PROGRESS (main session); cycle 51 next
  (coordinator's).
