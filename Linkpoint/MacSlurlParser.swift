import Foundation

// MARK: - SLurl link + coordinate parsing (mirror cycle 74)
//
// Pure-Swift translation of the trunk's landed `SlurlParser.kt`
// (Kaleaon/Linkpoint-Android remote main `9fc18230`, merge of PR #4,
// "Parse SLurl links and coordinates in login and teleport flows",
// 2026-12-02T19:23:16Z; blob
// `f7bc67808c29c96a9247809cf05f33bb62a702c9`, 262 lines), modeled
// after the official viewer `llslurl.cpp`. The trunk's test
// vectors (`ToolsTest.kt`, blob
// `d32a71d61d182d35ef81cc8369397f04ea9fccb0`) are the behaviour
// contract — see the R1a vectors in `cycle74-macos-vectors.py`.
//
// The parser is pure Foundation: no base framework, no session,
// no network. It parses the same forms the trunk does:
//   * `secondlife://`, `sl://` (incl. `secondlife:///app/teleport/…`
//     and `…/app/worldmap/…`), `hop://` (grid host + region),
//   * `https://maps.secondlife.com/secondlife/…`,
//     `https://(www.)slurl.com/secondlife/…`,
//   * `uri:Region&x&y&z` login start URIs,
//   * `Region/x/y/z` coordinate strings and plain region names.
// Coordinate clamps (x/y 0...255, z 0...4095) and defaults
// (128/128/30) are the trunk's, verbatim.
//
// macOS parameters: this file is the shell-local parser. The
// trunk keeps it in shared core (`core/tools`); the macOS
// shell-local copy exists because base-seed is read-only this
// cycle (U-67 in flight, Session 2 flag) — moving it into
// linkpoint-base commonMain is recorded as a base follow-up in
// docs/SLURL-MACOS.md, not done here. No iOS code is involved:
// the iOS shell has its own parser to write, in its own repo.
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): none beyond the shared
// module-name pins — this file imports Foundation only, uses no
// platform API surface, and its `NSRegularExpression` patterns
// are the trunk's `Regex` literals, re-spelled.

/// Parsed destination from a Second Life / OpenSim SLurl, a
/// `uri:Region&x&y&z` login start location, or a `Region/x/y/z` /
/// plain region string. Mirrors trunk `SlurlDestination`.
struct MacSlurlDestination: Equatable, Hashable, Identifiable {
    var region: String
    var x: Int = MacSlurlParser.defaultX
    var y: Int = MacSlurlParser.defaultY
    var z: Int = MacSlurlParser.defaultZ
    var gridHost: String? = nil

    /// Stable identity for `.sheet(item:)` — the coordinate path
    /// plus the grid host (empty for Second Life links).
    var id: String { toCoordinatePath() + "|" + (gridHost ?? "") }

    /// Login `start` parameter format, validated through base
    /// `LoginClient.normalizeStart` (base-seed
    /// `src/commonMain/kotlin/app/linkpoint/core/login/Login.kt:189`:
    /// `uri:` + region + `&`-joined coords, defaults 128/128/30).
    func toStartLocationUri() -> String {
        "uri:\(region)&\(x)&\(y)&\(z)"
    }

    func toDisplayLabel() -> String { "\(region) (\(x), \(y), \(z))" }

    func toCoordinatePath() -> String { "\(region)/\(x)/\(y)/\(z)" }
}

/// Pure-Swift SLurl and coordinate string parser. Mirrors trunk
/// `SlurlParser` exactly, including its rejections: `parseUrl`
/// accepts only genuine SLurl links (plain region names return
/// nil, so external deep links never fire on them); `parse`
/// additionally accepts `uri:` starts, coordinate strings, and
/// plain region names, and rejects any other URI scheme rather
/// than misreading it as a region.
enum MacSlurlParser {
    static let defaultX = 128
    static let defaultY = 128
    static let defaultZ = 30
    static let minXY = 0
    static let maxXY = 255
    static let minZ = 0
    static let maxZ = 4095

