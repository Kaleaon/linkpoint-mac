import AppKit
import Foundation
import LinkpointBase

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
// Mirror cycle 26 (Dec 1, 2026) wires this file to the CORE half
// (linkpoint-base remote main `0f915818`, core commit; landing
// record docs/WORK-QUEUE.md:2297; `JoinFlow.kt` +237 /
// `JoinFlowTest.kt` +169, blob `ff89973b…` / `6b0b2e07…`):
//   * the system-grid gate now CALLS the core gate
//     (`JoinFlow.isAccountCreationAvailable`, which delegates to
//     `LoginClient.isSecondLifeLoginServer`, Login.kt:139) instead
//     of the cycle-20 transliteration — the host-or-subdomain rule
//     is kept below as the oracle the core call must satisfy, so
//     the first Xcode build can check the call against it;
//   * the bridge parser is re-shaped to core `JoinFlow.parse`
//     exactly (scheme case-insensitive, extra segments ignored,
//     strict percent-decode, D64.3 blank-username / empty-password
//     refusal, query/fragment stripped at the first delimiter);
//   * FORGOT PASSWORD? is built (G-U64-1 CLOSED — the URL is now
//     pinned in core: `http://secondlife.com/account/request.php`,
//     http as shipped, opened EXTERNALLY, never in a floater).
// The URL constants and the parser stay transliterated: no
// in-repo pattern pins how a Kotlin `const val` or a sealed
// interface crosses to Swift (no `const`-value or sealed-interface
// consumption exists anywhere in this repo), and the framework
// binary is not present here (Frameworks/ is empty by design) —
// so no core spelling for them is faked. The would-be spellings
// are recorded at each site as TODO(first-Xcode-build) pins.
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
//
// Transliterated from core `JoinFlow` (remote main `0f915818`):
// JOIN_URL / TERMS_OF_SERVICE_URL / TERMS_AND_CONDITIONS_URL /
// PRIVACY_POLICY_URL / FORGOT_PASSWORD_URL. No in-repo pattern
// pins how a Kotlin `const val` in an object crosses to Swift,
// so the constants stay shell-side — TODO(first-Xcode-build):
// read the generated header and, if the consts export cleanly
// (candidate: `JoinFlow.shared.joinURL` et al — UNPINNED, do not
// assume), replace this enum with the core values in this file
// only. The values below are byte-identical to core's (verified
// against the remote blob, not the local base-seed clone).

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
    /// The forgot-password page (`forgot_password_url`,
    /// `skins/default/xui/en/panel_login.xml`). `http` as shipped
    /// — the official viewer opens it in the EXTERNAL browser
    /// (`LLWeb::loadURLExternal`), never in a floater. Core carries
    /// the value verbatim and does not upgrade it; this shell does
    /// not upgrade it either (G-U64-1 CLOSED, cycle 26).
    static let forgotPasswordURL = "http://secondlife.com/account/request.php"
}

// MARK: - Forgot password (U-64, mirror cycle 26)
//
// The official viewer opens the forgot-password page in the
// EXTERNAL browser, never in a floater — so does this shell:
// `NSWorkspace.open`, no web frame, no sheet, no state carried
// out. Gated to system grids by the same core gate as
// create-account (core `JoinFlow.isForgotPasswordAvailable`).

/// Open the pinned forgot-password page in the user's web browser.
/// Returns whether the system accepted the open request. Never
/// logs the URL (it carries no secret, but the no-log rule is
/// kept uniform for every U-64 URL).
func macOpenForgotPasswordExternally() -> Bool {
    macOpenURLExternally(MacJoinEndpoints.forgotPasswordURL)
}

/// Open one URL in the user's web browser (external — never a
/// viewer web frame). A tiny seam so the call sites never touch
/// AppKit directly.
func macOpenURLExternally(_ urlString: String) -> Bool {
    guard let url = URL(string: urlString) else { return false }
    return NSWorkspace.shared.open(url)
}

