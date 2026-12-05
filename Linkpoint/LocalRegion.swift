import AppKit
import Foundation
import SwiftUI

// MARK: - On-device Local Region (Android PR #23, mirror cycle 180)
//
// A Swift mirror of the trunk's on-device single-region simulator
// (Kaleaon/Linkpoint-Android PR #23, merge `b9b7629c`, first parent
// `e70ddb41` — "Add on-device local region simulator", v2.0.0.97
// queue): the server itself lives in linkpoint-base
// (`LocalGridServer`, F180-B1) and the login/grid surface in base
// `Login.kt` / `XmlRpc.kt` (F180-B2/B3); this file is the macOS
// shell's own surface — the parity pins, the persisted hosting
// intent, the invite code, and the Settings pane — in macOS
// parameters, never a copy of the Android Compose UI or the iOS
// shell (DIFFERENT PARAMETERS RULE):
//
//   * No foreground service on macOS: the server runs in-process
//     while the app runs, and hosting ends when the app quits
//     (Android keeps a foreground notification; macOS has no
//     equivalent — a menu-bar status item is follow-up O180-4).
//     The pane shows the live status instead, and the toggle
//     persists the intent so the wiring cycle can start the
//     server from it.
//   * Keyboard-first desktop pane: a resizable Settings-window
//     tab (⌘, opens it), Tab-ordered Toggle + Picker, Copy
//     buttons on Tab + Space — no touch targets, no safe areas,
//     no sheets. The invite code is shown as text with a Copy
//     button (Android copies from a Compose row; same action,
//     desktop control).
//   * App Sandbox: hosting is already sandbox-legal — the
//     entitlements carry `com.apple.security.network.server`
//     (the simulator circuit's incoming UDP) and
//     `com.apple.security.network.client` (the login RPC). No
//     new entitlement is needed for this cycle.
//   * Resident identities persist in the container's
//     Application Support (`local-region/residents.properties`,
//     the Android `filesDir/local-grid/residents.properties`
//     path translated) — the base server reads and writes that
//     file; the shell never invents an identity of its own.
//   * The grid preset is LIVE today: the login screen offers
//     "On-device Local Region" (key `local`,
//     `http://127.0.0.1:19000/login`) and base `LoginClient`
//     already speaks the `login_to_simulator` XML-RPC to any
//     server answering there — the same way `.localOpenSim`
//     logs in against a locally-running OpenSim at :9000.
//     Only the HOSTING half waits on base (F180-B1).
//
// What the simulator is (trunk `LocalGridServer.kt`, 655 lines):
// a deliberately small, single-region OpenSim-compatible runtime
// — XML-RPC login, seed capabilities, a small inventory tree,
// one UDP region, prim/avatar updates, nearby chat. Scripts,
// physics, uploads, and region crossings are NOT implemented,
// and are not claimed here either (D180-9).

/// The on-device local region's fixed parameters, pinned from
/// Android PR #23 (`LocalGridServer` companion + `Grid.LOCAL`).
/// Every value below is a trunk value, not a macOS invention.
enum LocalRegion {
    /// The HTTP port the simulator listens on (trunk
    /// `DEFAULT_HTTP_PORT`). The grid preset's login URL is built
    /// from it — never a different port.
    static let httpPort = 19000
    /// The UDP port the region circuit listens on (trunk
    /// `DEFAULT_UDP_PORT`).
    static let udpPort = 19001

    /// The region's name as the handshake and the grid-info
    /// document report it (trunk `REGION_NAME`).
    static let regionName = "Linkpoint Local"
    /// The region's grid coordinates (trunk `REGION_X` /
    /// `REGION_Y`); the login reply reports them × 256.
    static let regionX = 1000
    static let regionY = 1000
    /// The flat terrain height in metres (trunk
    /// `TERRAIN_HEIGHT`); every LayerData patch is this height.
    static let terrainHeight: Float = 24
    /// The water height in metres (trunk `WATER_HEIGHT`).
    static let waterHeight: Float = 20
    /// Where an avatar spawns: the region centre, one metre
    /// above the terrain (trunk `CompleteAgentMovement`:
    /// 128 / 128 / `TERRAIN_HEIGHT + 1`).
    static let spawnX: Float = 128
    static let spawnY: Float = 128
    static let spawnZ: Float = terrainHeight + 1

