import Foundation

// Mirror cycle 593 (macOS): preserve LLEmbeddedItems
// blocks when encoding and saving notecards.
//
// Origin: Android PR #806 (merge e3f55cdc, head
// fc6f945b, base ed1400ca, 7 files +612/-66)
// "Preserve LLEmbeddedItems blocks when encoding and
// saving notecards":
// - NotecardParser.parse returns ParsedNotecard(bodyText,
//   embeddedItemsBlock, embeddedItemCount): a raw-byte,
//   brace-depth line scan captures the first top-level
//   LLEmbeddedItems block verbatim (trimmed line start to
//   its closing brace) and the top-level `count` integer;
//   inner count/Text-length lines at greater depth cannot
//   shadow either. extractBodyText delegates to parse, so
//   read-only callers are unchanged; plain UTF-8 and
//   version-1 assets parse with no block and count 0.
// - encodeLindenNotecard(body, embeddedItemsBlock) writes
//   a supplied non-empty block verbatim (adding a trailing
//   newline when missing) before `Text length`, instead of
//   the old hardcoded empty `count 0` block.
// - ViewerSession.fetchNotecard / fetchNotecardByAssetId
//   return ParsedNotecard (assetDiskCache first, then the
//   ViewerAsset capability ?notecard_id=); the text-only
//   fetchers delegate to them.
// - saveNotecardText reuses a caller-supplied block, else
//   loads the existing raw asset (cache / ViewerAsset) and
//   reuses its block, failing closed with IOException when
//   that load fails; createNotecardAsync passes
//   preserveExistingEmbeddedItems = false for new cards.
// - UI: NotecardEditMode.Edit carries the block + count,
//   the editor forwards the block on save and shows
//   "Contains N embedded item(s) - preserved on save."
//   when count > 0.
//
// macOS audit at df3c2789 (1007 paths): MacNotecardParser
// (BC-1 binding, cycle 425) still hardcodes `count 0` on
// encode and extractBodyText discards the embedded block -
// exactly the pre-#806 defect. Credited, not duplicated:
// that parser's BOM / plain-UTF-8 / CRLF body rules, which
// this contract reuses; live wiring will route the editor
// through here (catch-up G-593-mac-1). No iOS shell code
// or settings copied.
//
// Defects not copied:
// - Android fails OPEN on a malformed embedded block:
//   an unclosed block, a missing Text-length header, or
//   a second LLEmbeddedItems block all parse as "no
//   block, count 0", so the next save silently strips
//   the items its fail-closed load was meant to protect.
//   Here those are .malformed and every save plan fails
//   closed; a completed block with no top-level count,
//   a duplicate count, or a negative / unparseable count
//   is malformed too (Android coerces it to 0, hiding
//   the preservation notice while items exist).
// - Android save fails open when an existing item has a
//   null / NULL asset id (resolved block = null), and an
//   empty supplied ByteArray encodes as count 0. Here an
//   existing-card save with no readable asset id, or an
//   empty / invalid supplied block, fails closed; only a
//   genuinely new card encodes count 0.
// - Android encode writes any supplied bytes verbatim
//   unchecked, so a corrupt block can inject a second
//   Text-length header. Here a supplied block must
//   validate as exactly one balanced LLEmbeddedItems
//   block with a valid count before it is encoded.
// - Android counts braces on every header line, so a
//   brace inside an embedded item's free-text name/desc
//   line skews the depth and truncates the block. Here
//   name/desc lines never move the brace depth.
//
// macOS parameters (translation, not copy): mouse +
// keyboard, resizable multi-window, menu bar. Each
// notecard editor window owns its own edit state keyed
// by window; File > Save (Cmd-S) is enabled only in the
// key window, the preservation notice sits in that
// window's editor chrome, and closing a dirty window
// prompts save / discard / cancel for that window only -
// sibling editor windows keep their own block + count.
// No touch gestures, no safe-area parameters. Sandbox /
// entitlements unchanged: no new entitlement, the
// existing network.client covers ViewerAsset /
// UpdateNotecardAgentInventory through the base session.
// Same vectors for macosArm64 / macosX64.
// UNVERIFIED-ON-APPLE.

enum MacEmbeddedStatus593: Equatable {
    case none
    case preserved(count: Int)
    case malformed(reason: String)
}

struct MacParsedNotecard593: Equatable {
    var bodyText: String
    var embeddedItemsBlock: Data?
    var embeddedItemCount: Int
    var status: MacEmbeddedStatus593

