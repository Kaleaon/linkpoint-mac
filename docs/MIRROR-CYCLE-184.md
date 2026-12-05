# Mirror cycle 184 (macOS): Radar parity chunk (Android c1c850b5)

Cycle 184 target: Android
`c1c850b5bcc1471af72180ad7959924179673be6`
"feat(chat): add slash command support to composer"
(Joe, 2026-12-05T21:53:03Z). The Radar parity chunk: slash
commands, Teleport Back/Forward, Auto-Pilot + Follow, friend
add/remove + rights, Set Home, Landmark, TeleportRequest
offers, tappable 5×5 Map, radar tap-to-TP. 16 files,
+2227/−111. Shipped GREEN as v2.0.0.100 (CI #89 + Publish
#100 success, published 2026-12-05T22:03:40Z, APK 94,395,456
B + .apk.sha256 `664b970a…`).

Authoritative audit:
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/s474-c1c850b5-audit.md`
(patches in `s474-c1c850b5-patch-*.txt`). The s474 note
(~16:12 CST) + audit supersede cycle 183's next-target (a):
"Next mirror targets: c1c850b5 Radar chunk + 7c1b7849 once CI
is green again."

Shared-core: NO base work — c1c850b5 lives in the Android
trunk core (`core/` ViewerSession, Messages, Wire, Models) +
app UI, not base commonMain. NO WORK-QUEUE claim. Do NOT
touch base-seed (U-67 in flight; Session 2 flag blocks
base-seed ops).

## What landed (macOS translation, not an iOS copy)

7 new Swift units + 2 docs (10 files with the project file):

- `Linkpoint/MacRadarSlashCommands.swift` — slash parser
  (all forms: `/tp` coords / `Region/x/y/z` / `Region x y
  [z]` / SLurl / `hop://` / bare region, `/home` `/gth`,
  `/sethome`, `/landmark` `/lm`, `/follow`, `/lookat`,
  `/stop`, `/shout`, `/whisper`, `/say`, `/me`, `/<channel>`;
  plain text → SendChat) + `MacSlurlParser` (secondlife://,
  sl://, hop://, maps.secondlife.com, `uri:Region&x&y&z`,
  Region/x/y/z, bare region) + the dispatch contract.
  Keyboard-first: typed, Return submits.
- `Linkpoint/MacTeleportHistory.swift` — Back/Forward state
  machine: 32-entry cap, 1 m dedupe, forward cleared on new
  departure, `recordHistory=false` on navigation.
- `Linkpoint/MacAutoPilot.swift` — Auto-Pilot + Follow pure
  step: 100 ms tick, manual movement cancels, teleport
  cancels, arrival / follow-pause / fly / fast rules.
- `Linkpoint/MacRadarWire.swift` — wire codecs pinned
  VERBATIM: TerminateFriendship Low 300 (0xFFFF012C),
  GrantUserRights Low 320 (0xFFFF0140, mask clamped 1|2|4),
  ChangeUserRights Low 321 (0xFFFF0141, decoder only),
  CreateInventoryItem Low 305 (0xFFFF0131),
  SetStartLocationRequest Low 324 (0xFFFF0144, LocationID
  default 1 = Home); TeleportRequest IM dialog 26 (0x1a),
  fresh session UUID, accept sends lure, refusal sends no
  packet; little-endian writer/reader + UUID MSB-first +
  str1/str2.
- `Linkpoint/MacRadarMap.swift` — tile tap Y flipped, coords
  clamped 1..254; region handle
  `(gridX*256 shl 32)|(gridY*256)`; radar canvas mapping +
  avatar-dot hit test (24 pt, later-tie-wins preserved);
  click-to-TP / walk-to resolution; teleport-to-avatar 1.5 m
  offset.
- `Linkpoint/MacRadarSessionAdapter.swift` — per-session
  adapter: history + Auto-Pilot state, pending TeleportRequest
  offers, History-menu Back/Forward (⌘[ / ⌘]) + toolbar
  gating, friend ops, Set Home / Landmark, dispatch seam
  (`MacRadarOutbound` — the session cycle performs each
  outbound; nothing here touches a socket).
- `Linkpoint/MacAuroraNormalTransform.swift` — the
  inverse-transpose normal-transform rule in Metal parameters
  (never direct `mat3(model)` multiply; 1e-5 zero-length guard,
  the 7c1b7849 `transformedLength` pin). No `.metal` files
  exist in the tree yet — the shader call sites are the
  renderer remainder, next chunk (O184-6).
- `docs/RADAR-PARITY-MACOS.md` — parity spec, macOS
  parameters, wire pins, the 5 follow-ups, the 7c1b7849 queue
  note, renderer remainder.
- `Linkpoint.xcodeproj/project.pbxproj` — 7 new file pairs
  (`...0000013A`–`...00000140`, live max was `...00000139`).

## The 7c1b7849 delta — QUEUED, not ported

