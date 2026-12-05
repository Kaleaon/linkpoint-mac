# Mirror cycle 181 — macOS leg: aurora / god rays (Android c6c98df0)

- **Target:** Android commit `c6c98df0240e3a160b5a2f161b986698dfb8363a`
  ("feat(graphics): add atmospheric aurora and god rays",
  landed 13:40:47 CST Dec 5, 2026; parent `b9b7629c`, remote
  head of Kaleaon/Linkpoint-Android at cycle start) — 1 commit,
  55 files, +?/−? read from the compare `b9b7629c...c6c98df0`
  re-verified read-only this cycle (ahead_by 1, behind_by 0)
  plus full-file reads of the aurora files at `c6c98df0` via
  the contents API (blob SHAs recomputed from the returned
  content where pinned in the spec).
- **Result: LANDED** (shell surface + parity spec; the renderer
  remainder — a live world view driving the solver per frame —
  is honestly deferred, O85-1).
- **Date:** 2026-12-05 ~14:46–15:15 CST.
- **STATE.md:** NOT edited — the shared Apple STATE.md's last
  marker is Session 670 COMPLETE ~14:38 CST (clear at cycle
  start), but per the brief the macOS leg records the cycle
  here instead (append race with the Apple loop). Base-seed
  untouched (read-only grep only; U-67 in flight, Session 2
  flag — no WORK-QUEUE claim). The stranded macOS cycle-88
  record commit `c40ef47` was NOT pushed (needs Joe's go-ahead
  on the flagged fetch; not re-asked, not re-reported as new).
  No Xcode compile — Apple proof pending.

## Files landed

