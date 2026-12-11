import Foundation

// MARK: - XXE-hardened XML support (mirror cycle 453)
//
// macOS translation of Android PR #90 (merge f089254e, commit
// 90d3ee76): the trunk consolidated five hand-rolled XXE-hardened
// DOM parsers (LLSD, Login grid-info, XML-RPC, ColladaToGltf,
// MeshUploadEncoder) into one internal `XmlSupport` —
// disallow-doctype-decl + external-general/parameter-entities
// off + expandEntityReferences=false, direct-children-only
// traversal (`childElements` / `firstChildByTag` /
// `childElementsByTag`, nil parent -> empty/nil), and
// `escapeXml` (default & < >; opt-in " -> &quot;, ' -> &apos;).
//
// macOS audit at cycle 453:
// - CREDITED, already hardened: MacColladaToGltf pre-scanned
//   `<!DOCTYPE` and pinned `shouldResolveExternalEntities =
//   false`. Two residuals fixed here by rewiring it onto this
//   file: its pre-scan only covered the first 4096 bytes (a
//   long prolog comment could push a DOCTYPE past the window),
//   and it was a private one-off — the next XML surface would
//   have re-rolled its own.
// - CREDITED absent: Poser.swift has no XMLParser at all
//   (pose files are JSON under Application Support);
//   MacMeshUploadEncoder refuses direct Collada parsing
//   (D-UPL-8) and parses only GLB/glTF-JSON.
// - GAP closed as contract: LLSD-XML / XML-RPC / grid-info
//   parsing lives in linkpoint-base (U-67), not this shell —
//   there is no Swift-side parser to rewire. This file pins
//   the shell-side contract those surfaces must meet if/when
//   one lands here (DOCTYPE/XXE rejection per payload shape,
//   escape modes, grid-info nil-fallback field extraction),
//   verified by MacXmlSupportTestVectors. It does NOT invent
//   a second LLSD/XML-RPC implementation in the shell.
// - LIVE-WIRED: MacColladaToGltf parsing (above) and
//   MacAssetUploadSessionAdapter's LLSD-XML request builder,
//   whose private `esc` now delegates to `escapeXml`
//   (escapeQuotes: true — same & < > " output as before, plus
//   ' -> &apos;, which is semantically identical in element
//   text and decodes to the same string server-side).
//
// macOS parameters: desktop shell, files arrive via
// drag-and-drop / open panels / grid responses — all untrusted
// input, same hardening as the trunk, expressed with
// Foundation XMLParser (no DOM DocumentBuilder on Apple
// platforms). No Xcode on this VM — Apple proof pending,
// UNVERIFIED-ON-APPLE.

enum MacXmlError: Error, Equatable {
    case message(String)
}

enum MacXmlSupport {

    // MARK: Parsing

    /// Parse XML bytes into the shell DOM (`MacXmlElement`).
    /// Rejects any DOCTYPE in the prolog (the trunk's
    /// `disallow-doctype-decl` — this is what stops external
    /// entities, parameter entities, and entity-expansion
    /// before the parser ever sees them) and never resolves
    /// external entities (`shouldResolveExternalEntities =
    /// false`, the trunk's external-*-entities=false +
    /// expandEntityReferences=false).
    static func parseDocument(_ bytes: Data) throws -> MacXmlElement {
        if hasDoctypeInProlog(bytes) {
            throw MacXmlError.message(
                "DOCTYPE declarations are not allowed")
        }
        let parser = XMLParser(data: bytes)
        let delegate = Delegate()
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        guard parser.parse() else {
            let detail = parser.parserError?.localizedDescription
                ?? "parse error"
            throw MacXmlError.message(detail)
        }
        guard let root = delegate.root else {
            throw MacXmlError.message("empty document")
        }
        return root
    }

    static func parseDocument(xml: String) throws -> MacXmlElement {
        try parseDocument(Data(xml.utf8))
    }

    /// True when a `<!DOCTYPE` appears in the prolog — before
    /// the root element start-tag, which is the only place
    /// XML allows one. Scanning the prolog (not a fixed byte
    /// window, not the whole document) means a long prolog
    /// comment cannot hide a DOCTYPE, and `<!DOCTYPE` inside
    /// element text/CDATA/comments after the root is not a
    /// false positive. Malformed prologs return false and let
    /// XMLParser report the real error. UTF-16 payloads (BOM
    /// FF FE / FE FF) are decoded before scanning so the
    /// ASCII scan cannot be evaded by encoding.
    static func hasDoctypeInProlog(_ bytes: Data) -> Bool {
        let text: String
        if bytes.count >= 2,
           (bytes[0] == 0xFF && bytes[1] == 0xFE)
            || (bytes[0] == 0xFE && bytes[1] == 0xFF) {
            text = String(decoding: bytes, as: UTF16.self)
        } else {
            text = String(decoding: bytes, as: UTF8.self)
        }
        return hasDoctypeInProlog(text)
    }

