import SwiftUI

// MARK: - Script dialog sheet (mirror cycle 37)
//
// The oldest unanswered script dialog (llDialog), or text box
// (llTextBox) when the dialog asks for typed text — as a SHEET
// attached to the session window, in macOS parameters. One at
// a time, in arrival order; answering or ignoring it shows
// the next. Ignoring sends nothing — the script's listen
// simply times out (the viewer's ignore path).
//
// Translation of the trunk's `ScriptDialogCard`
// (`InfoScreens.kt`, Android `da6e1b062`): object name,
// owner, message, wire-order button grid, text field +
// Submit for text boxes, Ignore dismisses silently. The
// macOS differences are the parameters, not the behaviour:
// a desktop sheet instead of a phone AlertDialog; buttons in
// a wrapping grid the user can Tab through instead of three
// to a row; keyboard-first — Return submits a text-box
// answer, Escape dismisses — with mouse clicks as the
// fallback. The sheet never opens on its own: it is driven
// by the adapter's `current`, which is nil until the session
// cycle attaches a live `ViewerSession` and the grid sends a
// dialog the base does not auto-answer.
//
// Text-box answers are BLOCKED on the missing base entry
// point (O-SCR-1): the field is shown with a live byte
// count (the 254-byte cap is measured in UTF-8 bytes, so
// multi-byte characters count as their bytes), Submit is
// disabled with the reason inline, and the dialog can still
// be dismissed. The field is editable so the UX is complete
// except the wire call — nothing here pretends a reply was
// sent.

/// The script-dialog sheet, bound to the session's dialog
/// adapter. Presents whenever the adapter has a current
/// dialog; dismissing the sheet (swipe / Escape) ignores
/// the dialog, exactly like the Ignore button.
struct ScriptDialogSheetView: View {
    @ObservedObject var adapter: MacScriptDialogAdapter
    @State private var text: String = ""
    @State private var notice: String?

    var body: some View {
        if let dialog = adapter.current {
            VStack(alignment: .leading, spacing: 12) {
                Text(dialog.objectName.isEmpty ? "Script dialog" : dialog.objectName)
                    .font(.title3)
                if let ownerId = dialog.ownerId {
                    Text("Owner: \(ownerId)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                if !dialog.message.isEmpty {
                    Text(dialog.message)
                        .textSelection(.enabled)
                }
                if dialog.isTextBox {
                    TextField("Your reply", text: $text)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { submitText(dialog) }
                    HStack {
                        Text("\(macScriptDialogReplyByteCount(text)) / \(MacScriptDialog.maxReplyBytes) bytes")
                            .font(.callout)
                            .foregroundStyle(macScriptDialogReplyIsSendable(text) ? .secondary : .red)
                        Spacer()
                        Button("Submit") { submitText(dialog) }
                            .keyboardShortcut(.defaultAction)
                            .disabled(!macScriptDialogReplyIsSendable(text))
                            .help("Send the typed text as the label of the text-box button")
                    }
                    if let overLimit = MacPublishGate600
                        .overLimitMessage(
                            byteCount:
                                macScriptDialogReplyByteCount(text),
                            maxBytes: MacScriptDialog.maxReplyBytes) {
                        Text(overLimit)
                            .font(.callout)
                            .foregroundStyle(.red)
                            .accessibilityLabel(overLimit)
                    }
                    Text("Text replies need the base text-reply entry point — button answers work; this dialog can be dismissed for now. (O-SCR-1)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    // Buttons in wire order, wrapping like the
                    // official viewer's grid — Tab moves between
                    // them, Return is not bound (no default
                    // button: a dialog answer is a choice, not
                    // an Enter key).
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], spacing: 8) {
                        ForEach(Array(dialog.visibleButtons.enumerated()), id: \.offset) { index, label in
                            Button(label.isEmpty ? "—" : label) {
                                _ = adapter.answerDialog(dialog, buttonIndex: index)
                            }
                            .lineLimit(2)
                        }
                    }
                }
                if let notice = notice {
                    Text(notice)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Spacer()
                    Button("Ignore") {
                        adapter.dismissDialog(dialog)
                    }
                    .keyboardShortcut(.cancelAction)
                    .help("Close without answering — nothing is sent")
                }
                // Cycle 470: unified-queue counter ("1 OF N",
                // shown only past one queued moment).
                if let counter = MacSystemDialog470.queueCounterLabel(
                    queueSize: adapter.queuedCount) {
                    Text(counter)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(
                            "Dialog 1 of \(adapter.queuedCount) waiting")
                }
            }
            .padding(20)
            .frame(minWidth: 360)
            .task(id: dialog.id) {
                text = ""
                notice = nil
            }
        }
    }

    private func submitText(_ dialog: MacScriptDialog) {
        switch adapter.answerDialogText(dialog, text: text) {
        case .sent:
            notice = nil
        case .dismissed:
            notice = nil
        case .refused(let reason):
            notice = reason
        case .blockedOnBase(let reason):
            notice = reason
        }
    }
}

// MARK: - CSUB segmented sub-view bar (mirror cycle 470)
//
// macOS translation of Android ThemedSegmentedSubViewBar:
// a native segmented Picker (arrow keys move, mouse clicks)
// bound to the shared CSUB registry selection, instead of
// 17 phone layout-pack shapes. Hidden on LCARS, where the
// spine renders indented sub-segments (policy-pinned);
// scrolls horizontally past three entries. Host screens
// bind `selectedId` to MacSubViewRegistry470 state.
struct MacSubViewSegmentedBar: View {
    var entries: [MacSubViewEntry470]
    @Binding var selectedId: String
    var isLcars: Bool = false
    var hideOnLcars: Bool = true

    var body: some View {
        if MacSystemDialog470.subViewBarVisible(
            entryCount: entries.count, isLcars: isLcars,
            hideOnLcars: hideOnLcars) {
            let picker = Picker("", selection: $selectedId) {
                ForEach(entries, id: \.id) { entry in
                    Text(entry.label).tag(entry.id)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("themed_segmented_subview_bar")
            if MacSystemDialog470.subViewBarScrollable(
                entryCount: entries.count) {
                ScrollView(.horizontal, showsIndicators: false) { picker }
            } else {
                picker
            }
        }
    }
}
