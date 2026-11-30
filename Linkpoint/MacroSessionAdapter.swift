import Foundation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides LinkpointBaseLoginService.swift
// and AnimeshSessionAdapter.swift) that touches the generated
// framework for macros. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols named in
// docs/MACRO-MACOS.md — it has NOT been compiled against a built
// framework (no Xcode on this VM; base Apple targets UNVERIFIED),
// and no live `ViewerSession` exists in the shell yet (cycle 1),
// so no live session exists to construct this adapter with. The
// adapter takes the session as an init parameter on purpose: it
// cannot be used before a session exists, and it never opens a UDP
// circuit or a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm) and correct, in this
// file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `ViewerSession.macros` — public `val macros: MacroEngine`
//     (ViewerSession.kt:249); `MacroEngine.registeredCallbacks` —
//     Kotlin `List<MacroCallback>` → NSArray; `MacroCallback.kind`
//     (`MacroCallbackKind` enum — Swift cases `.chat` / `.im`),
//     `.fromId` (`Uuid?` → optional, `description` for display),
//     `.command` (`MacroCommand` sealed interface), `.source`
//     (`MacroSource` enum);
//   * `session.updateMacroSettings(settings:)` (ViewerSession.kt:
//     4612) and `LinkpointBase.MacroSettings(automationScriptName:
//     commandPrefix:acceptLslCommands:lslCommandPrefix:
//     maxStepsPerRun:)` — Kotlin data class, Int field → Int32;
//   * `session.runMacro(text:source:)` (ViewerSession.kt:4629) and
//     `session.runMacroCommand(line:source:)` (ViewerSession.kt:
//     4639) — Kotlin `suspend fun` returning `MacroRunResult`;
//     confirm the completion-handler shape spelled here (the login
//     service's `withCheckedThrowingContinuation` pattern is the
//     model) and that a thrown Kotlin exception crosses as NSError;
//   * `MacroRunResult` — `outcome` (`MacroOutcome` enum — Swift
//     cases `.completed` / `.stopped` / `.failed`), `stepsUsed`
//     (Kotlin Int → Int32), `log` (Kotlin `List<String>` → NSArray
//     of NSString), `error` (`MacroError?` → optional);
//   * `MacroError` — a Kotlin SEALED INTERFACE, not an enum: its
//     five cases (`ParseError(line:message:)`,
//     `UnknownCommand(line:command:)`, `BudgetExceeded` object,
//     `Denied(action:reason:)`, `ActionFailed(action:cause:)`)
//     export as separate classes, and the generated subclass names
//     are the one thing this file cannot guess. Until the header is
//     read, errors are rendered with the core's own `toString`
//     (`String(describing:)` — e.g. `ParseError(line=3, message=...)`,
//     which already carries the line number); replace that with a
//     typed switch over the five subclasses once the header names
//     them. Do NOT re-implement the error taxonomy in Swift: the
//     core owns it.
//   * `MacroSource` enum cases (Swift `.localFile` / `.console` /
//     `.chatLine` / `.uiCallback` / `.lsl` / `.dbus` — Kotlin
//     default arguments do NOT cross into Swift, so the source is
//     always passed explicitly here);
//   * `MacroCommand` — the callback's command is rendered with the
//     core's `toString` for display only; the shell never parses
//     it, never re-implements the DSL, and never executes a command
//     outside the core.
// Do NOT work around a mismatch by re-implementing the parser, the
// engine, the budget, or the enforcement gate in Swift: shared
// behaviour travels via linkpoint-base, always. The shell hands the
// core TEXT and reads back the RESULT.

import LinkpointBase

// MARK: - Plain-Swift values (the console consumes these, never Kotlin types)

/// The outcome of one macro run, as the console shows it. Mirrors
/// base `MacroOutcome` (MacroDsl.kt): COMPLETED / STOPPED / FAILED.
enum MacMacroOutcome: Equatable {
    case completed
    case stopped
    case failed
}

