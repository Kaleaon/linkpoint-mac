import Foundation

// Mirror cycle 649 test vectors: base SessionRecoveryState
// -> c645 snapshot mapping (unknown phases ignored, IDLE
// only clears base-raised, RECOVERED only after base-raised,
// duplicates dropped, counts clamped, blank message
// dropped, canRetry passthrough). No session, no window.

enum MacSessionRecovery649SessionAdapterTestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func entry(
            _ phase: String, attempts: Int = 0,
            maxRetries: Int = 0, online: Bool = true,
            message: String? = nil, canRetry: Bool = false
        ) -> MacSessionRecovery649FeedEntry {
            MacSessionRecovery649FeedEntry(
                phaseName: phase, attempts: attempts,
                maxRetries: maxRetries, isOnline: online,
                message: message, canRetry: canRetry)
        }

        var mapper = MacSessionRecovery649Mapper()
        check("idle-without-raise-ignored",
              mapper.map(entry("IDLE")) == nil
              && !mapper.baseFeedActive)
        check("stray-recovered-ignored",
              mapper.map(entry("RECOVERED")) == nil)
        check("unknown-phase-ignored",
              mapper.map(entry("WOBBLING")) == nil
              && !mapper.baseFeedActive)

        let detecting = mapper.map(entry(
            "RecoveryPhase.DETECTING", attempts: -2,
            maxRetries: 3, online: false, message: "  "))
        check("qualified-detecting-mapped",
              detecting?.phase == .detecting
              && mapper.baseFeedActive)
        check("negative-attempts-clamped",
              detecting?.attempts == 0
              && detecting?.maxRetries == 3)
        check("offline-passthrough",
              detecting?.isOnline == false)
        check("blank-message-dropped",
              detecting?.message == nil)
        check("duplicate-dropped",
              mapper.map(entry(
                  "RecoveryPhase.DETECTING", attempts: -2,
                  maxRetries: 3, online: false,
                  message: "  ")) == nil)

        let failed = mapper.map(entry(
            "FAILED", attempts: 3, maxRetries: 3,
            message: " Event queue exhausted ",
            canRetry: true))
        check("failed-mapped",
              failed?.phase == .failed
              && failed?.canRetry == true
              && failed?.message == "Event queue exhausted")

        let recovered = mapper.map(entry("recovered"))
        check("recovered-after-raise-forwarded",
              recovered?.phase == .recovered
              && !mapper.baseFeedActive)
        check("second-recovered-ignored",
              mapper.map(entry("RECOVERING")) == nil)

        _ = mapper.map(entry("RECONNECTING", attempts: 1))
        let cleared = mapper.map(entry("IDLE"))
        check("idle-clears-base-raised",
              cleared?.phase == .idle
              && !mapper.baseFeedActive)
        check("idle-again-ignored",
              mapper.map(entry("idle")) == nil)

        mapper.reset()
        check("reset-clears-gating",
              mapper.map(entry("RECOVERED")) == nil
              && !mapper.baseFeedActive)
        return failures
    }
}
