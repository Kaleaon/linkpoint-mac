import Foundation

// MARK: - Per-request HTTP response byte caps (mirror cycle 455)
//
// macOS translation of Android PR #113 (merge
// 39c53bfdc4fd095ef1aaadcd881a10877b1933d0, 31 files
// +883/-114): Http.get/post/put/delete/request gain
// maxResponseBytes (default 16 MiB); error bodies
// (status >= 400) cap at 64 KiB via effectiveResponseCap;
// readBoundedBytes rejects an oversized declared length
// upfront, never pre-allocates the untrusted declared
// length (initial buffer min(declared, 64 KiB), else
// min(cap, 8 KiB)), streams 8 KiB chunks and throws on
// overflow; the raw-socket path caps header lines at
// 64 KiB total and its chunked parser rejects
// empty/signed/invalid/overflow hex chunk sizes and any
// chunk that would pass the cap; CachingHttp forwards the
// cap and guards cached hits (cached.size > cap throws);
// OkHttp replaces body.bytes() with the bounded stream.
//
// macOS PARAMETERS (translation, never an Android copy):
// - The core Http seam itself is base-owned (commonMain
//   Http.kt / appleMain HttpNSURLSession, unbounded
//   dataTask today) and base is U-67 in flight, so this
//   shell does NOT duplicate the core contract as a second
//   Http implementation. It pins the exact caps/decisions
//   the base actual must honour (below) and live-wires the
//   two shell-owned URLSession surfaces that exist today:
//   MacUpdateChecker.fetchLatest and
//   MacURLSessionTransport (diagnostics), both previously
//   unbounded `data(for:)` whole-body downloads.
// - Bounded read analogue: `URLSession.bytes(for:)`
//   streaming with an expectedContentLength pre-check,
//   accumulating only up to the effective cap and throwing
//   past it. `data(for:)` cannot enforce a cap
//   mid-download, so it is no longer used on those paths.
//   Byte-wise async iteration is acceptable at the 1 MiB
//   shell caps here; it is NOT used for the update asset
//   download (delegate download task to a temp file, size
//   + SHA-256 verified, now also cancelled the moment
//   written bytes pass the API-reported asset size).
// - Negative caps are a programmer error on Android
//   (require); Swift decisions return nil / throw
//   MacHttpByteCapError.negativeCap instead of trapping,
//   so a bad cap can never crash the menu-bar app.
//
// Apple proof pending (no Xcode on this VM),
// UNVERIFIED-ON-APPLE.

enum MacHttpByteCapError: Error, Equatable {
    case negativeCap(Int)
    case declaredExceeds(declared: Int64, cap: Int)
    case exceeded(cap: Int)
    case cachedExceeds(size: Int, cap: Int)
}

enum MacHttpByteCaps {
    /// Http.DEFAULT_MAX_RESPONSE_BYTES.
    static let defaultMaxResponseBytes = 16 * 1024 * 1024
    /// Http.MAX_ERROR_RESPONSE_BYTES.
    static let maxErrorResponseBytes = 64 * 1024
    /// Http.MAX_HEADER_BYTES (raw-socket header/trailer budget).
    static let maxHeaderBytes = 64 * 1024
    /// readBoundedBytes chunk size.
    static let readChunkBytes = 8 * 1024

    // Domain caps pinned by PR #113 call sites.
    static let soundBytes = 4 * 1024 * 1024          // SoundFetcher.maxBytesPerSound
    // Cycle 503 (Android ce10de8b): account-scaled login
    // reply 16 MiB, seed/EventQueueGet 8 MiB; grid-info
    // and small capability replies stay 1 MiB. See
    // MacLoginSeedCaps503 for the per-surface policy.
    static let loginXmlRpcBytes = 16 * 1024 * 1024   // Login.MAX_XMLRPC_RESPONSE_BYTES
    static let gridInfoBytes = 1 * 1024 * 1024       // Login.MAX_GRID_INFO_RESPONSE_BYTES
    static let gridSplashBytes = 1 * 1024 * 1024     // GridSplashInfo.MAX_GRID_METADATA_BYTES
    static let capabilityBytes = 1 * 1024 * 1024     // Caps.MAX_CAPABILITY_RESPONSE_BYTES
    static let seedBytes = 8 * 1024 * 1024           // Caps.MAX_SEED_RESPONSE_BYTES
    static let eventQueueBytes = 8 * 1024 * 1024     // Caps.MAX_EVENT_QUEUE_RESPONSE_BYTES
    static let voiceSignalingBytes = 1 * 1024 * 1024 // VoiceSignaling.MAX_SIGNALING_RESPONSE_BYTES
    static let materialWriterBytes = 1 * 1024 * 1024 // MaterialWriter upload response
    static let sessionRpcBytes = 1 * 1024 * 1024     // ViewerSession session RPC
    static let textureBytes = 32 * 1024 * 1024       // TextureData.MAX_TEXTURE_RESPONSE_BYTES
    static let meshBytes = 32 * 1024 * 1024          // AssetFetcher.MAX_MESH_RESPONSE_BYTES
    static let sculptBytes = 32 * 1024 * 1024        // SculptFetcher inline cap
    /// CachingHttp.maxCacheableEntryBytes (storing gate, distinct
    /// from the per-request download cap it forwards).
    static let maxCacheableEntryBytes = 32 * 1024 * 1024