    /// The login URL the grid preset carries (trunk
    /// `Grid.LOCAL.loginUrl`, `LocalGridServer.Endpoint.loginUrl`).
    static let loginURL = "http://127.0.0.1:\(httpPort)/login"
    /// The grid-info document URL (trunk `/get_grid_info`).
    static let gridInfoURL = "http://127.0.0.1:\(httpPort)/get_grid_info"

    /// The invite code is 8 decimal digits (trunk `Prefs`:
    /// `SecureRandom().nextInt(100_000_000)` zero-padded to 8).
    static let inviteCodeLength = 8
    /// The login reply's welcome text (trunk `login()`).
    static let welcomeMessage = "Welcome to Linkpoint Local Region"
    /// Nearby chat is capped at 1024 characters (trunk
    /// `ChatFromViewer`: `text.take(1024)`).
    static let maxChatLength = 1024
    /// The event-queue long poll waits 8 s per poll (trunk
    /// `EVENT_QUEUE_POLL_MS`).
    static let eventQueuePollMilliseconds = 8_000

    /// The four starter prims (trunk `SCENE_OBJECTS`, local ids
    /// 1–4): a 2 m cube at the spawn, a 2×2×3 m block east, and
    /// two 3×3×2 m blocks west and north. The renderer remainder
    /// (turning these `ObjectUpdate`s into Filament prims) is the
    /// next chunk, O180-2 — this cycle pins the scene, it does
    /// not render it.
    static let starterObjects: [(localId: Int, x: Float, y: Float, z: Float, sx: Float, sy: Float, sz: Float)] = [
        (1, 128, 128, terrainHeight + 1, 2, 2, 2),
        (2, 134, 128, terrainHeight + 1.5, 2, 2, 3),
        (3, 122, 128, terrainHeight + 1, 3, 3, 2),
        (4, 128, 134, terrainHeight + 1, 3, 3, 2),
    ]

    /// The starter inventory (trunk `inventorySkeleton` +
    /// `inventory()`): the root plus three folders, each with
    /// one starter item. The folder type numbers are the
    /// trunk's (`Objects` 6, `Notecards` 7, `Textures` 0).
    static let inventoryFolders: [(name: String, type: Int, starterItem: String)] = [
        ("Objects", 6, "Starter cube"),
        ("Notecards", 7, "Welcome"),
        ("Textures", 0, "Local texture"),
    ]

    /// True when the host is a private LAN address (trunk
    /// `LocalGridService.isPrivateLanAddress`: 10/8,
    /// 172.16/12, 192.168/16). LAN sharing never advertises a
    /// public address — the trunk throws instead, and so does
    /// this shell (D180-6).
    static func isPrivateLANAddress(_ host: String) -> Bool {
        let octets = host.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4 else { return false }
        return octets[0] == 10
            || (octets[0] == 172 && (16...31).contains(octets[1]))
            || (octets[0] == 192 && octets[1] == 168)
    }

    /// The Mac's private LAN address for share mode (trunk
    /// `LocalGridService.lanAddress`, translated): the first
    /// private IPv4 address on a non-loopback interface,
    /// preferring Wi-Fi (`en0`). Nil when no private LAN
    /// address exists — the caller reports that instead of
    /// falling back to a public address (D180-6).
    static func lanAddress() -> String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }
        var best: String?
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }
            guard let addr = current.pointee.ifa_addr,
                  addr.pointee.sa_family == UInt8(AF_INET),
                  let name = current.pointee.ifa_name,
                  (current.pointee.ifa_flags & UInt32(IFF_LOOPBACK)) == 0
            else { continue }
            let interfaceName = String(cString: name)
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(
                addr, socklen_t(addr.pointee.sa_len),
                &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            guard result == 0 else { continue }
            let ip = String(cString: host)
            guard isPrivateLANAddress(ip) else { continue }
            if interfaceName == "en0" { return ip }
            if best == nil { best = ip }
        }
        return best
    }

    /// Where resident identities persist (trunk
    /// `residents.properties`, Android
    /// `filesDir/local-grid/residents.properties` translated to
    /// the sandbox container's Application Support). The base
    /// server owns the file's format (`name → "First Last"`,
    /// one line per resident); the shell only names the path
    /// so the pane can say where identities live.
    static var residentsFileURL: URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return support
            .appendingPathComponent("Linkpoint", isDirectory: true)
            .appendingPathComponent("local-region", isDirectory: true)
            .appendingPathComponent("residents.properties")
    }
}

// MARK: - Hosting status

