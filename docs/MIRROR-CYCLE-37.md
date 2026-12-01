# Mirror cycle 37 — macOS: script dialogs + E-4 glint/underwater remainder

**Date:** 2026-12-01 ~14:33–15:15 CST
**Target:** (1) script dialogs, LANDED in Kaleaon/Linkpoint-Android
remote main `da6e1b062`; (2) E-4 remainder (PBR glint +
`gUnderWaterProgram` variant), LANDED in Linkpoint-Android
remote main `95f6a0fc` (sessions 249/250). Cycle 32 already
mirrored the E-4 water-fog half on macOS; this cycle is the
glint + underwater-variant remainder only.
**Core:** none — both targets live in the Android trunk, not
base commonMain. base-seed NOT touched (U-67 in flight).
NO WORK-QUEUE claim.
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — see below. Remote sha: `de3a45d3` (parent
`fbcbbedc`, tree `f5faa2fd` == local; ref PATCHed, head +
tree re-verified after).

## Lock

No macOS loop session in flight at cycle start (shared
Apple STATE.md: last session 391 complete 14:35 CST — a
verification session, not a mac-tree writer; the mac tree
was CLEAN). Shared Apple STATE.md NOT edited (the iOS
subagent owns it; avoids an append race); this note +
`docs/SCRIPT-DIALOGS-MACOS.md` + `docs/WATER-GLINT-MACOS.md`
are the macOS cycle record. Disk 53 GB free at start and
end (BELOW the 55 GB floor; source-only work, no downloads).

## F37.1 — the trunk's script-dialog numbers are WRONG (main finding)

The trunk's `Wire.kt` (`da6e1b062`) says ScriptDialog Low
430 / ScriptDialogReply Low 431 "per message_template.msg".
The authoritative master template
(`secondlife/master-message-template`, version 2.0, fetched
Dec 1, 2026) says ScriptDialog Low 190, ScriptDialogReply
Low 191; Low 430 is LargeGenericMessage and Low 431 is
ObjectBypassModUpdate. The trunk's decode would never fire
on a real dialog packet and its reply would go out as an
ObjectBypassModUpdate; its ScriptDialogTest passes only
because the FakeSim encodes with the same wrong numbers.
linkpoint-base already has the right numbers
(`Wire.kt:126-127`), so the macOS shell rides the base and
never re-states the numbers in Swift. The trunk landing
needs a fix commit (O-SCR-3, coordinator's) — and any
platform that copied 430/431 needs the same fix. Full
proof in `docs/SCRIPT-DIALOGS-MACOS.md` §1.

## What landed

- `Linkpoint/ScriptDialog.swift` (new, framework-free) —
  the shell dialog model: `!!llTextBox!!` marker,
  254-byte UTF-8 reply cap, 25-cap, text-box index /
  visible-buttons, byte-count + sendable + answerable
  helpers.
- `Linkpoint/ScriptDialogSessionAdapter.swift` (new) —
  `MacScriptDialogAdapter` over base `ViewerSession.offers`
  (1 s poll, script dialogs only, cap 25 at presentation,
  oldest first); button answers via base
  `respondToScriptDialog`, dismiss via base `declineOffer`;
  text-box answers validated and reported `.blockedOnBase`
  (O-SCR-1: no base text-reply entry point yet — no
  ChatFromViewer substitution).
- `Linkpoint/ScriptDialogView.swift` (new) —
  `ScriptDialogSheetView`: session-window sheet, wire-order
  button grid, text field + byte count + Submit for text
  boxes (disabled with the reason until O-SCR-1 lands),
  Ignore dismisses silently; Return submits, Escape
  dismisses.
- `Linkpoint/WaterGlint.swift` (new, framework-free) —
  the `WaterGlint.kt` resolver 1:1 (×2 bind, [0, 1] clamp,
  probe lod, specular scale, flattened normal, GGX
  `pbrPunctualSpec` with the 8/255 floor) + `macCubemapLevels`.
- `Linkpoint/WaterUnderwater.swift` (new, framework-free) —
  the underwater variant: seven uniforms as one params
  value + builder, per-fragment colour reference
  (eye-below branch), `MacWaterUnderwaterMaterials` swap
  holder (swaps only on eye crossing, at the sync cadence).
- `Linkpoint/LinkpointApp.swift` — the dialog adapter as
  app-level `@StateObject`, passed to `SessionView`.
- `Linkpoint/SessionView.swift` — the adapter param, the
  `.sheet` (driven by `adapter.current`, dismissal =
  Ignore), Log Out resets the adapter.
- `Linkpoint.xcodeproj/project.pbxproj` — the five new
  files in BuildFile / FileReference / group / Sources
  (ids ...73–...7C; highest prior ...72).
- `docs/SCRIPT-DIALOGS-MACOS.md` (new) — parity spec: the
  190/191 proof, base pins, decisions D-SCR-1–5, open
  items O-SCR-1–4.
- `docs/WATER-GLINT-MACOS.md` (new) — parity spec: the
  glint resolver, the `water.mat` glint block pinned
  verbatim, the full 90-line `underwater.mat` pinned
  verbatim, decisions D-GLINT-1–2 / D-UW-1–2, open items
  O-GLINT-1–3.
- `docs/MIRROR-CYCLE-37.md` (new) — this note.
- `README.md` — cycle-37 paragraph in the Status section.

## Verification

Vectors `cycle37-macos-scriptdialogs-glint-vectors.py`
(in the Apple goal's `hidden_files/test-vectors/`) —
**PASS** (counts in the script output): template numbers
190/191 vs trunk 430/431; base pins at exact lines;
Swift dialog rules transliterated against the trunk's
`ScriptDialogTest` vectors (marker, 254-byte cap incl.
multi-byte, cap 25); glint goldens transliterated
against the trunk's `WaterGlintTest` values (roughness,
levels, probe lod, specular overhead/horizon, zero light,
punctual normal, GGX 1942.8094 / 0.039789 / angled,
floor equality); underwater colour reference + swap
rule; `.mat` pin texts verbatim in the spec doc; pbxproj
Sources == Swift files on disk (73 == 73, ids unique, no
dangling); local OpenSim answering on
`http://127.0.0.1:9000/` (HTTP 404 = grid listening).
No Xcode compile here; no live leg — Joe-gated.

## Pending

- O-SCR-1: base `respondToScriptDialogText(offer:text:)`
  owed (U-68 candidate) — text-box wire path on macOS.
- O-SCR-3: trunk fix for 430/431 → 190/191
  (coordinator's; affects Android first).
- O-SCR-2 / O-GLINT-2: first Xcode build pins (base
  export spellings, `.mat` build, swap call spelling).
  Apple-side status UNVERIFIED-ON-APPLE.
- O-GLINT-1: `.mat` sources land with the world view.
- O-SCR-4 / O-GLINT-3: live legs, Joe-gated.
- U-67 still in flight in base; no base work this cycle.
