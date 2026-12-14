// Linkpoint for macOS — shared async load/action state
// contract (mirror cycle 571).
//
// Origin: Android PR #523 "shared async state feedback",
// merge cdd4c49b827b36de0bc9eb12e39d4ef19d948291 (head
// 36120857, base e00c5c5b, 25f): AsyncUiState.kt
// (AsyncLoadState / AsyncActionFeedback sealed contracts,
// resolveGridSearchLoadState, resolveInventoryPickerLoadState),
// LinkpointAsyncStateView.kt (container + inline banner,
// polite live region, 48dp action targets, resolveMessage),
// GridSearchState.timedOut in core (set when no reply
// arrives, cleared on retry), 19 strings x 10 locales, and
// adoption across grid search, profile extras, voice, chat,
// inventory dialogs, info screens and Build Studio.
//
// macOS translation (never an iOS/Android copy): Swift +
// SwiftUI, Filament on Metal, macosArm64/macosX64. State is
// PER WINDOW / PER TOOL in the multi-window shell — a search
// timing out in one window never banners another; VoiceOver
// announcements fire only for the key window (background
// windows update silently and announce on becoming key if
// still terminal). Pointer + keyboard parameters replace
// touch: 28pt minimum action height (macOS pointer target,
// not Android's 48dp), Retry is reachable by Tab and by
// Cmd-R while its banner is in the key window, Dismiss by
// Esc, running actions expose Cmd-. cancel where the origin
// workflow supports cancellation. Banners sit in the window
// status area / toolbar-adjacent strip, never as modal
// sheets, so resizable windows keep the world visible.
// Reduce Motion swaps the spinner for static progress text;
// Increase Contrast uses semantic colours, not a fixed
// 0.25-alpha border. No sandbox/entitlement change: state
// is in-memory only, nothing is persisted to disk.
//
// Defects in the origin, not copied: resolveMessage
// returned an untrimmed, possibly blank fallback (blank UI);
// Success/Error messages were non-null but could be blank
// and rendered an empty banner; the grid resolver has no
// Error outcome, so a failed search reads as Empty — here
// `failed` is an explicit snapshot input ranked above
// Empty; a stale non-empty result list masked a timeout
// with no indication — here loaded-after-timeout carries
// `staleAfterTimeout` so the UI can badge it. #540
// remainder still owed, not folded in.

import Foundation

public enum MacAsyncState571 {

    // MARK: - Load state

    public enum LoadState<Payload> {
        case idle
        case loading(label: String?)
        case loaded(Payload)
        case empty(message: String?)
        case timedOut(message: String?)
        case error(message: String?)
    }

    public enum ActionFeedback: Equatable {
        case idle
        case running(label: String?)
        case success(message: String)
        case error(message: String)
    }

    // MARK: - Grid search resolver

    public struct GridSearchSnapshot: Equatable {
        public var searching: Bool
        public var hasSearched: Bool
        public var timedOut: Bool
        /// Extension over the origin: a failed search must
        /// not read as zero matches.
        public var failed: Bool
        public var tab: String
        public init(searching: Bool = false,
                    hasSearched: Bool = false,
                    timedOut: Bool = false,
                    failed: Bool = false,
                    tab: String = "places") {
            self.searching = searching
            self.hasSearched = hasSearched
            self.timedOut = timedOut
            self.failed = failed
            self.tab = tab
        }
    }

    public struct GridResolution<Item> {
        public var state: LoadState<[Item]>
        /// True when results are shown but the latest search
        /// for this tab timed out or failed over them.
        public var staleAfterTimeout: Bool
    }

