# Mirror cycle 354 (macOS) — D261 follow-ups: NotecardEncoder contract + locomotion snapshot feed

Target: D261 follow-ups from Android `a60b1d1c`
("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106) — the `NotecardEncoder`
contract + the `AoLocomotionState` feed model, closing
the cycle-339 locomotion-feed gap at contract level.

Remote macOS sha: `a2ddef8f7664713e7cd48b48c0237c804a71f629` (local twin
`20d7dc22a9db0d9071cb19759a5daf7e2c787772`; remote head verified fresh after
the PATCH — tree `8608ab7485728c39c00bebd50a52503b591afbc6` == local target
tree, parent `a0164aa1ea81c519df9710dae2369c944c9c8404`).

## Android source (verified this cycle, not trusted from the brief)

- `PresenceAndAo.kt` blob
  `983ef37b09264cc763f6e77f8c6354d93495f57d`
  (454 lines), `ViewerSession.kt` blob
  `f43ea556c8de61372c75d2bcd7fb547f9c09f111`
  (6,022 lines), both at pinned rev `a60b1d1c`
  (`git ls-tree` + `git show`, local tree NOT on the
  `a60b1d1c` line, so no working-tree grep was used).
- `NotecardEncoder`, `PresenceAndAo.kt:433–454`:
  `encodeLindenTextV2(plainText)` — normalize `\r\n`
  then `\r` → `\n`, UTF-8 body, header `Linden text
  version 2\n{\nLLEmbeddedItems version 1\n{\ncount
  0\n}\nText length <byteCount>\n`, footer `\n}\n`.
  `Text length` is the UTF-8 BYTE count of the
  normalized body.
- `AoLocomotionState`, `:171–197`: forward / strafe /
  up / turn Ints + isFlying / isRunning / isSeated /
  isGroundSitting Bools, all defaulted; `detectSlot()`
  precedence: seated → ground-sit → flying (up / move
  / hover) → jump / crouch → run / walk → turn → stand.
- `ViewerSession.setMovement`, `ViewerSession.kt:5914–
  5955`: `runActive = (fast || _alwaysRun) && (forward
  || strafe) != 0`; publishes `_locomotion` with
  `isFlying = fly`, `isRunning = runActive`, `isSeated
  = _isSeated`, `isGroundSitting = (f and
  SIT_ON_GROUND) != 0`. StateFlow `:245–247` (public).
- `followOwnAvatar`, `:5972–5990`: seated from scene
  parenting (`parentId != 0`) with a pending-sit latch
  (`SIT_TRANSITION_GRACE_MS = 3_000`, `STAND_UP_LATCH_MS
  = 600`); set sites `sitOn` `:3025–3041` / RLVa
  `ForceSit` `:2994–3001` (pending true, latch clear)
  and `standUp` `:3043–3052` / RLVa `ForceUnsit`
  `:3002–3007` (pending false, latch armed).
- `ClientAoController.evaluate(profile, locomotion)`,
  `PresenceAndAo.kt:229`, consumes the snapshot;
  `ViewerHost` re-evaluates on every locomotion change
  (`ViewerHost.kt:467–477` + `evaluateAoNow`
  `:1637–1646`).

## Files

- `Linkpoint/MacNotecardEncoder.swift` (new):
  `MacNotecardEncoder.encodeLindenTextV2(_:) -> Data`
  — byte-identical to the trunk (same normalization
  order, same header/footer, byte count). Plus
  `decodeLindenTextV2(_:) -> String?`, the strict
  inverse of the encoder — shell-side round-trip check
  only, NOT trunk behaviour (D-C354-6).
- `Linkpoint/MacLocomotionSnapshot.swift` (new):
  `MacLocomotionFeed.publish(command:alwaysRun:
  sitOnGround:isSeated:)` — the trunk's `setMovement`
  publish, verbatim, over `MacMovementCommand`
  (cycle 346); `MacSeatedStateTracker` — the
  `followOwnAvatar` pending-sit latch, verbatim
  (`noteSitRequested` / `noteStandRequested` /
  `observe(parented:nowMs:)` / `standUpLatchActive` /
  `reset`). Does NOT re-define
  `MacClientAoLocomotionState` or `detectSlot()` —
  those landed cycle 339 and are untouched.
- `Linkpoint/MacClientAoSessionAdapter.swift`:
  `evaluateFromCommand(profile:command:alwaysRun:
  sitOnGround:nowMs:forceNextStand:)` (publishes via
  the feed, then the existing `evaluate`), plus
  `updateSeated(parented:nowMs:)` (trunk `:5982–5984`
  snapshot update), `noteSitRequested` /
  `noteStandRequested`, tracker reset on attach/detach.
  The existing `evaluate(profile:locomotion:)` path
  is unchanged.
- `Linkpoint.xcodeproj/project.pbxproj`: new files,
  IDs `…165` + `…166` (next after cycle 353's `…164`),
  all four places each.
- `docs/MIRROR-CYCLE-354.md` (this file).

## Decisions (D-C354-*)

- D-C354-1 (DECIDED) Encoder byte-identity: the Swift
  encoder reproduces the trunk's bytes exactly,
  including the `\r` normalization and the byte (not
  character) count — proven by the vectors battery
  (12 inputs incl. CRLF, lone CR, multi-byte UTF-8,
  emoji, 5,000-char body) against a Python reference
  implementation of the Kotlin algorithm.
- D-C354-2 (DECIDED — feedable today vs
  specified-but-unfed, the brief's exact question):
  FEEDABLE TODAY (pure, from `MacMovementCommand` +
  caller params): forward, strafe, up, turn,
  isFlying (= `fly`), isRunning (`(fast || alwaysRun)
  && moving` — `alwaysRun` from
  `MacQuickPrefsSessionAdapter.alwaysRun`, staged;
  base has no `alwaysRun`, B344-1). SPECIFIED-BUT-
  UNFED: isSeated — the tracker exists and the
  adapter seam exists, but there is no scene on
  macOS yet, so nothing observes parenting and the
  tracker sits neutral; isGroundSitting — the shell
  knows only that it REQUESTED a ground-sit, not the
  sim's latched state, and base publishes no
  locomotion snapshot (B346-3 class), so the caller
  passes it as a parameter and the honest default is
  false until a source exists. Consequence, stated
  plainly: with no world view, the adapter today can
  drive STAND / WALK / RUN / TURN / JUMP / CROUCH /
  FLY / FLY_UP / FLY_DOWN / HOVER from held input —
  and SIT / GROUND_SIT can still only be specified,
  not triggered. That closes the cycle-339 gap at
  contract level; the live SIT trigger waits on the
  world view + scene.
- D-C354-3 (DECIDED) Seated latch semantics: the
  tracker mirrors the trunk exactly — a sit request
  publishes seated at once and the scene confirms or
  corrects it within 3,000 ms; a stand request arms
  the 600 ms STAND_UP latch. The latch itself rides
  the future agent-update send, not the snapshot.
- D-C354-4 (DECIDED) Upload honestly unimplemented:
  `MacNotecardEncoder` exposes encode + decode-
  round-trip only. The upload verbs exist in the
  trunk's `ViewerSession` (`saveNotecardText :2859`,
  `createNotecardAsync :2917`, wired from
  `InventoryShoppingToolsUi.kt:461/469`) but are
  standing BASE gaps — linkpoint-base head `c7a163f`
  (checked this cycle; moved on from `f251ca87`)
  contains none of `createNotecardAsync`,
  `saveNotecardText`, `NotecardEncoder`,
  `encodeLindenTextV2`. No upload path is faked.
- D-C354-5 (CORRECTION — brief's "no upload flow is
  wired" is wrong): the trunk HAS a wired upload flow
  — it just does not use `NotecardEncoder`.
  `saveNotecardText` encodes via
  `NotecardParser.encodeLindenNotecard`
  (`inventory/NotecardParser.kt:78`), and
  `NotecardEncoder` is dead code on the trunk (zero
  call sites: the only `NotecardEncoder` hit in the
  whole `a60b1d1c` tree is its own declaration).
  The two encoders emit the IDENTICAL envelope for
  `\n`-normalized input but DIVERGE on `\r`:
  `NotecardEncoder` normalizes `\r\n`/`\r` → `\n`
  on encode; `NotecardParser.encodeLindenNotecard`
  passes the body through as-is (normalization
  happens on its DECODE side, `extractBodyText`).
  This leg mirrors the brief's target
  (`NotecardEncoder`) exactly as specified — but when
  the upload verbs land on macOS, the shell must
  follow the `NotecardParser` semantics (no `\r`
  normalization on encode), not this file's. Do not
  present `MacNotecardEncoder` as the live upload
  encoder.
- D-C354-6 (DECIDED) Decode is shell-side only: the
  trunk's real notecard decoder is
  `NotecardParser.extractBodyText` — lenient (BOM,
  leading whitespace, raw-text fallback, trailing
  NUL strip). `MacNotecardEncoder.decodeLindenTextV2`
  is strict (only bytes this encoder could have
  produced) and exists for round-trip verification.
  Mirroring `extractBodyText` is a follow-up chunk
  if the shell ever needs to READ notecard assets.
- D-C354-7 (CARRIED) The `…12E` pbxproj collision is
  untouched (coordinator's call, 10 occurrences).

## Forward/back — the answer to Joe's bug report

This leg changes NO forward/back behaviour on macOS:
the feed READS the resolved `MacMovementCommand`
(cycle 346 dispatch) — it does not change dispatch,
does not add a send path, and the trunk's
`setMovement` publish it mirrors is the same call
the dispatch already makes. There is no live
forward/back path on macOS today (no viewport, no
dispatch loop), and none is added. The feed makes
the AO see the movement that already exists; it
cannot fix movement that does not reach the sim.

## Stale stick

This leg adds no joystick state and no style-change
call site. The cycle-347 pad model
(`MacWorldMovementPadModel`) already resets joystick
state to NEUTRAL on EVERY movement-style change; the
feed reads the command the pad produces and holds no
stick state of its own, so no new reset call site is
needed.

## Base gaps

None new. Base-seed untouched (U-67 in flight, head
`c7a163f` checked this cycle). No WORK-QUEUE claim.
No iOS code. Shared Apple STATE.md NOT edited (per
brief). Pre-existing: base has no `presenceConfig` /
`setPresence`, no `alwaysRun` / `setAlwaysRun`, no
locomotion snapshot publish, and now confirmed no
notecard verbs (`createNotecardAsync` /
`saveNotecardText`) — the upload verbs are a base
follow-up, not shell code.

## Verification

- Android source re-verified from SHA-matched
  `a60b1d1c` blobs (line pins in the spec above).
- Independent Python re-implementation
  (`hidden_files/c354/c354-vectors.py`, log
  `hidden_files/c354/c354-vectors.log`) — **143/143
  PASS** (Part A ~45 Android pins re-read from the
  pinned rev: blob SHAs, line counts, encoder block,
  locomotion struct + detectSlot precedence,
  setMovement publish, followOwnAvatar latch, upload
  verbs + NotecardParser divergence, base absence;
  Part A2 ~30 byte-identity checks: Swift literals
  parsed out of the new file vs a Python reference
  implementation of the Kotlin algorithm, 12-input
  battery, 12 round-trips, 6 decode rejections;
  Part B ~25 structure + balance: all new types /
  functions present, `MacClientAoLocomotionState` +
  `detectSlot` NOT redefined, adapter wiring present,
  cycle-339 neighbours intact, proper-scanner balance
  on all three Swift files; Part C ~10 pbxproj: IDs
  `…165`/`…166` in all four places, buildFile/fileRef
  referential integrity, sole duplicate the
  pre-existing `…12E` collision, 0 missing fileRef;
  Part D ~7 scope negatives + base-seed clean +
  shared STATE.md untouched).
- `vectors.py` `swift_balance` on the new + edited
  Swift files (module import): `([], 0)` on all three.
- pbxproj referential validation: new IDs `…165` /
  `…166` present in all four places; buildFiles ==
  Sources entries; sole duplicate Sources entry is
  the pre-existing `…12E` collision; the `…12E`
  collision untouched (10 occurrences).
- Base-seed untouched (U-67 in flight). No WORK-QUEUE
  claim. No iOS code. Shared Apple STATE.md NOT edited
  (per brief).
- No Xcode compile — Apple proof pending. No Swift
  test file (no test target exists — established
  precedent).
- Disk 55 GB free at start — AT the floor (source-only,
  no downloads). Disk at end: 55 GB — unchanged.
- Memory ~1.17 GB available at leg start — no builds
  attempted.
- Lock: Apple session 921 COMPLETE ~06:20 CST — lock
  CLEAR. Work ONLY in mac-seed. STATE.md not edited.
- Push: remote head re-read fresh immediately before
  pushing (`a0164aa1ea81c519df9710dae2369c944c9c8404`);
  its tree `ec7d494a6693f54784ebb58ccf83f1da218671e4` ==
  local HEAD tree — sync gate holds. Pushed via
  `push/api_push_linkpoint_mac.py` +
  `patch_ref_linkpoint_mac.py` (literal shas, no
  substitution, no chaining). Remote commit
  `a2ddef8f7664713e7cd48b48c0237c804a71f629` (tree
  verified == local target tree, parent verified ==
  the pre-push head). Record-fill commit below is the
  second push of this leg.
