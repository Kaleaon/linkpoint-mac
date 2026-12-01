# Filament 1.81.0 — macOS renderer target pin (mirror cycle 36)

**Date:** 2026-12-01 ~14:00–14:20 CST
**Target:** Filament 1.81 upgrade, LANDED on Linkpoint-Android main
(`2199047a1` pin + `3a8a7df74` Scene.remove + `75933f79c` cubemap
adaptation, 11:50–11:54 CST; toolchain follow-ons through `ae773152`,
13:44 CST). Android is the reference; this doc is the macOS pin.
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** SPEC + VERIFICATION RECORD — no code pin exists in
mac-seed to bump (the Dec 1 all-versions sweep found no Filament
pin anywhere outside Android), so this doc IS the pin. No Swift
file invented to hold it (D-FIL81-4).

## Pinned version

- **Filament 1.81.0** is the macOS renderer target version. The
  previous target was never pinned on macOS (the "1.53.4" strings in
  this tree are descriptive — see Provenance below — not pins).
- The Android pin lives in `gradle/libs.versions.toml`
  (`2199047a1`, parent `59985b70`); macOS has no equivalent file
  yet — the pin is recorded here until the Metal backend lands,
  when it moves into the backend's dependency declaration
  (O-FIL81-7).

## What Android landed (verified from the run report + API)

- Pin 1.53.4 → 1.81.0; all 13 `.filamat` recompiled with matc
  1.81.0 (`--platform mobile --api opengl --feature-level 1`),
  **ZERO `.mat` source changes**; `matinfo` confirms material
  **Version 81**, feature level 1. 16 files in `2199047a1` (13
  `.filamat` + README + `docs/android-kotlin-README.md` +
  `libs.versions.toml`).
- `Scene.removeEntity` → `Scene.remove`, 9 call sites
  (`3a8a7df74`): EnvironmentRenderer ×3, WorldRenderer ×3,
  Terrain ×2, Particles ×1. `addEntity` unchanged;
  `removeEntities(int[])` also exists.
- The cubemap **FaceOffsets `setImage` overload does NOT exist
  in 1.81's APIGEN Java bindings** — the scope report's
  assumption was wrong. `75933f79c` returns `buildTexture` to
  per-face uploads (zoffset = face, depth 1), safe on 1.81
  because the APIGEN JNI takes the buffer size from the NIO
  buffer and does no size math. `DynamicCubemap.faceOffsets` /
  `levelBuffer` remain in core, tested, uncalled.
- Verify-at-compile items, resolved on Android: (1) `setImage` —
  the 1.81 Java `Texture` exposes exactly three overloads,
  `(Engine, int, PixelBufferDescriptor)`,
  `(Engine, int, int, int, int, PixelBufferDescriptor)`, and the
  9-arg `(Engine, int, int, int, int, int, int, int,
  PixelBufferDescriptor)`; every call site matches one. (2)
  `Engine.create` — `create()` / `create(Backend)` /
  `create(Object)` all present, unchanged. (3)
  `destroySwapChain` — signature unchanged; the 1.81 behaviour
  change (releases the ANativeWindow, waits for the driver
  thread) stands, called from `surfaceDestroyed` / `destroy()`
  on the main thread.
- Also noted, not a break: the 3-arg
  `Texture.PixelBufferDescriptor(Buffer, Format, Type)`
  constructor is **deprecated** in 1.81 (5 call sites) — still
  compiles; migrating is optional follow-up hygiene.
- JNI double-shift bug **GONE at 1.79/1.81** (APIGEN rewrote
  the JNI layer — buffer size from the NIO buffer, no JNI-side
  size math; present verbatim 1.53.4 → 1.77.0).