/// The local region's hosting state as the Settings pane shows
/// it. `waitingOnBase` is the honest state until linkpoint-base
/// lands the server surface (F180-B1): the intent is stored,
/// nothing pretends to host.
enum LocalRegionStatus: Equatable {
    /// Not hosting (the toggle is off, or the app just launched
    /// with hosting off).
    case stopped
    /// The toggle is on but the base server surface has not
    /// landed yet — intent stored, nothing hosting (D180-4).
    case waitingOnBase
    /// The base server is starting (the wiring cycle's state).
    case starting
    /// Hosting: the login URL visitors use, whether LAN sharing
    /// is on, and the invite code when it is.
    case hosting(loginURL: String, shareable: Bool, inviteCode: String?)
    /// The base server failed to start, with the reason.
    case failed(String)

    /// The one-line status the pane shows.
    var summary: String {
        switch self {
        case .stopped:
            return "Host the fixed Linkpoint single-region sandbox"
        case .waitingOnBase:
            return "Waiting on linkpoint-base — hosting starts here once the server lands (F180-B1)"
        case .starting:
            return "Starting the single-region simulator"
        case .hosting(_, let shareable, _):
            return shareable
                ? "Running · visitors on this Wi-Fi/LAN can join"
                : "Running · this device only"
        case .failed(let message):
            return "Could not start · \(message)"
        }
    }
}

// MARK: - Store (persistence owner)

/// Owns the local-region hosting intent in `UserDefaults` and
/// the invite code in the Keychain — the trunk `Prefs`
/// (`localGridEnabled`, `localGridShareable`,
/// `localGridAccessCode`) translated to macOS parameters:
///
///   * Per-INSTALL, not per-account (the trunk's `Prefs` is one
///     `SharedPreferences` per install; the media-playback
///     precedent): no `setAccount`, no per-account file.
///   * The invite code is a SECRET, never a default: it lives
///     only in the Keychain (`MacKeychainStore`, the same
///     service as the password hashes), generated once with
///     `SecRandomCopyBytes` — never in UserDefaults, never in
///     a plist, never in a log (the password-hash precedent).
///   * The toggle persists the INTENT today; `apply()` derives
///     the status from it, and the server start itself is the
///     base follow-up (F180-B1) — the wiring cycle calls
///     `setHosting` from the live server instead of this stub.
@MainActor
final class LocalRegionStore: ObservableObject {
    @Published var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: Self.enabledKey)
            refreshStatus()
        }
    }
    @Published var shareable: Bool {
        didSet {
            defaults.set(shareable, forKey: Self.shareableKey)
            refreshStatus()
        }
    }
    @Published private(set) var status: LocalRegionStatus = .stopped

    private let defaults: UserDefaults
    private static let enabledKey = "app.linkpoint.mac.localRegion.enabled"
    private static let shareableKey = "app.linkpoint.mac.localRegion.shareable"
    private static let inviteCodeAccount = "local-region-invite-code"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.enabled = defaults.bool(forKey: Self.enabledKey)
        self.shareable = defaults.bool(forKey: Self.shareableKey)
        refreshStatus()
    }

    /// The invite code, generated once (8 digits, trunk
    /// `Prefs.localGridAccessCode`) and kept in the Keychain.
    /// In LAN mode the visitor enters it as the login
    /// password; in device-only mode no code is set and any
    /// password logs in (trunk `login()`: the code is checked
    /// only when one is configured).
    var inviteCode: String {
        if let stored = MacKeychainStore.secret(account: Self.inviteCodeAccount),
           !stored.isEmpty {
            return stored
        }
        let generated = Self.generateInviteCode()
        _ = MacKeychainStore.storeSecret(generated, account: Self.inviteCodeAccount)
        return MacKeychainStore.secret(account: Self.inviteCodeAccount)
            ?? generated
    }

    /// The login URL to show (and copy) in the pane: the LAN
    /// address in share mode, the loopback URL otherwise. The
    /// loopback URL is always the grid preset's URL, so it is
    /// copyable even while nothing hosts — it is the URL a
    /// second viewer on this Mac uses.
    var displayLoginURL: String {
        guard shareable, let lan = LocalRegion.lanAddress() else {
            return LocalRegion.loginURL
        }
        return "http://\(lan):\(LocalRegion.httpPort)/login"
    }

    /// The invite code to show, only in share mode (the trunk
    /// shows it only when `shareable && inviteCode != null`).
    var displayInviteCode: String? {
        shareable ? inviteCode : nil
    }

    /// Apply the stored intent. Today this only derives the
    /// status — the base server start is F180-B1, and the
    /// wiring cycle replaces this body with the real start
    /// (keeping the intent keys and the status derivation).
    func apply() {
        refreshStatus()
    }

    /// Stop hosting (the wiring cycle's `LocalGridServer.close`
    /// call goes here). Today it only clears the status — the
    /// intent keys are the toggle's, not this method's.
    func stop() {
        enabled = false
        refreshStatus()
    }

    /// The wiring cycle calls this from the live base server
    /// when it is actually hosting — the only path that may
    /// produce `.hosting`. Nothing in this file synthesises a
    /// hosting state on its own (D180-4).
    func setHosting(loginURL: String, shareable: Bool, inviteCode: String?) {
        status = .hosting(loginURL: loginURL, shareable: shareable, inviteCode: inviteCode)
    }

    private func refreshStatus() {
        if !enabled {
            status = .stopped
        } else {
            status = .waitingOnBase
        }
    }

    private static func generateInviteCode() -> String {
        var bytes = [UInt8](repeating: 0, count: 4)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let value: UInt32
        if status == errSecSuccess {
            value = bytes.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        } else {
            value = UInt32.random(in: 0...99_999_999)
        }
        return String(format: "%08d", value % 100_000_000)
    }
}