    private static let regionNamePattern = "^[\\w .'-]{1,64}$"
    private static let hostAuthorityPattern = "^(\\[[0-9a-fA-F:]+\\]|[A-Za-z0-9.-]+)(:\\d{1,5})?$"
    private static let webSlurlHosts: Set<String> = [
        "maps.secondlife.com",
        "slurl.com",
        "www.slurl.com",
    ]

    private static let regionNameRegex = try? NSRegularExpression(pattern: regionNamePattern)
    private static let hostAuthorityRegex = try? NSRegularExpression(pattern: hostAuthorityPattern)

    private static func matches(_ regex: NSRegularExpression?, _ value: String) -> Bool {
        guard let regex else { return false }
        let range = NSRange(value.startIndex..., in: value)
        return regex.firstMatch(in: value, range: range) != nil
    }

    /// Strictly parses explicit SLurl link schemes
    /// (`secondlife://`, `sl://`, `hop://`,
    /// `http(s)://maps.secondlife.com/secondlife/`,
    /// `http(s)://(www.)slurl.com/secondlife/`). Rejects plain
    /// region names so external deep links only trigger on
    /// genuine SLurl links.
    static func parseUrl(_ rawUrl: String) -> MacSlurlDestination? {
        let url = rawUrl.trimmingCharacters(in: .whitespaces)
        if url.isEmpty { return nil }
        let stripped = stripQueryAndFragment(url)
        let lower = stripped.lowercased()
        if lower.hasPrefix("secondlife://") {
            return parseViewerScheme(String(stripped.dropFirst("secondlife://".count)))
        }
        if lower.hasPrefix("sl://") {
            return parseViewerScheme(String(stripped.dropFirst("sl://".count)))
        }
        if lower.hasPrefix("hop://") {
            return parseHopScheme(String(stripped.dropFirst("hop://".count)))
        }
        if lower.hasPrefix("https://") {
            return parseWebMapScheme(String(stripped.dropFirst("https://".count)))
        }
        if lower.hasPrefix("http://") {
            return parseWebMapScheme(String(stripped.dropFirst("http://".count)))
        }
        return nil
    }

    /// Parses any SLurl link supported by `parseUrl`,
    /// `uri:Region&x&y&z` login start URIs, `Region/x/y/z`
    /// coordinate strings, and plain region names.
    static func parse(_ rawInput: String) -> MacSlurlDestination? {
        let input = rawInput.trimmingCharacters(in: .whitespaces)
        if input.isEmpty { return nil }

        if let dest = parseUrl(input) { return dest }

        if input.lowercased().hasPrefix("uri:") {
            return parseStartUri(String(input.dropFirst("uri:".count)))
        }

        // Reject any other URI schemes (e.g. https://example.com,
        // javascript:, mailto:) rather than misinterpreting them
        // as region names.
        if input.contains(":") { return nil }

        let clean = stripQueryAndFragment(input)
            .trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if clean.isEmpty { return nil }
        return parseRegionSegments(clean.split(separator: "/", omittingEmptySubsequences: false).map(String.init), gridHost: nil)
    }

    /// Maps a known SLurl/hop grid authority to a built-in grid
    /// key, if recognized. The keys are the trunk's
    /// `Grid.byKey` keys, which the macOS shell's
    /// `LinkpointGrid.key` mirrors (`agni` / `aditi` /
    /// `osgrid` / `kitely`).
    static func matchKnownGridKey(_ gridHost: String?) -> String? {
        guard let host = gridHost?.split(separator: ":", maxSplits: 1).first
            .map(String.init)?.trimmingCharacters(in: .whitespaces).lowercased(),
            !host.isEmpty else { return nil }
        if host == "osgrid.org" || host.hasSuffix(".osgrid.org") { return "osgrid" }
        if host == "kitely.com" || host.hasSuffix(".kitely.com") { return "kitely" }
        if host.contains("aditi.lindenlab.com") { return "aditi" }
        if host.contains("agni.lindenlab.com") || host.hasSuffix(".secondlife.com") { return "agni" }
        return nil
    }

