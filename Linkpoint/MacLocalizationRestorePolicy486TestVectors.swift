import Foundation

// Mirror cycle 486 pinned vectors: localization restore +
// guardrail expansion (Android PR #223). Pure Foundation;
// verified on this VM by the python mirror in
// docs/MIRROR-CYCLE-486.md (no Xcode — UNVERIFIED-ON-APPLE).

enum MacLocalizationRestorePolicy486TestVectors {
    static func pinnedVectors486() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias P = MacLocalizationRestorePolicy486

        // Restored set: 10 literal + 19 dot keys, no duplicates,
        // no unnumbered specifiers, argument types match values.
        out["entrySetClean"] = P.literalKeys.count == 10
            && P.dotKeys.count == 19
            && P.entryIssues().isEmpty

        // A duplicated key / unnumbered specifier is caught.
        let bad = [
            MacRestoredString486(key: "a.b", english: "Hi %s",
                                 argumentTypes: ["s"]),
            MacRestoredString486(key: "a.b", english: "Hi %1$s",
                                 argumentTypes: ["s"]),
        ]
        out["entryIssuesCatch"] = P.entryIssues(bad).count == 3

        // Contents state: loading / unavailable / plural count;
        // error wins over a stale count (Android hid it).
        out["contentsStates"] =
            P.contentsText(count: nil, hasError: false)
                == "Contents (loading…)"
            && P.contentsText(count: nil, hasError: true)
                == "Contents (unavailable)"
            && P.contentsText(count: 5, hasError: true)
                == "Contents (unavailable)"
            && P.contentsText(count: 1, hasError: false)
                == "Contents (1 item)"
            && P.contentsText(count: 0, hasError: false)
                == "Contents (0 items)"
            && P.contentsText(count: 3, hasError: false)
                == "Contents (3 items)"

        // Empty-contents + delivery trio + folder fallback.
        out["deliveryKeys"] =
            P.emptyContentsKey(saleType: 3)
                == "commerce.object_buy.no_contained_items"
            && P.emptyContentsKey(saleType: 1)
                == "commerce.object_buy.no_extra_items"
            && P.delivery(saleType: 1, objectName: "Box").key
                == "commerce.object_buy.delivery_original"
            && P.delivery(saleType: 3, objectName: "Hat").folder
                == "Hat"
            && P.delivery(saleType: 3, objectName: "  ").folder
                == "Purchased Contents"
            && P.delivery(saleType: 2, objectName: "Hat").key
                == "commerce.object_buy.delivery_received_items"

        // Confirm / feedback keys; raw reasons stay raw.
        out["feedbackKeys"] =
            P.confirmKey(submitting: true)
                == "commerce.object_buy.processing"
            && P.confirmKey(submitting: false)
                == "commerce.object_buy.confirm"
            && P.feedbackKey(.disconnected)
                == "commerce.object_buy.disconnected"
            && P.feedbackKey(.failed(message: nil))
                == "commerce.object_buy.failed"
            && P.feedbackKey(.failed(message: "boom")) == nil
            && P.feedbackKey(.invalidSale(reason: "no")) == nil

        // Update surfaces: mac titles/buttons, downloading not
        // dismissible, no Android permission copy anywhere.
        out["updateSurfaces"] =
            P.updateTitleKey(.available) == "Update available"
            && P.updateTitleKey(.settingsRow) == nil
            && P.updateButtonKeys(.downloaded)
                == ["Open Installer", "Show in Finder", "Later"]
            && !P.updateDismissible(.downloading)
            && P.updateDismissible(.available)
            && !P.allEntries.contains {
                $0.english.contains("Allow from this source")
            }

        // Guardrail scope/floor/surfaces/kinds pinned.
        out["guardrailPins"] = P.coverageScanScope == "Linkpoint/"
            && P.minimumCoverage == 0.95
            && P.zeroHardcodedSurfaces.count == 4
            && P.ratchetKinds.contains("accessibilityLabel")
            && P.ratchetKinds.contains("statusMessage")

        // Ratchet: at/under ceiling passes, over fails, and a
        // raised ceiling fails even when the count fits.
        out["ratchet"] = P.ratchetPasses(
                count: 488, ceiling: 488, previousCeiling: 488)
            && !P.ratchetPasses(
                count: 489, ceiling: 488, previousCeiling: 488)
            && !P.ratchetPasses(
                count: 10, ceiling: 500, previousCeiling: 488)
            && P.ratchetPasses(
                count: 400, ceiling: 400, previousCeiling: 488)

        // extractCallArgs: nested parens, strings with parens,
        // comments and declarations skipped.
        let src = """
        // Button("In comment")
        func Button(_ s: String) {}
        Button("Save (now)") { save() }
        Text("Hello, \\(name) (world)")
        let x = "Button(\\"in string\\")"
        """
        out["extractCallArgs"] =
            P.extractCallArgs(src, callName: "Button")
                == ["\"Save (now)\""]
            && P.extractCallArgs(src, callName: "Text").count == 1

        // splitTopLevelArgs: commas inside nested calls/strings
        // do not split.
        out["splitTopLevelArgs"] = P.splitTopLevelArgs(
            "title: \"A, B\", count: f(1, 2), flag: true")
            == ["title: \"A, B\"", "count: f(1, 2)", "flag: true"]

        // Zero-hardcoded verdict: catalogued + exempt literals
        // pass, uncatalogued English is the offender.
        let surface = """
        Text("Update available")
        Button("Frobnicate the widget") {}
        Text("L$")
        """
        out["hardcodedOffenders"] = P.hardcodedOffenders(
                source: surface,
                catalogKeys: ["Update available"])
            == ["Frobnicate the widget"]

        // Positional formatting incl. %% (downloading progress).
        out["progressFormat"] = MacLocalizationPolicy.format(
            "%1$d%% of Linkpoint %2$s downloaded…",
            args: ["42", "v2.0.1"])
            == "42% of Linkpoint v2.0.1 downloaded…"

        return out
    }
}
