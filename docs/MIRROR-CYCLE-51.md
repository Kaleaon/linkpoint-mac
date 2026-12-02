# Mirror cycle 51 — macOS E-5 remainder: emissive-alpha + PASS_GLOW (Dec 1, 2026)

Mirror target: **E-5 REMAINDER — emissive-alpha + PASS_GLOW
(design §6)** — landed on Linkpoint-Android remote main
`8a01681a` (session 258, COMPLETE ~22:25 CST Dec 1, 2026).
This cycle EXTENDS the cycle-45 E-5 glow/bloom base piece
(macOS remote `67c42a239`) with the remainder only; it does
not redo it.

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`b4f9ba393`** (local `0742829`, tree
  `79d6b3881d3f1b0f5b0a4df244ae6959515297a6` == remote, parent
  `dd86d8f59`), message "Mirror cycle 51: E-5 remainder —
  emissive-alpha + PASS_GLOW (macOS shell)".
- This record (`docs/MIRROR-CYCLE-51.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45
  and 50.
- Lock: shared Apple STATE.md session 414 carries a
  completion line (~22:57 CST) — no loop session in flight.
  Shared STATE.md NOT edited (this file is the record, per
  the brief).
- Remote head re-read fresh at cycle start: mac `dd86d8f59`
  (tree `0806a8a2d7c2d3acc1499c4c5766cfe9c23e61ac` == local
  HEAD tree — no sync commit needed; the chain starts on the
  current remote head). Android reference verified: remote
  `8a01681ab2b94b49b7f7e65dba4e638a50569fe3`, tree
  `f87607bb7f22a66b1f3e06ee0c36c7e451b5c97f` == local
  `b86dac8` tree — the local reference is tree-identical to
  the remote landing.

## What landed (5 files)

- `Linkpoint/Glow.swift` (+~60) — the three pure resolvers:
  `macIsGlowFace(isAlpha:glowOn:glow:)` (`!isAlpha &&
  glowOn && glow > 0`, `llvovolume.cpp:6940–6950`),
  `macGlowAlphaByte(glow:)` (the `(S32)` truncation —
  0.5 encodes as 127, not 128; `llface.cpp:2143`),
  `macCanRenderAsMaskGlowLeg(glow:)` (`glow == 0`,
  `llface.cpp:1192–1194`). The file header's stale
  "NOT line-verified" paragraph is now the pinned
  TYPE_EMISSIVE-alpha → image-alpha formula (legacy
  `emissiveF.glsl:36`, PBR `pbrglowF.glsl:57–61/:65–66`,
  alpha faces second-drawn `lldrawpoolalpha.cpp:832–846`,
  tonemap passes alpha through; `MAP_EMISSIVE` OR-ing at
  `llvovolume.cpp:6127–6137`).
- `Linkpoint/LitMaterial.swift` (new, +~230) — the lit
  routing + lit-instance key: `MacAlphaMode` (`.opaque` /
  `.mask` / `.blend`), `MacLitVariant` (`.unlit` / `.opaque` /
  `.masked`), `macLitVariant(fullbright:glow:blend:faceAlpha:
  alphaMode:)` (fullbright always UNLIT; MASK + glow UNLIT,
  MASK without glow MASKED; BLEND always UNLIT; OPAQUE only
  when not blended and face alpha ≥ 0.99 — and a glowing
  opaque face STAYS opaque, the both-passes shape),
  `macGlowEmissiveAdditive(faceColor:glow:)` (`c.rgb *
  uGlow`), `MacLitFaceParameters` + `macLitInstanceKey(_:)`
  (the trunk's `faceLit` key field-for-field in order, with
  the TE glow FIRST — the MAP_EMISSIVE batching analogue).
  No Filament import, no engine calls: the cache lives in
  the world view, which calls `macLitInstanceKey` exactly
  where the trunk calls `faceLit`. The masked sibling gets
  no `uGlow` parameter and no lit key on the glow leg.
- `docs/GLOW-BLOOM-MACOS.md` (§1 pins updated, D-GLOW-12
  refinement pointer, new §11 remainder: D-GLOW-13/14/15,
  O-GLOW-7).
- `Linkpoint.xcodeproj/project.pbxproj` (+4) — the new file,
  fresh ids `8F` (build file) / `90` (file ref).
- `README.md` (+~20) — the cycle-51 entry.

## Verification

- **E-5 remainder vectors —
  `hidden_files/cycle51-macos-glow-remainder-vectors.py` in
  the Apple goal: 114/114, exit 0.**
  Coverage: the three resolvers (formulas + numerics, incl.
  the 0.5 → 127 truncation); the lit-variant truth table
  (13 cases); the `uGlow` additive numerics; the instance
  key (golden exact string, glow/roughness/texture re-key,
  identical params share a key); the traps (no glTF MASK
  glow-draw guess, no TYPE_EMISSIVE-as-PBR-emissive wiring,
  no Filament import, no engine calls, mac-seed diff is
  only this cycle's files, base-seed untouched); the pbxproj
  (ids 8F/90, disk == project, 88 Swift files); the Swift
  balance with the proper scanner (strings / interpolation /
  comments + `#if`/`#endif`); the spec + README + record
  entries; OpenSim liveness probe (HTTP 404 = grid
  listening). First run 112/114 — both failures were
  HARNESS bugs, sources right: the golden-key field count
  (21 segments, 4 transforms × 5 fields = 37 pipe-fields,
  not 22) and the new-id count (the file-ref id `90` also
  appears in the build-file line's `fileRef`, so 3
  occurrences, not 2); both fixed in the script, re-run
  ALL PASS.
- **Neighbours, no drift** — cycle-45 macOS E-5 vectors
  **112/112** (the script now carries the cycle-46 T12
  `clamped(to:)` guard, hence 112 not 109); cycle-50 macOS
  U-51 vectors **123/124**, the one failure being
  "P:max id now 8E" — a stale premise, since THIS cycle
  added ids 8F/90; frozen evidence left as-is.
- **OpenSim leg** — `http://127.0.0.1:9000/` answers HTTP 404
  (grid listening).
- No Xcode compile here — Apple proof pending (O-GLOW-1,
  unchanged). No live-socket MockGrid tests (excluded per
  the brief). No live session leg (the shell has no live
  `ViewerSession` yet).
- **Disk:** 52 GB free (BELOW the 55 GB floor; no downloads —
  API + local reads + source-only work).

## Findings

- **F51.1 — Android reference verified by tree hash.**
  The brief named the local reference at `b86dac8`; the
  remote landing is `8a01681a`. Both trees are identical
  (`f87607bb…`), so the local files ARE the landed
  remainder — no divergence, no re-read of the remote
  blobs needed.
- **F51.2 — No sync commit needed.** Local HEAD tree ==
  remote head tree (`0806a8a2…`), so the new commit chains
  directly on the current remote head `dd86d8f59`. The
  local shas differ from the remote shas (API-push
  recreation, same as cycles 44–50) but the trees match.
- **F51.3 — D-GLOW-12 refined, not deleted.** Cycle 45's
  "TE glow is NOT a PBR emissive term" still holds for the
  viewer's deferred PBR path, but the Filament forward route
  expresses the both-passes shape as a `uGlow` emissive
  additive on the LIT material. The spec keeps the original
  pin and adds the refinement pointer (§11, D-GLOW-13/14)
  rather than rewriting frozen text.
- **F51.4 — U-67 still IN PROGRESS in base** (remote head
  `f251ca87`, unchanged) — no base write, no claim, no
  suite run; base-seed untouched per the brief.

## Still open

- First Xcode build, Simulator/device login, renderer
  remainder (Filament world view replacing ConnectedView —
  the world-view chunk owns the `.mat` text with the `uGlow`
  parameter + the `emissive += c.rgb * uGlow` line, and the
  `Materials` cache that calls `macLitInstanceKey`);
  O-SD-1/O-SD-2; O-MS-1/O-MS-2; Vercel ingest function
  deploy (bug-reporting delivery); O-GLOW-1–O-GLOW-7;
  U-67 IN PROGRESS (main session); cycle 52 next
  (coordinator's).
