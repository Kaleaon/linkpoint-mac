import Foundation

// MARK: - Version / release-metadata integrity (mirror cycle 452)
//
// Canonical version source for the macOS shell, audited cycle 452:
//
//   pbxproj MARKETING_VERSION / CURRENT_PROJECT_VERSION
//     (Debug + Release, currently 1.0 / 1)
//     -> Info.plist CFBundleShortVersionString / CFBundleVersion
//        ($(MARKETING_VERSION) / $(CURRENT_PROJECT_VERSION);
//        GENERATE_INFOPLIST_FILE = NO, so the keys must exist in
//        Linkpoint/Info.plist for Xcode to stamp them — before
//        cycle 452 they were absent and every bundle read fell
//        back to a scattered literal)
//     -> Bundle.main.infoDictionary, read ONLY through this policy.
//
// Before cycle 452 the fallbacks disagreed: About/login read
// "2.0.0", Updates/diagnostics/session read "1.0", bug reports
// read "". One unstamped bundle, three versions. Now every
// display/diagnostic/update surface resolves through
// `marketingVersion` / `buildNumber` with the single fallback
// pair below, which must equal the pbxproj values (pinned by
// MacVersionPolicyTestVectors; if MARKETING_VERSION moves, move
// the fallback in the same commit).
//
// The one deliberate exception is the login wire version: base
// `ViewerIdentity.VERSION` is "2.0.0" and base `buildParams`
// sends that constant today (see CoreLoginService). That is a
// protocol identity, not this shell's marketing version, so it
// keeps its own named fallback (`loginWireFallbackVersion`) and
// is never shown in About/Updates/diagnostics.
//
// macOS parameters: this is the desktop shell's own bundle
// metadata (menu-bar About/Settings surfaces, .dmg/.pkg update
// channel) — a translation of the shared "one canonical version
// source" rule, never a copy of iOS or Android version handling.
// No Xcode on this VM — Apple proof pending, UNVERIFIED-ON-APPLE.

enum MacVersionPolicy {
    /// Info.plist key stamped from pbxproj MARKETING_VERSION.
    static let marketingVersionKey = "CFBundleShortVersionString"
    /// Info.plist key stamped from pbxproj CURRENT_PROJECT_VERSION.
    static let buildNumberKey = "CFBundleVersion"

    /// Fallback when the bundle carries no stamped marketing
    /// version. MUST equal MARKETING_VERSION in both pbxproj
    /// configurations (1.0 at cycle 452).
    static let fallbackMarketingVersion = "1.0"
    /// Fallback build number. MUST equal CURRENT_PROJECT_VERSION
    /// in both pbxproj configurations (1 at cycle 452).
    static let fallbackBuildNumber = "1"
    /// Login-wire fallback only: base ViewerIdentity.VERSION.
    /// Never a display version.
    static let loginWireFallbackVersion = "2.0.0"

    /// A stamped value is usable only when present, non-blank,
    /// and actually expanded — an unexpanded "$(MARKETING_VERSION)"
    /// placeholder means the stamp never ran and must not be
    /// shown or sent as a version.
    static func cleaned(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(
            in: .whitespacesAndNewlines),
            !trimmed.isEmpty,
            !trimmed.contains("$(") else { return nil }
        return trimmed
    }

    /// Marketing version from an info dictionary (pure; vectors
    /// drive this form). Missing/blank/unexpanded -> fallback.
    static func marketingVersion(info: [String: Any]?) -> String {
        cleaned(info?[marketingVersionKey] as? String)
            ?? fallbackMarketingVersion
    }

    /// Build number from an info dictionary (pure form).
    static func buildNumber(info: [String: Any]?) -> String {
        cleaned(info?[buildNumberKey] as? String)
            ?? fallbackBuildNumber
    }

    /// Login wire version from an info dictionary (pure form):
    /// the stamped marketing version when present, else the base
    /// ViewerIdentity fallback — the pre-452 CoreLoginService
    /// behaviour, now named in one place.
    static func loginWireVersion(info: [String: Any]?) -> String {
        cleaned(info?[marketingVersionKey] as? String)
            ?? loginWireFallbackVersion
    }

    /// The About/Settings version line, e.g. "Version 1.0 (build 1)".
    static func displayLine(info: [String: Any]?) -> String {
        "Version \(marketingVersion(info: info)) "
            + "(build \(buildNumber(info: info)))"
    }

    // Live-bundle conveniences — the only Bundle.main version
    // reads in the shell.
    static func marketingVersion() -> String {
        marketingVersion(info: Bundle.main.infoDictionary)
    }

    static func buildNumber() -> String {
        buildNumber(info: Bundle.main.infoDictionary)
    }

    static func loginWireVersion() -> String {
        loginWireVersion(info: Bundle.main.infoDictionary)
    }

    static func displayLine() -> String {
        displayLine(info: Bundle.main.infoDictionary)
    }
}
