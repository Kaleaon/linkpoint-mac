// Linkpoint for macOS — SimStats freshness + stale state block
// (mirror cycle 578, design->app follow-up D645 /
// DESIGN_LANGUAGE Appendix C.17, ledger row 697).
//
// Audit at mac head 732f6d15: MacStateKit565 kinds were
// empty/loading/error/offline — no distinct stale kind; and
// MacSimTelemetry567.formatSnapshot appended only " (stale)":
// no age, no named source, no last-update date, and no colour
// role a shell could use to keep stale figures out of ok/live
// colour. This file closes exactly that gap; the 565/567 code
// is credited, not duplicated.
//
// C.17 contract: figures always travel with their age and
// source; stale figures carry the last-update date, are
// labelled last-known history, and never take ok/live colour;
// loading / empty / error / stale are four distinct state-block
// states (stale is not offline, not error, not empty).
//
// macOS translation: one statistics panel per viewer window
// (per-window state, bound to that window's region — never a
// global sample), resizable panel, View > Statistics menu item
// (Command-Option-S) stays enabled for a stale sample so its
// history can be inspected, Command-C copies figures WITH the
// freshness line, 28 pt pointer controls, keyboard focus
// returns to the invoker on close. No iOS touch / single-window
// / safe-area parameters, no Android 44/48 dp targets.
//
// UNVERIFIED-ON-APPLE (G-578-mac-1 live wiring: panel/menu/
// copy/announcements; G-578-mac-2 Xcode/Appetize). Policy +
// vectors only; no live call sites yet.

import Foundation

// MARK: - Four distinct state-block states (C.17)

public enum MacStateBlockKind578: String, CaseIterable, Equatable {
    case loading
    case empty
    case error
    case stale

    public var symbolName: String {
        switch self {
        case .loading: return "hourglass"
        case .empty: return "tray"
        case .error: return "exclamationmark.circle"
        case .stale: return "clock.arrow.circlepath"
        }
    }

    /// Stale is muted — never ok/live, never error, never the
    /// primary accent a live/loading block may carry.
    public var accentRole: MacFreshnessAccent578 {
        switch self {
        case .loading, .empty: return .primary
        case .error: return .error
        case .stale: return .muted
        }
    }

    public var showsLoader: Bool { self == .loading }
    public var announcementIsAssertive: Bool { self == .error }
    public var accessibilityIdentifier: String {
        "linkpoint_state_block_" + rawValue
    }
    public var fallbackMessageKey: String {
        "state_block_" + rawValue + "_default"
    }
}

public enum MacFreshnessAccent578: String, Equatable {
    case okLive
    case primary
    case error
    case muted
}

// MARK: - SimStats freshness presentation

public enum MacSimStatsFreshnessState578: String, Equatable {
    case noSample
    case live
    case stale
}

public struct MacSimStatsFreshness578: Equatable {
    public let state: MacSimStatsFreshnessState578
    /// Age of the sample, nil when there is no sample or the
    /// clock is skewed (now before the sample time).
    public let ageMs: Int64?
    public let ageText: String?
    /// Named source; never invented. Unnamed stays explicit.
    public let sourceText: String
    /// Last-update date (UTC, ISO-8601), stale samples only —
    /// a live sample shows its age instead.
    public let lastUpdateDateText: String?
    public let headerText: String
    public let freshnessLine: String
    /// True when figures are last-known history, not current.
    public let figuresAreHistory: Bool
    /// ok/live colour is reachable ONLY from the live state.
    public let accentRole: MacFreshnessAccent578
    /// State block to show instead of / above the figures;
    /// nil only for a live sample.
    public let stateBlockKind: MacStateBlockKind578?
    /// View > Statistics stays enabled for stale history.
    public let menuItemEnabled: Bool
    public let copyIncludesFreshnessLine: Bool

