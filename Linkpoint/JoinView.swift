import SwiftUI
import WebKit

// MARK: - JOIN window (U-64, design §14) — macOS shell side
//
// The macOS translation of the official `LLFloaterJoin` (1024×768,
// single instance, centred, scroll-wrapped, screen darkened 0.8):
// its own resizable desktop window (`Window(id:
// "create-account")` — a second open focuses the existing
// window, it never opens a second one), a WKWebView hosting the
// JoinURL page, and the SLapp bridge interceptor. Keyboard-first:
// Tab moves through the page, Return submits the page's own form,
// Escape dismisses the window (`.onExitCommand`), and a labelled
// CLOSE button sits in the footer — the official floater has no
// close control, but a web page must never trap the user
// (K-U64-3).
//
// Deviations, recorded not hidden:
//   * The 0.8 dim is the official overlay over the LOGIN window
//     behind a floater. A macOS desktop window cannot dim another
//     window, so the JOIN window instead opens centred over the
//     login window on a pure-black background — the dim value is
//     carried as the window's backdrop, not as a cross-window
//     overlay.
//   * The 1024×768 reference size is the window's default size;
//     the window is resizable (macOS desktop windows are), and
//     the page owns its own scrolling inside the frame.
//
// TODO(first-Xcode-build): the WKWebView / WKNavigationDelegate
// shape, the scheme-handler registration, and the WebKit
// framework link are all pinned here but UNVERIFIED — no Xcode
// compile exists on this machine. First Xcode build confirms
// the delegate fires before navigation, the coordinator's
// `decidePolicyFor` cancellation, and the sheet presentation.
// No live join leg is claimed: the window loads the real
// JoinURL only on Joe's machine, and no agent ever completes a
// join against join.secondlife.com.

// MARK: - The JOIN window's state machine (spec §3.3)

/// `Closed` → `Loading` → `Open` → (`TosSheet` / `TcSheet` /
/// `PrivacySheet`, each a sheet over the window) → `Closed` (by
/// `close`, Esc, CLOSE, or a successful `join` prefill) |
/// `Failed` (load error — RETRY + CLOSE, never a blank frame).
enum MacJoinWindowState: Equatable {
    case loading
    case open
    case failed
}

// MARK: - The web frame (spec §3.2)

/// A WKWebView hosting one URL at a time. The coordinator is the
/// `WKNavigationDelegate`: it intercepts
/// `secondlife:///app/floaterjoin/…` URLs BEFORE the frame
/// navigates (intercepted URLs never load as pages), blocks
/// navigation away from the join flow's hosts, and reports load
/// failure — without ever logging a URL, a page title, or a
/// console message (spec §3.2 no-log rule; the join password
/// must never reach the log).
struct MacJoinWebView: NSViewRepresentable {
    /// The URL the frame loads (JoinURL, or a legal sheet's URL).
    var urlString: String
    /// Whether bridge URLs are intercepted in this frame. The
    /// JOIN frame intercepts; a legal sheet does not (a
    /// `floaterjoin/…` URL inside a sheet is ignored — the sheet
    /// has no join context, spec §5).
    var interceptsBridge: Bool
    /// Called on the main actor with each intercepted action.
    var onAction: (MacFloaterJoinAction) -> Void
    /// Called on the main actor when the frame's load fails.
    var onLoadFailed: () -> Void
    /// Called on the main actor when the frame finishes loading.
    var onLoaded: () -> Void
    /// Called on the main actor when the page tried to leave the
    /// account-creation flow (blocked navigation, not a load
    /// failure — the page itself is still live).
    var onBlockedNavigation: () -> Void
    /// Increment to reload the frame's URL (RETRY after a load
    /// failure — setting state alone does not reload a failed
    /// frame).
    var reloadCounter: Int

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        if let url = URL(string: urlString) {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        // The frame loads exactly one URL for its lifetime; a new
        // URL means a new frame (a new sheet), never a re-navigation
        // of a live join page — the join page is not reloaded when
        // a sheet closes (spec §5). RETRY reloads the same URL via
        // the counter.
        if webView.url?.absoluteString != urlString || context.coordinator.lastReloadCounter != reloadCounter,
           let url = URL(string: urlString) {
            context.coordinator.lastReloadCounter = reloadCounter
            webView.load(URLRequest(url: url))
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(interceptsBridge: interceptsBridge, onAction: onAction, onLoadFailed: onLoadFailed, onLoaded: onLoaded, onBlockedNavigation: onBlockedNavigation)
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let interceptsBridge: Bool
        private let onAction: (MacFloaterJoinAction) -> Void
        private let onLoadFailed: () -> Void
        private let onLoaded: () -> Void
        private let onBlockedNavigation: () -> Void
        /// The reload counter value already applied, so
        /// `updateNSView` reloads once per RETRY, not per render.
        fileprivate var lastReloadCounter = -1

        init(interceptsBridge: Bool,
             onAction: @escaping (MacFloaterJoinAction) -> Void,
             onLoadFailed: @escaping () -> Void,
             onLoaded: @escaping () -> Void,
             onBlockedNavigation: @escaping () -> Void) {
            self.interceptsBridge = interceptsBridge
            self.onAction = onAction
            self.onLoadFailed = onLoadFailed
            self.onLoaded = onLoaded
            self.onBlockedNavigation = onBlockedNavigation
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let rawURL = navigationAction.request.url?.absoluteString else {
                decisionHandler(.cancel)
                return
            }
            if interceptsBridge {
                let action = macParseFloaterJoinURL(rawURL)
                if action != .notIntercepted {
                    // Intercepted BEFORE the frame navigates; the
                    // URL never loads as a page — and is never
                    // logged (the join password may be in it).
                    decisionHandler(.cancel)
                    Task { @MainActor in self.onAction(action) }
                    return
                }
            }
            if macJoinAllowsNavigation(to: rawURL) {
                decisionHandler(.allow)
            } else {
                // The join page tried to leave the flow: blocked,
                // shown as a local error line by the view — the
                // page itself stays live.
                decisionHandler(.cancel)
                Task { @MainActor in self.onBlockedNavigation() }
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor in self.onLoaded() }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            // The error is reported as a state, never logged with
            // its URL attached.
            Task { @MainActor in self.onLoadFailed() }
        }

        func webView(_ webView: WKWebView,
                     didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: Error) {
            Task { @MainActor in self.onLoadFailed() }
        }
    }
}

// MARK: - The JOIN window

/// The JOIN window's content: the JoinURL page in a WKWebView,
/// a footer with RETRY (on load failure) + CLOSE, and the legal
/// sheets. The window is driven by the login view model — the
/// prefill lands in the login form and the window closes; the
/// user then logs in normally.
struct MacJoinView: View {
    @ObservedObject var loginViewModel: LoginViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var state: MacJoinWindowState = .loading
    @State private var legalSheet: MacJoinLegalSheet?
    @State private var rejectionLine: String?
    @State private var blockedLine: String?
    @State private var reloadCounter = 0

