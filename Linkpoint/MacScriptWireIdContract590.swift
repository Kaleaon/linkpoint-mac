import Foundation

// Mirror cycle 590 (macOS): ScriptAnswerYes /
// ScriptControlChange wire-ID correction — protocol
// correctness pin.
//
// Android PR #800, merge
// 65dcc304947622507cedc46e31a6a823965c11dc (head
// 7c532e9ce3041b455b792f24a231bbf46013b44b): two wrong
// UDP wire IDs in `Msg` (Wire.kt) broke live script
// permission replies and inbound script control capture
// updates. Per the official message template
// (message_template.msg, via the canonical vectors PR
// #800 added to master_message_template_vectors.json):
//   ScriptAnswerYes     Low 132 NotTrusted Unencoded
//                       0xFFFF0084 (was low(189))
//   ScriptControlChange Low 189 Trusted    Unencoded
//                       0xFFFF00BD (was low(193))
//   RevokePermissions   Low 193 NotTrusted Unencoded
//                       0xFFFF00C1 (unchanged; the old
//                       ScriptControlChange collided
//                       with it)
//
// macOS audit at 2bb6e5d8: the defect is ABSENT here.
// Code search finds no ScriptAnswerYes, no
// ScriptControlChange, no ScriptQuestion and no
// RevokePermissions anywhere in this repo, and the
// shell carries no Msg/message-ID table of its own —
// linkpoint-base owns the wire (the same arrangement
// ScriptDialog.swift documents for Low 190/191: the
// shell rides the base and never re-states numbers in
// Swift). So there is nothing to fix; this file PINS
// the correct IDs as a contract so a future shell-side
// table, adapter or doc cannot silently reintroduce
// the stale 189/193 assignment or the 193 collision.
// The pin is a guard, never an encoder: the shell must
// not build these packets itself.
//
// macOS parameters (translation, never an iOS copy):
// - A script permission question presents as a sheet
//   attached to the session's key window; Return
//   allows (the base sends ScriptAnswerYes), Escape
//   dismisses and sends NOTHING — dismissal is never
//   an implicit RevokePermissions.
// - Multi-window: one question per session, shown in
//   the key window only; other windows of the session
//   do not stack duplicate sheets.
// - Menu bar: Scripts > Revoke Permissions... is
//   present-but-disabled while no script holds a
//   grant, enabled (Cmd-Opt-R) once one does; it is
//   the only shell path that asks the base to send
//   RevokePermissions, and it confirms first.
// - ScriptControlChange is inbound only
//   (viewer_outbound_eligible = false in the canonical
//   vectors): it drives the per-window control-capture
//   indicator (28pt pointer target, keyboard-focusable)
//   and the shell must never send it.
// - Sandbox/entitlements unchanged: the existing
//   network.client entitlement covers the base's UDP
//   circuit; this contract adds none.

/// Trust class from the message template.
enum MacWireTrust590: String, Equatable {
    case trusted = "Trusted"
    case notTrusted = "NotTrusted"
}

/// Encoding class from the message template.
enum MacWireEncoding590: String, Equatable {
    case unencoded = "Unencoded"
    case zerocoded = "Zerocoded"
}

/// One pinned Low-frequency script message.
struct MacScriptWireId590: Equatable {
    let name: String
    /// Low-frequency message number (template number).
    let number: UInt16
    let trust: MacWireTrust590
    let encoding: MacWireEncoding590
    /// True only where the canonical vectors mark the
    /// message viewer-outbound eligible.
    let viewerOutbound: Bool
    /// Template block names, in wire order.
    let blocks: [String]

    /// Low messages carry the 0xFFFF prefix:
    /// wire id = 0xFFFF0000 | number.
    var wireId: UInt32 { 0xFFFF_0000 | UInt32(number) }

    /// Big-endian wire bytes, e.g. FF FF 00 84.
    var wireBytes: [UInt8] {
        [0xFF, 0xFF, UInt8(number >> 8), UInt8(number & 0xFF)]
    }
}

