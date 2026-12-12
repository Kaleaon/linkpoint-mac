import Foundation

// MARK: - Localization restore + guardrail expansion (mirror 486)
//
// Android PR #223 "Restore localized UI strings and expand
// localization unit test guardrail" (merge
// 47ac9a4cd8fc40869419410c1b33a12edc70d389, feature head
// 0b3f86ed7a0e4e0420a8c0c20b716e82e4ad4709, base
// 8741f096f50939599249590c0d18e82c3193a3e1; 6 files in the final
// diff: InfoScreens.kt 1/1, ObjectBuySheet.kt +46/-16,
// UpdateGate.kt +23/-25, strings_commerce.xml +21,
// strings_shell.xml +20, UiLocalizationCoverageTest.kt +175/-15).
//
// Semantics: (1) object-purchase copy extracted to
// commerce_object_buy_* keys (close-preview a11y, contents
// loading/unavailable/plural-count, empty-contents pair, delivery
// trio + Purchased Contents folder fallback, cancel, processing,
// confirm, purchased, insufficient-short, disconnected, failed),
// numbered positional specifiers, one/other plurals; (2) self-
// update copy extracted to shell_update_* keys (available /
// downloading / permission / failed dialogs + Settings row);
// (3) landmark-teleport confirm repointed from
// commerce_grid_search_teleport to social_info_teleport;
// (4) guardrail: coverage scan widened from viewer/ui to the
// whole viewer tree (>= 95% floor, PR body 97.89% = 881/900),
// zero non-exempt hardcoded Text literals on InfoScreens /
// GridSplashPanel / ObjectBuySheet / UpdateGate, and a <= 488
// ratchet on hardcoded literals in wrapper composables
// (ThemedSwitchRow/RadioRow/SectionTitle/HudChip), contentDescription
// and showSnackbar, via extractCallArgs/splitTopLevelArgs.
//
// Credited prior mac work, not duplicated: 457A
// MacLocalizationPolicy (catalog/coverage/plurals/format/fallback,
// PR #115) and 458 MacLocalizationCallSites (1,858-key catalog,
// 99.94% coverage) already carry the whole-tree guardrail and the
// menu/Settings surfaces. The genuine mac gap #223 exposes: the
// buy sheet and update gate landed AFTER the 458 extraction, so
// their SwiftUI literals (Close purchase preview, Update
// available, …) are absent from Localizable.xcstrings, and their
// helper-returned strings (MacObjectBuySheetLogic.contentsLabel /
// deliverySummary / confirmLabel / purchasedMessage /
// feedbackText) reach Text(String)/Button(String) verbatim —
// never LocalizedStringKey lookups. This file pins the restored
// key set, adds the missing catalog entries (literal keys wire
// existing SwiftUI sites immediately; dot keys serve the helper
// strings via String(localized:)), and ports the guardrail
// expansion in macOS parameters: menu bar, multi-window alerts,
// Settings pane, .help tooltips, accessibilityLabel/Hint,
// CommandMenu titles, status-line messages — mouse + keyboard,
// Return/Escape, Cmd-, for Settings. Never an iOS copy, never
// Android install-permission copy (macOS: Open Installer / Show
// in Finder, cycle 76). No Xcode here: UNVERIFIED-ON-APPLE.

/// One restored catalog entry. Dot keys use numbered positional
/// specifiers (%1$s / %1$d / %1$d%%) so translations may reorder;
/// literal keys are the SwiftUI source strings themselves (%@).
struct MacRestoredString486: Equatable {
    let key: String
    let english: String
    /// Expected positional argument types, 1-based order.
    let argumentTypes: [Character]

    var isLiteralKey: Bool { key == english }
}

enum MacLocalizationRestorePolicy486 {

    // MARK: Restored entries (en source; fr/ja owed, fallback en)

