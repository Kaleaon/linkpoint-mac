import Foundation

// Mirror cycle 615 test vectors: @Observable migration
// policy (Apple PR #192 translated to macOS parameters).
// Pure checks, no live store, no sockets.

enum MacObservable615TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("floor14", MacObservablePolicy615
            .migrationAllowed(deploymentMajor: 14))
        check("floor13", !MacObservablePolicy615
            .migrationAllowed(deploymentMajor: 13))
        check("tracked", MacObservablePolicy615.treatment(
            isUIState: true, isComputed: false) == .tracked)
        check("ignored", MacObservablePolicy615.treatment(
            isUIState: false, isComputed: false) == .ignored)
        check("derived", MacObservablePolicy615.treatment(
            isUIState: true, isComputed: true) == .derived)
        check("owner", MacObservablePolicy615.wrapper(
            isOwner: true, needsBinding: true,
            isMenuCommand: true, isInjected: true) == .appState)
        check("menu", MacObservablePolicy615.wrapper(
            isOwner: false, needsBinding: true,
            isMenuCommand: true, isInjected: true)
            == .focusedValue)
        check("bindable", MacObservablePolicy615.wrapper(
            isOwner: false, needsBinding: true,
            isMenuCommand: false, isInjected: true) == .bindable)
        check("environment", MacObservablePolicy615.wrapper(
            isOwner: false, needsBinding: false,
            isMenuCommand: false, isInjected: true)
            == .environment)
        check("plain", MacObservablePolicy615.wrapper(
            isOwner: false, needsBinding: false,
            isMenuCommand: false, isInjected: false) == .plain)
        check("land-clean", MacObservablePolicy615.mayLand(
            storeMigrated: true, wrapperSitesRemaining: 0,
            publishedRemaining: 0))
        check("land-half", !MacObservablePolicy615.mayLand(
            storeMigrated: true, wrapperSitesRemaining: 1,
            publishedRemaining: 0))
        check("land-published", !MacObservablePolicy615.mayLand(
            storeMigrated: true, wrapperSitesRemaining: 0,
            publishedRemaining: 2))
        check("land-unmigrated", !MacObservablePolicy615.mayLand(
            storeMigrated: false, wrapperSitesRemaining: 0,
            publishedRemaining: 0))
        check("inventory", MacObservablePolicy615
            .migratedStores == ["MacMemoryPressure"])
        // Migrated store keeps its exact counter semantics.
        let pressure = MacMemoryPressure()
        check("counters-zero", pressure.pressureEventsTotal == 0
            && pressure.warningCount == 0
            && pressure.criticalCount == 0
            && pressure.lastLevel == nil
            && !pressure.isRunning)
        return failures
    }
}
