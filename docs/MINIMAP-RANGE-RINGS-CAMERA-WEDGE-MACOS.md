# Minimap range rings + camera wedge — macOS parity spec (mirror cycle 141)

Target: pc `be19cf5b` "Modernization pass 2" (local twin
`c257520` in `~/workspace/linkpoint-repos-work/pc-seed`; 13
files, +1169/−40, a 7-feature bundle). **This leg mirrors ONLY
the minimap range rings + camera wedge slice named fourth**
(`app/src/main/kotlin/app/linkpoint/pc/Minimap.kt`, +83 lines
in that file) — O7-a slice 1 landed in cycle 138, chat
modernisation in cycle 139, inventory favourites + filter tabs
in cycle 140, and adaptive quality, font scaling, and O4 panels
are queued for later cycles and are NOT folded in here (see
"NOT landed" below).

Sources: the SL voice/chat ranges as Firestorm's minimap rings
draw them (whisper 10 m, say 20 m, shout 100 m — cycle 146
corrected Shout 96 → 100 from the Firestorm source, see O141-4);
the pc's `SelfTest.runPass2Checks` minimap vectors (V-P2, in
`SelfTest.kt`).

## Findings

- F141.1 — The pc slice adds, in `Minimap.kt`:
  `MinimapRangeRing` (label + rangeMetres);
  `MINIMAP_RANGE_RINGS` (Whisper 10.0, Chat 20.0, Shout 96.0
  as-shipped in cycle 141 — corrected to 100.0 in cycle 146,
  see O141-4);
  `minimapRingRadiusPx` (`range * (sizePx / spanMetres)`);
  `visibleRangeRings` (radius ≤ sizePx / 2 — a ring larger
  than the span is not drawn, never clipped into a lie);
  `cameraBearingDegrees` (bearing = −yaw, normalised to
  [0, 360)); `minimapBearingPoint` (centre + r·sin, centre −
  r·cos, north-up); `cameraWedgePoints` (centre + two edge
  points at ±30° around the bearing, default half-angle 30°);
  a `cameraYawProvider: (() -> Float?)?` on `MinimapPanel`
  (wired in `Main.kt` to `View3DPanel.camera.yaw` — the wedge
  is simply not drawn when the provider is null, never
  invented); a `showRangeRings` toggle (default true) with a
  `RINGS` toggle button; drawing (rings white alpha 110,
  labels at (centre + 3, centre − r + 11); wedge yellow alpha
  70, radius centre × 0.55). The Shout value 96.0 is
  as-shipped in cycle 141: the SL wiki documents shout as
  100 m, and 96 appears nowhere else in the pc tree (no
  corroborating constant) — the 96-vs-100 question was open,
  see O141-4. The macOS leg mirrored 96 as-shipped and did
  NOT silently change it to 100. Cycle 146 RESOLVED it from
  the Firestorm source (O141-4): Shout is 100 — the shell
  now ships 100.0.
- F141.2 — The pc's SelfTest vectors for the slice (V-P2):
  radius scales with span (20 m at span 128, size 300 =
  46.875 px); shout hidden at CLOSE/MEDIUM spans, all three
  visible at FAR; bearing is −yaw (0 = north, −90° yaw =
  east 90°); the wedge has centre + two edge points and the
  east edge point is right of centre.
- F141.3 — The mac shell already has the minimap model the
  slice hangs off: `MinimapGeometry.point` uses the same
  north-up scale (`mapSize / spanMeters`), the same edge
  circle (radius = mapSize / 2), and the same bearing
  convention (`atan2(dx, dy)`, clockwise from north) — the
  ring/wedge math is the same scale and the same north, so
  the translation is arithmetic, not a re-derivation.
- F141.4 — The mac shell has NO 3D view yet (no
  `View3DPanel`, no orbit camera) and no camera-yaw source:
  `bodyYawRadians` exists in base but its compass convention
  is unverified (G-U79-12), and the adapter's D-U79-5 gate
  held the wedge to M3 for exactly that reason. The pc's
  wedge takes its yaw from the orbit camera, not the avatar
  body — so the mac translation is the provider seam with
  nil until the 3D view lands, NOT a body-yaw substitution.