    /// Literal keys pinned for Localizable.xcstrings (9 added
    /// this cycle; the downloading-progress literal was already
    /// catalogued): existing SwiftUI call sites in
    /// MacObjectBuySheet / MacUpdateGateView resolve through
    /// them with no code change.
    static let literalKeys: [MacRestoredString486] = [
        .init(key: "Close purchase preview",
              english: "Close purchase preview", argumentTypes: []),
        .init(key: "Loading object contents…",
              english: "Loading object contents…", argumentTypes: []),
        .init(key: "Sale type: %@ · ",
              english: "Sale type: %@ · ", argumentTypes: ["@"]),
        .init(key: "Your balance: ",
              english: "Your balance: ", argumentTypes: []),
        .init(key: "Remaining: ",
              english: "Remaining: ", argumentTypes: []),
        .init(key: "Update available",
              english: "Update available", argumentTypes: []),
        .init(key: "Downloading update",
              english: "Downloading update", argumentTypes: []),
        .init(key: "Update downloaded",
              english: "Update downloaded", argumentTypes: []),
        .init(key: "Update failed",
              english: "Update failed", argumentTypes: []),
        .init(key: "Downloading Linkpoint %@ — %@%%.",
              english: "Downloading Linkpoint %@ — %@%%.",
              argumentTypes: ["@", "@"]),
    ]

    /// Dot keys for helper-returned / whole-sentence strings.
    /// Commerce wording matches Android #223 exactly; update
    /// wording is the macOS translation (installer/Finder, whole
    /// sentences instead of Android's permission dialog and
    /// mac's previous string concatenation fragments).
    static let dotKeys: [MacRestoredString486] = [
        .init(key: "commerce.object_buy.contents_loading",
              english: "Contents (loading…)", argumentTypes: []),
        .init(key: "commerce.object_buy.contents_unavailable",
              english: "Contents (unavailable)", argumentTypes: []),
        .init(key: "commerce.object_buy.no_contained_items",
              english: "No contained items reported for this object.",
              argumentTypes: []),
        .init(key: "commerce.object_buy.no_extra_items",
              english: "No extra items inside; purchases the object itself.",
              argumentTypes: []),
        .init(key: "commerce.object_buy.delivery_original",
              english: "Transfers original object in-world",
              argumentTypes: []),
        .init(key: "commerce.object_buy.delivery_contents",
              english: "Delivers live to \"%1$s\" folder",
              argumentTypes: ["s"]),
        .init(key: "commerce.object_buy.purchased_contents_folder",
              english: "Purchased Contents", argumentTypes: []),
        .init(key: "commerce.object_buy.delivery_received_items",
              english: "Delivers live to Received Items folder",
              argumentTypes: []),
        .init(key: "commerce.object_buy.processing",
              english: "Processing…", argumentTypes: []),
        .init(key: "commerce.object_buy.confirm",
              english: "Confirm Buy %1$s", argumentTypes: ["s"]),
        .init(key: "commerce.object_buy.purchased",
              english: "Purchased %1$s (%2$s)",
              argumentTypes: ["s", "s"]),
        .init(key: "commerce.object_buy.insufficient_balance_short",
              english: "Insufficient balance (have L$%1$d, need L$%2$d).",
              argumentTypes: ["d", "d"]),
        .init(key: "commerce.object_buy.disconnected",
              english: "Not connected to simulator.",
              argumentTypes: []),
        .init(key: "commerce.object_buy.failed",
              english: "Purchase failed.", argumentTypes: []),
        .init(key: "shell.update.available_body",
              english: "Linkpoint %1$s is ready to install. You're on v%2$s. The new build downloads from the project's GitHub releases — open the installer when it arrives; your settings are kept.",
              argumentTypes: ["s", "s"]),
        .init(key: "shell.update.downloading_progress",
              english: "%1$d%% of Linkpoint %2$s downloaded…",
              argumentTypes: ["d", "s"]),
        .init(key: "shell.update.downloaded_body",
              english: "Linkpoint %1$s is downloaded and verified. Open the installer to install it — your settings are kept.",
              argumentTypes: ["s"]),
        .init(key: "shell.update.settings_explanation",
              english: "Linkpoint checks GitHub for a newer release at launch, at most once every six hours. A newer release downloads its disk image or installer package with size and SHA-256 verification, then waits for you to open the installer — nothing installs on its own.",
              argumentTypes: []),
        // Landmark-teleport confirm (#223 InfoScreens repoint):
        // one shared Teleport verb, not a commerce/grid-search key.
        .init(key: "social.info.teleport",
              english: "Teleport", argumentTypes: []),
    ]

    /// Contents-count plural (Android
    /// commerce_object_buy_contents_count, one/other). Catalog
    /// form uses %lld; policy form keeps %1$d for the 457A
    /// formatter. Locales with more CLDR categories add their
    /// variations in the catalog — one/other is the en floor.
    static let contentsCountPlural = MacPluralEntry(
        key: "commerce.object_buy.contents_count", domain: .commerce,
        one: "Contents (%1$d item)", other: "Contents (%1$d items)")

