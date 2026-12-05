import Foundation

// MARK: - Radar slash commands (mirror cycle 184, Android c1c850b5)
//
// The macOS translation of the Android Radar parity chunk's slash
// command layer (`WorldChatBar.kt`: `parseViewerSlashCommand`,
// `parseTeleportCommandArg`, `parseLocalChatCommand`,
// `dispatchChatOrSlashCommand`; `SlurlParser.kt`) — never a copy
// of the iOS shell (iOS has its own repo and its own leg) and
// never a copy of the Compose code.
//
// macOS parameters throughout: keyboard-first — slash commands
// are typed into the docked local-chat composer, Return submits,
// the composer is a real NSTextField-backed SwiftUI TextField
// (no IME action, no soft keyboard); teleport history lives in
// the menu / window chrome (`MacRadarSessionAdapter`), not in a
// bottom sheet; the Map is clickable with mouse hit-testing
// (see `MacRadarMap`), radar tap-to-TP becomes click-to-TP.
//
// The parser is a pure function over the raw string: no session,
// no network, no UI. The dispatch contract
// (`MacSlashDispatch`) names what the shell must do per action;
// the session cycle performs it (see
// `MacRadarSessionAdapter`). The two Android rules that look
// like bugs are preserved verbatim and recorded as follow-ups
// in `docs/RADAR-PARITY-MACOS.md` (F184-5 silent no-match on
// /follow and /lookat; the null-scope silent-drop branch is
// unreachable live because both composers pass a scope).
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): none — this file is
// Foundation-only and vector-verified (cycle 184, R63).

/// Second Life local-chat transmission range modes
/// (`ChatFromViewer` type byte) — Android `LocalChatRange`
/// (`WorldChatBar.kt`), verbatim values: whisper 0, say 1,
/// shout 2.
enum MacLocalChatRange: Int, Equatable {
    case whisper = 0
    case say = 1
    case shout = 2

    var shortLabel: String {
        switch self {
        case .whisper: return "Whisper"
        case .say: return "Say"
        case .shout: return "Shout"
        }
    }

    var placeholder: String {
        switch self {
        case .whisper: return "Whisper in local chat…"
        case .say: return "Say in local chat…"
        case .shout: return "Shout in local chat…"
        }
    }
}

/// A parsed slash-command action — Android
/// `SlashCommandAction` (`WorldChatBar.kt`), same cases, same
/// field order. `Equatable` so the vectors can pin every form.
enum MacSlashCommandAction: Equatable {
    case teleportLocalCoords(x: Float, y: Float, z: Float?)
    case teleportDestination(regionName: String, x: Float, y: Float, z: Float)
    case teleportHome
    case setHomeHere
    case createLandmarkHere(name: String?)
    case followResident(query: String)
    case lookAtResident(query: String)
    case stopAutoPilot
    case sendChat(message: String, chatType: Int, channel: Int)
}

/// What the shell must do for one parsed action — Android
/// `dispatchChatOrSlashCommand` (`WorldChatBar.kt`), same
/// branches. The session cycle performs the work; this enum
/// is the seam so the parser stays pure.
enum MacSlashDispatch: Equatable {
    /// Send a chat message on `channel` with `chatType`.
    case sendChat(message: String, chatType: Int, channel: Int)
    /// Same-region jump to local coordinates (`z` already
    /// defaulted by the caller: current region z, else 30).
    case teleportLocal(x: Float, y: Float, z: Float)
    /// Cross-region teleport by name; the session cycle runs
    /// it asynchronously. When no async scope exists and the
    /// destination is the current region, the shell falls back
    /// to `teleportLocal` instead.
    case teleportDestination(regionName: String, x: Float, y: Float, z: Float)
    case teleportHome
    case setHomeHere
    case createLandmarkHere(name: String?)
    /// Start following the first nearby resident whose name
    /// contains `query` (case-insensitive); no match is silent
    /// (F184-5 — recorded, not fixed here).
    case followResident(query: String)
    /// Point the camera at the first nearby resident whose
    /// name contains `query`; scene position when known, else
    /// the coarse position; no match is silent (F184-5).
    case lookAtResident(query: String)
    case stopAutoPilot
}

/// Pure slash-command parser — Android
/// `parseViewerSlashCommand` + `parseLocalChatCommand` +
/// `parseTeleportCommandArg` (`WorldChatBar.kt`), transliterated
/// branch for branch. `nil` means "not a command, leave the
/// input alone" (blank input, `/follow` with no name, `/shout`
/// with no message, a bare `/1` channel prefix).
enum MacSlashCommandParser {

