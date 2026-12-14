import Foundation

// Mirror cycle 619 (macOS): login draft preservation +
// language-button accessibility. Origin: Android PR #619
// "Preserve login draft state across recreation and add
// language button accessibility", head d1953d9d, merge
// 377ad177, 13 files +249/-24. In-memory LoginFormDraft in
// ViewerHost beside loginUi (plaintext never enters
// savedInstanceState/Prefs), cleared after session.connect,
// on account change and on clearing saved passwords;
// LoginScreen restores password/visibility/edited/unlocked
// when accountKey == "$gridKey|$name";
// resolveRestoredDestination(customStartMode,
// customStartInput, start) so custom SLurl/region and
// uri: starts survive recreation; localized
// shell_login_language_cd ("Language: %1$s", 11 locales)
// on login_language_button; system-default labels react
// to LocalConfiguration.current in LoginScreen and
// LanguagePickerSheet.
//
// macOS audit at d84544a3 (1001 paths): LoginViewModel /
// LoginView already own the form (password, showPassword,
// customStartMode/Input, selectedDestination), saved
// accounts persist name+grid+start only in UserDefaults,
// and the secret is the base "$1$"+md5 hash in the
// Keychain (MacKeychainStore) — selectSavedAccount fills
// the field with that hash and switchToSavedAccount
// auto-logs-in when hash + per-grid ToS are present.
// MacSlurlParser already parses Region/x/y/z and
// uri:Region&x&y&z; MacLanguagePill568 already resolves
// the active language and builds "Language: <native>".
// All credited, none duplicated. The genuine gap: no
// draft survives login-window/scene recreation (locale
// change, window close/reopen), selectedDestination is
// not re-derived on recreation, and the language pill's
// system-default label is not contracted to react to a
// system locale change. This file is that contract.
//
// Defects in the Android origin, not copied:
// - Plaintext lifetime is unbounded: the draft lives in
//   ViewerHost until success/account-change/clear-saved,
//   surviving failed logins, disconnect back to the
//   login screen and hours idle; passwordVisible=true
//   and unlockedAccountKey are restored as-is, so a
//   recreated screen can show the password in clear and
//   skip the biometric gate for the saved password.
//   Here the draft expires after ttlSeconds, a terminal
//   login failure clears it (an MFA challenge keeps a
//   short grace), visibility is never restored shown,
//   and an unlock is restored only alongside the very
//   password it unlocked, inside the TTL.
// - accountKey "$gridKey|$name" collides ("a|b"+"c" vs
//   "a"+"b|c"), is case/whitespace sensitive, and does
//   not distinguish two custom grids sharing a key.
//   Here the key is structured (grid key + login host +
//   normalized name) with a length-prefixed encoding.
// - The sync effect re-drafts after the account-change
//   effect clears: a manually edited password is
//   re-attributed to the NEW account. Here sync carries
//   a generation token; an account change bumps it and
//   stale-generation syncs are rejected.
// - hasRestorableState treats passwordVisible alone as
//   restorable, and an empty custom-start input parses
//   to nil, surfacing customStartError on recreation.
//   Here visibility alone stores nothing, and empty
//   custom input is its own quiet outcome.
// - The draft is not cleared on logout/disconnect or
//   saved-account removal. Here both clear it.
//
// Keychain-hash interaction: the macOS field may hold
// the "$1$"+md5 hash, not a typed password. A draft
// records its source; a hash draft is never marked
// manually edited, never restored visible, never
// re-stored to the Keychain (no hash-of-hash), and
// restoring a draft never triggers auto-login — only
// the explicit switchToSavedAccount path does, under
// its existing hash + ToS gates.

/// Structured account identity for draft matching.
public struct MacLoginAccountKey619: Equatable {
    public let gridKey: String
    public let gridLoginHost: String
    public let normalizedName: String

    public init?(gridKey: String, gridLoginUrl: String,
                 name: String) {
        let grid = gridKey.trimmingCharacters(
            in: .whitespaces).lowercased()
        let normalized = name
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ").lowercased()
        guard !grid.isEmpty, !normalized.isEmpty else {
            return nil
        }
        self.gridKey = grid
        self.gridLoginHost = Self.host(of: gridLoginUrl)
        self.normalizedName = normalized
    }