- F141.5 — The mac minimap draws on a resizable desktop
  canvas in points (the pc's fixed 300×300 px strip); the
  canvas keeps its aspect and the geometry uses the smaller
  dimension (`mapSize`), so the ring radius and wedge radius
  are computed from `mapSize`, never from the window size.
- F141.6 — No base surface is involved: rings + wedge are
  pure shell-side geometry over the shell's zoom span. The
  chat ranges are SL-published constants, not a base claim.
  Base-seed untouched this cycle (U-67 in flight; the
  Windows-loop Session 2 flag blocks base-seed ops).

## Decisions

- D141-1 — The ring table is verbatim from the pc slice:
  Whisper 10.0, Chat 20.0, Shout 96.0 as-shipped in cycle
  141 — corrected to Shout 100.0 in cycle 146 (O141-4
  resolved from the Firestorm source). No range is
  re-decided on macOS beyond that source correction.
- D141-2 — The ring radius, visibility rule, bearing, bearing
  point, and wedge polygon are the pc's formulas verbatim,
  in points: `radius = range * (mapSize / spanMetres)`;
  visible when `radius <= mapSize / 2`; bearing = −yaw
  normalised to [0, 360); bearing point
  (centre.x + r·sin, centre.y − r·cos); wedge = centre + two
  edge points at ±30° (default half-angle).
- D141-3 — The wedge radius is 55% of the half-size (the
  pc's `centre * 0.55`, where the pc's centre is size / 2) —
  on macOS `mapSize / 2 * 0.55`.
- D141-4 — Colours match the pc's alphas: rings white at
  110/255, wedge yellow at 70/255; the ring label sits just
  inside the ring's top at the pc's (centre + 3,
  centre − r + 11), in points. The label is a word ("Whisper"
  / "Chat" / "Shout"), never colour alone (U-74 F347.5).
- D141-5 — The RINGS control is a SwiftUI `Toggle` beside
  the zoom picker (the macOS translation of the pc's
  `JToggleButton` "RINGS") — keyboard-operable, default ON,
  disabled while disconnected like the zoom picker. The
  adapter owns the state (`showRangeRings` + setter); the
  view reads it on every draw, so no feed re-derive is
  needed on toggle.
- D141-6 — The camera-yaw provider is a `(() -> Double?)?`
  seam on the adapter (`cameraYawProvider`), nil by default;
  `cameraBearing` derives from it and is nil while the
  provider is nil. The view draws the wedge only when
  `cameraBearing` is non-nil. No body-yaw fallback: the
  avatar's `bodyYawRadians` convention is unverified and the
  pc's source is the orbit camera, so substituting it would
  be inventing a heading.
- D141-7 — D-U79-5 retires halfway: the wedge geometry +
  drawing land now; the live wedge still waits on the 3D
  view wiring the provider (O141-1). The self arrow stays
  M3 — no arrow is drawn. The adapter and view header
  comments say so; the old "no FOV wedge" line is replaced,
  not silently dropped.
- D141-8 — The rings draw under the markers (after the edge
  circle, before the waypoint bearing line), the wedge under
  the markers too — the same layer order as the pc (rings,
  then wedge, then the waypoint line, then markers).

## Vectors (V-RING-1..8)

- V-RING-1 — Ring radius scales with span: 20 m at span 128,
  size 300 = 46.875 pt; 100 m at span 64, size 300 = 468.75 pt
  (larger than the half-size, so not visible). (Cycle 146:
  Shout 96 → 100, golden 450 → 468.75.)
- V-RING-2 — Visible rings by zoom: CLOSE (64 m) shows
  Whisper + Chat; MEDIUM (128 m) shows Whisper + Chat;
  FAR (256 m) shows all three. (Whisper 10 m at CLOSE:
  10·(300/64) = 46.875 ≤ 150; Shout 100 m at MEDIUM:
  100·(300/128) = 234.375 > 150, hidden; at FAR:
  100·(300/256) = 117.1875 ≤ 150, shown.)
- V-RING-3 — Bearing is −yaw: yaw 0 → 0° (north); yaw −90°
  → 90° (east); yaw +180° → 180° (south); yaw −270° →
  270° (west). Normalised to [0, 360) — never negative,
  never 360.
- V-RING-4 — Bearing point: bearing 0° at radius 80 from
  centre 150 → (150, 70) (due north, above centre);
  bearing 90° → (230, 150) (due east, right of centre).
- V-RING-5 — Wedge polygon: centre + two edge points at
  ±30° around the bearing; at bearing 90°, radius 80, the
  +30° edge point is right of centre and the −30° edge
  point is right of centre too (both east-ish, straddling
  east); the wedge has exactly 3 points, the first is the
  centre.
- V-RING-6 — Adapter: `showRangeRings` defaults true and
  the setter flips it; `cameraBearing` is nil with no
  provider and equals −yaw (normalised) once a provider
  is set.
- V-RING-7 — View: the RINGS toggle binds the adapter state;
  the draw path strokes a ring per visible ring and fills
  the wedge only when `cameraBearing` is non-nil (balance
  scan + view pins).
- V-RING-8 — Scope guard: no other be19cf5b slice leaked in
  (no adaptive quality, font scaling, O4 panels, chat
  modernisation, inventory favourites, or O7-a slice 1
  identifiers in the touched files).

## Open items

- O141-1 — Live wedge: the 3D view does not exist yet on
  macOS, so `cameraYawProvider` stays nil and no wedge is
  drawn in a live session until the 3D view lands and wires
  it to the orbit camera's yaw (the pc's `Main.kt` wiring).
  The wedge's first live appearance is a 3D-view-cycle
  item, not this cycle's to claim.