    static func parse(
        _ raw: String,
        range: MacLocalChatRange = .say
    ) -> MacSlashCommandAction? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return nil }
        if !trimmed.hasPrefix("/") {
            return .sendChat(message: trimmed, chatType: range.rawValue, channel: 0)
        }

        let spaceIndex = trimmed.firstIndex(of: " ")
        let cmdToken: String
        let argText: String
        if let spaceIndex {
            cmdToken = String(trimmed[trimmed.index(after: trimmed.startIndex)..<spaceIndex]).lowercased()
            argText = String(trimmed[trimmed.index(after: spaceIndex)...]).trimmingCharacters(in: .whitespaces)
        } else {
            cmdToken = String(trimmed.dropFirst()).lowercased()
            argText = ""
        }

        switch cmdToken {
        case "home", "gth":
            if argText.isEmpty { return .teleportHome }
        case "sethome":
            if argText.isEmpty { return .setHomeHere }
        case "stop":
            if argText.isEmpty { return .stopAutoPilot }
        case "landmark", "lm":
            return .createLandmarkHere(name: argText.isEmpty ? nil : argText)
        case "follow":
            if argText.isEmpty { return nil }
            return .followResident(query: argText)
        case "lookat":
            if argText.isEmpty { return nil }
            return .lookAtResident(query: argText)
        case "shout":
            if argText.isEmpty { return nil }
            return .sendChat(message: argText, chatType: MacLocalChatRange.shout.rawValue, channel: 0)
        case "whisper":
            if argText.isEmpty { return nil }
            return .sendChat(message: argText, chatType: MacLocalChatRange.whisper.rawValue, channel: 0)
        case "say":
            if argText.isEmpty { return nil }
            return .sendChat(message: argText, chatType: MacLocalChatRange.say.rawValue, channel: 0)
        case "tp", "teleport":
            if argText.isEmpty { return nil }
            return parseTeleportCommandArg(argText)
        default:
            break
        }

        // Fallback: `/<channel> message`, `/me ...`, or any other
        // slash text stays a plain chat message (see
        // `parseLocalChatCommand` below).
        guard let fallback = parseLocalChatCommand(trimmed, range: range) else { return nil }
        return .sendChat(message: fallback.message, chatType: fallback.chatType, channel: fallback.channel)
    }

    /// Parsed local-chat payload — Android
    /// `ParsedLocalChatCommand` (`WorldChatBar.kt`).
    struct LocalChatPayload: Equatable {
        var message: String
        var chatType: Int
        var channel: Int
    }

    /// Parses a raw composer string into a simulator-ready
    /// message, chat type, and channel. Standard SL
    /// `/<int> <text>` sends `<text>` on `<int>` (positive or
    /// negative channels). Plain text or non-channel slash text
    /// (e.g. `/me waves`) remains on channel 0. A bare channel
    /// prefix (`/1`) with no message body returns `nil` rather
    /// than falling back to channel 0.
    static func parseLocalChatCommand(
        _ raw: String,
        range: MacLocalChatRange = .say
    ) -> LocalChatPayload? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return nil }
        if trimmed.hasPrefix("/") {
            if let spaceIndex = trimmed.firstIndex(of: " ") {
                if trimmed.distance(from: trimmed.startIndex, to: spaceIndex) > 1 {
                    let chToken = String(trimmed[trimmed.index(after: trimmed.startIndex)..<spaceIndex])
                    if let parsedChannel = Int(chToken) {
                        let body = String(trimmed[trimmed.index(after: spaceIndex)...])
                            .trimmingCharacters(in: .whitespaces)
                        if body.isEmpty { return nil }
                        return LocalChatPayload(message: body, chatType: range.rawValue, channel: parsedChannel)
                    }
                }
            } else {
                // Bare channel prefix (e.g. "/1") with no message
                // body should not fall back to channel 0.
                if trimmed.count > 1, Int(String(trimmed.dropFirst())) != nil { return nil }
            }
        }
        return LocalChatPayload(message: trimmed, chatType: range.rawValue, channel: 0)
    }

    /// The `/tp` argument forms, in Android's check order —
    /// `parseTeleportCommandArg` (`WorldChatBar.kt`):
    /// 1. full SLurl or hop:// URI; 2. numeric local coords
    /// (`128 64 30`, `128, 64`, `128/64/30`, `128 64`); 3.
    /// `Region/x/y/z` or `Region/x/y`; 4. `Region x y [z]`;
    /// 5. bare region name at the default centre.
    ///
    /// Note the two different defaults, preserved verbatim: a
    /// SLurl with no coordinates defaults to (128, 128, 30)
    /// (`SlurlParser` DEFAULT_Z), while a bare region name or a
    /// `Region x y` form defaults to z = 25
    /// (`TeleportDestination`'s default).
    static func parseTeleportCommandArg(_ argText: String) -> MacSlashCommandAction? {
        // 1. Full SLurl or hop:// URI first.
        if argText.range(of: "://", options: .caseInsensitive) != nil {
            if let dest = MacSlurlParser.parse(argText) {
                return .teleportDestination(
                    regionName: dest.region,
                    x: Float(dest.x),
                    y: Float(dest.y),
                    z: Float(dest.z))
            }
        }

        // 2. Numeric local coordinates.
        let numericTokens = argText
            .components(separatedBy: CharacterSet(charactersIn: " \t\n\r,/").union(.whitespacesAndNewlines))
            .filter { !$0.isEmpty }
        // The Kotlin split is on [\s,/]+ — the CharacterSet above
        // covers space, tab, newline, comma, slash.
        if (2...3).contains(numericTokens.count),
           numericTokens.allSatisfy({ Float($0) != nil }) {
            let x = Float(numericTokens[0])!
            let y = Float(numericTokens[1])!
            let z = numericTokens.count > 2 ? Float(numericTokens[2])! : nil
            return .teleportLocalCoords(x: x, y: y, z: z)
        }

        // 3. "RegionName/x/y/z" or "RegionName/x/y".
        if argText.contains("/") {
            let slashParts = argText.split(separator: "/")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            if slashParts.count >= 3,
               let maybeX = Float(slashParts[1]),
               let maybeY = Float(slashParts[2]) {
                let maybeZ = slashParts.count > 3 ? (Float(slashParts[3]) ?? 25) : 25
                return .teleportDestination(regionName: slashParts[0], x: maybeX, y: maybeY, z: maybeZ)
            }
        }

        // 4. "RegionName x y [z]" — trailing 2 or 3 tokens numeric.
        let spaceTokens = argText.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        if spaceTokens.count >= 3 {
            let last = Float(spaceTokens[spaceTokens.count - 1])
            let prev = Float(spaceTokens[spaceTokens.count - 2])
            let prev2 = spaceTokens.count >= 4 ? Float(spaceTokens[spaceTokens.count - 3]) : nil
            if let last, let prev, let prev2 {
                let regionName = spaceTokens[0..<(spaceTokens.count - 3)].joined(separator: " ")
                if !regionName.isEmpty {
                    return .teleportDestination(regionName: regionName, x: prev2, y: prev, z: last)
                }
            } else if let last, let prev {
                let regionName = spaceTokens[0..<(spaceTokens.count - 2)].joined(separator: " ")
                if !regionName.isEmpty {
                    return .teleportDestination(regionName: regionName, x: prev, y: last, z: 25)
                }
            }
        }

        // 5. Bare region name at default centre (128, 128, 25).
        return .teleportDestination(regionName: argText, x: 128, y: 128, z: 25)
    }

    /// Maps one parsed action to the shell dispatch the session
    /// cycle performs — Android `dispatchChatOrSlashCommand`
    /// (`WorldChatBar.kt`). `currentRegionZ` is the region's
    /// current z (or 30 when unknown); `currentRegionName` is
    /// the current region name for the no-scope same-region
    /// fallback. `hasAsyncScope` is true when the caller passes
    /// a coroutine scope (both macOS composers do — the
    /// null-scope silent-drop branch is unreachable live).
    static func dispatch(
        for action: MacSlashCommandAction,
        currentRegionZ: Float?,
        currentRegionName: String?,
        hasAsyncScope: Bool
    ) -> MacSlashDispatch? {
        switch action {
        case let .sendChat(message, chatType, channel):
            return .sendChat(message: message, chatType: chatType, channel: channel)
        case let .teleportLocalCoords(x, y, z):
            return .teleportLocal(x: x, y: y, z: z ?? currentRegionZ ?? 30)
        case let .teleportDestination(regionName, x, y, z):
            if hasAsyncScope {
                return .teleportDestination(regionName: regionName, x: x, y: y, z: z)
            }
            if let currentRegionName,
               currentRegionName.compare(regionName, options: .caseInsensitive) == .orderedSame {
                return .teleportLocal(x: x, y: y, z: z)
            }
            return nil
        case .teleportHome:
            return .teleportHome
        case .setHomeHere:
            return .setHomeHere
        case let .createLandmarkHere(name):
            return .createLandmarkHere(name: name)
        case .stopAutoPilot:
            return .stopAutoPilot
        case let .followResident(query):
            return .followResident(query: query)
        case let .lookAtResident(query):
            return .lookAtResident(query: query)
        }
    }
}

