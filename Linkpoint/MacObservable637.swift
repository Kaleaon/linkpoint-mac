import Foundation
import Observation

// MARK: - @Observable follow-through, batch 19 (mirror cycle 637)
//
// Queued mac parity: remaining ObservableObject stores
// (~25 after c636 batch 18). This batch migrates four
// stores end to end:
//
//   MacLanguageAdapter
//   MacRecordingConsentAdapter
//   MacDisplayPowerMonitor
//   MacAutoBugReporter
//
// Single-owner discipline: LinkpointApp owns the two
// adapters and the bug reporter with @State instead of
// @StateObject (code search: no other construction site);
// the display/power monitor is owned by the Graphics
// Settings sections view, likewise @State. Wrapper sites
// become plain properties (Language / Recording Consent /
// Diagnostics Settings panes, crash popup); the reporter
// moves from .environmentObject/@EnvironmentObject to
// .environment/@Environment(MacAutoBugReporter.self) for
// the login window. No $ binding to any of the four exists.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// push handlers, login tokens, the monitor's flag/started/
// observer, and the reporter's center/lock/breadcrumb and
// material-record rings/context provider — no view reads
// those. Tracked: every formerly @Published property, plus
// the reporter's reports/pendingCrashPrompt tables, which
// the login window and app scene derive counts and the
// crash sheet from.
//
// Defects fixed, not copied: (1) the reporter's `reports`
// was `private` yet LoginView read `bugReporter.reports` —
// a latent compile defect; it is now tracked `private(set)`,
// fixing access and invalidation in one move (the version
// clock stays for the locked-storage readers). (2) Equal-
// value push/refresh assignments in the adapters and the
// display monitor invalidated readers on every call — now
// equality-suppressed (every value type is Equatable).
//
// Isolation kept even: the monitor stays @MainActor; the
// adapters and reporter keep their caller-owns-the-thread
// contract (crash capture must never wait on main).
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, menu-bar Settings panes
// (⌘,), login-window environment, mouse + keyboard.
// Sandbox and entitlements unchanged. UNVERIFIED-ON-APPLE
// (no Xcode on this VM).

enum MacObservablePolicy637 {
    static let batchStores = [
        "MacLanguageAdapter",
        "MacRecordingConsentAdapter",
        "MacDisplayPowerMonitor",
        "MacAutoBugReporter",
    ]

    /// c615 audit basis (~96); 71 migrated through c636.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 71

    static var migratedAfterBatch: Int {
        migratedBeforeBatch + batchStores.count
    }

    static var remainingApprox: Int {
        auditTotalApprox - migratedAfterBatch
    }

    /// Assigning an equal tracked value still invalidates
    /// readers, so equal assignments are suppressed.
    static func maySuppressAssignment(
        newEqualsCurrent: Bool
    ) -> Bool {
        newEqualsCurrent
    }

    /// A property may be @ObservationIgnored only when no
    /// view reads it (ignored-but-UI-read = stale pane).
    static func mayIgnore(isReadByView: Bool) -> Bool {
        !isReadByView
    }
}