- Toolchain fallout (same upgrade): Kotlin 2.1.21 → 2.4.0
  (Filament 1.81's POM drags stdlib 2.4.0), AGP 8.6.0 → 9.5.3,
  Gradle 8.14.3 → 9.9.3, compileSdk 35 → 37. kotlinc 2.4.21,
  jvm-target 17, against the real 1.81.0 AAR `classes.jar`:
  **0 errors** on the pushed tree (76 files).
- Version 53 vs 81: a 1.53.4 runtime **rejects** v81 blobs
  ("matc and runtime versions must match").

## Material-version rule (macOS)

- When the Metal backend lands, **all `.mat` sources are
  compiled with matc 1.81.0 (material Version 81)**. Zero
  `.mat` source changes are expected on a direct jump — Android
  proved it across all 13 sources.
- Compiled binaries are **not interchangeable** with 1.53.4
  builds: a 1.53.4 runtime rejects v81 blobs. Do not ship
  mixed-version `.filamat` sets; a 1.81 runtime's behaviour
  with v53 blobs is unpinned — do not rely on it.
- The macOS matc invocation is **UNPINNED** (O-FIL81-5):
  Android used `--platform mobile --api opengl
  --feature-level 1`, which does not transfer. The macOS Metal
  invocation is pinned from the Filament 1.81.0 macOS matc at
  backend landing. The shared include
  `materials/include/atmosphere.glsl` is unaffected (matc does
  not expand `//!include` — true on 1.53.4 too).

## Corrected API-break list, macOS native C++ reading

- **Scene.remove.** The rename (`removeEntity` → `remove`) is
  binding-level (Java/APIGEN). The macOS light code already
  speaks name-agnostically: `FilamentLights.swift:300-303`
  documents the destroy order as "scene remove,
  `LightManager.destroy`, `Engine.destroyEntity`,
  `EntityManager.destroy` — the Android `destroyLightEntity`
  order". No rename is needed in the macOS spec. The exact C++
  spelling in the 1.81 headers is pinned at first Xcode build
  (O-FIL81-1) — do not assume it from the Java rename.
- **FaceOffsets.** No equivalent needed on macOS. The native
  C++ cubemap upload is per-face with zoffset = face, depth 1
  — the same pattern Android returned to in `75933f79c`.
  FaceOffsets was a Java-binding convenience for
  `nSetImageCubemap`; the C++ API never had the JNI
  double-shift bug to dodge. macOS uses per-face uploads from
  day one (D-FIL81-3).
- **PixelBufferDescriptor 3-arg deprecation.** Java-binding-only;
  N/A on native C++.
- **Engine.create.** No `Engine` exists in the shell yet. The
  expected call at backend landing is
  `Engine::create(Backend::METAL)`, confirmed against the 1.81
  C++ headers at first build (O-FIL81-2).
- **destroySwapChain.** No swap chain exists in the shell. The
  1.81 behaviour (release the native surface + wait for the
  driver thread) must be honoured in the macOS teardown path —
  which is window/view teardown (NSWindow close), not Android's
  `surfaceDestroyed`. Whether the wait belongs on the main
  thread, and what the macOS equivalent of the ANativeWindow
  release is (CAMetalLayer drawable teardown), is open
  (O-FIL81-3).
- **setImage overloads.** No texture uploads exist in the shell.
  The native C++ overloads are pinned from the 1.81 headers at
  first build (O-FIL81-4); the Android Java three-overload list
  above does not transfer verbatim.

## JNI double-shift bug: does not apply (verified this cycle)

Grep of the mac-seed Swift tree, this cycle:

- Zero `JNI` / `nSetImage` / `setImage` / `Texture.Builder` /
  `removeEntity` calls. The only "engine" hits are the voice
  engine, the macro engine, and doc comments.
- No Filament engine exists in the shell yet
  (`FilamentLights.swift:19-20` says so explicitly). No
  Filament / Metal view exists (no `MTKView`, no
  `CAMetalLayer`); `TextureEviction.swift:488` records "the
  Filament world view is not wired in this build, so the cache
  is empty until the first upload".
- The only texture-upload references are doc comments pointing
  at Android's `GpuTextures` (`TextureEviction.swift:353`,
  "`GpuTextures.get`'s upload path").

The bug class (JNI-side size math in `nSetImage3D` halving a
mip-level upload) cannot occur on the native C++/Metal path:
there is no JNI layer, and buffer sizes come from the caller's
own descriptors. The 1.81 APIGEN rewrite that eliminated it
upstream is therefore a non-event for macOS — recorded here so
no future cycle re-audits it.

## macOS parameters (translation, not copy)

- **Multi-window desktop UI.** The Filament view will live in a
  resizable `WindowGroup` / `NSWindow`, not a single
  full-screen view. `destroySwapChain` teardown is per-window
  close (O-FIL81-3), and a second window must not tear down a
  shared engine's swap chain.
- **Mouse + keyboard input.** No touch. The Filament view's
  input surface is pointer + key events; no gesture recogniser
  work transfers from iOS.
- **Menu bar.** The app menu owns quit/about; renderer
  teardown must also run on menu Quit, not only window close.
- **Entitlements / sandbox.** No Metal-specific entitlement
  identified; the App Sandbox + Hardened Runtime settings are
  pinned at first build (O-FIL81-6). Do not invent one.

## Provenance: the "1.53.4" strings (deliberately left)

