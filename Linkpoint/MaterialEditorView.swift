import Observation
import SwiftUI

// MARK: - Live material editor floater (design §6, Phase 4 shell;
// mirror cycle 60; Android trunk session 263/264, remote main
// `80e6d7ed`, local `4fe3e38`)
//
// The separate single-instance `live_material_editor` floater
// (`LLMaterialEditor`), NOT a Build-floater tab — in its own
// resizable macOS window ("live-material-editor", Window menu,
// Ctrl+⌘+E), translated into macOS parameters, never an iOS
// copy:
// - Keyboard-first tab order (the view order IS the tab
//   order), Return commits a typed value, Escape dismisses
//   the window (the Close button carries `.cancelAction`).
// - Multi-window + menu bar: the window is a real desktop
//   window; the menu bar stays live while it is open.
// - App Sandbox conventions: nothing here touches the file
//   system — the editor edits the live session only.
// - Live mode: every control commit applies immediately
//   (the view model's `apply` commits the merged override
//   document through the session adapter); there is no
//   Apply/OK button, by design.
// - No object-selection model and no build UI exist yet — the
//   editor takes objectId+side as input (the Face row); the
//   session cycle resolves the face once object selection /
//   picking lands (a separate prerequisite chunk). Until then
//   the window opens in its honest no-face state and commits
//   nothing.
// - No-material / blank faces show the defaults with every
//   control DISABLED (the viewer's `setEnableEditing(false)`).
//
// What is NOT here: the Object tab (MultipleObjectUpdate UDP
// — a later chunk, do NOT build it here); the Build floater;
// any texture picker (texture slots take a UUID, typed or
// pasted — the asset picker is a later chunk); server-echo
// confirmation (the echo is not consumed as confirmation —
// the trunk's honest limit, carried).

// MARK: - The view model

/// The live material editor's view model. Lives at the app
/// level so the window and the session cycle share it — and
/// so the session cycle can attach the live session's adapter
/// to it once a session exists. Until then the window opens
/// in its honest no-face state: no live session, no face, no
/// commits. The model owns no settings and no file.
@Observable
final class MaterialEditorViewModel {
    /// The editor state for the face under edit, or nil until
    /// the session cycle resolves a face. The window shows the
    /// no-face state while this is nil — no face is ever
    /// guessed.
    private(set) var state: MacMaterialEditorState?

    /// The commit target, typed by the user (no selection
    /// model exists yet): the object id, as a UUID string.
    var objectIdText: String = ""

    /// The commit target face index, as typed.
    var sideText: String = "0"

    /// The last commit's outcome, as the window shows it
    /// ("—" until the first commit is attempted).
    private(set) var lastCommit: String?

    /// True while a commit Task is in flight. The window
    /// shows it; the guard itself lives in the adapter.
    private(set) var isCommitting = false

    private var adapter: MacMaterialEditorSessionAdapter?

    /// True only when a live session is attached. Commit
    /// buttons stay disabled until then.
    var isConnected: Bool { adapter != nil }

    /// The face state as the window's header shows it, or
    /// "No face loaded" while `state` is nil.
    var faceStateText: String {
        guard let state else { return "No face loaded" }
        switch state.faceState {
        case .noMaterial: return "No material — defaults shown, editing disabled"
        case .blank: return "Blank material — defaults shown, editing disabled"
        case .baseOnly: return "Base material — editable"
        case .override: return "Base material + override — editable"
        }
    }

    /// Attach the live session's adapter (called by the
    /// session cycle once a `ViewerSession` exists).
    func attach(adapter: MacMaterialEditorSessionAdapter) {
        self.adapter = adapter
        if lastCommit != nil { lastCommit = nil }
    }

    /// Drop the adapter on disconnect. The editor state is
    /// cleared with it — a fresh session re-resolves from
    /// scratch instead of inheriting the previous session's
    /// face.
    func detach() {
        adapter?.reset()
        adapter = nil
        if state != nil { state = nil }
        if lastCommit != nil { lastCommit = nil }
    }

