# Mirror cycle 425 (macOS) — BC-1 canonical notecard codec

Target: linkpoint-base `ecf69357d190d94d24cbc16c231bab4e18df9759`
("BC-1: canonical notecard codec in commonMain", 3 files:
`NotecardParser.kt` commonMain, `NotecardParserTest.kt`
commonTest, WORK-QUEUE BC-1..BC-9 — read exactly via PAT
gh.py, STATUS 200) onto cycle 424 record (remote `cd716fb9`,
tree `615f5afa` == local HEAD tree). Disk 67 GB free.

## Contract (exact)

- Encode `encodeLindenNotecard`: NO CR/CRLF normalization
  (the BC-1 pin; live Android behaviour). `Linden text
  version 2` envelope, `count 0`, `Text length <UTF-8 byte
  count as given>`, body, `\n}\n`.
- Decode `extractBodyText`: BOM skip; no `Linden text
  version ` header (after horizontal whitespace) -> whole
  asset as clean UTF-8. Else raw-byte header scan with
  brace-depth tracking; outer (depth <= 1) `Text length N`
  wins over embedded items (depth >= 2); body = next N
  bytes clamped, trailing NULs stripped, CRLF -> LF, lone
  CR survives. Unparseable -> whole-asset fallback.
- The dead CR-normalizing twin (`NotecardEncoder`) is
  superseded; shells consume the base codec, delete local
  encoders.

## Landed (macOS)

- RETIRED cycle-354 `MacNotecardEncoder.swift` (the dead
  twin's mirror, zero call sites) — renamed to
  `Linkpoint/MacNotecardParser.swift`, pbxproj refs renamed
  in place (same fileRef/build IDs, no new IDs).
- `MacNotecardParser`: Swift binding of the canonical
  contract above, pure Data/String, macOS parameters only
  (no iOS copy, no session/file access). To be deleted in
  favour of the base framework call once linked.
- `MacNotecardParserVectors`: 7 pinned checks mirroring the
  base commonTest (multibyte round-trip, embedded items,
  empty v1 CRLF, CRLF decode, BOM plain fallback, CR-pin
  length + round-trip).

## Verification

- swift_balance (vectors.py import) `([], 0)`.
- pbxproj: 0 `MacNotecardEncoder` refs left; IDs unchanged.
- No Xcode/swiftc — Apple proof pending,
  UNVERIFIED-ON-APPLE; vectors pinned, not executed.

## Catch-up

- Link base macosArm64/macosX64 framework and replace this
  binding with the base `NotecardParser` call; run vectors
  on a Mac.
- Notecard upload verbs remain a base gap — no upload path
  claimed here.

Landed: remote `d6ef21b64079e30a9fe6d3c1ff5ec13b08eebe4e`
(parent `cd716fb9`, tree
`a4aefd81953eb9812d6fec43a1a12646ff49153c`), verified by
fresh commit readback (4 files).
