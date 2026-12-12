# Mirror cycle 492 (macOS): PR #301 snapshot preview / J2K Photo Album

Android origin read fresh via PAT (PR #301, merge
`f1e2af0f` = Android head): SnapshotCapture.kt,
SnapshotPreviewSheet.kt, SnapshotPreviewFlowTest.kt,
J2kEncoder.kt, strings.xml. The immediate L$10 upload
is replaced by a frozen-frame preview sheet with
Crop/Fit framing, resolution presets (Screen / 1080p
1920x1080 / 1:1 Square 1080x1080 / Hi-Res 2K
2048x2048), JPEG/PNG local save at quality 95, name
<= 63 / description <= 127, Hide HUD before capture,
and a two-step JPEG2000 upload: encode .j2c
(power-of-two, <= 1024, min 4, proportional clamp
before POT snap), request a server fee quote
(asset_type "texture", inventory_type "snapshot",
assetTypeCode 0, invTypeCode 15, typeDefault folder
15 = Photo Album) with zero L$ deducted, then an
explicit Confirm Upload (L$...) transmits. Edits /
retake invalidate quoted/quoting/failed; dismissal
blocked only while uploading; unavailable notices
split disconnected vs missing NewFileAgentInventory
capability; failure copy falls back to "Unknown
error", cancellation is never a failure.

## Defects recorded, not copied

- sanitize take(63/127) counts UTF-16 units (can
  split surrogates); Swift prefix counts graphemes.
- Step 1 encodes before quoting (wasted encode on
  quote failure); order kept, latency-only.
- invalidateQuote leaves Uploaded standing; retake
  resets the edited name. Kept verbatim, pinned.

## macOS credit (already present, not duplicated)

PhotoToolsSettings pane (snapshot/readback seam noted
U-61/U-66), PHOTO TOOLS layout panel id, MacAssetUpload
logic/adapter/view, cycle-491 present-but-disabled
menu convention.

## Gap landed this cycle

- `MacSnapshotPreview492` + test vectors (pbxproj
  suffixes 262/263): formats/presets/framing, crop /
  fit geometry (epsilon 1e-3), J2K dimensions +
  nearest-POT (ties low), SOC/SIZ codestream gate,
  name/description/file-prefix sanitizers, default
  timestamp name, quote spec + destination/fee/
  confirm copy verbatim, two-step state machine,
  capability gate. Vectors mirror
  SnapshotPreviewFlowTest cases plus mac rules.
- Live wiring where safe: docked "photo_tools" panel
  renders `MacSnapshotPreviewView492` (pickers +
  limited text fields + destination/fee row +
  unavailable notice; Retake/Save/Upload disabled —
  no frozen frame); Camera > Snapshot Preview…
  present-but-disabled. macOS translation: window-
  attached sheet + NSSavePanel (sandbox, ~/Pictures)
  instead of bottom sheet + MediaStore.
- Honesty: no viewport readback seam and no base
  quote/confirm verbs (U-61/U-66/U-67), so actions
  ship disabled; enablement follows the policy
  unchanged when they land.

Catch-up: Filament readback capture + retake/hide-HUD
wiring, .j2c encoder, NSSavePanel save, base
requestSnapshotUploadQuote/confirmAssetUpload,
uploaded banner, Xcode build proof.

UNVERIFIED-ON-APPLE (no Xcode); swift_balance clean
on all 4 changed Swift files (vectors.py import),
python mirror vectors 10/10. Base untouched (U-67),
iOS repo untouched. Disk 65 GB free.

Remote: 71fe181680cf1c2c4b5d13ede5663d278511e727, tree 9003746dbe9a6ceeebb83e0457e8268802e22cb8 (verified equal local/remote, parent 56402be8, 6 files).
