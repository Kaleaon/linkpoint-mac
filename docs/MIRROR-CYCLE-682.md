# Mirror cycle 682 — macOS leg

Queued parity (no new landing past mac 6812f51c):
G-681-mac-1 first half — the persisted L$ ledger store
of Android PR #1245, in macOS parameters. Cycle 681's
spend-guardrail evaluator read session notices only, so
the daily-cap total reset whenever the session ended.

Landed on Kaleaon/linkpoint-mac only:

- `MacLindenLedger682.swift` — per-account persisted
  ledger in UserDefaults under
  `linden_ledger_v1_<scope>` (same scope sanitization
  as the cycle-681 guardrail config; one account's
  ledger is never read for another). Entries are the
  shell's `MacPaymentNotice` records as JSON
  (snake-case keys, newest first, capped at 500 with
  prune-on-save). Blank/corrupt storage loads as an
  empty ledger; entries with unknown direction/status
  are skipped, negative amounts clamp to zero. Pure
  merge for the evaluator: persisted entries plus
  session notices not yet recorded, de-duplicated by
  fingerprint (timestamp/amount/target/direction/
  status — local notice ids restart each launch and
  cannot identify a payment). Pure RFC 4180 CSV
  rendering, oldest first, UTC ISO-8601.
- Wiring in `MacPaymentSessionAdapter`: ledger loads
  on `setAccount` and on `attach` (detach clears the
  in-memory copy, never the stored one), new notice
  ids stay past stored ids, each locally sent payment
  is appended + persisted at send time, and
  `spendGuardrailEvaluation` now evaluates over the
  merged ledger — daily totals and duplicate detection
  survive relaunch. `ledgerCsv682` exposes the export
  rendering.
- macOS parameters: UserDefaults preferences and the
  existing keyboard-first payment sheet; no Android
  SharedPreferences or iOS settings copied
  (translation, not copy).
- `MacLindenLedger682TestVectors.swift`, pbxproj ids
  518/519.

Gaps (catch-up): G-682-mac-1 Settings pane for the caps
(daily/single/mode/duplicate window, editing
`updateSpendGuardrails`) + NSSavePanel CSV export
button + Xcode run; saved-outfit contents host +
ASSET_LINK removal guard (Android 285b678f),
G-680-mac-1, G-677-mac-1 host wiring, Find Original
(#1086). Incoming grid payment notices are not yet
recorded (no base surface — same seam as cycle 681);
only locally sent payments persist.
UNVERIFIED-ON-APPLE. Disk 42 GB, below the 55 GB floor
— no downloads taken.
