# Mirror cycle 28 — macOS: U-69 asset streaming, priority half

**Date:** 2026-12-01 ~06:25–07:00 CST
**Target:** Windows session 180 spec
`~/workspace/goals/linkpoint-viewer-for-windows-continual-development/hidden_files/u69-asset-streaming-spec.md`
(840 lines, §§0–14) + Apple session 342 survey
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/test-vectors/session342-u69-survey.md`
(F342.1–F342.8) + design `NEW-VERSION-DESIGN.md` §14 U-69
(:2346-2380). The LOD half is NOT this cycle — already
specced and mirrored (cycles 13/14); only the streaming +
priority half, TRANSLATED to macOS parameters (never iOS
code, never the Windows spec's WinUI shapes).
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Shared-core result

NO base work — U-69 has no base half; the base claim is
pre-staged only for the LOD half (Session 169) and the
streaming half has no pre-stage yet (spec O-U69-1/O-U69-8).
base-seed NOT touched (U-65 in flight there, tree dirty,
Session 2 flag blocks base-seed ops). NO WORK-QUEUE claim.
The shell piece is the model + UI over a core that does not
exist yet, recorded honestly where the shell cannot call
the core.

## Lock

Apple session 369 complete 06:22 CST; mirror cycle 27 macOS
complete — clear. Shared Apple STATE.md NOT edited (the iOS
subagent owns that edit this cycle); this note +
`docs/ASSET-STREAMING-MACOS.md` are the macOS cycle record.

## What landed

- `Linkpoint/AssetStreaming.swift` (new, pure model) —
  virtual size / 1/d² distance scaling / boost tie-break
  (ON_DEMAND > AVATAR > UI > WORLD), discard halving,
  frame-budget arithmetic (8 ms / 2 ms → 4 per pump, 200
  textures → 50 frames), on-demand cap 1 of the gate's 2,
  `MacStreamingSnapshot` (§8.1 `lp_streaming_json` keys:
  4 pending counts, bytes this session, top-waiting with
  requested vs decoded discard separate, budget + overruns,
  on-demand in flight / cap, `noAssetFetch`; staleness 10 s,
  poll 1 s), `MacStreamingCapabilities` (8 booleans +
  `"streaming": false — all false), the honest lines as
  constants, `macAssetStreamingAvailable = false`.
- `Linkpoint/AssetStreamingSessionAdapter.swift` (new) —
  `MacAssetStreamingAdapter` (snapshot nil before the first
  poll, `noteSnapshot` / `attachFeed` / `fetchNow` /
  `reset`), `MacStreamingOnDemandResult` (M2 always
  `.unsupported`), `MacStreamingDiagnostics`,
  `MacStreamingFrameDriver` (frames counted, `ticksSent` 0),
  `StreamingDiagnosticsView` (Diagnostics · 5020 STREAMING
  card `[NET-03-STRM]`, §3.1 rows, "—" rules, gate + stale
  lines), `NetworkSettingsView` (NETWORK pane: Maximum
  Bandwidth DISABLED, Disk Cache Capacity "—", streaming
  pointer lines — display-only, no store, no file).
- `Linkpoint/LinkpointApp.swift` — app-level
  `streamingAdapter`, passed to `SessionView`; NETWORK as
  the ninth Settings tab; streaming summary line in the GPU
  menu.
- `Linkpoint/SessionView.swift` — `StreamingDiagnosticsView`
  below the mesh-LOD diagnostics; `streamingAdapter.reset()`
  on Log Out.
- `Linkpoint.xcodeproj/project.pbxproj` — 2 files (fresh ids
  `...38`/`...39` + `...3A`/`...3B`, above verified max
  `...36`/`...37`).
- `docs/ASSET-STREAMING-MACOS.md` (new) — the parity spec:
  D-U69-1..8 macOS verdicts, T1–T20 verdicts, G-U69-1..12,
  O-U69-1..8, §8 C-ABI proposals, the two macOS deltas (no
  Cache screen — pointer lives on the card + pane; Disk
  Cache Capacity shows "—"), M3 pill spec-only.
- README status updated.

## What was NOT built (by design)

- No live snapshot feed, no live `lp_streaming_json` poll,
  no live on-demand fetch (no live `ViewerSession` in the
  shell; Joe-gated). No live streaming leg claimed.
- No M3 streaming pill (§7 spec-only — no 3D view yet).
- No on-demand entry points (§4 contract-only — no drop
  target, no double-click target in M2).
- No per-asset list, no "PRIORITISE" button, no cache
  numbers on the card, no rate/ETA/percentage anywhere.