    var preservationNotice: String? {
        guard case .preserved(let count) = status, count > 0
        else { return nil }
        let label = count == 1
            ? "1 embedded item" : "\(count) embedded items"
        return "Contains \(label) \u{2014} preserved on save."
    }
}

enum MacNotecardSavePlan593: Equatable {
    case encode(bodyText: String, embeddedItemsBlock: Data?)
    case failClosed(reason: String)
}

enum MacEmbeddedItems593 {
    private static let headerPrefix =
        [UInt8]("Linden text version ".utf8)
    private static let embeddedPrefix =
        [UInt8]("LLEmbeddedItems ".utf8)
    private static let countPrefix = [UInt8]("count ".utf8)
    private static let textLengthMarker =
        [UInt8]("Text length ".utf8)
    static let emptyBlock =
        "LLEmbeddedItems version 1\n{\ncount 0\n}\n"

    static func parse(_ assetBytes: Data) -> MacParsedNotecard593 {
        let bytes = [UInt8](assetBytes)
        if bytes.isEmpty {
            return MacParsedNotecard593(
                bodyText: "", embeddedItemsBlock: nil,
                embeddedItemCount: 0, status: .none)
        }
        let startOffset = skipUtf8Bom(bytes)
        let headerStart = skipHorizontalWhitespace(
            bytes, from: startOffset, to: bytes.count)
        if !startsWith(bytes, at: headerStart,
                       prefix: headerPrefix, limit: bytes.count) {
            return MacParsedNotecard593(
                bodyText: decodeCleanUtf8(
                    bytes, offset: startOffset,
                    length: bytes.count - startOffset),
                embeddedItemsBlock: nil,
                embeddedItemCount: 0, status: .none)
        }

        var cursor = startOffset
        var braceDepth = 0
        var embeddedStart = -1
        var embeddedEnd = -1
        var embeddedCount = 0
        var countSeen = false
        var inEmbedded = false
        var embeddedOpened = false
        var malformed: String?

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
            let trimmedStart = skipHorizontalWhitespace(
                bytes, from: cursor, to: contentEnd)

            if braceDepth <= 1
                && startsWith(bytes, at: trimmedStart,
                              prefix: textLengthMarker,
                              limit: contentEnd) {
                let lengthText = String(
                    decoding: bytes[
                        (trimmedStart + textLengthMarker.count)
                            ..<contentEnd],
                    as: UTF8.self)
                    .trimmingCharacters(in: .whitespaces)
                if let byteLength = Int(lengthText), lineEnd != -1 {
                    let bodyStart = lineEnd + 1
                    let safeLen = min(
                        max(byteLength, 0), bytes.count - bodyStart)
                    let body = decodeCleanUtf8(
                        bytes, offset: bodyStart, length: safeLen)
                    if inEmbedded {
                        malformed = malformed
                            ?? "unclosed LLEmbeddedItems block"
                    }
                    if let reason = malformed {
                        return MacParsedNotecard593(
                            bodyText: body,
                            embeddedItemsBlock: nil,
                            embeddedItemCount: 0,
                            status: .malformed(reason: reason))
                    }
                    if embeddedStart >= 0 && embeddedEnd > embeddedStart {
                        if !countSeen {
                            return MacParsedNotecard593(
                                bodyText: body,
                                embeddedItemsBlock: nil,
                                embeddedItemCount: 0,
                                status: .malformed(
                                    reason: "embedded block has no count"))
                        }
                        return MacParsedNotecard593(
                            bodyText: body,
                            embeddedItemsBlock: Data(
                                bytes[embeddedStart..<embeddedEnd]),
                            embeddedItemCount: embeddedCount,
                            status: .preserved(count: embeddedCount))
                    }
                    return MacParsedNotecard593(
                        bodyText: body, embeddedItemsBlock: nil,
                        embeddedItemCount: 0, status: .none)
                }
            } else if braceDepth == 1 && !inEmbedded
                && startsWith(bytes, at: trimmedStart,
                              prefix: embeddedPrefix,
                              limit: contentEnd) {
                if embeddedStart != -1 {
                    malformed = malformed
                        ?? "duplicate LLEmbeddedItems block"
                } else {
                    embeddedStart = trimmedStart
                    inEmbedded = true
                    embeddedOpened = false
                }
            } else if inEmbedded && embeddedOpened && braceDepth == 2
                && startsWith(bytes, at: trimmedStart,
                              prefix: countPrefix, limit: contentEnd) {
                let countText = String(
                    decoding: bytes[
                        (trimmedStart + countPrefix.count)..<contentEnd],
                    as: UTF8.self)
                    .trimmingCharacters(in: .whitespaces)
                if countSeen {
                    malformed = malformed ?? "duplicate embedded count"
                } else if let value = Int(countText), value >= 0 {
                    embeddedCount = value
                    countSeen = true
                } else {
                    malformed = malformed
                        ?? "invalid embedded count"
                    countSeen = true
                }
            }

            if !isFreeTextLine(bytes, at: trimmedStart, limit: contentEnd) {
                for i in trimmedStart..<contentEnd {
                    if bytes[i] == 0x7B {
                        braceDepth += 1
                        if inEmbedded && !embeddedOpened
                            && braceDepth == 2 {
                            embeddedOpened = true
                        }
                    } else if bytes[i] == 0x7D {
                        if braceDepth > 0 { braceDepth -= 1 }
                        if inEmbedded && embeddedOpened
                            && braceDepth == 1 {
                            embeddedEnd = i + 1
                            inEmbedded = false
                        }
                    }
                }
            }
            if lineEnd == -1 { break }
            cursor = lineEnd + 1
        }

