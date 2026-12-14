# Mirror cycle 587 (macOS) — inline Buy L$ shortfall actions

Android PR #697, "Add inline Buy L$ shortfall actions to
commerce modals" (head 763fd845, merge 3fc17cbb, the tip
of 9997ca2a..3fc17cbb; 4 files +250/-15). Merged
2026-12-14; not shipped — latest release v2.0.0.575
(direct tag lookup) predates the merge. Mirrored to
Kaleaon/linkpoint-mac only; iOS shell code/settings not
copied.

## Contract mirrored

- Object buy: offer Buy L$ iff the active grid's
  buyCurrencyUrl validates to HTTPS and (unaffordable
  up front or late InsufficientBalance result); confirm
  stays disabled while unaffordable; late flag clears
  on resubmit / once affordable.
- Linden payment: offer iff validated URL and
  InsufficientBalance validation, at entry and at
  confirm (confirm also for late Rejected reason);
  rejected reason clears on edit/preset/back/biometric/
  disconnect/success. No other validation state offers.
- Existing Buy L$ label reused; button opens the
  validated URL externally, transmits nothing.

Credited: MacObjectBuySheet.swift, MacPaymentModel.swift,
MacBuyLand522.swift — policy added, not duplicated.

## macOS parameters

Real Button in the owning sheet's window, Tab/arrow-key
reachable, never the default button (Return in the
amount field cannot trigger a browser handoff);
NSWorkspace external open, sheet/window state untouched,
per-sheet state across windows; VoiceOver "opens in
browser" hint; no new menu-bar item; sandbox needs only
browser handoff, no file access.

## Defects not copied

Android predicates check only non-blank and trust the
caller validated — here every predicate re-validates
HTTPS (http:/javascript:/credentialed/hostless rejected).
Android clears the payment rejected reason on any
balance emission, hiding a late rejection when the
balance refresh lands after it — here clearing requires
the new balance to cover the requested amount.

## Verification / catch-up

swift_balance ([],0) on both new files via vectors.py
import; python replica of the vector logic PASS.
UNVERIFIED-ON-APPLE (no Xcode here).

- G-587-mac-1: live wiring into MacObjectBuySheet /
  MacPaymentView with the active grid's buyCurrencyUrl.
- G-587-mac-2: Xcode build + macOS run.
