import Foundation

// MARK: - Canonical notecard codec (BC-1, mirror cycle 425) — macOS shell side
//
// Source of truth: linkpoint-base `ecf69357` ("BC-1: canonical
// notecard codec in commonMain"), `src/commonMain/kotlin/app/
// linkpoint/core/inventory/NotecardParser.kt` + commonTest
// `NotecardParserTest.kt`, read exactly via the PAT route this
// cycle. That is the live Android upload encoder/decoder moved
// to commonMain; when the base framework is linked into this
// shell, call `NotecardParser` there and delete this binding —
// shells must not re-implement either direction long-term.
//
// This file RETIRES the cycle-354 `MacNotecardEncoder`, the
// mirror of Android's dead CR-normalizing twin
// (`NotecardEncoder.encodeLindenTextV2`, zero call sites).
// BC-1 pins the opposite encode rule, and this binding follows
// the canonical contract verbatim:
//
// - Encode (`encodeLindenNotecard`): NO CR/CRLF normalization.
//   Body bytes are the UTF-8 of the text as given; `Text length`
//   is that byte count. Envelope: `Linden text version 2\n{\n
//   LLEmbeddedItems version 1\n{\ncount 0\n}\nText length <N>\n`
//   + body + `\n}\n`.
// - Decode (`extractBodyText`): skip a UTF-8 BOM; if (after
//   horizontal whitespace) there is no `Linden text version `
//   header, return the whole asset as clean UTF-8. Otherwise
//   scan header lines in raw bytes, tracking brace depth, and
//   take the outer (depth <= 1) `Text length <N>` — embedded
//   items at depth >= 2 cannot shadow it. Body is the next N
//   bytes (clamped to the asset), trailing NULs stripped,
//   CRLF normalized to LF; a lone CR survives. Unparseable
//   headers fall back to the whole asset as clean UTF-8.
//
// macOS parameters: pure `Data` in / `Data`+`String` out, no
// file access, no session, no circuit. Upload verbs remain a
// base gap; nothing here claims an upload path. No Xcode on
// this VM — Apple proof pending; pinned vectors below mirror
// the base commonTest cases for the first Mac run.

/// Swift binding of base `NotecardParser` (BC-1, ecf69357).
enum MacNotecardParser {
    private static let headerPrefix = [UInt8]("Linden text version ".utf8)
    private static let textLengthMarker = [UInt8]("Text length ".utf8)

    static func extractBodyText(_ assetBytes: Data) -> String {
        let bytes = [UInt8](assetBytes)
        if bytes.isEmpty { return "" }
        let startOffset = skipUtf8Bom(bytes)
        let headerStart = skipHorizontalWhitespace(bytes, from: startOffset, to: bytes.count)
        if !startsWith(bytes, at: headerStart, prefix: headerPrefix, limit: bytes.count) {
            return decodeCleanUtf8(bytes, offset: startOffset, length: bytes.count - startOffset)
        }

        var cursor = startOffset
        var braceDepth = 0
        while cursor < bytes.count {
            let lineEnd = indexOfByte(bytes, target: 0x0A, from: cursor)
            let contentEnd: Int
            if lineEnd == -1 {
                contentEnd = bytes.count
            } else if lineEnd > cursor && bytes[lineEnd - 1] == 0x0D {
                contentEnd = lineEnd - 1
            } else {
                contentEnd = lineEnd
            }
            let trimmedStart = skipHorizontalWhitespace(bytes, from: cursor, to: contentEnd)
            if braceDepth <= 1 && startsWith(bytes, at: trimmedStart, prefix: textLengthMarker, limit: contentEnd) {
                let lengthText = String(
                    decoding: bytes[(trimmedStart + textLengthMarker.count)..<contentEnd],
                    as: UTF8.self
                ).trimmingCharacters(in: .whitespacesAndNewlines)
                if let byteLength = Int(lengthText), lineEnd != -1 {
                    let bodyStart = lineEnd + 1
                    let safeLen = min(max(byteLength, 0), bytes.count - bodyStart)
                    return decodeCleanUtf8(bytes, offset: bodyStart, length: safeLen)
                }
            }
            for i in trimmedStart..<contentEnd {
                if bytes[i] == 0x7B { braceDepth += 1 }
                if bytes[i] == 0x7D && braceDepth > 0 { braceDepth -= 1 }
            }
            if lineEnd == -1 { break }
            cursor = lineEnd + 1
        }
        return decodeCleanUtf8(bytes, offset: startOffset, length: bytes.count - startOffset)
    }

