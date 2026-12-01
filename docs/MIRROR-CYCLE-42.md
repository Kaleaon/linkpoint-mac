# Mirror cycle 42 — macOS leg (linkpointMainScope() adoption)

Date: 2026-12-01 ~17:37–17:55 CST. Target: base
`linkpointMainScope()` shell helper — LANDED in linkpoint-base
remote main `f251ca87` (16:48 CST, one file
`src/commonMain/kotlin/app/linkpoint/core/ShellScope.kt`):
`fun linkpointMainScope(): CoroutineScope = MainScope()`.
Recorded here (not in the shared Apple STATE.md) to avoid an
append race with the iOS leg.

## Lock

Shared Apple STATE.md read first. Session 396 (started 16:02
CST) is COMPLETE (~17:25 CST) — the lock is clear. Session 395
(started 15:10 CST) has no completion line, but session 396's
note records its work complete ~15:45 CST. No macOS loop session
was in flight; the mac-seed tree was quiet (local HEAD `af5bbd8`,
tree == remote tree, working tree clean except three untracked
cycle-record docs left by earlier verify-only legs —
`MIRROR-CYCLE-38.md`, `MIRROR-CYCLE-40.md`, `MIRROR-CYCLE-41.md`,
deliberately left uncommitted by those legs and NOT touched
here).

## Remote heads verified

- macOS remote main (fresh via `gh_head.py` before pushing):
  `a2874269099b9c1e3420156d68c4765c727c44fd` (E-7 water audit
  correction, parent `f4328053`) — unchanged from cycle 41.
  Remote tree `de4a8043e664fba105aa3bc3ed78ad0bba98d6f6` ==
  local parent tree — no divergence, no push race.
- Base remote `f251ca87` (helper landing; U-67 still IN PROGRESS,
  NOT landed — base-seed untouched, no WORK-QUEUE claim).
- Local base-seed is BEHIND remote (`9ab9dd4` vs `f251ca87`) —
  `ShellScope.kt` is NOT on local disk; the helper was read from
  the remote via the GitHub API (KDoc quoted verbatim in
  `docs/LINKPOINT-MAIN-SCOPE-MACOS.md`).

## What landed

**LANDED on Kaleaon/linkpoint-mac main: code remote
`4ab66282080b4c58482543e8a9b1987be9337dac`** (local `412366a`,
tree `6d2b868a` == remote tree; parent = remote head
`a2874269`, read fresh immediately before pushing, ref PATCHed;
head + tree re-verified after the push). 7 files, +545/−17.

macOS is a PRIMARY consumer of this helper (it exists because
Swift cannot build a CoroutineScope). The adoption:

- **NEW `Linkpoint/MacViewerSession.swift`** — the construction
  site, the only place that calls `linkpointMainScope()` and the
  only place that constructs a `ViewerSession`. One fresh scope
  per `ViewerSession`, from its own `linkpointMainScope()` call;
  the constructor passes all seven parameters explicitly
  (Kotlin defaults do not cross into Swift — circuit factory,
  clock, and three timeouts are the core's own defaults
  re-expressed). Lifecycle: `logout()` awaits `session.logout()`
  then cancels the scope; `disconnect()` cancels the scope
  directly; `isTornDown` guards both; a logged-out session is
  never reused.
- **`LinkpointBaseLoginService.swift`** — retains the login's
  `Http` on success (`loginHttp`, one transport for login +
  session, the Android one-http pattern); `attachSession()`
  builds the owner (idempotent within one login, nil when no
  login succeeded); `disconnect()` drives the owner's `logout()`
  in a `Task` off the main actor, then clears the retained
  `Http`; the cycle-1 FIRST XCODE BUILD banner updated to the
  adoption.
- **`CoreLoginService.swift`** — `ViewerSession` doc block
  updated to the adoption (per-session-window scope, lifecycle,
  open items); protocol gains `attachSession()` +
  `liveSession`.
- **`LoginViewModel.swift`** — `loginSucceeded` calls
  `service.attachSession()`; `logOut()` already drove
  `disconnect()`, so the teardown path needed no change.
- **`Linkpoint.xcodeproj/project.pbxproj`** — new file in the
  Sources phase + Linkpoint group (fresh ids `...7F`).
- **`docs/LINKPOINT-MAIN-SCOPE-MACOS.md`** — parity spec: the
  helper (KDoc verbatim), why macOS needs it, call site,
  per-window decision (multi-window scope isolation — a shared
  app-wide scope would let one window's logout cancel the
  other's jobs; Android shares one app scope only because it has
  exactly one session per process), scope lifecycle grounded in
  `ViewerSession.kt` (teardown cancels jobs, never the scope —
  the shell owns the cancel), the seven UNCONFIRMED interop pins
  (T-MSC-1–7), five open items (O-MSC-1–5).
