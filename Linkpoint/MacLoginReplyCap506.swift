import Foundation

// Mirror cycle 506 (macOS) — Android PR #376
// "Fix new-user login failure on large HTTP XML-RPC
// replies" (merge 3b4a2710, feature 7ccdf21e on base
// 28352ca3, 7 files +384/-60), read exactly via PAT
// (GH_LIMIT=1000000, uppercase GET). Android head at
// brief time b90f15c1.
//
// Exact origin semantics (the diff, not the PR body):
//  - The cap VALUES were already raised before #376:
//    login XML-RPC 16 MiB and seed/EventQueueGet 8 MiB
//    landed in ce10de8b (mirrored cycle 503, on cycle
//    455's MacHttpByteCaps). #376 does NOT change any
//    cap value: MAX_XMLRPC_RESPONSE_BYTES only goes
//    internal -> public, /get_grid_info stays 1 MiB,
//    and Caps gains no new constant. The PR body claim
//    "Caps 1 MiB -> 4 MiB" is not in the diff and is
//    NOT copied — applying it here would regress the
//    8 MiB seed/EventQueue pins and raise the 1 MiB
//    small-capability pin without an origin change.
//  - New typed error HttpResponseTooLargeException
//    (IOException subclass): maxBytes + declaredLength
//    (default -1 = unknown) + message. Declared-length
//    overflow: "HTTP response body length <declared>
//    exceeds limit of <max> bytes"; streamed overflow:
//    "HTTP response body exceeded limit of <max>
//    bytes"; chunked overflow keeps its own wording
//    "Chunked HTTP response exceeded limit of <max>
//    bytes"; CachingHttp cached-hit overflow carries
//    declaredLength = cached size and "Cached HTTP
//    response body (<size> bytes) exceeds limit of
//    <max> bytes". Thrown from readBoundedBytes
//    (declared + streamed), UrlConnectionHttp fixed-
//    length and chunked paths, and CachingHttp; the
//    OkHttp path inherits it via readBoundedBytes.
//  - LoginClient.login gains maxResponseBytes
//    (default MAX_XMLRPC_RESPONSE_BYTES, require
//    >= 0) threaded to the login POST on every
//    indeterminate-redirect hop, and catches the typed
//    error into a structured LoginFailure: reason =
//    code = "response_too_large", mfaRequired = false,
//    message "The login server's response exceeded
//    the maximum supported size (<formatted limit>)."
//    formatByteLimit: whole MiB "16 MiB", other
//    >= 1 MiB one-decimal MiB, whole KiB "64 KiB",
//    else "<n> bytes".
//  - Caps.fetchWithFeatures / Caps.fetch / EventQueue
//    gain maxResponseBytes parameters defaulting to
//    the 8 MiB seed / EventQueue pins (cycle 503).
//  - Origin tests: >1 MiB new-user login replies
//    (inventory-skeleton + inventory-skel-lib) succeed
//    at the default cap and fail structured at a
//    shrunk cap, fixed-length and chunked alike;
//    >1 MiB LLSD seed replies succeed and reject over
//    a shrunk cap; typed-error metadata is asserted.
//
// macOS PARAMETERS (translation, never an iOS/Android
// copy): the login/caps HTTP seam is base-owned
// (commonMain + appleMain actual; base untouched,
// U-67), so this shell pins the typed-error /
// structured-failure contract the base actual must
// honour and live-wires the shell-owned surface that
// exists today: LoginError.responseTooLarge +
// mapFailure's "response_too_large" arm in
// LinkpointBaseLoginService, so the desktop login
// window (mouse+keyboard, multi-window, menu bar)
// surfaces the structured failure instead of an
// unknown/transport string once base carries #376.
// Credited, untouched: MacHttpByteCaps (455,
// bounded-read decisions + 64 KiB error shrink) and
// MacLoginSeedCaps503 (503, per-surface cap values);
// this policy delegates to both so values cannot
// diverge. No ATS/entitlement/sandbox change: a
// bigger bounded reply needs no new file access.
//
// Defects recorded, not copied:
//  - Caps/EventQueue parameters have no >= 0 check on
//    Android (only login requires it); a negative cap
//    there reaches the transport. Here every surface
//    validates, and a request above the pinned
//    ceiling is invalid too — Android's parameter can
//    raise the bound without limit, defeating the
//    safety cap it parameterises. Shrinking (the
//    tested use) and zero stay legal.
//  - Streamed overflow drops a known declaredLength
//    to -1 on Android; preserved here when known.
//  - LoginFailure drops maxBytes/declaredLength;
//    the structured value here keeps both, and keeps
//    the effective (error-shrunk) cap distinct from
//    the requested cap so a >=400 error body capped
//    at 64 KiB is never reported as the 16 MiB login
//    cap being exceeded.
//  - formatByteLimit renders 1536 as "1536 bytes";
//    non-whole KiB gets one-decimal KiB here. Whole
//    MiB/KiB and one-decimal MiB spellings are exact.
//  - Only the login POST is mapped on Android; grid-
//    info/caps oversize stays a raw typed error.
//    Kept: only login maps to a structured failure.
//
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

