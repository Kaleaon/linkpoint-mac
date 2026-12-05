import CryptoKit
import Foundation
import Security

// MARK: - Self-update signer-match gate (mirror cycle 183)
//
// The macOS translation of the trunk's
// `app/.../viewer/update/UpdateSigner.kt` (blob
// `1b6633f2594fc278fff7ba2f8b16f03329713110` at remote
// `76a562ab0df46ced4bb3e2e26dba1c6e054aac75`, parent exactly
// `24c0ee3d15400dcffae0caa6d9c50744781fa69e`): the downloaded
// update must be signed with the same key as the installed
// app, checked BEFORE the installer is ever handed the file,
// so a wrong-key download fails here with a plain-language
// error (and the caller deletes the file) instead of
// surfacing as an opaque installer refusal.
//
// macOS PARAMETERS (translation, never an Android copy):
// - D183.1 the comparison is the same pure digest-set
//   equality: two lists of raw certificate bytes match when
//   the SETS of their lower-case hex SHA-256 digests are
//   equal and neither side is empty. Order does not matter;
//   a subset or superset never matches; duplicates collapse.
//   CryptoKit SHA-256 replaces `java.security.MessageDigest`
//   (the D75.1 precedent — `MacDiskCache` already hashes
//   with CryptoKit).
// - D183.2 the certificate read is the Security framework,
//   not PackageManager: `SecStaticCodeCreateWithPath` +
//   `SecCodeCopySigningInformation` (`kSecCSSigningInformation`)
//   + `kSecCodeInfoCertificates`, with each certificate's DER
//   bytes from `SecCertificateCopyData`. The installed side
//   reads `Bundle.main.bundleURL`; the downloaded side reads
//   the downloaded `.dmg` / `.pkg` path. There is no Android
//   API-split equivalent: no GET_SIGNING_CERTIFICATES vs
//   GET_SIGNATURES fallback — one Security-framework read
//   covers every supported macOS version.
// - D183.3 the gate is fail-closed and never throws: any
//   failure — unknown bundle, unreadable file, missing
//   signing info, empty certificate list — returns false.
//   `MacUpdateController` deletes the file and surfaces the
//   plain-language failure on false, exactly as the trunk
//   does.
// - D183.4 the Developer ID match is the digest-set match
//   in effect: the same Developer ID certificate (and the
//   same chain) yields the same digest set; a different
//   Developer ID, a re-signed build under another key, or a
//   tampered file yields a different set. No separate
//   Team ID string comparison is invented — the chain
//   digests already bind the signer.
// - D183.5 Gatekeeper / notarization is the system backstop
//   for the CURRENT install path and is NOT replaced by this
//   gate: the user opens the downloaded `.dmg` / `.pkg`
//   themselves (D76.4 — never automatic), and Gatekeeper
//   checks the quarantine + notarization ticket at that
//   point. This gate is the in-app check BEFORE the hand-off
//   — defence in depth, not a Gatekeeper substitute. The
//   first real macOS release is still Joe-gated (O76.2);
//   no macOS release exists yet, so this gate has never run
//   against a real download.
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending): the
// `SecStaticCodeCreateWithPath` /
// `SecCodeCopySigningInformation` / `SecCertificateCopyData`
// spellings, and the `kSecCodeInfoCertificates` dictionary
// key. FIRST UPDATE LEG item: the downloaded-side read
// against a real signed `.dmg` (the `SecStaticCode` path
// over a disk image, not just a bundle) is verified when
// the first macOS release exists — until then the gate is
// fail-closed, so an unreadable download refuses rather
// than installs.

/// The signer-match half of the self-update verify gate.
enum MacUpdateSigner {

    /// Lower-case hex SHA-256 of `data` (the trunk's
    /// `sha256Hex` — `%02x` per byte, lower-case).
    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /**
     * True only when both sides carry at least one
     * certificate and the sets of SHA-256 digests of the raw
     * certificate bytes are equal. Order does not matter; an
     * empty side never matches.
     */
    static func signaturesMatch(installed: [Data], downloaded: [Data]) -> Bool {
        if installed.isEmpty || downloaded.isEmpty { return false }
        let installedDigests = Set(installed.map { sha256Hex($0) })
        let downloadedDigests = Set(downloaded.map { sha256Hex($0) })
        return installedDigests == downloadedDigests
    }

    /**
     * True when the file at `downloadedFile` is signed with
     * the installed app's key. Any failure — unknown bundle,
     * unreadable file, missing signing info — returns false,
     * never throws.
     */
    static func downloadMatchesInstalledSigner(downloadedFile: URL) -> Bool {
        guard let installed = signingCertificateData(for: Bundle.main.bundleURL) else {
            return false
        }
        guard let downloaded = signingCertificateData(for: downloadedFile) else {
            return false
        }
        return signaturesMatch(installed: installed, downloaded: downloaded)
    }

    /// The DER bytes of the code-signing certificate chain
    /// for the code at `file`, or nil when the code cannot be
    /// read or carries no certificates.
    private static func signingCertificateData(for file: URL) -> [Data]? {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(file as CFURL, [], &staticCode) == errSecSuccess,
              let staticCode else {
            return nil
        }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(
            staticCode,
            SecCSFlags(rawValue: kSecCSSigningInformation),
            &info) == errSecSuccess,
              let info else {
            return nil
        }
        guard let certificates = (info as NSDictionary)[kSecCodeInfoCertificates as String]
                as? [SecCertificate] else {
            return nil
        }
        let data = certificates.map { SecCertificateCopyData($0) as Data }
        return data.isEmpty ? nil : data
    }
}
