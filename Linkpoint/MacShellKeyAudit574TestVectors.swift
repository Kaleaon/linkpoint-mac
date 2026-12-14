import Foundation

// Golden vectors for mirror cycle 574 (Linkpoint-Apple 1eaece17).
// Pure data + self-check; mirrored by the python replica run at
// landing time. UNVERIFIED-ON-APPLE.

enum MacShellKeyAudit574TestVectors {
    static let extensionSource = """
    public enum LocalizedStrings {
        public enum Login {
            public static let grid = L10nKey(rawValue: "login_grid")
        }
    }
    extension LocalizedStrings.Shell {
        public enum Login {
            public static let grid = L10nKey(rawValue: "shell_login_grid")
            public static let home = L10nKey(rawValue: "shell_login_home")
        }
        public enum Connected {
            public static let regionValue = L10nKey(rawValue: "shell_connected_region")
        }
    }
    extension LocalizedStrings.Shell {
        public enum Login {
            public static let grid = L10nKey(rawValue: "shell_login_grid_dup")
        }
    }
    public static let stray = L10nKey(rawValue: "stray_outside_namespace")
    """

    static func selfCheck() -> [String] {
        var failed: [String] = []
        let ext = MacShellKeyAudit574.extractTypedKeyMap(
            source: extensionSource, root: "LocalizedStrings")
        // Extension namespaces are recorded, not zero (origin defect).
        if ext.keys["Shell.Login.grid"] != "shell_login_grid" { failed.append("ext-shell-grid") }
        if ext.keys["Shell.Login.home"] != "shell_login_home" { failed.append("ext-shell-home") }
        if ext.keys["Shell.Connected.regionValue"] != "shell_connected_region" {
            failed.append("ext-shell-connected")
        }
        if ext.keys["Login.grid"] != "login_grid" { failed.append("nested-login-grid") }
        if ext.extensionNamespaces != ["Shell", "Shell"] { failed.append("ext-namespaces") }
        // Duplicate path keeps the first value and is reported.
        if ext.duplicates != ["Shell.Login.grid"] { failed.append("duplicate-reported") }
        // A key after the extension closes is not attributed to it.
        if ext.keys["stray"] != nil || ext.keys["Shell.stray"] != nil {
            failed.append("stray-not-attributed")
        }
        if ext.keys.count != 4 { failed.append("key-count") }
        // Required catalog keys.
        if MacShellKeyAudit574.missingRequiredKeys(catalogKeys: [])
            != ["shell_xr_return_to_window", "shell_xr_spatial_world"] {
            failed.append("missing-both")
        }
        if !MacShellKeyAudit574.missingRequiredKeys(
            catalogKeys: Set(MacShellKeyAudit574.requiredCatalogKeys)).isEmpty {
            failed.append("missing-none")
        }
        // Spatial fallback descriptor: keys only, non-modal, per window.
        var a = MacSpatialFallback574(windowID: "main", isShowingFallback: false)
        let b = MacSpatialFallback574(windowID: "alt", isShowingFallback: false)
        a.showFallback()
        if !a.isShowingFallback || b.isShowingFallback { failed.append("per-window-state") }
        a.returnToWindow()
        if a.isShowingFallback { failed.append("return-to-window") }
        if MacSpatialFallback574.titleKey != "shell_xr_spatial_world" { failed.append("title-key") }
        if MacSpatialFallback574.returnMenuKey != "shell_xr_return_to_window" {
            failed.append("menu-key")
        }
        if MacSpatialFallback574.isModal || MacSpatialFallback574.escapeClosesAppWindow {
            failed.append("non-modal-escape")
        }
        // Binaural inverse sign: front -> +x (right), not -x.
        let turned = MacBinauralSign574.worldFrontAfterInverseHeadTurn()
        if abs(turned.x - 1) > 1e-9 || abs(turned.y) > 1e-9 || abs(turned.z) > 1e-9 {
            failed.append("binaural-inverse-sign")
        }
        return failed
    }
}
