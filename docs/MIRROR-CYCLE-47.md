# Mirror cycle 47 — macOS leg: F46.2 fix + whole-tree latent-defect audit

## What this cycle did

Fixed the cycle-46 leftover F46.2 (`SunShadow.swift:289` called
`.clamped(to:)` with no definition in that file) and audited the whole
tree for the same latent-defect class — calls to helpers with no
visible definition, the class Python vectors + brace-balance scanners
cannot catch. One further real defect of the same class was found and
fixed in the same chunk (F47.1, below).

## Lock / push notes

- Shared Apple STATE.md: session 406 COMPLETE ~20:26 CST — no macOS
  loop session in flight at leg start; mac-seed working tree clean
  apart from the pre-existing untracked `docs/MIRROR-CYCLE-38.md`,
  `MIRROR-CYCLE-40.md`, `MIRROR-CYCLE-41.md` (left untouched).
- Local HEAD `ab4ea00` was one behind remote `e9cc4c72` (a record
  commit) but its tree `63c80669` already equalled the remote tree,
  so no sync commit was needed: the fix commit's local parent tree
  == remote head tree. Remote head re-read fresh immediately before
  pushing (`e9cc4c72`, unchanged); push gate passed.
- **LANDED on Kaleaon/linkpoint-mac main at remote `e9a88611`**
  (code local `557513c`, tree `6897778e` == remote, parent
  `e9cc4c72`; independent `gh_commit.py` readback: parent, tree, and
  exactly the 2 files modified). No `.mat` files, no pbxproj change
  (no new files).
- Disk: 52 GB free at start and end (BELOW the 55 GB floor; source
  only, no downloads). Apple-side UNVERIFIED-ON-APPLE (no Xcode
  here — O-F46.2-1 below).

## F46.2 — fixed (SunShadow clamped)

`SunShadow.swift:289` calls `.clamped(to: 0...1)` with no
`clamped(to:)` definition in that file. **Type correction to the
cycle-46 record:** the receiver is a **Float**, not a Double —
`macResolveSunShadowSplits` takes `SIMD3<Float>` directions, so
`simd_dot` returns Float, and `pow(da, splitExponent.z)` needs
Float. The fix lands a file-local `private extension Float`
`clamped(to:)` (what :289 needs) **plus** the `private extension
Double` the F46.2 brief specified, so the file is covered for either
type. The :289 line itself is byte-identical (verified by vectors
T14). No behaviour change — the formula is unchanged, only now
compilable.

## Whole-tree audit — verdict: CLEAN after the two fixes

- **`.clamped(to:)` coverage (19/19):** Glow 5 (Float ×3, Int ×2 —
  cycle-46 T12 re-run, still covered), PunctualLight 6 (Float),
  WaterGlint 7 (Double), SunShadow 1 (Float, now covered). Every
  call site resolves to a definition in the SAME file; no call site
  exists outside those four files.
