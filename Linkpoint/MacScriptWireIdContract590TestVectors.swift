// Golden checks for mirror cycle 590 (Android PR #800
// ScriptAnswerYes / ScriptControlChange wire-ID fix).
// Pure data + self-check; mirrored by the python
// replica run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacScriptWireIdContract590TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias C = MacScriptWireIdContract590

        // Canonical pins: number, wire id, bytes, trust,
        // encoding, direction, blocks.
        let answer = C.canonicalEntry(named: "ScriptAnswerYes")
        check(answer?.number == 132, "answer-number-132")
        check(answer?.wireId == 0xFFFF_0084, "answer-wire-id")
        check(answer?.wireBytes == [0xFF, 0xFF, 0x00, 0x84],
              "answer-wire-bytes")
        check(answer?.trust == .notTrusted, "answer-trust")
        check(answer?.encoding == .unencoded, "answer-encoding")
        check(answer?.viewerOutbound == true, "answer-outbound")
        check(answer?.blocks == ["AgentData", "Data"],
              "answer-blocks")

        let control = C.canonicalEntry(
            named: "ScriptControlChange")
        check(control?.number == 189, "control-number-189")
        check(control?.wireId == 0xFFFF_00BD, "control-wire-id")
        check(control?.wireBytes == [0xFF, 0xFF, 0x00, 0xBD],
              "control-wire-bytes")
        check(control?.trust == .trusted, "control-trust")
        check(control?.encoding == .unencoded,
              "control-encoding")
        check(control?.viewerOutbound == false,
              "control-inbound-only")
        check(control?.blocks == ["Data"], "control-blocks")

        let revoke = C.canonicalEntry(named: "RevokePermissions")
        check(revoke?.number == 193, "revoke-number-193")
        check(revoke?.wireId == 0xFFFF_00C1, "revoke-wire-id")
        check(revoke?.wireBytes == [0xFF, 0xFF, 0x00, 0xC1],
              "revoke-wire-bytes")
        check(revoke?.trust == .notTrusted, "revoke-trust")
        check(revoke?.viewerOutbound == true, "revoke-outbound")

        // The canonical table validates clean and has no
        // duplicate wire ids.
        check(C.violations(in: C.canonical).isEmpty,
              "canonical-clean")
        check(Set(C.canonical.map(\.wireId)).count == 3,
              "canonical-distinct-ids")

        // The pre-#800 stale table is caught by name,
        // including the 193 collision.
        let stale: [MacScriptWireId590] = [
            MacScriptWireId590(
                name: "ScriptAnswerYes", number: 189,
                trust: .notTrusted, encoding: .unencoded,
                viewerOutbound: true,
                blocks: ["AgentData", "Data"]),
            MacScriptWireId590(
                name: "ScriptControlChange", number: 193,
                trust: .trusted, encoding: .unencoded,
                viewerOutbound: false, blocks: ["Data"]),
            MacScriptWireId590(
                name: "RevokePermissions", number: 193,
                trust: .notTrusted, encoding: .unencoded,
                viewerOutbound: true,
                blocks: ["AgentData", "Data"]),
        ]
        check(C.violations(in: stale) == [
            "collision:RevokePermissions"
                + "+ScriptControlChange=Low193",
            "stale:ScriptAnswerYes=Low189",
            "stale:ScriptControlChange=Low193",
        ], "stale-table-caught")

        // A merely wrong (non-stale) number, trust,
        // encoding or direction is caught distinctly.
        let wrong: [MacScriptWireId590] = [
            MacScriptWireId590(
                name: "ScriptAnswerYes", number: 130,
                trust: .trusted, encoding: .zerocoded,
                viewerOutbound: false, blocks: []),
        ]
        check(C.violations(in: wrong) == [
            "direction:ScriptAnswerYesOutbound=false",
            "encoding:ScriptAnswerYes=Zerocoded!=Unencoded",
            "number:ScriptAnswerYes=Low130!=Low132",
            "trust:ScriptAnswerYes=Trusted!=NotTrusted",
        ], "wrong-entry-caught")

        // Unpinned names are out of scope.
        let other: [MacScriptWireId590] = [
            MacScriptWireId590(
                name: "ScriptDialog", number: 190,
                trust: .trusted, encoding: .zerocoded,
                viewerOutbound: false, blocks: []),
        ]
        check(C.violations(in: other).isEmpty,
              "unpinned-ignored")

        // macOS presentation decisions.
        check(C.permissionAnswer(
            returnKey: true, escapeKey: false,
            clickedAllow: false) == .allowViaBase,
            "return-allows")
        check(C.permissionAnswer(
            returnKey: false, escapeKey: false,
            clickedAllow: true) == .allowViaBase,
            "click-allows")
        check(C.permissionAnswer(
            returnKey: true, escapeKey: true,
            clickedAllow: true) == .dismissSendsNothing,
            "escape-wins-sends-nothing")
        check(C.permissionAnswer(
            returnKey: false, escapeKey: false,
            clickedAllow: false) == .dismissSendsNothing,
            "no-action-sends-nothing")
        check(!C.revokeMenuEnabled(liveGrantCount: 0),
              "revoke-menu-disabled-no-grants")
        check(C.revokeMenuEnabled(liveGrantCount: 1),
              "revoke-menu-enabled-with-grant")
        check(C.shouldPresentQuestion(
            isKeyWindow: true, sessionAlreadyPresenting: false),
            "key-window-presents")
        check(!C.shouldPresentQuestion(
            isKeyWindow: false, sessionAlreadyPresenting: false),
            "sibling-window-no-duplicate")
        check(!C.shouldPresentQuestion(
            isKeyWindow: true, sessionAlreadyPresenting: true),
            "no-stacked-sheet")
        if let control {
            check(!C.mayShellSend(control),
                  "shell-never-sends-control-change")
        } else {
            check(false, "control-entry-exists")
        }
        if let answer {
            check(C.mayShellSend(answer),
                  "answer-outbound-eligible")
        } else {
            check(false, "answer-entry-exists")
        }

        return failed
    }
}
