import Foundation
import Observation

// MARK: - @Observable migration, macOS parameters (mirror cycle 615)
//
// Origin: Linkpoint-Apple PR #192 "Complete single-pass
// migration to @Observable" (merge 82939aea, head c1d36f9c,
// base a0cf949e, 31 files +189/-173): 17 iOS stores moved
// from Combine ObservableObject to Observation @Observable,
// @Published removed, non-UI internals @ObservationIgnored,
// .environmentObject -> .environment, @EnvironmentObject ->
// @Environment(Type.self), @StateObject -> @State,
// @ObservedObject -> plain/@Bindable.
//
// macOS translation — NOT a copy of the iOS shell. The mac
// shell has its OWN store inventory (audit at eb9bceee,
// local seed counts: ~96 ObservableObject classes, ~352
// @Published, ~219 wrapper sites; zero @Observable yet), so
// a single-pass sweep is not one bounded chunk here and is
// NOT claimed. This cycle migrates one app-level store
// end-to-end (MacMemoryPressure: @Observable +
// @ObservationIgnored internals + @State ownership in
// LinkpointApp, Combine import dropped) and pins the rules
// every following store must follow, in macOS parameters:
//
//   * Ownership: one app-level instance per store, owned by
//     @State in LinkpointApp and shared by every window —
//     a multi-window desktop app must never fork a store
//     per window. Auxiliary windows read the same instance
//     via .environment(store) / @Environment(Store.self).
//   * Menu bar: Commands read the key window's store via
//     @FocusedValue or the app-level instance; a menu item
//     bound to a store property needs @Bindable at the
//     binding site, never @ObservedObject.
//   * Non-UI internals (Task, Timer, DispatchSource,
//     UserDefaults, callbacks, caches, transport) are
//     @ObservationIgnored — they must not invalidate views.
//   * Deployment floor macOS 14.0 (project.pbxproj) makes
//     Observation available unconditionally; no Combine
//     fallback shim (the iOS WorldInput shim PR #192 deleted
//     is not recreated here).
//   * A store is migrated only together with ALL its
//     wrapper sites (@StateObject/@ObservedObject/
//     @EnvironmentObject/.environmentObject) in the same
//     commit — a half-migrated store does not compile.
//     Stores with many consumers migrate one per cycle.
//
// Defects in the origin not copied: PR #192's audit claim
// (zero wrappers) is iOS-only and is not restated for mac;
// no store is marked migrated on a source-string check —
// MacMemoryPressure's counters keep their exact semantics
// and its DispatchSource/callback become ignored internals.

/// How one mac store property is treated by Observation.
enum MacObservableProperty615: Equatable {
    /// UI state: tracked, invalidates reading views.
    case tracked
    /// Non-UI internal: @ObservationIgnored.
    case ignored
    /// Computed from tracked state: no storage, no wrapper.
    case derived
}

/// The wrapper a mac view site uses for a migrated store.
enum MacObservableWrapper615: Equatable {
    /// App-level owner in LinkpointApp (@State).
    case appState
    /// Shared instance injected per window scene.
    case environment
    /// Binding projection at the use site ($store.prop).
    case bindable
    /// Plain stored property, read-only observation.
    case plain
    /// Menu-bar command reading the key window's store.
    case focusedValue
}

enum MacObservablePolicy615 {
    /// Observation requires macOS 14; the project floor is
    /// 14.0, so migration is unconditional (no shim).
    static let minimumMacOSMajor = 14

    static func migrationAllowed(deploymentMajor: Int) -> Bool {
        deploymentMajor >= minimumMacOSMajor
    }

    /// Non-UI internals never invalidate views.
    static func treatment(isUIState: Bool, isComputed: Bool)
        -> MacObservableProperty615
    {
        if isComputed { return .derived }
        return isUIState ? .tracked : .ignored
    }

    /// Wrapper for a use site, in macOS parameters: the app
    /// owns, windows share, menus follow the key window.
    static func wrapper(
        isOwner: Bool, needsBinding: Bool,
        isMenuCommand: Bool, isInjected: Bool
    ) -> MacObservableWrapper615 {
        if isOwner { return .appState }
        if isMenuCommand { return .focusedValue }
        if needsBinding { return .bindable }
        if isInjected { return .environment }
        return .plain
    }

    /// A store may land only when every wrapper site moves
    /// in the same commit (half-migrated does not compile).
    static func mayLand(
        storeMigrated: Bool, wrapperSitesRemaining: Int,
        publishedRemaining: Int
    ) -> Bool {
        storeMigrated && wrapperSitesRemaining == 0
            && publishedRemaining == 0
    }

    /// Stores migrated so far on mac (honest inventory;
    /// the remaining ~95 ObservableObject stores are
    /// catch-up G-615-mac-1, one store per cycle).
    static let migratedStores = ["MacMemoryPressure"]
}