/// One macro run's result, in plain Swift. Mirrors base
/// `MacroRunResult` (MacroDsl.kt): outcome, steps spent, the run
/// log (`print` lines + engine diagnostics, in run order), and the
/// first error, if any — rendered as text (see the FIRST XCODE
/// BUILD banner: the typed `MacroError` switch waits on the
/// generated header).
struct MacMacroRunResult: Equatable {
    let outcome: MacMacroOutcome
    let stepsUsed: Int
    let log: [String]
    /// Nil when the run had no error. The text already carries the
    /// core's line number where one exists (`ParseError(line=3,
    /// ...)` / `UnknownCommand(line=3, ...)`).
    let errorDescription: String?
}

/// One registered `on ...` callback, as the console's status list
/// shows it. Mirrors base `MacroCallback` (MacroDsl.kt): the kind
/// of inbound traffic it listens to, the optional `from` filter,
/// the command it runs, and the trust of the script that
/// registered it. The command is the core's own `toString` —
///
/// display only; the shell never parses or executes it itself.
struct MacMacroCallback: Equatable, Identifiable {
    var id: String { "\(kind)-\(fromId ?? "any")-\(commandDescription)-\(source)" }
    let kind: MacMacroCallbackKind
    /// The `from` filter's avatar id, or nil (any sender).
    let fromId: String?
    /// The command, as the core describes it (e.g. `Say(text=...,
    /// chatType=1)`).
    let commandDescription: String
    /// The trust of the registering script (`CONSOLE`, `LOCAL_FILE`,
    /// ...).
    let source: String
}

/// Which inbound traffic a callback listens to (v1: chat and IM
/// only). Mirrors base `MacroCallbackKind` (MacroDsl.kt).
enum MacMacroCallbackKind: Equatable {
    case chat
    case im
}

/// The adapter's own failures — the core never throws out of
/// `runMacro` / `runMacroCommand` except on a cancelled scope
/// (ViewerSession.kt:4622), so a nil result here means the bridging
/// itself failed, not the macro.
enum MacroAdapterError: Error, LocalizedError {
    case bridgingFailure(String)

    var errorDescription: String? {
        switch self {
        case .bridgingFailure(let detail):
            return "The macro call came back without a result (\(detail))."
        }
    }
}

// MARK: - The adapter

/// The macro half of the base session, behind a class the macro
/// console drives once a session is connected. Constructed with
/// the live `ViewerSession` — never before one exists.
///
/// Threading: the core runs macros on the session's own coroutine
/// scope (the `wait` suspension, the step budget, and the
/// enforcement gate are all the core's); this adapter adds no
/// thread of its own, and the shell never runs a macro on a
/// background thread — there are no background threads in U-59
/// (design §14: "no background threads" is a stated honest limit).
final class LinkpointBaseMacroAdapter {
    private let session: LinkpointBase.ViewerSession

    init(session: LinkpointBase.ViewerSession) {
        self.session = session
    }

    // MARK: Settings

    /// Push the shell's settings into the core
    /// (`ViewerSession.updateMacroSettings`). The shell persists
    /// them (`MacroSettingsStore`); the core owns the shape and the
    /// defaults. Call on connect and after every Settings-window
    /// change while connected. Settings are per-account and survive
    /// disconnect — the core never clears them.
    func applySettings(_ settings: MacMacroSettings) {
        session.updateMacroSettings(settings: LinkpointBase.MacroSettings(
            automationScriptName: settings.automationScriptName,
            commandPrefix: settings.commandPrefix,
            acceptLslCommands: settings.acceptLslCommands,
            lslCommandPrefix: settings.lslCommandPrefix,
            maxStepsPerRun: Int32(settings.maxStepsPerRun)))
    }

    // MARK: Running macros

