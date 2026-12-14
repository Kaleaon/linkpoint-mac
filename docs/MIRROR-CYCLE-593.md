# Mirror cycle 593 (macOS) — LLEmbeddedItems preservation

Target: Android PR #806 "Preserve LLEmbeddedItems blocks
when encoding and saving notecards" (merge `e3f55cdc`,
head `fc6f945b`, base `ed1400ca`, 7 files +612/-66):
`NotecardParser.parse` captures the raw top-level
`LLEmbeddedItems` block verbatim plus its top-level
`count` during the brace-depth scan (inner count /
Text-length lines cannot shadow either);
`encodeLindenNotecard(body, block)` writes the block
verbatim before `Text length` instead of hardcoded
`count 0`; `fetchNotecard` returns `ParsedNotecard`
(cache, then ViewerAsset); `saveNotecardText` reuses a
supplied block or reloads the existing asset, failing
closed when that load fails, while create passes
preserve = false; the editor carries block + count,
forwards the block on save, and shows "Contains N
embedded item(s) — preserved on save."

## Audit

At mac main `df3c2789` (1007 paths) `MacNotecardParser`
(BC-1 binding, cycle 425) still hardcodes `count 0` on
encode and discards the embedded block on decode — the
pre-#806 defect. Its BOM / plain-UTF-8 / CRLF body rules
are credited and reused. Mirrored to
Kaleaon/linkpoint-mac only; no iOS shell code/settings
copied.

## Landed

`MacEmbeddedItems593` + test vectors (pbxproj ids
352/353), contract-level:

- `parse` → body + verbatim block + count + status
  (.none / .preserved(count) / .malformed(reason));
  preservation notice with singular/plural label.
- `encodeLindenNotecard` writes a validated block
  verbatim, else the empty count-0 envelope; empty or
  invalid supplied blocks encode to nil.
- `savePlan`: new card → count 0; supplied/existing
  block → preserved; load failure, no readable asset
  id, unloaded or malformed existing card → fail closed.
- `MacNotecardEditor593` per-window state: dirty check,
  key-window-only File > Save (Cmd-S) enablement,
  close prompt decision, notice.

## Defects not copied

- Android fails open on malformed blocks (unclosed,
  duplicate, or missing Text length parse as no block,
  so the next save strips items); missing/duplicate/
  negative count coerces to 0 and hides the notice.
  Here all are .malformed and saves fail closed.
- Android save fails open with a null/NULL asset id,
  and an empty supplied block encodes as count 0.
  Here both fail closed; only new cards get count 0.
- Android encodes supplied block bytes unchecked
  (a corrupt block can inject a Text-length header).
  Here the block must validate as one balanced
  LLEmbeddedItems block with a valid count.
- Android counts braces on free-text name/desc lines,
  so a brace in an item name truncates the block.
  Here name/desc lines never move brace depth.

## macOS parameters

Mouse + keyboard, resizable multi-window, menu bar:
each editor window owns its block/count/dirty state,
File > Save (Cmd-S) enabled only in the key window,
notice in that window's editor chrome, dirty close
prompts save/discard/cancel for that window only.
No touch gestures or safe-area parameters.
Sandbox/entitlements unchanged — no new entitlement,
existing network.client covers ViewerAsset /
UpdateNotecardAgentInventory via the base session.
Same vectors for macosArm64 / macosX64.

## Verification / catch-up

swift_balance ([], 0) on both new files via the fixed
vectors.py import (read-only); python replica of the
parse/encode/save-plan logic PASS. No Xcode here —
**UNVERIFIED-ON-APPLE**.

- G-593-mac-1: live wiring — editor windows load via
  fetchNotecard (cache/ViewerAsset), save through
  savePlan + UpdateNotecardAgentInventory, notice in
  the editor chrome; MacNotecardParser encode routed
  through this contract or retired with it.
- G-593-mac-2: Xcode build + macOS run.
- #540 remainder: still owed — not claimed by this
  cycle. #662 is the next explicit target.
