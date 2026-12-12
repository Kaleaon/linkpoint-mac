import Foundation

// Mirror cycle 503 (macOS) — Android ce10de8b
// "fix(login): raise login/seed response caps so large
// accounts can connect" (parent bca61a0a, in delta
// bca61a0a..8707335d; 3 files +150/-3), read exactly via
// PAT gh.py/gh_compare (GH_LIMIT=1000000, uppercase GET).
//
// Exact Android semantics:
//  - LoginClient.MAX_XMLRPC_RESPONSE_BYTES 1 MiB ->
//    16 MiB (= Http.DEFAULT_MAX_RESPONSE_BYTES): the
//    login_to_simulator reply carries account-scaled
//    inventory skeleton / buddy list / gestures, and a
//    large Agni account legitimately exceeds 1 MiB
//    (Erin, 2.0.247: "HTTP response body exceed limit
//    of 1048576 bytes" blocked login outright).
//  - Caps.MAX_SEED_RESPONSE_BYTES = 8 MiB (new): the
//    seed reply embeds the full capability map plus
//    inline SimulatorFeatures; fetchWithFeatures now
//    passes it instead of the 1 MiB capability cap.
//  - Caps.MAX_EVENT_QUEUE_RESPONSE_BYTES = 8 MiB
//    (new): an EventQueueGet batch scales with queued
//    activity; the EventQueue poll now passes it.
//  - Unchanged at 1 MiB: Login.MAX_GRID_INFO_RESPONSE_
//    BYTES (/get_grid_info, small fixed-shape) and
//    Caps.MAX_CAPABILITY_RESPONSE_BYTES (small
//    fixed-shape replies: SetDisplayName,
//    SimulatorFeatures, GetDisplayNames, legacy
//    material).
//  - Caps are inclusive byte bounds enforced by the
//    transport (readBoundedBytes): exactly-at-cap
//    proceeds, cap+1 throws. Error bodies still shrink
//    to 64 KiB via effectiveResponseCap (cycle 455).
//
// macOS PARAMETERS (translation, never an iOS/Android
// copy): the login/seed/EventQueue HTTP seam is
// base-owned (commonMain + appleMain actual; base is
// U-67 in flight, untouched here), so this shell pins
// the per-surface caps the base actual must pass and
// classifies surfaces for the desktop shell's session
// layer (mouse+keyboard, multi-window; no touch /
// safe-area / iOS lifecycle parameters). The single
// pinned source stays MacHttpByteCaps (cycle 455),
// whose login/eventQueue pins this cycle raises and
// which gains seedBytes; this policy delegates to it
// so the values cannot diverge. Credited:
// MacHttpByteCaps bounded-read decisions
// (declared/accumulation/effective), MacViewerSession
// seed/EventQueue supervision (cycles 424/430/431).
//
// Defects recorded, not copied: Android's regression
// test exercises >1 MiB login and seed bodies and the
// 1 MiB small-cap boundary, but only asserts the
// EventQueue constant exceeds 1 MiB — it never drives
// an EventQueue poll at/over its cap, so the poll
// wiring is unproven there; the vectors here pin the
// EventQueue boundary explicitly. The seed fixture
// pads with a synthetic "Padding" cap entry rather
// than a realistic capability map (fixture shortcut,
// not behaviour). No semantic defect in the cap
// values themselves.
//
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacLoginSeedCaps503 {
    /// Response surfaces whose caps ce10de8b sets.
    enum Surface: Equatable {
        /// XML-RPC login_to_simulator (account-scaled).
        case loginXmlRpc
        /// /get_grid_info (small fixed-shape).
        case gridInfo
        /// Capability seed POST (map + inline features).
        case seedCapability
        /// EventQueueGet long-poll batch.
        case eventQueueGet
        /// Small fixed-shape capability replies.
        case smallCapability
    }

    static let loginXmlRpcBytes = MacHttpByteCaps.loginXmlRpcBytes
    static let gridInfoBytes = MacHttpByteCaps.gridInfoBytes
    static let seedBytes = MacHttpByteCaps.seedBytes
    static let eventQueueBytes = MacHttpByteCaps.eventQueueBytes
    static let smallCapabilityBytes = MacHttpByteCaps.capabilityBytes

    /// The exact cap Android passes for each surface.
    static func cap(for surface: Surface) -> Int {
        switch surface {
        case .loginXmlRpc: return loginXmlRpcBytes
        case .gridInfo: return gridInfoBytes
        case .seedCapability: return seedBytes
        case .eventQueueGet: return eventQueueBytes
        case .smallCapability: return smallCapabilityBytes
        }
    }

    /// Classify a capability by name: only the seed and
    /// EventQueueGet escape the 1 MiB small-capability
    /// cap; every other named capability (SetDisplayName,
    /// SimulatorFeatures, GetDisplayNames, legacy
    /// material, and anything unlisted) stays small.
    /// Matching is exact, as Android passes caps at
    /// fixed call sites, never by name lookup.
    static func surface(forCapability name: String) -> Surface {
        switch name {
        case "EventQueueGet": return .eventQueueGet
        default: return .smallCapability
        }
    }

    /// Inclusive streamed-byte bound: exactly-at-cap
    /// proceeds, one byte past throws (readBoundedBytes).
    static func allows(surface: Surface, byteCount: Int64) -> Bool {
        MacHttpByteCaps.accumulationAllowed(
            total: byteCount, cap: cap(for: surface))
    }

    /// Upfront declared-length bound for a surface.
    static func declaredAllows(
        surface: Surface, declaredLength: Int64, isHead: Bool = false
    ) -> Bool {
        MacHttpByteCaps.declaredAllowed(
            declaredLength: declaredLength,
            cap: cap(for: surface), isHead: isHead)
    }

    /// Effective cap after the cycle-455 error shrink:
    /// a >=400 reply on any surface caps at 64 KiB (or
    /// the smaller caller cap), so raising the success
    /// caps never raises the error-body bound.
    static func effectiveCap(surface: Surface, status: Int) -> Int? {
        MacHttpByteCaps.effectiveCap(
            status: status, maxResponseBytes: cap(for: surface))
    }
}
