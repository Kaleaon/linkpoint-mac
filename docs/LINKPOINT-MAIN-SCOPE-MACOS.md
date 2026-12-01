# linkpointMainScope() adoption — macOS

Mirror cycle 42, 2026-12-01. Target: base `linkpointMainScope()`
shell helper, landed in linkpoint-base remote main `f251ca87`
(16:48 CST, one file `src/commonMain/kotlin/app/linkpoint/core/
ShellScope.kt`).

## What the helper is

```kotlin
package app.linkpoint.core

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.MainScope

/**
 * The session scope for shells that cannot construct one themselves.
 *
 * The Apple shell (Swift) has no way to build a [CoroutineScope]:
 * kotlinx.coroutines' `MainScope()` factory is not re-exported
 * through this framework's generated header (only types the core's
 * own public API references are), so the core hands shells a scope
 * here. Android/Windows shells running Kotlin call `MainScope()`
 * directly and do not need this.
 */
fun linkpointMainScope(): CoroutineScope = MainScope()
```

(KDoc quoted verbatim from the landed file, read from the remote
via the GitHub API — the local base-seed is behind the remote
(`9ab9dd4` vs `f251ca87`) and does not have the file on disk.)

## Why macOS needs it

macOS is a PRIMARY consumer of this helper — it exists because
Swift cannot build a `CoroutineScope`. Before this cycle the macOS
shell had no `ViewerSession` at all: the FIRST XCODE BUILD banners
in `LinkpointBaseLoginService.swift` and `CoreLoginService.swift`
pinned the CoroutineScope + circuit-factory spellings as the open
question blocking session construction. This cycle answers the
scope half: the construction site is `Linkpoint/MacViewerSession.
swift`, and it calls `linkpointMainScope()` once per session.

## Call site

`MacViewerSession.init(http:)` — the ONLY place that calls the
helper, and the ONLY place that constructs a `ViewerSession`:

```swift
let scope = LinkpointBase.ShellScopeKt.linkpointMainScope()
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
```

The constructor is base `ViewerSession.kt:97-105` (remote
`f251ca87`):

```kotlin
class ViewerSession(
    private val http: Http,
    private val scope: CoroutineScope,
    private val circuitFactory: (CoroutineScope, String, Int) -> Circuit
        = { s, h, p -> Circuit.to(s, h, p) },
    private val clock: () -> Long = { Clock.System.now().toEpochMilliseconds() },
    private val handshakeTimeoutMs: Long = 30_000,
    private val silenceTimeoutMs: Long = 60_000,
    private val watchdogIntervalMs: Long = 5_000,
)
```

Kotlin default arguments do NOT cross into Swift, so all seven
parameters are passed explicitly. The circuit factory, clock, and
three timeouts are the core's own defaults re-expressed — not new
choices, not tuned: the factory is `Circuit.to` (companion,
`net/Circuit.kt:162`), the clock is wall-clock milliseconds, the
timeouts are 30 s / 60 s / 5 s exactly as the core declares them.

### Who calls the construction site

`LinkpointBaseLoginService.attachSession()` — called once from
`LoginViewModel.loginSucceeded`, right after the login succeeds.
The service retains the `Http` its successful `login()` built
(`loginHttp`, set only on success) and hands it to the owner: one
transport for login + session, the Android pattern
(`ViewerHost.kt:46`: `ViewerSession(http, scope)` on one shared
`UrlConnectionHttp`). `attachSession()` is idempotent within one
login — a second call returns the owner already built, never a
second scope. It returns nil when no login has succeeded through
that service instance.

## Scope lifecycle

Grounded in base `ViewerSession.kt` (remote `f251ca87`), read —
not assumed:

