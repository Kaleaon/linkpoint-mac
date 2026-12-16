import Foundation

// MARK: - Event-notification action vectors (cycle 680)
//
// Pins G-679-mac-1: only our category, only the explicit
// Teleport action teleports, only with a valid native
// SLURL; default tap opens the app, dismiss/foreign/
// invalid payloads never teleport. UNVERIFIED-ON-APPLE.

enum MacEventNotificationAction680TestVectors {

    static func runAll() -> Bool {
        typealias P = MacEventNotificationActionPolicy680
        let cat = P.categoryIdentifier
        let good = "secondlife://Ahern/128/128/25"

        // Explicit Teleport + valid SLURL teleports.
        if P.resolve(categoryIdentifier: cat,
                     actionIdentifier:
                        P.teleportActionIdentifier,
                     slurl: good) != .teleport(slurl: good) {
            return false
        }
        // sl:// and hop:// forms, surrounding space trimmed.
        if P.validSlurl(" sl://Ahern/1/2/3 ")
            != "sl://Ahern/1/2/3" { return false }
        if P.validSlurl("hop://Ahern/1/2/3") == nil {
            return false
        }
        // Invalid targets never teleport.
        for bad in ["", "https://example.com/Ahern",
                    "secondlife://", "not a url", nil]
            as [String?] {
            if P.resolve(categoryIdentifier: cat,
                         actionIdentifier:
                            P.teleportActionIdentifier,
                         slurl: bad) != .openApp {
                return false
            }
        }
        // Default tap opens the app only, even with SLURL.
        if P.resolve(categoryIdentifier: cat,
                     actionIdentifier:
                        P.defaultActionIdentifier,
                     slurl: good) != .openApp {
            return false
        }
        // Dismiss and unknown actions are ignored.
        if P.resolve(categoryIdentifier: cat,
                     actionIdentifier:
                        P.dismissActionIdentifier,
                     slurl: good) != .ignore {
            return false
        }
        if P.resolve(categoryIdentifier: cat,
                     actionIdentifier: "something.else",
                     slurl: good) != .ignore {
            return false
        }
        // Foreign categories are never handled.
        if P.resolve(categoryIdentifier: "other.category",
                     actionIdentifier:
                        P.teleportActionIdentifier,
                     slurl: good) != .ignore {
            return false
        }
        return true
    }
}
