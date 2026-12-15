import Foundation

// Mirror cycle 629 test vectors: cap-error
// finish-before-cancel ordering (iOS s1322 a1a0b974).
// Pure policy checks; no network, no transport start.

enum MacHttpCapFinish629TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("audited-surfaces",
            MacHttpCapFinishPolicy629.auditedSurfaces.count == 2)
        check("finish-before-cancel",
            MacHttpCapFinishPolicy629.finishBeforeCancel(
                finishOrder: 0, cancelOrder: 1))
        check("cancel-first-rejected",
            !MacHttpCapFinishPolicy629.finishBeforeCancel(
                finishOrder: 1, cancelOrder: 0))
        check("same-order-rejected",
            !MacHttpCapFinishPolicy629.finishBeforeCancel(
                finishOrder: 0, cancelOrder: 0))
        check("first-finish-wins",
            MacHttpCapFinishPolicy629.mayFinish(
                alreadyFinished: false))
        check("second-finish-suppressed",
            !MacHttpCapFinishPolicy629.mayFinish(
                alreadyFinished: true))
        check("task-response-not-sole-guard",
            !MacHttpCapFinishPolicy629.taskResponseIsSoleGuard())
        check("mock-headers-async",
            !MacHttpCapFinishPolicy629
                .mockDeliversHeadersSynchronously())
        return failures
    }
}
