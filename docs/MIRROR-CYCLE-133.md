# Mirror cycle 133 — macOS record

Target: slerp .anim rotation interpolation fix (Android
`8b9d7f38`, "fix(core): slerp .anim rotation interpolation instead
of nlerp", parent `9ef900e7`, tree `ee81b8c8`, committed
2026-12-04T13:54:23Z = 07:54:23 CST).

## Landed

- `Linkpoint/MacSlerpQuat.swift` (new) — `MacSlerpQuat.slerp` /
  `nlerp` / `sampleRotation` / `blendRotations` over `MacQuat`,
  trunk-verbatim (see `docs/SLERP-ANIM-MACOS.md` §2). Seam only:
  macOS has no local `.anim` player yet; the base owns playback.
  Remote blob `43a5c8677c08fd0653294a85cfac973cdf77aba6`.
- `docs/SLERP-ANIM-MACOS.md` (new) — parity spec, decisions
  D-SLERP-1–4, open items O-SLERP-1–4.
- `Linkpoint.xcodeproj/project.pbxproj` — new file entries with
  fresh ids `…12A` (build `…000100010000012A`, ref
  `…000300030000012A`); F132.1 repair: `MacRefractionToneMapping.swift`
  (cycle-132 addition, on disk but missing from the project)
  added with fresh ids `…129`.
- `README.md` — Status paragraph for cycle 133.

Push: local `edb8d77` → remote `6811a589da0efbc6c537ba6283efc65821b3e319`
(tree `48a004d3f0e3c4e70b046d976fe2e42b3845ab66` == local tree,
parent `67fbfce8` re-read fresh in a separate gate step before
pushing — no push race, nothing reverted). This record commit
fills in the code push sha; its own remote sha is in the
tracking entry for this leg.

## Verification

`cycle133-macos-slerp-vectors.py` (Apple goal hidden_files):
T1–T7 trunk-test translations, T8 sampleRotation edges, T9 blend
edges, T10 source pins, T11 pbxproj, T12 Swift balance, T13
OpenSim HTTP 404 leg, T14 trunk blob pins — 41/41 PASS, 0 failed
(first run; 3 initial failures were harness bugs, all in the
script, sources right in each: T11c compared Sources build-file
ids against file-ref ids, T11d counted repeated-by-design id
references as duplicates, T12's scanner lost strings inside
\(...) interpolation — all fixed in the script, re-run green).
No Xcode compile here — Apple proof pending (O-SLERP-1).

## Findings

- F132.1 (repair, found by this leg): `MacRefractionToneMapping.swift`
  was missing from the pbxproj — 199 Swift file references vs
  200 Swift files on disk, the only missing file (verified by
  `comm` diff of disk vs project paths). It is a standalone
  contract enum with no call sites yet, so no build failed
  today; the file would simply never have compiled into the
  app. Fixed in this push.
- Base note (read-only): base `KeyframeMotion` already has
  `slerp` + hybrid `nlerp`; `sampleRotation` uses the hybrid.
  Base does not carry the trunk's exact pre-fix defect — the
  base loop decides whether to switch (O-SLERP-3).
- `MacDirectorSampler.nlerp` deliberately untouched (Director
  path sampler, not the `.anim` path).

## Open

- O-SLERP-1: first Xcode build. O-SLERP-2: live `.anim` leg
  (needs a local player). O-SLERP-3: base `sampleRotation`
  hybrid-vs-pure-slerp. O-SLERP-4: trunk-vs-base framing of the
  viewer's interpolation past 90°.