PR #24 merge `7c1b7849` (CI #91 + Publish #101 FAILED on two
merge-resolution artifacts: `LocalGridServerTest` references
deleted `circuitSentAt`; the test pins `transformedLength`
while the merged helper uses `nrmLen` — s474 audit §3,
owned by the hourly sweep / Joe, NOT this cycle). Recorded
as the rule, not ported: the `.let` UDP semantics (resolve
the stored peer by agent id; ack the FIRST UseCircuitCode to
the real address) and the `transformedLength` guard name.
c1c850b5's LocalGrid test resend workaround is NOT copied as
a design.

## Known follow-ups (s474 audit §4 — recorded, NOT fixed)

- F184-1 landmark synthetic item never reconciled
  (`UpdateCreateInventoryItem` Low 267 has a constant, no
  decoder anywhere).
- F184-2 `teleportToAvatar` coarse branch tz =
  max(coarseZ, myZ) — flying user teleports above the target,
  then falls.
- F184-3 Back/Forward mutate history before the attempt;
  a failed attempt consumes the step. (Corroborated Dec 5 by
  the side-chat map check: named-region teleport records
  history before the name lookup — same family.)
- F184-4 Auto-Pilot has no stall/timeout.
- F184-5 `/follow` / `/lookat` with no name match silently do
  nothing.

## Verification (actually run)

- Android commit re-read live via `gh.py` (STATUS 200):
  sha `c1c850b5bcc1471af72180ad7959924179673be6`, parent
  `591704cfa5eafc7dfe59bf879309e56df2ee1bd8`,
  +2227/−111, 16 files (list pinned in `vectors.py` R63).
- Swift balance scanner (the macOS cycle-73 stack machine,
  via `vectors.py`): all 7 new Swift files balanced
  (0, 0, 0, 0, True, '') — see R63 run.
- pbxproj referential validation: all build files resolve
  to a file ref with a matching name; the 7 new
  `...0000013A`–`...00000140` pairs resolve in all four
  places (build file, file ref, group child, Sources entry).
  PRE-EXISTING finding (in HEAD, not this cycle): the ID
  `...0000012E` is shared by TWO files —
  `AdaptiveQuality.swift` and
  `ChatModernisationSessionAdapter.swift` — a duplicate-ID
  defect from an earlier cycle. Left untouched: fixing it is
  outside this cycle's bounded chunk and changes build
  behaviour; recorded here for a loop session.
- `vectors.py` R63 plain run: **118 passed, 0 failed,
  0 pending** (standalone `run_r63_macos_radar_parity()` run).
- `vectors.py` R63 `--landed` run: **TBD — fill after
  the push**.
- No Xcode compile here — Apple proof pending. No
  live-socket tests; no localhost server opened (port 18777
  not needed). No downloads.
- Disk 58 GB free (above the 55 GB floor).
- Apple loop session 673 COMPLETE ~15:38 CST (run 150 GREEN)
  — the shared Apple `STATE.md` was NOT touched this cycle
  (append race with the parallel iOS leg); this file is the
  cycle's record. No session 674 marker at leg start — the
  lock did not apply.
- Stranded macOS record `c40ef47` stays HELD — not pushed,
  not re-asked.
- Base-seed NOT touched (U-67 in flight; flag-blocked).

## Push shas (verified by API readback)

- Code: local `ee79b52879d7a97b1e8a0a5df70f2b2e6210fa52` →
  remote `19b1bc08c3b2377844476e5ffd462bbfbee13640`, parent
  exactly `19252990236e0e4ccc479a41eedb10e138e79c43`, tree
  `7b3610ea08e9f2c87909d866fa28c72154d9876a` == local (10 files;
  remote head re-verified after the ref PATCH).
- Record fill: local `652331358383916bcb7da802f1f5602c1da669a0` →
  remote `ac9db5f574a01dbe77f43b784e9bdd39b1cefa8e` (this file).

## Open (carried)

- O184-1 first Xcode build pins: the History-menu ⌘[ / ⌘]
  shortcuts, the toolbar button shapes, and the
  session-cycle feed points (the `MacRadarOutbound` seam,
  named-region / landmark launch) are correct-in-file-only
  until Xcode opens the project.
- O184-2 renderer remainder: apply `transformNormal` at the
  lit/rigged Metal shader call sites once those shaders exist
  (O184-6); the `.let` UDP semantics land with the LocalGrid
  port when 7c1b7849 is mirrored (cycle 185).
- O184-3 the five follow-ups F184-1..F184-5 above.
- O184-4 no XCTest target exists in the macOS project: the
  vectors run as the `vectors.py` R63 Python mirror (the
  established macOS-cycle pattern); an Xcode test target is
  first-Xcode-build work, not this cycle's.
- O184-5 prior open items carried from cycle 183 (first Xcode
  build, world-view wiring, session adapter, live night-sky
  check, PhotoTools placement; base follow-ups F181-B1..B6).
