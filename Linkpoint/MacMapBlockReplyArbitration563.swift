// Linkpoint for macOS — MapBlockReply arbitration between a region
// search and a concurrent teleport lookup (mirror cycle 563).
//
// Translation of Android PR #579 "Fix 4 broken main unit tests and
// stabilize flaky core inventory test" (merge 38d0bdcf, 6 files
// +78/-33) into macOS parameters: mouse + keyboard, multi-window
// resizable desktop UI (a Places/search window and a world window
// can hold a region search and a teleport lookup at the same time),
// menu-bar/keyboard teleport entry points, macOS sandbox. Never
// iOS touch/single-window/safe-area parameters.
//
// The substantive contract in PR #579 is the ViewerSession race
// fix, not its test-harness parts (BuildManifestIntegrityTest
// liveTest source-set scoping and the inventory StateFlow collector
// stabilization are Android-test-only and are not mirrored):
//
//   An empty or canonical-sentinel MapBlockReply that arrives while
//   a region search is active must NOT complete (and thereby fail)
//   a concurrent teleport lookup. Before the fix the guard was
//   "search did not complete on this packet"; an empty reply for
//   the teleport target's own MapNameRequest, arriving while the
//   search was still in flight, was misread as the teleport
//   sentinel. The fix keys the guard on search *activity* for the
//   whole packet: sentinelForTeleport requires no active search,
//   even if that search completes on this very packet.
//
// Second contract: mesh-asset diagnostic numbers format with a
// root/POSIX locale (Android Locale.ROOT, replacing Locale.US and
// its line-range allowlist in UiLocalizationCoverageTest) — the
// decimal separator in a diagnostic readout never follows the
// user's locale, and no hardcoded en-US formatting remains.
//
// Foundation-only policy; the base session/MapBlockReply dispatch
// consumes these decisions (live wiring owed, G-563-mac-1). No
// protocol behaviour is invented: MapNameRequest/MapBlockReply
// themselves stay in the base. UNVERIFIED-ON-APPLE (no Xcode).

import Foundation

/// One MapBlockReply block, reduced to the fields arbitration
/// reads. Coordinates are grid coordinates as delivered.
struct MacMapBlock563: Equatable {
    let x: Int
    let y: Int
    let name: String

    /// Canonical end-of-reply sentinel: origin block, blank name.
    var isCanonicalSentinel: Bool {
        x == 0 && y == 0 && name.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

/// Per-window arbitration state. macOS is multi-window: each
/// window that can search or teleport owns one of these, so a
/// search in one window never suppresses a teleport sentinel in
/// another window that shares the session.
struct MacMapBlockArbitrationState563: Equatable {
    /// A region search is in flight in this window.
    var searchActive: Bool
    /// A teleport lookup waiter is in flight in this window.
    var teleportWaiterActive: Bool
    /// Teleport target region name, nil for an untargeted lookup.
    var teleportTargetName: String?
    /// Monotonic deadline (ms) until which an empty reply is
    /// still attributable to the outstanding map-block request.
    var mapBlockRequestActiveUntilMs: Int64
}

enum MacMapBlockReplyDecision563: Equatable {
    /// Reply carries nothing either waiter may act on.
    case ignore
    /// Feed the blocks to the active region search only; the
    /// teleport waiter stays pending (the PR #579 race fix).
    case deliverToSearchOnly
    /// Complete the teleport waiter with these blocks (target
    /// matched, untargeted lookup, or a true sentinel with no
    /// search active). `alsoDeliverToSearch` is true when a
    /// search was active for this packet and must still receive
    /// the blocks before/alongside completion.
    case completeTeleport(alsoDeliverToSearch: Bool)
}

enum MacMapBlockReplyArbitration563 {

    /// Decide one MapBlockReply packet. `searchActive` is sampled
    /// for the whole packet: even when this packet completes the
    /// search, its sentinel/empty shape must not complete the
    /// teleport waiter (Android: `searchActive`, not
    /// `searchCompletedThisPacket`).
    static func decide(
        blocks: [MacMapBlock563],
        state: MacMapBlockArbitrationState563,
        monotonicNowMs: Int64
    ) -> MacMapBlockReplyDecision563 {
        let canonicalSentinel = blocks.contains { $0.isCanonicalSentinel }
        let emptyReplyWithoutMapBlocks =
            blocks.isEmpty && monotonicNowMs >= state.mapBlockRequestActiveUntilMs
        let sentinelForTeleport =
            !state.searchActive && (canonicalSentinel || emptyReplyWithoutMapBlocks)

        guard state.teleportWaiterActive else {
            return state.searchActive ? .deliverToSearchOnly : .ignore
        }
        let matched = state.teleportTargetName.map { target in
            blocks.contains { $0.name.caseInsensitiveCompare(target) == .orderedSame }
        } ?? false
        if state.teleportTargetName == nil || matched || sentinelForTeleport {
            return .completeTeleport(alsoDeliverToSearch: state.searchActive)
        }
        return state.searchActive ? .deliverToSearchOnly : .ignore
    }
}

/// Root-locale diagnostic formatting (Android Locale.ROOT). The
/// POSIX locale pins "." as the decimal separator on every Mac,
/// whatever the user's region settings; user-facing numbers keep
/// using the user's locale elsewhere and never come through here.
enum MacDiagnosticNumber563 {
    static let rootLocale = Locale(identifier: "en_US_POSIX")

    /// Fixed-fraction diagnostic number, e.g. scale/determinant at
    /// 3 digits, UV bounds at 2. Non-finite values render as the
    /// Java String.format spellings Android produced ("NaN",
    /// "Infinity", "-Infinity") so readouts stay comparable.
    static func fixed(_ value: Double, fractionDigits: Int) -> String {
        if value.isNaN { return "NaN" }
        if value.isInfinite { return value > 0 ? "Infinity" : "-Infinity" }
        return String(format: "%.\(max(0, fractionDigits))f",
                      locale: rootLocale, value)
    }

    /// Percentage diagnostic (Android "%.1f%%" of ratio * 100).
    static func percent1(_ ratio: Double) -> String {
        fixed(ratio * 100, fractionDigits: 1) + "%"
    }
}
