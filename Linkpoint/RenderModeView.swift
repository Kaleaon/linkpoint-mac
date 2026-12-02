import SwiftUI

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)
//
// macOS parameters: this is a pane of the app's Settings window
// (opened from the menu bar, ⌘, — the iOS app has no menu bar and
// no Settings window; its render UI is a Preferences screen
// instead). Mouse + keyboard first: Tab moves through the controls
// in order, the steppers take arrow keys, Return commits a typed
// number, Escape closes the Settings window (standard macOS
// behaviour). No touch targets, no safe areas, no sheets — a
// resizable desktop window pane, like the rest of the app's settings.
//
// The pane edits the per-account store and pushes every change
// into the live session at once through the adapter; until a
// session exists the settings persist only (the U-56 precedent).
// The pane never draws an avatar — the warning-bar lines it shows
// are read-outs (the bar itself lands with the world view), and
// the imposter / jelly draws are the renderer cycle's, not this
// pane's (see `MacRenderDrawAction.drawnByRendererYet`).

struct RenderModeSettingsView: View {
    @ObservedObject var store: MacRenderSettingsStore
    @ObservedObject var adapter: MacRenderModeSessionAdapter

    /// Called after every change so the session cycle can push
    /// the new settings into the connected session
    /// (`setRenderSettings`). Nil until a session exists — the
    /// settings still persist locally without one.
    var onChange: ((MacRenderSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Complexity limit") {
                Picker("Mode", selection: binding(\.complexityMode)) {
                    ForEach(MacRenderComplexityMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .help("RenderAvatarComplexityMode: limit by complexity (0), friends are always shown fully (1), or only friends are shown (2).")
                Stepper(
                    "Max complexity: \(maxComplexityLabel)",
                    value: binding(\.maxComplexity),
                    in: MacRenderSettings.maxComplexityRange,
                    step: MacRenderSettings.maxComplexityStep
                )
                .help("RenderAvatarMaxComplexity: avatars over this ARC total render as a solid-colour outline (jelly). 0 = disabled — no limit, and the surface-area gate is disregarded too.")
                Stepper(
                    "Non-impostors: \(maxNonImpostorsLabel)",
                    value: binding(\.maxNonImpostors),
                    in: MacRenderSettings.maxNonImpostorsRange,
                    step: 1
                )
                .help("RenderAvatarMaxNonImpostors: the nearest N avatars render fully; the rest become textured imposters. 66 = unlimited.")
                Stepper(
                    "Max render time: \(formattedArtMs) ms",
                    value: binding(\.maxArtMs),
                    in: MacRenderSettings.maxArtMsRange,
                    step: MacRenderSettings.maxArtMsStep
                )
                .help("The GPU render-time limit (ART) in milliseconds — an avatar over it takes the too-slow path. Viewer default 4.699 ms.")
            }

            Section("Friends") {
                Toggle("Hide all non-friends", isOn: binding(\.friendsOnly))
                    .help("RenderAvatarFriendsOnly: hide every non-friend as a silhouette. Does not affect animeshes, nor yourself.")
                Toggle("Friends always render fully", isOn: binding(\.friendsAlwaysFull))
                    .help("Catznip: friends are exceptions — they always render fully, whatever the mode switch says.")
                Toggle("Nearby avatars are exceptions", isOn: binding(\.nearbyExceptions))
                    .help("Catznip: avatars within the nearby range below are exceptions — they render fully, whatever the mode switch says.")
                Stepper(
                    "Nearby range: \(formattedNearbyRange) m",
                    value: binding(\.nearbyRangeMeters),
                    in: MacRenderSettings.nearbyRangeRange,
                    step: MacRenderSettings.nearbyRangeStep
                )
                .disabled(!store.settings.nearbyExceptions)
                .help("Chat range — the Catznip \"nearby\" distance for the exceptions above.")
            }

            Section("Render others as") {
                Picker("Render others as", selection: binding(\.othersMode)) {
                    ForEach(MacRenderOthersMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)
                .help("Catznip's Render-Others-As switch. Per-avatar settings beat the switch — Do not render still yields a silhouette in Imposters mode, Always render still yields full in Silhouettes mode — and the mute list beats everything: a blocked avatar is never resurrected as an imposter.")
                Text(othersModeFootnote)
                    .foregroundStyle(.secondary)
            }

            Section("Imposters and jelly") {
                Toggle("Distance-based impostors", isOn: binding(\.autoTuneImpostorByDist))
                    .help("Optimise avatars beyond the far distance below into imposters (opt-in in the viewer).")
                Stepper(
                    "Far distance: \(formattedFarAway) m",
                    value: binding(\.autoTuneImpostorFarAwayDistance),
                    in: MacRenderSettings.farAwayDistanceRange,
                    step: MacRenderSettings.farAwayDistanceStep
                )
                .disabled(!store.settings.autoTuneImpostorByDist)
                .help("Beyond this distance an avatar is optimised (distance variant only).")
                Toggle("Allow my own avatar to be impostored", isOn: binding(\.allowSelfImpostor))
                    .help("The own avatar may be impostored. Off by default — yourself always renders fully otherwise.")
                Toggle("Colourise jellydolls by avatar", isOn: binding(\.colorizeJellydolls))
                    .help("Tint each muted avatar a colour picked from its UUID spectrum (COLORIZE_JELLYDOLLS). Off is the official-build behaviour: every jelly is grey.")
            }

            Section("Region report") {
                if let report = adapter.regionReport {
                    if let line = MacRenderWarningBar.regionNoticeLine(
                        reportingLimit: report.reportingLimit, overlimit: report.overlimit) {
                        Text(line)
                    } else {
                        Text("The region reports \(report.reportingLimit) avatars, none over the limit.")
                            .foregroundStyle(.secondary)
                    }
                    Button("Acknowledge region notice") {
                        adapter.acknowledgeRegionNotice(now: Date())
                    }
                    .help("Record this report as seen — the next notice waits for a real change and the full \(store.settings.complexityChangesPopUpDelay) s delay.")
                } else {
                    Text("The region has not reported avatar complexity (the local OpenSim does not offer the AvatarRenderInfo capability) — the notice, the region counts, and the warning bar wait for a region that does.")
                        .foregroundStyle(.secondary)
                }
                if adapter.overLimitCount > 0 {
                    Text(MacRenderWarningBar.headerLine(overLimitCount: adapter.overLimitCount))
                }
                if let account = store.account {
                    Text("Render settings for \(account).")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Sign in to keep these settings per account — changes now apply to this launch only.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore the official viewer defaults: limit by complexity, no complexity cap, 12 non-impostors, 4.699 ms render-time limit, friends always full, everyone rendered normally.")
            } footer: {
                Text("The imposter billboard and the jelly tint are not drawn yet — the renderer cycle lands them. Until then an avatar the decision demotes to imposter or silhouette still draws normally; it is never hidden for a draw this shell cannot perform. The visibility rank the decision uses is the shell's draw order until the U-61 camera model supplies a real one.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, minHeight: 520)
    }

    private var maxComplexityLabel: String {
        store.settings.maxComplexity == 0
            ? "disabled (unlimited)"
            : "\(store.settings.maxComplexity)"
    }

    private var maxNonImpostorsLabel: String {
        store.settings.maxNonImpostors >= MacRenderSettings.nonImpostorsMaxSlider
            ? "unlimited"
            : "\(store.settings.maxNonImpostors)"
    }

    private var formattedArtMs: String {
        String(format: "%.1f", store.settings.maxArtMs)
    }

    private var formattedNearbyRange: String {
        String(format: "%.0f", store.settings.nearbyRangeMeters)
    }

    private var formattedFarAway: String {
        String(format: "%.0f", store.settings.autoTuneImpostorFarAwayDistance)
    }

    private var othersModeFootnote: String {
        switch store.settings.othersMode {
        case .everyone:
            return "Everyone renders normally, subject to the complexity limit and the non-impostor count above."
        case .imposters:
            return "Everyone renders as a textured imposter (except friends, nearby avatars, and individual exceptions). Overrides the non-impostor count."
        case .silhouettes:
            return "Everyone renders as a solid-colour silhouette (except friends, nearby avatars, and individual exceptions)."
        case .selfAndExceptions:
            return "Only yourself and exceptions render — everyone else is de-rendered. Animeshes are exempt: control avatars still render."
        case .onlySelf:
            return "Only yourself renders — everyone else is de-rendered, exceptions included. Animeshes are exempt: control avatars still render."
        }
    }

    /// A binding onto one field of the stored settings: writes
    /// through to the per-account files and notifies `onChange`
    /// so a live session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacRenderSettings, Value>) -> Binding<Value> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { newValue in
                var next = store.settings
                next[keyPath: keyPath] = newValue
                store.updateSettings(next)
                onChange?(next)
            }
        )
    }
}
