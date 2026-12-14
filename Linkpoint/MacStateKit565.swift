// Linkpoint for macOS — shared state kit: state block + skeletons
// (mirror cycle 565).
//
// Origin: Android head 16c066df is PR #573 (Robolectric / managed-
// device test infrastructure, no user-facing contract); the newest
// substantive landing since cycle 564 is PR #540 (merge 7cbeceea)
// "Add shared state kit, live SimStats telemetry, and 22-screen
// canonical parity". This leg mirrors ONE bounded chunk of #540:
// StatePrimitives.kt (483 lines) — LinkpointStateBlock
// (empty/loading/error/offline) plus SkeletonCardList /
// SkeletonTree / SkeletonDetail shimmer placeholders.
//
// Translation into macOS parameters, never an iOS/Android copy:
// mouse + keyboard (Return activates the primary action, Escape
// the secondary/dismiss action, full keyboard focus ring),
// multi-window resizable desktop UI (the block centres in its
// window/panel, capped at 520 pt, and shrinks with the window
// instead of assuming a phone column), menu bar (the same actions
// are mirrored as menu items so they stay reachable when the
// block is in a background window), sandbox (diagnostic text is
// display-only here; any export goes through a save panel).
// No touch targets, no bottom sheet, no safe areas.
//
// Contract mirrored at policy level:
//  * Four kinds: empty, loading, error, offline, each with a
//    default icon, accent role (primary / primary / error /
//    warning), container and border treatment.
//  * Loading with no determinate progress shows the loader;
//    determinate progress shows a 6 pt linear track, clamped
//    to [0, 1].
//  * Optional title, required message, optional monospace
//    diagnostic log, optional primary + secondary actions
//    (each shown only when label and handler are both present).
//  * Accessibility: error announces assertively, the other
//    kinds politely; skeletons announce a polite loading label
//    with a localised fallback; identifiers follow the origin
//    test-tag scheme (linkpoint_state_block_<kind>, skeleton_*).
//  * Skeletons: card list (default 3, alternating 0.62/0.74 and
//    0.42/0.52 bar fractions), tree (default 5 rows, indent
//    cycle 0/18/36 pt, fractions 0.55/0.48/0.64), detail
//    (0.52/0.92/0.78 bars + two action blocks). Shimmer alpha
//    oscillates 0.32...0.78 over 1050 ms, reversing; reduced
//    motion pins it to the 0.55 midpoint.
//
// Origin defects NOT copied (validated here instead):
//  1. NaN progress survived coerceIn and rendered a NaN track.
//     Here NaN means indeterminate; infinities clamp.
//  2. Progress rendered for every kind, so an error/empty block
//     could show a live progress track. Here only loading
//     shows progress.
//  3. Blank message rendered an empty block; title/message/
//     diagnostic were unbounded. Here blank message falls back
//     to the kind's localisation key and all text is capped
//     (diagnostic truncated with an explicit marker).
//  4. Skeleton count/rows were unbounded above (a huge count
//     would build that many rows). Here card count clamps to
//     1...12 and tree rows to 1...24.
//  5. Skeleton bar width fraction NaN slipped past coerceIn.
//     Here non-finite fractions fall back to a safe default.
//  6. 48 dp touch targets are an Android parameter; macOS uses
//     28 pt minimum control height with keyboard equivalents.
//  7. Shimmer ran even when the window was occluded/background.
//     Here the plan carries an animation gate the shell must
//     honour (key/visible window, not reduced motion).
//
// UNVERIFIED-ON-APPLE (G-565-mac-1 live wiring, G-565-mac-2
// Xcode/Appetize). Policy + vectors only; no live call sites yet.
// Catch-ups noted, not folded in: #537 wearable UDP persistence,
// #573 test infrastructure, #540 SimStats/screen-parity remainder,
// macOS #487 gyro (cycle 561, flag-blocked).

import Foundation

// MARK: - Kinds and roles

public enum MacStateKind565: String, CaseIterable, Equatable {
    case empty
    case loading
    case error
    case offline

