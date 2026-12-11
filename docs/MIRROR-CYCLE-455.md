# Mirror cycle 455 (macOS) — per-request HTTP byte caps

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE.

## Target

Android PR #113 merge `39c53bfdc4fd095ef1aaadcd881a10877b1933d0`
(31 files +883/-114, read exactly via PAT): Http
get/post/put/delete/request gain `maxResponseBytes`
(default 16 MiB); `effectiveResponseCap` shrinks error
bodies (status >= 400) to 64 KiB; `readBoundedBytes`
rejects oversized declared length upfront, initial buffer
min(declared, 64 KiB) else min(cap, 8 KiB), 8 KiB chunks,
throws past cap; raw-socket header budget 64 KiB, chunked
parser rejects empty/signed/invalid/overflow hex sizes and
chunks past the remaining cap; CachingHttp forwards the
cap and guards cached hits; OkHttp streams bounded instead
of `body.bytes()`. Domain caps: sound 4 MiB; login XML-RPC,
grid info, grid splash, caps, event queue, voice
signaling, material writer, session RPC 1 MiB; texture,
mesh, sculpt 32 MiB; cacheable-entry storing gate 32 MiB.

## macOS audit (remote head e0e37884, tree 021c2d3f = local)

- Core Http seam is base-owned (commonMain Http.kt,
  appleMain HttpNSURLSession unbounded dataTask) and base
  is U-67 in flight — shell must not duplicate it as a
  second Http implementation. This leg pins the exact
  contract for the base actual and live-wires the
  shell-owned URLSession surfaces.
- Shell gaps: `MacUpdateChecker.fetchLatest` and
  `MacURLSessionTransport` (diagnostics) both used
  unbounded `data(for:)` whole-body downloads; the update
  asset download only failed its size check after the
  whole file landed.

## Fix

- `MacHttpByteCaps.swift` (new): exact constants + domain
  caps, `effectiveCap` (negative -> nil, never trap),
  declared/HEAD, initial-capacity, accumulation,
  cached-hit, header-budget and chunk-size decisions, and
  `macBoundedData` — `URLSession.bytes(for:)` streaming
  with expectedContentLength pre-check, throwing past the
  effective cap (macOS translation; `data(for:)` cannot
  cap mid-download).
- Live wiring: update metadata 1 MiB, diagnostics response
  1 MiB (error bodies 64 KiB both); asset download
  delegate cancels the moment written bytes pass the
  API-reported size (0 = unknown, post-download size +
  SHA-256 verification unchanged).
- `MacHttpByteCapsTestVectors.swift` (new):
  `pinnedVectors455()`, 32 vectors. pbxproj IDs …200/…201;
  next …202. Audit: ID defs unique, 301 Swift = 301
  buildFiles.

## Verification

- Python mirror of the decision logic: PASS.
- `swift_balance` (vectors.py import) `([], 0)` x4
  (both new files + MacUpdateChecker + Diagnostics).
- No live-socket tests; no protocol behaviour invented.

## Gaps

- G-455-1: base leg must land `maxResponseBytes` in
  commonMain Http + appleMain HttpNSURLSession bounded
  streaming (claimed/coordinated via base WORK-QUEUE,
  U-67) and the commonMain domain call-site caps; until
  then login/caps/texture/etc. on macOS ride the unbounded
  base actual. This shell contract is the pin for it.
- G-455-2: first Xcode run must execute
  `pinnedVectors455()` and compile `macBoundedData`
  (`URLSession.bytes(for:)` spelling) — Apple proof
  pending.

Remote: 18685da43fb54420fdbbb83725d4457a17126113, tree 2702d4f095a9d31bb7636d526879287914cff7bc (verified equal local/remote, parent e0e37884, 6 files read back). Vectors 32 python-mirror PASS; swift_balance ([],0) x4. Apple proof pending — UNVERIFIED-ON-APPLE.