    private static func parseViewerScheme(_ body: String) -> MacSlurlDestination? {
        let trimmed = body.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return nil }

        // Handle secondlife:///app/... and secondlife://app/...
        let normalizedApp = String(trimmed.drop(while: { $0 == "/" }))
        if normalizedApp.lowercased().hasPrefix("app/") {
            let afterApp = String(normalizedApp.dropFirst("app/".count))
            let locationRemainder: String
            if afterApp.lowercased().hasPrefix("teleport/") {
                locationRemainder = String(afterApp.dropFirst("teleport/".count))
            } else if afterApp.lowercased().hasPrefix("worldmap/") {
                locationRemainder = String(afterApp.dropFirst("worldmap/".count))
            } else {
                return nil
            }
            let clean = locationRemainder.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if clean.isEmpty { return nil }
            return parseRegionSegments(clean.split(separator: "/", omittingEmptySubsequences: false).map(String.init), gridHost: nil)
        }

        let clean = normalizedApp.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if clean.isEmpty { return nil }
        let segments = clean.split(separator: "/", omittingEmptySubsequences: false).map(String.init)

        // Support grid-qualified viewer SLurls like
        // secondlife://util.aditi.lindenlab.com/secondlife/Region/x/y/z
        if segments.count >= 3,
           segments[1].lowercased() == "secondlife",
           matches(hostAuthorityRegex, segments[0]),
           segments[0].contains(".") {
            return parseRegionSegments(Array(segments.dropFirst(2)), gridHost: segments[0])
        }

