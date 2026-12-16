import Foundation
import UserNotifications

// MARK: - Event-reminder notification actions (cycle 680)
//
// Advances G-679-mac-1: cycle 679 scheduled trigger
// notifications but a tap only opened the app. This file
// adds the Notification Center delegate with an explicit
// Teleport action in macOS parameters. The action never
// teleports silently: it routes the reminder's canonical
// SLURL through the app's existing external-SLURL flow
// (connected -> confirm sheet, disconnected -> login
// start-location prefill), exactly like an OS deep link.
// Default tap still only opens the app; dismiss and
// foreign/invalid payloads do nothing. No iOS code, no
// Android alarm copy. UNVERIFIED-ON-APPLE.

public enum MacEventNotificationOutcome680: Equatable {
    case ignore
    case openApp
    case teleport(slurl: String)
}

public enum MacEventNotificationActionPolicy680 {
    public static let categoryIdentifier =
        "linkpoint.event-reminder"
    public static let teleportActionIdentifier =
        "linkpoint.event-reminder.teleport"
    public static let teleportActionTitle = "Teleport"
    /// UNNotificationDefaultActionIdentifier, spelled out
    /// so the policy stays pure and testable.
    public static let defaultActionIdentifier =
        "com.apple.UNNotificationDefaultActionIdentifier"
    public static let dismissActionIdentifier =
        "com.apple.UNNotificationDismissActionIdentifier"

    /// A teleport target must be a native SLURL with a
    /// region: secondlife:// / sl:// / hop:// plus a
    /// non-empty host (the percent-encoded region name in
    /// the canonical form cycle 678 formats). Anything
    /// else in userInfo is not acted on.
    public static func validSlurl(
        _ raw: String?
    ) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(
            in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              ["secondlife", "sl", "hop"].contains(scheme),
              let host = url.host, !host.isEmpty
        else { return nil }
        return trimmed
    }

    /// Resolve one notification response. Only our own
    /// category is handled; only the explicit Teleport
    /// action teleports, and only with a valid SLURL.
    public static func resolve(
        categoryIdentifier: String,
        actionIdentifier: String,
        slurl: String?
    ) -> MacEventNotificationOutcome680 {
        guard categoryIdentifier == self.categoryIdentifier
        else { return .ignore }
        switch actionIdentifier {
        case teleportActionIdentifier:
            guard let target = validSlurl(slurl)
            else { return .openApp }
            return .teleport(slurl: target)
        case defaultActionIdentifier:
            return .openApp
        default:
            return .ignore
        }
    }
}

/// Notification Center delegate: registers the reminder
/// category (Teleport action, foreground) and forwards
/// resolved outcomes to the app. Install is idempotent;
/// the app owns the single instance at app level so the
/// delegate (held weakly by the center) stays alive.
public final class MacEventNotificationDelegate680:
    NSObject, UNUserNotificationCenterDelegate {
    /// Set by the app: receives the validated SLURL and
    /// routes it through the external-SLURL flow.
    public var onTeleportSlurl: ((String) -> Void)?
    private var installed = false

    public override init() { super.init() }

    public func install() {
        let center = UNUserNotificationCenter.current()
        let teleport = UNNotificationAction(
            identifier: MacEventNotificationActionPolicy680
                .teleportActionIdentifier,
            title: MacEventNotificationActionPolicy680
                .teleportActionTitle,
            options: [.foreground])
        let category = UNNotificationCategory(
            identifier: MacEventNotificationActionPolicy680
                .categoryIdentifier,
            actions: [teleport],
            intentIdentifiers: [],
            options: [.customDismissAction])
        center.setNotificationCategories([category])
        if !installed {
            center.delegate = self
            installed = true
        }
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler:
            @escaping () -> Void
    ) {
        let content = response.notification.request.content
        let outcome = MacEventNotificationActionPolicy680
            .resolve(
                categoryIdentifier:
                    content.categoryIdentifier,
                actionIdentifier: response.actionIdentifier,
                slurl: content.userInfo["slurl"] as? String)
        if case .teleport(let slurl) = outcome {
            onTeleportSlurl?(slurl)
        }
        completionHandler()
    }

    /// Reminders are time-sensitive desktop alerts: show
    /// the banner even while Linkpoint is frontmost, so a
    /// trigger during a session is not silently swallowed.
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler:
            @escaping (UNNotificationPresentationOptions)
                -> Void
    ) {
        let category = notification.request.content
            .categoryIdentifier
        if category == MacEventNotificationActionPolicy680
            .categoryIdentifier {
            completionHandler([.banner, .sound])
        } else {
            completionHandler([])
        }
    }
}
