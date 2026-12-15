import CryptoKit
import Foundation

// Mirror cycle 596 (macOS): per-grid WebView storage isolation,
// translated from Android PR #848 (merge ~812c75c9, Android head
// e8f0f2a6) into macOS parameters. Policy only — no live WKWebView
// consumes this yet (code search at mac 41f91d14: WKWebsiteDataStore
// 0 hits; wiring is G-596-mac-1). UNVERIFIED-ON-APPLE.
//
// Origin semantics mirrored:
//  * Each grid gets a deterministic isolated web profile named
//    grid_<sanitized GridCacheKey>, so cookies, DOM storage and
//    HTTP cache never leak across grids.
//  * The profile is bound BEFORE any load, live web views are
//    tracked per profile, and profile deletion is deferred until
//    the last bound view is disposed.
//  * Clearing one grid touches only that grid; deleting a custom
//    grid purges + deletes its profile; clear-all removes every
//    grid_* profile plus the legacy default store.
//  * Without multi-profile support, the shared default store is
//    purged on grid boundaries instead of pretending isolation.
//
// macOS translation (never an Android/iOS copy):
//  * WKWebsiteDataStore(forIdentifier:) (macOS 14+) is the
//    identified persistent store; its identifier here is a
//    deterministic name-based UUID derived from the sanitized
//    grid key, so every window on the same grid shares one store
//    while windows on different grids are isolated SIMULTANEOUSLY
//    (multi-window desktop, not one active grid at a time).
//  * A WKWebView's data store is fixed by its
//    WKWebViewConfiguration at creation and cannot be rebound.
//    Switching a window to another grid therefore requires a NEW
//    WKWebView built with that grid's store before first load —
//    rebind attempts are typed rejections, never silent reuse.
//  * Pre-macOS-14 fallback is a non-persistent store per web view
//    plus purging the legacy default store on grid boundaries.
//  * Stores live inside the app sandbox container (WebKit owns
//    the files); no entitlement is added and no user file access
//    is involved. Mouse/keyboard surface is the menu bar:
//    Privacy > Clear Web Data for <grid>… with a confirmation
//    sheet on the key window and no destructive keyboard shortcut.
//
// Defects in the origin deliberately NOT copied:
//  * Android clearGridStorage also deleted the profile when no
//    view was active, conflating clear with delete. Here clear
//    only removes data; delete is a separate explicit operation.
//  * Android detach guessed the fallback bucket when the profile
//    bucket was absent, so a view bound under fallback could be
//    miscounted after support flipped. Here every binding records
//    its exact grid key; detach never guesses.
//  * Android attach silently cancelled a pending deletion even
//    though the data was already purged. Here that state is
//    reported (dataAlreadyPurged) so the caller can reload.
//  * isGridProfileName accepted any grid_ prefix. Here the
//    remainder must itself be a safe sanitized segment.

enum MacWebStoreKind596: Equatable {
    /// WKWebsiteDataStore(forIdentifier:) — macOS 14+.
    case identifiedPersistent
    /// WKWebsiteDataStore.nonPersistent() fallback (pre-14).
    case nonPersistentFallback
}

struct MacWebStorePlan596: Equatable {
    var gridKey: String
    var profileName: String
    /// Deterministic UUID string for forIdentifier: (empty in
    /// fallback, where each view gets its own non-persistent store).
    var storeIdentifier: String
    var kind: MacWebStoreKind596
    /// Always true: store is chosen in the configuration, before load.
    var mustCreateWebViewWithStoreBeforeLoad: Bool
    /// Fallback only: purge legacy default store before loading.
    var purgeLegacyDefaultFirst: Bool
    /// Attach cancelled a deferred deletion whose data was purged.
    var dataAlreadyPurged: Bool
}

enum MacWebAttachResult596: Equatable {
    case bound(MacWebStorePlan596)
    case alreadyBound(MacWebStorePlan596)
    /// WKWebViewConfiguration is immutable: build a new WKWebView.
    case rejectedRebind(existingGridKey: String)
}

struct MacWebClearPlan596: Equatable {
    var gridKey: String
    var profileName: String
    var storeIdentifier: String
    /// WKWebsiteDataType names for removeData(ofTypes:modifiedSince:).
    var dataTypes: [String]
    var activeViewCount: Int
    /// Clear never deletes the store itself.
    var deleteStoreNow: Bool
    var deletionDeferredUntilLastDetach: Bool
    var alsoPurgeLegacyDefault: Bool
}