        return parseRegionSegments(segments, gridHost: nil)
    }

    private static func parseHopScheme(_ body: String) -> MacSlurlDestination? {
        guard let slash = body.firstIndex(of: "/"),
              slash != body.startIndex,
              body.index(after: slash) != body.endIndex else { return nil }
        let host = String(body[..<slash]).trimmingCharacters(in: .whitespaces)
        guard matches(hostAuthorityRegex, host) else { return nil }

        let remainder = String(body[body.index(after: slash)...])
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if remainder.isEmpty { return nil }

        if remainder.lowercased().hasPrefix("app/") {
            let afterApp = String(remainder.dropFirst("app/".count))
            let locationRemainder: String
            if afterApp.lowercased().hasPrefix("teleport/") {
                locationRemainder = String(afterApp.dropFirst("teleport/".count))
            } else if afterApp.lowercased().hasPrefix("worldmap/") {
                locationRemainder = String(afterApp.dropFirst("worldmap/".count))
            } else {
                return nil
            }
            let clean = locationRemainder.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if clean.isEmpty { return nil }
            return parseRegionSegments(clean.split(separator: "/", omittingEmptySubsequences: false).map(String.init), gridHost: host)
        }

        return parseRegionSegments(remainder.split(separator: "/", omittingEmptySubsequences: false).map(String.init), gridHost: host)
    }

    private static func parseWebMapScheme(_ body: String) -> MacSlurlDestination? {
        guard let slash = body.firstIndex(of: "/"),
              slash != body.startIndex,
              body.index(after: slash) != body.endIndex else { return nil }
        let host = String(body[..<slash]).split(separator: ":", maxSplits: 1).first
            .map(String.init)?.lowercased() ?? ""
        guard webSlurlHosts.contains(host) else { return nil }

        let path = String(body[body.index(after: slash)...])
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let prefix = "secondlife/"
        guard path.lowercased().hasPrefix(prefix) else { return nil }
        let remainder = String(path.dropFirst(prefix.count))
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if remainder.isEmpty { return nil }
        return parseRegionSegments(remainder.split(separator: "/", omittingEmptySubsequences: false).map(String.init), gridHost: nil)
    }

    private static func parseStartUri(_ body: String) -> MacSlurlDestination? {
        let trimmed = stripQueryAndFragment(body).trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return nil }
        let parts = trimmed.split(separator: "&", omittingEmptySubsequences: false).map(String.init)
        if parts.count != 1 && parts.count != 4 { return nil }
        return parseRegionSegments(parts, gridHost: nil)
    }

    private static func parseRegionSegments(_ segments: [String], gridHost: String?) -> MacSlurlDestination? {
        if segments.isEmpty || segments.count > 4 { return nil }
        if segments.contains(where: { $0.isEmpty }) { return nil }

        guard let decodedRegion = decodePercentUtf8(segments[0])?
            .trimmingCharacters(in: .whitespaces),
            matches(regionNameRegex, decodedRegion) else { return nil }

        let x: Int
        if segments.count >= 2 {
            guard let parsed = parseCoordinate(segments[1]) else { return nil }
            x = min(max(parsed, minXY), maxXY)
        } else {
            x = defaultX
        }
        let y: Int
        if segments.count >= 3 {
            guard let parsed = parseCoordinate(segments[2]) else { return nil }
            y = min(max(parsed, minXY), maxXY)
        } else {
            y = defaultY
        }
        let z: Int
        if segments.count >= 4 {
            guard let parsed = parseCoordinate(segments[3]) else { return nil }
            z = min(max(parsed, minZ), maxZ)
        } else {
            z = defaultZ
        }

        return MacSlurlDestination(
            region: decodedRegion,
            x: x,
            y: y,
            z: z,
            gridHost: gridHost)
    }

    private static func parseCoordinate(_ token: String) -> Int? {
        let s = token.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return nil }
        if let int = Int(s) { return int }
        guard let dbl = Double(s), dbl.isFinite else { return nil }
        // Kotlin `roundToInt` rounds half away from zero; Swift
        // `rounded()` defaults to the same rule. The result is
        // clamped to the coordinate range by the caller, so
        // clamp the magnitude first: `Int` traps on out-of-range
        // doubles where Kotlin saturates.
        let rounded = dbl.rounded()
        let clamped = min(max(rounded, -1_000_000), 1_000_000)
        return Int(clamped)
    }

    private static func stripQueryAndFragment(_ value: String) -> String {
        let beforeQuery = value.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? value
        return beforeQuery.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? beforeQuery
    }

    /// Strict percent-decoding: `%XX` bytes are collected and
    /// decoded as UTF-8 with malformed input rejected (the
    /// trunk's `CodingErrorAction.REPORT`, not Foundation's
    /// lenient `removingPercentEncoding`, which leaves bad
    /// sequences in place). A bare `%` or a non-hex digit is a
    /// failure, and `+` stays a literal `+` (the trunk does not
    /// treat it as a space).
    private static func decodePercentUtf8(_ value: String) -> String? {
        if !value.contains("%") { return value }
        var bytes = [UInt8]()
        bytes.reserveCapacity(value.utf8.count)
        let scalars = Array(value.unicodeScalars)
        var i = 0
        while i < scalars.count {
            let scalar = scalars[i]
            if scalar == "%" {
                guard i + 2 < scalars.count,
                      let hi = hexValue(scalars[i + 1]),
                      let lo = hexValue(scalars[i + 2]) else { return nil }
                bytes.append(UInt8(hi << 4 | lo))
                i += 3
            } else {
                for byte in String(scalar).utf8 { bytes.append(byte) }
                i += 1
            }
        }
        return String(bytes: bytes, encoding: .utf8)
    }

    private static func hexValue(_ scalar: Unicode.Scalar) -> Int? {
        switch scalar {
        case "0"..."9": return Int(scalar.value - Unicode.Scalar("0").value)
        case "a"..."f": return Int(scalar.value - Unicode.Scalar("a").value) + 10
        case "A"..."F": return Int(scalar.value - Unicode.Scalar("A").value) + 10
        default: return nil
        }
    }
}
