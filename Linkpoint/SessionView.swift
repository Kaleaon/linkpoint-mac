import SwiftUI

// MARK: - Post-login screen (scaffold)
//
// Shows what the login returned and owns the Log Out action. The 3D
// world view, chat, inventory and the rest land in later cycles; this
// screen's job is to prove the login round-trip end to end and to
// give the session a visible, honest state — it never claims a world
// connection the base has not opened yet. `ViewerSession.connect`
// (UDP circuit + handshake) is the next cycle's work; until it lands,
// Log Out tears down local state only (see
// LinkpointBaseLoginService.disconnect).

struct SessionView: View {
    @ObservedObject var viewModel: LoginViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let session = viewModel.session {
                Text("Logged in as \(session.fullName)")
                    .font(.title2)
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow("Agent") { Text(session.agentId) }
                    GridRow("Session") { Text(session.sessionId) }
                    GridRow("Simulator") { Text("\(session.simIp):\(session.simPort)") }
                    GridRow("Region") { Text("(\(session.regionX), \(session.regionY))") }
                    GridRow("Buddies") { Text("\(session.buddyCount)") }
                    GridRow("Capabilities") { Text(session.seedCapabilityPresent ? "Seed capability received" : "No seed capability") }
                }
                .font(.body.monospaced())
                .textSelection(.enabled)

                if session.firstLogin == true {
                    Text("Welcome — the grid reports this as the account's first login.")
                        .foregroundStyle(.secondary)
                }
                if !session.gridMessage.isEmpty {
                    Text(session.gridMessage)
                        .foregroundStyle(.secondary)
                }

                Text("World view (3D, chat, inventory) lands in the next cycle, once ViewerSession.connect is wired against the built framework.")
                    .foregroundStyle(.secondary)
            } else {
                Text("No session.")
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack {
                Button("Macro Console") {
                    openWindow(id: "macro-console")
                }
                .keyboardShortcut("l", modifiers: [.control, .option])
                .help("Open the /lua macro console (U-59) — run the automation script or one command line at a time.")
                Spacer()
                Button("Log Out") {
                    viewModel.logOut()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(minWidth: 480, minHeight: 320)
    }
}
