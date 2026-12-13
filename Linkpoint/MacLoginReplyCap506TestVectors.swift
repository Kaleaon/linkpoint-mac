import Foundation

// Mirror cycle 506 (macOS): Android PR #376 login
// reply size limit. Vectors pin the typed-error
// metadata/wording, cap-parameter resolution, the
// >1 MiB new-user regression, structured login
// failure mapping, and formatByteLimit.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacLoginReplyCap506TestVectors {
    static func pinnedVectors506() -> [String: Bool] {
        typealias P = MacLoginReplyCap506
        let mib = 1024 * 1024
        var out: [String: Bool] = [:]

        // Cap values are the cycle-503 pins, unchanged
        // by #376 (its body's 4 MiB caps claim is not
        // in the diff and must not regress these).
        out["login16MiB"] = P.defaultCap(for: .loginXmlRpc) == 16 * mib
        out["seed8MiB"] = P.defaultCap(for: .seedCapability) == 8 * mib
        out["eventQueue8MiB"] =
            P.defaultCap(for: .eventQueueGet) == 8 * mib
        out["gridInfo1MiB"] = P.defaultCap(for: .gridInfo) == mib
        out["smallCapability1MiB"] =
            P.defaultCap(for: .smallCapability) == mib
        out["delegatesTo503"] =
            P.defaultCap(for: .loginXmlRpc)
                == MacLoginSeedCaps503.loginXmlRpcBytes
            && P.defaultCap(for: .seedCapability)
                == MacHttpByteCaps.seedBytes

        // Cap-parameter resolution: default, shrink and
        // zero legal; negative and above-ceiling invalid
        // on every surface.
        out["resolveDefault"] =
            P.resolveCap(requested: nil, surface: .loginXmlRpc)
                == 16 * mib
            && P.resolveCap(requested: nil, surface: .seedCapability)
                == 8 * mib
            && P.resolveCap(requested: nil, surface: .eventQueueGet)
                == 8 * mib
        out["resolveShrink"] =
            P.resolveCap(requested: 512 * 1024, surface: .loginXmlRpc)
                == 512 * 1024
            && P.resolveCap(requested: 64 * 1024, surface: .seedCapability)
                == 64 * 1024
        out["resolveZero"] =
            P.resolveCap(requested: 0, surface: .loginXmlRpc) == 0
        out["resolveNegativeInvalid"] =
            P.resolveCap(requested: -1, surface: .loginXmlRpc) == nil
            && P.resolveCap(requested: -1, surface: .seedCapability) == nil
            && P.resolveCap(requested: -1, surface: .eventQueueGet) == nil
        out["resolveAboveCeilingInvalid"] =
            P.resolveCap(requested: 16 * mib + 1, surface: .loginXmlRpc)
                == nil
            && P.resolveCap(requested: 8 * mib + 1, surface: .seedCapability)
                == nil

        // The regression: a >1 MiB new-user login reply
        // fits the default cap; the same reply at a
        // shrunk cap is a typed oversize, fixed-length
        // and chunked (undeclared) alike.
        let newUserReply = Int64(3 * mib / 2)
        out["newUserReplyFits"] =
            P.decide(surface: .loginXmlRpc,
                     declaredLength: newUserReply,
                     streamedTotal: newUserReply)
                == .fits(effectiveCap: 16 * mib)
        out["newUserReplyShrunkDeclared"] =
            P.decide(surface: .loginXmlRpc,
                     requestedCap: 512 * 1024,
                     declaredLength: newUserReply,
                     streamedTotal: newUserReply)
                == .tooLarge(MacHttpResponseTooLarge(
                    maxBytes: 512 * 1024,
                    declaredLength: newUserReply))
        out["newUserReplyShrunkChunked"] =
            P.decide(surface: .loginXmlRpc,
                     requestedCap: 64 * 1024,
                     streamedTotal: newUserReply)
                == .tooLarge(MacHttpResponseTooLarge(
                    maxBytes: 64 * 1024))
        // >1 MiB LLSD seed reply fits 8 MiB, rejects at
        // a shrunk cap (origin HttpResponseCapTest).
        out["seedOver1MiBFits"] =
            P.decide(surface: .seedCapability,
                     declaredLength: 1_200_000,
                     streamedTotal: 1_200_000)
                == .fits(effectiveCap: 8 * mib)
        out["seedShrunkRejects"] =
            P.decide(surface: .seedCapability,
                     requestedCap: 512 * 1024,
                     declaredLength: 1_200_000)
                == .tooLarge(MacHttpResponseTooLarge(
                    maxBytes: 512 * 1024, declaredLength: 1_200_000))

        // Inclusive boundaries and invalid caps.
        out["atCapFits"] =
            P.decide(surface: .loginXmlRpc,
                     streamedTotal: Int64(16 * mib))
                == .fits(effectiveCap: 16 * mib)
        out["capPlusOneRejects"] =
            P.decide(surface: .loginXmlRpc,
                     streamedTotal: Int64(16 * mib) + 1)
                == .tooLarge(MacHttpResponseTooLarge(maxBytes: 16 * mib))
        out["zeroCapEmptyFits"] =
            P.decide(surface: .loginXmlRpc, requestedCap: 0)
                == .fits(effectiveCap: 0)
        out["zeroCapOneByteRejects"] =
            P.decide(surface: .loginXmlRpc, requestedCap: 0,
                     streamedTotal: 1)
                == .tooLarge(MacHttpResponseTooLarge(maxBytes: 0))
        out["invalidCapDecision"] =
            P.decide(surface: .eventQueueGet, requestedCap: -1)
                == .invalidCap
        // Streamed overflow preserves a known declared
        // length (Android drops it to -1; not copied).
        out["streamedKeepsDeclared"] =
            P.decide(surface: .loginXmlRpc, requestedCap: 1024,
                     declaredLength: 512, streamedTotal: 2048)
                == .tooLarge(MacHttpResponseTooLarge(
                    maxBytes: 1024, declaredLength: 512))
        // HEAD declared exemption (cycle 455) survives.
        out["headDeclaredExempt"] =
            P.decide(surface: .loginXmlRpc,
                     declaredLength: Int64(32 * mib), isHead: true)
                == .fits(effectiveCap: 16 * mib)

        // Error shrink: a >=400 login reply caps at
        // 64 KiB effective, distinct from the 16 MiB
        // requested cap in the structured failure.
        let errorDecision = P.decide(
            surface: .loginXmlRpc, status: 500,
            streamedTotal: Int64(128 * 1024))
        out["errorShrinkDecision"] =
            errorDecision == .tooLarge(MacHttpResponseTooLarge(
                maxBytes: 64 * 1024))
        if case .tooLarge(let error) = errorDecision {
            let failure = P.loginFailure(error)
            out["errorShrinkFailure"] =
                failure.maxBytes == 64 * 1024
                && failure.requestedCapBytes == 16 * mib
                && failure.message.contains("64 KiB")
        } else {
            out["errorShrinkFailure"] = false
        }

        // Typed-error metadata and exact wording.
        let declared = MacHttpResponseTooLarge(
            maxBytes: 64 * 1024, declaredLength: 200_000)
        out["declaredMetadata"] =
            declared.maxBytes == 64 * 1024
            && declared.declaredLength == 200_000
        out["declaredWording"] =
            declared.message
                == "HTTP response body length 200000 exceeds"
                    + " limit of 65536 bytes"
        out["streamedWording"] =
            MacHttpResponseTooLarge(maxBytes: 64 * 1024).message
                == "HTTP response body exceeded limit of"
                    + " 65536 bytes"
        out["streamedUnknownDeclared"] =
            MacHttpResponseTooLarge(maxBytes: 1).declaredLength == -1
        out["chunkedWording"] =
            MacHttpResponseTooLarge.chunked(maxBytes: 1024).message
                == "Chunked HTTP response exceeded limit of"
                    + " 1024 bytes"
        let cached = MacHttpResponseTooLarge.cached(
            size: 2048, maxBytes: 1024)
        out["cachedMetadataWording"] =
            cached.declaredLength == 2048
            && cached.message
                == "Cached HTTP response body (2048 bytes)"
                    + " exceeds limit of 1024 bytes"

        // Structured login failure: exact Android
        // reason/code/mfaRequired/message, metadata kept.
        let failure = P.loginFailure(
            MacHttpResponseTooLarge(
                maxBytes: 64 * 1024, declaredLength: 200_000),
            requestedCap: 64 * 1024)
        out["loginFailureFields"] =
            failure.reason == "response_too_large"
            && failure.code == "response_too_large"
            && !failure.mfaRequired
            && failure.maxBytes == 64 * 1024
            && failure.declaredLength == 200_000
        out["loginFailureMessage"] =
            failure.message
                == "The login server's response exceeded the"
                    + " maximum supported size (64 KiB)."
        out["defaultLoginMessage"] =
            P.defaultLoginMessage
                == "The login server's response exceeded the"
                    + " maximum supported size (16 MiB)."

        // formatByteLimit spellings.
        out["formatWholeMiB"] = P.formatByteLimit(16 * mib) == "16 MiB"
        out["formatWholeKiB"] = P.formatByteLimit(64 * 1024) == "64 KiB"
        out["formatDecimalMiB"] =
            P.formatByteLimit(3 * mib / 2) == "1.5 MiB"
        out["formatDecimalKiB"] = P.formatByteLimit(1536) == "1.5 KiB"
        out["formatBytes"] =
            P.formatByteLimit(512) == "512 bytes"
            && P.formatByteLimit(0) == "0 bytes"
            && P.formatByteLimit(1023) == "1023 bytes"

        return out
    }
}