    /// SF Symbol equivalent of the origin Material icon
    /// (Inbox / HourglassEmpty / ErrorOutline / CloudOff).
    public var symbolName: String {
        switch self {
        case .empty: return "tray"
        case .loading: return "hourglass"
        case .error: return "exclamationmark.circle"
        case .offline: return "cloud.slash"
        }
    }

    public var accentRole: MacStateAccentRole565 {
        switch self {
        case .empty, .loading: return .primary
        case .error: return .error
        case .offline: return .warning
        }
    }

    /// Error container is tinted; the rest use the low surface.
    public var containerRole: MacStateContainerRole565 {
        self == .error ? .errorTinted : .surfaceLow
    }

    public var borderAlpha: Double {
        self == .error ? 0.45 : 1.0
    }

    public var announcementPriority: MacStateAnnouncement565 {
        self == .error ? .assertive : .polite
    }

    public var accessibilityIdentifier: String {
        "linkpoint_state_block_" + rawValue
    }

    /// Fallback message localisation key when the caller passes
    /// a blank message (origin rendered the blank verbatim).
    public var fallbackMessageKey: String {
        "state_block_" + rawValue + "_default"
    }
}

public enum MacStateAccentRole565: String, Equatable {
    case primary
    case error
    case warning
}

public enum MacStateContainerRole565: String, Equatable {
    case surfaceLow
    case errorTinted
}

public enum MacStateAnnouncement565: String, Equatable {
    case polite
    case assertive
}

// MARK: - Defaults

public enum MacStateKit565 {
    public static let maxBlockWidth: Double = 520
    public static let minBlockWidth: Double = 280
    public static let windowHorizontalPadding: Double = 32
    public static let iconBadgeSize: Double = 44
    public static let iconSize: Double = 24
    public static let progressTrackHeight: Double = 6
    /// macOS pointer/keyboard parameter, replacing the origin
    /// 48 dp touch target.
    public static let minControlHeight: Double = 28
    public static let minControlWidth: Double = 72
    public static let maxTitleCharacters = 120
    public static let maxMessageCharacters = 600
    public static let maxDiagnosticCharacters = 4000
    public static let diagnosticTruncationMarker = "\n[truncated]"
    public static let shimmerMinAlpha: Double = 0.32
    public static let shimmerMaxAlpha: Double = 0.78
    public static let shimmerDurationMs: Int = 1050
    public static let maxSkeletonCards = 12
    public static let maxSkeletonTreeRows = 24

    /// Determinate progress in [0, 1], or nil for indeterminate.
    /// NaN is indeterminate (origin defect 1); infinities clamp.
    public static func clampProgress(_ progress: Double?) -> Double? {
        guard let progress else { return nil }
        if progress.isNaN { return nil }
        if progress == .infinity { return 1 }
        if progress == -.infinity { return 0 }
        return min(1, max(0, progress))
    }

    /// Block width for a resizable window/panel: capped at
    /// 520 pt, floored at 280 pt, never wider than the window
    /// minus padding. Non-finite window widths use the cap.
    public static func blockWidth(windowWidth: Double) -> Double {
        guard windowWidth.isFinite else { return maxBlockWidth }
        let available = windowWidth - windowHorizontalPadding
        return min(maxBlockWidth, max(minBlockWidth, available))
    }

    static func capped(_ text: String, limit: Int) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return trimmed }
        return String(trimmed.prefix(limit))
    }

    /// Diagnostic log for display: trimmed, capped, and marked
    /// when truncated so a partial log is never passed off as
    /// complete. Nil when blank.
    public static func resolvedDiagnostic(_ log: String?) -> String? {
        guard let log else { return nil }
        let trimmed = log.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.count > maxDiagnosticCharacters else { return trimmed }
        return String(trimmed.prefix(maxDiagnosticCharacters))
            + diagnosticTruncationMarker
    }
}

// MARK: - Actions

public struct MacStateAction565: Equatable {
    public let label: String
    public let isPrimary: Bool
    /// Keyboard equivalent: Return for primary, Escape for
    /// secondary. The same action is mirrored in the menu bar.
    public let keyEquivalent: String
    public let accessibilityIdentifier: String