    /// Precedence (origin order, error inserted above empty):
    /// loading (this tab) > loaded (non-empty) > timedOut
    /// (this tab) > error (this tab) > empty (searched, this
    /// tab) > idle. Other tabs' flags never leak in.
    public static func resolveGridSearch<Item>(
        snapshot: GridSearchSnapshot, tab: String, items: [Item]
    ) -> GridResolution<Item> {
        let mine = snapshot.tab == tab
        if snapshot.searching && mine {
            return GridResolution(state: .loading(label: nil),
                                  staleAfterTimeout: false)
        }
        if !items.isEmpty {
            return GridResolution(
                state: .loaded(items),
                staleAfterTimeout: mine
                    && (snapshot.timedOut || snapshot.failed))
        }
        if snapshot.timedOut && mine {
            return GridResolution(state: .timedOut(message: nil),
                                  staleAfterTimeout: false)
        }
        if snapshot.failed && mine {
            return GridResolution(state: .error(message: nil),
                                  staleAfterTimeout: false)
        }
        if snapshot.hasSearched && mine {
            return GridResolution(state: .empty(message: nil),
                                  staleAfterTimeout: false)
        }
        return GridResolution(state: .idle, staleAfterTimeout: false)
    }

    // MARK: - Inventory picker resolver

    /// Folder-fetch state combined with loaded items:
    /// loading/error/timedOut pass through with their
    /// label/message; idle/empty/loaded collapse to empty
    /// vs loaded by item count.
    public static func resolveInventoryPicker<Item>(
        folder: LoadState<Void>, items: [Item]
    ) -> LoadState<[Item]> {
        switch folder {
        case .loading(let label): return .loading(label: label)
        case .error(let message): return .error(message: message)
        case .timedOut(let message): return .timedOut(message: message)
        case .idle, .empty, .loaded:
            return items.isEmpty ? .empty(message: nil) : .loaded(items)
        }
    }

    // MARK: - Message resolution

    public static let defaultEmpty = "Nothing to display yet."
    public static let defaultTimeout =
        "This request timed out. Please try again."
    public static let defaultError =
        "Something went wrong. Please try again."
    public static let defaultSuccess = "Done."

    /// Trimmed primary, else trimmed override, else trimmed
    /// fallback; a blank fallback yields `lastResort` so the
    /// banner can never render empty (origin defect fixed).
    public static func resolveMessage(primary: String?,
                                      override: String?,
                                      fallback: String,
                                      lastResort: String = defaultError)
        -> String {
        for candidate in [primary, override] {
            let trimmed = candidate?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty { return trimmed }
        }
        let trimmedFallback = fallback
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedFallback.isEmpty ? lastResort : trimmedFallback
    }

    // MARK: - Presentation plan (macOS parameters)

    public enum Announcement: Equatable {
        case none
        /// Polite VoiceOver announcement, key window only.
        case politeKeyWindowOnly
    }

    public struct Presentation: Equatable {
        public var symbol: String?
        public var showsRetry: Bool
        public var showsDismiss: Bool
        public var announcement: Announcement
        /// macOS pointer target, points (origin: 48dp touch).
        public var minActionHeightPt: Double
        public var retryShortcut: String?
        public var dismissShortcut: String?
        public var cancelShortcut: String?
        /// Reduce Motion: static text instead of a spinner.
        public var staticProgressWhenReduceMotion: Bool
    }

    public static let minActionHeightPt: Double = 28

    public static func presentation<Payload>(
        for state: LoadState<Payload>,
        hasRetryHandler: Bool, hasDismissHandler: Bool
    ) -> Presentation {
        switch state {
        case .idle, .loaded:
            return Presentation(symbol: nil, showsRetry: false,
                showsDismiss: false, announcement: .none,
                minActionHeightPt: minActionHeightPt,
                retryShortcut: nil, dismissShortcut: nil,
                cancelShortcut: nil,
                staticProgressWhenReduceMotion: false)
        case .loading:
            return Presentation(symbol: nil, showsRetry: false,
                showsDismiss: false,
                announcement: .politeKeyWindowOnly,
                minActionHeightPt: minActionHeightPt,
                retryShortcut: nil, dismissShortcut: nil,
                cancelShortcut: "Cmd-.",
                staticProgressWhenReduceMotion: true)
        case .empty:
            return Presentation(symbol: "tray", showsRetry: false,
                showsDismiss: hasDismissHandler,
                announcement: .politeKeyWindowOnly,
                minActionHeightPt: minActionHeightPt,
                retryShortcut: nil,
                dismissShortcut: hasDismissHandler ? "Esc" : nil,
                cancelShortcut: nil,
                staticProgressWhenReduceMotion: false)
        case .timedOut:
            return failurePresentation(symbol: "clock",
                hasRetryHandler: hasRetryHandler,
                hasDismissHandler: hasDismissHandler)
        case .error:
            return failurePresentation(
                symbol: "exclamationmark.triangle",
                hasRetryHandler: hasRetryHandler,
                hasDismissHandler: hasDismissHandler)
        }
    }

