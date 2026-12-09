import Foundation

// MARK: - Notecard encoder (D261 follow-up, mirror cycle 354) — macOS shell side
//
// The Android half (Linkpoint-Android feature commit
// `a60b1d1c` "feat(viewer): add new UI layout packs and
// movement preferences", v2.0.0.106): `NotecardEncoder`,
// `core/tools/PresenceAndAo.kt:433–454` (blob `983ef37b…`,
// 454 lines), read fresh this cycle at the pinned rev —
// the local linkpoint-android tree is NOT on the
// `a60b1d1c` line, so no working-tree grep was used.
//
// `encodeLindenTextV2` is byte-identical to the trunk:
// plain UTF-8 text wrapped in SL's standard `Linden text
// version 2` notecard asset envelope, for upload via
// `UpdateNotecardAgentInventory`. Rules, verbatim:
// normalize `\r\n` and `\r` → `\n`; body = UTF-8 bytes;
// header
//
//     Linden text version 2
//     {
//     LLEmbeddedItems version 1
//     {
//     count 0
//     }
//     Text length <byteCount>
//
// footer `\n}\n`. The byte count is the UTF-8 byte count
// of the NORMALIZED text, not the character count — a
// multi-byte character counts its bytes.
//
// ZERO call sites in `a60b1d1c` — this encoder is
// dead code on the trunk (verified by `git grep`:
// the only `NotecardEncoder` hit in the whole tree is
// its own declaration, and `encodeLindenTextV2` is
// referenced only by its definition). The LIVE upload
// flow does NOT use it: `ViewerSession.
// saveNotecardText` (`ViewerSession.kt:2859`, called
// from `InventoryShoppingToolsUi.kt:469`) encodes via
// `NotecardParser.encodeLindenNotecard`
// (`inventory/NotecardParser.kt:78`) — the same
// envelope, but WITHOUT the `\r` normalization (see
// D-C354-5 in `docs/MIRROR-CYCLE-354.md`). This file
// mirrors the brief's target — `NotecardEncoder`,
// normalization and all — exactly as specified; it
// does NOT claim to be the live upload encoder, and
// when the upload verbs land on macOS the shell must
// follow the `NotecardParser` semantics (no `\r`
// normalization on encode), not this file's.
//
// The upload verbs (`createNotecardAsync` /
// `saveNotecardText`) exist in the trunk's
// `ViewerSession` (`:2917` / `:2859`) but are standing
// BASE gaps — linkpoint-base has none of the four
// symbols — so this file exposes encode + decode-
// round-trip only and upload stays honestly
// unimplemented until the base verbs land (D-C354-4).
// Do NOT call this from any upload path that does not
// exist yet.
//
// The decode side of the D261 pair is `AoCodec.parse`
// (cycle 339, `MacClientAoCodec` in `MacClientAo.swift`)
// — a different format (AO line records, not notecard
// envelopes). Do NOT confuse the two: this file's
// `decodeLindenTextV2` is the strict inverse of the
// encoder below, a shell-side round-trip check only —
// the trunk ships no notecard decoder, and this one
// must never be presented as trunk behaviour. It
// accepts ONLY bytes this encoder could have produced:
// the exact header prefix, a decimal `Text length N`
// equal to the body byte count, and the exact footer.
// Anything else returns nil.
//
// macOS parameters: `Data` in / `Data` out, no file
// access, no session, no circuit — the encoder is pure
// and testable standalone. Where the bytes go (a
// notecard asset upload) is the base verbs' work, not
// this file's.

/// SL `Linden text version 2` notecard asset encoder —
/// byte-identical to the trunk's `NotecardEncoder`.
enum MacNotecardEncoder {
    /// The fixed header prefix, up to (not including)
    /// the decimal byte count.
    static let headerPrefix = """
        Linden text version 2
        {
        LLEmbeddedItems version 1
        {
        count 0
        }
        Text length \
        """

    /// The fixed footer, appended after the body bytes.
    static let footer = "\n}\n"

    /// Wrap `plainText` into the `Linden text version 2`
    /// envelope. Normalizes `\r\n` and lone `\r` to `\n`
    /// first (the trunk's replace order: `\r\n` first,
    /// then `\r` — reversing the order would double the
    /// newlines of a CRLF pair). The `Text length` is
    /// the UTF-8 byte count of the normalized body.
    static func encodeLindenTextV2(_ plainText: String) -> Data {
        let normalized = plainText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let body = Data(normalized.utf8)
        var out = Data()
        out.reserveCapacity(headerPrefix.utf8.count + 16 + body.count + footer.utf8.count)
        out.append(Data("\(headerPrefix)\(body.count)\n".utf8))
        out.append(body)
        out.append(Data(footer.utf8))
        return out
    }

    /// Strict inverse of `encodeLindenTextV2`, for
    /// round-trip verification only (shell-side, NOT
    /// trunk behaviour). Returns the body text, or nil
    /// when the bytes are not exactly an envelope this
    /// encoder could have produced: wrong header,
    /// non-decimal or mismatched `Text length`, missing
    /// footer, trailing bytes, or a body that is not
    /// valid UTF-8.
    static func decodeLindenTextV2(_ data: Data) -> String? {
        let prefix = Data(headerPrefix.utf8)
        guard data.count >= prefix.count, data.prefix(prefix.count) == prefix else {
            return nil
        }
        var cursor = prefix.count
        // Decimal byte count, then exactly one "\n".
        var lengthText = ""
        while cursor < data.count, let byte = data[safe: cursor], byte >= 0x30, byte <= 0x39 {
            lengthText.append(Character(UnicodeScalar(byte)))
            cursor += 1
        }
        guard !lengthText.isEmpty, let length = Int(lengthText),
              cursor < data.count, data[safe: cursor] == 0x0A else {
            return nil
        }
        cursor += 1
        let footerBytes = Data(footer.utf8)
        guard data.count == cursor + length + footerBytes.count,
              data.suffix(footerBytes.count) == footerBytes else {
            return nil
        }
        let body = data.subdata(in: cursor ..< cursor + length)
        return String(data: body, encoding: .utf8)
    }
}

private extension Data {
    /// Bounds-checked byte read; nil past the end.
    subscript(safe index: Int) -> UInt8? {
        guard index >= 0, index < count else { return nil }
        return self[index]
    }
}
