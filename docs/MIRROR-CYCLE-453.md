# Mirror cycle 453 (macOS) — XmlSupport XXE consolidation

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base untouched
(U-67). No Xcode on this VM — Apple proof pending,
UNVERIFIED-ON-APPLE.

## Target

Android PR #90 (merge `f089254e`, commit `90d3ee76`, 7 files
+341/-172): five hand-rolled XXE-hardened DOM parsers (LLSD,
Login grid-info, XML-RPC, ColladaToGltfConverter,
MeshUploadEncoder) consolidated into internal `XmlSupport` —
disallow-doctype-decl + external-general/parameter-entities
false + expandEntityReferences=false; `childElements` /
`firstChildByTag` / `childElementsByTag` direct-children-only
(nil parent -> empty/nil); `escapeXml` default &<> with opt-in
quot/apos. `XmlSupportTest` +221, 7 tests: XXE rejection per
surface, direct-children traversal, escape modes, LLSD/XML-RPC
round-trips, grid-info nil-fallback (XXE + non-XML MFA HTML),
Collada error wrapping.

## macOS audit (remote head 370db907, tree 6520665c = local)

- **Credited, already hardened:** `MacColladaToGltf`
  pre-scanned `<!DOCTYPE` + `shouldResolveExternalEntities =
  false`. Residuals: the pre-scan covered only the first 4096
  bytes (a long prolog comment could push a DOCTYPE past the
  window) and it was a private one-off.
- **Credited absent:** `Poser.swift` has no XMLParser (pose
  files are JSON); `MacMeshUploadEncoder` refuses direct
  Collada parsing (D-UPL-8), GLB/glTF-JSON only. No other
  XMLParser in the shell.
- **Gap:** LLSD-XML / XML-RPC / grid-info parsing is base-owned
  (U-67) — no Swift-side parser to rewire, and no second codec
  invented in the shell. The one shell-side escape site
  (`MacAssetUploadSessionAdapter` LLSD-XML request builder)
  had a private `esc`.

## Fix (bounded, own repo only)

- `Linkpoint/MacXmlSupport.swift` (new): canonical
  `parseDocument` (prolog DOCTYPE rejection — scans the
  prolog only, so padding cannot hide a DOCTYPE and
  `<!DOCTYPE` in text/CDATA is not a false positive; UTF-16
  BOM payloads decoded before scanning — plus
  `shouldResolveExternalEntities = false`), direct-children
  traversal with trunk nil semantics, `escapeXml` verbatim
  (default/quote modes), and `gridInfoFields` — the
  field-extraction half of trunk `parseGridInfoXml` as an
  honestly-labelled contract (nil on empty/XXE/non-XML/
  non-gridinfo; lowercased trimmed direct-child fields).
  Grid-info fetch/login validation stays base-owned, unwired.
- `MacColladaToGltf.swift`: parser + walk helpers rewired onto
  `MacXmlSupport`; "Invalid Collada (.dae) XML: <detail>"
  wrapping preserved byte-for-byte, including the DOCTYPE
  message. Private delegate deleted.
- `MacAssetUploadSessionAdapter.swift`: `esc` delegates to
  `escapeXml(escapeQuotes: true)` — same &<>" output as
  before, plus `'` -> `&apos;` (identical decoded value in
  element text).
- `Linkpoint/MacXmlSupportTestVectors.swift` (new):
  `pinnedVectors453()`, 9 vectors mirroring the 7 trunk tests
  (XXE all shapes, prolog-padding, CDATA non-false-positive,
  direct-children, escape modes, escaped round-trip,
  grid-info fallback/fields, Collada wrapping, valid parse).
- `project.pbxproj`: two new files at fresh IDs `…197` /
  `…198` (buildFile `A1B2C3D40001000100000197/198`, fileRef
  `A1B2C3D40003000300000197/198`); next fresh suffix `…199`.
  Post-fix audit: 619 defs / 619 unique, no duplicates;
  298 Swift on disk = 298 buildFiles, no mismatches.

## Verification

- Python mirror of the 9 vectors: 9/9 PASS.
- `swift_balance` (vectors.py import form) `([], 0)` on all 4
  touched Swift files. (First draft used `"""` multiline
  strings, which the scanner misreads; rewritten as
  concatenated literals, then clean.)
- No live-socket tests; no protocol behaviour invented
  (LLSD/XML-RPC codecs not duplicated; grid-info helper is
  contract-only and unwired).

## Gaps

- G-453-1: first Xcode build/test run must execute
  `pinnedVectors453()` — Foundation XMLParser behaviour
  (entity handling, CDATA text, error strings) is pinned by
  mirror only until then.
- G-453-2: when a shell-side LLSD/XML-RPC/grid-info surface
  lands (or base exposes one), it must parse through
  `MacXmlSupport.parseDocument` and escape through
  `escapeXml`; the vectors fail first if it re-rolls its own.

Remote: 24e8e162b8a925ffa1496ab12d183944c2d487da, tree
eda0263feb3553e8a06ec979b5ef5433f4b02ee0 (verified equal
local/remote, parent 370db9079d2a6589134c8480e9ec7620854d41f7,
7 files read back).
Vectors 9/9 python mirror PASS; swift_balance ([],0) x4
via vectors.py import form. Apple proof pending —
UNVERIFIED-ON-APPLE.
