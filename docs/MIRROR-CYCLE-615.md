# Mirror cycle 615 (macOS) — @Observable migration begins

Origin: Linkpoint-Apple PR #192 "Complete single-pass
migration to @Observable" (merge 82939aea, head c1d36f9c,
base a0cf949e, 31 files +189/-173). iOS moved its last 17
Combine `ObservableObject` stores to Observation
`@Observable`, removed `@Published`, marked non-UI
internals `@ObservationIgnored`, and swapped
`.environmentObject`/`@EnvironmentObject`/`@StateObject`/
`@ObservedObject` for `.environment`/`@Environment(Type.self)`/
`@State`/plain-or-`@Bindable`.

## macOS translation (not a copy)

The mac shell has its own inventory (~96 `ObservableObject`
classes, ~352 `@Published`, ~219 wrapper sites at audit,
zero `@Observable`), so the iOS single-pass sweep is not
one bounded chunk here and is not claimed. This cycle:

- `MacMemoryPressure` migrated end-to-end: `@Observable`,
  `import Combine` dropped for `import Observation`,
  counters (`pressureEventsTotal`, `warningCount`,
  `criticalCount`, `lastLevel`) tracked with identical
  semantics, `onPressure` callback + DispatchSource +
  queue `@ObservationIgnored`.
- `LinkpointApp` owns it via `@State` (was `@StateObject`);
  one app-level instance shared by all windows, per macOS
  multi-window parameters. No other wrapper sites existed
  for this store (verified: only LinkpointApp referenced
  it), so the migration is complete, not half.
- `MacObservable615` pins the rules for the remaining
  stores: app-level `@State` ownership, per-window
  `.environment` sharing, menu-bar `@FocusedValue`,
  `@Bindable` only at binding sites, non-UI internals
  ignored, macOS 14 floor (project deployment target)
  makes Observation unconditional — no Combine shim.
  A store lands only with all its wrapper sites in the
  same commit.
- Test vectors pin the policy + migrated-store counters.

## Honest gaps

- G-615-mac-1: ~95 remaining `ObservableObject` stores
  migrate one (or one consumer-cluster) per cycle; the
  iOS "zero wrappers" end state is not reached on mac.
- G-615-mac-2: UNVERIFIED-ON-APPLE — no Xcode on this VM;
  `@Observable` macro expansion + `@State` ownership of a
  DispatchSource holder need the first Xcode build.
