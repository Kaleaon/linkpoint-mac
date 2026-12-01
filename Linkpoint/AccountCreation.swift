import Foundation

// MARK: - In-viewer account creation (U-64, design §14) — macOS shell side
//
// Mirror of Windows session 175's WinUI 3 shell spec
// (`u64-account-creation-spec.md`, §§0–14), translated to macOS
// parameters, never copied: the JOIN modal is its own resizable
// desktop window (WKWebView, not WebView2), the ToS/T&C/Privacy
// pages are macOS sheets, the LINKS row is a section of the macOS
// login form, and Esc + a labelled CLOSE dismiss every window
// (the official floater has no close control — a web page must
// never trap the user, K-U64-3).
//
// What is NOT here: a Registration API client
// (`check_name` / `create_user` / `get_last_names`) — the legacy
// API is NOT the viewer path and must never be built against;
// account creation on OpenSim / custom grids (out-of-viewer, grid
// admin); any C-ABI addition (pure shell, zero new names);
// any live join against join.secondlife.com (JOE-GATED —
// creating a Linden account is a real-world action, never
// attempted by an agent).
//
// NO-LOG RULE (load-bearing): the `join` handoff carries the
// plaintext password in the URL. It is passed straight to the
// login form's password field and nowhere else — never to a log,
// never to telemetry, never into a string that could be formatted
// into an error message. Nothing in this file logs, and no
// caller may log a URL, a segment, or a `MacJoinPrefill`.

// MARK: - Endpoint constants (official viewer settings.xml, via the spec §0)

/// The one endpoint: the JoinURL web page. There is no signup API.
enum MacJoinEndpoints {
    /// JoinURL — the page the JOIN window loads.
    static let joinURL = "https://join.secondlife.com/"
    /// TermsOfServiceURL.
    static let termsOfServiceURL = "https://lindenlab.com/tos"
    /// TermsAndConditionsURL.
    static let termsAndConditionsURL = "https://lindenlab.com/legal/second-life-terms-and-conditions"
    /// PrivacyPolicyURL.
    static let privacyPolicyURL = "https://lindenlab.com/privacy"
}

// MARK: - The system-grid gate (spec §7, D-U64-4)
//
// The LINKS row is visible if and only if the selected grid's
// login URL has a host of `lindenlab.com` or `secondlife.com` or
// a subdomain of either — the base's `isSecondLifeLoginServer`
// rule (`Login.kt:139–143`), re-implemented shell-side because
// the C-ABI exports no getter for it and the flow is pure shell.
//
// DRIFT WARNING (G-U64-12): if the base's rule ever changes,
// this copy must follow in the same session. Do NOT reuse
// `LinkpointGrid.isSecondLife` for this gate: it is a substring
// check (`loginUrl.contains("lindenlab.com")`), which passes the
// evil hosts (`notlindenlab.com`, `lindenlab.com.evil.example`)
// this function rejects. That substring check is the pre-existing
// 16-char-truncation heuristic, not a gate — the U-64 gate must
// never be built on it.

/// Whether `loginUrl` belongs to a Linden system grid (Agni /
/// Aditi pass; OSgrid, Kitely, Local OpenSim, and every custom
/// grid fail). Host comparison is case-insensitive; a port or
/// path never affects the answer.
func macIsSecondLifeLoginServer(_ loginUrl: String) -> Bool {
    guard let host = URLComponents(string: loginUrl)?.host?.lowercased(),
          !host.isEmpty else {
        return false
    }
    for domain in ["lindenlab.com", "secondlife.com"] {
        if host == domain || host.hasSuffix("." + domain) {
            return true
        }
    }
    return false
}

// MARK: - The SLapp bridge parser (spec §4)
//
// The join page talks back through
// `secondlife:///app/floaterjoin/{ACTION}`. The shell intercepts
// these URLs BEFORE the frame navigates; intercepted URLs never
// load as pages.
//
// Parse rules (D-U64-5, decided in the spec): the prefix is
// exactly `secondlife:///app/floaterjoin/` (three slashes,
// lowercase scheme and path, matched case-sensitively); the path
// after the prefix is split on `/` FIRST, then each segment is
// percent-decoded — so a `%2F` inside a segment stays inside
// that segment and cannot smuggle an extra segment. `join`
// requires EXACTLY two segments (username, password); one,
// zero, or three-plus segments are rejected. An unknown action
// is ignored (forward-safe), never errored on.

/// What the interceptor does with one intercepted URL.
enum MacFloaterJoinAction: Equatable {
    /// `close` — close the JOIN window, persist nothing.
    case close
    /// `tos` — open the Terms of Service sheet.
    case termsOfService
    /// `tc` — open the Terms and Conditions sheet.
    case termsAndConditions
    /// `privacy` — open the Privacy Policy sheet.
    case privacy
    /// `join/<username>/<password>` — prefill the login form,
    /// then close the JOIN window. The password travels only
    /// into the form field — never log this value.
    case join(MacJoinPrefill)
    /// A well-formed `floaterjoin/…` URL with an unknown action
    /// — ignored; the window stays open, no error line.
    case ignored
    /// A malformed `join` handoff (wrong segment count, empty
    /// username) — the window shows the honest line and stays
    /// open. The rejection never includes the URL or any segment.
    case rejected
    /// Not a `floaterjoin/…` URL at all — not intercepted.
    case notIntercepted
}