    static func host(of url: String) -> String {
        var s = url.trimmingCharacters(in: .whitespaces)
            .lowercased()
        for scheme in ["https://", "http://"] {
            if s.hasPrefix(scheme) {
                s = String(s.dropFirst(scheme.count))
            }
        }
        let authority = s.split(separator: "/").first
            .map(String.init) ?? ""
        return authority.split(separator: ":").first
            .map(String.init) ?? authority
    }

    /// Length-prefixed: no separator collision is possible.
    public var encoded: String {
        [gridKey, gridLoginHost, normalizedName]
            .map { "\($0.count):\($0)" }
            .joined(separator: "|")
    }
}

public enum MacLoginDraftSource619: Equatable {
    case typed
    case keychainHash
}

public struct MacLoginDraft619: Equatable {
    public let accountKey: MacLoginAccountKey619
    public let password: String
    public let passwordEditedManually: Bool
    public let unlockedAccountKey: MacLoginAccountKey619?
    public let source: MacLoginDraftSource619
    public let storedAt: Double
    public let expiresAt: Double

    public func isExpired(now: Double) -> Bool {
        now >= expiresAt
    }
}

/// What a recreated login window may restore. Visibility
/// is always hidden; auto-login is never triggered.
public struct MacLoginDraftRestore619: Equatable {
    public let password: String
    public let passwordVisible: Bool
    public let passwordEditedManually: Bool
    public let unlockedAccountKey: MacLoginAccountKey619?
    public let source: MacLoginDraftSource619
    public let triggersAutoLogin: Bool
}

public enum MacLoginDraftClearReason619: Equatable {
    case loginSucceeded
    case loginFailed
    case accountChanged
    case savedPasswordsCleared
    case savedAccountRemoved
    case loggedOut
    case expired
    case emptied
}

/// Process-local, in-memory-only draft store. It must
/// never be backed by UserDefaults, the Keychain (as
/// plaintext), @SceneStorage/@AppStorage or state
/// restoration; it dies with the process.
public struct MacLoginDraftStore619 {
    public static let ttlSeconds: Double = 300
    public static let mfaGraceSeconds: Double = 60
    public static let storageIsInMemoryOnly = true
    public static let forbiddenStores = [
        "UserDefaults", "Keychain-plaintext",
        "SceneStorage", "AppStorage", "state-restoration",
    ]

    public private(set) var draft: MacLoginDraft619?
    /// Bumped on every account change; a form created
    /// before the change holds a stale token and its
    /// syncs are rejected (the Android re-attribution
    /// defect).
    public private(set) var generation: Int = 0

    public init() {}

    /// "$1$" + 32 hex chars is the base login hash form.
    public static func looksLikeLoginHash(
        _ password: String) -> Bool {
        guard password.count == 35,
              password.hasPrefix("$1$") else { return false }
        return password.dropFirst(3).allSatisfy {
            $0.isHexDigit
        }
    }

    /// Sync form state into the draft. Returns true when
    /// a draft is stored afterwards. Empty state stores
    /// nothing (and clears any prior draft for the same
    /// account); visibility alone is not restorable.
    @discardableResult
    public mutating func sync(
        accountKey: MacLoginAccountKey619?,
        password: String,
        passwordVisible: Bool,
        passwordEditedManually: Bool,
        unlockedAccountKey: MacLoginAccountKey619?,
        source: MacLoginDraftSource619,
        generation: Int,
        now: Double
    ) -> Bool {
        _ = passwordVisible  // never restored shown
        guard generation == self.generation,
              let key = accountKey else { return false }
        let hashForm = source == .keychainHash
            || Self.looksLikeLoginHash(password)
        let edited = hashForm ? false : passwordEditedManually
        let unlocked = password.isEmpty
            ? nil : unlockedAccountKey
        guard !password.isEmpty || edited
                || unlocked != nil else {
            if draft?.accountKey == key { draft = nil }
            return false
        }
        draft = MacLoginDraft619(
            accountKey: key,
            password: password,
            passwordEditedManually: edited,
            unlockedAccountKey: unlocked,
            source: hashForm ? .keychainHash : .typed,
            storedAt: now,
            expiresAt: now + Self.ttlSeconds)
        return true
    }

