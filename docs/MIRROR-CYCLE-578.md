# Mirror cycle 578 (macOS) — D645 / Appendix C.17 SimStats freshness

Design→app follow-up (ledger row 697): shells show SimStats
age+source, stale figures with last-update date and no ok/live
colour, loading/empty/error/stale as four distinct state-block
states.

Audit at mac head 732f6d15 (state kit c565, SimStats c567,
remainder c577): MacStateKit565 had empty/loading/error/offline
— no distinct stale kind; MacSimTelemetry567.formatSnapshot
appended only " (stale)" — no age, no named source, no
last-update date, no colour role. Gap closed in
`MacSimStatsFreshness578.swift` (+ test vectors, pbxproj
320/321); 565/567 credited, not duplicated.

- Four distinct kinds loading/empty/error/stale; stale is
  muted (never ok/live/error/primary), no loader, polite.
- Live: "Updated 2s ago · Source: SimStats · AGNI (1000, 1001)",
  ok/live colour reachable only here.
- Stale: "Last updated <date UTC> (<age>) · Source: … ·
  last-known figures (history)", muted, stale state block;
  stale wins over refresh-in-flight and error; clock skew
  reads stale with age withheld.
- No sample: loading/empty/error distinct, source never
  invented ("source not reported"), menu item disabled.
- macOS parameters: per-window panel bound to that window's
  region, View > Statistics Command-Option-S stays enabled for
  stale history, Command-C copies figures with the freshness
  line, 28 pt pointer controls, live→stale announced politely
  once in the key window only.

UNVERIFIED-ON-APPLE: no Xcode in this sandbox.
Catch-up G-578-mac-1 live wiring (panel/menu/copy/announce),
G-578-mac-2 Xcode/Appetize.
