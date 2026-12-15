import AppKit
import SwiftUI
import Observation

// MARK: - Login screen (design B.3, macOS form)
//
// macOS parameters, translated — never copied from the iOS form:
//   * Centered login window with system traffic lights (A.4);
//     resizable + fullscreen-capable since the 2026-12-04
//     modernization (O3 spec §7, mirror cycle 137) — the green
//     traffic light zooms the window and the form column caps at
//     480 pt instead of stretching across a maximised screen
//     (`MacLoginFormGeometry`, the PC `loginFormColumnWidth`
//     rule). The default open stays the centred 680×480 until
//     Joe answers O-3 (D-O3-3) — capable, not forced.
//   * Saved accounts are a source-list style list in the login
//     window's sidebar area (B.3), not the iOS picker — and
//     since mirror cycle 137 the sidebar IS the saved-profiles
//     surface (O3 spec §3/§6): Save profile / Remove buttons,
//     each row named with its grid, secrets in the Keychain.
//   * Tab order follows the visual order (grid → first name → last
//     name → password → ToS acceptance → Create Account → Log In); Return submits; Escape dismisses
//     the add-grid sheet.
//   * Mouse + keyboard first: every control is a real AppKit-backed
//     SwiftUI control with a keyboard path — no touch targets, no
//     safe areas, no swipe gestures.
//   * MFA is an inline field in this form (mirror cycle 418,
//     Android PR64 `e46dd861`, replacing the B.3 sheet): shown
//     while NeedsMfa, on agni/aditi up front, or once input is
//     typed; Tab order after the password, Return submits, and
//     the submit label becomes "Verify & Log in" while NeedsMfa.
//   * Add-custom-grid is a popover on macOS (B.3/A.7).
//   * The Local OpenSim grid (127.0.0.1:9000) triggers the one-time
//     local-network permission prompt with the design's rationale
//     copy — the note below tells the user it is coming.

private enum LoginField: Hashable {
    case grid, firstName, lastName, password, mfaCode, customStart
}

/// The login screen's canonical title (O3 spec §3, PC
/// `LOGIN_SCREEN_TITLE`, mirror cycle 137): the screen names
/// itself — LOGIN · 4010.
enum MacLoginScreen {
    static let title = "LOGIN · 4010"
}

/// The login form's centred-column cap (O3 spec §4/§7, PC
/// `loginFormColumnWidth`, mirror cycle 137): at any window size
/// the form column never stretches past 480 pt; at smaller sizes
/// it takes the full width. Pure, so the vectors pin the
/// fullscreen-capable rule without a window.
enum MacLoginFormGeometry {
    static let maxColumnWidth: CGFloat = 480
    static func columnWidth(for availableWidth: CGFloat) -> CGFloat {
        max(0, min(availableWidth, maxColumnWidth))
    }
}

// MARK: - Login pack header + form container (mirror cycle 358)
//
// Android `LoginScreen.kt` at `a60b1d1c` (+87 header / +60
// container / +3 CRT mount), translated to macOS parameters:
//   * The header `when (layout.navChrome)` (`:275`) renders
//     ABOVE the logo lockup on Android; here it is the first
//     Section of the form, above the LOGIN · 4010 title — the
//     title itself is untouched, and the 8 legacy chromes get
//     NO new section at all (their header is unchanged).
//   * Header strings are verbatim from Android —
//     "[ LINKPOINT OS // SIGN IN ]", "CRT:ON"/"CRT:OFF",
//     "SGC DIALING CONSOLE // GRID LINK",
//     "Liquid Glass · Grid Access", "EXPRESSIVE VIEWER".
//     The Pip-Boy / Stargate lines ride the pack's
//     `headerLetterSpacing`, the same treatment as the
//     LOGIN · 4010 title above.
//   * The container `when` (`:819`) wraps Android's
//     `formContent` in a per-pack Surface; here it wraps the
//     whole form column (inside the 480 pt cap, so the cap
//     still holds) with the pack's corner radius / border /
//     padding. Token mapping is the established one
//     (`MacDesignPackShells.swift:45-46`, `MacMoreHub.swift:72-77`):
//     `surfaceContainerLow` → `surfaceLow`,
//     `onSurface` → `ink`, `onSurfaceVariant` → `ink2`.
//     The 12 pt inner spacing is the grouped Form's own
//     section spacing — the Form has no spacing parameter,
//     and Android's 12 dp Column spacing is the same
//     section-to-section rhythm.
//   * The CRT mount (`:1086`) is Pip-Boy ONLY, per the
//     cycle-353 CRT reconciliation (one rule, default TRUE
//     at every layer, Pip-Boy only): the overlay mounts
//     only when the Pip-Boy pack is active AND
//     `crtEffectsEnabled` is on. The overlay itself is the
//     canonical `MacCrtScanlineOverlay` (D-C353-2) — this
//     leg adds the LOGIN mount, not a second overlay.