/// Typed oversize error, the macOS pin of Android's
/// HttpResponseTooLargeException. `declaredLength`
/// -1 means unknown (chunked / undeclared stream).
struct MacHttpResponseTooLarge: Error, Equatable {
    let maxBytes: Int
    let declaredLength: Int64
    let message: String

    init(maxBytes: Int, declaredLength: Int64 = -1,
         message: String? = nil) {
        self.maxBytes = maxBytes
        self.declaredLength = declaredLength
        self.message = message ?? (
            declaredLength > Int64(maxBytes)
                ? "HTTP response body length \(declaredLength)"
                    + " exceeds limit of \(maxBytes) bytes"
                : "HTTP response body exceeded limit of"
                    + " \(maxBytes) bytes")
    }

    /// Chunked-transfer overflow wording (exact).
    static func chunked(maxBytes: Int) -> MacHttpResponseTooLarge {
        MacHttpResponseTooLarge(
            maxBytes: maxBytes,
            message: "Chunked HTTP response exceeded limit of"
                + " \(maxBytes) bytes")
    }

    /// CachingHttp cached-hit overflow: the cached size
    /// is the declared length (exact wording).
    static func cached(size: Int, maxBytes: Int)
        -> MacHttpResponseTooLarge {
        MacHttpResponseTooLarge(
            maxBytes: maxBytes,
            declaredLength: Int64(size),
            message: "Cached HTTP response body (\(size) bytes)"
                + " exceeds limit of \(maxBytes) bytes")
    }
}

/// Structured login failure for an oversized reply:
/// Android LoginFailure(reason/code/mfaRequired/
/// message) plus the metadata Android drops.
struct MacLoginResponseTooLarge: Equatable {
    let reason: String
    let code: String
    let mfaRequired: Bool
    let message: String
    /// Effective cap that was exceeded (64 KiB when the
    /// cycle-455 error shrink applied).
    let maxBytes: Int
    /// Cap the caller asked for (16 MiB by default).
    let requestedCapBytes: Int
    let declaredLength: Int64
}

enum MacLoginReplyCap506 {
    typealias Surface = MacLoginSeedCaps503.Surface

    static let responseTooLargeCode = "response_too_large"

    /// Pinned ceiling per surface (503 values, via the
    /// single MacHttpByteCaps source).
    static func defaultCap(for surface: Surface) -> Int {
        MacLoginSeedCaps503.cap(for: surface)
    }