        // No outer Text length header: body falls back to
        // the whole asset (BC-1 rule), but an embedded
        // block seen on the way makes the card malformed
        // for saving instead of silently strippable.
        let body = decodeCleanUtf8(
            bytes, offset: startOffset,
            length: bytes.count - startOffset)
        if malformed != nil || embeddedStart != -1 {
            return MacParsedNotecard593(
                bodyText: body, embeddedItemsBlock: nil,
                embeddedItemCount: 0,
                status: .malformed(
                    reason: malformed
                        ?? "embedded block without Text length"))
        }
        return MacParsedNotecard593(
            bodyText: body, embeddedItemsBlock: nil,
            embeddedItemCount: 0, status: .none)
    }

    /// Count of a valid standalone embedded block, else nil.
    static func validateEmbeddedBlock(_ block: Data) -> Int? {
        if block.isEmpty { return nil }
        var synthetic = Data("Linden text version 2\n{\n".utf8)
        synthetic.append(block)
        if block.last != 0x0A { synthetic.append(Data("\n".utf8)) }
        synthetic.append(Data("Text length 0\n\n}\n".utf8))
        let parsed = parse(synthetic)
        guard case .preserved(let count) = parsed.status,
              let captured = parsed.embeddedItemsBlock,
              captured == block
                || captured + Data("\n".utf8) == block
                || captured + Data("\r\n".utf8) == block
        else { return nil }
        return count
    }

    /// Canonical encode; nil when a supplied block is
    /// empty or does not validate (fail closed).
    static func encodeLindenNotecard(
        bodyText: String, embeddedItemsBlock: Data? = nil
    ) -> Data? {
        let body = Data(bodyText.utf8)
        var out = Data("Linden text version 2\n{\n".utf8)
        if let block = embeddedItemsBlock {
            guard validateEmbeddedBlock(block) != nil else {
                return nil
            }
            out.append(block)
            if block.last != 0x0A { out.append(Data("\n".utf8)) }
        } else {
            out.append(Data(emptyBlock.utf8))
        }
        out.append(Data("Text length \(body.count)\n".utf8))
        out.append(body)
        out.append(Data("\n}\n".utf8))
        return out
    }

    /// Save resolution for one editor window. A genuinely
    /// new card encodes count 0; every existing-card path
    /// that cannot prove the embedded block survives
    /// fails closed.
    static func savePlan(
        bodyText: String,
        isNewNotecard: Bool,
        suppliedBlock: Data?,
        existing: MacParsedNotecard593?,
        hasReadableAssetId: Bool,
        existingLoadFailed: Bool
    ) -> MacNotecardSavePlan593 {
        if isNewNotecard {
            if suppliedBlock != nil {
                return .failClosed(
                    reason: "new notecard cannot carry an embedded block")
            }
            return .encode(bodyText: bodyText, embeddedItemsBlock: nil)
        }
        if let block = suppliedBlock {
            guard validateEmbeddedBlock(block) != nil else {
                return .failClosed(
                    reason: "supplied embedded block is invalid")
            }
            return .encode(bodyText: bodyText, embeddedItemsBlock: block)
        }
        if existingLoadFailed {
            return .failClosed(
                reason: "could not load existing notecard "
                    + "to preserve embedded items")
        }
        if !hasReadableAssetId {
            return .failClosed(
                reason: "existing notecard has no readable asset ID")
        }
        guard let existing else {
            return .failClosed(
                reason: "existing notecard was not loaded")
        }
        switch existing.status {
        case .malformed(let reason):
            return .failClosed(reason: reason)
        case .none:
            return .encode(bodyText: bodyText, embeddedItemsBlock: nil)
        case .preserved:
            guard let block = existing.embeddedItemsBlock,
                  validateEmbeddedBlock(block) != nil
            else {
                return .failClosed(
                    reason: "existing embedded block is invalid")
            }
            return .encode(bodyText: bodyText, embeddedItemsBlock: block)
        }
    }

    private static func isFreeTextLine(
        _ bytes: [UInt8], at offset: Int, limit: Int
    ) -> Bool {
        for prefix in ["name\t", "desc\t", "name ", "desc "] {
            if startsWith(bytes, at: offset,
                          prefix: [UInt8](prefix.utf8), limit: limit) {
                return true
            }
        }
        return false
    }

    private static func decodeCleanUtf8(
        _ bytes: [UInt8], offset: Int, length: Int
    ) -> String {
        if length <= 0 { return "" }
        var actualLen = length
        while actualLen > 0 && bytes[offset + actualLen - 1] == 0 {
            actualLen -= 1
        }
        return String(
            decoding: bytes[offset..<(offset + actualLen)],
            as: UTF8.self)
            .replacingOccurrences(of: "\r\n", with: "\n")
    }

    private static func skipUtf8Bom(_ bytes: [UInt8]) -> Int {
        if bytes.count >= 3 && bytes[0] == 0xEF
            && bytes[1] == 0xBB && bytes[2] == 0xBF {
            return 3
        }
        return 0
    }

    private static func skipHorizontalWhitespace(
        _ bytes: [UInt8], from: Int, to: Int
    ) -> Int {
        var i = from
        while i < to && (bytes[i] == 0x20 || bytes[i] == 0x09) {
            i += 1
        }
        return i
    }

    private static func indexOfByte(
        _ bytes: [UInt8], target: UInt8, from: Int
    ) -> Int {
        var i = from
        while i < bytes.count {
            if bytes[i] == target { return i }
            i += 1
        }
        return -1
    }

    private static func startsWith(
        _ bytes: [UInt8], at offset: Int,
        prefix: [UInt8], limit: Int
    ) -> Bool {
        if offset < 0 || offset + prefix.count > limit {
            return false
        }
        for i in 0..<prefix.count {
            if bytes[offset + i] != prefix[i] { return false }
        }
        return true
    }
}