/// The per-pack login header for the 4 new packs (Android
/// `LoginScreen.kt:275-361` at `a60b1d1c`). Legacy chromes
/// have no pack header — `hasHeader(for:)` is false for
/// them and the form renders exactly as before.
struct MacLoginPackHeader: View {
    let resolved: MacResolvedTheme
    let layout: MacLayoutPack
    let crtEnabled: Bool

    static func hasHeader(for chrome: MacNavChrome) -> Bool {
        switch chrome {
        case .pipBoy, .stargateCommand, .liquidGlass, .m3Expressive: return true
        default: return false
        }
    }

    var body: some View {
        switch layout.navChrome {
        case .pipBoy:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("[ LINKPOINT OS // SIGN IN ]")
                        .font(.caption)
                        .tracking(layout.headerLetterSpacing)
                        .foregroundStyle(Color(macRGB: resolved.primary))
                    Spacer()
                    Text(crtEnabled ? "CRT:ON" : "CRT:OFF")
                        .font(.caption)
                        .tracking(layout.headerLetterSpacing)
                        .foregroundStyle(Color(macRGB: resolved.secondary))
                }
                Rectangle()
                    .fill(Color(macRGB: resolved.primary).opacity(0.72))
                    .frame(height: 1.5)
            }
        case .stargateCommand:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { idx in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(
                                idx == 0 || idx == 3 || idx == 6
                                    ? Color(macRGB: resolved.primary)
                                    : Color(macRGB: resolved.secondary).opacity(0.55)
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: idx == 3 ? 6 : 4)
                    }
                }
                Text("SGC DIALING CONSOLE // GRID LINK")
                    .font(.caption)
                    .tracking(layout.headerLetterSpacing)
                    .foregroundStyle(Color(macRGB: resolved.primary))
            }
        case .liquidGlass:
            Text("Liquid Glass · Grid Access")
                .font(.caption)
                .foregroundStyle(Color(macRGB: resolved.onPrimaryContainer))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Color(macRGB: resolved.primaryContainer).opacity(0.52))
                .clipShape(RoundedRectangle(cornerRadius: 999))
                .overlay(
                    RoundedRectangle(cornerRadius: 999)
                        .stroke(Color(macRGB: resolved.ink).opacity(0.18), lineWidth: 1)
                )
        case .m3Expressive:
            Text("EXPRESSIVE VIEWER")
                .font(.caption)
                .foregroundStyle(Color(macRGB: resolved.onPrimaryContainer))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Color(macRGB: resolved.primaryContainer))
                .clipShape(RoundedRectangle(cornerRadius: 999))
        default:
            EmptyView()
        }
    }
}

/// The per-pack form container for the 4 new packs (Android
/// `LoginScreen.kt:819-899` at `a60b1d1c`). Legacy chromes
/// pass the content through untouched — no border, no
/// padding, no background change.
struct MacLoginFormContainer<Content: View>: View {
    let resolved: MacResolvedTheme
    let layout: MacLayoutPack
    let content: () -> Content