// MARK: - The system-grid gate (spec §7, D-U64-4)
//
// The LINKS row is visible if and only if the selected grid's
// login URL has a host of `lindenlab.com` or `secondlife.com` or
// a subdomain of either.
//
// CYCLE 26: the gate now CALLS the core gate —
// `JoinFlow.isAccountCreationAvailable(grid:)`, which delegates to
// `LoginClient.isSecondLifeLoginServer` (Login.kt:139, remote main
// `0f915818`). The key/label of the throwaway `Grid` are
// irrelevant to the gate (only `loginUrl` is read); the spelling
// follows the in-repo `LoginClient.shared.hashPassword` /
// `LinkpointBase.Grid(key:label:loginUrl:)` patterns in
// `LinkpointBaseLoginService.swift`.
//
// TODO(first-Xcode-build): confirm `JoinFlow.shared` +
// `isAccountCreationAvailable(grid:)` against the generated
// header (`LinkpointBase.framework/Headers/LinkpointBase-Swift.h`)
// and correct the spelling in this function only. The rule the
// call must satisfy — the oracle, kept here as documentation so
// the first build can check the call against it (core
// `LoginClient.isSecondLifeLoginServer`: host-or-subdomain,
// case-insensitive; a port, path, userinfo, or IPv6 literal never
// affects the answer; a hostless URL is false):
//   host == "lindenlab.com" || host ends ".lindenlab.com", or the
//   same for "secondlife.com".
//
// DRIFT, CLOSED in this cycle (G-U64-12): the cycle-20
// transliteration is gone — there is now exactly one gate, the
// core's, so the base's rule can no longer drift from this copy.
// Do NOT reuse `LinkpointGrid.isSecondLife` for this gate: it is
// a substring check (`loginUrl.contains("lindenlab.com")`), which
// passes the evil hosts (`notlindenlab.com`,
// `lindenlab.com.evil.example`) the core gate rejects. That
// substring check's one remaining use — the 16-char password
// truncation in `LinkpointBaseLoginService.hashPassword` — is
// recorded as follow-up in docs/MIRROR-CYCLE-26.md, not rewritten
// here: it is login-path code outside this chunk, and its fix
// belongs to its own session.

/// Whether `loginUrl` belongs to a Linden system grid (Agni /
/// Aditi pass; OSgrid, Kitely, Local OpenSim, and every custom
/// grid fail), via the core gate.
func macIsSecondLifeLoginServer(_ loginUrl: String) -> Bool {
    // TODO(first-Xcode-build): confirm the export spelling
    // `JoinFlow.shared.isAccountCreationAvailable(grid:)` — see
    // the banner above. No Xcode compile exists on this machine.
    JoinFlow.shared.isAccountCreationAvailable(
        grid: LinkpointBase.Grid(key: "gate-check", label: "Gate check", loginUrl: loginUrl))
}

// MARK: - The SLapp bridge parser (spec §4)
//
// The join page talks back through
// `secondlife:///app/floaterjoin/{ACTION}`. The shell intercepts
// these URLs BEFORE the frame navigates; intercepted URLs never
// load as pages.
//
// CYCLE 26: this parser is now core `JoinFlow.parse` (remote main
// `0f915818`), step for step — the cycle-20 transliteration had
// four divergences from core, all fixed here:
//   (a) the scheme is case-insensitive (core: `regionMatches`
//       ignoreCase on `secondlife://`); the path words
//       `app`/`floaterjoin` and the action words stay lowercase
//       exact. Cycle 20 matched the whole prefix case-sensitively.
//   (b) segments past the password are IGNORED (core: the
//       official handler reads only `params[1]` and `params[2]`).
//       Cycle 20 demanded exactly two segments.
//   (c) D64.3 — a blank username (whitespace-only after decode)
//       or an EMPTY password is REFUSED. Cycle 20 refused an
//       empty username but accepted an empty password, and
//       accepted a whitespace-only (`%20`) username.
//   (d) a malformed `%` escape fails the whole parse (core:
//       `unescape` returns null). Cycle 20 fell back to the raw
//       segment via `removingPercentEncoding ?? segment` and
//       accepted `p%zz`.
// Unchanged from cycle 20 and already core-faithful: split FIRST,
// then percent-decode each segment (a `%2F` stays inside its
// segment); a query or fragment suffix is stripped before
// matching; unknown actions are ignored (forward-safe), never
// errored on; a `+` stays a `+` (path segment, not a query value).
//
// The parser stays transliterated, not a core call: core's
// `parse` returns a sealed interface (`JoinAction?`), and no
// in-repo pattern pins how a Kotlin sealed interface crosses to
// Swift — so no spelling is faked. TODO(first-Xcode-build):
// read the generated header; if `JoinFlow.shared.parse(url:)`
// exports cleanly with usable `JoinAction` subtypes (candidate
// spellings UNPINNED — do not assume), replace this function
// with the core call in this file only, keeping the
// `MacFloaterJoinAction` mapping below.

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