/// One editor window's state (macOS multi-window: sibling
/// windows never share block, count, or dirty state).
struct MacNotecardEditor593: Equatable {
    var windowId: String
    var itemId: String
    var initialText: String
    var currentText: String
    var embeddedItemsBlock: Data?
    var embeddedItemCount: Int
    var status: MacEmbeddedStatus593

    static let saveShortcut = "Cmd-S"
    static let saveMenuTitle = "Save"

    var isDirty: Bool { currentText != initialText }

    var preservationNotice: String? {
        MacParsedNotecard593(
            bodyText: currentText,
            embeddedItemsBlock: embeddedItemsBlock,
            embeddedItemCount: embeddedItemCount,
            status: status).preservationNotice
    }

    /// File > Save is enabled only in the key window and
    /// only when the save plan does not fail closed.
    func saveMenuEnabled(isKeyWindow: Bool) -> Bool {
        guard isKeyWindow else { return false }
        if case .malformed = status { return false }
        if case .failClosed = MacEmbeddedItems593.savePlan(
            bodyText: currentText, isNewNotecard: false,
            suppliedBlock: embeddedItemsBlock, existing: nil,
            hasReadableAssetId: true, existingLoadFailed: false) {
            // No supplied block and nothing loaded yet:
            // the load-then-save path decides, so the menu
            // item stays enabled unless status is malformed.
            if case .malformed = status { return false }
            return embeddedItemsBlock == nil
        }
        return true
    }

    enum CloseDecision: Equatable {
        case allow
        case promptSaveDiscardCancel
    }

    var closeDecision: CloseDecision {
        isDirty ? .promptSaveDiscardCancel : .allow
    }
}
