# linkpoint-mac

**Linkpoint Viewer for macOS** — the desktop Mac app.

A SwiftUI shell over [linkpoint-base](https://github.com/Kaleaon/linkpoint-base),
the shared Kotlin Multiplatform core. The base compiles to native macOS
frameworks (`macosArm64`, `macosX64`); this repo holds everything that is
macOS itself: the SwiftUI interface, window and menu behaviour, and macOS
system integration.

## Family

| Repo | Platform |
|---|---|
| [linkpoint-base](https://github.com/Kaleaon/linkpoint-base) | Shared core (all platforms) |
| [Linkpoint-Android](https://github.com/Kaleaon/Linkpoint-Android) | Android |
| [Linkpoint-Apple](https://github.com/Kaleaon/Linkpoint-Apple) | iOS |
| [linkpoint-pc](https://github.com/Kaleaon/linkpoint-pc) | Windows |
| [linkpoint-linux](https://github.com/Kaleaon/linkpoint-linux) | Linux |

Linkpoint-Apple is the iOS app; this repo is the macOS desktop app
(split out Nov 28, 2026). Design authority for everything shown:
[linkpoint-design](https://github.com/Kaleaon/linkpoint-design) — all
design lands there first.

## Stack — the fastest native tools macOS has

- **Language/UI:** Swift + SwiftUI, built with Xcode. Swift compiles to
  native machine code and SwiftUI is Apple's own UI framework — no
  cross-platform UI layer, no web view, no JIT.
- **3D rendering:** Filament on Metal, the same renderer as the other
  platforms, on Apple's native graphics API.
- **Core:** linkpoint-base frameworks (`macosArm64`, `macosX64`),
  called at network rate, never per frame — see linkpoint-base
  `docs/PERFORMANCE.md`.

## Status

Founding (Nov 28, 2026). No app code yet. First work: an Xcode project
that links the base's macOS framework and brings up the login screen
from the design. Building requires Xcode on a Mac; nothing in this repo
has been compiled yet, and it will say so until it has.

## Licence

MIT — see [LICENSE](LICENSE).