    public static func presentation(
        for feedback: ActionFeedback,
        hasRetryHandler: Bool, hasDismissHandler: Bool,
        cancellable: Bool
    ) -> Presentation {
        switch feedback {
        case .idle:
            return Presentation(symbol: nil, showsRetry: false,
                showsDismiss: false, announcement: .none,
                minActionHeightPt: minActionHeightPt,
                retryShortcut: nil, dismissShortcut: nil,
                cancelShortcut: nil,
                staticProgressWhenReduceMotion: false)
        case .running:
            return Presentation(symbol: nil, showsRetry: false,
                showsDismiss: false,
                announcement: .politeKeyWindowOnly,
                minActionHeightPt: minActionHeightPt,
                retryShortcut: nil, dismissShortcut: nil,
                cancelShortcut: cancellable ? "Cmd-." : nil,
                staticProgressWhenReduceMotion: true)
        case .success:
            return Presentation(symbol: "checkmark.circle",
                showsRetry: false, showsDismiss: hasDismissHandler,
                announcement: .politeKeyWindowOnly,
                minActionHeightPt: minActionHeightPt,
                retryShortcut: nil,
                dismissShortcut: hasDismissHandler ? "Esc" : nil,
                cancelShortcut: nil,
                staticProgressWhenReduceMotion: false)
        case .error:
            return failurePresentation(
                symbol: "exclamationmark.triangle",
                hasRetryHandler: hasRetryHandler,
                hasDismissHandler: hasDismissHandler)
        }
    }

    private static func failurePresentation(
        symbol: String, hasRetryHandler: Bool,
        hasDismissHandler: Bool
    ) -> Presentation {
        Presentation(symbol: symbol, showsRetry: hasRetryHandler,
            showsDismiss: hasDismissHandler,
            announcement: .politeKeyWindowOnly,
            minActionHeightPt: minActionHeightPt,
            retryShortcut: hasRetryHandler ? "Cmd-R" : nil,
            dismissShortcut: hasDismissHandler ? "Esc" : nil,
            cancelShortcut: nil,
            staticProgressWhenReduceMotion: false)
    }

    /// Resolved banner text for action feedback; blank
    /// success/error messages fall back (origin defect).
    public static func bannerText(for feedback: ActionFeedback)
        -> String? {
        switch feedback {
        case .idle: return nil
        case .running(let label):
            return resolveMessage(primary: label, override: nil,
                                  fallback: "Working…",
                                  lastResort: "Working…")
        case .success(let message):
            return resolveMessage(primary: message, override: nil,
                                  fallback: defaultSuccess,
                                  lastResort: defaultSuccess)
        case .error(let message):
            return resolveMessage(primary: message, override: nil,
                                  fallback: defaultError)
        }
    }

    /// Localisation keys mirrored from the origin's 19 new
    /// strings (10 locales there; catalog owed here).
    public static let localisationKeys: [String] = [
        "async_state_empty_default", "async_state_timeout_default",
        "async_state_error_default", "grid_search_timed_out",
        "action_retry", "loading_state_default",
    ]

    /// Workflows adopting the contract in the origin; the
    /// macOS shell adopts the same set per window/tool.
    public static let adoptingWorkflows: [String] = [
        "gridSearch", "profileExtras", "voice", "chat",
        "inventoryDialogs", "infoScreens", "buildStudio",
    ]
}