    /// Run macro [text] to completion from [source]
    /// (`ViewerSession.runMacro`, MacroEngine.executeText). Parse
    /// errors, budget exhaustion, denials, and action failures all
    /// come back in the result — nothing throws out of here except
    /// a cancelled scope (or a bridging failure, as
    /// `MacroAdapterError`).
    ///
    /// The console calls this with `.localFile` for the automation
    /// script (the file's text, after saving) and `.console` for a
    /// pasted multi-line script. The chat bar will call
    /// `runCommand` with `.chatLine` when it lands.
    func runScript(_ text: String, source: LinkpointBase.MacroSource) async throws -> MacMacroRunResult {
        let result: LinkpointBase.MacroRunResult = try await withCheckedThrowingContinuation { continuation in
            session.runMacro(text: text, source: source) { runResult, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let runResult {
                    continuation.resume(returning: runResult)
                } else {
                    continuation.resume(throwing: MacroAdapterError.bridgingFailure("runMacro returned neither a result nor an error"))
                }
            }
        }
        return MacMacroRunResult(result)
    }

    /// Run one `/lua ...` line from [source]
    /// (`ViewerSession.runMacroCommand`): the configured command
    /// prefix is stripped when present; the rest is one command or
    /// one `on` registration. LSL lines are refused while the
    /// channel is OFF (D59.3) — the refusal arrives as a `Denied`
    /// error in the result, never as a throw.
    ///
    /// The console calls this with `.console` for its one-line
    /// field (the user may type the `/lua` prefix or a bare
    /// command — the core strips the prefix when present). The
    /// chat bar will call it with `.chatLine` when it lands; an
    /// in-world object goes through `.lsl` via the session's LSL
    /// path, never through this adapter.
    func runCommand(_ line: String, source: LinkpointBase.MacroSource) async throws -> MacMacroRunResult {
        let result: LinkpointBase.MacroRunResult = try await withCheckedThrowingContinuation { continuation in
            session.runMacroCommand(line: line, source: source) { runResult, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let runResult {
                    continuation.resume(returning: runResult)
                } else {
                    continuation.resume(throwing: MacroAdapterError.bridgingFailure("runMacroCommand returned neither a result nor an error"))
                }
            }
        }
        return MacMacroRunResult(result)
    }

    // MARK: Callback status

    /// The callbacks registered by `on ...` lines, in registration
    /// order (`MacroEngine.registeredCallbacks`). The console reads
    /// this after every run and when it opens: it is the only
    /// honest answer to "what is listening right now". Callbacks
    /// live until logout — the core clears them on connect
    /// (`macros.clear()`), so a fresh login starts with none.
    ///
    /// FIRST XCODE BUILD: confirm the `List<MacroCallback>` /
    /// NSArray bridging and the `MacroCallback` field spellings
    /// spelled here (see the banner).
    func registeredCallbacks() -> [MacMacroCallback] {
        guard let raw = session.macros.registeredCallbacks as? NSArray else {
            return []
        }
        return raw.compactMap { item in
            guard let callback = item as? LinkpointBase.MacroCallback else {
                return nil
            }
            let kind: MacMacroCallbackKind
            switch callback.kind {
            case .chat: kind = .chat
            case .im: kind = .im
            @unknown default: return nil
            }
            return MacMacroCallback(
                kind: kind,
                fromId: callback.fromId?.description,
                commandDescription: String(describing: callback.command),
                source: String(describing: callback.source))
        }
    }
}

// MARK: - Private mapping

private extension MacMacroRunResult {
    /// Maps the core's result onto the plain-Swift shape. The
    /// error is the core's own `toString` until the generated
    /// header names the `MacroError` subclasses (see the banner) —
    /// it already carries the line number for parse errors.
    init(_ core: LinkpointBase.MacroRunResult) {
        let outcome: MacMacroOutcome
        switch core.outcome {
        case .completed: outcome = .completed
        case .stopped: outcome = .stopped
        case .failed: outcome = .failed
        @unknown default: outcome = .failed
        }
        self.init(
            outcome: outcome,
            stepsUsed: Int(core.stepsUsed),
            log: (core.log as? [String]) ?? [],
            errorDescription: core.error.map { String(describing: $0) })
    }
}
