# Mirror cycle 417 (macOS) — CinematicLook core contract

Target: Android `087c87c7` CinematicLook core contract, as
briefed by the mirror coordinator. Remote macOS head at
cycle start: `c57bce81f306673239f8135b916c397fd8271c83`,
tree `4cf1fc1cb677e676f96ac6a608ef497d2a16ba04`; local
mac-seed HEAD tree identical — sync gate passed before
editing. Disk 68 GB free, above the 55 GB floor;
source-only, no downloads.

## Android contract (as briefed)

- `PhotoLookFilter` presets, tuple (exposure, contrast,
  saturation, temperature): NEUTRAL (0, 1, 1, 0),
  GOLDEN_FILM (0.12, 1.08, 1.14, 0.26), NOIR (0.05, 1.32,
  0.04, -0.05), CYBER_NEON (0.08, 1.20, 1.38, -0.18),
  PASTEL_DREAM (0.22, 0.90, 0.86, 0.10), ARCTIC_FROST
  (0.06, 1.06, 0.88, -0.34); labels Neutral / Golden Film
  / Noir B&W / Cyber Neon / Pastel Dream / Arctic Frost.
- `ToneMapperCurve`: NEUTRAL / ACES / FILMIC / LINEAR.
- `StudioBackdropMode`, tuple (isolatesSubject, r, g, b):
  WORLD (false, 0, 0, 0), STUDIO_BLACK (true, .02, .02,
  .03), STUDIO_WHITE (true, .96, .96, .98), CHROMA_GREEN
  (true, .02, .78, .14), SOFT_SLATE (true, .14, .17, .22).
- Defaults: Neutral / Neutral / exposure 0 / contrast 1 /
  saturation 1 / temperature 0 / depth of field off /
  focus 4.0 m / f2.8 / isolate false / WORLD.
- Resolve clamps: exposure ±2.5, contrast 0.4–2,
  saturation 0–2, temperature ±1, focus 0.5–120 m, fStop
  1.4–16, circle of confusion = clamp(2.8/fStop, .18,
  2.2); active thresholds strictly > 0.02 from neutral.

## What landed (macOS, this cycle)

- `Linkpoint/PhotoToolsSettings.swift` (existing file, no
  new Swift file, no pbxproj change), appended pure-Swift
  section: `MacPhotoLookFilter`, `MacToneMapperCurve`,
  `MacStudioBackdropMode` (raw values = Android names,
  labels verbatim), `MacCinematicLookSettings` (Codable,
  Android defaults, `resolved()` combining preset +
  manual controls — exposure/temperature add,
  contrast/saturation multiply — then clamping),
  `MacResolvedCinematicLook` (clamped values, CoC,
  >0.02 active flags), and
  `MacCinematicLookTestVectors.checkAll()` pinning
  defaults, preset tuples/labels, both clamp rails, the
  strict 0.02 threshold, and backdrop isolation.
- Translation: macOS desktop parameters — Settings-window
  pane / menu-bar commands, mouse + keyboard steppers,
  multi-window; not an iOS copy (no touch targets, safe
  areas, or sheets). No SwiftUI/Filament calls in the
  contract itself.

## Verification

- Swift balance via fixed `vectors.py` `swift_balance`,
  imported and called directly on the edited file:
  `([], 0)` — 0 errors.
- No Swift/Xcode toolchain on this VM — Apple proof
  pending, UNVERIFIED-ON-APPLE until an Xcode/Appetize
  run; test vectors are pinned, not executed here.

## Remains (catch-up, not this chunk)

- Live wiring: Settings pane / menu-bar controls bound to
  `MacCinematicLookSettings`, persistence, and feeding the
  resolved values to Filament-on-Metal ColorGrading /
  DepthOfFieldOptions + backdrop isolation in the world
  view. Not claimed here.

Landed on remote mac main as
`bd495b1b4d5022b7104098864604ecb983bc6c14` (parent
`c57bce81`, tree `d101895f421f7fb697ec105b763f0986261be779`
= local tree; head re-read fresh after PATCH). This
record-fill commit follows it.
