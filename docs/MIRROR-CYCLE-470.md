# Mirror cycle 470 (macOS) — PR #236 SystemDialog queue / CSUB registry

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. Builds on remote 1700c2b1 (469 record).

## Target

Android PR #236 merge 5fd69719fed396514aae5faebf14b782e68410cf
"Unified SystemDialog sheet host and shared CSUB sub-view
registry" (13 files, read exactly via PAT): bottom-aligned
SystemDialogSheetHost consolidating six system moments with
"1 OF N" counter, deterministic priority queue (caution
script permission 0 → region restart 1 → teleport lure/
request 2 → L$ payment 3 → inventory/social offer 4 →
standard script permission 5 → simulator alert 6 →
llDialog/llTextBox 7; caution/restart/payment bypass DND
and zen, only UNREAD simulator alerts enter),
RegionRestartAlertDetector (12 substring patterns,
SIMULATOR_ALERT only) with TELEPORT HOME / STAY / DISMISS,
AutoPilotFloatingChip, shared ScreenSubViewRegistry CSUB
(7 screens: CHAT 3, PEOPLE 3, RADAR 2, MAP 2, WORLD 2,
OUTFITS 2, BUILD 6; defaults first entry, unknown id for a
registered screen rejected, reset on disconnect/logout/
account switch), ThemedSegmentedSubViewBar (16 non-LCARS
packs, hidden on LCARS, scrollable past 3), LCARS indented
spine sub-segments ("CAM 01"), viewport height kept stable
by moving prompts out of the layout column.

## macOS translation

Credited, not duplicated: ScriptDialogSheetView (cycle 37
session-window sheet), MacNotification434 (cycle 434
simulatorAlert/caution/DND/dismiss), payment sheet,
MacAutoPilot + dispatcher line. No bottom phone sheet, no
48dp targets: desktop sheet/window surfaces, mouse +
keyboard, native segmented Picker (arrow keys), menu bar,
multi-window.

- `MacSystemDialogPolicy.swift` (new): restart detector +
  actions, MomentKind priorities/bypass/urgency, stable
  buildQueue, "1 OF N" counter, Auto-Pilot chip label,
  segmented-bar visibility/scroll + LCARS segment label/id,
  CSUB table + MacSubViewRegistry470.
- `MacSystemDialogPolicyTestVectors.swift` (new):
  pinnedVectors470() mirroring SystemDialogAndCsubTest.
- Live-wired: script-dialog sheet counter now "1 OF N";
  dispatcher Auto-Pilot line uses the shared chip label
  (with distance); `MacSubViewSegmentedBar` view added in
  ScriptDialogView.swift, host-binding ready.
- pbxproj IDs ...226/...227.

## Gaps

- G-470-1: unified queue head presentation across all six
  moment kinds in one host surface — mac surfaces are still
  per-kind sheets (dialog/payment) with no notification
  drawer view; queue builder is policy-pinned until that
  host lands (base session queues, U-67).
- G-470-2: region-restart TELEPORT HOME/STAY/DISMISS buttons
  need the notification surface + base teleportHome seam.
- G-470-3: CSUB registry state owner + per-screen bar
  mounting (chat/people/radar/world/outfits/build) and
  LCARS spine rendering in the mac shell.
- G-470-4: first Xcode run executes pinnedVectors470().

Verification: swift_balance via vectors.py import;
Python mirror of queue/CSUB/detector. Vectors pinned,
not executed.

Landed: remote 970079c10bf5d3d621e949d3c2a4ec277906b7c9
(parent 1700c2b1, tree a78a166a346e21ccdf92f560229b42e1af31409b
== local, PATCH 200, commit readback verified).
