# Mirror cycle 624 (macOS) — unpack deadline + GridWeb orphans

Origin: Apple (iOS) d8a038ab..2883ba3e, one commit,
"Fix Appetize layers: unpack verify deadline wiring,
GridWeb orphan reconcile". Substantive, so no fallback
batch this cycle; the ~69 queued gateway stores
(G-621-1) remain queued.

Two contracts, both genuine mac gaps:

1. Unpack verify deadline is configuration, not a
   hardcoded 8000 ms. iOS's tracker ignored
   `UnpackTimingConfig.verifyDeadlineMs`; mac had
   `MacSafeUnpackPolicy.verifyTimeoutMs` + `verifyTick`
   (cycle 463) but no tracker/config, so the same trap
   awaited the wiring. Landed
   `MacUnpackTimingConfig624` (default deadline = the
   existing 8000, existing callers unchanged) and
   `MacUnpackVerificationTracker624`, whose deadline
   comes from the config at construction. Vectors pin:
   configured 500 stops at 500 (not 8000), configured
   20000 still waits at 8000, default stops at 8000,
   all-arrived and stable-tick stops unchanged.

2. GridWeb orphan reconcile: known + non-live +
   present store must plan deletion. iOS gated on
   near-dead `pendingDelete` and returned `[]`; the
   fix drops the gate. Mac had no per-grid web-store
   registry. Landed `MacGridWebStoreRegistry624` with
   the corrected contract from the start: reconcile
   deletes known/non-live/present, leaves live grids
   and foreign profiles alone, absent stores stay
   known.

macOS parameters, not an iOS copy: live views keyed
by window id (several resizable windows, same or
different grids; deletion defers until the last
window on a grid closes, attach cancels a deferred
delete), menu-bar "Clear Website Data" enablement
planned in the registry, account-creation/legal
windows always ephemeral, app-termination cookie
flush instead of scene-background/memory-warning.
Wiring maps `grid_<key>` to
`WKWebsiteDataStore(identifier:)` on macOS 14+ (set
before the WKWebView exists) or `nonPersistent()`
below that / on bind failure — never the shared
default store. Grid keys arrive sanitized from
linkpoint-base; only case/blank/mock normalize here.
Sandbox/entitlements unchanged.

Queued, not landed here: wiring the unpack loop and
web windows to these types, and the ~69 remaining
ObservableObject stores (G-621-1).

Verification: swift_balance ([], 0) on both new Swift
files via vectors.py import; Python replica of the
tracker/reconcile tables 9/9. No Xcode —
UNVERIFIED-ON-APPLE; unpack-window and web-window
runs owed when surfaces consume these types. Disk
44 GB, below the 55 GB floor — no downloads.