    /// Resolve a caller-supplied cap parameter: nil
    /// takes the pinned default; zero and any shrink
    /// are legal (Android's tested use); negative is
    /// invalid on every surface (Android checks only
    /// login) and raising past the pinned ceiling is
    /// invalid (Android allows it — not copied). Nil
    /// means: do not send the request unbounded.
    static func resolveCap(requested: Int?, surface: Surface)
        -> Int? {
        let ceiling = defaultCap(for: surface)
        guard let requested else { return ceiling }
        guard requested >= 0, requested <= ceiling else {
            return nil
        }
        return requested
    }

    enum Decision: Equatable {
        case fits(effectiveCap: Int)
        case tooLarge(MacHttpResponseTooLarge)
        case invalidCap
    }

    /// One bounded-read decision for a surface: resolve
    /// the cap, apply the cycle-455 >=400 error shrink,
    /// reject an oversized declared length upfront,
    /// then bound the streamed total (inclusive: at-cap
    /// fits, cap+1 throws). A known declared length is
    /// preserved on streamed overflow.
    static func decide(
        surface: Surface,
        requestedCap: Int? = nil,
        status: Int = 200,
        declaredLength: Int64 = -1,
        streamedTotal: Int64 = 0,
        isHead: Bool = false
    ) -> Decision {
        guard let cap = resolveCap(
            requested: requestedCap, surface: surface) else {
            return .invalidCap
        }
        // effectiveCap cannot be nil: cap is >= 0 here.
        let effective = MacHttpByteCaps.effectiveCap(
            status: status, maxResponseBytes: cap) ?? cap
        if !MacHttpByteCaps.declaredAllowed(
            declaredLength: declaredLength, cap: effective,
            isHead: isHead) {
            return .tooLarge(MacHttpResponseTooLarge(
                maxBytes: effective,
                declaredLength: declaredLength))
        }
        if !MacHttpByteCaps.accumulationAllowed(
            total: streamedTotal, cap: effective) {
            return .tooLarge(MacHttpResponseTooLarge(
                maxBytes: effective,
                declaredLength: declaredLength))
        }
        return .fits(effectiveCap: effective)
    }

    /// Android formatByteLimit, with non-whole KiB
    /// rendered as one-decimal KiB instead of raw
    /// bytes. Integer tenths: no locale dependence.
    static func formatByteLimit(_ bytes: Int) -> String {
        let mib = 1024 * 1024
        if bytes >= mib {
            if bytes % mib == 0 { return "\(bytes / mib) MiB" }
            return "\(tenths(bytes, unit: mib)) MiB"
        }
        if bytes >= 1024 {
            if bytes % 1024 == 0 { return "\(bytes / 1024) KiB" }
            return "\(tenths(bytes, unit: 1024)) KiB"
        }
        return "\(bytes) bytes"
    }

    private static func tenths(_ bytes: Int, unit: Int) -> String {
        let scaled = (Int64(bytes) * 10 + Int64(unit) / 2)
            / Int64(unit)
        return "\(scaled / 10).\(scaled % 10)"
    }

    /// Map a typed oversize error on the login surface
    /// to the structured failure (exact Android
    /// reason/code/mfaRequired/message). The message
    /// names the effective limit actually exceeded.
    static func loginFailure(
        _ error: MacHttpResponseTooLarge,
        requestedCap: Int = MacLoginSeedCaps503.loginXmlRpcBytes
    ) -> MacLoginResponseTooLarge {
        MacLoginResponseTooLarge(
            reason: responseTooLargeCode,
            code: responseTooLargeCode,
            mfaRequired: false,
            message: "The login server's response exceeded"
                + " the maximum supported size"
                + " (\(formatByteLimit(error.maxBytes))).",
            maxBytes: error.maxBytes,
            requestedCapBytes: requestedCap,
            declaredLength: error.declaredLength)
    }

    /// Shell login-window copy when base's LoginFailure
    /// message is empty: the same sentence at the
    /// pinned 16 MiB login cap.
    static var defaultLoginMessage: String {
        loginFailure(MacHttpResponseTooLarge(
            maxBytes: MacLoginSeedCaps503.loginXmlRpcBytes))
            .message
    }
}