    /// Restore for a recreated window/scene. Only an
    /// exact account-key match inside the TTL restores;
    /// an expired draft is dropped, not restored.
    public mutating func restore(
        accountKey: MacLoginAccountKey619?,
        now: Double
    ) -> MacLoginDraftRestore619? {
        guard let held = draft else { return nil }
        if held.isExpired(now: now) {
            draft = nil
            return nil
        }
        guard let key = accountKey,
              held.accountKey == key else { return nil }
        return MacLoginDraftRestore619(
            password: held.password,
            passwordVisible: false,
            passwordEditedManually:
                held.passwordEditedManually,
            unlockedAccountKey: held.password.isEmpty
                ? nil : held.unlockedAccountKey,
            source: held.source,
            triggersAutoLogin: false)
    }

    public mutating func clear(
        _ reason: MacLoginDraftClearReason619) {
        draft = nil
        if reason == .accountChanged { generation += 1 }
    }

    /// Terminal failure clears the draft (the password
    /// is still in the live field for a retry; it does
    /// not need to survive recreation). An MFA challenge
    /// keeps a short grace so recreation mid-challenge
    /// restores, then expires.
    public mutating func loginFailed(
        needsMfa: Bool, now: Double) {
        guard let held = draft else { return }
        if !needsMfa {
            draft = nil
            return
        }
        draft = MacLoginDraft619(
            accountKey: held.accountKey,
            password: held.password,
            passwordEditedManually:
                held.passwordEditedManually,
            unlockedAccountKey: held.unlockedAccountKey,
            source: held.source,
            storedAt: held.storedAt,
            expiresAt: min(held.expiresAt,
                           now + Self.mfaGraceSeconds))
    }
}

public enum MacRestoredDestination619: Equatable {
    case destination(MacSlurlDestination)
    case none
    /// Custom mode, input present but unparseable: the
    /// field may show its error (it did before recreation).
    case invalidCustomInput
    /// Custom mode, input empty: quiet, no error, and the
    /// uri: start is NOT silently substituted.
    case emptyCustomInput
}

public enum MacLoginDraftPolicy619 {
    /// Android resolveRestoredDestination, with the
    /// empty/invalid custom cases distinguished.
    public static func resolveRestoredDestination(
        customStartMode: Bool,
        customStartInput: String,
        start: String
    ) -> MacRestoredDestination619 {
        if customStartMode {
            let input = customStartInput
                .trimmingCharacters(in: .whitespaces)
            if input.isEmpty { return .emptyCustomInput }
            if let dest = MacSlurlParser.parse(input) {
                return .destination(dest)
            }
            return .invalidCustomInput
        }
        if start.lowercased().hasPrefix("uri:") {
            if let dest = MacSlurlParser.parse(start) {
                return .destination(dest)
            }
            return .none
        }
        return .none
    }

    public static let languageButtonIdentifier =
        "login_language_button"
    /// Android shell_login_language_cd, macOS placeholder.
    public static let languageLabelTemplateKey =
        "shell_login_language_cd"

    /// Localized accessibility label for the login
    /// language button: the caller's localized template
    /// ("Language: %@" / "Language: %1$s") filled with
    /// the active language's native name. A template
    /// without a placeholder falls back to the 568 form.
    public static func languageButtonLabel(
        template: String,
        selectedTag: String?,
        systemTag: String?
    ) -> String {
        let native = MacLanguagePill568.resolve(
            selectedTag: selectedTag,
            systemTag: systemTag).language.nativeName
        if template.contains("%@") {
            return template.replacingOccurrences(
                of: "%@", with: native)
        }
        if template.contains("%1$s") {
            return template.replacingOccurrences(
                of: "%1$s", with: native)
        }
        return "Language: " + native
    }

    /// System-default labels (pill code, native name,
    /// button label, picker System-default row) must
    /// recompute when the system locale changes while
    /// the selection follows the system. An explicit
    /// selection is unaffected. A locale change recreates
    /// windows/scenes on macOS; it must never clear the
    /// login draft — that recreation is exactly what
    /// the draft exists to survive.
    public static func systemDefaultLabelsRecompute(
        selectedTag: String?,
        oldSystemTag: String?,
        newSystemTag: String?
    ) -> Bool {
        let selected = (selectedTag ?? "")
            .trimmingCharacters(in: .whitespaces)
        guard selected.isEmpty else { return false }
        return MacLanguagePill568.normalizeTag(oldSystemTag)
            != MacLanguagePill568.normalizeTag(newSystemTag)
    }

    public static let localeChangeClearsDraft = false
    public static let addsEntitlements = false
}
