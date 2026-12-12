import Foundation

// Mirror cycle 495 (macOS) — Android PR #159: AIS inventory
// fetch failure falls back to UDP FetchInventoryDescendents,
// guarded by a circuit breaker. Pure value policy; the live
// AIS cap call and the UDP send stay with the session layer
// (base U-67 verbs pending), exactly as Android's fallback
// decision is separable from its transport.
//
// Android defects recorded cycle 494, NOT copied here:
// (1) no TTL — a breaker/in-flight entry could suppress or
//     replay forever; every entry here expires.
// (2) non-idempotent replay — re-issuing the same request
//     re-sent FetchInventoryDescendents; here a completed
//     request key suppresses replay inside its TTL.
// (3) no dedupe — concurrent identical fetches each fell
//     back; here they join one in-flight entry.
// (4) owner/sort hardcoded — ownerId and sortOrder pass
//     through untouched into every fallback batch.
// (5) take(255) truncation — folders past 255 were dropped;
//     here they batch into further requests, none dropped.
//
// macOS translation (DIFFERENT PARAMETERS RULE): one policy
// value owned by the session actor, shared by every resizable
// session window and menu-bar/context-menu inventory action;
// windows submit intents, never mutate breaker state. Time is
// injected (monotonic seconds) so vectors are deterministic.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

/// One inventory descendents request, transport-neutral.
/// `sortOrder` is the wire SortOrder value passed through
/// verbatim — this policy never interprets or rewrites it.
struct MacInventoryFetchRequest495: Equatable {
    var ownerId: String
    var folderIds: [String]
    var sortOrder: UInt32
    var fetchFolders: Bool
    var fetchItems: Bool

    /// Folder ids de-duplicated, first occurrence wins, order
    /// preserved (a repeated folder is fetched once).
    var uniqueFolderIds: [String] {
        var seen: Set<String> = []
        return folderIds.filter { seen.insert($0).inserted }
    }

    /// Idempotency/dedupe key: same owner, same folder set,
    /// same sort and flags = same request, regardless of the
    /// order folders were listed in.
    var key: String {
        ([ownerId, String(sortOrder),
          fetchFolders ? "F" : "-", fetchItems ? "I" : "-"]
            + uniqueFolderIds.sorted()).joined(separator: "|")
    }
}

/// How an AIS attempt ended, as reported by the session layer.
enum MacAisOutcome495: Equatable {
    case success
    case httpError(status: Int)
    case transportError
    case timeout
    case malformedResponse
    case capUnavailable
    case cancelled

    /// Fallback is for AIS being unable to answer, not for the
    /// user/session cancelling the fetch.
    var warrantsFallback: Bool { self != .success && self != .cancelled }
}

/// One UDP FetchInventoryDescendents batch descriptor. The
/// session layer expands each folderId into the wire message
/// carrying this owner/sort/flags unchanged.
struct MacUdpFetchBatch495: Equatable {
    var ownerId: String
    var folderIds: [String]
    var sortOrder: UInt32
    var fetchFolders: Bool
    var fetchItems: Bool
}

enum MacInventoryFetchDecision495: Equatable {
    /// Breaker closed (or half-open probe): try AIS first.
    case tryAis
    /// AIS failed or breaker open: send these UDP batches.
    case fallbackUdp([MacUdpFetchBatch495])
    /// Identical request already in flight: join it, send
    /// nothing new.
    case joinInFlight
    /// Identical request already completed inside its replay
    /// TTL: idempotent no-op, send nothing.
    case suppressReplay
    /// Nothing to fetch (no folders) or cancelled.
    case noFetch
}

struct MacInventoryFetchFallback495: Equatable {
    // Pinned constants (vectors hold these exact values).
    static let maxFoldersPerBatch = 255
    static let breakerFailureThreshold = 3
    static let breakerCooldownSeconds: Double = 60
    static let inFlightTtlSeconds: Double = 30
    static let replayTtlSeconds: Double = 120

    enum Breaker: Equatable {
        case closed(consecutiveFailures: Int)
        case open(until: Double)
        case halfOpen(probeInFlight: Bool)
    }

