import Foundation

// MARK: - Places unified travel (mirror cycle 675, macOS leg)
//
// Origin: Android PR #1047 (3fa6e129, in the burst extracted
// cycle 674) — Places unified travel, extending the cycle-673
// Places window (PR #1093): persisted selected tab, a
// quick-teleport bar parsing an SLURL or Region/x/y/z with
// 128/128/25 defaults for missing/unparsable coordinates and
// empty-region rejection, teleport back/forward over the
// session teleport history gated by the RLVA-aware
// canExecuteLocationTeleport, and a Destinations tab that
// expands to full width (reduced-motion aware) under a slim
// browser top bar. Find Original (PR #1086) is NOT taken
// this cycle — queued, not faked.
//
// macOS translation, never an Android/iOS copy: no drawer,
// no bottom bar. The quick-teleport field belongs in the
// Places window toolbar (Cmd-L focuses it, Return submits,
// Esc clears), back/forward are toolbar chevrons plus
// Cmd-[ / Cmd-] in the window, the persisted tab is an
// @AppStorage raw value restored through the same
// Destinations fallback as cycle 673, and Destinations
// expansion is a window-content layout policy (full-width
// content, slim top bar) honouring Reduce Motion. This file
// is the pure policy layer; the Places window still has no
// location-teleport verb or history feed in its adapter
// (G-675-mac-1), so no dead controls are wired here.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

/// A parsed quick-teleport destination.
public struct MacPlacesTravelDestination675: Equatable {
    public var region: String
    public var x: Int
    public var y: Int
    public var z: Int

    public init(region: String, x: Int, y: Int, z: Int) {
        self.region = region
        self.x = x
        self.y = y
        self.z = z
    }

    public var coordinatePath: String { "\(region)/\(x)/\(y)/\(z)" }
    public var displayLabel: String { "\(region) (\(x), \(y), \(z))" }
}

/// Why a quick-teleport submit can or cannot proceed —
/// distinct statuses, never one generic failure.
public enum MacPlacesTravelGate675: Equatable {
    case ready(MacPlacesTravelDestination675)
    case unparseable
    case notConnected
    case rlvaRestricted
}

/// Destinations-tab layout policy for the Places window.
public enum MacPlacesDestinationsLayout675: Equatable {
    /// Normal tab content under the standard chrome.
    case standard
    /// Destinations: full-width content, slim top bar;
    /// `animated` is false under Reduce Motion.
    case expandedFullWidth(animated: Bool, slimTopBar: Bool)
}

public enum MacPlacesTravel675 {
    /// Android PR #1047 quick-teleport defaults — note z=25,
    /// deliberately not the SLURL parser's z=30.
    public static let defaultX = 128
    public static let defaultY = 128
    public static let defaultZ = 25

    // MARK: Quick-teleport parsing

    /// Parse an SLURL or `Region/x/y/z` (or a bare region
    /// name). Missing or unparsable coordinates fall back to
    /// 128/128/25 per axis; an empty region is rejected, as
    /// is any unrecognised URI scheme.
    public static func parseQuickTeleport(
        _ raw: String
    ) -> MacPlacesTravelDestination675? {
        var input = raw.trimmingCharacters(in: .whitespaces)
        if input.isEmpty { return nil }
        // Drop query/fragment.
        if let cut = input.firstIndex(where: { $0 == "?" || $0 == "#" }) {
            input = String(input[..<cut])
        }
        let lower = input.lowercased()

        // uri:Region&x&y&z login-start form.
        if lower.hasPrefix("uri:") {
            let rest = String(input.dropFirst(4))
            return destination(
                segments: rest.split(
                    separator: "&", omittingEmptySubsequences: false
                ).map(String.init))
        }
        // Viewer schemes: secondlife://Region/x/y/z (also the
        // ///app/teleport/Region/... spelling), sl://, and
        // hop://grid-host/Region/... (host segment dropped).
        for scheme in ["secondlife://", "sl://"] where lower.hasPrefix(scheme) {
            var rest = String(input.dropFirst(scheme.count))
            let restLower = rest.lowercased()
            for appPrefix in ["/app/teleport/", "app/teleport/",
                              "/app/worldmap/", "app/worldmap/"]
            where restLower.hasPrefix(appPrefix) {
                rest = String(rest.dropFirst(appPrefix.count))
                break
            }
            return destination(segments: pathSegments(rest, dropLeadingEmpty: true))
        }
        if lower.hasPrefix("hop://") {
            let segments = pathSegments(String(input.dropFirst(6)), dropLeadingEmpty: true)
            guard segments.count >= 2 else { return nil }
            return destination(segments: Array(segments.dropFirst()))
        }
        // Web-map SLURLs.
        for host in ["https://maps.secondlife.com/secondlife/",
                     "http://maps.secondlife.com/secondlife/",
                     "https://slurl.com/secondlife/",
                     "http://slurl.com/secondlife/",
                     "https://www.slurl.com/secondlife/",
                     "http://www.slurl.com/secondlife/"]
        where lower.hasPrefix(host) {
            return destination(
                segments: pathSegments(String(input.dropFirst(host.count)), dropLeadingEmpty: true))
        }
        // Any other scheme is not a region name.
        if input.contains("://") || input.contains(":") { return nil }
        return destination(segments: pathSegments(input))
    }