enum MacScriptWireIdContract590 {
    /// The canonical table, template order by number.
    static let canonical: [MacScriptWireId590] = [
        MacScriptWireId590(
            name: "ScriptAnswerYes", number: 132,
            trust: .notTrusted, encoding: .unencoded,
            viewerOutbound: true,
            blocks: ["AgentData", "Data"]),
        MacScriptWireId590(
            name: "ScriptControlChange", number: 189,
            trust: .trusted, encoding: .unencoded,
            viewerOutbound: false,
            blocks: ["Data"]),
        MacScriptWireId590(
            name: "RevokePermissions", number: 193,
            trust: .notTrusted, encoding: .unencoded,
            viewerOutbound: true,
            blocks: ["AgentData", "Data"]),
    ]

    /// The stale pre-#800 assignments. Any table still
    /// carrying one is the defect, by name.
    static let staleAssignments: [(name: String, number: UInt16)] = [
        ("ScriptAnswerYes", 189),
        ("ScriptControlChange", 193),
    ]

    static func canonicalEntry(
        named name: String
    ) -> MacScriptWireId590? {
        canonical.first { $0.name == name }
    }

    /// Validate a candidate shell-side table against the
    /// pin. Returns deterministic, sorted violation
    /// strings; empty means the table agrees with the
    /// template on every pinned message it carries.
    /// Unknown (unpinned) names are ignored — this
    /// contract governs only the three script messages.
    static func violations(
        in table: [MacScriptWireId590]
    ) -> [String] {
        var found: [String] = []
        for entry in table {
            guard let pin = canonicalEntry(named: entry.name)
            else { continue }
            if staleAssignments.contains(where: {
                $0.name == entry.name && $0.number == entry.number
            }) {
                found.append(
                    "stale:\(entry.name)=Low\(entry.number)")
            } else if entry.number != pin.number {
                found.append(
                    "number:\(entry.name)=Low\(entry.number)"
                        + "!=Low\(pin.number)")
            }
            if entry.trust != pin.trust {
                found.append(
                    "trust:\(entry.name)=\(entry.trust.rawValue)"
                        + "!=\(pin.trust.rawValue)")
            }
            if entry.encoding != pin.encoding {
                found.append(
                    "encoding:\(entry.name)"
                        + "=\(entry.encoding.rawValue)"
                        + "!=\(pin.encoding.rawValue)")
            }
            if entry.viewerOutbound != pin.viewerOutbound {
                found.append(
                    "direction:\(entry.name)Outbound"
                        + "=\(entry.viewerOutbound)")
            }
        }
        // Wire-ID collisions among pinned names (the old
        // ScriptControlChange/RevokePermissions 193 clash
        // is the canonical example).
        let pinned = table.filter {
            canonicalEntry(named: $0.name) != nil
        }
        for i in pinned.indices {
            for j in pinned.indices where j > i {
                if pinned[i].wireId == pinned[j].wireId {
                    let pair = [pinned[i].name, pinned[j].name]
                        .sorted()
                    found.append(
                        "collision:\(pair[0])+\(pair[1])"
                            + "=Low\(pinned[i].number)")
                }
            }
        }
        return Array(Set(found)).sorted()
    }

    // MARK: - macOS presentation decisions

    /// What a permission-question sheet may do. Escape
    /// and sheet dismissal send nothing; only an
    /// explicit Allow asks the base to send
    /// ScriptAnswerYes.
    enum PermissionAnswer590: Equatable {
        case allowViaBase
        case dismissSendsNothing
    }

    static func permissionAnswer(
        returnKey: Bool, escapeKey: Bool, clickedAllow: Bool
    ) -> PermissionAnswer590 {
        if escapeKey { return .dismissSendsNothing }
        if returnKey || clickedAllow { return .allowViaBase }
        return .dismissSendsNothing
    }

    /// Scripts > Revoke Permissions... menu state:
    /// present-but-disabled with no live grant.
    static func revokeMenuEnabled(
        liveGrantCount: Int
    ) -> Bool {
        liveGrantCount > 0
    }

    /// The question sheet belongs to the key window of
    /// its session only; sibling windows never stack a
    /// duplicate.
    static func shouldPresentQuestion(
        isKeyWindow: Bool, sessionAlreadyPresenting: Bool
    ) -> Bool {
        isKeyWindow && !sessionAlreadyPresenting
    }

    /// Inbound ScriptControlChange may light the
    /// capture indicator; it is never shell-sent.
    static func mayShellSend(
        _ entry: MacScriptWireId590
    ) -> Bool {
        entry.viewerOutbound
    }
}
