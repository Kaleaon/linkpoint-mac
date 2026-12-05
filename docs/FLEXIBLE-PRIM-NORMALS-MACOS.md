# Flexible-prim normals — macOS parity spec (mirror cycle 178)

- **Target:** Android PR #21, merge `81ff505b` ("Fix geometry and
  rendering parity gaps", Aurora Viewer comparison, v2.0.0.95,
  CI #76 + Publish #95 SUCCESS), commits `e278af37` +
  `7b8b9b7e`. Read read-only via `gh.py` (the local Android
  tree does not contain `81ff505b`).
- **macOS chunk (one bounded piece):** the geometry rules
  translated to macOS parameters — the flexi normal recompute
  as a pure Swift function, plus the doc-comment alignment and
  the verified-already record for the halves with no macOS
  shell surface. No GLES shaders copied (Android/OpenGL-specific;
  macOS is Metal). No Xcode compile here — Apple proof pending.
- **Pinned by vectors R60** (fixed `vectors.py` in the Apple
  goal's `hidden_files`; the parallel cycle-178 iOS leg owns
  R60i in the same file).

## Decisions

- **D178-1 — the recompute is a pure function.**
  `MacFlexiblePrimNormals.recomputeNormals(positions:indices:oldNormals:)`
  mirrors the trunk's recompute block in
  `DynamicPrimEffects.kt` (+37/−1, `e278af37`) verbatim: after a
  flexi deform bends a face's positions, per-vertex normals are
  recomputed from the deformed triangles — area-weighted face
  normals (cross product of the two deformed edges) accumulated
  per vertex, then normalised — instead of reusing the
  undeformed normals.
- **D178-2 — degenerate triangles fall back to the old normal.**
  A vertex whose accumulated length is <= 1e-12 keeps its old
  normal, normalised (length coerced to >= 1e-12); a missing old
  normal defaults to (0, 0, 1). Same threshold, same defaults
  as the trunk.
