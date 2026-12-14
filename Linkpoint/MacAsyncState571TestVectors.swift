// Mirror cycle 571 (macOS) test vectors for
// MacAsyncState571. Pure checks, no XCTest dependency;
// runAll() returns the names of any failing vectors.

import Foundation

public enum MacAsyncState571TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias A = MacAsyncState571

        func kind<Item>(_ r: A.GridResolution<Item>) -> String {
            switch r.state {
            case .idle: return "idle"
            case .loading: return "loading"
            case .loaded: return "loaded"
            case .empty: return "empty"
            case .timedOut: return "timedOut"
            case .error: return "error"
            }
        }

        // Grid resolver precedence + tab isolation.
        var s = A.GridSearchSnapshot()
        check("grid-idle", kind(A.resolveGridSearch(
            snapshot: s, tab: "places", items: [Int]())) == "idle")
        s.searching = true
        check("grid-loading", kind(A.resolveGridSearch(
            snapshot: s, tab: "places", items: [1])) == "loading")
        check("grid-loading-other-tab", kind(A.resolveGridSearch(
            snapshot: s, tab: "people", items: [Int]())) == "idle")
        s = A.GridSearchSnapshot(hasSearched: true, timedOut: true)
        check("grid-timeout", kind(A.resolveGridSearch(
            snapshot: s, tab: "places", items: [Int]())) == "timedOut")
        let stale = A.resolveGridSearch(
            snapshot: s, tab: "places", items: [1, 2])
        check("grid-stale-loaded", kind(stale) == "loaded"
            && stale.staleAfterTimeout)
        s = A.GridSearchSnapshot(hasSearched: true, failed: true)
        check("grid-failed-not-empty", kind(A.resolveGridSearch(
            snapshot: s, tab: "places", items: [Int]())) == "error")
        s = A.GridSearchSnapshot(hasSearched: true)
        check("grid-empty", kind(A.resolveGridSearch(
            snapshot: s, tab: "places", items: [Int]())) == "empty")
        check("grid-empty-other-tab", kind(A.resolveGridSearch(
            snapshot: s, tab: "events", items: [Int]())) == "idle")
        s = A.GridSearchSnapshot(timedOut: true, failed: true)
        check("grid-timeout-above-error", kind(A.resolveGridSearch(
            snapshot: s, tab: "places", items: [Int]())) == "timedOut")

        // Inventory picker resolver.
        func invKind(_ st: A.LoadState<[Int]>) -> String {
            switch st {
            case .idle: return "idle"
            case .loading(let l): return "loading:\(l ?? "-")"
            case .loaded: return "loaded"
            case .empty: return "empty"
            case .timedOut(let m): return "timedOut:\(m ?? "-")"
            case .error(let m): return "error:\(m ?? "-")"
            }
        }
        check("inv-loading", invKind(A.resolveInventoryPicker(
            folder: .loading(label: "Fetch"), items: [1]))
            == "loading:Fetch")
        check("inv-error", invKind(A.resolveInventoryPicker(
            folder: .error(message: "Boom"), items: [1]))
            == "error:Boom")
        check("inv-timeout", invKind(A.resolveInventoryPicker(
            folder: .timedOut(message: nil), items: [Int]()))
            == "timedOut:-")
        check("inv-idle-empty", invKind(A.resolveInventoryPicker(
            folder: .idle, items: [Int]())) == "empty")
        check("inv-loaded", invKind(A.resolveInventoryPicker(
            folder: .loaded(()), items: [1])) == "loaded")
        check("inv-loaded-empty", invKind(A.resolveInventoryPicker(
            folder: .loaded(()), items: [Int]())) == "empty")

        // Message resolution incl. blank-fallback defect fix.
        check("msg-primary", A.resolveMessage(
            primary: "  Hi ", override: "Other", fallback: "FB")
            == "Hi")
        check("msg-override", A.resolveMessage(
            primary: "  ", override: " Other ", fallback: "FB")
            == "Other")
        check("msg-fallback-trim", A.resolveMessage(
            primary: nil, override: nil, fallback: " FB ") == "FB")
        check("msg-blank-fallback", A.resolveMessage(
            primary: nil, override: "", fallback: "   ")
            == A.defaultError)
        check("msg-blank-success", A.bannerText(
            for: .success(message: "  ")) == A.defaultSuccess)
        check("msg-blank-error", A.bannerText(
            for: .error(message: "")) == A.defaultError)
        check("msg-idle-nil", A.bannerText(for: .idle) == nil)
        check("msg-running-default", A.bannerText(
            for: .running(label: nil)) == "Working…")

        // Presentation: macOS parameters.
        let timeout = A.presentation(
            for: A.LoadState<Int>.timedOut(message: nil),
            hasRetryHandler: true, hasDismissHandler: true)
        check("pres-timeout", timeout.symbol == "clock"
            && timeout.showsRetry && timeout.retryShortcut == "Cmd-R"
            && timeout.dismissShortcut == "Esc"
            && timeout.announcement == .politeKeyWindowOnly
            && timeout.minActionHeightPt == 28)
        let noRetry = A.presentation(
            for: A.LoadState<Int>.error(message: nil),
            hasRetryHandler: false, hasDismissHandler: false)
        check("pres-error-noretry", !noRetry.showsRetry
            && noRetry.retryShortcut == nil
            && noRetry.symbol == "exclamationmark.triangle")
        let loaded = A.presentation(
            for: A.LoadState<Int>.loaded(1),
            hasRetryHandler: true, hasDismissHandler: true)
        check("pres-loaded-quiet", loaded.announcement == .none
            && !loaded.showsRetry && loaded.symbol == nil)
        let running = A.presentation(
            for: A.ActionFeedback.running(label: nil),
            hasRetryHandler: false, hasDismissHandler: false,
            cancellable: true)
        check("pres-running", running.cancelShortcut == "Cmd-."
            && running.staticProgressWhenReduceMotion)
        let success = A.presentation(
            for: A.ActionFeedback.success(message: "Saved"),
            hasRetryHandler: true, hasDismissHandler: true,
            cancellable: false)
        check("pres-success", success.symbol == "checkmark.circle"
            && !success.showsRetry && success.showsDismiss)
        check("catalog", A.localisationKeys.count == 6
            && A.adoptingWorkflows.count == 7)
        return failures
    }
}