// MARK: - Settings pane

/// The Settings window's LOCAL REGION tab (mirror cycle 180):
/// the trunk's `LocalRegionSettingsPanel` (Android
/// `MoreScreens.kt`, "Settings & appearance → Your Local
/// Region") translated to a macOS Settings tab — a `Form` in
/// the app's Settings window, keyboard-first (Tab moves
/// through Toggle → Picker → Copy buttons, Space activates),
/// resizable desktop window, no sheets. The trunk's foreground
/// notification has no macOS equivalent; the pane's status
/// line is the visible surface instead (D180-5).
struct LocalRegionSettingsView: View {
    @ObservedObject var store: LocalRegionStore

    var body: some View {
        Form {
            Section {
                Text("A compact, single-region OpenSim-compatible sandbox with terrain, objects, local chat and a starter inventory. Resident names and inventory identities are saved on this Mac. After starting it, choose On-device Local Region on the login screen. Public-internet hosting, scripts and physics are not available in this first runtime.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Toggle("Run local region", isOn: $store.enabled)
                    .help("Start or stop the simulator on this Mac")
                Picker("Access", selection: $store.shareable) {
                    Text("Device only").tag(false)
                    Text("Share on Wi-Fi/LAN").tag(true)
                }
                .pickerStyle(.radioGroup)
                .help("Device only keeps the region on this Mac; sharing lets other Linkpoint viewers on the same local network visit")
                if store.shareable {
                    Text("Other Linkpoint viewers on the same local network can visit")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Only this app on this Mac can connect")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(store.status.summary)
                    .font(.callout)
                    .foregroundStyle(store.status == .waitingOnBase ? .secondary : .primary)
            } header: {
                Text("Your Local Region")
            }

            Section("Join") {
                HStack {
                    Text(store.displayLoginURL)
                        .font(.callout)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(store.displayLoginURL, forType: .string)
                    }
                    .help("Copy the login URL — add it as a custom grid on the visiting Linkpoint")
                }
                if let code = store.displayInviteCode {
                    HStack {
                        Text("Invite code: \(code)")
                            .font(.callout)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Copy") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(code, forType: .string)
                        }
                        .help("Copy the invite code — visitors enter it as the login password")
                    }
                    Text("Add this login URL as a custom grid on the visiting Linkpoint, then use the invite code as its password. Anyone with the shared code can choose a resident name. Use trusted Wi-Fi only; traffic is not encrypted.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if store.shareable && store.enabled {
                    Text("The share address appears after the server starts. Visitors enter it as a custom grid login URL.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("About this region") {
                Text("Region “\(LocalRegion.regionName)” at \(LocalRegion.regionX),\(LocalRegion.regionY) — flat terrain at \(Int(LocalRegion.terrainHeight)) m, water at \(Int(LocalRegion.waterHeight)) m, spawn at the centre. \(LocalRegion.starterObjects.count) starter prims, a starter inventory (Objects, Notecards, Textures), nearby chat, and resident identities saved in Application Support.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 640)
    }
}
