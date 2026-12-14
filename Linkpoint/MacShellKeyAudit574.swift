import Foundation

// MARK: - Shell typed-key audit + spatial fallback labels (mirror 574)
//
// Origin: Linkpoint-Apple 1eaece17 (parent 8fd942da) fixed the
// SwiftPM runtime test layer: (1) both extractTypedKeyMap copies
// ignored `extension LocalizedStrings.Shell {`, recording zero
// Shell.* typed keys; (2) the visionOS fallback hardcoded
// Text("Linkpoint Spatial World") / Button("Return to Window") —
// now catalog keys shell_xr_spatial_world /
// shell_xr_return_to_window (en/fr/ja) resolved with the
// environment locale; (3) the binaural head-quaternion inverse
// expectation was -1, correctly +1 (+x right, +y forward, +z up).
//
// macOS translation (never an iOS copy): there is no ImmersiveSpace
// here — the spatial fallback is a resizable desktop window with a
// View-menu item and keyboard shortcut, resolved through the mac
// catalog (macLocalizedString) at the call site, per window. The
// typed-key audit is a pure source-text policy so any future mac
// typed-key namespace declared in an extension is audited instead
// of silently recording zero keys (the origin defect). The
// binaural sign is pinned against the existing
// MacBinauralHrtf559.applyInverseHeadRotation, whose vectors
// previously covered identity only.
//
// Defects not copied: extension-blind key extraction, hardcoded
// fallback literals, wrong-sign inverse expectation, locale not
// propagated into the fallback scene. No Xcode here:
// UNVERIFIED-ON-APPLE.

/// Extension-aware typed-key extraction over Swift source text.
///
/// Recognises nested `enum` namespaces and
/// `extension <Root>.<Path> {` namespaces, recording
/// `static let <prop> = L10nKey(rawValue: "<key>")` declarations
/// as `"<Path>.<prop>": "<key>"` (root component dropped).
/// Brace depth pops namespaces, so keys declared after an
/// extension closes are never attributed to it. Duplicate paths
/// keep the first declaration and are reported, never silently
/// overwritten.
enum MacShellKeyAudit574 {
    struct Extraction: Equatable {
        var keys: [String: String] = [:]
        var duplicates: [String] = []
        var extensionNamespaces: [String] = []
    }

    static func extractTypedKeyMap(source: String, root: String) -> Extraction {
        var result = Extraction()
        var stack: [String] = []
        var stackDepths: [Int] = []
        var depth = 0
        for rawLine in source.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let opens = line.filter { $0 == "{" }.count
            let closes = line.filter { $0 == "}" }.count
            if trimmed.hasPrefix("extension \(root)."), trimmed.contains("{") {
                let after = trimmed.dropFirst("extension ".count)
                let dotted = after.prefix {
                    $0.isLetter || $0.isNumber || $0 == "_" || $0 == "."
                }
                let parts = dotted.split(separator: ".").map(String.init)
                if parts.count >= 2 {
                    depth += opens - closes
                    for part in parts {
                        stack.append(part)
                        stackDepths.append(depth)
                    }
                    result.extensionNamespaces.append(parts.dropFirst().joined(separator: "."))
                    continue
                }
            }
            if trimmed.contains("{"),
               trimmed.hasPrefix("enum ") || trimmed.hasPrefix("public enum ") {
                let afterEnum = trimmed.components(separatedBy: "enum ").dropFirst().joined(separator: "enum ")
                let name = afterEnum.prefix { $0.isLetter || $0.isNumber || $0 == "_" }
                if !name.isEmpty {
                    depth += opens - closes
                    stack.append(String(name))
                    stackDepths.append(depth)
                    continue
                }
            }
            if stack.first == root,
               let prop = typedKeyProperty(in: trimmed),
               let raw = typedKeyRawValue(in: trimmed) {
                let path = (Array(stack.dropFirst()) + [prop]).joined(separator: ".")
                if result.keys[path] == nil {
                    result.keys[path] = raw
                } else if !result.duplicates.contains(path) {
                    result.duplicates.append(path)
                }
            }
            depth += opens - closes
            while let top = stackDepths.last, depth < top {
                stackDepths.removeLast()
                stack.removeLast()
            }
        }
        return result
    }

    private static func typedKeyProperty(in trimmed: String) -> String? {
        for marker in ["public static let ", "static let "] {
            if let range = trimmed.range(of: marker) {
                let rest = trimmed[range.upperBound...]
                let name = rest.prefix { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "`" }
                let cleaned = name.replacingOccurrences(of: "`", with: "")
                return cleaned.isEmpty ? nil : cleaned
            }
        }
        return nil
    }

    private static func typedKeyRawValue(in trimmed: String) -> String? {
        guard let range = trimmed.range(of: "L10nKey(rawValue: \"") else { return nil }
        let rest = trimmed[range.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        let raw = String(rest[..<end])
        return raw.isEmpty ? nil : raw
    }

    /// Catalog keys the audit requires to exist (en/fr/ja) for the
    /// spatial fallback, in both shells.
    static let requiredCatalogKeys = [
        "shell_xr_return_to_window",
        "shell_xr_spatial_world",
    ]

    /// Required keys missing from a catalog key set, sorted.
    static func missingRequiredKeys(catalogKeys: Set<String>) -> [String] {
        requiredCatalogKeys.filter { !catalogKeys.contains($0) }.sorted()
    }
}

/// macOS spatial-fallback window descriptor. Labels are catalog
/// keys only — resolve with macLocalizedString at the call site so
/// a locale change re-renders the open window; never cache the
/// resolved string. State is per window: closing the fallback in
/// one window never touches another window or the XR session.
struct MacSpatialFallback574: Equatable {
    let windowID: String
    var isShowingFallback: Bool

    static let titleKey = "shell_xr_spatial_world"
    static let returnMenuKey = "shell_xr_return_to_window"
    /// View-menu shortcut for "Return to Window".
    static let returnShortcut = "cmd-opt-w"
    /// The fallback is a normal resizable window, not modal:
    /// other windows stay interactive and Escape returns focus
    /// to the main window instead of closing the app window.
    static let isModal = false
    static let escapeClosesAppWindow = false

    mutating func showFallback() { isShowingFallback = true }
    mutating func returnToWindow() { isShowingFallback = false }
}

/// Binaural inverse-rotation sign contract, in the ear-space
/// (right, forward, up) tuple convention of
/// MacBinauralHrtf559.applyInverseHeadRotation: head turned
/// +90 degrees about up, q = (0, 0, sqrt(1/2), sqrt(1/2)); a
/// front source (0, 1, 0) under the inverse (conjugate) rotation
/// lands at +x (right), not -x — the origin's corrected sign.
enum MacBinauralSign574 {
    static func worldFrontAfterInverseHeadTurn() -> MacVec3_559 {
        let s = (0.5).squareRoot()
        return MacBinauralHrtf559.applyInverseHeadRotation(
            MacVec3_559(x: 0, y: 1, z: 0), qx: 0, qy: 0, qz: s, qw: s)
    }
}
