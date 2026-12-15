import Foundation
import SwiftUI
import Observation

// MARK: - Client-side AO store (D261) — macOS shell side
//
// Persistence for the D261 client-side AO profile, per
// account, in the app's Application Support container
// (the AnimationOverride / Macro / TextMode / Camera
// precedent — created by the app itself, so no new
// sandbox entitlement and no security-scoped bookmark
// is needed):
//
//     ~/Library/Application Support/Linkpoint/ClientAo/<account>/ao_profile.txt
//
// FORMAT MAPPING (pinned — D-D261-2): the file bytes ARE
// the trunk's AoCodec line records, byte-for-byte the
// same format Android keeps in SharedPreferences under
// `ao_profile_<sanitized-account>` (`v=1`, `enabled=`,
// `active=`, `set|…`, `anim|…` — see
// `MacClientAoCodec`). A profile file copied from
// Android decodes as-is; a file written here decodes on
// Android. The account directory uses the SAME
// sanitiser as the other stores
// (`MacAoSetFile.sanitizedAccount`), so an account maps
// to the same directory name in each.
//
// The store owns the profile for one account: it loads
// the stored profile (or the viewer defaults when
// nothing is stored), persists every mutation at once
// (the trunk's `ViewerHost` save-on-mutation rule), and
// hands the current profile to the session adapter when
// the world view evaluates. Signed out it holds the
// viewer defaults and writes nothing.

// MARK: - Per-account file layout

/// The per-account client-side AO profile file: one
/// AoCodec line-record file per account, in the core's
/// serial form (the format owner is the trunk's
/// `AoCodec`; this enum owns only the file location).
enum MacClientAoFile {
    static let folderName = "ClientAo"
    static let fileName = "ao_profile.txt"

    /// The account's ClientAo directory. Nil when the
    /// account is nil (signed out) — the shell writes
    /// nothing then.
    static func directory(for account: String?) -> URL? {
        guard let account, !account.isEmpty else { return nil }
        guard let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first else { return nil }
        return base
            .appendingPathComponent("Linkpoint", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
            .appendingPathComponent(MacAoSetFile.sanitizedAccount(account), isDirectory: true)
    }

    /// The profile file for an account. Nil when signed
    /// out.
    static func fileURL(for account: String?) -> URL? {
        guard let dir = directory(for: account) else { return nil }
        return dir.appendingPathComponent(fileName)
    }
}

// MARK: - Store

/// Owns the client-side AO profile for one account.
/// The account follows the login (see `setAccount`);
/// signed out it holds the viewer defaults and writes
/// nothing. Every mutation saves immediately.
@MainActor
@Observable
final class MacClientAoStore {
    private(set) var profile: MacClientAoProfile

    /// The account this profile belongs to (full name) —
    /// the file directory, so two accounts on one Mac
    /// keep separate AO profiles.
    private(set) var account: String?

    /// The last load / save failure, in plain words, or
    /// nil when the last action succeeded. The pane shows
    /// this; it never shows a stack trace. A missing file
    /// is not a failure — it means a fresh account.
    private(set) var lastError: String?

    init(account: String? = nil) {
        self.account = account
        self.profile = Self.loadProfile(account: account)
    }

    /// Point the store at another account (called when
    /// the login changes): reloads that account's
    /// profile, or the viewer defaults when it has none.
    /// A nil account clears back to the defaults —
    /// another account's profile must never leak into
    /// this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        profile = Self.loadProfile(account: account)
        lastError = nil
    }

    /// Replace the whole profile and persist it at once.
    /// With no account (signed out) the value still
    /// updates in memory but is not written anywhere —
    /// there is no account to file it under.
    func update(_ newValue: MacClientAoProfile) {
        // Equal values do not rebuild/rewrite, but an
        // equal update still retries while an error is
        // pending so success can clear it (C.42).
        guard newValue != profile || lastError != nil else { return }
        profile = newValue
        save()
    }

    /// Turn the AO on or off (the master toggle).
    func setEnabled(_ enabled: Bool) {
        var next = profile
        next.enabled = enabled
        update(next)
    }

    /// Make a set active. Unknown ids are ignored.
    func selectSet(id: String) {
        guard profile.sets.contains(where: { $0.id == id }) else { return }
        var next = profile
        next.activeSetId = id
        update(next)
    }

    /// Create a set with a trimmed non-blank name and
    /// make it active. Returns the new id, or nil when
    /// the name is blank (the pane disables Create
    /// then, mirroring the trunk's dialog).
    @discardableResult
    func createSet(name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let set = MacClientAoSet(name: trimmed)
        var next = profile
        next.sets.append(set)
        next.activeSetId = set.id
        update(next)
        return set.id
    }

    /// Delete a set. The last set cannot be deleted (the
    /// pane hides the button then, mirroring the trunk).
    /// Deleting the active set falls back to the first
    /// remaining set.
    func deleteSet(id: String) {
        guard profile.sets.count > 1 else { return }
        var next = profile
        next.sets.removeAll { $0.id == id }
        if next.activeSetId == id {
            next.activeSetId = next.sets.first?.id ?? MacClientAoProfile.defaultSetId
        }
        update(next)
    }

    /// Replace the active set's stand-cycle / shuffle /
    /// sit-override options. The cycle clamps to the
    /// pane's 5–180 s range (the trunk drawer's slider);
    /// the codec still accepts 5–600 s from files
    /// written elsewhere.
    func updateActiveSetOptions(standCycleSeconds: Int? = nil, randomizeStands: Bool? = nil, overrideSits: Bool? = nil) {
        var next = profile
        guard let idx = next.sets.firstIndex(where: { $0.id == next.activeSetId }) else { return }
        if let standCycleSeconds {
            next.sets[idx].standCycleSeconds = max(5, min(180, standCycleSeconds))
        }
        if let randomizeStands {
            next.sets[idx].randomizeStands = randomizeStands
        }
        if let overrideSits {
            next.sets[idx].overrideSits = overrideSits
        }
        update(next)
    }

    /// Add an animation to a slot of the active set.
    /// Duplicates by asset id are ignored (the set's
    /// own rule). `itemId` defaults to the asset id
    /// when no inventory item is in hand (the pane's
    /// UUID path).
    func addAnimation(slot: MacClientAoSlot, itemId: UUID?, assetId: UUID, name: String) {
        var next = profile
        guard let idx = next.sets.firstIndex(where: { $0.id == next.activeSetId }) else { return }
        let entry = MacClientAoAnimEntry(itemId: itemId ?? assetId, assetId: assetId, name: name)
        next.sets[idx] = next.sets[idx].withAnimationAdded(slot: slot, entry: entry)
        update(next)
    }

    /// Remove an animation from a slot of the active set.
    func removeAnimation(slot: MacClientAoSlot, assetId: UUID) {
        var next = profile
        guard let idx = next.sets.firstIndex(where: { $0.id == next.activeSetId }) else { return }
        next.sets[idx] = next.sets[idx].withAnimationRemoved(slot: slot, assetId: assetId)
        update(next)
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    private static func loadProfile(account: String?) -> MacClientAoProfile {
        guard let url = MacClientAoFile.fileURL(for: account) else {
            return .viewerDefaults
        }
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else {
            return .viewerDefaults
        }
        return MacClientAoCodec.decode(raw)
    }

    private func save() {
        guard let url = MacClientAoFile.fileURL(for: account) else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try MacClientAoCodec.encode(profile).write(to: url, atomically: true, encoding: .utf8)
            lastError = nil
        } catch {
            lastError = "Could not save the AO profile (\(error.localizedDescription))."
        }
    }
}