- No file written in M2 (spec §6) — there is no streaming
  store at all in this cycle.
- No Cache screen (macOS delta 1 — recorded in the parity
  doc, not silently dropped). No iOS code. No base-seed,
  design, or Linkpoint-Apple writes. No §12 open item
  decided.

## Verification

- Test vectors: `hidden_files/test-vectors/cycle28-macos-u69-streaming-vectors.py`
  — T1–T20 translated + D-U69-1..8 / source-pin checks +
  OpenSim liveness: **85/85 PASS** (first run 81/85 — four
  harness-string fixes, the Swift was right in every case).
- Balance + pbxproj: `hidden_files/test-vectors/cycle28-macos-check.py`
  (copy of the cycle-27 check, re-run) — proper mode-stack
  scanner over all 46 Swift files, **0 errors**; pbxproj
  **114 definitions / 114 unique ids, 0 duplicated, 0
  dangling references**; 92 Sources entries, every file on
  disk has a Sources entry and vice versa.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP
  404 = grid listening) — liveness check only. No live login
  leg (Joe-gated). No live streaming leg claimed.
- No Xcode compile here — Apple proof pending.

## Push

- Code commit: "Mirror cycle 28: U-69 asset streaming,
  priority half (macOS)" — local `fcda271`, tree
  `cf4fb4f3`.
- Remote head re-read into a variable immediately before
  pushing: `0b70147f` (main), tree `4ba9de20` == local
  parent tree — no clobber. (Note: `0b70147f` is the
  cycle-27 record commit re-created via the API — same
  message + tree as local HEAD `0fe39ad`, parent
  `97bd28f5`; trees match, so it is the same content.)
- Pushed via PAT + Git Database API
  (`~/workspace/linkpoint-design-work/push/api_push_generic.py`):
  7 blobs, remote tree `cf4fb4f3` == local tree, remote
  commit `227909644355afd1d6c1059b074535533a43f04e`; ref
  PATCHed (no 422).
- Remote main re-verified after: head `22790964`, tree
  `cf4fb4f3` == local, parent `0b70147f` correct.
- Record commit (this note + the Verification/Push
  fill-in in `docs/ASSET-STREAMING-MACOS.md`): local
  `0ef0687`, tree `1225895e`; remote head re-read before
  pushing (`22790964`, tree `cf4fb4f3` == local parent
  tree — no clobber); pushed the same way (2 blobs,
  remote tree `1225895e` == local tree), remote commit
  `c75a95365911cf5df71aa693d5959cc0f0270d34`; ref PATCHed
  (no 422). Remote main re-verified after: head
  `c75a9536`, tree `1225895e` == local, parent `22790964`
  correct. (One failed push attempt preceded this: the
  pusher was called with a literal placeholder instead of
  the remote-head variable — the API 422'd on commit
  creation, nothing was written, remote head unchanged;
  retried with the real head.)

## Not verified (needs real Apple tooling)

- No Xcode compile here — the STREAMING card, the NETWORK
  pane, and the adapter are structurally valid by the checks
  above, but Xcode itself has not loaded them. First Xcode
  build must confirm: the `LinkpointBase` module name, the
  `lp_streaming_json` / `lp_streaming_fetch_now` /
  `lp_streaming_tick` export spellings, the snapshot's
  Kotlin→Swift bridging, and that the Settings NETWORK tab
  renders in the menu-bar Settings window. Apple-side status
  UNVERIFIED-ON-APPLE.
- No live session attach, no live `lp_streaming_json` poll
  observation, no live on-demand fetch observation (needs
  the base claim + a live login, Joe-gated).
- The frame driver has never driven a frame (no world view
  yet — the CVDisplayLink call site is the seam, not a live
  tick).

## Notes

- Base-seed untouched (U-65 in flight, flag-blocked) —
  read-only reference only. No WORK-QUEUE edit (U-69 has no
  queue home). No §12 open item decided.
- Disk: 54 GB free at start and end (BELOW the 55 GB floor;
  no downloads — source-only work).
- Drift found: F-C28-1 — the Windows spec's §8 counts U-69
  as +3 C-ABI names (2 getters + 1 action → proposed max
  163) while its §8.3 defines FOUR names (2 getters + 2
  actions: `lp_streaming_fetch_now` AND
  `lp_streaming_tick`). Recorded in `docs/ASSET-STREAMING-MACOS.md`
  §8, not resolved — the B8 claim pre-stage owns the
  running proposed total (G-U69-8). No drift in the macOS
  tree this cycle.
- Catch-up: none for macOS this cycle — the streaming half
  is landed. Next mirror target: whatever cycle 29 picks.