    /// Resolve the editor for a face (called by the session
    /// cycle when face data arrives — base asset + override +
    /// render-material id). Returns false, leaving the shown
    /// face untouched, while a commit is in flight: the
    /// viewer's rule is that selection updates are dropped
    /// during a commit (llmaterialeditor.cpp:3354-3406), so a
    /// face that arrives mid-commit waits for the next
    /// resolve instead of yanking the face under edit.
    @discardableResult
    func resolveFace(
        base: MacGltfMaterial?,
        override: MacMaterialOverride?,
        materialId: UUID?
    ) -> Bool {
        if let adapter, !adapter.selectionUpdateAllowed() { return false }
        let resolved = macResolveEditorState(base: base, override: override, materialId: materialId)
        if resolved != state { state = resolved }
        return true
    }

    /// The commit target as parsed values, or nil when the
    /// typed object id is not a UUID or the side is not an
    /// integer. Nothing is committed without a valid target.
    var commitTarget: (objectId: UUID, side: Int)? {
        guard let objectId = UUID(uuidString: objectIdText.trimmingCharacters(in: .whitespaces)),
              let side = Int(sideText.trimmingCharacters(in: .whitespaces)) else {
            return nil
        }
        return (objectId, side)
    }

    /// Apply one user edit: the field changes in the display
    /// material and its dirty bit is set; when the merged
    /// override document exists (something changed and the
    /// face is editable) it is committed immediately — live
    /// mode has no Apply/OK. A commit with no valid target or
    /// no attached adapter is not attempted; the edit stays
    /// local and `lastCommit` says why, and the next valid
    /// edit re-sends the full merged document (the dirty-flag
    /// merge is idempotent — the same values go out again).
    ///
    /// After a successful commit the dirty bits stay set
    /// until the session cycle re-resolves the face (on the
    /// server echo or a selection change) — the trunk's model
    /// has no "mark clean" step, and this mirror does not
    /// invent one. A further edit before that re-resolve
    /// re-sends the full merged document.
    func apply(_ edit: MacMaterialEdit) {
        guard let current = state else { return }
        let next = macApplyEdit(current, edit)
        state = next
        guard let document = macBuildOverrideDocument(next) else { return }
        guard let adapter else {
            lastCommit = "No session — edit kept locally, nothing sent"
            return
        }
        guard let target = commitTarget else {
            lastCommit = "No valid object id / side — edit kept locally, nothing sent"
            return
        }
        if adapter.commitInFlight {
            lastCommit = "Commit refused — another commit is in flight"
            return
        }
        isCommitting = true
        Task {
            let ok = await adapter.commitFaceMaterialEdit(
                objectId: target.objectId, side: target.side, material: document)
            await MainActor.run {
                isCommitting = false
                lastCommit = ok ? "Committed" : "Commit failed — see the session log"
            }
        }
    }
}

// MARK: - One slider row (slider + numeric field, commit on release)

/// One floater slider row: a Slider plus a numeric field,
/// both bound to the same draft value; the edit commits when
/// the drag ends or Return is pressed in the field. The
/// Slider's step is the arrow-key step, so the keyboard-first
/// path works three ways: Tab to the slider and use the arrow
/// keys, Tab to the field and type a number + Return.
private struct MaterialEditorSliderRow: View {
    var label: String
    var value: Float
    var range: ClosedRange<Float>
    var step: Float
    var fractionDigits: Int
    var unit: String
    var help: String
    var onCommit: (Float) -> Void

    @State private var draft: Float?

    var body: some View {
        HStack {
            Text(label)
                .frame(width: 110, alignment: .leading)
            Slider(
                value: Binding(
                    get: { draft ?? value },
                    set: { draft = $0 }
                ),
                in: range,
                step: step,
                onEditingChanged: { editing in
                    if !editing {
                        onCommit(draft ?? value)
                        draft = nil
                    }
                }
            )
            .help(help + " Arrow keys step it when the slider is focused.")
            TextField(
                label,
                value: Binding(
                    get: { Double(draft ?? value) },
                    set: { draft = Float($0) }
                ),
                format: .number.precision(.fractionLength(fractionDigits))
            )
            .frame(width: 70)
            .multilineTextAlignment(.trailing)
            .help("Type a value and press Return to commit it.")
            .onSubmit {
                onCommit(draft ?? value)
                draft = nil
            }
            Text(unit)
                .frame(width: 14, alignment: .leading)
                .foregroundStyle(.secondary)
        }
        .onChange(of: value) { _, _ in draft = nil }
    }
}

// MARK: - One texture UUID row (Return commits, empty clears)