// MARK: - SLurl parsing (MacSlurlParser)

/// A parsed SLurl destination — Android `SlurlDestination`
/// (`SlurlParser.kt`).
struct MacSlurlDestination: Equatable {
    var region: String
    var x: Int
    var y: Int
    var z: Int
    var gridHost: String?
}

/// Pure SLurl / coordinate-string parser — Android
/// `SlurlParser` (`core/tools/SlurlParser.kt`), modeled after
/// Official Viewer `llslurl.cpp`. Supports explicit SLurl link
/// schemes (`secondlife://`, `sl://`, `hop://`,
/// `https://maps.secondlife.com/secondlife/`,
/// `http(s)://(www.)slurl.com/secondlife/`), `uri:Region&x&y&z`
/// login start URIs, `Region/x/y/z` coordinate strings, and
/// plain region names. Any other URI scheme is rejected rather
/// than misread as a region name.
enum MacSlurlParser {
    static let defaultX = 128
    static let defaultY = 128
    static let defaultZ = 30
    static let minXY = 0
    static let maxXY = 255
    static let minZ = 0
    static let maxZ = 4095

    private static let webSlurlHosts: Set<String> = [
        "maps.secondlife.com", "slurl.com", "www.slurl.com",
    ]

    static func parse(_ rawInput: String) -> MacSlurlDestination? {
        let input = rawInput.trimmingCharacters(in: .whitespaces)
        if input.isEmpty { return nil }
        if let url = parseUrl(input) { return url }
        if input.lowercased().hasPrefix("uri:") {
            return parseStartUri(String(input.dropFirst(4)))
        }
        // Reject any other URI scheme (e.g. https://example.com,
        // javascript:, mailto:) rather than misinterpreting it
        // as a region name.
        if input.contains(":") { return nil }
        let clean = stripQueryAndFragment(input)
            .trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if clean.isEmpty { return nil }
        return parseRegionSegments(clean.split(separator: "/").map(String.init), gridHost: nil)
    }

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