- `Linkpoint/AuroraAtmosphere.swift` (new) —
  `MacAuroraRenderSettings` (8 fields, trunk defaults,
  `normalized()` clamps) + `MacAuroraEnvInput` (exactly the 11
  `EnvSample` fields the solver reads) +
  `MacAuroraAtmosphereFrame` (20 fields) +
  `MacAuroraAtmosphere.evaluate` (line-for-line port of
  `AuroraAtmosphere.evaluate`: basis, screen projection,
  god-ray envelope + colours, aurora visibility + phase, fog,
  bloom, exposure) + `MacAuroraFogOptions` (the trunk's
  `syncAuroraFog` mapping + quantised signature gate) +
  `MacAuroraBloom` (the trunk's `syncGlow` ×0.65 scaling).
- `Linkpoint/AuroraPass.swift` (new) — `MacAuroraPassBackend`
  protocol (create/visible/uniforms/destroy for the dome + the
  quad) + `MacAuroraPass` state machine (mirrors
  `updateAurora`'s > 0.005 visibility gates and per-frame
  uniform pushes; `isAuroraSkyActive` / `isGodRaysActive`) +
  `MacAuroraMaterialContract` (uniform names, dome icosphere(2)
  / priority 1, quad geometry / priority 7 / water-layer mask).
- `Linkpoint/AuroraSettings.swift` (new) —
  `MacAuroraSettingsStore` (UserDefaults JSON, key
  `linkpoint.auroraSettings`; force-preview held in memory
  only, stripped before persisting) + `AuroraSettingsView`
  (Settings AURORA pane: god rays + intensity, sky aurora +
  intensity, force-preview toggle, fog density 0–2×, bloom
  0–1.5× disabled while glow is off, progressive load-in with
  the honest not-enforced note, reset to trunk defaults).
- `Linkpoint/LinkpointApp.swift` — app-level
  `auroraSettingsStore` + Settings "Aurora" tab (after Glow;
  `glowOn` passed from the glow store).
- `Linkpoint.xcodeproj/project.pbxproj` — three files
  registered, ids `...00000136` (AuroraAtmosphere),
  `...00000137` (AuroraPass), `...00000138`
  (AuroraSettings); live max was `...00000135`.
- `README.md` — cycle-181 status line.
- `docs/AURORA-GOD-RAYS-MACOS.md` (new) — parity spec
  (surface table §1 with file:line pins, settings §2, solver
  rules R181-1..10 §3, pass spec §4, both `.mat` sources
  verbatim §5, vectors V181-1..6 §6, decisions D181-1..10 §7,
  findings F181-1..8 §8, base follow-ups F181-B1..B6 §9, open
  items O181-1..6 §10, FIRST XCODE BUILD banner).
- `docs/MIRROR-CYCLE-181.md` (this file) — cycle record.

## Trunk source (re-read from the compare, not briefed)

- `core/.../env/AuroraAtmosphere.kt` (new, 260 lines):
  `AuroraRenderSettings` (8 fields, defaults godRays 0.65 /
  skyAurora 0.55 / fog ×1.0 / bloom 0.55 / progressive on,
  force-preview session-only), `AuroraAtmosphereFrame` (20
  fields), `AuroraAtmosphere.evaluate` (basis + screen
  projection + god-ray envelope + aurora curve + fog + bloom),
  constants emerald (0.14, 0.92, 0.60) / violet (0.56, 0.24,
  0.90) / moon tint (0.68, 0.80, 1.00).
- `aurora_sky.mat` (new, 53 lines) / `god_rays.mat` (new, 54
  lines): unlit additive, device vertex domain; dome curtains
  (two waves, shimmer, band mask 0.06–0.28 / 0.55–0.96) and
  radial shafts (3 angular harmonics, exp decay, core glow,
  vertical mask), both gated at strength ≤ 0.005.
- `EnvironmentRenderer.kt` (+127): `auroraSkyMi` /
  `godRaysMi` (nullable filamat), `buildAuroraSky`
  (icosphere(2), priority 1), `buildGodRays` (fullscreen
  quad, priority 7, water-layer mask), `updateAurora` (gates
  + uniform pushes), destroy half.
- `Materials.kt` (+6): `auroraSky` / `godRays` via
  `MobileMaterialCompiler.loadOrCompile`.
- `WorldRenderer.kt` (+389/−116): `auroraSettings` var,
  per-frame `evaluate` (:1198) + `updateAurora` (:1209) +
  `syncAuroraFog` (:1211), `syncGlow` aurora half (:3235),
  `syncAuroraFog` (:3262, quantised signature + FogOptions).
- `WorldRenderEngine.kt` (+2): `auroraSettings` interface var.
- `ViewerHost.kt` (+102/−2): `auroraSettings` flow + eight
  setters (force-preview NOT persisted).
- `Prefs.kt` (+44): seven aurora keys (+ hover-height keys,
  carried — F181-4).
- `GraphicsSettingsSection.kt` (+64): LIGHTING "Aurora
  Atmosphere & Shaders" + progressive row.
- `PhototoolsDrawer.kt` (+56): "Atmosphere & Aurora" chip +
  four sliders.
- `GlesEnvironmentPasses.kt` (+194/−47) /
  `GlesWorldRenderer.kt` (+669/−138): the GLES backend
  consumes the same frame (recorded, not mirrored — macOS
  has no GLES backend).
- Tests: `AuroraAtmosphereTest.kt` (new, 162 lines, 3 tests)
  → vectors V181-1..3.
- Kitchen sink (carried, §8/F181-1): adaptive-optimization
  pipeline + spatial index (`SpatialOctree`,
  `SharedRenderResourcePool`, `SharedTextureStreamer`,
  `AdaptiveFrameGovernor`, `BackgroundFramePrepWorker`,
  `PriorityTextureLoadQueue`, `GlesPostBloomPass`) plus
  `TeleportModalSheet` rework and the SceneStore /
  AvatarRenderer / GpuTextures / etc. hunks. The stray
  `screenshot_1_b14490be.png` was NOT copied.

## Base read (read-only — base-seed HEAD c7a163f2)

- No `AuroraAtmosphere`, no `AuroraRenderSettings`, no
  `aurora` anywhere in `src/commonMain` — the solver lives in
  Android's app `core/` module, not in linkpoint-base. The
  base landing is follow-up F181-B1; the macOS Swift port is
  the interim single-shell mirror until it lands. The shell
  half landed here does not depend on base except through the
  adapter (F181-B2/B3/B4), which is first-build work.

## Verification (actually run)

- Swift scanner balance on all 4 touched Swift files:
  `AuroraAtmosphere.swift`, `AuroraPass.swift`,
  `AuroraSettings.swift`, `LinkpointApp.swift` — all balanced
  (braces/parens/brackets, strings and comments stripped).
  One real bug caught by the check: a missing close-paren in
  `MacAuroraFogOptions.signature`'s return expression, fixed
  before commit (the trunk's `(((e×31+d)×31+f)×31 + …` shape
  re-verified against `WorldRenderer.kt:3262+`).
- pbxproj referential validation: build files, 0 unresolved
  fileRefs; Sources entries, 0 missing build files; new ids
  `...00000136` / `...00000137` / `...00000138` present in all
  four places each (build file, file reference, group
  children, Sources phase).
- OpenSim answering check: `http://127.0.0.1:9000/` →
  HTTP 404 (up; 404 is its no-route answer).
- Remote head re-read immediately before pushing: see push
  section below. Post-push API readback: head, parent, tree
  verified (shas filled below after the push).
- NOT run (no Xcode here): no compile, no first Xcode build,
  no live night-sky check (vectors V181-4..6 are first-build
  vectors), no live settings round-trip (O181-3).
- `vectors.py` NOT extended this cycle (shared file, append
  race with the parallel iOS leg — see F181-8 in the spec
  doc); the verification above is what ran.
- Disk 59 GB free at end (above the 55 GB floor; no
  downloads this cycle).

## Push shas (verified by API readback)

- Code: local `c5c6f1c` → remote
  `7826ff608b605b48ddad172d1297fda0634f6877`, parent exactly
  `074715d965f17a56310f33b2342282681f8cae22`, tree
  `85cb52b13702d4376379bb36400ef75fdad5ca50` == local
  (7 files; remote head re-verified after the ref PATCH).
- Record: local `0856b5a` → remote
  `c153d470938c3064f42b5ff40e45713799dae1dc`, tree
  `174981550b2350955b1f40f153dd4000d16c91a8` == local
  (this file).

## Open (carried)

- O181-1 first Xcode build (banner: EnvSample / CameraPose
  export spellings); O181-2 world-view wiring (per-frame
  drive + `.mat` compile on Metal); O181-3 session adapter;
  O181-4 `vectors.py` section; O181-5 live night-sky check;
  O181-6 PhotoTools placement revisit. Base follow-ups
  F181-B1..B6 in the spec doc. Next mirror target (coordinator's
  call): the c6c98df0 adaptive-optimization pipeline
  (F181-1), or the next newest landing.