- **Same-name private extensions in different files do NOT clash.**
  The audit first suspected the tree's per-file `Float.clamped`
  (Glow + PunctualLight) was itself a redeclaration — it is not:
  per SE-0169, extensions to a type within one file are a single
  access-control scope, but extensions in separate files are
  separate scopes, so same-name private members in different files
  compile ("if I store the extensions in separate files, it
  compiles without issues" — Swift Forums, SE-0169 thread). The
  cycle-46 reasoning ("invisible here") was incomplete but its
  conclusion was right for the wrong reason; the per-file pattern
  stands, and the third `Float.clamped` in `SunShadow.swift` is
  safe for the same reason.
- **Private-extension members (own-file use only):** `MacMacroRunResult`
  init, `MacVoiceAvailability` init, `uppercasingFirstLetter`,
  `wordText`, `menuItemId`, and the whole camera `init(_ core:)`
  family are used only in their own files. The camera memberwise
  (labelled) inits used cross-file (`CameraPresets.swift`,
  `Director.swift`, `DirectorSessionAdapter.swift`) are the types'
  own memberwise inits, not the private-extension members.
- **File-private free functions + lets (own-file use only):**
  `macHexValue`, `macCoercedScale`, `macClampedHalfFov`,
  `macWaterFogNoClip`, `formatTime`, `formatVec`, `macSmoothstep`,
  `macProjectorHalfFovMaxRad`, `macDiagnosticsSignalHandler` — all
  defined and used in one file each. (`sendManual` looked suspect
  in a naive scan — the `LinkpointApp.swift` call is on
  `DiagnosticsCenter`, a different type, not the private view
  method.)
- **No same-file duplicate extension members** (the SE-0169 clash
  shape): the scan flags any (type, member) defined twice in one
  file — none found.

## F47.1 — fixed in this chunk (duplicate toBase)

`MacCameraState.toBase()` and `MacCameraMode.toBase()` were defined
TWICE: once as `private extension` members in
`CameraSessionAdapter.swift`, once as internal `extension` members
in `DirectorSessionAdapter.swift`. Evidence status: **suspected,
not proven** — no swiftc exists on this VM, and the SE-0169
separate-files rule covers private-vs-private, not
private-vs-internal; whether Xcode errors on the pair (invalid
redeclaration / ambiguous use at the `CameraSessionAdapter.swift`
call sites) is a first-Xcode-build verdict. The fix is
behaviour-identical either way, so it was made, not deferred: the
two private copies are deleted from `CameraSessionAdapter.swift`
(their `init(_ core:)` members stay — they have no twin), and the
single internal definitions in `DirectorSessionAdapter.swift`
stand. Value-equivalence verified field-for-field: the Director
`MacCameraState.toBase()` builds the same `LinkpointBase.CameraState`
via `MacVec3`/`MacQuat`/`MacCameraMode.toBase()` (each itself a
field-identical constructor), and the `MacCameraMode.toBase()`
switches are the same four cases. Both `state.toBase()` call sites
(`CameraSessionAdapter.swift:176`, `DirectorSessionAdapter.swift:185`)
now resolve to the one internal definition.

## Verification

- `hidden_files/cycle47-macos-f462-vectors.py` **71/71** (first run
  69/71 — two harness bugs, sources right in both: a bad regex in a
  T12 detail string, and the T15 member scanner counting
  `self.init(` calls and locals as member declarations; both fixed
  in the script, re-run green). T9 proper Swift balance over all
  84 Swift files; T12 cycle-46 re-run; T13 whole-tree clamped
  coverage 19/19; T14 :289 unchanged + both extensions present;
  T15 duplicate-member scan under the SE-0169 rule (with a
  regression guard that the rule catches the F47.1 shape); T16
  F47.1 removal + value-equivalence; T17 file-private helpers;
  T18 private-extension members; T19 pbxproj untouched, Sources ==
  disk, ids unique.
- Neighbour re-run: `cycle45-macos-glow-vectors.py` **112/112** (the
  cycle-46 suite, unchanged).
- OpenSim: HTTP 404 on http://127.0.0.1:9000/ (grid listening).

## Open (needs real Apple tooling — NOT verified here)

- **O-F46.2-1 — first Xcode build is still the verdict** for the
  whole latent-defect class: no swiftc on this VM, so the F46.2 /
  F47.1 fixes are proven by vectors + language-rule evidence only,
  not by a compile. In particular the F47.1 private-vs-internal
  question (above) can only be settled by Xcode.
- **O-F46.2-2 — XCFramework / Filament view / Simulator login:**
  unchanged from cycle 46 (E-7 piece, first-Xcode-build track).
- Base-seed untouched (U-67 in flight there; Session 2 flag blocks
  base-seed ops pending Joe's plain-words go). iOS tree untouched.
  No MIRROR-STATE.md edit (the coordinator owns it).
