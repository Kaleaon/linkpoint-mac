import Foundation

// Mirror cycle 596 pinned vectors: per-grid WKWebsiteDataStore
// isolation (Android PR #848). Pure Foundation/CryptoKit; verified
// on this VM by the python replica recorded in
// docs/MIRROR-CYCLE-596.md (no Xcode — UNVERIFIED-ON-APPLE).

enum MacGridWebDataStore596TestVectors {
    static func pinnedVectors596() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias S = MacGridWebDataStore596

        out["constants"] = S.profilePrefix == "grid_"
            && S.defaultGridKey == "default"
            && S.identifiedStoreMinOS == "macOS 14"
            && S.allDataTypes.count == 9
            && S.allDataTypes.contains("WKWebsiteDataTypeCookies")
            && S.allDataTypes.contains(
                "WKWebsiteDataTypeServiceWorkerRegistrations")

        // Sanitizing mirrors GridCacheKey.sanitize.
        out["sanitize"] = S.sanitizeGridKey("") == "default"
            && S.sanitizeGridKey("  ") == "default"
            && S.sanitizeGridKey("mock") == "local"
            && S.sanitizeGridKey(" AGNI ") == "agni"
            && S.sanitizeGridKey("my-grid_1") == "my-grid_1"
            && S.sanitizeGridKey("../etc") != S.sanitizeGridKey("../var")
            && S.isSafeSegment(S.sanitizeGridKey("https://x.example:9000/"))
            && S.sanitizeGridKey("https://x.example:9000/")
                == S.sanitizeGridKey("https://x.example:9000/")

        // Profile names: strict remainder validation.
        out["profileNames"] = S.profileName(forGridKey: "agni") == "grid_agni"
            && S.isGridProfileName("grid_agni")
            && !S.isGridProfileName("grid_")
            && !S.isGridProfileName("grid_../etc")
            && !S.isGridProfileName("default")
            && !S.isGridProfileName("grid_AGNI")

        // Deterministic identifiers: stable, distinct per grid,
        // UUID-shaped with version/variant bits set.
        let agniID = S.storeIdentifier(forGridKey: "agni")
        let aditiID = S.storeIdentifier(forGridKey: "aditi")
        out["identifiers"] = agniID == S.storeIdentifier(forGridKey: " AGNI")
            && agniID != aditiID
            && agniID.count == 36
            && agniID.dropFirst(14).first == "5"
            && ["8", "9", "a", "b"].contains(
                String(agniID.dropFirst(19).prefix(1)))

        // Attach: identified store, bound before load, no purge.
        var store = S(identifiedStoresSupported: true,
                      initialGridKey: "agni")
        if case .bound(let plan) = store.attach(
            viewID: "v1", windowID: "w1", gridKey: "agni") {
            out["attach"] = plan.gridKey == "agni"
                && plan.profileName == "grid_agni"
                && plan.storeIdentifier == agniID
                && plan.kind == .identifiedPersistent
                && plan.mustCreateWebViewWithStoreBeforeLoad
                && !plan.purgeLegacyDefaultFirst
                && !plan.dataAlreadyPurged
        } else {
            out["attach"] = false
        }

        // Multi-window: second window same grid shares the store;
        // another grid in a third window is isolated at once.
        _ = store.attach(viewID: "v2", windowID: "w2", gridKey: "agni")
        if case .bound(let plan) = store.attach(
            viewID: "v3", windowID: "w3", gridKey: "aditi") {
            out["multiWindow"] = plan.storeIdentifier == aditiID
                && store.activeViewCount(gridKey: "agni") == 2
                && store.activeViewCount(gridKey: "aditi") == 1
        } else {
            out["multiWindow"] = false
        }

        // Rebind of a live WKWebView to another grid is rejected
        // (configuration immutable); same grid is idempotent.
        out["rebind"] = store.attach(viewID: "v1", windowID: "w9",
                                     gridKey: "aditi")
            == .rejectedRebind(existingGridKey: "agni")
        if case .alreadyBound = store.attach(
            viewID: "v1", windowID: "w9", gridKey: "agni") {
            out["alreadyBound"] = store.activeViewCount(gridKey: "agni") == 2
        } else {
            out["alreadyBound"] = false
        }