    /// The honest line for a malformed `join` handoff (spec
    /// §4.2). It never includes the URL or any segment of it.
    private static let malformedHandoffLine = "The account page sent a reply the viewer couldn't use."
    /// The honest line for a blocked off-flow navigation (§3.2).
    private static let blockedNavigationLine = "This page tried to leave the account-creation flow."

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                MacJoinWebView(
                    urlString: MacJoinEndpoints.joinURL,
                    interceptsBridge: true,
                    onAction: handleAction,
                    onLoadFailed: { state = .failed },
                    onLoaded: { state = .open; rejectionLine = nil; blockedLine = nil },
                    onBlockedNavigation: { blockedLine = Self.blockedNavigationLine },
                    reloadCounter: reloadCounter
                )
                if state == .loading {
                    ProgressView("Loading the account-creation page…")
                        .padding()
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
                }
            }
            if let line = rejectionLine ?? blockedLine {
                Text(line)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .padding(.horizontal)
                    .padding(.top, 8)
            }
            if state == .failed {
                VStack(alignment: .leading, spacing: 8) {
                    Text("The account-creation page couldn't be reached.")
                        .font(.headline)
                    Text("Check the connection and try again — the page is Linden's own; the viewer never creates the account itself.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            Divider()
            HStack {
                Text("CREATE ACCOUNT")
                    .font(.headline)
                Spacer()
                if state == .failed {
                    Button("Retry") {
                        state = .loading
                        reloadCounter += 1
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .help("Reload the JoinURL page only.")
                }
                Button("Close") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .help("Close the account-creation window. Nothing is kept — no username, no password, no partial form state.")
            }
            .padding()
        }
        .background(Color.black)
        .onExitCommand {
            // Esc closes the window (K-U64-3): a web page that
            // never fires `close` must not trap the user.
            dismiss()
        }
        .sheet(item: $legalSheet) { sheet in
            MacJoinLegalSheetView(sheet: sheet)
        }
    }

    /// One intercepted bridge action, applied (spec §4.1). The
    /// `join` handoff's password goes straight to the login
    /// form and nowhere else.
    private func handleAction(_ action: MacFloaterJoinAction) {
        switch action {
        case .close:
            dismiss()
        case .termsOfService:
            legalSheet = .termsOfService
        case .termsAndConditions:
            legalSheet = .termsAndConditions
        case .privacy:
            legalSheet = .privacyPolicy
        case .join(let prefill):
            loginViewModel.applyJoinPrefill(prefill)
            dismiss()
        case .ignored:
            break
        case .rejected:
            rejectionLine = Self.malformedHandoffLine
        case .notIntercepted:
            break
        }
    }
}

extension MacJoinLegalSheet: Identifiable {
    var id: String {
        switch self {
        case .termsOfService: return "tos"
        case .termsAndConditions: return "tc"
        case .privacyPolicy: return "privacy"
        }
    }
}

// MARK: - The legal sheets (spec §5)

/// One ToS / T&C / Privacy sheet: a separate modal web frame
/// over the JOIN window, loading exactly its pinned URL, with
/// the same-domain navigation rule and NO bridge interception.
/// Read-only: no prefill, no handoff, no state carried out.
/// Closing returns to the JOIN window, whose page is not
/// reloaded. Single instance per sheet — a second `tos` tap
/// while the sheet is open focuses the open sheet.
struct MacJoinLegalSheetView: View {
    var sheet: MacJoinLegalSheet
    @Environment(\.dismiss) private var dismiss

    @State private var loadFailed = false

    var body: some View {
        VStack(spacing: 0) {
            MacJoinWebView(
                urlString: sheet.urlString,
                interceptsBridge: false,
                onAction: { _ in },
                onLoadFailed: { loadFailed = true },
                onLoaded: { loadFailed = false },
                onBlockedNavigation: { loadFailed = true },
                reloadCounter: 0
            )
            if loadFailed {
                Text("That page couldn't be reached. Check the connection and try again.")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .padding()
            }
            Divider()
            HStack {
                Text(sheet.title)
                    .font(.headline)
                Spacer()
                Button("Close") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding()
        }
        .frame(minWidth: 640, minHeight: 480)
        .onExitCommand {
            dismiss()
        }
    }
}
