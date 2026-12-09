import Foundation

// MARK: - Saved account profiles (mirror cycle 341)
//
// The SavedAccountProfiles half of Android `a60b1d1c`
// ("feat(viewer): add new UI layout packs and movement
// preferences", v2.0.0.106 "Linkpoint 2.0.4") — the saved
// accounts on login: a per-account metadata record plus the
// dependency-free wire codec the trunk persists it with.
// Fetched fresh from the `a60b1d1c` tree (`ac97d8af`) via
// the GitHub API this cycle and read in full:
//
//   * `app/.../data/SavedAccountProfiles.kt`, blob
//     `9863ad16512274e03961f18595b362a083b2f5ca`
//     (95 lines, 3,381 B): `SavedAccountProfile`
//     (gridKey / gridLabel / residentName /
//     startLocation = "last" / lastLoginMs = 0),
//     `normalizedIdentity()`, `SavedAccountCodec`
//     (esc / unesc / encode / decode).
//   * `app/.../data/Prefs.kt`, blob (31,367 B):
//     `loadSavedAccounts` / `upsertSavedAccount`
//     (dedupe by identity, sort by lastLoginMs desc,
//     cap 16) / `removeSavedAccount` (lines 604–621).
//   * `app/.../ViewerHost.kt`, blob (85,979 B):
//     `savedAccounts` flow (line 252), save on
//     successful login (lines 657–665), `removeSavedAccount`
//     (lines 1737–1744), `switchToSavedAccount`
//     (lines 1750–1781).
//   * `app/.../ui/LoginScreen.kt`, blob
//     `1c75ea8fae77a5dd0171a593657753d2eeff7c86`
//     (1,219 lines, 56,521 B): the "Saved Accounts"
//     chip row (one-tap select fills grid + name +
//     start, SLurl-parsed when `uri:`).
//   * Base `Login.kt` `parseName` (local base-seed,
//     read-only, U-67 in flight): split a typed name
//     on the earliest of space / dot / underscore,
//     last defaults to "Resident".
//
// NEVER a password: the trunk's file header says it
// verbatim — "Passwords and MFA hashes are NEVER
// stored here — they stay strictly inside
// Keystore-backed [SecretStore]" — and the code
// agrees (`Prefs.savePassword` / `saveMfaHash` go
// through `SecretStore`; the profile upsert carries
// only metadata). The macOS mirror is the same:
// only the base's "$1$"+md5 hash lives in the
// Keychain (`MacKeychainStore`), never in a profile,
// never in the codec string.
//
// macOS decisions (D-C341-*; full text in
// docs/SAVED-ACCOUNTS-MACOS.md):
//   * D-C341-1: the codec IS the macOS store format
//     from this cycle: UserDefaults key
//     `app.linkpoint.mac.savedAccountProfiles` holds
//     the trunk's pipe-delimited wire string,
//     byte-identical (a list copied from Android
//     decodes as-is; a list written here decodes on
//     Android). The legacy JSON key
//     `app.linkpoint.mac.savedAccounts` is read
//     once for migration and then kept as a backup,
//     never deleted, never read again while the
//     codec key exists.
//   * D-C341-2: the wire carries no custom-grid
//     login URL, so a custom-grid profile resolves
//     on load by grid LABEL (= the custom grid's
//     name; names are unique — `addCustomGrid`
//     dedupes by name). An unresolvable grid fails
//     open to Agni AT LOAD, never at selection.
//   * D-C341-3: identity is case-insensitive
//     (`normalizedIdentity`, en_US lowercase) and
//     carries the login URL on macOS — the trunk's
//     two-field key would collide two custom grids
//     (all share key "custom").
//   * D-C341-4: `lastLoginMs` is stamped ONLY by a
//     successful login (`saveCurrentAccount`);
//     a profile-only save preserves the existing
//     stamp (or 0 when new). Selection never stamps.
//   * D-C341-5: the cap is 16, applied in the
//     upsert funnel only — decode never caps (the
//     trunk's `Prefs` rule, not the codec's).
//   * D-C341-6: the macOS login screen keeps its
//     sidebar (cycle 1 / 137) — the trunk's chip
//     row is NOT copied as a second surface. The
//     chip tap's fill is `selectSavedAccount` (grid
//     + name + start, SLurl-parsed when `uri:`),
//     unchanged. New: the sidebar row shows the
//     last-login date, and the context menu gains
//     "Switch to this account"
//     (`switchToSavedAccount`).
//   * D-C341-7: trim is `whitespacesAndNewlines`
//     (a superset of Kotlin `trim()` on exotic
//     unicode spaces; identical on ASCII).
//
// FIRST-XCODE-BUILD note: no Swift toolchain exists
// on this VM — this file is balance-checked and
// vector-traced, never compiled (Apple proof pending,
// as in prior cycles).

/// The trunk's wire record for one saved account —
/// metadata only, NEVER a password or MFA hash.
struct SavedAccountProfile: Hashable {
    var gridKey: String
    var gridLabel: String
    var residentName: String
    var startLocation: String = "last"
    var lastLoginMs: Int64 = 0

    /// The trunk's cap (`Prefs.upsertSavedAccount`
    /// `.take(16)`): at most 16 profiles are stored.
    static let maxStoredProfiles = 16