    var body: some View {
        switch layout.navChrome {
        case .pipBoy:
            content()
                .padding(20)
                .background(Color(macRGB: resolved.background))
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(Color(macRGB: resolved.primary).opacity(0.78), lineWidth: 1.5)
                )
        case .stargateCommand:
            content()
                .padding(20)
                .background(Color(macRGB: resolved.surfaceLow))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color(macRGB: resolved.primary).opacity(0.60), lineWidth: 1.5)
                )
        case .liquidGlass:
            content()
                .padding(22)
                .background(Color(macRGB: resolved.surface).opacity(0.86))
                .clipShape(RoundedRectangle(cornerRadius: 28))
                .overlay(
                    RoundedRectangle(cornerRadius: 28)
                        .stroke(Color(macRGB: resolved.ink).opacity(0.22), lineWidth: 1)
                )
        case .m3Expressive:
            content()
                .padding(22)
                .background(Color(macRGB: resolved.surfaceLow))
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(Color(macRGB: resolved.outlineVariant).opacity(0.75), lineWidth: 1)
                )
        default:
            content()
        }
    }
}

struct LoginView: View {
    @ObservedObject var viewModel: LoginViewModel
    @Environment(\.openWindow) private var openWindow
    // The appearance store (mirror cycle 35): the login window
    // reads the resolved theme for its background and its accent
    // tint. It is always present — the main window group injects it
    // as an environment object, and this view is only ever shown
    // inside that group.
    @Environment(MacAppearanceStore.self) private var appearance
    // The bug reporter (mirror cycle 84, PR #20): the login
    // form's "Send bug report" button reads the saved crash
    // count from it. Injected by the app on the main window
    // group — this view is only ever shown inside that group.
    @Environment(MacAutoBugReporter.self) private var bugReporter
    @FocusState private var focusedField: LoginField?
    @State private var showAddGrid = false
    // Mirror cycle 490 (Android PR #177(a)): removing a
    // saved account is confirmed first, naming the
    // account and grid; Cancel is the cancel-role button.
    @State private var pendingRemoval: SavedAccount?
    @State private var customGridName = ""
    @State private var customGridUrl = ""

    /// The Start picker selection: "custom" while the custom
    /// mode is on, else the stored `startLocation` ("last" /
    /// "home" / a `uri:` start restored from a saved account —
    /// the picker reads "custom" for that too, via
    /// `customStartMode`). Selecting writes through
    /// `selectStartMode`, never through the binding directly.
    private var startModeBinding: Binding<String> {
        Binding(
            get: {
                if viewModel.customStartMode || viewModel.startLocation.lowercased().hasPrefix("uri:") {
                    return "custom"
                }
                return viewModel.startLocation
            },
            set: { viewModel.selectStartMode($0) })
    }

