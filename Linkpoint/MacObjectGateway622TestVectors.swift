import Foundation

// Mirror cycle 622 test vectors: mac object-properties
// capability gateway + Inspect presentation policy.
// Pure checks; no sockets, no defaults, no windows.

enum MacObjectGateway622TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        let gateway = MacPendingBaseObjectPropertiesGateway()
        check("status-pending-base",
            gateway.capabilityStatus == .pendingBase)
        check("cached-nil-with-session",
            gateway.cachedProperties(
                localId: 42, hasSession: true) == nil)
        check("cached-nil-no-session",
            gateway.cachedProperties(
                localId: 42, hasSession: false) == nil)
        check("request-pending-with-session",
            gateway.requestProperties(
                localId: 42, hasSession: true)
                == .pendingBase)
        check("request-unavailable-no-session",
            gateway.requestProperties(
                localId: 42, hasSession: false)
                == .unavailable)

        func present(
            _ availability: MacCapabilityAvailability,
            _ hasSession: Bool,
            _ selectionCount: Int
        ) -> MacObjectInspectPresentation {
            MacObjectGatewayPolicy622.presentation(
                availability: availability,
                hasSession: hasSession,
                selectionCount: selectionCount)
        }
        check("no-selection-disabled",
            present(.available, true, 0)
                == .disabledNoSelection)
        check("negative-selection-disabled",
            present(.available, true, -1)
                == .disabledNoSelection)
        check("no-selection-beats-no-session",
            present(.pendingBase, false, 0)
                == .disabledNoSelection)
        check("no-session-disabled",
            present(.pendingBase, false, 1)
                == .disabledNoSession)
        check("pending-notice",
            present(.pendingBase, true, 1)
                == .pendingBaseNotice)
        check("unavailable-with-session-notice",
            present(.unavailable, true, 3)
                == .pendingBaseNotice)
        check("available-single",
            present(.available, true, 1) == .available)
        check("available-multi-primary",
            present(.available, true, 5) == .available)

        check("display-live-snapshot",
            MacObjectGatewayPolicy622.mayDisplaySnapshot(
                availability: .available,
                snapshotPresent: true))
        check("never-display-pending",
            !MacObjectGatewayPolicy622.mayDisplaySnapshot(
                availability: .pendingBase,
                snapshotPresent: true))
        check("never-display-absent",
            !MacObjectGatewayPolicy622.mayDisplaySnapshot(
                availability: .available,
                snapshotPresent: false))
        check("notice-nonempty",
            !MacObjectGatewayPolicy622
                .pendingBaseNotice.isEmpty)
        return failures
    }
}
