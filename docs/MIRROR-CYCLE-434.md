# Mirror cycle 434 (macOS) — persistent notification center / LoadURL / script debit caution

Target: Android PR76 merge `f8a07de4749c724f1da9a63821a3c71abd7771d4`
(parents d7d60550+ f5a69f3d, 15 files +2645/-58, read exactly via
PAT gh.py GH_LIMIT=1000000, STATUS 200). Disk 67 GB. Base untouched
(U-67 in flight; shared store is base-candidate).

## Contract (PR76, exact bounded chunk)

- Unified persistent records: category ACTIONABLE/LINKS/ALERTS,
  kind SCRIPT_PERMISSION/WEB_LINK/OFFER/SCRIPT_DIALOG/
  SIMULATOR_ALERT, status UNREAD/READ/RESOLVED/DISMISSED/EXPIRED;
  newest-first, MAX_HISTORY 200 on encode/decode/add/mutate;
  per-account persisted snapshot + doNotDisturb (DND suppresses
  non-caution banners, records still queue).
- Mutations: markRead (unread only), markAllRead, dismiss (active
  only, summary defaults "Dismissed"), markWebLinkOpened
  (RESOLVED/"Opened"), clearRead (keeps unread), resolve-by-
  reference ("Accepted"/"Declined"/"Selected: <label>"/"Replied"/
  "Dismissed"), session-bound expiry on restore ("Expired
  (previous session)") and logout ("Expired (logged out)").
- LoadURL Low 194 / AlertMessage Low 134 / AgentAlertMessage
  Low 135; IM MESSAGE_BOX 1, GOTO_URL 28, FROM_TASK_AS_ALERT 31.
  Validator: http/https + non-blank host only, exact rejection
  strings; IM_GOTO_URL bucket-first then message extraction
  (trailing . , ; ) trimmed). Muted object/owner LoadURL dropped.
- Script permissions (llscriptruntimeperms.h): full label table
  0x0002 Debit L$ … 0x80000 Transfer L$ (Elevated); caution =
  0x0002|0x80000; titles "L$ Debit Permission Warning" /
  "Elevated Script Permission Warning" / "Script Permission
  Request" with exact bodies; audit prefix "[Script Security
  Audit] " vs "[Script Permissions] "; ref ids perm:/dlg:.

## Landed (macOS translation)

- `Linkpoint/ScriptDialog.swift` (already in project, no
  pbxproj change): `MacNotification434` — records, retention,
  mutations, DND banner rule, LoadURL validator, GOTO_URL
  parse, permission table/caution/titles, alert/web-link/
  script-dialog builders, pinned vectors.
- `Linkpoint/ScriptDialogSessionAdapter.swift`: live-wired —
  first sight of a dialog records an actionable notification;
  answer resolves "Selected: <label>", dismiss resolves
  DISMISSED/"Dismissed", detach expires session-bound records;
  unread count exposed for menu-bar badge. macOS parameters:
  resizable window drawer, mouse + keyboard, menu-bar chrome,
  sandbox file conventions for the eventual store; nothing
  copied from iOS/Android shell.

## Verification

- swift_balance ([],0) x2 via vectors.py import (direct call).
- Python mirror of vector arithmetic pass. No Xcode — Apple
  proof pending, UNVERIFIED-ON-APPLE.

## Catch-up (base-candidate, U-67)

- Wire codecs + EQ/LLSD handlers (Alert/AgentAlert/LoadURL,
  GOTO_URL, MESSAGE_BOX, FROM_TASK_AS_ALERT), per-account
  persisted store + restore, offer/permission recording,
  mute gate, drawer UI + debit caution modal sheet, open-URL
  via NSWorkspace; then compile under Xcode.

Landed: remote `5f68848d6f139c2d2987783895e3102f7b4cdc5c`
(parent `41c7aceae4ee640235343c528000099e4b0de2c4`, tree
`5421bd509f7f84c3bb52c0b6e1bf8c4b7eb2c468` == local tree),
verified by commit readback (3 files).
