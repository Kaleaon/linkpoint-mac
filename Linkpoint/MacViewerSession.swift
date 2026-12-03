import Foundation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place that constructs a `ViewerSession` — the
// construction site for the `linkpointMainScope()` adoption (mirror
// cycle 42). It is written against the standard Kotlin/Native Obj-C
// export shapes for the base symbols named in
// docs/LINKPOINT-MAIN-SCOPE-MACOS.md — it has NOT been compiled
// against a built framework (no Xcode on this VM; base Apple targets
// UNVERIFIED), and `ViewerSession.connect` is not wired yet (the
// session cycle's work), so the session this file builds starts in
// `DISCONNECTED` and waits for that cycle.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm: Kotlin/Native derives it
// from the base project name `linkpoint-base`, so it may arrive as
// `LinkpointBase` or `linkpoint_base`) and correct, in this file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `ShellScopeKt.linkpointMainScope()` — top-level
//     `fun linkpointMainScope(): CoroutineScope` in
//     core/ShellScope.kt (package app.linkpoint.core), landed in
//     base remote f251ca87. The `ShellScopeKt` file-facade shape is
//     the analogy with `HttpKt.createHttp()`, already used in
//     LinkpointBaseLoginService.swift — it is still UNCONFIRMED
//     until the header is read. If the facade name differs, fix it
//     here and in docs/LINKPOINT-MAIN-SCOPE-MACOS.md, nowhere else.
//   * `LinkpointBase.CoroutineScope` — the protocol type the helper
//     returns. `MainScope()` itself is NOT re-exported through the
//     framework header (that is why the helper exists at all), so
//     never call it from Swift.
//   * `ViewerSession(http:scope:circuitFactory:clock:
//     handshakeTimeoutMs:silenceTimeoutMs:watchdogIntervalMs:)` —
//     Kotlin `class ViewerSession` in core/ViewerSession.kt:97-105
//     (base f251ca87). Kotlin default arguments do NOT cross into
//     Swift, so all seven parameters are passed explicitly here —
//     the circuit factory, clock, and three timeouts are the core's
//     defaults re-expressed, not new choices (see the doc).
//   * `Circuit.companion.to(scope:host:port:)` — companion
//     `fun to(scope, host, port, ...)` in net/Circuit.kt:162. The
//     `.companion` shape is the in-repo precedent (iOS session 396:
//     `Messages.GrabSurfaceInfo.companion.ZERO`).
//   * `scope.cancel()` — kotlinx.coroutines'
//     `CoroutineScope.cancel()` extension. If it is not exported
//     through the header, the fix is a one-line core helper (the
//     `linkpointMainScope()` precedent — a base follow-up, recorded
//     in docs/LINKPOINT-MAIN-SCOPE-MACOS.md), never a Swift
//     re-implementation of scope teardown.
//   * `session.logout()` — Kotlin `suspend fun logout()` in
//     core/ViewerSession.kt:5087 (UDP LogoutRequest, 5 s grace,
//     teardown); called here as Swift `await`.
// Do NOT work around a mismatch by constructing a CoroutineScope in
// Swift, by sharing one scope across sessions, or by re-implementing
// session teardown in Swift: shared behaviour travels via
// linkpoint-base, always.

import LinkpointBase

// MARK: - The session owner (one scope per session, per window)

/// Owns one live base `ViewerSession` and the `CoroutineScope` it
/// runs on. One `MacViewerSession` per login, per window — never
/// shared, never reused after logout.
///
/// Scope lifecycle (base ViewerSession.kt, remote f251ca87 — read,
/// not assumed):
///   * Created here, at session construction, from exactly one
///     `linkpointMainScope()` call. Swift cannot build a
///     CoroutineScope, so the core hands shells one (ShellScope.kt).
///   * The core launches everything session-shaped in that scope —
///     the agent-update loop, the watchdog, the circuit jobs, the
///     caps job (ViewerSession.kt:760-761, :1021-1023, :1068).
///   * `logout()` (the grid-side goodbye) does NOT cancel the scope:
///     base `teardown()` cancels the session's *jobs* and closes the
///     circuit, but the scope itself belongs to the caller. So this
///     owner cancels it after `logout()` returns.
///   * `disconnect()` cancels the scope WITHOUT a grid-side logout —
///     the window was closed, the app is quitting, or the circuit
///     is already dead and there is nothing to say goodbye to.
///   * A logged-out session is never reused: a cancelled scope
///     cannot be un-cancelled, so a second login constructs a new
///     `MacViewerSession` with a fresh scope (the service's
///     `attachSession()` does this; `LoginViewModel.logIn` drives it).
///
/// Per-window, not app-wide (macOS parameters — the DIFFERENT
/// PARAMETERS RULE): macOS is multi-window — File > New Window opens
/// a second login window, and a second session window waits on the
/// session cycle (LinkpointApp.swift). A shared app-wide scope would
/// couple the windows: one window's logout would cancel the other's
/// circuit jobs, update loop, and watchdog. Android shares one app
/// scope only because Android has exactly one session per process
/// (ViewerHost is application-scoped, one ViewerSession). Each
/// macOS `ViewerSession` gets its own scope from its own
/// `linkpointMainScope()` call.
///
/// The `Http` comes from the login that produced this session — the
/// service retains the `Http` its successful `login()` built and
/// hands it here, the Android pattern (ViewerHost.kt:46:
/// `ViewerSession(http, scope)` on one shared `UrlConnectionHttp`).
/// The session's fetchers will take this scope when the world view
/// lands (M3); until then this owner holds the scope and nothing
/// else launches in it.
final class MacViewerSession {