    /// Maps a known SLurl/hop grid authority to a built-in grid
    /// key, if recognized (osgrid / kitely / aditi / agni).
    static func matchKnownGridKey(_ gridHost: String?) -> String? {
        guard let host = gridHost?.split(separator: ":").first.map(String.init)?
            .trimmingCharacters(in: .whitespaces).lowercased(),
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
        let normalizedApp = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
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
            return parseRegionSegments(clean.split(separator: "/").map(String.init), gridHost: nil)
        }
        let clean = normalizedApp.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if clean.isEmpty { return nil }
        let segments = clean.split(separator: "/").map(String.init)
        // Grid-qualified viewer SLurls like
        // secondlife://util.aditi.lindenlab.com/secondlife/Region/x/y/z
        if segments.count >= 3,
           segments[1].lowercased() == "secondlife",
           isHostAuthority(segments[0]),
           segments[0].contains(".") {
            return parseRegionSegments(Array(segments.dropFirst(2)), gridHost: segments[0])
        }
        return parseRegionSegments(segments, gridHost: nil)
    }

    private static func parseHopScheme(_ body: String) -> MacSlurlDestination? {
        guard let slash = body.firstIndex(of: "/"), slash != body.startIndex else { return nil }
        let host = String(body[..<slash]).trimmingCharacters(in: .whitespaces)
        if !isHostAuthority(host) { return nil }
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
            return parseRegionSegments(clean.split(separator: "/").map(String.init), gridHost: host)
        }
        return parseRegionSegments(remainder.split(separator: "/").map(String.init), gridHost: host)
    }

    private static func parseWebMapScheme(_ body: String) -> MacSlurlDestination? {
        guard let slash = body.firstIndex(of: "/"), slash != body.startIndex else { return nil }
        let host = String(body[..<slash]).split(separator: ":").first.map(String.init)?.lowercased() ?? ""
        if !webSlurlHosts.contains(host) { return nil }
        let path = String(body[body.index(after: slash)...])
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard path.lowercased().hasPrefix("secondlife/") else { return nil }
        let remainder = String(path.dropFirst("secondlife/".count))
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if remainder.isEmpty { return nil }
        return parseRegionSegments(remainder.split(separator: "/").map(String.init), gridHost: nil)
    }

    private static func parseStartUri(_ body: String) -> MacSlurlDestination? {
        let trimmed = stripQueryAndFragment(body).trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return nil }
        let parts = trimmed.split(separator: "&").map(String.init)
        if parts.count != 1 && parts.count != 4 { return nil }
        return parseRegionSegments(parts, gridHost: nil)
    }

    private static func parseRegionSegments(_ segments: [String], gridHost: String?) -> MacSlurlDestination? {
        if segments.isEmpty || segments.count > 4 { return nil }
        if segments.contains(where: { $0.isEmpty }) { return nil }
        guard let decodedRegion = decodePercentUtf8(segments[0])?
            .trimmingCharacters(in: .whitespaces),
              isRegionName(decodedRegion) else { return nil }
        let x: Int
        if segments.count >= 2 {
            guard let parsed = parseCoordinate(segments[1]) else { return nil }
            x = min(max(parsed, minXY), maxXY)
        } else { x = defaultX }
        let y: Int
        if segments.count >= 3 {
            guard let parsed = parseCoordinate(segments[2]) else { return nil }
            y = min(max(parsed, minXY), maxXY)
        } else { y = defaultY }
        let z: Int
        if segments.count >= 4 {
            guard let parsed = parseCoordinate(segments[3]) else { return nil }
            z = min(max(parsed, minZ), maxZ)
        } else { z = defaultZ }
        return MacSlurlDestination(region: decodedRegion, x: x, y: y, z: z, gridHost: gridHost)
    }

    private static func parseCoordinate(_ token: String) -> Int? {
        let s = token.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { return nil }
        if let int = Int(s) { return int }
        guard let dbl = Double(s), dbl.isFinite else { return nil }
        return Int(dbl.rounded())
    }

    private static func stripQueryAndFragment(_ value: String) -> String {
        value.split(separator: "?", maxSplits: 1).first.map(String.init)?
            .split(separator: "#", maxSplits: 1).first.map(String.init) ?? value
    }

    private static func decodePercentUtf8(_ value: String) -> String? {
        if !value.contains("%") { return value }
        var bytes: [UInt8] = []
        var index = value.startIndex
        while index < value.endIndex {
            let ch = value[index]
            if ch == "%" {
                let hiIndex = value.index(index, offsetBy: 1, limitedBy: value.endIndex)
                let loIndex = value.index(index, offsetBy: 2, limitedBy: value.endIndex)
                guard let hiIndex, let loIndex,
                      let hi = value[hiIndex].hexDigitValue,
                      let lo = value[loIndex].hexDigitValue else { return nil }
                bytes.append(UInt8(hi * 16 + lo))
                index = value.index(index, offsetBy: 3, limitedBy: value.endIndex) ?? value.endIndex
            } else {
                bytes.append(contentsOf: String(ch).utf8)
                index = value.index(after: index)
            }
        }
        return String(bytes: bytes, encoding: .utf8)
    }

    /// Region names match `[\w .'-]{1,64}` — word characters
    /// (letters, digits, underscore), space, dot, apostrophe,
    /// hyphen; 1–64 characters.
    private static func isRegionName(_ name: String) -> Bool {
        if name.isEmpty || name.count > 64 { return false }
        return name.allSatisfy {
            $0.isLetter || $0.isNumber || $0 == "_" || $0 == " "
                || $0 == "." || $0 == "'" || $0 == "-"
        }
    }

    /// A host authority: `[ipv6]` or `hostname` with an optional
    /// `:port` — Android `HOST_AUTHORITY_REGEX`.
    private static func isHostAuthority(_ host: String) -> Bool {
        if host.isEmpty { return false }
        if host.hasPrefix("[") {
            guard let close = host.firstIndex(of: "]") else { return false }
            let inside = String(host[host.index(after: host.startIndex)..<close])
            if inside.isEmpty || !inside.allSatisfy({ $0.isHexDigit || $0 == ":" }) { return false }
            let rest = String(host[host.index(after: close)...])
            if rest.isEmpty { return true }
            return rest.hasPrefix(":") && rest.dropFirst().allSatisfy({ $0.isNumber })
                && (1...5).contains(rest.count - 1)
        }
        let parts = host.split(separator: ":", maxSplits: 1)
        guard let name = parts.first, !name.isEmpty,
              name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }) else { return false }
        if parts.count == 2 {
            let port = parts[1]
            return !port.isEmpty && port.count <= 5 && port.allSatisfy({ $0.isNumber })
        }
        return true
    }
}