    public init?(label: String?, hasHandler: Bool, isPrimary: Bool) {
        guard hasHandler, let label else { return nil }
        let trimmed = MacStateKit565.capped(label, limit: 80)
        guard !trimmed.isEmpty else { return nil }
        self.label = trimmed
        self.isPrimary = isPrimary
        self.keyEquivalent = isPrimary ? "return" : "escape"
        self.accessibilityIdentifier = isPrimary
            ? "linkpoint_state_block_primary_cta"
            : "linkpoint_state_block_secondary_cta"
    }
}

// MARK: - State block presentation

public struct MacStateBlock565: Equatable {
    public let kind: MacStateKind565
    public let title: String?
    /// Resolved message, or nil when `messageKey` carries the
    /// localised fallback instead.
    public let message: String?
    public let messageKey: String?
    public let showsLoader: Bool
    /// Determinate progress, loading kind only (defect 2).
    public let progress: Double?
    public let diagnostic: String?
    public let actions: [MacStateAction565]
    public let blockWidth: Double

    public init(kind: MacStateKind565,
                title: String? = nil,
                message: String,
                progress: Double? = nil,
                diagnosticLog: String? = nil,
                primaryLabel: String? = nil,
                hasPrimaryHandler: Bool = false,
                secondaryLabel: String? = nil,
                hasSecondaryHandler: Bool = false,
                windowWidth: Double = MacStateKit565.maxBlockWidth
                    + MacStateKit565.windowHorizontalPadding) {
        self.kind = kind
        let resolvedTitle = title.map {
            MacStateKit565.capped($0, limit: MacStateKit565.maxTitleCharacters)
        }
        self.title = (resolvedTitle?.isEmpty == false) ? resolvedTitle : nil
        let resolvedMessage = MacStateKit565.capped(
            message, limit: MacStateKit565.maxMessageCharacters)
        if resolvedMessage.isEmpty {
            self.message = nil
            self.messageKey = kind.fallbackMessageKey
        } else {
            self.message = resolvedMessage
            self.messageKey = nil
        }
        let clamped = kind == .loading
            ? MacStateKit565.clampProgress(progress) : nil
        self.progress = clamped
        self.showsLoader = kind == .loading && clamped == nil
        self.diagnostic = MacStateKit565.resolvedDiagnostic(diagnosticLog)
        self.actions = [
            MacStateAction565(label: primaryLabel,
                              hasHandler: hasPrimaryHandler, isPrimary: true),
            MacStateAction565(label: secondaryLabel,
                              hasHandler: hasSecondaryHandler, isPrimary: false),
        ].compactMap { $0 }
        self.blockWidth = MacStateKit565.blockWidth(windowWidth: windowWidth)
    }
}

// MARK: - Skeletons

public enum MacSkeletonKind565: String, Equatable {
    case cardList
    case tree
    case detail

    public var accessibilityIdentifier: String {
        switch self {
        case .cardList: return "skeleton_card_list"
        case .tree: return "skeleton_tree"
        case .detail: return "skeleton_detail"
        }
    }
}

public struct MacSkeletonBar565: Equatable {
    public let widthFraction: Double
    public let height: Double
    public let indent: Double
    /// Multiplier on the shared shimmer alpha (origin used
    /// 1.0 / 0.9 / 0.85 steps).
    public let alphaScale: Double

    public init(widthFraction: Double, height: Double,
                indent: Double = 0, alphaScale: Double = 1) {
        // Non-finite fractions fall back instead of rendering
        // a NaN-width bar (origin defect 5).
        self.widthFraction = widthFraction.isFinite
            ? min(1, max(0.05, widthFraction)) : 0.5
        self.height = height.isFinite ? max(1, height) : 12
        self.indent = indent.isFinite ? max(0, indent) : 0
        self.alphaScale = alphaScale.isFinite
            ? min(1, max(0, alphaScale)) : 1
    }
}

