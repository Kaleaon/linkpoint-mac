# Mirror cycle 78 — macOS leg

**Cycle:** 78 · **Date:** 2026-12-02 · **Leg:** macOS (Kaleaon/linkpoint-mac)
**Code commit:** `22064cb21fe48ceb4bf59577e2cd8eb258ea0146`

## Target

World HUD accessibility + input focus, landed on Linkpoint-Android
remote main as Merge PR #17:

- **Android merge:** `8c719052f149677711630e220100df564eb7bd59` (2026-12-02T22:05:34Z = 16:05:34 CST)
- **Merge tree:** `7fb6c65f9733f61c5c3a12bb5ad592c03d9c6102`
- **Branch commit:** `06b3d3e9032bb99af829a000a48a6d91159e1581` ("fix(a11y,input): add accessible WorldSurfaceView, single-pointer HUD/world controls, and viewport-scoped key handling")

PR #17 is a **7-file** change (correction F78.1 — the brief listed 4):

| Android file | Blob SHA |
|---|---|
| `input/WorldInput.kt` | `1d19549a7ec5ef554c65e7877b96d4a39728cbba` |
| `ui/ControlsSettingsScreen.kt` | `94ebc2f4ec3e46bbee3996590eaf4f6ee4d9d186` |
| `ui/WorldScreen.kt` | `e1eb176c1928fe1116aa53013aeb97b0eb7dd3f6` |
| `world/HudRenderer.kt` | `447d8905a3d5ed03d70762fbe972ca5dd087fd9d` |
| `world/WorldRenderer.kt` | `a1ccf7cdae361120202948fb9d0204e2cb7bcc67` |
| `world/WorldSurfaceView.kt` (NEW) | `b5bdfc4dc6c3a5fd70594f0fcc607ffe40c5fa47` |
| `input/WorldInputTest.kt` | `60db5de9d324038c4b34941d3a4f50468ff1a05e` |

Parity target: the Android leg's spec `mirror78-android-spec.md` (S1–S18 / V1–V18 / T1–T13).
macOS parity spec: `docs/WORLD-INPUT-A11Y-MACOS.md`.

## Remote heads at leg start (~16:30 CST)

- base `f251ca87` (U-67 still in flight, NOT landed; base-seed read-only)
- Android `8c719052` (target; live head has since moved to `2a87598e` — PR #10's merge, which does not compile: duplicate `names`/`requestedNames` in ViewerSession.kt:596-599)
- pc `cfbe72b3` · Apple `0e5a297a` · mac `3f27c4e3` · linux `e8d25eaf`

## What landed

Three new Swift files in `Linkpoint/` (pbxproj ids F0/F1/F2 — build file, file ref, group child, Sources phase):

- **`MacWorldAccessibility.swift`** (F0) — accessible world surface: virtual-node ids (HUD `2^60 | localId`, scene `2^61 | localId`), hit-priority compare, 750 ms node cache, HUD/scene node builders (48 pt floor, ≤20 scene nodes, ≤64 m), HUD layout limits (scale 0.4–1.9, step 0.15, pan ±1.5), `MacWorldSurfaceView` (single accessible element, VoiceOver button children, 500 ms / 24 pt tap rule).
- **`MacWorldInputFocus.swift`** (F1) — viewport-scoped key handling: `macWorldKeyDecision` (capture first, Command chords pass, bare Tab never consumed, then gates), `MacWorldInputFocusController` (`viewportFocused` defaults false, held keys cleared on every losing edge), pointer split (HUD rect owns, else world captures), step inputs (350 ms nudge, 0.28 rad turn, 1.4 m zoom).
- **`MacWorldInputSettings.swift`** (F2) — Controls settings: trunk `InputConfig` defaults/ranges verbatim, per-account file store, Settings CONTROLS pane (row-level switches, sliders with value text, ≥48 pt controls, Reset to defaults, honest footer naming the strafe gap and the Tab rule).

Wiring: `LinkpointApp.swift` — `worldInputStore` + per-account `setAccount` on login + Settings CONTROLS tab after Game Controller.
Spec: `docs/WORLD-INPUT-A11Y-MACOS.md` (Android surface table with file:line pins at the merge, findings F78.1–F78.16, open items O78.1–O78.8).

## Verification

- Vectors: `cycle74-macos-vectors.py` (Apple goal hidden_files, contents rewritten for cycle 78; fixed name kept) — plain run: **103 passed, 0 failed, 6 pending** (the 6 are --landed-only checks, pending by design) · --landed run: **107 passed, 0 failed, 2 pending** (the 2 are by-design pends: R2.10 and R4.7 defer to R6 / R4.8–R4.9 in --landed mode).
- Vectors run 1 caught a real bug before the push: the HUD node builder projected prim corners at ±scale/4 (corner offsets ±0.5 applied to half-extents) instead of the trunk's ±scale/2 — fixed in `MacWorldAccessibility.swift` (`cornerOffsets` −0.5/0.5 → −1.0/1.0) and in the Python mirror; the scene builder already used ±1.
- Swift balance scanner over all 151 Swift files: pass.
- OpenSim probe `http://127.0.0.1:9000/`: HTTP 404 (grid listening).
- **No Xcode compile here — Apple proof pending.** No live-socket MockGrid tests; no live login leg.

## Findings (from docs/WORLD-INPUT-A11Y-MACOS.md)

- F78.1 brief correction: 7 files, not 4. F78.2 trunk head `2a87598e` does not compile.
- F78.3–F78.6 deliberate divergences: one 48 pt floor (T1); collision-free ids (T2); `viewportFocused` defaults false (T7); bare Tab never consumed (T13).
- F78.7 strafe gap (T3) — recorded, not hidden. F78.8 HUD-hide affordance required (T4). F78.13 quick-menu has no macOS action yet. F78.14 live region + scrim are world-view requirements, not landed.
- F78-B1 base follow-up recorded, NOT claimed (no base work for this target; renderer chunk consumes existing `session.scene` / `knownName` / `touchObject`).

## Still open (O78.1–O78.8)

World-view UI (on-screen controls, 360 scrim, live region), the rebind capture dialog, the quick-menu action, the strafe binding, Xcode compile + Apple proof, a live login leg, and the base follow-up F78-B1 (U-67's owner).
