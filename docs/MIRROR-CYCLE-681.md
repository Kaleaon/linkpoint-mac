# Mirror cycle 681 — macOS leg

Newest landings checked: Android 19c87d5a..ba6ec021 is a
68-commit burst; the genuine newest slice is PR #1245,
per-account local L$ ledger with daily and duplicate
spend guardrails. Apple 514dde99..dc303ceb is the Revyl
iOS simulator build recipe — iOS tooling, nothing copied
(repo rule, different-parameters rule). The saved-outfit
contents host queued in cycle 680 stays queued; this
cycle mirrors the newer guardrail contract instead of
letting it drift.

Landed on Kaleaon/linkpoint-mac only:

- `MacLindenSpendGuardrails681.swift` — the PR #1245
  guardrail contract in macOS parameters: config
  (daily cap / single-payment threshold, zero disables;
  soft-warning vs hard-block mode; duplicate window
  default 60 s, clamped 0–3600; limits clamped to
  L$ 10,000,000) with the trunk's JSON keys, the pure
  evaluator over the shell's `MacPaymentNotice` records
  (today outflow outgoing-only, failed excluded, local
  day boundary; daily cap strict-greater, single
  threshold greater-or-equal; duplicate = same UUID or
  case-insensitive name plus amount inside the window,
  most recent wins, future-dated never counts, a
  duplicate alone never hard-blocks), and per-account
  UserDefaults persistence under
  `linden_spend_guardrails_v1_<scope>` with sanitized
  scope keys.
- Wiring: the payment adapter loads the account's
  config on `setAccount`, evaluates the current draft
  against session notices, and gates
  `canTransmitMoneyTransfer` — hard blocks never send,
  soft warnings send only after acknowledgement of
  that exact alert (signature-keyed, so editing the
  draft re-arms it); `submitConfirmedPayment` refuses
  again at send time. The CONFIRM step shows the
  warning banner with a tabbable "I understand — send
  anyway" toggle; Confirm stays disabled while
  blocked or unacknowledged. Duplicate detection is
  on by default (60 s, soft) even with no caps set.
- macOS parameters: UserDefaults preferences and the
  keyboard-first payment sheet; no Android
  SharedPreferences or iOS settings copied.
- `MacLindenSpendGuardrails681TestVectors.swift`,
  pbxproj ids 516/517.

Gaps (catch-up): G-681-mac-1 Settings pane for the caps
+ persisted ledger store/CSV export (the rest of
PR #1245; evaluation currently reads session notices
only, so daily totals reset with the session) + Xcode
run; G-680-mac-1, saved-outfit contents host +
ASSET_LINK removal guard (Android 285b678f),
G-677-mac-1 host wiring, Find Original (#1086).
UNVERIFIED-ON-APPLE. Disk 42 GB, below the 55 GB floor
— no downloads taken.
