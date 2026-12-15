import Foundation
import Observation
import SwiftUI

// MARK: - Self-update controller (mirror cycle 76)
//
// The macOS translation of the trunk's
// `app/.../viewer/update/UpdateController.kt` (blob
// `08085c57e3a2549ff1f97fa07224e7436961bf57` at remote
// `93fcd098`): the throttled automatic check at launch,
// the manual check from Settings, the download with
// progress, and the hand-off to the system installer.
//
// macOS PARAMETERS (translation, never an Android copy):
// - The state machine is a `@MainActor @Observable`
//   class with tracked `state` (StateFlow -> tracked,
//   c627 batch 10);
//   the gate and the Settings pane observe it.
// - D76.4 the trunk's `NeedsInstallPermission` state has
//   NO macOS equivalent: there is no per-app install
//   grant on macOS. Its place is taken by
//   `downloadedAwaitingInstall` — the `.dmg` / `.pkg` is
//   downloaded and verified, and waits for the user to
//   open it. The hand-off is NEVER automatic: opening a
//   downloaded installer without the user asking would
//   mount / open it behind their back. `openInstaller`
//   (user taps Open Installer) and `revealDownloadInFinder`
//   are the two exits from that state.
// - D76.5 no Sparkle integration is invented (not
//   decided — recorded open in `docs/UPDATE-MACOS.md`).
//   The hand-off is `NSWorkspace.open` of the downloaded
//   file (see `MacUpdateInstaller`).
// - The per-install prefs (`updateSkippedTag` /
//   `updateLastCheckMs`) are UserDefaults, per machine —
//   the LOD precedent — behind the `MacUpdatePrefs` seam
//   below (the trunk's `Prefs` fields, macOS form).
// - The 6 h throttle, the skip rule, the silent auto
//   check, and the plain-language manual failure are
//   verbatim (D76.8). The `didRunAutoCheck` flag is the
//   macOS `LaunchedEffect(Unit)`: the main window's
//   `.task` can re-run when the login/session view swaps
//   identity, and the auto check must run once per launch
//   (the throttle alone would also make a re-run a no-op,
//   since `lastCheckMs` is stamped before the fetch — the
//   flag is the belt to that brace).
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending): the
// `@MainActor` + `@Observable` observation shape, and the
// `Task { @MainActor in ... }` hop that carries download
// progress from the checker's delegate queue onto the
// main actor.

/// The per-install update prefs (the trunk's `Prefs`
/// `updateSkippedTag` / `updateLastCheckMs`, macOS form:
/// UserDefaults, per machine — the LOD precedent).
struct MacUpdatePrefs {
    static let skippedTagKey = "linkpoint.update.skippedTag"
    static let lastCheckMsKey = "linkpoint.update.lastCheckMs"

    /// Tag of a GitHub release the user chose to skip ("" = none). A newer release has a different tag and still pops up.
    var skippedTag: String = ""
    /// When the last GitHub update check ran; automatic checks throttle to one per 6 h.
    var lastCheckMs: Int64 = 0

    static func load(from defaults: UserDefaults = .standard) -> MacUpdatePrefs {
        MacUpdatePrefs(
            skippedTag: defaults.string(forKey: skippedTagKey) ?? "",
            lastCheckMs: Int64(defaults.integer(forKey: lastCheckMsKey)))
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(skippedTag, forKey: Self.skippedTagKey)
        defaults.set(lastCheckMs, forKey: Self.lastCheckMsKey)
    }
}

/// UI states for the self-update flow, observed by both the popup gate and the Settings pane.
enum MacUpdateState: Equatable {
    case idle
    case checking

    /// A manual check finished and the installed build is the latest one.
    case upToDate(versionName: String)

    case available(release: MacReleaseInfo, currentVersionName: String)

    case downloading(release: MacReleaseInfo, downloaded: Int64, total: Int64)

    /// The `.dmg` / `.pkg` is downloaded and verified, and waits for the user to open it (D76.4 — the macOS place of the trunk's `NeedsInstallPermission`).
    case downloadedAwaitingInstall(release: MacReleaseInfo, file: URL)

    case failed(message: String, release: MacReleaseInfo? = nil)
}

extension MacUpdateState {
    /// Download progress as a 0...1 fraction (0 when the total is unknown).
    var fraction: Double {
        guard case .downloading(_, let downloaded, let total) = self,
              total > 0 else { return 0 }
        return min(1, max(0, Double(downloaded) / Double(total)))
    }

    /// Download progress as a whole percent.
    var percent: Int { Int(fraction * 100) }
}

/**
 * Owns the GitHub-release update flow: throttled automatic
 * checks at launch, manual checks from Settings, download
 * with progress, and the hand-off to the system installer
 * (via the downloaded-awaiting-install state — there is no
 * per-app install grant on macOS). All network failures
 * are silent for automatic checks and plain-language
 * `MacUpdateState.failed` for user-visible ones.
 */
@MainActor
@Observable
final class MacUpdateController {
    /// Automatic checks hit the network at most once per 6 hours.
    static let autoCheckInterval: TimeInterval = 6 * 60 * 60

    private(set) var state: MacUpdateState = .idle

    @ObservationIgnored private let checker: MacUpdateChecker
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var prefs: MacUpdatePrefs
    @ObservationIgnored private var didRunAutoCheck = false

    /// The installed version name (CFBundleShortVersionString, `"1.0"` today).
    var installedVersionName: String {
        MacVersionPolicy.marketingVersion()
    }

    /// The installed build number (CFBundleVersion, `"1"` today).
    var installedBuild: String {
        MacVersionPolicy.buildNumber()
    }

