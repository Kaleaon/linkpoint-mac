# Mirror cycle 662 (macOS): Sound registry panel

Origin: Apple a017cc5b..df17c43f (s1376) — AppKit
SnapshotImageRenderer + PlatformImage decode for
the Apple repo's macOS app target. Already present
in macOS parameters here (MacSnapshotPreview492
J2K snapshot, MacAssetUploadView NSImage decode),
so nothing copied. Queued parity instead: the
c661 remainder "Sound pane has no registry panel
to raise".

## Landed

- `MacSoundPanel662.swift` (+ vectors, pbxproj
  479/480): pure row/summary policy (M662-1 fixed
  order spatial/media/focus/engine, M662-2 summary
  counts on/off only, M662-3 spatial preference
  defaults on) + `MacSoundPanelView662`.
- Registry: `extraDef(id: "sound", title: "SOUND")`
  in LayoutModel (floating, closed by default,
  dockable left/right, can float/close/minimise).
- Store: "sound" migrated + provider-served
  (`panelIds` unions it past the O2 tab set), so
  the Panels launcher offers SOUND and raisePanel
  opens it docked or floating.
- Host: c661 mapping `.sound -> "sound"` (was
  nil); docked-close now retains the sound pane
  for the reopen chip, floating close still does
  not. c661 vector updated to match.
- Content: spatial preference toggle bound to the
  c553 UserDefaults key, media auto-play pane
  over its real store, audio-focus status row.
  Engine row honestly pending (G-553-mac-1) —
  no AVAudioEngine/PHASE claim.

## Not fixed here

- Sound engine wiring (G-553-mac-1) and renderer
  begin/complete sites still queued.
- UNVERIFIED-ON-APPLE: no Xcode on this VM;
  balance + replica proof only. First Xcode build
  runs the vectors and confirms launcher, chip,
  and panel live.