struct MacWebDetachResult596: Equatable {
    var wasBound: Bool
    /// Non-nil when this detach was the last view on a profile
    /// whose deletion was deferred: caller now removes the store
    /// (WKWebsiteDataStore.remove(forIdentifier:)).
    var deleteStoreIdentifierNow: String?
    var deletedGridKey: String?
}

struct MacWebMenuState596: Equatable {
    var clearTitle: String
    var clearEnabled: Bool
    var deleteEnabled: Bool
    /// Destructive actions get no keyboard shortcut.
    var destructiveShortcut: String?
    var confirmationRequired: Bool
    /// Confirmation sheet attaches to the key window (desktop).
    var sheetOnKeyWindow: Bool
}

struct MacGridWebDataStore596 {
    static let profilePrefix = "grid_"
    static let defaultGridKey = "default"
    static let identifiedStoreMinOS = "macOS 14"
    static let presetGridKeys: Set<String> = [
        "agni", "aditi", "osgrid", "kitely", "local",
    ]
    /// All WKWebsiteDataType buckets a clear must cover: cookies,
    /// DOM/IndexedDB storage, caches and service workers.
    static let allDataTypes: [String] = [
        "WKWebsiteDataTypeCookies",
        "WKWebsiteDataTypeLocalStorage",
        "WKWebsiteDataTypeSessionStorage",
        "WKWebsiteDataTypeIndexedDBDatabases",
        "WKWebsiteDataTypeWebSQLDatabases",
        "WKWebsiteDataTypeDiskCache",
        "WKWebsiteDataTypeMemoryCache",
        "WKWebsiteDataTypeOfflineWebApplicationCache",
        "WKWebsiteDataTypeServiceWorkerRegistrations",
    ]

    /// True when WKWebsiteDataStore(forIdentifier:) is available.
    var identifiedStoresSupported: Bool
    private(set) var bindings: [String: (windowID: String, gridKey: String)] = [:]
    private(set) var pendingDeletionGridKeys: Set<String> = []
    private(set) var knownGridKeys: Set<String> = []
    private var lastFallbackGridKey: String

    init(identifiedStoresSupported: Bool,
         initialGridKey: String = MacGridWebDataStore596.defaultGridKey) {
        self.identifiedStoresSupported = identifiedStoresSupported
        self.lastFallbackGridKey = Self.sanitizeGridKey(initialGridKey)
        knownGridKeys.insert(lastFallbackGridKey)
    }

    // MARK: - Naming

    /// Mirrors base GridCacheKey.sanitize: trim/lowercase, empty ->
    /// default, legacy mock -> local, presets and strictly safe
    /// segments pass through, anything else becomes slug-hash16 so
    /// distinct unsafe inputs never collapse together.
    static func sanitizeGridKey(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        if trimmed.isEmpty || trimmed == defaultGridKey {
            return defaultGridKey
        }
        if trimmed == "mock" { return "local" }
        if presetGridKeys.contains(trimmed) { return trimmed }
        if isSafeSegment(trimmed) { return trimmed }
        let slug = sanitizeSlug(trimmed)
        let hash = sha256Hex("key:" + trimmed).prefix(16)
        return "\(slug)-\(hash)"
    }

    static func isSafeSegment(_ value: String) -> Bool {
        if value.isEmpty || value.count > 64 { return false }
        for (i, ch) in value.enumerated() {
            let lower = ch >= "a" && ch <= "z"
            let digit = ch >= "0" && ch <= "9"
            if i == 0 {
                if !lower && !digit { return false }
            } else if !lower && !digit && ch != "-" && ch != "_" {
                return false
            }
        }
        return true
    }

    static func profileName(forGridKey gridKey: String) -> String {
        profilePrefix + sanitizeGridKey(gridKey)
    }

    static func isGridProfileName(_ name: String) -> Bool {
        guard name.hasPrefix(profilePrefix) else { return false }
        return isSafeSegment(String(name.dropFirst(profilePrefix.count)))
    }