    public static let staleAfterMs: Int64 =
        MacSimStatId567.staleAfterMs
    public static let minControlHeight: Double = 28
    public static let toggleKeyEquivalent = "command-option-s"
    public static let copyKeyEquivalent = "command-c"

    public init(telemetry: MacSimTelemetry567,
                regionName: String?,
                sourceLabel: String? = nil,
                isLoading: Bool = false,
                hasError: Bool = false,
                nowMs: Int64) {
        let region = Self.trimmed(regionName)
        let source = Self.trimmed(sourceLabel)
        if let source {
            self.sourceText = source
        } else if let region {
            if let x = telemetry.regionX, let y = telemetry.regionY {
                self.sourceText = "SimStats · \(region) (\(x), \(y))"
            } else {
                self.sourceText = "SimStats · \(region)"
            }
        } else {
            self.sourceText = "SimStats · source not reported"
        }
        self.copyIncludesFreshnessLine = true

        guard telemetry.updatedAtMs > 0 else {
            self.state = .noSample
            self.ageMs = nil
            self.ageText = nil
            self.lastUpdateDateText = nil
            self.headerText = "SIMSTATS · NO SAMPLE"
            self.freshnessLine =
                "No SimStats sample yet · Source: \(self.sourceText)"
            self.figuresAreHistory = false
            self.accentRole = hasError ? .error : .muted
            self.stateBlockKind = hasError ? .error
                : (isLoading ? .loading : .empty)
            self.menuItemEnabled = false
            return
        }

        let skewed = nowMs < telemetry.updatedAtMs
        let age: Int64? = skewed ? nil : nowMs - telemetry.updatedAtMs
        self.ageMs = age
        self.ageText = age.map(Self.ageText(ageMs:))
        let live = !skewed && telemetry.isLive(nowMs: nowMs)
        if live {
            self.state = .live
            self.lastUpdateDateText = nil
            self.headerText = "SIMSTATS · LIVE"
            self.freshnessLine = "Updated \(self.ageText ?? "just now")"
                + " · Source: \(self.sourceText)"
            self.figuresAreHistory = false
            self.accentRole = .okLive
            self.stateBlockKind = nil
        } else {
            // Stale wins over a refresh in flight and over an
            // error: the figures on screen are history either
            // way, and must read as history.
            self.state = .stale
            self.lastUpdateDateText =
                Self.dateText(epochMs: telemetry.updatedAtMs)
            self.headerText = "SIMSTATS · STALE"
            let agePart = self.ageText.map { " (\($0))" } ?? ""
            self.freshnessLine =
                "Last updated \(self.lastUpdateDateText ?? "unknown")"
                + "\(agePart) · Source: \(self.sourceText)"
                + " · last-known figures (history)"
            self.figuresAreHistory = true
            self.accentRole = .muted
            self.stateBlockKind = .stale
        }
        self.menuItemEnabled = true
    }

    /// Announce only the live -> stale transition, politely,
    /// once — a panel ticking every second must not chatter,
    /// and a background window announces on becoming key.
    public static func shouldAnnounceTransition(
        from previous: MacSimStatsFreshnessState578?,
        to current: MacSimStatsFreshnessState578,
        windowIsKey: Bool
    ) -> Bool {
        windowIsKey && previous == .live && current == .stale
    }

    static func trimmed(_ text: String?) -> String? {
        guard let text else { return nil }
        let value = text.trimmingCharacters(
            in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        return String(value.prefix(120))
    }

    public static func ageText(ageMs: Int64) -> String {
        let seconds = max(0, ageMs) / 1_000
        if seconds < 1 { return "just now" }
        if seconds < 60 { return "\(seconds)s ago" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)m ago" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h ago" }
        return "\(hours / 24)d ago"
    }

    /// Deterministic UTC date for the stale line; the shell
    /// may reformat for locale, the date itself never moves.
    public static func dateText(epochMs: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss 'UTC'"
        return formatter.string(
            from: Date(timeIntervalSince1970: Double(epochMs) / 1_000))
    }
}
