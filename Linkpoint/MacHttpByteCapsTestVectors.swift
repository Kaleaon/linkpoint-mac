import Foundation

// Mirror cycle 455 (macOS): Android PR #113 per-request HTTP
// byte caps (merge 39c53bfd). Vectors pin the exact caps and
// decision boundaries of MacHttpByteCaps; the live bounded
// read (macBoundedData) is wired into MacUpdateChecker and
// MacURLSessionTransport. Base Http seam remains the catch-up
// (U-67). Apple proof pending, UNVERIFIED-ON-APPLE.

enum MacHttpByteCapsTestVectors {
    static func pinnedVectors455() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias C = MacHttpByteCaps
        let mib = 1024 * 1024

        // Exact pinned caps.
        check("default16MiB", C.defaultMaxResponseBytes == 16 * mib)
        check("error64KiB", C.maxErrorResponseBytes == 64 * 1024)
        check("header64KiB", C.maxHeaderBytes == 64 * 1024)
        check("sound4MiB", C.soundBytes == 4 * mib)
        // Cycle 503 (Android ce10de8b) raised login to
        // 16 MiB and seed/EventQueueGet to 8 MiB.
        check("loginSeedCaps503",
              C.loginXmlRpcBytes == 16 * mib && C.seedBytes == 8 * mib
              && C.eventQueueBytes == 8 * mib)
        check("oneMiBDomains",
              C.gridInfoBytes == mib
              && C.gridSplashBytes == mib && C.capabilityBytes == mib
              && C.voiceSignalingBytes == mib
              && C.materialWriterBytes == mib && C.sessionRpcBytes == mib)
        check("asset32MiB",
              C.textureBytes == 32 * mib && C.meshBytes == 32 * mib
              && C.sculptBytes == 32 * mib
              && C.maxCacheableEntryBytes == 32 * mib)
        check("shellCaps",
              C.updateMetadataBytes == mib
              && C.diagnosticsResponseBytes == mib)

        // effectiveResponseCap boundaries.
        check("effectiveSuccess",
              C.effectiveCap(status: 200, maxResponseBytes: 16 * mib) == 16 * mib)
        check("effective399",
              C.effectiveCap(status: 399, maxResponseBytes: mib) == mib)
        check("effective400Shrinks",
              C.effectiveCap(status: 400, maxResponseBytes: mib) == 64 * 1024)
        check("effective500Shrinks",
              C.effectiveCap(status: 500, maxResponseBytes: 32 * mib) == 64 * 1024)
        check("effectiveSmallerCallerWins",
              C.effectiveCap(status: 404, maxResponseBytes: 1024) == 1024)
        check("effectiveZeroCap",
              C.effectiveCap(status: 200, maxResponseBytes: 0) == 0
              && C.effectiveCap(status: 500, maxResponseBytes: 0) == 0)
        check("effectiveNegativeNil",
              C.effectiveCap(status: 200, maxResponseBytes: -1) == nil)

        // Declared-length upfront decision (+ HEAD exemption).
        check("declaredEqualFits",
              C.declaredAllowed(declaredLength: Int64(mib), cap: mib))
        check("declaredOverRejected",
              !C.declaredAllowed(declaredLength: Int64(mib) + 1, cap: mib))
        check("declaredUnknownAllowed",
              C.declaredAllowed(declaredLength: -1, cap: mib))
        check("declaredHeadExempt",
              C.declaredAllowed(declaredLength: Int64(32 * mib),
                                cap: mib, isHead: true))

        // Initial capacity never trusts declared length.
        check("initialCapsAt64KiB",
              C.initialCapacity(declaredLength: Int64(32 * mib), cap: 32 * mib)
              == 65_536)
        check("initialSmallDeclared",
              C.initialCapacity(declaredLength: 100, cap: mib) == 100)
        check("initialUnknown",
              C.initialCapacity(declaredLength: -1, cap: mib) == 8_192
              && C.initialCapacity(declaredLength: 0, cap: 100) == 100)

        // Streaming accumulation + cached hit + header budget.
        check("accumulationBoundary",
              C.accumulationAllowed(total: Int64(mib), cap: mib)
              && !C.accumulationAllowed(total: Int64(mib) + 1, cap: mib))
        check("cachedHitBoundary",
              C.cachedHitAllowed(size: mib, cap: mib)
              && !C.cachedHitAllowed(size: mib + 1, cap: mib))
        check("headerBoundary",
              C.headerAllowed(bytesRead: 64 * 1024)
              && !C.headerAllowed(bytesRead: 64 * 1024 + 1))

        // Chunked size-line decisions.
        check("chunkAccept",
              C.chunkDecision(sizeLine: "a", totalRead: 0, cap: mib)
              == .accept(10))
        check("chunkExtensionStripped",
              C.chunkDecision(sizeLine: "10; ext=1", totalRead: 0, cap: mib)
              == .accept(16))
        check("chunkTerminal",
              C.chunkDecision(sizeLine: "0", totalRead: 5, cap: mib)
              == .terminal)
        check("chunkSignedInvalid",
              C.chunkDecision(sizeLine: "-1", totalRead: 0, cap: mib) == .invalid
              && C.chunkDecision(sizeLine: "+1", totalRead: 0, cap: mib) == .invalid)
        check("chunkEmptyAndGarbageInvalid",
              C.chunkDecision(sizeLine: "", totalRead: 0, cap: mib) == .invalid
              && C.chunkDecision(sizeLine: "zz", totalRead: 0, cap: mib) == .invalid)
        check("chunkOverflowInvalid",
              C.chunkDecision(sizeLine: "fffffffffffffffff",
                              totalRead: 0, cap: mib) == .invalid)
        check("chunkExceedsRemaining",
              C.chunkDecision(sizeLine: "100001", totalRead: 0, cap: mib)
              == .exceedsCap
              && C.chunkDecision(sizeLine: "1", totalRead: Int64(mib), cap: mib)
              == .exceedsCap)
        check("chunkExactlyRemaining",
              C.chunkDecision(sizeLine: "100000", totalRead: 0, cap: mib)
              == .accept(Int64(mib)))

        return failures
    }
}