    /// Deterministic name-based UUID (version/variant bits set)
    /// over SHA-256 of a namespaced sanitized key. Same grid ->
    /// same store in every window and across launches; different
    /// grids -> different stores.
    static func storeIdentifier(forGridKey gridKey: String) -> String {
        let digest = SHA256.hash(
            data: Data("linkpoint-mac-webstore:\(sanitizeGridKey(gridKey))"
                .utf8))
        var bytes = Array(digest.prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        let hex = bytes.map { String(format: "%02x", $0) }.joined()
        let parts = [hex.prefix(8), hex.dropFirst(8).prefix(4),
                     hex.dropFirst(12).prefix(4),
                     hex.dropFirst(16).prefix(4), hex.dropFirst(20)]
        return parts.map(String.init).joined(separator: "-")
    }

    private static func sanitizeSlug(_ raw: String) -> String {
        var out = ""
        var lastWasSep = false
        for ch in raw.lowercased() {
            if (ch >= "a" && ch <= "z") || (ch >= "0" && ch <= "9") {
                out.append(ch)
                lastWasSep = false
            } else if !lastWasSep && !out.isEmpty {
                out.append("_")
                lastWasSep = true
            }
        }
        while out.hasSuffix("_") { out.removeLast() }
        let slug = String(out.prefix(32))
        return slug.isEmpty ? "grid" : slug
    }

    private static func sha256Hex(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8))
            .map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - Lifecycle

    func activeViewCount(gridKey: String) -> Int {
        let key = Self.sanitizeGridKey(gridKey)
        return bindings.values.filter { $0.gridKey == key }.count
    }

    func isPendingDeletion(gridKey: String) -> Bool {
        pendingDeletionGridKeys.contains(Self.sanitizeGridKey(gridKey))
    }

    private func plan(gridKey: String, purgeLegacy: Bool,
                      dataAlreadyPurged: Bool) -> MacWebStorePlan596 {
        MacWebStorePlan596(
            gridKey: gridKey,
            profileName: Self.profileName(forGridKey: gridKey),
            storeIdentifier: identifiedStoresSupported
                ? Self.storeIdentifier(forGridKey: gridKey) : "",
            kind: identifiedStoresSupported
                ? .identifiedPersistent : .nonPersistentFallback,
            mustCreateWebViewWithStoreBeforeLoad: true,
            purgeLegacyDefaultFirst: purgeLegacy,
            dataAlreadyPurged: dataAlreadyPurged)
    }

    /// Bind a (new) WKWebView in a window to a grid's store before
    /// first load. Same view + same grid is idempotent (window may
    /// move); same view + different grid is rejected because the
    /// configuration's data store cannot change after creation.
    mutating func attach(viewID: String, windowID: String,
                         gridKey rawGridKey: String)
        -> MacWebAttachResult596 {
        let gridKey = Self.sanitizeGridKey(rawGridKey)
        if let existing = bindings[viewID] {
            if existing.gridKey != gridKey {
                return .rejectedRebind(existingGridKey: existing.gridKey)
            }
            bindings[viewID] = (windowID: windowID, gridKey: gridKey)
            return .alreadyBound(plan(gridKey: gridKey, purgeLegacy: false,
                                       dataAlreadyPurged: false))
        }
        let cancelledDeletion = pendingDeletionGridKeys.remove(gridKey) != nil
        var purgeLegacy = false
        if !identifiedStoresSupported {
            purgeLegacy = lastFallbackGridKey != gridKey
            lastFallbackGridKey = gridKey
        }
        bindings[viewID] = (windowID: windowID, gridKey: gridKey)
        knownGridKeys.insert(gridKey)
        return .bound(plan(gridKey: gridKey, purgeLegacy: purgeLegacy,
                           dataAlreadyPurged: cancelledDeletion))
    }

    /// Unregister a disposed WKWebView. If it was the last view on
    /// a grid whose deletion was deferred, the store is deleted now.
    mutating func detach(viewID: String) -> MacWebDetachResult596 {
        guard let binding = bindings.removeValue(forKey: viewID) else {
            return MacWebDetachResult596(wasBound: false,
                                         deleteStoreIdentifierNow: nil,
                                         deletedGridKey: nil)
        }
        if activeViewCount(gridKey: binding.gridKey) == 0
            && pendingDeletionGridKeys.remove(binding.gridKey) != nil {
            return MacWebDetachResult596(
                wasBound: true,
                deleteStoreIdentifierNow: identifiedStoresSupported
                    ? Self.storeIdentifier(forGridKey: binding.gridKey) : "",
                deletedGridKey: binding.gridKey)
        }
        return MacWebDetachResult596(wasBound: true,
                                     deleteStoreIdentifierNow: nil,
                                     deletedGridKey: nil)
    }