    static var allEntries: [MacRestoredString486] {
        literalKeys + dotKeys
    }

    /// Catalog guardrail for the restored set: no duplicate keys,
    /// no unnumbered specifiers in dot-key values, declared
    /// argument types match the value's positional specifiers.
    static func entryIssues(
        _ entries: [MacRestoredString486] = allEntries
    ) -> [String] {
        var issues: [String] = []
        let dupes = MacLocalizationPolicy.duplicateIds(
            entries.map { (kind: "string", key: $0.key) })
        issues += dupes.map { "duplicate:\($0)" }
        for entry in entries where !entry.isLiteralKey {
            if MacLocalizationPolicy.hasUnnumberedFormatSpecifier(
                entry.english) {
                issues.append("\(entry.key):unnumbered-format")
            }
            let found = MacLocalizationPolicy
                .positionalArguments(in: entry.english)
                .sorted { $0.index < $1.index }
                .map { $0.type }
            if found != entry.argumentTypes {
                issues.append("\(entry.key):argument-mismatch")
            }
        }
        issues += MacLocalizationPolicy.pluralIssues([contentsCountPlural])
        return issues
    }

    // MARK: Object-buy surface policy

    enum ContentsState: Equatable {
        case loading
        case unavailable
        case count(Int)
    }

    /// Contents header state. Android #223 shows the count
    /// whenever contents != nil, hiding a contents error behind a
    /// stale list; mac policy (defect not copied): an error wins
    /// over a stale count, loading only when neither is known.
    static func contentsState(count: Int?, hasError: Bool) -> ContentsState {
        if hasError { return .unavailable }
        if let count { return .count(max(0, count)) }
        return .loading
    }

    static func contentsKey(_ state: ContentsState) -> String {
        switch state {
        case .loading: return "commerce.object_buy.contents_loading"
        case .unavailable: return "commerce.object_buy.contents_unavailable"
        case .count: return contentsCountPlural.key
        }
    }

    /// English contents header via the pinned entries (host swaps
    /// in String(localized:) values; the key choice is the policy).
    static func contentsText(count: Int?, hasError: Bool) -> String {
        switch contentsState(count: count, hasError: hasError) {
        case .loading: return "Contents (loading…)"
        case .unavailable: return "Contents (unavailable)"
        case .count(let n):
            return MacLocalizationPolicy.format(
                contentsCountPlural.text(forCount: n),
                args: [String(n)])
        }
    }

    static func emptyContentsKey(saleType: Int) -> String {
        saleType == 3
            ? "commerce.object_buy.no_contained_items"
            : "commerce.object_buy.no_extra_items"
    }

    /// Delivery line key + folder argument (saleType 1 original,
    /// 3 contents into the named folder, else Received Items).
    /// Blank/whitespace object name falls back to the localized
    /// Purchased Contents folder name.
    static func delivery(saleType: Int, objectName: String)
        -> (key: String, folder: String?) {
        switch saleType {
        case 1:
            return ("commerce.object_buy.delivery_original", nil)
        case 3:
            let trimmed = objectName
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return ("commerce.object_buy.delivery_contents",
                    trimmed.isEmpty ? "Purchased Contents" : objectName)
        default:
            return ("commerce.object_buy.delivery_received_items", nil)
        }
    }

    static func confirmKey(submitting: Bool) -> String {
        submitting
            ? "commerce.object_buy.processing"
            : "commerce.object_buy.confirm"
    }

    enum BuyFeedback: Equatable {
        case purchased(name: String, price: String)
        case insufficientShort(balance: Int, price: Int)
        case invalidSale(reason: String)
        case disconnected
        case failed(message: String?)
    }

    /// Feedback key for a buy outcome; nil means show the raw
    /// server/exception reason (invalid sale, or a failure that
    /// carries its own message) — never invent copy for it.
    static func feedbackKey(_ feedback: BuyFeedback) -> String? {
        switch feedback {
        case .purchased: return "commerce.object_buy.purchased"
        case .insufficientShort:
            return "commerce.object_buy.insufficient_balance_short"
        case .invalidSale: return nil
        case .disconnected: return "commerce.object_buy.disconnected"
        case .failed(let message):
            return message == nil ? "commerce.object_buy.failed" : nil
        }
    }

    // MARK: Self-update surface policy (macOS translation)

    enum UpdateSurface: Equatable {
        case available, downloading, downloaded, failed, settingsRow
    }