    static func hasDoctypeInProlog(_ xml: String) -> Bool {
        var rest = Substring(xml)
        // Strip a decoded BOM if present.
        if rest.hasPrefix("\u{FEFF}") { rest = rest.dropFirst() }
        while true {
            rest = rest.drop(while: { $0.isWhitespace })
            if rest.hasPrefix("<?") {
                guard let end = rest.range(of: "?>") else {
                    return false
                }
                rest = rest[end.upperBound...]
            } else if rest.hasPrefix("<!--") {
                guard let end = rest.range(of: "-->") else {
                    return false
                }
                rest = rest[end.upperBound...]
            } else if rest.lowercased().hasPrefix("<!doctype") {
                return true
            } else {
                // Root element start (or malformed input the
                // parser will reject): no DOCTYPE in prolog.
                return false
            }
        }
    }

    // MARK: Direct-children traversal (trunk XmlSupport)

    /// Direct child elements only — text/comment nodes are not
    /// represented in this DOM, nested descendants are not
    /// flattened in. Nil parent -> empty (trunk semantics).
    static func childElements(
        _ parent: MacXmlElement?
    ) -> [MacXmlElement] {
        parent?.children ?? []
    }

    static func firstChildByTag(
        _ parent: MacXmlElement?, _ tag: String
    ) -> MacXmlElement? {
        parent?.children.first { $0.name == tag }
    }

    static func childElementsByTag(
        _ parent: MacXmlElement?, _ tag: String
    ) -> [MacXmlElement] {
        parent?.children.filter { $0.name == tag } ?? []
    }

    // MARK: Escaping (trunk XmlSupport.escapeXml, verbatim)

    /// Default escapes & < > only; `escapeQuotes` additionally
    /// escapes " -> &quot; and ' -> &apos;. Single pass, so
    /// already-escaped input double-escapes exactly as the
    /// trunk's does.
    static func escapeXml(
        _ text: String, escapeQuotes: Bool = false
    ) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for c in text {
            switch c {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += escapeQuotes ? "&quot;" : "\""
            case "'": out += escapeQuotes ? "&apos;" : "'"
            default: out.append(c)
            }
        }
        return out
    }

    // MARK: Grid-info contract (trunk LoginClient, subset)

    /// Field extraction half of the trunk's
    /// `parseGridInfoXml`: nil on empty input, on any parse
    /// failure (including XXE/DOCTYPE payloads and non-XML
    /// HTML such as an MFA page), and on a root that is not
    /// `gridinfo` (case-insensitive); otherwise direct-child
    /// fields keyed by lowercased tag, values trimmed.
    /// CONTRACT ONLY: grid-info fetching/login-URL validation
    /// is base-owned (U-67) and not wired in this shell; this
    /// pins the XXE + fallback semantics a future shell-side
    /// surface must keep. No protocol behaviour invented —
    /// field semantics copied from the trunk.
    static func gridInfoFields(xml: String) -> [String: String]? {
        let trimmed = xml.trimmingCharacters(
            in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        guard let root = try? parseDocument(xml: trimmed),
              root.name.lowercased() == "gridinfo" else {
            return nil
        }
        var fields: [String: String] = [:]
        for child in childElements(root) {
            fields[child.name.lowercased()] = child.text
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return fields
    }

    // MARK: DOM builder

    private final class Delegate: NSObject, XMLParserDelegate {
        var root: MacXmlElement?
        private var stack: [MacXmlElement] = []

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String: String] = [:]
        ) {
            let element = MacXmlElement(
                name: elementName, attributes: attributeDict)
            if let parent = stack.last {
                parent.children.append(element)
            } else {
                root = element
            }
            stack.append(element)
        }

        func parser(
            _ parser: XMLParser, foundCharacters string: String
        ) {
            stack.last?.text.append(string)
        }

        func parser(
            _ parser: XMLParser,
            didEndElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?
        ) {
            _ = stack.popLast()
        }
    }
}