    /// Canonical encode: CR is NOT normalized (BC-1 pin).
    static func encodeLindenNotecard(_ bodyText: String) -> Data {
        let body = Data(bodyText.utf8)
        var out = Data()
        let header = "Linden text version 2\n{\nLLEmbeddedItems version 1\n{\ncount 0\n}\nText length \(body.count)\n"
        out.reserveCapacity(header.utf8.count + body.count + 3)
        out.append(Data(header.utf8))
        out.append(body)
        out.append(Data("\n}\n".utf8))
        return out
    }

    private static func decodeCleanUtf8(_ bytes: [UInt8], offset: Int, length: Int) -> String {
        if length <= 0 { return "" }
        var actualLen = length
        while actualLen > 0 && bytes[offset + actualLen - 1] == 0 {
            actualLen -= 1
        }
        return String(decoding: bytes[offset..<(offset + actualLen)], as: UTF8.self)
            .replacingOccurrences(of: "\r\n", with: "\n")
    }

    private static func skipUtf8Bom(_ bytes: [UInt8]) -> Int {
        if bytes.count >= 3 && bytes[0] == 0xEF && bytes[1] == 0xBB && bytes[2] == 0xBF {
            return 3
        }
        return 0
    }

    private static func skipHorizontalWhitespace(_ bytes: [UInt8], from: Int, to: Int) -> Int {
        var i = from
        while i < to && (bytes[i] == 0x20 || bytes[i] == 0x09) { i += 1 }
        return i
    }

    private static func indexOfByte(_ bytes: [UInt8], target: UInt8, from: Int) -> Int {
        var i = from
        while i < bytes.count {
            if bytes[i] == target { return i }
            i += 1
        }
        return -1
    }

    private static func startsWith(_ bytes: [UInt8], at offset: Int, prefix: [UInt8], limit: Int) -> Bool {
        if offset < 0 || offset + prefix.count > limit { return false }
        for i in prefix.indices where bytes[offset + i] != prefix[i] { return false }
        return true
    }
}

// MARK: - Pinned vectors (base NotecardParserTest, ecf69357)
//
// Run on a Mac / in the app test target; returns failure names,
// empty = all pass. Not executed on this VM (no Xcode/swiftc
// proof — Apple proof pending).

enum MacNotecardParserVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ name: String, _ condition: Bool) {
            if !condition { failed.append(name) }
        }

        let multibyte = "Café naïve — 東京タワー — 🚀✨\nSecond line with } braces { inside body!"
        check("multibyteRoundTrip",
              MacNotecardParser.extractBodyText(MacNotecardParser.encodeLindenNotecard(multibyte)) == multibyte)

        let embeddedBody = "Rules of the region:\n1. Be kind.\n2. Have fun!"
        let embeddedHeader = "Linden text version 2\n{\nLLEmbeddedItems version 1\n{\ncount 1\n{\next char index 0\ninv_item\t0\n\t{\n\titem_id\t11111111-2222-3333-4444-555555555555\n\tname\tEmbedded Landmark|\n\t}\n}\n}\nText length \(embeddedBody.utf8.count)\n"
        let embeddedWire = Data(embeddedHeader.utf8) + Data(embeddedBody.utf8) + Data("\n}\n".utf8)
        check("embeddedItems", MacNotecardParser.extractBodyText(embeddedWire) == embeddedBody)

        check("emptyV1Crlf",
              MacNotecardParser.extractBodyText(Data("Linden text version 1\r\n{\r\nText length 0\r\n}\r\n".utf8)) == "")
        let crlfBody = "Line A\r\nLine B"
        let crlfWire = Data("Linden text version 2\r\n{\r\nLLEmbeddedItems version 1\r\n{\r\ncount 0\r\n}\r\nText length \(crlfBody.utf8.count)\r\n".utf8)
            + Data(crlfBody.utf8) + Data("\r\n}\r\n".utf8)
        check("crlfDecode", MacNotecardParser.extractBodyText(crlfWire) == "Line A\nLine B")

        var plain = Data([0xEF, 0xBB, 0xBF])
        plain.append(Data("Plain OpenSim text asset — привет!".utf8))
        check("bomPlainFallback",
              MacNotecardParser.extractBodyText(plain) == "Plain OpenSim text asset — привет!")

        // BC-1 CR pin: encode does not normalize; Text length
        // counts bytes as given; decode folds CRLF, lone CR stays.
        let crBody = "Line A\r\nLine B\rLine C"
        let crEncoded = MacNotecardParser.encodeLindenNotecard(crBody)
        check("encodeCrPinLength",
              String(decoding: crEncoded, as: UTF8.self).contains("Text length \(crBody.utf8.count)\n"))
        check("encodeCrPinRoundTrip",
              MacNotecardParser.extractBodyText(crEncoded) == "Line A\nLine B\rLine C")

        return failed
    }
}