- **`README.md`** — status paragraph updated (session half now
  part-wired; `connect()` still the session cycle's work).

## Per-window decision (recorded, not copied)

Each `ViewerSession` gets its own scope from its own
`linkpointMainScope()` call — never shared across windows. The
iOS leg adopts the same helper in its own repo/parameters this
cycle; this leg's files and wording are the macOS translation
(multi-window isolation, menu-bar app teardown path, ⌘⇧L
logout) — no iOS file was read or copied.

## Grounding (read from remote base f251ca87, not assumed)

- `ShellScope.kt`: the helper + KDoc verbatim.
- `ViewerSession.kt:97-105`: the 7-parameter constructor.
- `ViewerSession.kt:5087-5121`: `logout()` → `teardown()`
  cancels jobs (`jobs`, `circuitJobs`, `capsJob`,
  `directorTicker`) and closes the circuit — but never the
  scope. The shell owns the scope cancel; that is why
  `logout()` is followed by `scope.cancel()` here.
- `ViewerSession.kt:760-761, :1021-1023, :1068`: everything
  session-shaped launches in the passed scope.
- `net/Circuit.kt:155-176`: companion `fun to(scope, host,
  port, ...)` — the circuit-factory default re-expressed.
- Android `ViewerHost.kt:42,46`: one app scope + one shared
  `Http`, `ViewerSession(http, scope)` — the patterns this leg
  translates (per-session scope on macOS because Android has
  one session per process; shared `Http` kept).

## Verification

- Vectors `hidden_files/cycle42-macos-main-scope-vectors.py`
  (Apple goal): **31/31** — first run 26/31, all five failures
  were harness bugs (banner mentions counted as calls;
  build-file comment lines double-counted; Sources-phase
  regex matched the PBXBuildFile section too), sources right
  in all five; second run 30/31 (one more harness fix), third
  run 31/31.
- Proper Swift scanner (strings with interpolation + comments
  handled): all four changed Swift files brace/paren/bracket
  balanced.
- pbxproj structurally checked: new file in Sources + group,
  ids resolve (build-file id ×2, file-ref id ×3), Sources
  entries (75) == Swift files on disk (75).
- Local OpenSim answers on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening); no login attempted — no new grid call exists
  in this chunk.
- Disk 52 GB free at start and end — BELOW the 55 GB floor;
  source-only work, nothing downloaded.
- Base-seed untouched. Shared Apple STATE.md NOT edited (per
  brief). No live-socket MockGrid tests.

## PENDING — Apple proof (unchanged)

No Xcode/swiftc on this VM. First Xcode build must build base
macosArm64/macosX64 frameworks into `Frameworks/`, confirm the
module name + all seven pins (T-MSC-1–7), link + compile,
Simulator/device login. `ViewerSession.connect(result:)` is
still the session cycle's work — it needs the base
`LoginResult`, which the shell maps to `SessionInfo` and
discards (O-MSC-2: retain the `LoginResult` or extend
`SessionInfo`; `SessionInfo` keeps only
`seedCapabilityPresent`, no capability URL, no circuit code).

## Open items (from the spec doc)

- **O-MSC-1** — `scope.cancel()` export (T-MSC-5): if the
  `cancel()` extension does not cross the header, the core
  needs a one-line cancel helper (base follow-up, same class as
  `linkpointMainScope()`).
- **O-MSC-2** — `connect(result:)` needs the retained
  `LoginResult` (session cycle's decision).
- **O-MSC-3** — `Http` reuse across login + session:
  first-Xcode-build check that the Apple `Http` actual
  tolerates reuse.
- **O-MSC-4** — First Xcode build (module name + pins).
- **O-MSC-5** — Second-window session: each window needs its
  own `LoginViewModel` + owner when the session cycle opens it.

## Push notes

- `gh_head.py` used is `~/workspace/ktheme-improvement/
  gh_head.py` (generic; `GH_REPO_NAME=linkpoint-mac`, bare
  name — the owner prefix doubles `Kaleaon/` in the URL and
  fails, per the cycle-2 Linux lesson).
- Pusher: `~/workspace/linkpoint-design-work/push/
  api_push_generic.py` (PATCHes the existing ref itself).
- No catch-up for macOS this cycle. Tracking entry logged on
  goal_a00b6e7ea298; run note in `~/memory/2026-12-01.md`.
