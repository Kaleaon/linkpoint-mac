import Foundation

// MARK: - TPV Terms of Service acceptance, per grid (mirror cycle 110)
//
// The TPV 3-gap fix (Android 41e8d244 + follow-up 7d63ca88,
// TPV Directory application secondlife/third-party-viewers#29,
// filed Dec 3, 2026 12:09 CST), translated to macOS parameters:
//   1. the real build version at login (see `MacLoginParameters.viewerVersion`
//      in CoreLoginService.swift — the shell-side half; the base half is a
//      follow-up, see the pin there);
//   2. an in-app Terms of Service acceptance gate, per grid, persisted —
//      THIS file;
//   3. the not-Linden-Lab disclosure (also this file; the login window
//      shows it in LoginView.swift, Settings/About in
//      MacAboutSettingsView.swift).
//
// macOS parameters, translated — never copied from the Android form:
//   * Persistence is a JSON file under the app's Application Support
//     directory, `~/Library/Application Support/Linkpoint/
//     TosAcceptance.json` — the same home as the controller mappings
//     (`AccessibilityRemap.swift`) and the AO sets
//     (`AnimationOverride.swift`), one file keyed by grid, not one
//     file per grid. The raw password is never here (Keychain only);
//     this file holds only acceptance timestamps, no secret.
//   * The gate lives INLINE in the login form (LoginView.swift): the
//     grid's ToS link + an acceptance checkbox row, in Tab order
//     after the password, before Log In — NOT a sheet and NOT a
//     Settings pane. A sheet would hide the precondition behind a
//     click (the MFA sheet precedent is for a challenge that arrives
//     from the grid, not a precondition the user must see first),
//     and a Settings pane is unreachable pre-login for a first-run
//     user. The gate must be visible before Log In is pressed.
//   * Keyboard-first: the checkbox is a native `MacCheckboxRow`
//     (Tab to focus, Space toggles); Return submits the login;
//     the ToS link is a plain button opening the grid's ToS in the
//     user's web browser, never in a viewer web frame (the
//     G-U64-1 precedent).
//
// Semantics, exactly the Android rule (MIRROR-C110-ANDROID-SPEC.md
// §2): acceptance is a boolean per grid key, default false —
// nothing is accepted until the user explicitly accepts it, and
// accepting on one grid never accepts another. Un-checking clears
// the stored acceptance for that grid and re-blocks login (V7).
// Login is blocked twice: the Log In button is disabled until
// accepted (`LoginViewModel.canLogIn`), AND the login service
// refuses when acceptance is absent (`LinkpointBaseLoginService`
// throws `.termsRequired` without calling the login RPC) —
// so no other caller can bypass the gate (Android `ViewerHost`
// parity, spec rule 3).
//
// KNOWN GAP, shared with Android (spec §2): acceptance is a bare
// boolean (+ timestamp) per grid key. No ToS version, hash, or URL
// is stored, so if a grid changes its ToS text the stored
// acceptance still stands and the user is NOT re-prompted. The
// timestamp is kept so a future versioned re-prompt has the
// "accepted when" half already recorded; the re-prompt itself is
// a follow-up, not this cycle.

/// The not-Linden-Lab disclosure, verbatim — the exact in-app
/// string from the Android fix (MIRROR-C110-ANDROID-SPEC.md §3),
/// identical on the login screen and in Settings/About. The README
/// wording is a SHORTER paraphrase ("not affiliated with or
/// endorsed by Linden Lab") and is NOT the canonical text — do not
/// substitute it here.
enum MacLindenDisclosure {
    static let text = "Linkpoint is an open-source third-party viewer. It is not made by, affiliated with, or endorsed by Linden Lab. Second Life is a trademark of Linden Lab."
}

/// Where a grid's Terms of Service can be read, shown on the login
/// screen before acceptance — the Android `Grid.termsUrl`
/// (core `Login.kt:36`, default `""`), translated: Agni and Aditi
/// both use Linden Lab's Second Life Terms and Conditions; every
/// other grid has none, and the login screen then tells the user
/// to read the ToS on that grid's website instead. Base `Grid`
/// (base-seed, read-only) carries no `termsUrl` yet — this is the
/// shell-side half, and the base half is a follow-up, not this cycle.
extension LinkpointGrid {
    var termsUrl: String? {
        switch self {
        case .agni, .aditi:
            return "https://lindenlab.com/legal/second-life-terms-and-conditions"
        case .osgrid, .kitely, .localOpenSim, .custom:
            return nil
        }
    }
}

/// Per-grid Terms of Service acceptance, persisted in one JSON file
/// under Application Support. The file maps a storage key to the
/// ISO-8601 timestamp of the acceptance; absence means "not
/// accepted". A corrupt or unreadable file reads as "nothing
/// accepted" and is rewritten on the next change — the fail-safe
/// load the other per-account stores use.
struct MacTosAcceptanceStore {
    /// `~/Library/Application Support/Linkpoint/TosAcceptance.json`.
    static var defaultFileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("TosAcceptance.json")
    }

    /// The file this store reads and writes (injectable so the
    /// contract can be checked against a scratch file).
    let fileURL: URL

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL
    }

    /// The storage key for a grid: the built-in key as-is; custom
    /// grids get a distinct key derived from their login URL, so
    /// two custom grids never share one acceptance (the Android
    /// `customGridKey` rule — `custom-$slug-$digest`, trunk
    /// `Login.kt:427` — translated: the macOS shell has no slug
    /// service, so the sanitized login URL is the distinguisher).
    /// A blank key never accepts and never writes (Android
    /// `Prefs.tosAccepted` parity, `Prefs.kt:128-134`).
    static func storageKey(for grid: LinkpointGrid) -> String {
        switch grid {
        case .custom(_, let loginUrl):
            let slug = loginUrl.lowercased()
                .unicodeScalars
                .map { $0.isLetter || $0.isNumber ? Character($0) : "-" }
                .map(String.init).joined()
                .split(separator: "-").filter { !$0.isEmpty }.joined(separator: "-")
            return slug.isEmpty ? "custom" : "custom-\(slug)"
        default:
            return grid.key
        }
    }

    /// True only after the user has been shown this grid's ToS on
    /// the login screen and explicitly accepted it. Default false.
    func accepted(gridKey: String) -> Bool {
        acceptedDate(gridKey: gridKey) != nil
    }

    /// When this grid was accepted, or nil when it was not.
    func acceptedDate(gridKey: String) -> Date? {
        guard !gridKey.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return load()[gridKey]
    }

    /// Record (or clear) acceptance for a grid key. A blank key is
    /// a no-op — it never writes.
    func setAccepted(_ accepted: Bool, gridKey: String) {
        let key = gridKey.trimmingCharacters(in: .whitespaces)
        guard !key.isEmpty else { return }
        var entries = load()
        if accepted {
            entries[key] = Date()
        } else {
            entries.removeValue(forKey: key)
        }
        save(entries)
    }

    /// The whole acceptance map (grid key → acceptance date), for
    /// the About pane's read-out. Never throws: a missing or
    /// corrupt file is an empty map.
    func allAccepted() -> [String: Date] {
        load()
    }

    private func load() -> [String: Date] {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([String: Date].self, from: data) else {
            return [:]
        }
        return decoded
    }

    private func save(_ entries: [String: Date]) {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
