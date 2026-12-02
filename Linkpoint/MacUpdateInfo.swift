import Foundation

// MARK: - Self-update release model (mirror cycle 76)
//
// The macOS translation of the trunk's
// `app/.../viewer/update/UpdateInfo.kt` (blob
// `4f64b67974dea89a70aae5532615978130de8b33` at remote
// `93fcd098`, Android `v2.0.0.15`): release-JSON parsing,
// the publish-run rule, the installable-asset pick, and
// the is-an-update predicate. Pure Foundation — no
// SwiftUI, no network, no AppKit — so the vectors can
// mirror it in Python line for line.
//
// macOS PARAMETERS (translation, never an Android copy):
// - D76.1 asset pick: the trunk takes the first `.apk`.
//   macOS takes the first `.dmg` (case-insensitive), else
//   the first `.pkg`, else nothing. A `.dmg` is the macOS
//   distribution norm (drag to Applications); a `.pkg` is
//   the installer-package alternative. No macOS release
//   asset exists yet — the rule is pinned for when a macOS
//   auto-publish lands, not for a release that exists.
// - D76.2 releases URL: `Kaleaon/linkpoint-mac` —
//   per-platform, NEVER Android's (see
//   `MacUpdateInstaller.latestReleaseURL`).
// - D76.3 version rule: the trunk's `installedRun` reads
//   the CI stamp `2.0.0.<run>` / versionCode `1000+<run>`.
//   macOS has no CI stamp yet (MARKETING_VERSION `1.0`,
//   CURRENT_PROJECT_VERSION `1`): `macInstalledRun` takes
//   the last dotted component of CFBundleShortVersionString
//   when it carries a run (`1.0.<run>`, >= 2 dots), else
//   the build number minus 1000 when the build is >= 1000,
//   else 0. The installed `1.0` / build `1` is run 0, so
//   every published macOS release counts as newer — the
//   same honesty as an Android dev build. The macOS
//   marketing version is two-component by convention
//   (`1.0`), so a three-component versionName
//   (`1.0.<run>`) is a run stamp by construction; a
//   three-component name with a zero run (`2.0.0`) reads
//   run 0 even when the build is >= 1000 — the build
//   fallback applies only to two-component names. Release tags
//   parse unchanged: `v1.0.<run>` -> <run>.
// - D76.8 the rest is verbatim: run strictly newer AND an
//   installable asset AND tag != skipped tag; a skip never
//   hides a newer tag; malformed payloads parse to nil,
//   never a crash; digest `sha256:<hex>` lowercased;
//   size -1 when absent.
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending): none — pure
// Foundation, no base import, no platform API beyond
// JSONSerialization.

/// One downloadable asset attached to a GitHub release.
struct MacReleaseAsset: Equatable {
    let name: String
    let downloadUrl: String
    /// Byte size reported by the API, or -1 when the payload carried none.
    let sizeBytes: Int64
    /// Lower-case hex SHA-256 from the asset's `digest` field ("sha256:<hex>"), or nil when absent.
    let sha256: String?
}

/// The subset of a GitHub release the self-updater needs.
struct MacReleaseInfo: Equatable {
    let tag: String
    /// Human-readable release name, or nil when the release has none.
    let name: String?
    /// Publish run parsed from the tag (`v1.0.<run>`), or nil when the tag carries no run number.
    let run: Int?
    /// The installable `.dmg` / `.pkg` asset, or nil when the release carries none.
    let asset: MacReleaseAsset?
}

/**
 * Extract the publish run from a release tag or a version
 * name: `"v1.0.15"` / `"1.0.15"` -> 15. A leading `v` is
 * optional. Returns nil when the last dotted component is
 * not a number. (Trunk `runFromVersion`, unchanged.)
 */
func macRunFromVersion(_ version: String?) -> Int? {
    guard var clean = version?.trimmingCharacters(in: .whitespacesAndNewlines),
          !clean.isEmpty else { return nil }
    if clean.hasPrefix("v") || clean.hasPrefix("V") { clean.removeFirst() }
    guard !clean.isEmpty else { return nil }
    // omittingEmptySubsequences: false — "2.0.0." must yield
    // nil (empty last component), the trunk's
    // `substringAfterLast('.').toIntOrNull()` behaviour; the
    // default split would drop the empty tail and read 0.
    guard let last = clean.split(separator: ".", omittingEmptySubsequences: false).last else { return nil }
    return Int(last)
}