Eight pre-existing references, all descriptive — they record what
a survey was captured against, not a version pin. None was
touched by this cycle (verified by the vectors script). The new
record in this cycle (this doc, the cycle note, the README
paragraph) also mentions 1.53.4, as the version being upgraded
FROM; those mentions are upgrade-record context, not pins, and
the vectors script enforces that no pin-pattern exists anywhere
in the tree.

- `Linkpoint/FilamentLights.swift:339` — "Filament 1.53.4 has
  no `setCastShadows`" (spot-shadow snap behaviour).
- `Linkpoint/SpotShadow.swift:54` — same `setCastShadows` note.
- `Linkpoint/WaterFog.swift:93,383` — "Filament 1.53.4 is not
  pinned" (textured-spot water-fog term).
- `docs/SPOT-SHADOWS-MACOS.md:114` — `setCastShadows` note.
- `docs/WATER-FOG-MACOS.md:199,414` — "1.53.4 is unpinned".
- `docs/MIRROR-CYCLE-32.md:163` — cycle-32 record.

NOTE on the first two: the `setCastShadows` claim itself is a
1.53.4-era API statement. Whether 1.81's `LightManager`
gained a `setCastShadows` (which would let a shadow-slot flip
cross-fade instead of snapping) is UNPINNED — check the 1.81
headers at first build (O-FIL81-8). The sentence stays as
written until then; it is provenance, not a pin.

## Decisions

- **D-FIL81-1** — Filament **1.81.0** is the macOS renderer
  target version, pinned by this doc.
- **D-FIL81-2** — Material rule: recompile all `.mat` sources
  with matc 1.81.0 (Version 81), zero source changes expected;
  no mixed-version `.filamat` sets shipped.
- **D-FIL81-3** — Cubemap uploads are per-face (zoffset =
  face, depth 1) from day one; no FaceOffsets equivalent.
- **D-FIL81-4** — No code pin invented: the piece is spec +
  verification until the Metal backend lands.
- **D-FIL81-5** — The eight pre-existing "1.53.4" strings stay as
  provenance; none is a pin and none was edited.

## Open items

- **O-FIL81-1** — Exact C++ spelling of the scene-remove call
  in the 1.81 headers (`Scene::remove` vs
  `Scene::removeEntity`): pin at first Xcode build.
- **O-FIL81-2** — `Engine::create(Backend::METAL)` spelling:
  confirm against the 1.81 C++ headers at first build.
- **O-FIL81-3** — `destroySwapChain` on macOS: per-window
  teardown ordering, main-thread wait, CAMetalLayer drawable
  teardown equivalent; also menu-Quit path.
- **O-FIL81-4** — Native C++ `setImage` overload list: pin
  from the 1.81 headers at first build.
- **O-FIL81-5** — macOS matc invocation for the Metal backend:
  pin from the Filament 1.81.0 macOS matc at backend landing.
- **O-FIL81-6** — App Sandbox + Hardened Runtime settings for
  the Metal backend: pin at first build; no Metal-specific
  entitlement identified.
- **O-FIL81-7** — Move the 1.81.0 pin from this doc into the
  backend's dependency declaration when the Metal backend
  lands.
- **O-FIL81-8** — Does 1.81's `LightManager` gain
  `setCastShadows`? If yes, the shadow-slot snap
  (`FilamentLights.swift:339`) can become a cross-fade; check
  the 1.81 headers at first build.

## Excluded

- The entity-vs-instance segfault fix (`4a80bc16`, Android
  11:41 CST) — Android-JNI-only per the Dec 1 cross-repo
  audit; no sibling needs it.
- React-Linkpoint's bump (`0bb92e0b3`, Joe approved 12:24 CST)
  — web companion, not a mirror platform.
- The toolchain fallout (Kotlin 2.4.0 / AGP 9.5.3 / Gradle
  9.9.3 / compileSdk 37) is Android-build-system-only; the
  macOS Xcode toolchain is unaffected.

## Verification

Vectors `cycle36-macos-filament-vectors.py` — see
`docs/MIRROR-CYCLE-36.md` for the run. Checks: the 1.81.0 pin
in this doc; the eight pre-existing "1.53.4" references are exactly the
known descriptive set; zero JNI / `setImage` / `removeEntity`
calls in Swift; no `Engine` / Metal view in the shell;
pbxproj Sources == Swift files on disk (68 == 68, ids
unique); OpenSim HTTP 404 leg. Apple-side status
UNVERIFIED-ON-APPLE (no Xcode here — O-FIL81-1/2/4/8 are
first-Xcode-build pins).