public struct MacSkeletonPlan565: Equatable {
    public let kind: MacSkeletonKind565
    public let bars: [MacSkeletonBar565]
    /// Polite loading announcement; `labelKey` is the localised
    /// fallback when no explicit label is supplied.
    public let label: String?
    public let labelKey: String?
    public let announcementPriority: MacStateAnnouncement565 = .polite

    private init(kind: MacSkeletonKind565, bars: [MacSkeletonBar565],
                 label: String?) {
        self.kind = kind
        self.bars = bars
        let trimmed = label.map {
            MacStateKit565.capped($0, limit: 200)
        }
        if let trimmed, !trimmed.isEmpty {
            self.label = trimmed
            self.labelKey = nil
        } else {
            self.label = nil
            self.labelKey = "loading_state_default"
        }
    }

    /// Card list: default 3 cards, clamped 1...12 (defect 4).
    /// Each card contributes its two text bars (the 36 pt
    /// thumbnail block is shell layout, not policy).
    public static func cardList(count: Int = 3,
                                label: String? = nil) -> MacSkeletonPlan565 {
        let cards = min(MacStateKit565.maxSkeletonCards, max(1, count))
        var bars: [MacSkeletonBar565] = []
        for index in 0..<cards {
            let even = index % 2 == 0
            bars.append(MacSkeletonBar565(
                widthFraction: even ? 0.62 : 0.74, height: 14))
            bars.append(MacSkeletonBar565(
                widthFraction: even ? 0.42 : 0.52, height: 10,
                alphaScale: 0.85))
        }
        return MacSkeletonPlan565(kind: .cardList, bars: bars, label: label)
    }

    /// Tree: default 5 rows, clamped 1...24 (defect 4), indent
    /// cycle 0/18/36 pt and fraction cycle 0.55/0.48/0.64.
    public static func tree(rows: Int = 5,
                            label: String? = nil) -> MacSkeletonPlan565 {
        let count = min(MacStateKit565.maxSkeletonTreeRows, max(1, rows))
        let indents = [0.0, 18.0, 36.0]
        let fractions = [0.55, 0.48, 0.64]
        let bars = (0..<count).map { index in
            MacSkeletonBar565(widthFraction: fractions[index % 3],
                              height: 12, indent: indents[index % 3])
        }
        return MacSkeletonPlan565(kind: .tree, bars: bars, label: label)
    }

    /// Detail: title bar, two body bars, then the two action
    /// blocks represented as full-width bars at reduced alpha.
    public static func detail(label: String? = nil) -> MacSkeletonPlan565 {
        MacSkeletonPlan565(kind: .detail, bars: [
            MacSkeletonBar565(widthFraction: 0.52, height: 16),
            MacSkeletonBar565(widthFraction: 0.92, height: 11,
                              alphaScale: 0.9),
            MacSkeletonBar565(widthFraction: 0.78, height: 11,
                              alphaScale: 0.85),
            MacSkeletonBar565(widthFraction: 1, height: 28),
            MacSkeletonBar565(widthFraction: 1, height: 28,
                              alphaScale: 0.85),
        ], label: label)
    }
}

// MARK: - Shimmer

public enum MacShimmer565 {
    /// Alpha at a point in the 1050 ms reverse-repeating cycle.
    /// Reduced motion, an occluded/background window, or a
    /// non-finite phase pin the midpoint 0.55 (defect 7).
    public static func alpha(phaseMs: Double,
                             reducedMotion: Bool,
                             windowVisible: Bool = true) -> Double {
        let midpoint = (MacStateKit565.shimmerMinAlpha
            + MacStateKit565.shimmerMaxAlpha) / 2
        guard !reducedMotion, windowVisible, phaseMs.isFinite else {
            return midpoint
        }
        let period = Double(MacStateKit565.shimmerDurationMs) * 2
        var phase = phaseMs.truncatingRemainder(dividingBy: period)
        if phase < 0 { phase += period }
        let half = Double(MacStateKit565.shimmerDurationMs)
        let t = phase <= half ? phase / half : (period - phase) / half
        return MacStateKit565.shimmerMinAlpha
            + (MacStateKit565.shimmerMaxAlpha
                - MacStateKit565.shimmerMinAlpha) * t
    }
}