        // Grid switch with identified stores never purges.
        out["switchIdentified"] = !store.onGridSwitched(to: "aditi")
            && !store.onGridSwitched(to: "agni")

        // Clear touches only its grid and never deletes the store.
        let clear = store.clearGridStorage(gridKey: "agni")
        out["clear"] = clear.activeViewCount == 2
            && !clear.deleteStoreNow
            && !clear.deletionDeferredUntilLastDetach
            && !clear.alsoPurgeLegacyDefault
            && clear.dataTypes == S.allDataTypes
            && store.activeViewCount(gridKey: "aditi") == 1

        // Delete with active views: purge now, deletion deferred
        // until the LAST detach across all windows.
        let delete = store.deleteGridStorage(gridKey: "agni")
        let detach1 = store.detach(viewID: "v1")
        out["deleteDeferred"] = delete.deletionDeferredUntilLastDetach
            && !delete.deleteStoreNow
            && store.isPendingDeletion(gridKey: "agni")
            && detach1.wasBound && detach1.deleteStoreIdentifierNow == nil
        let detach2 = store.detach(viewID: "v2")
        out["deleteOnLastDetach"] = detach2.deleteStoreIdentifierNow == agniID
            && detach2.deletedGridKey == "agni"
            && !store.isPendingDeletion(gridKey: "agni")

        // Attach cancelling a pending deletion reports purged data.
        _ = store.deleteGridStorage(gridKey: "aditi")
        if case .bound(let plan) = store.attach(
            viewID: "v4", windowID: "w4", gridKey: "aditi") {
            out["attachCancelsDeletion"] = plan.dataAlreadyPurged
                && !store.isPendingDeletion(gridKey: "aditi")
        } else {
            out["attachCancelsDeletion"] = false
        }

        // Delete with no active views deletes immediately;
        // unknown detach is a no-op.
        let deleteIdle = store.deleteGridStorage(gridKey: "kitely")
        out["deleteIdle"] = deleteIdle.deleteStoreNow
            && deleteIdle.activeViewCount == 0
        out["detachUnknown"] = !store.detach(viewID: "nope").wasBound

        // Fallback (pre-macOS-14): non-persistent, purge legacy
        // default only on actual grid change.
        var fallback = S(identifiedStoresSupported: false,
                         initialGridKey: "agni")
        var fallbackOK = !fallback.onGridSwitched(to: "agni")
            && fallback.onGridSwitched(to: "aditi")
            && !fallback.onGridSwitched(to: "aditi")
        if case .bound(let plan) = fallback.attach(
            viewID: "f1", windowID: "w1", gridKey: "osgrid") {
            fallbackOK = fallbackOK
                && plan.kind == .nonPersistentFallback
                && plan.storeIdentifier.isEmpty
                && plan.purgeLegacyDefaultFirst
        } else {
            fallbackOK = false
        }
        let fallbackClear = fallback.clearGridStorage(gridKey: "osgrid")
        out["fallback"] = fallbackOK && fallbackClear.alsoPurgeLegacyDefault
            && !fallbackClear.deleteStoreNow

        // Clear-all: sorted, strict names only, legacy purge last.
        var all = S(identifiedStoresSupported: true, initialGridKey: "agni")
        _ = all.attach(viewID: "a1", windowID: "w1", gridKey: "aditi")
        let plans = all.clearAllGridsStorage(existingProfileNames: [
            "grid_kitely", "grid_../evil", "default", "grid_"])
        out["clearAll"] = plans.map(\.gridKey) == ["aditi", "agni", "kitely"]
            && plans[0].deletionDeferredUntilLastDetach
            && plans[1].deleteStoreNow
            && plans[2].alsoPurgeLegacyDefault
            && !plans[0].alsoPurgeLegacyDefault

        // Menu bar: confirmed destructive action, no shortcut,
        // sheet on key window; default grid cannot be deleted.
        let menu = store.menuState(gridKey: "aditi",
                                   gridDisplayName: "Aditi")
        let defaultMenu = store.menuState(gridKey: "default",
                                          gridDisplayName: "Default")
        out["menu"] = menu.clearTitle == "Clear Web Data for Aditi…"
            && menu.clearEnabled && menu.deleteEnabled
            && menu.destructiveShortcut == nil
            && menu.confirmationRequired && menu.sheetOnKeyWindow
            && !defaultMenu.deleteEnabled

        return out
    }
}