| Moment | What happens |
|---|---|
| Session construction | One fresh scope from one `linkpointMainScope()` call. |
| Session life | The core launches everything session-shaped in that scope: the agent-update loop, the watchdog, the circuit jobs, the caps job (`ViewerSession.kt:760-761`, `:1021-1023`, `:1068`). |
| `logout()` | `MacViewerSession.logout()` awaits `session.logout()` (UDP LogoutRequest, 5 s grace, teardown — `ViewerSession.kt:5087-5121`), then cancels the scope. Base `teardown()` cancels the session's *jobs* and closes the circuit, but it never cancels the scope — the scope belongs to the caller, and this cancel is what retires it. |
| `disconnect()` (no goodbye) | `MacViewerSession.disconnect()` cancels the scope directly — the window was closed, the app is quitting, or the circuit is already dead. `teardown()` never ran here, so the scope cancel is what stops the session's coroutines. |
| After either | `isTornDown` is set; `logout()` / `disconnect()` are no-ops on a second call; the owner must never be handed to an adapter or asked to connect. |

Driven from the existing teardown path: `LoginViewModel.logOut()`
→ `LinkpointBaseLoginService.disconnect()` → (owner attached) a
`Task` awaiting `owner.logout()`, off the main actor so the login
screen returns at once; the Task retains the owner until the
logout completes. On quit the Task is best-effort (the grid times
the session out on silence) — the shell never blocks the UI, or
the quit, on a goodbye. When no owner was attached, `disconnect()`
stays local-only and claims no grid-side logout.

### A logged-out session is never reused

This follows from the lifecycle: a cancelled scope cannot be
un-cancelled, and the session's jobs all ran in that scope. A
second login constructs a new `MacViewerSession` with a fresh
scope — `attachSession()` is called on every successful login,
and `disconnect()` drops the owner. (The alternative — one scope
for the service's lifetime, session reused across logins, scope
never cancelled — is what Android effectively does with its
never-cancelled app scope. It was not taken: the cycle-42 brief
directs fresh-scope-per-session, and it is the shape that
isolates windows — see below.)

## Per-window, not app-wide — the macOS decision

**Each `ViewerSession` gets its own scope from its own
`linkpointMainScope()` call. Scopes are never shared across
windows, and never shared with anything else.**

macOS is multi-window: File > New Window opens a second login
window, and a second session window waits on the session cycle
(`LinkpointApp.swift`). A shared app-wide scope would couple the
windows — one window's logout would cancel the other's circuit
jobs, agent-update loop, and watchdog, all launched in the
session scope. Android shares one app scope only because Android
has exactly one session per process (`ViewerHost` is
application-scoped, one `ViewerSession`). The macOS shell has one
`LoginViewModel` at the app level today, but the New Window path
is the stated direction, so the per-session shape is built now,
not retrofitted after a second window exists.

The session's fetchers (textures, meshes, materials, sounds)
will take this scope when the world view lands (M3); until then
the owner holds the scope and nothing else launches in it.

## Unconfirmed interop pins (TODO first-Xcode-build)

No spelling below is invented — each is the standard
Kotlin/Native Obj-C export shape, recorded UNCONFIRMED until the
generated header (`LinkpointBase.framework/Headers/
LinkpointBase-Swift.h`) is read on a real Xcode build. The module
name itself is the first pin: Kotlin/Native derives it from the
base project name `linkpoint-base`, so it may arrive as
`LinkpointBase` or `linkpoint_base`.

| Pin | Expected spelling | Grounding |
|---|---|---|
| T-MSC-1 | `ShellScopeKt.linkpointMainScope()` | File facade for `ShellScope.kt`, by analogy with `HttpKt.createHttp()` already used in `LinkpointBaseLoginService.swift` |
| T-MSC-2 | `LinkpointBase.CoroutineScope` (protocol) | The interface the helper returns; `MainScope()` itself is not re-exported, so never call it from Swift |
| T-MSC-3 | `ViewerSession(http:scope:circuitFactory:clock:handshakeTimeoutMs:silenceTimeoutMs:watchdogIntervalMs:)` | Obj-C `initWithHttp:scope:...` for the primary constructor, `ViewerSession.kt:97-105` |
| T-MSC-4 | `Circuit.companion.to(scope:host:port:)` | Companion `fun to(scope, host, port, ...)` (`Circuit.kt:162`); `.companion` is the in-repo precedent (iOS session 396: `Messages.GrabSurfaceInfo.companion.ZERO`) |
| T-MSC-5 | `scope.cancel()` | kotlinx.coroutines' `CoroutineScope.cancel()` extension |
| T-MSC-6 | `LinkpointBase.Http` (stored type) | The interface `HttpKt.createHttp()` returns |
| T-MSC-7 | `await session.logout()` | Kotlin `suspend fun logout()` → Swift `async` (`ViewerSession.kt:5087`) |

