import AppKit
import Foundation

// MARK: - Self-update installer hand-off (mirror cycle 76)
//
// The macOS translation of the trunk's
// `app/.../viewer/update/UpdateInstaller.kt` (blob
// `065dcfb561631e3dae6b15efd884af4461f41a25` at remote
// `93fcd098`): hand a downloaded release asset to the
// system installer.
//
// macOS PARAMETERS (translation, never an Android copy):
// - D76.1 the hand-off target is the downloaded `.dmg`
//   (preferred) or `.pkg` — `NSWorkspace.open` mounts /
//   opens it with the system installer. There is no
//   FileProvider, no `REQUEST_INSTALL_PACKAGES` permission,
//   and no per-app install grant on macOS (the trunk's
//   `canRequestInstall` / unknown-sources detour has no
//   macOS form — D76.4).
// - D76.5 no Sparkle integration is invented (not
//   decided — recorded open in `docs/UPDATE-MACOS.md`).
// - D76.6 the download directory is the sandboxed
//   container's `Library/Caches/Linkpoint/updates/` —
//   `FileManager.cachesDirectory` resolves inside the
//   container for a sandboxed app, so no new entitlement
//   is needed. A user-chosen location outside the
//   container would need user-selected read-write; the
//   app is currently entitled read-only only — recorded
//   open, not claimed.
// - D76.7 entitlements: NO change. `network.client`
//   (already entitled) covers the releases fetch +
//   download; `NSWorkspace.open` needs no entitlement.
//   Gatekeeper / notarization of the downloaded file is
//   NOT claimed — the first real macOS release leg is
//   Joe-gated (no live update leg this cycle).
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending): `NSWorkspace.open`
// returning Bool, and `activateFileViewerSelecting` —
// both standard AppKit, already used in this tree
// (`AccountCreation.swift` opens URLs the same way).

/// Hands a downloaded `.dmg` / `.pkg` to the system installer.
enum MacUpdateInstaller {

    /// The per-platform latest-release endpoint (D76.2 — `Kaleaon/linkpoint-mac`, never Android's).
    static let latestReleaseURL =
        "https://api.github.com/repos/Kaleaon/linkpoint-mac/releases/latest"

    /// Where downloaded updates land: the sandboxed container's `Library/Caches/Linkpoint/updates/` (D76.6 — no new entitlement).
    static var updatesDirectory: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Linkpoint/updates", isDirectory: true)
    }

    /**
     * Whether `file` is a downloaded installer this shell
     * may hand off: a `.dmg` or `.pkg` that exists on disk.
     * (The trunk's `canRequestInstall` shape, macOS form —
     * the check is on the file, not on a permission.)
     */
    static func canHandOff(file: URL) -> Bool {
        let ext = file.pathExtension.lowercased()
        guard ext == "dmg" || ext == "pkg" else { return false }
        return FileManager.default.fileExists(atPath: file.path)
    }

    /// Open `file` with the system installer (mounts a `.dmg`, runs a `.pkg`). Returns whether the open was accepted.
    @discardableResult
    static func launchInstaller(file: URL) -> Bool {
        guard canHandOff(file: file) else { return false }
        return NSWorkspace.shared.open(file)
    }

    /// Show `file` in the Finder (the "Show in Finder" exit from the downloaded-awaiting-install state).
    static func revealInFinder(file: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([file])
    }
}
