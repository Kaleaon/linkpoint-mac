import Foundation

// MARK: - IK arbitration vectors (mirror cycle 672)
//
// Pins the Android PR #1105 (`5172327e`) arbitration contract as
// translated into `MacAnimConstraints`: leftover-weight computation,
// claim recording, and keyframe ownership. Pure value checks; the
// solver-level behaviour (stable descending sort, track-weight
// scaling, chain minimum cap) is covered by the python replica in
// the cycle record. No Xcode on the build VM — UNVERIFIED-ON-APPLE.

enum MacIkArbitration672TestVectors {

    private static func near(_ a: Float, _ b: Float) -> Bool { abs(a - b) < 1e-6 }

    static func runAll() -> Bool {
        typealias Solver = MacAnimConstraints

        // No claims: full weight available.
        if !near(Solver.availableJointWeight(
            priority: 0, sequenceId: 0, keyframeClaim: nil, constraintClaim: nil), 1) { return false }

        // Higher-priority keyframe claim subtracts; equal/lower does not.
        let keyframe = Solver.JointOwnership(priority: 5, weight: 0.75)
        if !near(Solver.availableJointWeight(
            priority: 3, sequenceId: 0, keyframeClaim: keyframe, constraintClaim: nil), 0.25) { return false }
        if !near(Solver.availableJointWeight(
            priority: 5, sequenceId: 0, keyframeClaim: keyframe, constraintClaim: nil), 1) { return false }
        if !near(Solver.availableJointWeight(
            priority: 7, sequenceId: 0, keyframeClaim: keyframe, constraintClaim: nil), 1) { return false }

        // Constraint claim: higher priority, or equal priority with a
        // higher sequence ID, subtracts; equal sequence does not.
        let claim = (priority: 4, sequenceId: 9, weight: Float(0.6))
        if !near(Solver.availableJointWeight(
            priority: 4, sequenceId: 2, keyframeClaim: nil, constraintClaim: claim), 0.4) { return false }
        if !near(Solver.availableJointWeight(
            priority: 4, sequenceId: 9, keyframeClaim: nil, constraintClaim: claim), 1) { return false }
        if !near(Solver.availableJointWeight(
            priority: 4, sequenceId: 10, keyframeClaim: nil, constraintClaim: claim), 1) { return false }

        // Same-priority keyframe + constraint claims count once (max);
        // different priorities sum, clamped.
        let samePriority = Solver.JointOwnership(priority: 4, weight: 0.5)
        if !near(Solver.availableJointWeight(
            priority: 1, sequenceId: 0, keyframeClaim: samePriority, constraintClaim: claim), 0.4) { return false }
        let otherPriority = Solver.JointOwnership(priority: 6, weight: 0.5)
        if !near(Solver.availableJointWeight(
            priority: 1, sequenceId: 0, keyframeClaim: otherPriority, constraintClaim: claim), 0) { return false }

        // Claim recording: higher replaces, same keeps max, lower sums.
        var claims: [Int: (priority: Int, sequenceId: Int, weight: Float)] = [:]
        Solver.recordConstraintClaim(&claims, jointIdx: 2, priority: 3, sequenceId: 1, weight: 0.4)
        Solver.recordConstraintClaim(&claims, jointIdx: 2, priority: 3, sequenceId: 1, weight: 0.3)
        if claims[2]?.weight != 0.4 { return false }
        Solver.recordConstraintClaim(&claims, jointIdx: 2, priority: 2, sequenceId: 5, weight: 0.5)
        if claims[2].map({ near($0.weight, 0.9) && $0.priority == 3 }) != true { return false }
        Solver.recordConstraintClaim(&claims, jointIdx: 2, priority: 8, sequenceId: 0, weight: 0.25)
        if claims[2].map({ $0.priority == 8 && near($0.weight, 0.25) }) != true { return false }
        Solver.recordConstraintClaim(&claims, jointIdx: 3, priority: 1, sequenceId: 0, weight: 0)
        if claims[3] != nil { return false }

        // Ownership: higher replaces, equal keeps max, lower ignored,
        // negligible weight records nothing.
        var ownership: [String: Solver.JointOwnership] = [:]
        Solver.recordOwnership(&ownership, joint: "mWristLeft", priority: 2, weight: 0.5)
        Solver.recordOwnership(&ownership, joint: "mWristLeft", priority: 2, weight: 0.8)
        Solver.recordOwnership(&ownership, joint: "mWristLeft", priority: 1, weight: 1)
        if ownership["mWristLeft"] != Solver.JointOwnership(priority: 2, weight: 0.8) { return false }
        Solver.recordOwnership(&ownership, joint: "mWristLeft", priority: 6, weight: 0.2)
        if ownership["mWristLeft"] != Solver.JointOwnership(priority: 6, weight: 0.2) { return false }
        Solver.recordOwnership(&ownership, joint: "mElbowLeft", priority: 9, weight: 0.00001)
        if ownership["mElbowLeft"] != nil { return false }

        return true
    }
}