    /// Alert title literal key per state (Settings row has none).
    static func updateTitleKey(_ surface: UpdateSurface) -> String? {
        switch surface {
        case .available: return "Update available"
        case .downloading: return "Downloading update"
        case .downloaded: return "Update downloaded"
        case .failed: return "Update failed"
        case .settingsRow: return nil
        }
    }

    /// Button literal keys per state, default first. macOS set:
    /// no Android install-permission/Open-Settings pair — the
    /// downloaded state offers Open Installer / Show in Finder.
    /// "Cancel" is the one shared key (Android #223 duplicated it
    /// as commerce_object_buy_cancel; defect not copied).
    static func updateButtonKeys(_ surface: UpdateSurface) -> [String] {
        switch surface {
        case .available:
            return ["Update now", "Skip this version", "Later"]
        case .downloading:
            return ["Please wait"]
        case .downloaded:
            return ["Open Installer", "Show in Finder", "Later"]
        case .failed:
            return ["Retry", "Dismiss"]
        case .settingsRow:
            return ["Check for Updates"]
        }
    }

    /// Downloading alert is not dismissible while in flight
    /// (Android onDismissRequest = {}); Escape/Return behaviour
    /// follows the standard macOS alert for the other states.
    static func updateDismissible(_ surface: UpdateSurface) -> Bool {
        surface != .downloading
    }

    // MARK: Guardrail expansion (whole tree + ratchet)

    /// Coverage scan scope after #223: the whole shell tree, not
    /// only the UI folder (Android viewer/ui -> viewer; mac
    /// Linkpoint/ entire). Floor stays the 457A 95%.
    static let coverageScanScope = "Linkpoint/"
    static let minimumCoverage = MacLocalizationPolicy.minimumCoverage

    /// Surfaces held to zero non-exempt hardcoded literals
    /// (Android InfoScreens/GridSplashPanel/ObjectBuySheet/
    /// UpdateGate; mac equivalents by role).
    static let zeroHardcodedSurfaces = [
        "MacInventoryView.swift",
        "LoginView.swift",
        "MacObjectBuySheet.swift",
        "MacUpdateGateView.swift",
    ]

    /// Wrapper/a11y/status call kinds under the ratchet (Android
    /// ThemedSwitchRow/RadioRow/SectionTitle/HudChip +
    /// contentDescription + showSnackbar; mac parameters).
    static let ratchetKinds = [
        "Toggle", "Picker", "Section", "help",
        "accessibilityLabel", "accessibilityHint",
        "CommandMenu", "navigationTitle", "alert", "statusMessage",
    ]

    /// Ratchet verdict: count at or under the ceiling passes;
    /// the ceiling may only move down (a raised ceiling is a
    /// regression even if the count fits under it). Android
    /// pinned 488 in one step; mac pins the rule, the host scan
    /// supplies the measured count/ceiling pair.
    static func ratchetPasses(count: Int, ceiling: Int,
                              previousCeiling: Int) -> Bool {
        ceiling <= previousCeiling && count <= ceiling
    }

    /// Argument lists of every `name(...)` call in source,
    /// skipping `func name` declarations, string literals, and
    /// // + /* */ comments (Android's extractor skipped neither
    /// comments nor triple-quoted strings — defect not copied;
    /// triple-quoted bodies are treated as one string here).
    static func extractCallArgs(_ src: String, callName: String)
        -> [String] {
        let chars = Array(src)
        var results: [String] = []
        var i = 0
        while i < chars.count {
            if let skipped = skipNonCode(chars, at: i) {
                i = skipped
                continue
            }
            if matchesCall(chars, at: i, name: callName) {
                let open = i + callName.count
                var j = open
                while j < chars.count, chars[j].isWhitespace { j += 1 }
                if j < chars.count, chars[j] == "(",
                   !isDeclaration(chars, before: i) {
                    if let (args, end) = balancedArgs(chars, open: j) {
                        results.append(args)
                        i = end
                        continue
                    }
                }
            }
            i += 1
        }
        return results
    }

