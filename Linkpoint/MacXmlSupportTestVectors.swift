import Foundation

// Mirror cycle 453 pinned vectors: XXE-hardened XML support
// (Android PR #90 / 90d3ee76 XmlSupport + XmlSupportTest, 7
// tests). Pins DOCTYPE/XXE rejection per payload shape
// (LLSD, XML-RPC response/call, grid-info, Collada),
// direct-children-only traversal, escapeXml default/quote
// modes, grid-info nil-fallback, and the Collada error
// wrapping preserved through the rewire. LLSD/XML-RPC parsing
// itself is base-owned (U-67) — those vectors pin the
// shell-side rejection/escape contract, not a shell parser.
// Pure Foundation — no socket. Run from a debug harness /
// first Xcode test target; on this VM verified by the python
// mirror in docs/MIRROR-CYCLE-453.md (no Xcode — Apple proof
// pending, UNVERIFIED-ON-APPLE).

enum MacXmlSupportTestVectors {
    static func pinnedVectors453() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias Xml = MacXmlSupport

        let xxe = { (root: String, inner: String) in
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
            + "<!DOCTYPE \(root) [\n"
            + "  <!ENTITY xxe SYSTEM \"file:///etc/passwd\">\n"
            + "]>\n" + inner
        }
        func rejected(_ xml: String) -> Bool {
            (try? Xml.parseDocument(xml: xml)) == nil
        }

        // 1. DOCTYPE/XXE rejected for every trunk payload
        // shape, plus a bare DOCTYPE (trunk
        // parseDocumentRejectsDoctypeAndXxePayloads + the
        // per-surface rejections).
        out["xxeRejectedAllShapes"] =
            rejected(xxe("llsd", "<llsd><string>&xxe;</string></llsd>"))
            && rejected(xxe(
                "methodResponse",
                "<methodResponse><params><param><value><string>&xxe;</string></value></param></params></methodResponse>"))
            && rejected(xxe(
                "methodCall",
                "<methodCall><methodName>login_to_simulator</methodName></methodCall>"))
            && rejected(xxe(
                "gridinfo",
                "<gridinfo><gridnick>&xxe;</gridnick></gridinfo>"))
            && rejected(xxe(
                "COLLADA",
                "<COLLADA version=\"1.4.1\"><asset/></COLLADA>"))
            && rejected("<!DOCTYPE root><root/>")

        // 2. Prolog scan: long prolog comment cannot push a
        // DOCTYPE past the scan (the pre-453 Collada 4096-byte
        // window residual); DOCTYPE text inside the document
        // is not a false positive.
        let padding = String(repeating: "x", count: 8192)
        out["doctypePastPrologPaddingRejected"] = rejected(
            "<?xml version=\"1.0\"?><!-- \(padding) -->"
            + "<!DOCTYPE root [<!ENTITY xxe SYSTEM \"file:///etc/passwd\">]>"
            + "<root>&xxe;</root>")
        out["doctypeInTextNotFalsePositive"] =
            (try? Xml.parseDocument(
                xml: "<root><![CDATA[<!DOCTYPE root>]]></root>")) != nil
            && !Xml.hasDoctypeInProlog("<root/>")
            && Xml.hasDoctypeInProlog(
                "  <?xml version=\"1.0\"?>\n<!-- c --><!DOCTYPE root><root/>")

        // 3. Direct-children-only traversal (trunk
        // childElementHelpersTraverseDirectChildrenOnly):
        // comments/text ignored, nested same-tag not flattened,
        // nil parent -> empty/nil.
        let traversal = try? Xml.parseDocument(xml:
            "<root>\n<!-- comment ignored -->\ntext ignored\n"
            + "<item id=\"1\"><item id=\"nested\"/></item>\n"
            + "<other>hello</other>\n<item id=\"2\"/>\n</root>")
        out["directChildrenOnly"] =
            traversal.map { root in
                Xml.childElements(root).map(\.name)
                    == ["item", "other", "item"]
                && Xml.firstChildByTag(root, "item")?
                    .attributes["id"] == "1"
                && Xml.childElementsByTag(root, "item")
                    .map { $0.attributes["id"] } == ["1", "2"]
                && Xml.firstChildByTag(root, "missing") == nil
            } == true
            && Xml.firstChildByTag(nil, "item") == nil
            && Xml.childElements(nil).isEmpty
            && Xml.childElementsByTag(nil, "item").isEmpty

