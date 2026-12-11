import Foundation

// Mirror cycle 452 pinned vectors: version/release-metadata
// integrity. Pins the canonical source chain (pbxproj
// MARKETING_VERSION/CURRENT_PROJECT_VERSION -> Info.plist
// CFBundleShortVersionString/CFBundleVersion -> MacVersionPolicy)
// and the single fallback pair, so the pre-452 split
// (About/login "2.0.0" vs Updates/diagnostics "1.0" vs bug
// reports "") cannot silently return. Pure Foundation — no
// bundle, no socket. Run from a debug harness / first Xcode
// test target; on this VM verified by the python mirror in
// docs/MIRROR-CYCLE-452.md (no Xcode — Apple proof pending).

enum MacVersionPolicyTestVectors {
    static func pinnedVectors452() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias Policy = MacVersionPolicy

        // 1. Canonical keys are the bundle keys Xcode stamps
        // from MARKETING_VERSION / CURRENT_PROJECT_VERSION.
        out["canonicalKeys"] =
            Policy.marketingVersionKey == "CFBundleShortVersionString"
            && Policy.buildNumberKey == "CFBundleVersion"

        // 2. Fallback pair equals the pbxproj values at cycle
        // 452 (MARKETING_VERSION 1.0, CURRENT_PROJECT_VERSION 1,
        // both configurations). Moving one without the other
        // fails here first.
        out["fallbackPairMatchesPbxproj"] =
            Policy.fallbackMarketingVersion == "1.0"
            && Policy.fallbackBuildNumber == "1"

        // 3. A stamped bundle resolves to its stamp, verbatim.
        let stamped: [String: Any] = [
            "CFBundleShortVersionString": "1.0.7",
            "CFBundleVersion": "1007",
        ]
        out["stampedResolves"] =
            Policy.marketingVersion(info: stamped) == "1.0.7"
            && Policy.buildNumber(info: stamped) == "1007"
            && Policy.loginWireVersion(info: stamped) == "1.0.7"
            && Policy.displayLine(info: stamped)
                == "Version 1.0.7 (build 1007)"

        // 4. An unstamped bundle (nil / empty / missing keys)
        // resolves every display surface to the one fallback
        // pair — never "", never "2.0.0".
        out["unstampedSingleFallback"] =
            Policy.marketingVersion(info: nil) == "1.0"
            && Policy.buildNumber(info: nil) == "1"
            && Policy.marketingVersion(info: [:]) == "1.0"
            && Policy.displayLine(info: nil)
                == "Version 1.0 (build 1)"

        // 5. Blank and whitespace-only stamps are not versions.
        let blank: [String: Any] = [
            "CFBundleShortVersionString": "  ",
            "CFBundleVersion": "",
        ]
        out["blankStampFallsBack"] =
            Policy.marketingVersion(info: blank) == "1.0"
            && Policy.buildNumber(info: blank) == "1"

        // 6. An unexpanded build-setting placeholder (stamp
        // never ran) is rejected, not displayed or sent.
        let unexpanded: [String: Any] = [
            "CFBundleShortVersionString": "$(MARKETING_VERSION)",
            "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
        ]
        out["unexpandedPlaceholderRejected"] =
            Policy.marketingVersion(info: unexpanded) == "1.0"
            && Policy.buildNumber(info: unexpanded) == "1"
            && Policy.loginWireVersion(info: unexpanded) == "2.0.0"

        // 7. Surrounding whitespace on a real stamp is trimmed.
        let padded: [String: Any] = [
            "CFBundleShortVersionString": " 1.0.7\n",
            "CFBundleVersion": "\t1007 ",
        ]
        out["paddedStampTrimmed"] =
            Policy.marketingVersion(info: padded) == "1.0.7"
            && Policy.buildNumber(info: padded) == "1007"

        // 8. Non-string plist values (a malformed stamp) fall
        // back instead of crashing or stringifying garbage.
        let malformed: [String: Any] = [
            "CFBundleShortVersionString": 1.0,
            "CFBundleVersion": 1,
        ]
        out["malformedStampFallsBack"] =
            Policy.marketingVersion(info: malformed) == "1.0"
            && Policy.buildNumber(info: malformed) == "1"

        // 9. The login-wire fallback is the base
        // ViewerIdentity.VERSION and is distinct from the
        // display fallback by design (protocol identity, not
        // marketing version) — pinned so the distinction stays
        // deliberate, and so it never leaks into displayLine.
        out["loginWireFallbackDistinct"] =
            Policy.loginWireFallbackVersion == "2.0.0"
            && Policy.loginWireVersion(info: nil) == "2.0.0"
            && !Policy.displayLine(info: nil).contains("2.0.0")

        // 10. Partial stamp: marketing present, build missing
        // (and vice versa) — each key falls back independently.
        let partial: [String: Any] = [
            "CFBundleShortVersionString": "1.0.7",
        ]
        out["partialStampIndependent"] =
            Policy.marketingVersion(info: partial) == "1.0.7"
            && Policy.buildNumber(info: partial) == "1"

        return out
    }
}
