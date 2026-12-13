import Foundation

// MARK: - Buy Land covenant timeout + inline error (cycle 522)
//
// Android PR #366 "Add covenant timeout, reachable retry, and
// inline purchase error banner in BuyLandModal" (merge
// 1b188f00, head 705bb7a5, base fea8865c, 3 files +128/-29;
// shipped: ancestor of aaf71c41, direct tag v2.0.0.433
// "Linkpoint 2.0.331"). Semantics from the diff: covenant
// request moved into LaunchedEffect(covenantId, retryNonce);
// exception -> CovenantLoadState.Failed(localized fallback),
// no reply in COVENANT_REPLY_TIMEOUT_MS = 8_000 -> Failed
// (timeout string); reply arrival cancels the pending delay.
// Retry becomes full-width, 48dp min height, testTag
// buy_land_covenant_retry_btn, discarded runCatching removed.
// submissionError state: set on Rejected / Disconnected
// (still forwarded to onStatus), cleared on ownership-mode,
// group, covenant-acceptance edits, retry, and success;
// rendered as an inline polite-status banner above the
// action bar. Three localized strings added.
//
// Prior mac credit, untouched: MacObjectBuySheet (cycle 463,
// object buy sheet, polite live region, accessibility ids),
// MacParcelAdminGate491. No Buy Land / estate-covenant /
// parcel-purchase surface existed on macOS — that is the gap;
// this file is the pure policy a future sheet wires to, no
// wire behaviour invented (request/reply verbs are base's).
//
// macOS translation (never an iOS/Android copy):
// - The modal becomes a sheet attached to the session
//   NSWindow; state is per-sheet-instance, so a second
//   window's purchase never clears or inherits this error.
// - No 48pt touch floor: Retry is a standard macOS button,
//   reachable by Tab traversal and Return when focused;
//   Escape cancels the sheet (mouse + keyboard parameters).
// - Polite status becomes a VoiceOver announcement; the
//   banner also carries an accessibility identifier with
//   the Android testTag name for parity of test intent.
// - Menu bar untouched: no Command chord is claimed.
// - No entitlement change; covenant text is not file access.
//
// Defects in the Android slice, recorded, not copied:
// (1) Raw exception message is shown to the user when
//     non-blank — here failures are typed reasons mapped to
//     localized keys, never raw error text.
// (2) Timeout and disconnected are conflated (a dead
//     session waits the full 8s then says "timed out") —
//     here disconnected fails immediately as its own reason.
// (3) No generation guard beyond effect cancellation: a
//     late reply for a superseded retry can satisfy the new
//     attempt — here every attempt carries a generation and
//     stale replies/timeouts are ignored.
// (4) submissionError is not cleared when the parcel or
//     price changes, so a stale rejection can describe a
//     different purchase — here any input edit clears it.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacBuyLand522 {

    /// Android COVENANT_REPLY_TIMEOUT_MS, kept identical so
    /// both shells give the simulator the same 8 seconds.
    static let covenantReplyTimeoutMs = 8_000

    enum CovenantFailure: Equatable {
        case timeout
        case requestFailed
        case disconnected

        /// Localized-string key; raw error text never surfaces.
        var localizationKey: String {
            switch self {
            case .timeout:
                return "commerce_buy_land_covenant_timeout"
            case .requestFailed:
                return "commerce_buy_land_covenant_request_failed"
            case .disconnected:
                return "commerce_buy_land_disconnected"
            }
        }
    }

    enum CovenantState: Equatable {
        case loading(generation: Int)
        case loaded(covenantId: String, requiresAcceptance: Bool)
        case failed(CovenantFailure, generation: Int)
    }

    enum SubmissionError: Equatable {
        case rejected(reason: String)
        case disconnected

        var localizationKey: String {
            switch self {
            case .rejected:
                return "commerce_buy_land_rejected"
            case .disconnected:
                return "commerce_buy_land_disconnected"
            }
        }
    }

    /// Per-sheet state. One instance per Buy Land sheet in
    /// one window; nothing here is app-global.
    struct State: Equatable {
        var covenant: CovenantState = .loading(generation: 0)
        var submissionError: SubmissionError?
        /// VoiceOver announcement owed for the banner, if any.
        var pendingAnnouncement: String?

        /// Begin (or retry) a covenant request. Retry also
        /// clears any submission error, as on Android.
        mutating func beginCovenantRequest(connected: Bool) {
            submissionError = nil
            let next: Int
            switch covenant {
            case .loading(let g), .failed(_, let g):
                next = g + 1
            case .loaded:
                next = 1
            }
            covenant = connected
                ? .loading(generation: next)
                : .failed(.disconnected, generation: next)
        }

        /// Reply arrived; ignored unless it answers the
        /// current loading generation.
        mutating func covenantReply(
            generation: Int, covenantId: String,
            requiresAcceptance: Bool
        ) {
            guard case .loading(let g) = covenant, g == generation
            else { return }
            covenant = .loaded(
                covenantId: covenantId,
                requiresAcceptance: requiresAcceptance)
        }

        /// The 8s timer fired; same generation guard, so a
        /// timer from a superseded attempt cannot fail the
        /// current one, and a loaded covenant never times out.
        mutating func covenantTimedOut(generation: Int) {
            guard case .loading(let g) = covenant, g == generation
            else { return }
            covenant = .failed(.timeout, generation: g)
        }

        mutating func covenantRequestThrew(generation: Int) {
            guard case .loading(let g) = covenant, g == generation
            else { return }
            covenant = .failed(.requestFailed, generation: g)
        }

        /// Any purchase-input edit clears the inline error:
        /// ownership mode, group, covenant acceptance — and,
        /// beyond Android, parcel or price changes.
        mutating func inputEdited() {
            submissionError = nil
        }

        mutating func submissionRejected(reason: String) {
            submissionError = .rejected(reason: reason)
            pendingAnnouncement = "commerce_buy_land_rejected"
        }

        mutating func submissionDisconnected() {
            submissionError = .disconnected
            pendingAnnouncement = "commerce_buy_land_disconnected"
        }

        mutating func submissionSent() {
            submissionError = nil
        }

        /// Retry is offered exactly when the covenant failed;
        /// the sheet wires it as a standard Tab-reachable
        /// button (Return activates when focused).
        var retryOffered: Bool {
            if case .failed = covenant { return true }
            return false
        }

        /// Purchase may proceed only with a loaded covenant
        /// (acceptance itself is the sheet's checkbox state).
        var covenantReady: Bool {
            if case .loaded = covenant { return true }
            return false
        }
    }
}