/**
 * The installed build's publish run. macOS has no CI stamp
 * yet: a version name that carries a run (`1.0.<run>`, at
 * least two dots) yields it; otherwise the build number
 * minus 1000 when the build is >= 1000; otherwise 0.
 * Plain local builds (versionName `"1.0"`, build `1`)
 * yield run 0, so every published release counts as newer.
 */
func macInstalledRun(versionName: String?, buildNumber: Int) -> Int {
    if let run = macRunFromVersion(versionName),
       macVersionNameHasRun(versionName) {
        return run
    }
    if buildNumber >= 1000 { return buildNumber - 1000 }
    return 0
}

/**
 * True when `versionName` is a full run stamp (`1.0.<run>`),
 * false for the bare local default `"1.0"` whose trailing 0
 * is the minor version, not a run. (Trunk
 * `versionNameHasRun`, re-pinned: macOS needs >= 2 dots
 * for its three-component `1.0.<run>` stamp, where Android
 * needs >= 3 for `2.0.0.<run>` — D76.3.)
 */
private func macVersionNameHasRun(_ versionName: String?) -> Bool {
    guard var clean = versionName?.trimmingCharacters(in: .whitespacesAndNewlines),
          !clean.isEmpty else { return false }
    if clean.hasPrefix("v") || clean.hasPrefix("V") { clean.removeFirst() }
    return clean.filter { $0 == "." }.count >= 2
}

/**
 * First asset whose name ends in `.dmg` (the published disk
 * image), else the first ending in `.pkg` (the installer
 * package), or nil. Case-insensitive, first wins — the
 * trunk's `selectApkAsset` shape with the macOS asset
 * types (D76.1).
 */
func macSelectInstallableAsset(_ assets: [MacReleaseAsset]) -> MacReleaseAsset? {
    if let dmg = assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") }) {
        return dmg
    }
    return assets.first(where: { $0.name.lowercased().hasSuffix(".pkg") })
}

/**
 * An update is offered iff the release run is strictly newer
 * than the installed run, the release actually carries an
 * installable asset, and the user has not skipped exactly
 * this tag. A newer release has a different tag, so a skip
 * never hides future releases. (Trunk `isUpdateAvailable`,
 * unchanged apart from the asset type.)
 */
func macIsUpdateAvailable(_ release: MacReleaseInfo, installedRun: Int, skippedTag: String?) -> Bool {
    guard let run = release.run else { return false }
    if run <= installedRun { return false }
    if release.asset == nil { return false }
    if let skipped = skippedTag, !skipped.isEmpty, release.tag == skipped { return false }
    return true
}

/**
 * Parse a GitHub `GET /repos/Kaleaon/linkpoint-mac/releases/latest`
 * payload. Returns nil on any malformed input — a bad payload
 * must read as "no update", never as a crash. (Trunk
 * `parseReleaseJson`, JSONSerialization in place of
 * org.json — same nil-on-malformed contract.)
 */
func macParseReleaseJson(_ json: String) -> MacReleaseInfo? {
    guard let data = json.data(using: .utf8),
          let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let tag = root["tag_name"] as? String,
          !tag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        return nil
    }
    var assets: [MacReleaseAsset] = []
    if let list = root["assets"] as? [[String: Any]] {
        for item in list {
            guard let name = item["name"] as? String, !name.isEmpty,
                  let url = item["browser_download_url"] as? String, !url.isEmpty else {
                continue
            }
            var sha: String? = nil
            if let digest = item["digest"] as? String, digest.hasPrefix("sha256:") {
                let hex = String(digest.dropFirst("sha256:".count)).lowercased()
                if !hex.isEmpty { sha = hex }
            }
            let size: Int64
            if let number = item["size"] as? NSNumber {
                size = number.int64Value
            } else {
                size = -1
            }
            assets.append(MacReleaseAsset(
                name: name, downloadUrl: url, sizeBytes: size, sha256: sha))
        }
    }
    let releaseName: String?
    if let name = root["name"] as? String, !name.isEmpty {
        releaseName = name
    } else {
        releaseName = nil
    }
    return MacReleaseInfo(
        tag: tag,
        name: releaseName,
        run: macRunFromVersion(tag),
        asset: macSelectInstallableAsset(assets))
}
