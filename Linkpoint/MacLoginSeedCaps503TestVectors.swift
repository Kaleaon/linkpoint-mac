import Foundation

// Mirror cycle 503 (macOS): Android ce10de8b login/seed
// caps. Vectors pin exact values, inclusive boundaries
// (including the EventQueue boundary Android's own test
// only asserts as a constant), capability-name
// classification, and the 64 KiB error shrink.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacLoginSeedCaps503TestVectors {
    static func pinnedVectors503() -> [String: Bool] {
        typealias P = MacLoginSeedCaps503
        let mib = 1024 * 1024
        var out: [String: Bool] = [:]

        // Exact cap values.
        out["login16MiB"] = P.loginXmlRpcBytes == 16 * mib
        out["loginMatchesDefault"] =
            P.loginXmlRpcBytes == MacHttpByteCaps.defaultMaxResponseBytes
        out["seed8MiB"] = P.seedBytes == 8 * mib
        out["eventQueue8MiB"] = P.eventQueueBytes == 8 * mib
        out["gridInfoStays1MiB"] = P.gridInfoBytes == mib
        out["smallCapabilityStays1MiB"] = P.smallCapabilityBytes == mib
        out["capLookup"] =
            P.cap(for: .loginXmlRpc) == 16 * mib
            && P.cap(for: .seedCapability) == 8 * mib
            && P.cap(for: .eventQueueGet) == 8 * mib
            && P.cap(for: .gridInfo) == mib
            && P.cap(for: .smallCapability) == mib
        // Single pinned source: policy delegates to
        // MacHttpByteCaps, never a divergent copy.
        out["delegatesToByteCaps"] =
            P.loginXmlRpcBytes == MacHttpByteCaps.loginXmlRpcBytes
            && P.seedBytes == MacHttpByteCaps.seedBytes
            && P.eventQueueBytes == MacHttpByteCaps.eventQueueBytes
            && P.gridInfoBytes == MacHttpByteCaps.gridInfoBytes
            && P.smallCapabilityBytes == MacHttpByteCaps.capabilityBytes

        // The regression itself: >1 MiB account-scaled
        // bodies proceed on login/seed/EventQueue.
        out["loginOver1MiBAllowed"] =
            P.allows(surface: .loginXmlRpc, byteCount: Int64(mib) + 1)
        out["seedOver1MiBAllowed"] =
            P.allows(surface: .seedCapability, byteCount: Int64(1200 * 1024))
        out["eventQueueOver1MiBAllowed"] =
            P.allows(surface: .eventQueueGet, byteCount: Int64(mib) + 1)
        out["smallOver1MiBRejected"] =
            !P.allows(surface: .smallCapability, byteCount: Int64(mib) + 1)
        out["gridInfoOver1MiBRejected"] =
            !P.allows(surface: .gridInfo, byteCount: Int64(mib) + 1)

        // Inclusive boundaries: at-cap fits, cap+1 throws.
        out["loginBoundary"] =
            P.allows(surface: .loginXmlRpc, byteCount: Int64(16 * mib))
            && !P.allows(surface: .loginXmlRpc, byteCount: Int64(16 * mib) + 1)
        out["seedBoundary"] =
            P.allows(surface: .seedCapability, byteCount: Int64(8 * mib))
            && !P.allows(surface: .seedCapability, byteCount: Int64(8 * mib) + 1)
        out["eventQueueBoundary"] =
            P.allows(surface: .eventQueueGet, byteCount: Int64(8 * mib))
            && !P.allows(surface: .eventQueueGet, byteCount: Int64(8 * mib) + 1)
        out["smallBoundary"] =
            P.allows(surface: .smallCapability, byteCount: Int64(mib))
            && !P.allows(surface: .smallCapability, byteCount: Int64(mib) + 1)
        out["zeroAllowed"] =
            P.allows(surface: .loginXmlRpc, byteCount: 0)
            && P.allows(surface: .seedCapability, byteCount: 0)

        // Declared-length upfront decisions.
        out["declaredLogin"] =
            P.declaredAllows(surface: .loginXmlRpc,
                             declaredLength: Int64(16 * mib))
            && !P.declaredAllows(surface: .loginXmlRpc,
                                 declaredLength: Int64(16 * mib) + 1)
        out["declaredSeed"] =
            P.declaredAllows(surface: .seedCapability,
                             declaredLength: Int64(8 * mib))
            && !P.declaredAllows(surface: .seedCapability,
                                 declaredLength: Int64(8 * mib) + 1)
        out["declaredUnknownAllowed"] =
            P.declaredAllows(surface: .eventQueueGet, declaredLength: -1)
        out["declaredHeadExempt"] =
            P.declaredAllows(surface: .smallCapability,
                             declaredLength: Int64(32 * mib), isHead: true)

        // Capability-name classification: only
        // EventQueueGet escapes the small cap by name;
        // the seed is a call site, not a capability name.
        out["classifyEventQueue"] =
            P.surface(forCapability: "EventQueueGet") == .eventQueueGet
        out["classifySmallNamed"] =
            P.surface(forCapability: "SetDisplayName") == .smallCapability
            && P.surface(forCapability: "SimulatorFeatures") == .smallCapability
            && P.surface(forCapability: "GetDisplayNames") == .smallCapability
        out["classifyUnlistedSmall"] =
            P.surface(forCapability: "GetTexture") == .smallCapability
            && P.surface(forCapability: "") == .smallCapability
            && P.surface(forCapability: "eventqueueget") == .smallCapability

        // Error shrink: raising success caps never raises
        // the >=400 error-body bound (64 KiB).
        out["errorShrinkLogin"] =
            P.effectiveCap(surface: .loginXmlRpc, status: 500) == 64 * 1024
        out["errorShrinkSeed"] =
            P.effectiveCap(surface: .seedCapability, status: 404) == 64 * 1024
        out["errorShrinkEventQueue"] =
            P.effectiveCap(surface: .eventQueueGet, status: 410) == 64 * 1024
        out["successKeepsCap"] =
            P.effectiveCap(surface: .loginXmlRpc, status: 200) == 16 * mib
            && P.effectiveCap(surface: .seedCapability, status: 200) == 8 * mib
            && P.effectiveCap(surface: .smallCapability, status: 399) == mib

        return out
    }
}