- O141-2 — No Xcode compile on this VM — Apple proof
  pending, as for every Apple leg.
- O141-3 — No live session yet — no live ring/wedge
  observation in a connected session is claimed.
- O141-4 — Shout range 96 m vs 100 m — RESOLVED in mirror
  cycle 146 (Dec 4, 2026, `docs/MIRROR-CYCLE-146.md`):
  the source says 100. Firestorm
  `indra/newview/lfsimfeaturehandler.cpp` (blob
  `79c93ef5db1bd2c7a6dd9a1aec96e7b7625fea09`): the
  constructor defaults `mShoutRange(100)` (:40), the
  SimulatorFeatures read falls back to 100
  (`extras.has("shout-range") ? … : 100`, :106), and the
  no-OpenSim reset is 100 (:265); `indra/newview/llnetmap.cpp`
  (blob `7aebc317d727bf0fc713501370d3294b2dc2063d`) draws the
  minimap Shout ring at `shoutRange()` (:894, colour
  `MapShoutRingColor`), and its commented-out hardcoded
  predecessor was `drawRing(100.0, …)` (:891). The official
  viewer carries no hardcoded value at all: it reads
  `ChatShoutRange` from the simulator's RegionInfo5 message
  (`indra/newview/llregioninfomodel.cpp`, blob
  `c15a5559aa48cfe08cb41ebfb0a5088dc40b7200`, :179-197) —
  server-provided per region, default 100 on the SL grid.
  No viewer source anywhere says 96; the pc's 96 had no
  source. The macOS shell now ships Shout 100.0
  (`Minimap.swift:290`). Note the nuance: Firestorm reads
  the value live from sim features (a region may override
  it); this shell has no sim-features seam yet, so the
  constant is Firestorm's default 100 — a live-value seam
  is a follow-up, not this cycle's scope.

## NOT landed (queued for later cycles — NOT folded in)

- O7-a slice 1 (cycle 138 — already landed, not re-done
  here), chat modernisation (cycle 139), inventory
  favourites + filter tabs (cycle 140), adaptive quality
  (slice 5), whole-UI font scaling (slice 6), O4 panel
  migrations + PANELS launcher (slice 7). This leg mirrors
  ONLY the minimap range rings + camera wedge slice.