    /// The live base session. `connect(result:)` is the session
    /// cycle's work — it needs the base `LoginResult`, which the
    /// shell does not retain yet (see docs/LINKPOINT-MAIN-SCOPE-
    /// MACOS.md, open item O-MSC-2). Until then this session sits
    /// in `DISCONNECTED`, which is its honest state.
    let session: LinkpointBase.ViewerSession

    /// The water-prim render-plan cache for this session (cycle
    /// 85): plans are computed per marked prim and dropped on
    /// logout/disconnect — `logout()` and `disconnect()` both
    /// call `clear()`, so no plan survives into the next session.
    let waterPrimAdapter = MacWaterPrimSessionAdapter()

    /// The scope this session runs on — created by the single
    /// `linkpointMainScope()` call in `init`, cancelled exactly
    /// once, by `logout()` or `disconnect()`.
    private let scope: LinkpointBase.CoroutineScope

    /// True once `logout()` or `disconnect()` has cancelled the
    /// scope. A cancelled owner must never be handed to an adapter
    /// or asked to connect — the session cycle checks this.
    private(set) var isTornDown = false

    /// Construct the session: one fresh scope from the core, one
    /// `ViewerSession` on it. The circuit factory, clock, and
    /// timeouts are the core's own defaults re-expressed because
    /// Kotlin defaults do not cross into Swift (ViewerSession.kt:
    /// 97-105 — circuitFactory `{ s, h, p -> Circuit.to(s, h, p) }`,
    /// clock wall-clock milliseconds, handshake 30 s, silence 60 s,
    /// watchdog 5 s).
    init(http: LinkpointBase.Http) {
        let scope = LinkpointBase.ShellScopeKt.linkpointMainScope()
        self.scope = scope
        self.session = LinkpointBase.ViewerSession(
            http: http,
            scope: scope,
            circuitFactory: { scope, host, port in
                LinkpointBase.Circuit.companion.to(scope: scope, host: host, port: port)
            },
            clock: { Int64(Date().timeIntervalSince1970 * 1000) },
            handshakeTimeoutMs: 30_000,
            silenceTimeoutMs: 60_000,
            watchdogIntervalMs: 5_000)
    }

    /// Log out grid-side, then cancel the scope. `logout()` sends
    /// the UDP LogoutRequest and waits up to 5 s for the ack, then
    /// tears the session down (ViewerSession.kt:5087-5121) — it
    /// never claims a logout it did not perform. The scope cancel
    /// after it is what actually stops the session's coroutines:
    /// `teardown()` cancels the jobs, this cancel retires the scope
    /// itself. Safe to call twice — the second call is a no-op.
    func logout() async {
        guard !isTornDown else { return }
        isTornDown = true
        await session.logout()
        scope.cancel()
        waterPrimAdapter.clear()
    }

    /// Cancel the scope WITHOUT a grid-side logout: the window was
    /// closed, the app is quitting, or the circuit is already dead.
    /// `teardown()` never ran here (no `logout()` call), so the
    /// scope cancel is what stops the session's coroutines — the
    /// circuit socket is closed by the scope's cancellation
    /// propagating into the circuit jobs. Safe to call twice, and
    /// safe after `logout()` — the second call is a no-op.
    func disconnect() {
        guard !isTornDown else { return }
        isTornDown = true
        scope.cancel()
        waterPrimAdapter.clear()
    }
}
