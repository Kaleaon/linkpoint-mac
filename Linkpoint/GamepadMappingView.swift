import SwiftUI

// MARK: - Gamepad mapping diagram view (mirror cycle 123) — macOS shell side
//
// The Android half (`ControllerMappingDiagram.kt`, blob
// `b022846485adc1751f47b82478683ee0de3b9bba`, at Android
// `738b1860`): `VisualGameControllerPanel` — preset chips,
// the Canvas-drawn controller diagram (shoulder row,
// D-pad cluster, face diamond, center cluster, analog
// stick cards), the rebind dialog, the picker grid — wired
// into `ControlsSettingsScreen.kt` + `MoreScreens.kt`.
// This file is the macOS translation, in the Settings
// window's CONTROLLER MAPPING pane (D123-5): the diagram
// is native SwiftUI Buttons in stacks, not a Canvas
// drawing — every node is Tab-focusable and VoiceOver-
// readable by construction, Return activates the focused
// node, Escape dismisses the rebind sheet, and every
// control is at least 48 pt tall (the cycle-78 floor).
// Colours are semantic only (accent / secondary) — no
// hard-coded values, matching the trunk's no-hardcoded-hex
// rule. The live pressed-highlight state is all-empty
// until the GCController binding lands (O123-2); the pane
// says so instead of faking a controller.

// MARK: - Settings pane

/// The Settings window's CONTROLLER MAPPING pane (mirror
/// cycle 123): the preset picker, the left-stick mode
/// picker, the interactive controller diagram, the rebind
/// sheet, and reset. The pane reads the app-level
/// gamepad-mapping store; its values persist per account
/// now, and the follow-up GCController binding applies
/// them on attach (the LOD precedent). The invert flags
/// come from the Controls pane's store — the view takes
/// them as values, it owns no second store (D123-2).
struct MacGamepadMappingView: View {
    @ObservedObject var store: MacGamepadMappingStore
    var invertLookX: Bool = false
    var invertLookY: Bool = false

    /// The button the rebind sheet is open for, if any.
    @State private var selectedButton: MacGamepadButton?
    /// Live controller telemetry — all-empty until the
    /// GCController binding lands (O123-2).
    @State private var liveState = MacGamepadLiveState()

    var body: some View {
        Form {
            Section("Preset") {
                Picker("Preset", selection: presetBinding) {
                    ForEach(MacGamepadPreset.allCases, id: \.self) { preset in
                        Text(preset.label).tag(preset as MacGamepadPreset?)
                    }
                }
                .pickerStyle(.segmented)
                .frame(minHeight: 48)
                .accessibilityLabel("Gamepad preset")
                .accessibilityHint("SL Standard or SL Camera and Flycam. A mapping that matches neither preset is Custom.")
                Text(store.mapping.matchingGamepadPreset()?.summary
                     ?? "Custom mapping — tap any controller button on the diagram to edit or swap.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker("Left stick", selection: leftStickBinding) {
                    ForEach(MacGamepadLeftStickMode.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(minHeight: 48)
                .accessibilityLabel("Left stick mode")
                .accessibilityHint("Twin-Stick moves and strafes; SL Classic moves and turns like W A S D.")
                Button("Clear All Bindings") {
                    store.update(MacGamepadMapping(
                        bindings: [:], leftStickMode: store.mapping.leftStickMode))
                }
                .frame(minHeight: 48)
                .accessibilityHint("Unbinds every controller button. The left-stick mode is kept.")
            }

            Section("Controller diagram") {
                Text(liveStatusLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                // Shoulder triggers & bumpers (LT, LB … RB, RT).
                HStack(spacing: 8) {
                    ForEach([MacGamepadButton.leftTrigger, .leftShoulder,
                             .rightShoulder, .rightTrigger], id: \.self) { button in
                        padNodeButton(button)
                    }
                }
                // D-pad cluster, center cluster, face diamond.
                HStack(alignment: .top, spacing: 16) {
                    clusterGrid(
                        top: .dpadUp, left: .dpadLeft,
                        right: .dpadRight, bottom: .dpadDown)
                    VStack(spacing: 8) {
                        padNodeButton(.buttonOptions)
                        padNodeButton(.buttonMenu)
                    }
                    clusterGrid(
                        top: .buttonY, left: .buttonX,
                        right: .buttonB, bottom: .buttonA)
                }
                // Analog stick cards (L3 / R3) with role lines.
                HStack(spacing: 8) {
                    stickCard(button: .leftThumbstickButton,
                              role: MacGamepadMappingLabels.leftStickSummary(store.mapping.leftStickMode))
                    stickCard(button: .rightThumbstickButton,
                              role: MacGamepadMappingLabels.rightStickSummary(
                                invertLookX: invertLookX, invertLookY: invertLookY))
                }
            }

            Section {
                Button("Reset controller mapping to viewer defaults") {
                    store.resetToViewerDefaults()
                }
                .frame(minHeight: 48)
                .accessibilityHint("Restores the SL Standard preset: A Jump, B Crouch, X Interact, Y Fly, LT/RT Zoom, D-Pad Move.")
            } footer: {
                Text("Tap any controller button to rebind it — the new action takes the button and the old action is unbound. The mapping persists per account now; the live controller binding (GameController framework) and the pressed-button highlights land with the session cycle. Tab moves between buttons, Return opens the rebind sheet, Escape closes it. No controller needs to be connected to configure the mapping.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .sheet(item: $selectedButton) { button in
            MacGamepadRebindSheet(store: store, button: button)
        }
    }

    private var liveStatusLine: String {
        if liveState.pressedButtons.isEmpty && liveState.lastButton == nil {
            return "No live controller input yet — the GameController binding lands with the session cycle. Tap any button below to assign jumping, camera, or movement."
        }
        let pressed = liveState.pressedButtons.map(\.shortGlyph).sorted().joined(separator: ", ")
        return "Pressed: \(pressed.isEmpty ? "—" : pressed)"
    }

    private var presetBinding: Binding<MacGamepadPreset?> {
        Binding(
            get: { store.mapping.matchingGamepadPreset() },
            set: { preset in
                guard let preset else { return }
                store.update(store.mapping.withGamepadPreset(preset))
            }
        )
    }

    private var leftStickBinding: Binding<MacGamepadLeftStickMode> {
        Binding(
            get: { store.mapping.leftStickMode },
            set: { mode in
                var next = store.mapping
                next.leftStickMode = mode
                store.update(next)
            }
        )
    }

    /// One diagram node: the glyph + the bound action's
    /// short label (ControllerMappingDiagram.kt
    /// `PadNodeButton`). Tapping opens the rebind sheet.
    private func padNodeButton(_ button: MacGamepadButton) -> some View {
        let bound = store.mapping.actionForGamepadButton(button)
        let pressed = liveState.pressedButtons.contains(button)
        let selected = selectedButton == button
        return Button {
            selectedButton = button
        } label: {
            VStack(spacing: 2) {
                Text(button.shortGlyph)
                    .font(.headline)
                Text(MacGamepadMappingLabels.shortActionLabel(bound))
                    .font(.caption2)
                    .lineLimit(1)
            }
            .frame(minWidth: 64, minHeight: 48)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.accentColor.opacity(pressed ? 0.30 : selected ? 0.18 : 0))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.accentColor, lineWidth: selected ? 2 : 0)
        )
        .accessibilityLabel("\(button.fullName), \(MacGamepadMappingLabels.shortActionLabel(bound))")
        .accessibilityHint("Activate to rebind this button. \(button.secondLifeHint).")
        .accessibilityValue(pressed ? "Pressed" : "")
    }

    /// A 3×3 diamond cluster (D-pad or face buttons):
    /// top / left / right / bottom around a spacer.
    private func clusterGrid(top: MacGamepadButton, left: MacGamepadButton,
                             right: MacGamepadButton, bottom: MacGamepadButton) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Color.clear.frame(width: 64, height: 48)
                padNodeButton(top)
                Color.clear.frame(width: 64, height: 48)
            }
            HStack(spacing: 8) {
                padNodeButton(left)
                Color.clear.frame(width: 64, height: 48)
                padNodeButton(right)
            }
            HStack(spacing: 8) {
                Color.clear.frame(width: 64, height: 48)
                padNodeButton(bottom)
                Color.clear.frame(width: 64, height: 48)
            }
        }
    }