    /// Split keeping empty segments, so a plain "/10/20"
    /// keeps its empty (rejected) region; scheme forms pass
    /// dropLeadingEmpty for the "secondlife:///Region"
    /// authority spelling.
    private static func pathSegments(
        _ path: String, dropLeadingEmpty: Bool = false
    ) -> [String] {
        var segments = path
            .split(separator: "/", omittingEmptySubsequences: false)
            .map(String.init)
        if dropLeadingEmpty, segments.first?.isEmpty == true {
            segments.removeFirst()
        }
        return segments
    }

    private static func destination(
        segments: [String]
    ) -> MacPlacesTravelDestination675? {
        guard let first = segments.first else { return nil }
        let region = (first.removingPercentEncoding ?? first)
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespaces)
        if region.isEmpty { return nil }
        func coord(_ index: Int, _ fallback: Int, _ range: ClosedRange<Int>) -> Int {
            guard index < segments.count,
                  let value = Int(segments[index].trimmingCharacters(
                      in: .whitespaces)) else { return fallback }
            return min(max(value, range.lowerBound), range.upperBound)
        }
        return MacPlacesTravelDestination675(
            region: region,
            x: coord(1, defaultX, 0...255),
            y: coord(2, defaultY, 0...255),
            z: coord(3, defaultZ, 0...4095))
    }

    /// Full submit gate: parse, then connection, then RLVA.
    public static func quickTeleportGate(
        input: String, isConnected: Bool,
        rlvaEnabled: Bool, canTeleportLocation: Bool
    ) -> MacPlacesTravelGate675 {
        guard let dest = parseQuickTeleport(input) else {
            return .unparseable
        }
        if !isConnected { return .notConnected }
        if rlvaEnabled && !canTeleportLocation {
            return .rlvaRestricted
        }
        return .ready(dest)
    }

    // MARK: Back / forward over session teleport history

    /// Back is offered only with a back-stack entry AND the
    /// RLVA-aware location-teleport gate open (Android
    /// PR #1047: history navigation is not a restriction
    /// bypass).
    public static func canGoBack(
        _ history: MacTeleportHistoryState, isConnected: Bool,
        rlvaEnabled: Bool, canTeleportLocation: Bool
    ) -> Bool {
        history.canGoBack && MacPlaces673.canExecuteLocationTeleport(
            isConnected: isConnected, rlvaEnabled: rlvaEnabled,
            canTeleportLocation: canTeleportLocation)
    }

    public static func canGoForward(
        _ history: MacTeleportHistoryState, isConnected: Bool,
        rlvaEnabled: Bool, canTeleportLocation: Bool
    ) -> Bool {
        history.canGoForward && MacPlaces673.canExecuteLocationTeleport(
            isConnected: isConnected, rlvaEnabled: rlvaEnabled,
            canTeleportLocation: canTeleportLocation)
    }

    /// Peek (no mutation): where Back / Forward would go.
    /// The consuming transition stays MacTeleportHistory's.
    public static func backTarget(
        _ history: MacTeleportHistoryState
    ) -> MacTeleportHistoryEntry? { history.backStack.last }

    public static func forwardTarget(
        _ history: MacTeleportHistoryState
    ) -> MacTeleportHistoryEntry? { history.forwardStack.last }

    /// History-tab rows: most recent first, capped at the
    /// history machine's own 32-entry bound.
    public static func historyRows(
        _ history: MacTeleportHistoryState
    ) -> [MacTeleportHistoryEntry] {
        Array(history.recentLocations
            .sorted { $0.timestampMs > $1.timestampMs }
            .prefix(MacTeleportHistory.maxEntries))
    }

    // MARK: Persisted selected tab

    /// @AppStorage spelling of the selected tab.
    public static func encodePersistedTab(
        _ tab: MacPlacesTab673
    ) -> String { tab.rawValue }

    /// Restore a persisted tab: unknown values land on
    /// Favorites; a persisted Destinations tab falls back to
    /// Favorites when the grid offers no destinations URL
    /// (cycle-673 rule, applied at restore time).
    public static func decodePersistedTab(
        _ raw: String?, destinationsUrl: String
    ) -> MacPlacesTab673 {
        guard let raw, let tab = MacPlacesTab673(rawValue: raw) else {
            return .favorites
        }
        return MacPlaces673.resolveSelectedTab(
            tab, destinationsUrl: destinationsUrl)
    }

    // MARK: Destinations expansion

    public static func destinationsLayout(
        tab: MacPlacesTab673, reduceMotion: Bool
    ) -> MacPlacesDestinationsLayout675 {
        tab == .destinations
            ? .expandedFullWidth(animated: !reduceMotion, slimTopBar: true)
            : .standard
    }
}