    var body: some View {
        ZStack {
            NavigationSplitView {
                savedAccountsSidebar
            } detail: {
            // O3 spec §7 (mirror cycle 137): the form lives in a
            // centring wrapper that caps its column at 480 pt
            // instead of letting the fields stretch across a
            // maximised/fullscreen window. At the default 680 pt
            // open the cap is a no-op (the detail is ~480 pt
            // already); at narrower sizes the form takes the
            // full width.
            GeometryReader { geo in
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    // Mirror cycle 358: the per-pack form
                    // container wraps the form column INSIDE
                    // the 480 pt cap, so the cap still holds.
                    MacLoginFormContainer(resolved: appearance.resolved, layout: appearance.layout) {
                        loginForm
                    }
                    .frame(width: MacLoginFormGeometry.columnWidth(for: geo.size.width))
                    Spacer(minLength: 0)
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        // The resolved theme (mirror cycle 35): the login window
        // takes the palette's background and primary as its tint,
        // so picking Ink Terminal or LCARS Amber recolours the
        // login window at once. The colour scheme itself is driven
        // at the app level (`preferredColorScheme` on the main
        // window group). First-Xcode-build visual pin (O-THEME-1):
        // whether the grouped Form lets this background show
        // through on macOS.
        .background(appearance.resolved.backgroundColor)
        .tint(appearance.resolved.primaryColor)
        .onChange(of: viewModel.grid) { _, _ in
            // The grid changed — re-read THIS grid's ToS acceptance
            // (mirror cycle 110, TPV; Android `LaunchedEffect
            // (gridKey)` parity). Accepting on one grid never
            // accepts another.
            viewModel.refreshTosAcceptance()
        }
        .onAppear {
            // Keyboard-first: the first field takes focus on open.
            focusedField = .grid
        }
            // Mirror cycle 358: the CRT overlay mount
            // (Android `LoginScreen.kt:1086` at `a60b1d1c`) —
            // Pip-Boy ONLY, per the cycle-353 CRT
            // reconciliation (one rule, default TRUE at every
            // layer, Pip-Boy only). The overlay is
            // non-interactive (`allowsHitTesting(false)`) and
            // draws last, over the whole login window.
            if appearance.layout.navChrome == .pipBoy && appearance.settings.crtEffectsEnabled {
                MacCrtScanlineOverlay(resolved: appearance.resolved)
            }
        }
    }

    // MARK: Sidebar — saved accounts (source-list style)

    /// The sidebar row's last-login caption (mirror cycle 341):
    /// "Last login <date>" from the trunk's `lastLoginMs` stamp,
    /// or nil when the account has never logged in (stamp 0).
    /// Display only — the user's locale, medium date + short time.
    private func lastLoginCaption(for account: SavedAccount) -> String? {
        guard account.lastLoginMs > 0 else { return nil }
        let date = Date(timeIntervalSince1970: TimeInterval(account.lastLoginMs) / 1000)
        return "Last login \(Self.lastLoginDateFormatter.string(from: date))"
    }

    private static let lastLoginDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    private var savedAccountsSidebar: some View {
        List(selection: $viewModel.selectedSavedAccount) {
            Section("Saved accounts") {
                if viewModel.savedAccounts.isEmpty {
                    Text("No saved accounts yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.savedAccounts) { account in
                        // O3 spec §3 (mirror cycle 137): the row
                        // names its grid — the PC profile label
                        // "name (gridKey)" as a two-line macOS
                        // source-list row (name + grid label).
                        // Mirror cycle 341: the last-login date
                        // rides below it (the trunk's recency
                        // sort, made legible — 0 means never
                        // logged in, and shows nothing).
                        VStack(alignment: .leading, spacing: 2) {
                            Label(account.fullName, systemImage: "person.crop.circle")
                            Text(viewModel.gridLabel(for: account))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let caption = lastLoginCaption(for: account) {
                                Text(caption)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .tag(account)
                        .contextMenu {
                            Button("Switch to this account") {
                                viewModel.switchToSavedAccount(account)
                            }
                            .disabled(viewModel.isLoggingIn)
                            Button("Remove account\u2026", role: .destructive) {
                                pendingRemoval = account
                            }
                        }
                    }
                }
            }
            // O3 spec §3/§6 (mirror cycle 137): the sidebar IS
            // the saved-profiles surface — Save profile stores
            // the form's current name + grid + start WITHOUT a
            // login and WITHOUT a password (profile-only, the
            // Keychain hash is written only by a real login's
            // remember-account); Remove deletes the selected
            // profile + its Keychain hash. Both are keyboard
            // reachable — the context-menu remove is not the
            // only path.
            Section("Profiles") {
                Button("Save profile") {
                    _ = viewModel.saveProfileFromForm()
                }
                .disabled(viewModel.firstName.trimmingCharacters(in: .whitespaces).isEmpty
                    || viewModel.lastName.trimmingCharacters(in: .whitespaces).isEmpty
                    || viewModel.isLoggingIn)
                .help("Save the form's current name, grid and start location as a profile — no login needed, no password stored.")
                Button("Remove selected profile\u2026", role: .destructive) {
                    pendingRemoval = viewModel.selectedSavedAccount
                }
                .disabled(viewModel.selectedSavedAccount == nil || viewModel.isLoggingIn)
                .help("Remove the selected saved profile (and its Keychain hash, if any).")
            }
            Section("Grids") {
                Button {
                    showAddGrid = true
                } label: {
                    Label("Add custom grid…", systemImage: "plus")
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showAddGrid, arrowEdge: .trailing) {
                    addGridPopover
                }
            }
        }
        .listStyle(.sidebar)
        .alert(
            pendingRemoval.map {
                MacConfirmUndoPolicy490.removeSavedAccountTitle(name: $0.fullName)
            } ?? "Remove account?",
            isPresented: Binding(
                get: { pendingRemoval != nil },
                set: { if !$0 { pendingRemoval = nil } })
        ) {
            Button("Remove", role: .destructive) {
                if let account = pendingRemoval {
                    viewModel.removeSavedAccount(account)
                }
                pendingRemoval = nil
            }
            Button(MacConfirmUndoPolicy490.cancelLabel, role: .cancel) {
                pendingRemoval = nil
            }
        } message: {
            if let account = pendingRemoval {
                Text(MacConfirmUndoPolicy490.removeSavedAccountMessage(
                    gridLabel: viewModel.gridLabel(for: account)))
            }
        }
        .navigationTitle("Linkpoint")
        .onChange(of: viewModel.selectedSavedAccount) { _, account in
            if let account {
                viewModel.selectSavedAccount(account)
            }
        }
    }

    private var addGridPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add custom grid")
                .font(.headline)
            TextField("Grid name", text: $customGridName)
            TextField("Login URL", text: $customGridUrl)
                .autocorrectionDisabled()
            Text("The login URL is the grid's login.cgi endpoint, e.g. https://login.example.com/cgi-bin/login.cgi")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") {
                    showAddGrid = false
                }
                .keyboardShortcut(.cancelAction)
                Button("Add grid") {
                    viewModel.addCustomGrid(name: customGridName, loginUrl: customGridUrl)
                    customGridName = ""
                    customGridUrl = ""
                    showAddGrid = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(customGridName.trimmingCharacters(in: .whitespaces).isEmpty
                    || customGridUrl.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding()
        .frame(width: 320)
        .onExitCommand {
            // B.3: Escape dismisses the add-grid sheet.
            showAddGrid = false
        }
    }

    /// The login form's "Send bug report" label (mirror
    /// cycle 84, PR #20): the saved crash count, or the plain
    /// label when nothing is saved. Reads the reporter's
    /// list live — the app bumps its version clock on every
    /// mutation, so the count follows captures.
    private var savedCrashButtonLabel: String {
        let savedCrashCount = bugReporter.reports.count { $0.severity.isCrashSeverity }
        return savedCrashCount > 0 ? "Send bug report (\(savedCrashCount) saved)" : "Send bug report"
    }

    // MARK: Form — grid login

    private var loginForm: some View {
        Form {
            // Mirror cycle 358: the per-pack login header
            // (Android `LoginScreen.kt:275-361` at `a60b1d1c`)
            // — the first Section, above the LOGIN · 4010
            // title. Only the 4 new packs carry one; the 8
            // legacy chromes render no new section and their
            // header is unchanged.
            if MacLoginPackHeader.hasHeader(for: appearance.layout.navChrome) {
                Section {
                    MacLoginPackHeader(
                        resolved: appearance.resolved,
                        layout: appearance.layout,
                        crtEnabled: appearance.settings.crtEffectsEnabled
                    )
                }
            }

            // O3 spec §3 (mirror cycle 137): the screen names
            // itself — LOGIN · 4010 — in the active pack's header
            // treatment (letter spacing + primary colour), the
            // PC title bar translated to the macOS form. The bar
            // spans the column at any window size; the form below
            // it stays a centred column.
            Section {
                Text(MacLoginScreen.title)
                    .font(.title2)
                    .bold()
                    .tracking(appearance.layout.headerLetterSpacing)
                    .foregroundStyle(appearance.resolved.primaryColor)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .accessibilityAddTraits(.isHeader)
            }

            // The logo lockup (mirror cycle 81, PR #7): the
            // LINKPOINT / SECONDLIFE COMMUNICATOR wordmark as
            // composable Text nodes (never Canvas-drawn glyphs),
            // sized from the window width with no font-scale
            // division, wrapping instead of clipping at 200%
            // text. The crystal mark above it is not rendered —
            // there is no CrystalGeometry port on macOS yet
            // (open item O81.1).
            Section {
                MacLinkpointLogoLockupView(resolved: appearance.resolved)
                    .frame(maxWidth: .infinity)
            }

            Section {
                Picker("Grid", selection: $viewModel.grid) {
                    ForEach(LinkpointGrid.builtIn) { grid in
                        Text(grid.label).tag(grid)
                    }
                    ForEach(viewModel.customGrids, id: \.loginUrl) { grid in
                        Text(grid.label).tag(grid)
                    }
                }
                .focused($focusedField, equals: .grid)
                .onSubmit { focusedField = .firstName }

                if viewModel.grid == .localOpenSim {
                    Text("Local OpenSim on this Mac (127.0.0.1:9000). macOS asks once for local-network access so the viewer can reach your own simulator — nothing leaves this machine.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if viewModel.grid == .localRegion {
                    Text("On-device Local Region (127.0.0.1:19000). Host it from Settings → Local Region; while it runs, log in here with any resident name. In LAN mode the invite code is the password.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Avatar") {
                TextField("First name", text: $viewModel.firstName)
                    .focused($focusedField, equals: .firstName)
                    .onSubmit { focusedField = .lastName }
                    .autocorrectionDisabled()
                TextField("Last name", text: $viewModel.lastName)
                    .focused($focusedField, equals: .lastName)
                    .onSubmit { focusedField = .password }
                    .autocorrectionDisabled()
            }

            Section("Password") {
                HStack {
                    if viewModel.showPassword {
                        TextField("Password", text: $viewModel.password)
                            .focused($focusedField, equals: .password)
                            .onSubmit { viewModel.logIn() }
                    } else {
                        SecureField("Password", text: $viewModel.password)
                            .focused($focusedField, equals: .password)
                            .onSubmit { viewModel.logIn() }
                    }
                    Button {
                        viewModel.showPassword.toggle()
                    } label: {
                        Label(viewModel.showPassword ? "Hide password" : "Show password",
                              systemImage: viewModel.showPassword ? "eye.slash" : "eye")
                            .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.plain)
                    .help(viewModel.showPassword ? "Hide password" : "Show password")
                }
            }

            // MARK: MFA code (mirror cycle 418, Android PR64)
            //
            // Inline in the form, Tab order after the password:
            // shown while NeedsMfa, on agni/aditi up front, or
            // once input exists (`MacMfaHardening.showsMfaField`).
            // Typing/paste is filtered to alphanumeric / space /
            // dash, cap 32; sanitize at submit strips the grouping
            // characters. A rejected code with the input cleared
            // shows the field error until the next code is typed.
            if viewModel.showsMfaField {
                Section("Multi-factor authentication") {
                    if viewModel.mfaChallengePending {
                        Text("This account uses multi-factor authentication. Enter the code from your authenticator app.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            // The MFA prompt is a polite live-region
                            // status (cycle 90, PR #12 — the trunk's
                            // `LoginUi.NeedsMfa` rule, carried from
                            // the retired sheet to the inline field).
                            .macPoliteStatus()
                    }
                    SecureField("Authentication code", text: $viewModel.mfaToken)
                        .focused($focusedField, equals: .mfaCode)
                        .onSubmit { viewModel.answerMFA() }
                        .autocorrectionDisabled()
                        .onChange(of: viewModel.mfaToken) { _, raw in
                            let filtered = MacMfaHardening.filterMfaInput(raw)
                            if filtered != raw {
                                viewModel.mfaToken = filtered
                            }
                        }
                    if viewModel.mfaFieldShowsError {
                        Label("That code was not accepted. Enter the next code.",
                              systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .macAssertiveAlert()
                    }
                }
            }

            // MARK: LINKS row (U-64, design §14)
            //
            // The official viewer's `links` panel, translated to
            // the macOS form: below PASSWORD, above CONNECT TO
            // GRID. Visible ONLY on Linden system grids
            // (`isCreateAccountVisible`) — hidden, never greyed,
            // on OpenSim / custom grids: a greyed create-account
            // button there would imply the viewer could create
            // the account and refuses to. Disabled while a login
            // is in flight. Changing the grid recomputes the gate
            // immediately; the row appears/disappears with no
            // animation and no toast.
            //
            // FORGOT PASSWORD? is built (G-U64-1 CLOSED, cycle 26):
            // its URL is pinned in core
            // (`http://secondlife.com/account/request.php`, http as
            // shipped) and it opens EXTERNALLY in the user's web
            // browser, never in a floater or sheet — the same
            // system-grid gate as CREATE ACCOUNT.
            if viewModel.isCreateAccountVisible {
                Section {
                    Button("Create Account") {
                        openWindow(id: "create-account")
                    }
                    .disabled(viewModel.isLoggingIn)
                    .help("Create a Second Life account in its own window — Linden's own join page, in the viewer.")
                    if viewModel.isForgotPasswordVisible {
                        Button("Forgot Password?") {
                            _ = macOpenForgotPasswordExternally()
                        }
                        .disabled(viewModel.isLoggingIn)
                        .help("Open Second Life's password-recovery page in your web browser — never inside the viewer.")
                    }
                }
            }

            // MARK: Start — Last / Home / Custom region or SLurl
            // (mirror cycle 74). The trunk's `LoginScreen`
            // custom-start mode, translated: a third segmented
            // option opens the field; typing parses live through
            // `MacSlurlParser` ("Region, Region/x/y/z, or SLurl",
            // the trunk's label and error copy); a valid parse
            // shows the destination label and switches the grid
            // when the link names a known one. Tab order: …
            // password → custom-start field → Log In; Return in
            // the field submits the login, like the password
            // field. An external SLurl deep link lands here via
            // `LoginViewModel.applySlurlDestination`.
            Section("Start") {
                Picker("Start at", selection: startModeBinding) {
                    Text("Last location").tag("last")
                    Text("Home").tag("home")
                    Text("Custom").tag("custom")
                }
                .pickerStyle(.segmented)
                if viewModel.customStartMode {
                    TextField("Region, Region/x/y/z, or SLurl", text: $viewModel.customStartInput)
                        .focused($focusedField, equals: .customStart)
                        .onSubmit { viewModel.logIn() }
                        .autocorrectionDisabled()
                        .onChange(of: viewModel.customStartInput) { _, raw in
                            viewModel.applyCustomStartInput(raw)
                        }
                    if !viewModel.customStartInput.isEmpty {
                        if let dest = viewModel.selectedDestination {
                            Text("Destination: \(dest.toDisplayLabel())")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Enter a valid region name, Region/x/y/z, or SLurl")
                                .font(.caption)
                                .foregroundStyle(.red)
                                // Mirror cycle 90, PR #12: a
                                // validation error is a polite
                                // live-region announcement (the
                                // trunk's validation-error rule).
                                .macPoliteStatus()
                        }
                    }
                }
            }

            Section {
                // Mirror cycle 90, PR #12: the save-account
                // toggle is one merged VoiceOver focus stop
                // (title + summary + checkbox), 48 pt row, Space
                // toggles — the trunk's `ThemedCheckboxRow`,
                // translated. The Keychain copy is the row's
                // summary now (it was the Toggle's tooltip).
                MacCheckboxRow(
                    title: "Save account (store the login hash in the Keychain)",
                    checked: $viewModel.rememberAccount,
                    summary: "With this on, the login hash is stored in the macOS Keychain for this account. The raw password is never stored.",
                    enabled: !viewModel.isLoggingIn
                )
            }

            // MARK: Terms of Service acceptance (mirror cycle 110, TPV)
            //
            // The trunk's `LoginScreen` ToS gate, translated: the
            // grid's ToS link + an explicit acceptance checkbox,
            // INLINE in the form (not a sheet, not a Settings
            // pane — see MacTosAcceptance.swift for why). Login
            // stays blocked until the user accepts THIS grid's
            // terms; acceptance is persisted per grid and is the
            // only source of the `agree_to_tos` assertion. The
            // checkbox is a native `MacCheckboxRow` (Tab to
            // focus, Space toggles) in Tab order after the
            // password, before Log In. The ToS opens in the
            // user's web browser, never in a viewer web frame
            // (the G-U64-1 precedent).
            Section("Terms of Service") {
                if let termsUrl = viewModel.grid.termsUrl {
                    Button("Read the \(viewModel.grid.label) Terms of Service") {
                        _ = macOpenURLExternally(termsUrl)
                    }
                    .disabled(viewModel.isLoggingIn)
                    .help("Open the \(viewModel.grid.label) Terms of Service in your web browser.")
                } else {
                    Text("Before logging in, read the Terms of Service published by \(viewModel.grid.label) on its website.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                MacCheckboxRow(
                    title: "I agree to the Terms of Service of the grid I'm logging into",
                    checked: Binding(
                        get: { viewModel.tosAccepted },
                        set: { viewModel.setTosAccepted($0) }
                    ),
                    summary: "Acceptance is saved for this grid only — accepting on one grid does not accept on another.",
                    enabled: !viewModel.isLoggingIn
                )
            }

            if let error = viewModel.error {
                Section {
                    Label(error.localizedDescription, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        // Mirror cycle 90, PR #12: a failed login
                        // is an assertive VoiceOver alert (the
                        // trunk's `LoginUi.Failed` +
                        // `linkpointAssertiveAlert`).
                        .macAssertiveAlert()
                }
            }

            Section {
                HStack {
                    Spacer()
                    if viewModel.isLoggingIn {
                        ProgressView("Logging in…")
                            // Mirror cycle 90, PR #12: the
                            // indeterminate login progress is a
                            // polite live-region status (the
                            // trunk's `LinkpointLoadingState`
                            // Indeterminate + Polite).
                            .macPoliteStatus()
                    } else {
                        // Cycle 418 point 6b: "Verify & Log in"
                        // while NeedsMfa, "Log In" otherwise.
                        Button(viewModel.submitButtonTitle) {
                            viewModel.logIn()
                        }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!viewModel.canLogIn)
                        .buttonStyle(.borderedProminent)
                    }
                    Spacer()
                }
            }

            // MARK: Not-Linden-Lab disclosure (mirror cycle 110, TPV)
            //
            // The trunk's `login_linden_disclosure`, translated:
            // the exact in-app string, verbatim, below Log In on
            // every login screen — visible before login, never
            // buried in a submenu. The same string sits in the
            // Settings window's About pane (MacAboutSettingsView).
            Section {
                Text(MacLindenDisclosure.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // MARK: Send bug report (mirror cycle 84, PR #20)
            //
            // The trunk's `LoginScreen` button, translated:
            // below Log In, showing how many crash reports are
            // saved. It opens the Settings window's BUG REPORTS
            // pane — the macOS home of the diagnostics surface
            // — via the standard `showSettingsWindow:` action
            // (macOS 14+, the deployment target). There is no
            // diagnostics overlay on macOS to open instead.
            // Disabled while a login is in flight, like the
            // rest of the form.
            Section {
                HStack {
                    Spacer()
                    Button {
                        NSApp.sendAction(#selector(NSApplication.showSettingsWindow(_:)), to: nil, from: nil)
                    } label: {
                        Label(savedCrashButtonLabel, systemImage: "ant.fill")
                    }
                    .disabled(viewModel.isLoggingIn)
                    .help("Open the Bug Reports pane in Settings — send a bug report to GitHub or view saved crash reports.")
                    .accessibilityLabel("Send bug report to GitHub or view saved crash reports")
                    Spacer()
                }
            }
        }
        .formStyle(.grouped)
        .disabled(viewModel.isLoggingIn)
    }
}
