# Mirror cycle 564 (macOS): EEP Settings fetcher / inventory actions / My Environments picker

Origin: Android PR #538 merge `8e18e321` "Add unified EEP Settings
fetcher, inventory actions, and My Environments picker" (26 files,
+1987/-23). Mirrored at contract/policy level into macOS parameters
only (Kaleaon/linkpoint-mac): resizable picker panel/window with
sidebar filter + search + keyboard-navigable list, Environment menu
and toolbar entry points, context-menu inventory actions, per-window
picker state, disk cache under Application Support (sandbox). No
iOS/Android shell code copied.

Landed: `Linkpoint/MacEepSettings564.swift` +
`Linkpoint/MacEepSettings564TestVectors.swift` (pbxproj F8/F9).

Contract: AssetType 56 settings fetched via ViewerAsset
`?settings_id=<uuid>`, `Accept: application/llsd+xml`, 30 s, max 4
concurrent, 2 MiB cache budget, key prefix `settings`; typed
Sky/Water/Day Cycle parsing with ExtEnvironment envelope unwrap,
kind inference, dayLength 14400 / dayOffset 57600 defaults;
Settings inventory filter + collect/search/sort, subtype-flag kind
inference (0/1/2); actions Apply Locally / Apply to Parcel
(confirmed) / Open in EEP Editor / Use Shared; picker filters
All/Sky/Water/Day Cycle with active marking, loading/error/empty
states, RLVa lockout; apply-locally preserves the counterpart
sky/water, day cycle installs a local animated environment; RLVa
re-checked after fetch.

Origin defects not copied: unknown subtype flags silently becoming
Sky; cached kind accepted without asset-identity check; zero UUIDs
passing picker/session apply; Use Shared clearing before the RLVa
check; apply-to-grid without RLVa/permission gate or post-fetch
connection re-check; parser leniencies (untrimmed names, unbounded
dayOffset, silent invalid-dayLength fallback, envelope overriding a
conflicting type, frames-AND-tracks inference vs either-accepted
parsing, type+name-only sky/water, no payload cap); cache estimate
ignoring tracks/name; unvalidated fetcher parameters/capability
URL; sort without tie-break, duplicate ids, raw exception text in
UI; silent no-op open-in-editor under RLVa.

Verification: swift_balance via fixed Apple vectors.py import;
Python replica of the vector logic. No Xcode here.

UNVERIFIED-ON-APPLE. Catch-ups: G-564-mac-1 live wiring (base
ViewerAsset fetch + LLSD parse, picker panel/menu/toolbar, inventory
context menu, ExtEnvironment apply, localised strings);
G-564-mac-2 Xcode/Appetize compile + on-device check. macOS #487
gyro catch-up (cycle 561, flag-blocked) still owed, not folded in.
