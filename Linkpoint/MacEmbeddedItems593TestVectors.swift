// Golden checks for mirror cycle 593 (Android PR #806
// LLEmbeddedItems preservation). Pure data + self-check;
// mirrored by the python replica run at landing time.
// UNVERIFIED-ON-APPLE.

import Foundation

enum MacEmbeddedItems593TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias P = MacEmbeddedItems593

        let block1 = """
            LLEmbeddedItems version 1
            {
            count 1
            {
            ext char index 0
            inv_item\t0
            \t{
            \titem_id\t11111111-2222-3333-4444-555555555555
            \tname\tLandmark Alpha|
            \tdesc\tcount 99 and Text length 999 inside|
            \t}
            }
            }
            """
        let body = "Rules:\n1. Be kind."
        let wire = Data(
            ("Linden text version 2\n{\n\(block1)\n"
                + "Text length \(body.utf8.count)\n\(body)\n}\n").utf8)
        let parsed = P.parse(wire)
        check(parsed.bodyText == body, "parse-body")
        check(parsed.embeddedItemCount == 1, "parse-count-1")
        check(parsed.embeddedItemsBlock == Data(block1.utf8),
              "parse-block-verbatim")
        check(parsed.status == .preserved(count: 1),
              "parse-status-preserved")
        check(parsed.preservationNotice
              == "Contains 1 embedded item \u{2014} preserved on save.",
              "notice-singular")

        // Round trip: edited body, same block bytes.
        let edited = "Updated rules \u{1F680}"
        let reencoded = P.encodeLindenNotecard(
            bodyText: edited,
            embeddedItemsBlock: parsed.embeddedItemsBlock)
        check(reencoded != nil, "reencode-non-nil")
        if let reencoded {
            let again = P.parse(reencoded)
            check(again.bodyText == edited, "roundtrip-body")
            check(again.embeddedItemsBlock == Data(block1.utf8),
                  "roundtrip-block")
            check(again.embeddedItemCount == 1, "roundtrip-count")
        }

        // Two items, deeply nested, inner count ignored.
        let block2 = block1.replacingOccurrences(
            of: "count 1", with: "count 2")
        let wire2 = Data(
            ("Linden text version 2\n{\n\(block2)\n"
                + "Text length 4\nbody\n}\n").utf8)
        let parsed2 = P.parse(wire2)
        check(parsed2.embeddedItemCount == 2, "parse-count-2")
        check(parsed2.preservationNotice
              == "Contains 2 embedded items \u{2014} preserved on save.",
              "notice-plural")

        // Brace inside a name line does not truncate.
        let braceBlock = block1.replacingOccurrences(
            of: "Landmark Alpha|", with: "Odd } { Name|")
        let braceWire = Data(
            ("Linden text version 2\n{\n\(braceBlock)\n"
                + "Text length 4\nbody\n}\n").utf8)
        let braceParsed = P.parse(braceWire)
        check(braceParsed.embeddedItemsBlock == Data(braceBlock.utf8),
              "name-brace-block-intact")
        check(braceParsed.bodyText == "body", "name-brace-body")

        // CRLF block preserved byte for byte.
        let crlfBlock = block1.replacingOccurrences(
            of: "\n", with: "\r\n")
        let crlfBody = "Line A\r\nLine B"
        let crlfWire = Data(
            ("Linden text version 2\r\n{\r\n\(crlfBlock)\r\n"
                + "Text length \(crlfBody.utf8.count)\r\n"
                + "\(crlfBody)\r\n}\r\n").utf8)
        let crlfParsed = P.parse(crlfWire)
        check(crlfParsed.bodyText == "Line A\nLine B", "crlf-body")
        check(crlfParsed.embeddedItemsBlock == Data(crlfBlock.utf8),
              "crlf-block-verbatim")
        check(crlfParsed.embeddedItemCount == 1, "crlf-count")

        // Version 1 / plain UTF-8 / empty: no block.
        let v1 = P.parse(Data(
            "Linden text version 1\n{\nText length 0\n}\n".utf8))
        check(v1.status == .none && v1.embeddedItemsBlock == nil
              && v1.bodyText == "", "v1-none")
        let plain = P.parse(Data("Plain text".utf8))
        check(plain.status == .none && plain.bodyText == "Plain text",
              "plain-none")
        check(P.parse(Data()).bodyText == "", "empty-body")
        let fresh = P.encodeLindenNotecard(bodyText: "New")
        check(fresh.map {
            String(decoding: $0, as: UTF8.self).contains("count 0\n")
        } == true, "fresh-count-0")

        // Malformed blocks fail closed, never strip.
        let unclosed = P.parse(Data(
            ("Linden text version 2\n{\n"
                + "LLEmbeddedItems version 1\n{\ncount 1\n"
                + "Text length 4\nbody\n}\n").utf8))
        if case .malformed = unclosed.status {
            check(true, "unclosed-malformed")
        } else {
            check(false, "unclosed-malformed")
        }
        let noCount = P.parse(Data(
            ("Linden text version 2\n{\n"
                + "LLEmbeddedItems version 1\n{\n}\n"
                + "Text length 4\nbody\n}\n").utf8))
        if case .malformed = noCount.status {
            check(true, "missing-count-malformed")
        } else {
            check(false, "missing-count-malformed")
        }
        let badCount = P.parse(Data(
            ("Linden text version 2\n{\n"
                + "LLEmbeddedItems version 1\n{\ncount -1\n}\n"
                + "Text length 4\nbody\n}\n").utf8))
        if case .malformed = badCount.status {
            check(true, "negative-count-malformed")
        } else {
            check(false, "negative-count-malformed")
        }
        let duplicate = P.parse(Data(
            ("Linden text version 2\n{\n\(block1)\n\(block1)\n"
                + "Text length 4\nbody\n}\n").utf8))
        if case .malformed = duplicate.status {
            check(true, "duplicate-block-malformed")
        } else {
            check(false, "duplicate-block-malformed")
        }

        // Encode rejects empty / injected blocks.
        check(P.encodeLindenNotecard(
            bodyText: "x", embeddedItemsBlock: Data()) == nil,
            "encode-empty-block-nil")
        check(P.encodeLindenNotecard(
            bodyText: "x",
            embeddedItemsBlock: Data(
                "Text length 999\n".utf8)) == nil,
            "encode-injected-block-nil")
        check(P.validateEmbeddedBlock(Data(block1.utf8)) == 1,
              "validate-block-count")

        // Save plans.
        func plan(
            isNew: Bool = false, supplied: Data? = nil,
            existing: MacParsedNotecard593? = nil,
            asset: Bool = true, loadFailed: Bool = false
        ) -> MacNotecardSavePlan593 {
            P.savePlan(
                bodyText: "edited", isNewNotecard: isNew,
                suppliedBlock: supplied, existing: existing,
                hasReadableAssetId: asset,
                existingLoadFailed: loadFailed)
        }
        check(plan(isNew: true)
              == .encode(bodyText: "edited", embeddedItemsBlock: nil),
              "plan-new-count-0")
        check(plan(supplied: Data(block1.utf8))
              == .encode(bodyText: "edited",
                         embeddedItemsBlock: Data(block1.utf8)),
              "plan-supplied-block")
        check(plan(existing: parsed)
              == .encode(bodyText: "edited",
                         embeddedItemsBlock: Data(block1.utf8)),
              "plan-existing-block")
        check(plan(existing: v1)
              == .encode(bodyText: "edited", embeddedItemsBlock: nil),
              "plan-existing-none")
        if case .failClosed = plan(loadFailed: true) {
            check(true, "plan-load-failed-closed")
        } else {
            check(false, "plan-load-failed-closed")
        }
        if case .failClosed = plan(asset: false) {
            check(true, "plan-no-asset-closed")
        } else {
            check(false, "plan-no-asset-closed")
        }
        if case .failClosed = plan(existing: unclosed) {
            check(true, "plan-malformed-closed")
        } else {
            check(false, "plan-malformed-closed")
        }
        if case .failClosed = plan(supplied: Data()) {
            check(true, "plan-empty-supplied-closed")
        } else {
            check(false, "plan-empty-supplied-closed")
        }
        if case .failClosed = plan() {
            check(true, "plan-not-loaded-closed")
        } else {
            check(false, "plan-not-loaded-closed")
        }

        // macOS editor window parameters.
        var editor = MacNotecardEditor593(
            windowId: "win-1", itemId: "item-1",
            initialText: body, currentText: body,
            embeddedItemsBlock: Data(block1.utf8),
            embeddedItemCount: 1, status: .preserved(count: 1))
        check(!editor.isDirty, "editor-clean")
        check(editor.closeDecision == .allow, "editor-close-allow")
        check(editor.saveMenuEnabled(isKeyWindow: true),
              "editor-save-key-window")
        check(!editor.saveMenuEnabled(isKeyWindow: false),
              "editor-save-nonkey-disabled")
        check(editor.preservationNotice != nil, "editor-notice")
        editor.currentText = edited
        check(editor.isDirty, "editor-dirty")
        check(editor.closeDecision == .promptSaveDiscardCancel,
              "editor-close-prompt")
        check(MacNotecardEditor593.saveShortcut == "Cmd-S",
              "editor-save-shortcut")

        return failed
    }
}