    /// The installed build's publish run (D76.3 — `1.0` / build `1` is run 0).
    var installedRun: Int {
        macInstalledRun(
            versionName: installedVersionName,
            buildNumber: Int(installedBuild) ?? 0)
    }

    /// True while a check or a download is in flight (the Settings button disables then).
    var isBusy: Bool {
        switch state {
        case .checking, .downloading: return true
        default: return false
        }
    }

    init(
        checker: MacUpdateChecker = MacUpdateChecker(),
        defaults: UserDefaults = .standard
    ) {
        self.checker = checker
        self.defaults = defaults
        self.prefs = MacUpdatePrefs.load(from: defaults)
    }

    /**
     * Once-per-launch automatic check. Throttled by
     * `updateLastCheckMs` and fully silent: offline,
     * rate-limited, or skipped releases change nothing on
     * screen.
     */
    func checkAuto(now: Date = Date()) {
        if didRunAutoCheck { return }
        didRunAutoCheck = true
        if isBusy { return }
        let nowMs = Int64(now.timeIntervalSince1970 * 1000)
        if nowMs - prefs.lastCheckMs < Int64(Self.autoCheckInterval * 1000) { return }
        prefs.lastCheckMs = nowMs
        prefs.save(to: defaults)
        Task {
            guard let release = await checker.fetchLatest() else { return }
            if macIsUpdateAvailable(release, installedRun: installedRun, skippedTag: prefs.skippedTag) {
                state = .available(release: release, currentVersionName: installedVersionName)
            }
        }
    }

    /**
     * Manual check from Settings: ignores the throttle and
     * the skip list (the user explicitly asked), and reports
     * "up to date" as a state so the Settings pane can say so.
     */
    func checkManual() {
        if isBusy { return }
        prefs.lastCheckMs = Int64(Date().timeIntervalSince1970 * 1000)
        prefs.save(to: defaults)
        state = .checking
        Task {
            guard let release = await checker.fetchLatest() else {
                state = .failed(
                    message: "Couldn't check for updates — GitHub didn't answer. Check your connection and try again.",
                    release: nil)
                return
            }
            if macIsUpdateAvailable(release, installedRun: installedRun, skippedTag: nil) {
                state = .available(release: release, currentVersionName: installedVersionName)
            } else {
                state = .upToDate(versionName: installedVersionName)
            }
        }
    }

    /// Download the release asset, then wait for the user to open the installer (D76.4).
    func downloadAndInstall(_ release: MacReleaseInfo) {
        guard let asset = release.asset else {
            state = .failed(
                message: "That release has no disk image or installer package to install.",
                release: release)
            return
        }
        state = .downloading(release: release, downloaded: 0, total: asset.sizeBytes)
        Task {
            let dest = MacUpdateInstaller.updatesDirectory
                .appendingPathComponent(asset.name)
            var lastPercent = -1
            do {
                let file = try await checker.download(asset: asset, to: dest) { downloaded, total in
                    let percent = total > 0 ? Int(downloaded * 100 / total) : 0
                    if percent != lastPercent {
                        lastPercent = percent
                        Task { @MainActor [weak self] in
                            self?.setDownloadProgress(
                                release: release, downloaded: downloaded, total: total)
                        }
                    }
                }
                // Signer gate (mirror cycle 183 — the trunk's
                // UpdateSigner gate at 76a562ab): the downloaded
                // .dmg / .pkg must carry the installed app's
                // signing key before the installer ever sees it.
                // A mismatch deletes the file.
                if !MacUpdateSigner.downloadMatchesInstalledSigner(downloadedFile: file) {
                    try? FileManager.default.removeItem(at: file)
                    state = .failed(
                        message: "The downloaded update isn't signed with Linkpoint's key, so it wasn't installed.",
                        release: release)
                    return
                }
                state = .downloadedAwaitingInstall(release: release, file: file)
            } catch {
                state = .failed(
                    message: error.localizedDescription,
                    release: release)
            }
        }
    }

    /// Carry a progress report onto the state (the checker's delegate queue calls this via the `Task { @MainActor }` hop above).
    private func setDownloadProgress(release: MacReleaseInfo, downloaded: Int64, total: Int64) {
        guard case .downloading(let current, _, _) = state,
              current == release else { return }
        state = .downloading(release: release, downloaded: downloaded, total: total)
    }

    /// Open the downloaded installer with the system (user taps Open Installer — never automatic, D76.4).
    func openInstaller() {
        guard case .downloadedAwaitingInstall(let release, let file) = state else { return }
        if MacUpdateInstaller.launchInstaller(file: file) {
            state = .idle
        } else {
            state = .failed(
                message: "Couldn't open the installer for \(file.lastPathComponent). Find it in \(MacUpdateInstaller.updatesDirectory.path) and open it yourself.",
                release: release)
        }
    }

    /// Show the downloaded installer in the Finder.
    func revealDownloadInFinder() {
        guard case .downloadedAwaitingInstall(_, let file) = state else { return }
        MacUpdateInstaller.revealInFinder(file: file)
    }

    /// "Skip this version": never pop this tag again (a newer tag still pops).
    func skip(_ release: MacReleaseInfo) {
        prefs.skippedTag = release.tag
        prefs.save(to: defaults)
        state = .idle
    }

    /// "Later" / dismiss: close the popup without recording a skip.
    func dismiss() {
        if case .downloading = state { return }
        state = .idle
    }

    /// Retry from a failure: re-download when the failure had a release, else re-check.
    func retry() {
        guard case .failed(_, let release) = state else { return }
        if let release = release {
            downloadAndInstall(release)
        } else {
            checkManual()
        }
    }
}