        // 4. escapeXml default + quote modes, verbatim trunk
        // expectations (escapeXmlHandlesDefaultAndQuoteModes).
        out["escapeXmlModes"] =
            Xml.escapeXml("") == ""
            && Xml.escapeXml("plain text 123") == "plain text 123"
            && Xml.escapeXml("a & b <tag> \"quoted\" 'single'")
                == "a &amp; b &lt;tag&gt; \"quoted\" 'single'"
            && Xml.escapeXml(
                "a & b <tag> \"quoted\" 'single'",
                escapeQuotes: true)
                == "a &amp; b &lt;tag&gt; &quot;quoted&quot; &apos;single&apos;"

        // 5. LLSD/XML-RPC escape contract: escaped strings
        // carry no raw markup and decode back through the
        // hardened parser to the original text (trunk
        // llsdRejectsXxeAndRoundTripsEscapedStrings /
        // xmlRpcRejectsXxeAndEscapesSpecialCharacters, shell
        // half — the codecs themselves are base-owned).
        let escaped = Xml.escapeXml("value & <xml> \"quotes\" 'apos'")
        let roundTrip = try? Xml.parseDocument(
            xml: "<llsd><string>\(escaped)</string></llsd>")
        out["escapedRoundTrip"] =
            !escaped.contains("<xml>")
            && escaped.contains("&amp;")
            && escaped.contains("&lt;xml&gt;")
            && roundTrip.flatMap {
                Xml.firstChildByTag($0, "string")?.text
            } == "value & <xml> \"quotes\" 'apos'"

        // 6. Grid-info: XXE and non-XML MFA HTML fall back to
        // nil; valid gridinfo yields lowercased trimmed fields
        // (trunk loginGridInfoRejectsXxeAndFallsBackOnNonXmlHtml).
        let fields = Xml.gridInfoFields(xml:
            "<gridinfo><gridnick>osgrid</gridnick>"
            + "<gridname>OSGrid</gridname>"
            + "<login>https://login.osgrid.org/</login></gridinfo>")
        out["gridInfoFallbackAndFields"] =
            Xml.gridInfoFields(xml: xxe(
                "gridinfo",
                "<gridinfo><gridnick>&xxe;</gridnick>"
                + "<login>https://grid.example.com/</login></gridinfo>"))
                == nil
            && Xml.gridInfoFields(xml:
                "<!DOCTYPE html>\n<html><body>"
                + "<form action=\"/mfa\"></form></body></html>") == nil
            && Xml.gridInfoFields(xml: "  ") == nil
            && Xml.gridInfoFields(xml: "<notgridinfo/>") == nil
            && fields?["gridnick"] == "osgrid"
            && fields?["gridname"] == "OSGrid"
            && fields?["login"] == "https://login.osgrid.org/"

        // 7. Collada surface through the rewire: XXE rejected
        // with the preserved "Invalid Collada (.dae) XML:"
        // wrapping (trunk
        // colladaParsersRejectXxeAndPreserveConverterErrorWrapping);
        // a minimal valid Collada still parses to its root.
        var colladaError = ""
        do {
            _ = try MacColladaToGltfConverter.convert(
                daeBytes: Data(xxe(
                    "COLLADA",
                    "<COLLADA version=\"1.4.1\"><asset/></COLLADA>"
                ).utf8))
        } catch let MacColladaError.message(message) {
            colladaError = message
        } catch {
            colladaError = "wrong error type"
        }
        out["colladaXxeWrappingPreserved"] =
            colladaError.hasPrefix("Invalid Collada (.dae) XML:")
            && colladaError.contains("DOCTYPE")
        out["validXmlStillParses"] =
            (try? Xml.parseDocument(
                xml: "<COLLADA version=\"1.4.1\"><asset>"
                    + "<up_axis>Y_UP</up_axis></asset></COLLADA>"))?
                .name == "COLLADA"

        return out
    }
}