    /// Split an argument list on top-level commas only (nested
    /// parens/brackets/braces and string literals protected).
    static func splitTopLevelArgs(_ argStr: String) -> [String] {
        let chars = Array(argStr)
        var args: [String] = []
        var depth = 0
        var start = 0
        var i = 0
        while i < chars.count {
            if let skipped = skipNonCode(chars, at: i) {
                i = skipped
                continue
            }
            switch chars[i] {
            case "(", "[", "{": depth += 1
            case ")", "]", "}": depth -= 1
            case "," where depth == 0:
                args.append(String(chars[start..<i])
                    .trimmingCharacters(in: .whitespacesAndNewlines))
                start = i + 1
            default: break
            }
            i += 1
        }
        let tail = String(chars[start...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { args.append(tail) }
        return args.filter { !$0.isEmpty }
    }

    /// First string-literal argument of a call, if it is a plain
    /// literal (named `label: "…"` or positional `"…"`); nil for
    /// expressions/interpolated keys the catalog cannot hold.
    static func firstLiteralArgument(_ argList: String) -> String? {
        guard let first = splitTopLevelArgs(argList).first else {
            return nil
        }
        var text = first
        if let colon = text.firstIndex(of: ":"),
           !text.hasPrefix("\"") {
            text = String(text[text.index(after: colon)...])
                .trimmingCharacters(in: .whitespaces)
        }
        guard text.hasPrefix("\""), text.hasSuffix("\""),
              text.count >= 2 else { return nil }
        return String(text.dropFirst().dropLast())
    }

    /// Zero-hardcoded verdict for one target surface: every
    /// first-literal argument of the scanned kinds must be
    /// exempt (457A list) or present in the catalog key set.
    /// Returns the offending literals, sorted, de-duplicated.
    static func hardcodedOffenders(
        source: String, catalogKeys: Set<String>,
        kinds: [String] = ["Text", "Button", "help",
                           "accessibilityLabel", "alert"]
    ) -> [String] {
        var offenders: Set<String> = []
        for kind in kinds {
            for args in extractCallArgs(source, callName: kind) {
                guard let literal = firstLiteralArgument(args),
                      MacLocalizationPolicy
                        .isNonExemptEnglishLiteral(literal),
                      !catalogKeys.contains(literal)
                else { continue }
                offenders.insert(literal)
            }
        }
        return offenders.sorted()
    }

    // MARK: Scanner internals

    /// Index just past a string/comment starting at `i`, or nil.
    private static func skipNonCode(_ chars: [Character], at i: Int)
        -> Int? {
        if chars[i] == "/", i + 1 < chars.count {
            if chars[i + 1] == "/" {
                var j = i + 2
                while j < chars.count, chars[j] != "\n" { j += 1 }
                return j
            }
            if chars[i + 1] == "*" {
                var j = i + 2
                while j + 1 < chars.count,
                      !(chars[j] == "*" && chars[j + 1] == "/") {
                    j += 1
                }
                return min(j + 2, chars.count)
            }
        }
        if chars[i] == "\"" {
            if i + 2 < chars.count, chars[i + 1] == "\"",
               chars[i + 2] == "\"" {
                var j = i + 3
                while j + 2 < chars.count,
                      !(chars[j] == "\"" && chars[j + 1] == "\""
                        && chars[j + 2] == "\"") {
                    j += 1
                }
                return min(j + 3, chars.count)
            }
            var j = i + 1
            while j < chars.count {
                if chars[j] == "\\" { j += 2; continue }
                if chars[j] == "\"" { return j + 1 }
                j += 1
            }
            return chars.count
        }
        return nil
    }

    private static func matchesCall(_ chars: [Character], at i: Int,
                                    name: String) -> Bool {
        let nameChars = Array(name)
        guard i + nameChars.count <= chars.count else { return false }
        for k in nameChars.indices where chars[i + k] != nameChars[k] {
            return false
        }
        if i > 0 {
            let prev = chars[i - 1]
            if prev.isLetter || prev.isNumber || prev == "_" {
                return false
            }
        }
        return true
    }

    private static func isDeclaration(_ chars: [Character],
                                      before i: Int) -> Bool {
        var j = i - 1
        while j >= 0, chars[j].isWhitespace { j -= 1 }
        let word = ["c", "n", "u", "f"] as [Character]
        for k in word.indices {
            guard j - k >= 0, chars[j - k] == word[k] else {
                return false
            }
        }
        return true
    }

    private static func balancedArgs(_ chars: [Character], open: Int)
        -> (String, Int)? {
        var depth = 0
        var i = open
        while i < chars.count {
            if let skipped = skipNonCode(chars, at: i) {
                i = skipped
                continue
            }
            if chars[i] == "(" { depth += 1 }
            if chars[i] == ")" {
                depth -= 1
                if depth == 0 {
                    return (String(chars[(open + 1)..<i]), i + 1)
                }
            }
            i += 1
        }
        return nil
    }
}