/// Strict percent-decode of one path segment (core
/// `JoinFlow.unescape`, `LLURI::unescape`): a `+` stays a `+` —
/// this is a path segment, not a query value. A malformed `%`
/// escape (a `%` not followed by two hex digits) fails the whole
/// parse — returns nil instead of guessing. Decodes scalar-wise,
/// mirroring core's per-Char append: a `%C3%A9` pair lands as two
/// Latin-1 chars, exactly as core produces them (a known core
/// quirk, recorded not hidden); a literal non-ASCII character in
/// the segment passes through untouched.
func macUnescapeSegment(_ segment: String) -> String? {
    guard segment.contains("%") else { return segment }
    let scalars = Array(segment.unicodeScalars)
    var out = ""
    var i = 0
    while i < scalars.count {
        let scalar = scalars[i]
        guard scalar.value == 0x25 /* "%" */ else {
            out.unicodeScalars.append(scalar)
            i += 1
            continue
        }
        guard i + 2 < scalars.count,
              let hi = macHexValue(scalars[i + 1]),
              let lo = macHexValue(scalars[i + 2]) else {
            return nil
        }
        // 0...255 is always a valid scalar.
        out.unicodeScalars.append(Unicode.Scalar(hi << 4 | lo)!)
        i += 3
    }
    return out
}

/// One hex digit's value, or nil (core: `digitToIntOrNull(16)`).
private func macHexValue(_ scalar: Unicode.Scalar) -> UInt32? {
    switch scalar.value {
    case 0x30...0x39: return scalar.value - 0x30 // "0"..."9"
    case 0x61...0x66: return scalar.value - 0x61 + 10 // "a"..."f"
    case 0x41...0x46: return scalar.value - 0x41 + 10 // "A"..."F"
    default: return nil
    }
}

/// Parse one URL the web frame is about to navigate to. Pure
/// string work — no network, no web view. Operates on the raw
/// URL string, never on `URL.path`: Foundation percent-decodes
/// `path`, which would turn `%2F` into `/` BEFORE the split and
/// break the split-then-decode rule.
///
/// Core-faithful mapping of `JoinFlow.parse`'s null: a URL that
/// is not a `floaterjoin/…` URL at all returns `.notIntercepted`
/// (the coordinator lets the navigation rule decide); a
/// `floaterjoin/…` URL with no action word, or with an unknown
/// action word, returns `.ignored` (cancelled silently, window
/// stays open); only a malformed `join` handoff returns
/// `.rejected` (the window shows the honest line and stays open).
func macParseFloaterJoinURL(_ urlString: String) -> MacFloaterJoinAction {
    // Scheme `secondlife://` (case-insensitive, as URI schemes
    // are) plus the empty-host slash: the SLapp form is three
    // slashes. Core: `url.length < 14`, `regionMatches` ignoreCase
    // on the first 13 chars, `url[13] == '/'`.
    guard urlString.count >= 14,
          urlString.prefix(13).lowercased() == "secondlife://",
          urlString[urlString.index(urlString.startIndex, offsetBy: 13)] == "/" else {
        return .notIntercepted
    }
    var path = String(urlString.dropFirst(14))
    // A query or fragment suffix is stripped before matching, at
    // whichever delimiter comes first (core: `substringBefore('?')`
    // then `substringBefore('#')`).
    if let query = path.firstIndex(of: "?"), let fragment = path.firstIndex(of: "#") {
        path = String(path[..<min(query, fragment)])
    } else if let cut = path.firstIndex(of: "?") ?? path.firstIndex(of: "#") {
        path = String(path[..<cut])
    }
    // Split FIRST, then percent-decode each segment (T5/T6).
    // Empty segments are dropped (core filters them), so a
    // trailing slash changes nothing.
    let segments = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
    guard segments.count >= 2,
          segments[0] == "app", segments[1] == "floaterjoin" else {
        return .notIntercepted
    }
    guard segments.count >= 3 else {
        return .ignored
    }
    // The action word is matched EXACTLY (lowercase) and is NOT
    // percent-decoded — core unescapes only the join segments.
    switch segments[2] {
    case "close":
        return .close
    case "tos":
        return .termsOfService
    case "tc":
        return .termsAndConditions
    case "privacy":
        return .privacy
    case "join":
        // Core: `join` needs at least a username and a password
        // segment; further segments are ignored, exactly as the
        // official handler reads only `params[1]` and `params[2]`.
        guard segments.count >= 5 else {
            return .rejected
        }
        guard let username = macUnescapeSegment(segments[3]),
              let password = macUnescapeSegment(segments[4]) else {
            return .rejected
        }
        // D64.3 (deliberate tightening, core): a blank username
        // or an empty password is refused. The official handler
        // passes empties through to `setCredentialFields`, where
        // the login button stays disabled — core refuses to mint
        // a prefill that can never log in.
        guard !username.trimmingCharacters(in: .whitespaces).isEmpty,
              !password.isEmpty else {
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