    // Shell-owned surfaces (secondary to the base seam).
    /// GitHub latest-release JSON: metadata, 1 MiB like grid info.
    static let updateMetadataBytes = 1 * 1024 * 1024
    /// Diagnostics ingest response (body discarded after the
    /// bounded read; error bodies still shrink to 64 KiB).
    static let diagnosticsResponseBytes = 1 * 1024 * 1024

    /// effectiveResponseCap: nil for a negative cap (Android
    /// require), error statuses shrink to 64 KiB, a smaller
    /// caller cap always wins.
    static func effectiveCap(status: Int, maxResponseBytes: Int) -> Int? {
        guard maxResponseBytes >= 0 else { return nil }
        return status >= 400
            ? min(maxResponseBytes, maxErrorResponseBytes)
            : maxResponseBytes
    }

    /// readBoundedBytes initial capacity: never pre-allocate an
    /// untrusted declared length beyond 64 KiB.
    static func initialCapacity(declaredLength: Int64, cap: Int) -> Int {
        if declaredLength > 0 {
            return Int(min(declaredLength, 65_536))
        }
        return min(cap, 8_192)
    }

    /// Upfront declared-length decision. HEAD is exempt from the
    /// declared pre-check in UrlConnectionHttp (a HEAD response
    /// declares the GET length but carries no body); the streamed
    /// accumulation below still bounds whatever actually arrives.
    static func declaredAllowed(
        declaredLength: Int64, cap: Int, isHead: Bool = false
    ) -> Bool {
        if isHead { return true }
        return declaredLength <= Int64(cap)
    }

    /// Streaming accumulation decision: total may reach the cap
    /// exactly; one byte past it throws on Android.
    static func accumulationAllowed(total: Int64, cap: Int) -> Bool {
        total <= Int64(cap)
    }

    /// CachingHttp cached-hit guard: a hit larger than the
    /// caller's cap throws rather than being served; equal fits.
    static func cachedHitAllowed(size: Int, cap: Int) -> Bool {
        size <= cap
    }

    /// Raw-socket header budget: bytesRead may reach the budget;
    /// past it the header line throws (MAX_HEADER_BYTES).
    static func headerAllowed(bytesRead: Int, budget: Int = maxHeaderBytes) -> Bool {
        bytesRead <= budget
    }

    enum ChunkDecision: Equatable {
        case terminal                 // chunk size 0: trailers follow
        case accept(Int64)            // chunk fits the remaining cap
        case invalid                  // empty/signed/non-hex/overflow
        case exceedsCap               // chunkSize > cap - totalRead
    }

    /// Chunked-transfer size-line decision, mirroring
    /// readChunkedBody: strip the `;extension`, trim, reject
    /// empty or signed lines, reject non-hex and Int64-overflowing
    /// hex, never pre-allocate, reject a chunk that would pass
    /// the cap before reading it.
    static func chunkDecision(
        sizeLine raw: String, totalRead: Int64, cap: Int
    ) -> ChunkDecision {
        let line = raw.split(separator: ";", maxSplits: 1,
                             omittingEmptySubsequences: false)
            .first.map(String.init) ?? ""
            .trimmingCharacters(in: .whitespaces)
        if line.isEmpty || line.hasPrefix("-") || line.hasPrefix("+") {
            return .invalid
        }
        var value: Int64 = 0
        for scalar in line.unicodeScalars {
            let digit: Int64
            switch scalar {
            case "0"..."9": digit = Int64(scalar.value - 48)
            case "a"..."f": digit = Int64(scalar.value - 87)
            case "A"..."F": digit = Int64(scalar.value - 55)
            default: return .invalid
            }
            // Overflow check before value = value * 16 + digit.
            if value > (Int64.max - digit) / 16 { return .invalid }
            value = value * 16 + digit
        }
        if value == 0 { return .terminal }
        if value > Int64(cap) - totalRead { return .exceedsCap }
        return .accept(value)
    }
}

/// Bounded URLSession read for shell-owned surfaces: streams via
/// `bytes(for:)`, applies the effective (error-shrunk) cap,
/// rejects an oversized declared length before accumulating, and
/// throws MacHttpByteCapError the moment the streamed total
/// passes the cap. Returns the body and the response.
func macBoundedData(
    session: URLSession,
    request: URLRequest,
    maxResponseBytes: Int
) async throws -> (Data, URLResponse) {
    guard maxResponseBytes >= 0 else {
        throw MacHttpByteCapError.negativeCap(maxResponseBytes)
    }
    let (bytes, response) = try await session.bytes(for: request)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    // effectiveCap cannot be nil here (cap checked above).
    let cap = MacHttpByteCaps.effectiveCap(
        status: status, maxResponseBytes: maxResponseBytes)
        ?? maxResponseBytes
    let declared = response.expectedContentLength
    let isHead = (request.httpMethod ?? "GET").uppercased() == "HEAD"
    guard MacHttpByteCaps.declaredAllowed(
        declaredLength: declared, cap: cap, isHead: isHead) else {
        throw MacHttpByteCapError.declaredExceeds(declared: declared, cap: cap)
    }
    var data = Data()
    data.reserveCapacity(MacHttpByteCaps.initialCapacity(
        declaredLength: declared, cap: cap))
    for try await byte in bytes {
        data.append(byte)
        if !MacHttpByteCaps.accumulationAllowed(
            total: Int64(data.count), cap: cap) {
            throw MacHttpByteCapError.exceeded(cap: cap)
        }
    }
    return (data, response)
}