    /// Grid switch for a window/session. Identified stores keep
    /// each grid intact (no purge); fallback purges the legacy
    /// default store only when the grid actually changes.
    mutating func onGridSwitched(to rawGridKey: String) -> Bool {
        let gridKey = Self.sanitizeGridKey(rawGridKey)
        knownGridKeys.insert(gridKey)
        if identifiedStoresSupported {
            lastFallbackGridKey = gridKey
            return false
        }
        let changed = lastFallbackGridKey != gridKey
        lastFallbackGridKey = gridKey
        return changed
    }

    /// Clear ONLY this grid's web data. Never deletes the store,
    /// never touches other grids (fallback: legacy default purge
    /// is the only option and is reported as such).
    mutating func clearGridStorage(gridKey rawGridKey: String)
        -> MacWebClearPlan596 {
        let gridKey = Self.sanitizeGridKey(rawGridKey)
        knownGridKeys.insert(gridKey)
        return MacWebClearPlan596(
            gridKey: gridKey,
            profileName: Self.profileName(forGridKey: gridKey),
            storeIdentifier: identifiedStoresSupported
                ? Self.storeIdentifier(forGridKey: gridKey) : "",
            dataTypes: Self.allDataTypes,
            activeViewCount: activeViewCount(gridKey: gridKey),
            deleteStoreNow: false,
            deletionDeferredUntilLastDetach: false,
            alsoPurgeLegacyDefault: !identifiedStoresSupported)
    }

    /// Delete a removed grid's store: purge now, delete now when
    /// no view is bound, otherwise defer deletion to last detach.
    mutating func deleteGridStorage(gridKey rawGridKey: String)
        -> MacWebClearPlan596 {
        let gridKey = Self.sanitizeGridKey(rawGridKey)
        let active = activeViewCount(gridKey: gridKey)
        var deleteNow = false
        var deferred = false
        if identifiedStoresSupported {
            if active == 0 {
                pendingDeletionGridKeys.remove(gridKey)
                deleteNow = true
            } else {
                pendingDeletionGridKeys.insert(gridKey)
                deferred = true
            }
        }
        knownGridKeys.remove(gridKey)
        return MacWebClearPlan596(
            gridKey: gridKey,
            profileName: Self.profileName(forGridKey: gridKey),
            storeIdentifier: identifiedStoresSupported
                ? Self.storeIdentifier(forGridKey: gridKey) : "",
            dataTypes: Self.allDataTypes,
            activeViewCount: active,
            deleteStoreNow: deleteNow,
            deletionDeferredUntilLastDetach: deferred,
            alsoPurgeLegacyDefault: !identifiedStoresSupported)
    }

    /// Clear-all: every known/supplied grid profile (strictly
    /// validated names only) plus the legacy default store, in
    /// deterministic sorted order. Active grids defer deletion.
    mutating func clearAllGridsStorage(
        existingProfileNames: [String] = []) -> [MacWebClearPlan596] {
        var keys = knownGridKeys
        for name in existingProfileNames where Self.isGridProfileName(name) {
            keys.insert(String(name.dropFirst(Self.profilePrefix.count)))
        }
        var plans = keys.sorted().map { deleteGridStorage(gridKey: $0) }
        if !plans.isEmpty {
            plans[plans.count - 1].alsoPurgeLegacyDefault = true
        }
        return plans
    }

    /// Menu-bar surface (macOS parameters): Privacy menu items for
    /// the key window's grid; destructive, confirmed, no shortcut.
    func menuState(gridKey rawGridKey: String,
                   gridDisplayName: String) -> MacWebMenuState596 {
        let gridKey = Self.sanitizeGridKey(rawGridKey)
        let known = knownGridKeys.contains(gridKey)
        return MacWebMenuState596(
            clearTitle: "Clear Web Data for \(gridDisplayName)…",
            clearEnabled: known,
            deleteEnabled: known && gridKey != Self.defaultGridKey,
            destructiveShortcut: nil,
            confirmationRequired: true,
            sheetOnKeyWindow: true)
    }
}
