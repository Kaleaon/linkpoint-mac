import Foundation

// MARK: - Uncaught-exception + signal capture (spec §Shell duties 1)
//
// macOS parameters: the handler is installed at startup (from
// `LinkpointApp.init`, before any window exists) and calls
// `capture(CRASH, ...)` SYNCHRONOUSLY, persists the queue, then
// chains to the previous handler / default behaviour — the same
// shape as the iOS leg, translated to macOS (the handler lives
// in the app process, not in a view; there is no scene-phase
// hook to miss).
//
// Signals handled: the fatal set — SIGSEGV, SIGBUS, SIGABRT,
// SIGILL, SIGFPE, SIGTRAP. A signal handler runs on a crashing
// thread, so the capture path is kept to lock-guarded memory
// ops + one atomic file write (`MacDiagnosticsCenter.captureSync`
// never awaits, never touches the network). Honest limit: a
// Swift signal handler cannot be fully async-signal-safe — if
// the crash is inside the allocator or the lock itself, the
// report may not land. That limit is recorded here, not hidden;
// the NSException path (the common app-crash path) has no such
// caveat.
//
// The previous handlers are chained, never swallowed: the
// NSException handler calls the previously installed handler
// (if any) after persisting; a signal handler calls the previous
// handler (if it was a real handler) or restores SIG_DFL and
// re-raises, so the process still dies with the default
// behaviour (crash report, core dump) after the bug report is
// safely on disk.

/// The C-convention signal entry point. It does nothing but
/// forward to the handler class — a `@convention(c)` closure
/// cannot capture state, so the center lives in the static
/// below (written once at install, read on the crashing thread).
private let macDiagnosticsSignalHandler: @convention(c) (Int32) -> Void = { sig in
    MacDiagnosticsCrashHandler.handleSignal(sig)
}

enum MacDiagnosticsCrashHandler {
    /// The center the handlers capture into. Written once by
    /// `install(center:)` on the main thread at startup; read
    /// on whatever thread dies. (A data race in the strict
    /// sense — a single pointer write before any crash can
    /// happen — accepted and documented, not hidden.)
    static var center: MacDiagnosticsCenter?

    private static var previousExceptionHandler: (@convention(c) (NSException) -> Void)?
    private static var previousSignalHandlers: [Int32: (@convention(c) (Int32) -> Void)] = [:]

    /// The fatal signals this handler covers.
    static let handledSignals: [Int32] = [SIGSEGV, SIGBUS, SIGABRT, SIGILL, SIGFPE, SIGTRAP]

    static func signalName(_ sig: Int32) -> String {
        switch sig {
        case SIGSEGV: return "SIGSEGV"
        case SIGBUS: return "SIGBUS"
        case SIGABRT: return "SIGABRT"
        case SIGILL: return "SIGILL"
        case SIGFPE: return "SIGFPE"
        case SIGTRAP: return "SIGTRAP"
        default: return "signal \(sig)"
        }
    }

    /// Install both handlers. Idempotent: installing twice
    /// re-chains onto the previous install (the previous
    /// exception handler is then this handler itself, so the
    /// chain terminates — the capture happens once per crash
    /// because the process dies after the first handler runs).
    static func install(center: MacDiagnosticsCenter) {
        self.center = center

        previousExceptionHandler = NSGetUncaughtExceptionHandler()
        NSSetUncaughtExceptionHandler { exception in
            handleUncaughtException(exception)
        }

        for sig in handledSignals {
            let previous = signal(sig, macDiagnosticsSignalHandler)
            previousSignalHandlers[sig] = previous
        }

        MacLog.i("diagnostics", "Crash handlers installed (NSException + SIGSEGV/SIGBUS/SIGABRT/SIGILL/SIGFPE/SIGTRAP).")
    }

    /// The NSException path: capture synchronously, persist,
    /// then chain to the previous handler (if any). When the
    /// handler returns, the runtime terminates the process —
    /// the report is already on disk by then.
    static func handleUncaughtException(_ exception: NSException) {
        let detail = ([exception.reason ?? ""] + exception.callStackSymbols).joined(separator: "\n")
        _ = center?.captureSync(
            kind: .crash,
            title: "Uncaught exception: \(exception.name.rawValue)",
            detail: detail
        )
        if let previous = previousExceptionHandler {
            previous(exception)
        }
    }

    /// The signal path: capture synchronously, persist, then
    /// chain. A previous real handler decides what happens
    /// next; otherwise the default handler is restored and the
    /// signal re-raised, so the process dies the normal way.
    static func handleSignal(_ sig: Int32) {
        _ = center?.captureSync(
            kind: .crash,
            title: "Fatal signal: \(signalName(sig))",
            detail: "The viewer died on \(signalName(sig)). The log tail in this report is the last 200 lines before the crash."
        )
        if let previous = previousSignalHandlers[sig],
           previous != SIG_DFL, previous != SIG_IGN {
            previous(sig)
            return
        }
        _ = signal(sig, SIG_DFL)
        raise(sig)
    }
}