    /// An analog-stick card: the L3/R3 node button plus its
    /// role line (ControllerMappingDiagram.kt
    /// `AnalogStickCard`).
    private func stickCard(button: MacGamepadButton, role: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            padNodeButton(button)
            Text(role)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Rebind sheet

/// The rebind sheet for one physical button
/// (ControllerMappingDiagram.kt `AssignGamepadButtonDialog`
/// + `VisualGamepadButtonPickerGrid`): every action
/// grouped by category, plus Unbound. Choosing an action
/// gives this button to it and unbinds the action that
/// held it; choosing Unbound clears the button. Return
/// activates the focused row, Escape cancels.
struct MacGamepadRebindSheet: View {
    @ObservedObject var store: MacGamepadMappingStore
    var button: MacGamepadButton
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Bind \(button.fullName)")
                .font(.headline)
                .padding()
            Text("Currently: \(MacGamepadMappingLabels.shortActionLabel(store.mapping.actionForGamepadButton(button)))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding([.leading, .trailing, .bottom])
            List {
                Button("Unbound") {
                    apply(nil)
                }
                .frame(minHeight: 48)
                .accessibilityLabel("Unbound")
                .accessibilityHint("Clears this button so it does nothing.")
                ForEach(MacWorldActionCategory.allCases, id: \.self) { category in
                    Section(category.rawValue) {
                        ForEach(MacWorldAction.allCases.filter { $0.category == category }, id: \.self) { action in
                            Button {
                                apply(action)
                            } label: {
                                HStack {
                                    Text(action.label)
                                    Spacer()
                                    if let held = store.mapping.bindings[action] {
                                        Text(held.spokenLabel)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    if store.mapping.actionForGamepadButton(button) == action {
                                        Text("Current")
                                            .font(.caption)
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                            }
                            .frame(minHeight: 48)
                            .accessibilityLabel("\(action.label)\(store.mapping.bindings[action].map { ", currently on \($0.spokenLabel)" } ?? "")")
                            .accessibilityHint("Binds \(button.fullName) to \(action.label).")
                        }
                    }
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .frame(minHeight: 48)
            }
            .padding()
        }
        .frame(minWidth: 420, minHeight: 480)
    }

    private func apply(_ action: MacWorldAction?) {
        store.update(store.mapping.withGamepadButtonMapped(button, to: action))
        dismiss()
    }
}