    private(set) var breaker: Breaker = .closed(consecutiveFailures: 0)
    private var inFlight: [String: Double] = [:]   // key -> expiry
    private var completed: [String: Double] = [:]  // key -> expiry

    /// Split a request into UDP batches of at most 255 folders.
    /// No folder is dropped, however many were requested.
    static func batches(
        for request: MacInventoryFetchRequest495
    ) -> [MacUdpFetchBatch495] {
        let ids = request.uniqueFolderIds
        guard !ids.isEmpty else { return [] }
        return stride(from: 0, to: ids.count,
                      by: maxFoldersPerBatch).map { start in
            MacUdpFetchBatch495(
                ownerId: request.ownerId,
                folderIds: Array(ids[start..<min(
                    start + maxFoldersPerBatch, ids.count)]),
                sortOrder: request.sortOrder,
                fetchFolders: request.fetchFolders,
                fetchItems: request.fetchItems)
        }
    }

    private mutating func prune(now: Double) {
        inFlight = inFlight.filter { $0.value > now }
        completed = completed.filter { $0.value > now }
        if case .open(let until) = breaker, now >= until {
            breaker = .halfOpen(probeInFlight: false)
        }
    }

    /// Decide how a new fetch proceeds. Registers the request
    /// in flight when it will actually be sent (AIS or UDP).
    mutating func begin(
        _ request: MacInventoryFetchRequest495, now: Double
    ) -> MacInventoryFetchDecision495 {
        prune(now: now)
        guard !request.uniqueFolderIds.isEmpty else { return .noFetch }
        if completed[request.key] != nil { return .suppressReplay }
        if inFlight[request.key] != nil { return .joinInFlight }
        switch breaker {
        case .closed:
            inFlight[request.key] = now + Self.inFlightTtlSeconds
            return .tryAis
        case .halfOpen(let probeInFlight):
            if probeInFlight {
                // One probe at a time; others fall back now
                // rather than queue behind an unproven AIS.
                inFlight[request.key] = now + Self.inFlightTtlSeconds
                return .fallbackUdp(Self.batches(for: request))
            }
            breaker = .halfOpen(probeInFlight: true)
            inFlight[request.key] = now + Self.inFlightTtlSeconds
            return .tryAis
        case .open:
            inFlight[request.key] = now + Self.inFlightTtlSeconds
            return .fallbackUdp(Self.batches(for: request))
        }
    }

    /// Report an AIS attempt's outcome; returns the fallback
    /// decision for that same request. Success closes the
    /// breaker and arms the replay guard; failure counts
    /// toward (or re-opens) the breaker and falls back.
    mutating func aisFinished(
        _ request: MacInventoryFetchRequest495,
        outcome: MacAisOutcome495, now: Double
    ) -> MacInventoryFetchDecision495 {
        prune(now: now)
        switch outcome {
        case .success:
            breaker = .closed(consecutiveFailures: 0)
            inFlight.removeValue(forKey: request.key)
            completed[request.key] = now + Self.replayTtlSeconds
            return .noFetch
        case .cancelled:
            inFlight.removeValue(forKey: request.key)
            if case .halfOpen = breaker {
                breaker = .halfOpen(probeInFlight: false)
            }
            return .noFetch
        default:
            switch breaker {
            case .closed(let failures):
                let next = failures + 1
                breaker = next >= Self.breakerFailureThreshold
                    ? .open(until: now + Self.breakerCooldownSeconds)
                    : .closed(consecutiveFailures: next)
            case .halfOpen, .open:
                breaker = .open(
                    until: now + Self.breakerCooldownSeconds)
            }
            // Still in flight via UDP: keep the dedupe entry
            // (refreshed) so a twin request joins, not resends.
            inFlight[request.key] = now + Self.inFlightTtlSeconds
            return .fallbackUdp(Self.batches(for: request))
        }
    }

    /// UDP fallback finished: arm the replay guard so the same
    /// request is not re-sent inside the TTL.
    mutating func udpFinished(
        _ request: MacInventoryFetchRequest495, now: Double
    ) {
        prune(now: now)
        inFlight.removeValue(forKey: request.key)
        completed[request.key] = now + Self.replayTtlSeconds
    }
}