/// The credential pair a valid `join` handoff carries. The
/// password lives only in the login form field from the moment
/// it is applied: never written to the Keychain, never written
/// to a profile, never logged.
struct MacJoinPrefill: Equatable {
    /// First name as the macOS login form holds it (see
    /// `macSplitJoinUsername`).
    var firstName: String
    /// Last name as the macOS login form holds it.
    var lastName: String
    /// The handoff password — form field only, never stored.
    var password: String
}

/// Split a join username into the macOS form's first/last name
/// fields. The name is carried verbatim — no `parseName`
/// normalisation at prefill time (spec §6, T14: `ruth.resident`
/// stays `ruth.resident`); the normal login path validates it
/// when the user presses Log In. A legacy `First Last` name
/// splits on the first space; a single username takes the base
/// `parseName` "Resident" default (see
/// `CoreLoginService.swift:39`) so the form stays log-in-able.
func macSplitJoinUsername(_ username: String) -> (firstName: String, lastName: String) {
    if let space = username.firstIndex(of: " ") {
        let first = String(username[..<space])
        let last = String(username[username.index(after: space)...])
        return (first, last.isEmpty ? "Resident" : last)
    }
    return (username, "Resident")
}

/// Parse one URL the web frame is about to navigate to. Pure
/// string work — no network, no web view. Operates on the raw
/// URL string, never on `URL.path`: Foundation percent-decodes
/// `path`, which would turn `%2F` into `/` BEFORE the split and
/// break the split-then-decode rule.
func macParseFloaterJoinURL(_ urlString: String) -> MacFloaterJoinAction {
    let prefix = "secondlife:///app/floaterjoin/"
    guard urlString.hasPrefix(prefix) else {
        return .notIntercepted
    }
    var rest = String(urlString.dropFirst(prefix.count))
    // A query or fragment is not part of the action shape.
    if let cut = rest.firstIndex(of: "?") ?? rest.firstIndex(of: "#") {
        rest = String(rest[..<cut])
    }
    // Split FIRST, then percent-decode each segment (T5/T6).
    let rawSegments = rest.split(separator: "/", omittingEmptySubsequences: false)
        .map(String.init)
    guard let rawAction = rawSegments.first else {
        return .rejected
    }
    let action = rawAction.removingPercentEncoding ?? rawAction
    switch action {
    case "close":
        return .close
    case "tos":
        return .termsOfService
    case "tc":
        return .termsAndConditions
    case "privacy":
        return .privacy
    case "join":
        let segments = Array(rawSegments.dropFirst())
        guard segments.count == 2 else {
            return .rejected
        }
        let username = segments[0].removingPercentEncoding ?? segments[0]
        let password = segments[1].removingPercentEncoding ?? segments[1]
        guard !username.isEmpty else {
            return .rejected
        }
        let (firstName, lastName) = macSplitJoinUsername(username)
        return .join(MacJoinPrefill(firstName: firstName, lastName: lastName, password: password))
    default:
        return .ignored
    }
}

// MARK: - The ToS / T&C / Privacy sheets (spec §5)

/// Which legal sheet a bridge action opens, with its real title
/// (no invented screen code — K-U64-5) and its pinned URL.
enum MacJoinLegalSheet: Equatable {
    case termsOfService
    case termsAndConditions
    case privacyPolicy

    var title: String {
        switch self {
        case .termsOfService: return "TERMS OF SERVICE"
        case .termsAndConditions: return "TERMS AND CONDITIONS"
        case .privacyPolicy: return "PRIVACY POLICY"
        }
    }

    var urlString: String {
        switch self {
        case .termsOfService: return MacJoinEndpoints.termsOfServiceURL
        case .termsAndConditions: return MacJoinEndpoints.termsAndConditionsURL
        case .privacyPolicy: return MacJoinEndpoints.privacyPolicyURL
        }
    }
}

// MARK: - In-flow navigation rule (spec §3.2)
//
// The JOIN frame navigates ONLY within the join flow: hosts of
// `secondlife.com` / `lindenlab.com` (or their subdomains).
// Anything else that is not a SLapp bridge URL is blocked and
// shown as a local error line — the join page must never become
// a general browser. The four endpoint URLs all pass this rule.

/// Whether the frame may navigate to `urlString` as an ordinary
/// web page (bridge URLs are handled by the interceptor first
/// and never reach this check).
func macJoinAllowsNavigation(to urlString: String) -> Bool {
    guard let host = URLComponents(string: urlString)?.host?.lowercased(),
          !host.isEmpty else {
        return false
    }
    for domain in ["lindenlab.com", "secondlife.com"] {
        if host == domain || host.hasSuffix("." + domain) {
            return true
        }
    }
    return false
}
