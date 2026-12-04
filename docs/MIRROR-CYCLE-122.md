# Mirror cycle 122 — macOS — O1 layout-model core (+ cycle-121 follow-up landing)

Cycle 122, 2026-12-03 ~23:40–2026-12-04 ~00:10 CST. Two pieces in
this leg, in order: (1) the cycle-121 follow-up (asset-upload
LinkpointApp wiring + parity doc + vectors), then (2) the O1
layout-model core mirror.

## 1. Cycle-121 follow-up — LANDED

State on arrival: 4 Swift files modified
(`LinkpointApp.swift`, `MacAssetUploadSessionAdapter.swift`,
`SessionView.swift`, `ViewerMode.swift`) + `docs/MIRROR-CYCLE-121.md`
modified + `docs/ASSET-UPLOAD-MACOS.md` untracked — pending an AK
harness run to green. Local HEAD `68794f1` (tree `1196dfc4…` ==
remote `ceaab259`'s tree).

- **Harness refs restored.** The AK harness
  (`cycle74-macos-vectors.py`, Part AK) reads `/tmp/c80-ref/android`
  + `/tmp/c81-ref/android`, which the tmpfs clear had wiped. Restored
  the three files it needs from the API at their pinned commits
  (small source-text reads, not downloads): `Palettes.kt` +
  `LayoutPacks.kt` at Android `9caf359c`,
  `MapRadarLogoAccessibilityTest.kt` at `ccfab4bf`. (Note for the
  next leg: a plain `python3 cycle74-macos-vectors.py` run only
  executes Parts A–J — the file is concatenated scripts, each ending
  in `sys.exit`; the AK slice must be executed by range, as this leg
  did via an inline driver.)
- **Harness bug found + fixed.** The AK slice ran 117/9 — all 9
  failures were AK4e, and all 9 were the same harness bug, not a
  pbxproj gap: the count pattern `f"000001{_seq}"` (`00000111B`, 9
  chars) never occurs — the real claim suffix is the last 8 hex
  digits (`0000011B`). The two full-ID conjuncts passed and the
  correct pattern occurs exactly 5 times per file (build-file key,
  build-file fileRef, file-reference, children list, sources list).
  Fixed one character in the harness (`000001` → `00000`, line
  13762; the correct form already exists at line 7538). Re-ran:
  **AK slice 126/0 GREEN**. The two stale I9i/J7b failures in the
  plain A–J run are the same class of stale live-max pin (the
  pbxproj has grown past `...102` since cycle 91; K7b is the current
  live-max pin per the file's own comments) — not this cycle's, not
  touched.
- **Push.** Committed exactly the 6 paths (the 4 Swift files +
  `docs/MIRROR-CYCLE-121.md` + `docs/ASSET-UPLOAD-MACOS.md`; the 7
  pre-existing untracked `docs/MIRROR-CYCLE-*.md` files — 38/40/41/
  49/65/68/79 — NOT included) as local `498d0ec3`, onto remote
  `ceaab259` (re-read fresh immediately before pushing; remote tree
  `1196dfc4…` == local parent tree). API push verified tree
  `9857ed2c…` == local tree; ref PATCH 200. Remote main is now
  **`e668efe3e8dcb8ee0c28abeb991265229accea34`** (parent `ceaab259`,
  tree `9857ed2c…`, read back via API). The stranded cycle-88 record
  commit `c40ef47` was NOT touched and its recovery was NOT
  attempted (needs Joe's go-ahead).
- **Lock:** the shared Apple STATE.md's last marker is mirror cycle
  119 iOS, complete 21:25 CST Dec 3 — no loop session in flight.
  STATE.md was NOT edited by this leg (the iOS leg owns it).

## 2. O1 layout-model core — LANDED

Target: O1 (Windows `6347fa00`, committed 21:29:44 CST Dec 3,
parent `859993c1`) — the pure-Kotlin dock / panel-registry /
per-pack geometry model (`PcLayoutModel.kt` +933,
`SelfTest.kt` +241, vectors V-O1-1..V-O1-13). Authority is remote
`6347fa00`; refs fetched from the API and verified byte-identical
(`PcLayoutModel.kt` blob `6d3daf15…`, `SelfTest.kt` blob
`a299461d…`; the Contents API omits `content` for the 1.18 MB
SelfTest file, so it came via the git-blob endpoint). The local
pc-seed tree has since moved on (HEAD `2a4d10c`, cycle-121 Windows
bridge half); the O1 files were last touched by `c755625` only.
The Android leg's O1 spec (`MIRROR-C122-ANDROID-SPEC.md`, spec-only
— the Android loop is stood down on s287) was read as the
cross-platform reference.

- `Linkpoint/LayoutModel.swift` (new, 1,138 lines) — `MacLayoutModel`
  (pure Swift, no SwiftUI/AppKit/session imports): the 32-entry
  registry (21 coded design screens incl. `world_3d` 1010 + 11
  codeless bridge extras), the 6-pack geometry table (numbers
  verbatim), all panel operations (open/close/minimise/unminimise/
  move/float/dock/pack-switch/Zen), `panelRect` + `unionArea` (x-slab
  sweep, `Int64`) + `unobstructedFraction`, the narrow rule (720
  breakpoint, 240 world floor, 24 cascade), `validate`, and the
  byte-identical persistence schema (`layout.pack.<key>.panel.<id>.*`,
  slot raw values `TOP`…`BASE`). macOS translations D122-O1-1..6
  (pack domain: orbital/compact resolve to polished for layout;
  points are the unit; one layout state per window; system menu bar
  unmodelled; shell owns the persistence store; mouse + keyboard
  input) are recorded in the file header and in the parity spec.
- `docs/O1-LAYOUT-MODEL-MACOS.md` (new) — parity spec: decisions
  D122-O1-1..6, the base/Windows surface table, the V-O1-1..13
  vectors with goldens, findings F122-1..6, open items O-O1-1..5.
- `docs/MIRROR-CYCLE-122.md` (this record).
- pbxproj claim `...124` for `LayoutModel.swift` (exactly 5
  mentions; `...125` still free; Sources 195 == Swift files on disk).
- README Status entry (O1 landing).

## 3. Verification (actually run)

- **Part AL vectors: 126/0 GREEN** — appended to
  `cycle74-macos-vectors.py` as a new trailing script section
  (trunk pins against the `c122-macos` refs, Python mirrors of the
  V-O1 goldens — 0.558, 0.690, 904, 320/240, clamp values,
  round-trip equality, Zen byte-identity — Swift surface pins,
  balance + pbxproj pins, OpenSim leg). Run by range like the AK
  slice (the file's plain run stops after Parts A–J).
- **Swift balance check** (the vectors file's proper scanner, run
  standalone over `LayoutModel.swift`): braces/parens/brackets all
  0 — OK.
- **pbxproj referential validation:** `...124` exactly 5 mentions,
  `...125` free, Sources count 195 == Swift files on disk 195.
- **OpenSim leg:** grid answering HTTP 404 on 127.0.0.1:9000.
- **No Xcode compile — Apple proof pending.** No live leg claimed.
- **Disk:** 53 GB free — BELOW the 55 GB floor (source-only, no
  downloads; already reported once — do not re-report).

## 4. Push

- Parent: local `498d0ec3` (the cycle-121 follow-up, remote
  `e668efe3`, tree `9857ed2c…` == local parent tree — re-read fresh
  immediately before pushing).
- O1 code commit: local `8d880ee5c3f4217858c228f9d11da7de87817be8`,
  remote **`7b8ddee7237e2dd2f54ab44596b814c443257af7`** (parent
  `e668efe3`, tree `e9c7f7c2…` == local tree, read back via API).
  This fill commit records the remote sha (same pattern as cycle
  121).
- O-O1-2 (view wiring) and O-O1-4 (first Xcode build) are the next
  chunks; the model is not wired to any view this cycle.

## Open items

- O-O1-1: distinct orbital/compact layout geometry — design call.
- O-O1-2: view wiring — `LayoutView` / app-level layout store /
  menu entries, per-window state holder.
- O-O1-3 (G-O1-2): the 0.85 budget vs 0.558 measured default is
  Joe/design's call. No vector may pass 0.85 by shrinking chrome.
- O-O1-4: first Xcode build, Simulator/device login, renderer
  remainder — Apple proof pending.
- O-O1-5: §5.2 geometry values (except the lcars rail/gap standards
  contract) are reasoned defaults awaiting Joe's eye (O2 visual
  proof).
- macOS cycle-88 record `c40ef47` still stranded locally, recovery
  conditional on Joe's go-ahead.