/// One texture slot row: a UUID text field. Return commits
/// the typed UUID; an empty field clears the slot; a
/// non-UUID string is refused with the inline note and the
/// slot is left alone. The asset picker is a later chunk —
/// this row takes a UUID, typed or pasted, and nothing else.
private struct MaterialEditorTextureRow: View {
    var label: String
    var current: UUID?
    var onCommit: (UUID?) -> Void

    @State private var text: String = ""
    @State private var invalid: Bool = false

    var body: some View {
        HStack {
            Text(label)
                .frame(width: 110, alignment: .leading)
            TextField("UUID (empty clears)", text: $text)
                .onSubmit(commit)
                .onAppear { text = current?.uuidString ?? "" }
                .onChange(of: current) { _, newValue in text = newValue?.uuidString ?? "" }
            if invalid {
                Text("Not a UUID")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private func commit() {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            invalid = false
            onCommit(nil)
            return
        }
        guard let id = UUID(uuidString: trimmed) else {
            invalid = true
            return
        }
        invalid = false
        onCommit(id)
    }
}

// MARK: - The floater window

/// The live material editor floater: the face row, the
/// colour / factor / emissive / alpha controls, the texture
/// UUID rows, and the commit status line. Every control is
/// disabled while no face is loaded or the face is not
/// editable; the window never presents a disabled face as
/// editable, and never commits without a session and a valid
/// object id + side.
struct MaterialEditorView: View {
    @Bindable var model: MaterialEditorViewModel
    @Environment(\.dismiss) private var dismiss

    private var state: MacMaterialEditorState? { model.state }
    private var editable: Bool { state?.editable ?? false }

    private func rgb(_ index: Int, fallback: Float) -> Float {
        guard let values = state?.material.baseColor, index < values.count else { return fallback }
        return values[index]
    }

    private func emissive(_ index: Int) -> Float {
        guard let values = state?.material.emissive, index < values.count else { return 0 }
        return values[index]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Face row — the commit target. No selection
            // model exists yet, so the target is typed in.
            Group {
                Text("Face")
                    .font(.headline)
                HStack {
                    Text("Object id")
                        .frame(width: 110, alignment: .leading)
                    TextField("Object UUID", text: $model.objectIdText)
                        .help("The object to edit — typed in until object selection lands (a separate chunk).")
                    Text("Side")
                        .frame(width: 40, alignment: .trailing)
                    TextField("Side", text: $model.sideText)
                        .frame(width: 50)
                        .multilineTextAlignment(.trailing)
                        .help("The face index on the object.")
                }
                Text(model.faceStateText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Divider()
            // Base colour + transparency.
            Group {
                Text("Base colour")
                    .font(.headline)
                MaterialEditorSliderRow(
                    label: "Red", value: rgb(0, fallback: 1), range: 0...1, step: 0.01,
                    fractionDigits: 2, unit: "",
                    help: "Base colour, red channel."
                ) { commitBaseColor(channel: 0, value: $0) }
                .disabled(!editable)
                MaterialEditorSliderRow(
                    label: "Green", value: rgb(1, fallback: 1), range: 0...1, step: 0.01,
                    fractionDigits: 2, unit: "",
                    help: "Base colour, green channel."
                ) { commitBaseColor(channel: 1, value: $0) }
                .disabled(!editable)
                MaterialEditorSliderRow(
                    label: "Blue", value: rgb(2, fallback: 1), range: 0...1, step: 0.01,
                    fractionDigits: 2, unit: "",
                    help: "Base colour, blue channel."
                ) { commitBaseColor(channel: 2, value: $0) }
                .disabled(!editable)
                MaterialEditorSliderRow(
                    label: "Transparency", value: state?.transparency ?? 0, range: 0...100, step: 1,
                    fractionDigits: 0, unit: "%",
                    help: "Transparency 0–100. Alpha = 1 − transparency/100."
                ) { model.apply(.transparency(percent: $0)) }
                .disabled(!editable)
            }
            Divider()
            // Factors.
            Group {
                Text("Factors")
                    .font(.headline)
                MaterialEditorSliderRow(
                    label: "Metallic", value: state?.material.metallicFactor ?? 1, range: 0...1, step: 0.01,
                    fractionDigits: 2, unit: "",
                    help: "Metallic factor, 0–1."
                ) { model.apply(.metallicFactor(value: $0)) }
                .disabled(!editable)
                MaterialEditorSliderRow(
                    label: "Roughness", value: state?.material.roughnessFactor ?? 1, range: 0...1, step: 0.01,
                    fractionDigits: 2, unit: "",
                    help: "Roughness factor, 0–1."
                ) { model.apply(.roughnessFactor(value: $0)) }
                .disabled(!editable)
            }
            Divider()
            // Emissive + alpha.
            Group {
                Text("Emissive and alpha")
                    .font(.headline)
                MaterialEditorSliderRow(
                    label: "Emissive R", value: emissive(0), range: 0...1, step: 0.01,
                    fractionDigits: 2, unit: "",
                    help: "Emissive colour, red channel."
                ) { commitEmissive(channel: 0, value: $0) }
                .disabled(!editable)
                MaterialEditorSliderRow(
                    label: "Emissive G", value: emissive(1), range: 0...1, step: 0.01,
                    fractionDigits: 2, unit: "",
                    help: "Emissive colour, green channel."
                ) { commitEmissive(channel: 1, value: $0) }
                .disabled(!editable)
                MaterialEditorSliderRow(
                    label: "Emissive B", value: emissive(2), range: 0...1, step: 0.01,
                    fractionDigits: 2, unit: "",
                    help: "Emissive colour, blue channel."
                ) { commitEmissive(channel: 2, value: $0) }
                .disabled(!editable)
                HStack {
                    Text("Alpha mode")
                        .frame(width: 110, alignment: .leading)
                    Picker("", selection: Binding(
                        get: { state?.material.alphaMode ?? .opaque },
                        set: { model.apply(.alphaMode(mode: $0)) }
                    )) {
                        Text("Opaque").tag(MacAlphaMode.opaque)
                        Text("Blend").tag(MacAlphaMode.blend)
                        Text("Mask").tag(MacAlphaMode.mask)
                    }
                    .pickerStyle(.segmented)
                    .disabled(!editable)
                    .help("Alpha mode: Opaque, Blend, or Mask.")
                }
                MaterialEditorSliderRow(
                    label: "Alpha cutoff", value: state?.material.alphaCutoff ?? 0.5, range: 0...1, step: 0.01,
                    fractionDigits: 2, unit: "",
                    help: "Alpha cutoff, 0–1 (Mask mode)."
                ) { model.apply(.alphaCutoff(value: $0)) }
                .disabled(!editable)
                Toggle("Double sided", isOn: Binding(
                    get: { state?.material.doubleSided ?? false },
                    set: { model.apply(.doubleSided(value: $0)) }
                ))
                .disabled(!editable)
                .help("Render both faces of the geometry.")
            }
            Divider()
            // Textures — UUID rows; the asset picker is a
            // later chunk.
            Group {
                Text("Textures")
                    .font(.headline)
                MaterialEditorTextureRow(
                    label: "Base colour",
                    current: state?.material.textures[.baseColor]
                ) { model.apply(.baseColorTexture(id: $0)) }
                .disabled(!editable)
                MaterialEditorTextureRow(
                    label: "Metallic-rough",
                    current: state?.material.textures[.metallicRoughness]
                ) { model.apply(.metallicRoughnessTexture(id: $0)) }
                .disabled(!editable)
                MaterialEditorTextureRow(
                    label: "Emissive",
                    current: state?.material.textures[.emissive]
                ) { model.apply(.emissiveTexture(id: $0)) }
                .disabled(!editable)
                MaterialEditorTextureRow(
                    label: "Normal",
                    current: state?.material.textures[.normal]
                ) { model.apply(.normalTexture(id: $0)) }
                .disabled(!editable)
            }
            Divider()
            // Status line + Close (Escape dismisses).
            HStack {
                Text(model.lastCommit ?? "—")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if model.isCommitting {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .help("Close the material editor (Escape).")
            }
            if state == nil {
                Text("No face loaded — the session cycle resolves a face once object selection lands. Commits need a live session and a valid object id + side.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(minWidth: 480, minHeight: 620)
    }

    private func commitBaseColor(channel: Int, value: Float) {
        var rgb: [Float] = [self.rgb(0, fallback: 1), self.rgb(1, fallback: 1), self.rgb(2, fallback: 1)]
        rgb[channel] = value
        model.apply(.baseColor(rgb: rgb))
    }

    private func commitEmissive(channel: Int, value: Float) {
        var rgb: [Float] = [emissive(0), emissive(1), emissive(2)]
        rgb[channel] = value
        model.apply(.emissiveColor(rgb: rgb))
    }
}