**If a pin fails:** fix it in `MacViewerSession.swift` only (and
this doc), never by working around it — no Swift-built scope, no
shared scope, no Swift re-implementation of teardown. If
T-MSC-5 fails (the `cancel()` extension is not exported), the
honest fix is a one-line core helper in the `linkpointMainScope()`
precedent (e.g. a `cancelScope(scope)` top-level fun) — a base
follow-up for the base sessions, recorded as open item O-MSC-1
below. The same applies to T-MSC-1: if the facade name differs,
the fix is here + this doc.

## What this cycle does NOT do

- `ViewerSession.connect(result:)` is NOT wired — that is the
  session cycle's work (it needs the generated header to confirm
  the spellings pinned above). The session this cycle builds sits
  in `DISCONNECTED`, which is its honest state.
- No UDP circuit is opened by this cycle's code: the circuit
  factory closure is passed, never invoked, until `connect()` runs.
- No live login leg: no grid call exists in this chunk (the scope
  is shell-local; the login itself is unchanged).

## Verification (this cycle)

- Proper Swift scanner (strings with interpolation + comments
  handled): all Swift files brace/paren/bracket balanced — see
  `docs/MIRROR-CYCLE-42.md`.
- pbxproj structural check: `MacViewerSession.swift` in the
  Sources phase + Linkpoint group, ids unique, Sources count ==
  Swift files on disk.
- Vectors: `hidden_files/cycle42-macos-main-scope-vectors.py`
  (Apple goal) — 20/20 (see the cycle record).
- Local OpenSim answers on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening); no login attempted — no new grid call exists.
- No Xcode/swiftc on this VM — Apple proof pending, as always.

## Open items

- **O-MSC-1** — `scope.cancel()` export (T-MSC-5): if the
  `cancel()` extension does not cross the header, the core needs
  a one-line cancel helper (base follow-up, same class as
  `linkpointMainScope()`). First-Xcode-build check.
- **O-MSC-2** — `connect(result:)` needs the base `LoginResult`:
  `ViewerSession.connect` takes the full `LoginResult` (agent id,
  session id, circuit code, seed capability, …). The shell maps
  it to `SessionInfo` and discards it — `SessionInfo` keeps only
  `seedCapabilityPresent` (a Bool), not the capability URL, and no
  circuit code at all. The session cycle must decide: retain the
  `LoginResult` in the service, or extend `SessionInfo`. Until it
  does, the constructed session cannot connect.
- **O-MSC-3** — `Http` reuse across login + session (T-MSC-6):
  this cycle reuses the login's `Http` for the session (the
  Android one-http pattern). First-Xcode-build check: confirm the
  Apple `Http` actual tolerates reuse, or that a second
  `createHttp()` is needed for the session.
- **O-MSC-4** — First Xcode build: build base macosArm64/macosX64
  frameworks into `Frameworks/`, confirm the module name + all
  seven pins, link + compile, Simulator/device login.
- **O-MSC-5** — Second-window session: when the session cycle
  opens the second session window, each window needs its own
  `LoginViewModel` + owner — the per-session scope shape built
  here assumes it; the wiring is that cycle's work.

## Related

- Base: `ShellScope.kt` @ `f251ca87` (one file, +14 lines).
- iOS adopts the same helper in its own repo/parameters
  (cycle-42 iOS leg) — this doc is the macOS translation, not a
  copy: multi-window scope isolation, menu-bar app lifecycle,
  keyboard-first teardown path (`disconnect()` from ⌘⇧L / the
  Account menu).
- Prior banner: `LinkpointBaseLoginService.swift:118-119`
  (cycle-1 FIRST XCODE BUILD pin) and `CoreLoginService.swift:
  49/55` — both updated to this adoption by this cycle.