- **D178-3 — out-of-range indices are skipped, not clamped.**
  A triangle with any index outside `0..<vertexCount` contributes
  nothing (the trunk's `ia in 0 until n` guard, verbatim); its
  vertices fall back per D178-2.
- **D178-4 — the deform itself is base-owned.** The shell pins
  only the recompute rule, as the consumer the future flexi
  deform will call. The deform lives in linkpoint-base
  (`DynamicPrimEffects.kt`); the macOS shell consumes base
  meshes and has no deform of its own yet —
  `MacWaterPrimRender` still takes the water level from the
  undeformed mesh "until the flexi deform lands".
- **D178-5 — circle2 is "alternating".** `MacWaterPrimParams`
  doc comment updated to match `Objects.kt` (+1/−1,
  `e278af37`): "0x10 line, 0x20 circle, 0x30 alternating
  circle2". No behaviour change — the params struct already
  carried `radiusOffset` / `skew` / `shearX` / `shearY`.
- **D178-6 — PrimVolume path construction is base-owned.**
  The circle2 alternation, radiusOffset, skew/shear, cut-sphere
  end caps, and stricter `closedRing` (`PrimVolume.kt` +21/−10)
  all live in `PrimVolume.build`, which the shell does not
  re-implement (see F178-1). The shell's only path-rule surface,
  `MacWaterPrimRender.isUntorturedBox`, already requires exact
  defaults — line path, `radiusOffset == 0`, `skew == 0`,
  `taperX/Y == 0`, `twist == 0` — so PR #21 changes nothing
  there (V178-6).
- **D178-7 — inverse-transpose normals: verified-already.**
  The GLES shader half (`GlesShaderLibrary.kt` +18/−5) is not
  ported — there is no shader source in the macOS shell (no
  `.metal` files, no `mat3(uModel)` normal transform anywhere;
  the Filament world view has not landed). The shell already
  implements the rule where it has normals: the water
  decision's "scaled normal" is the face normal transformed by
  the inverse-transpose of the prim's (diagonal) scale, then
  normalised (`MacWaterPrimRender.swift`, format §4).
- **D178-8 — skinning/rig: base-owned, rule recorded.**
  The `AvatarRig.kt` unknown-joint fix (retain the joint's
  inverse-bind transform under the pelvis instead of collapsing
  to `PelvisWorld * BindShape`) applies to
  `MeshSkinner.palette`, which has no shell equivalent — the
  shell has no skinning runtime (`MacMeshAssetDiagnostics`
  only inspects `inverseBind` determinants). The rule is
  recorded here (O178-3) for when a shell skinner lands.

## Vectors

- **V178-1 — bent quad:** recomputed normals differ from the
  input normals and every recomputed normal is unit length
  (the trunk's `ViewerParityTest` flex assertions).
- **V178-2 — degenerate fallback:** a collinear triangle
  recomputes to the old normal, normalised.
- **V178-3 — out-of-range indices:** a triangle naming a
  missing vertex contributes nothing; its vertices fall back
  to their old normals.
- **V178-4 — water surface still passes:** a bent flat quad's
  recomputed normals keep z > 0.5, so the water surface rule
  (`MacWaterPrim.isSurfaceFace`) still reads correctly on a
  flexed water-marked prim (s460 audit compatibility).
- **V178-5 — source pins:** the Swift file carries the
  `recomputeNormals` signature, the `1e-12` threshold, and the
  `81ff505b` / `e278af37` / `DynamicPrimEffects` anchors.
- **V178-6 — doc comment:** `MacWaterPrim.swift` says
  "alternating circle2"; `isUntorturedBox` still pins exact
  defaults (line path, radiusOffset/skew/taper/twist zero).
- **V178-7 — pbxproj + balance:** new file ids `...134`
  (build-file twice, file-ref thrice; max before this leg was
  `...133`, MacRenderBackend; next claim stays `0x135`); Swift
  balance clean on both touched Swift files.
- **V178-8 — spec/record/README pins:** this spec carries
  D178-1..8, V178-1..8, F178-1..4, O178-1..3; the cycle record
  carries the target, lock, and `c40ef47` note; the README
  carries the cycle-178 status line.

## Findings

- **F178-1 — no `PrimVolume.build` in the shell.** The real
  mesh comes from the base (`WATER-PRIMS-MACOS.md`: "the shell
  never re-implements the [PrimVolume port]"). The PR #21
  geometry rules therefore land in base, not here; this leg
  lands only the shell-side rule (the flexi recompute) and the
  doc alignment.
- **F178-2 — no shader source in the shell.** No `.metal`
  files; no `mat3` / `inverseTranspose` / `transpose(` in any
  Swift file. The GLES normal-transform half has no macOS
  counterpart to land.
- **F178-3 — no skinning runtime in the shell.** No
  `MeshSkinner` / `palette` / `AvatarRig`; `AnimConstraints`
  is the .anim joint-constraint solver, not a skinner.
- **F178-4 — `isUntorturedBox` already pins the PR #21
  `closedRing` factors.** It requires `pathCurve == 0x10`,
  `radiusOffset == 0`, `skew == 0`, `taperX == 0`,
  `taperY == 0`, `twist == 0`, `twistBegin == 0`,
  `revolutions == 1` — every factor PR #21 added to the
  closed-ring test, at exact defaults.

## Open items

- **O178-1 — Apple proof pending.** No Xcode compile on this
  VM; the first Xcode build of the new file is the next loop
  session's proof (same standing item as every macOS leg).
- **O178-2 — flexi deform consumer.** Wire
  `recomputeNormals` into the shell flexi deform (or the
  base-deformed-mesh path) when the deform lands, so flexed
  water-marked prims get deformed normals in the render
  decision instead of the undeformed level.
- **O178-3 — shell skinner.** When the shell gains a
  `MeshSkinner.palette` equivalent, apply the PR #21
  unknown-joint rule: unknown/custom joints fall back to the
  pelvis while retaining their inverse-bind transform
  (`mul4(inverseBind[j], bindShape)` then `mul4(pelvis, …)`),
  so their vertices stay in the authored bind pose.