    /// Case-insensitive identity (`SavedAccountProfile.
    /// normalizedIdentity`, Kotlin `lowercase(Locale.US)`):
    /// "gridKey|residentName", both en_US-lowercased.
    func normalizedIdentity() -> String {
        "\(gridKey.lowercased(with: SavedAccountCodec.usLocale))|\(residentName.lowercased(with: SavedAccountCodec.usLocale))"
    }

    /// Build the wire record for a macOS profile — the
    /// grid label is resolved by the caller (the view
    /// model's `gridLabel(for:)`), because the wire
    /// stores the label and the macOS record does not.
    init(macAccount account: SavedAccount, gridLabel: String) {
        self.gridKey = account.gridKey
        self.gridLabel = gridLabel
        self.residentName = account.fullName
        self.startLocation = account.start
        self.lastLoginMs = account.lastLoginMs
    }

    init(gridKey: String, gridLabel: String, residentName: String,
         startLocation: String = "last", lastLoginMs: Int64 = 0) {
        self.gridKey = gridKey
        self.gridLabel = gridLabel
        self.residentName = residentName
        self.startLocation = startLocation
        self.lastLoginMs = lastLoginMs
    }

    /// Split a resident name into first/last — the base
    /// `Login.parseName` rule, split-only (no `require`:
    /// a wire name is already validated at save; a blank
    /// first name is dropped by the caller). Separators
    /// are space, dot, underscore; the earliest wins;
    /// a missing last name is "Resident".
    static func splitResidentName(_ residentName: String) -> (first: String, last: String) {
        let name = residentName.trimmingCharacters(in: .whitespacesAndNewlines)
        var split = name.endIndex
        for sep: Character in [" ", ".", "_"] {
            if let at = name.firstIndex(of: sep), at < split {
                split = at
            }
        }
        let first = String(name[..<split]).trimmingCharacters(in: .whitespacesAndNewlines)
        let rest = split < name.endIndex
            ? String(name[name.index(after: split)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            : ""
        return (first, rest.isEmpty ? "Resident" : rest)
    }

    /// Back to a macOS profile. The grid login URL does
    /// NOT round-trip through the wire (D-C341-2) — the
    /// caller resolves the grid (built-in by key, custom
    /// by label) and fills it in. Nil when the name or
    /// grid key is blank.
    func toSavedAccount() -> SavedAccount? {
        let name = residentName.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = gridKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !key.isEmpty else { return nil }
        let (first, last) = Self.splitResidentName(name)
        guard !first.isEmpty else { return nil }
        return SavedAccount(
            firstName: first, lastName: last,
            gridKey: key, gridLoginUrl: nil,
            start: startLocation, lastLoginMs: lastLoginMs)
    }
}

/// Dependency-free wire codec for persisting
/// `[SavedAccountProfile]` lists — transcribed verbatim
/// from the trunk (`SavedAccountProfiles.kt`).
/// One profile per line:
/// `gridKey|gridLabel|residentName|startLocation|lastLoginMs`.
enum SavedAccountCodec {
    /// Kotlin `Locale.US` — the trunk lowercases identities
    /// in US English, never in the device locale.
    static let usLocale = Locale(identifier: "en_US")

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "|", with: "\\p")
            .replacingOccurrences(of: "\n", with: "")
    }

    private static func unesc(_ s: String) -> String {
        let chars = Array(s)
        var out = ""
        out.reserveCapacity(s.count)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "\\" && i + 1 < chars.count {
                switch chars[i + 1] {
                case "\\": out.append("\\")
                case "p": out.append("|")
                default: out.append(chars[i + 1])
                }
                i += 2
            } else {
                out.append(ch)
                i += 1
            }
        }
        return out
    }

    static func encode(_ profiles: [SavedAccountProfile]) -> String {
        profiles.map { p in
            "\(esc(p.gridKey))|\(esc(p.gridLabel))|\(esc(p.residentName))|\(esc(p.startLocation))|\(p.lastLoginMs)"
        }.joined(separator: "\n")
    }

    static func decode(_ raw: String?) -> [SavedAccountProfile] {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }
        var out: [SavedAccountProfile] = []
        var seen = Set<String>()
        for line in raw.components(separatedBy: .newlines) {
            if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
            let parts = line.split(separator: "|", omittingEmptySubsequences: false)
            guard parts.count >= 5 else { continue }
            let gridKey = unesc(String(parts[0])).trimmingCharacters(in: .whitespacesAndNewlines)
            let gridLabel = unesc(String(parts[1])).trimmingCharacters(in: .whitespacesAndNewlines)
            let name = unesc(String(parts[2])).trimmingCharacters(in: .whitespacesAndNewlines)
            let start = unesc(String(parts[3])).trimmingCharacters(in: .whitespacesAndNewlines)
            let lastMs = Int64(String(parts[4])) ?? 0
            guard !gridKey.isEmpty, !name.isEmpty else { continue }
            let profile = SavedAccountProfile(
                gridKey: gridKey,
                gridLabel: gridLabel.isEmpty ? gridKey : gridLabel,
                residentName: name,
                startLocation: start.isEmpty ? "last" : start,
                lastLoginMs: lastMs)
            if seen.insert(profile.normalizedIdentity()).inserted {
                out.append(profile)
            }
        }
        // The trunk's `sortedByDescending { lastLoginMs }` —
        // Swift's `sorted` is stable, so equal timestamps
        // keep file order (vector V6).
        return out.sorted { $0.lastLoginMs > $1.lastLoginMs }
    }
}
