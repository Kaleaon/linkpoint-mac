import AppKit
import CoreGraphics
import SwiftUI

// MARK: - Inventory shopping tools (mirror cycle 342, Android a60b1d1c)
//
// Swift mirror of the trunk's `InventoryShoppingToolsUi.kt`
// (blob `e9572564b1394f1b530199c857d08d0042772a71`, 609 lines,
// added by Android commit `a60b1d1c` "feat(viewer): add new UI
// layout packs and movement preferences", v2.0.0.106) — the
// Quick Unpacker for boxed items + shopping tools UI: the
// zoomable texture preview, the create/edit notecard dialog,
// and the unpack progress banner, plus the
// `InventoryActionLogic` delta from the same commit (texture
// tap opens the preview — see MacInventory.swift).
//
// Translated to macOS parameters (the trunk is phone Compose;
// this is a resizable desktop window):
// - Compose `AlertDialog` becomes a macOS sheet with a fixed
//   width; `defaultMinSize(minHeight: 48.dp)` touch targets
//   become ordinary macOS buttons (no 48pt floor on desktop).
// - Pinch/pan zoom becomes trackpad pinch
//   (`MagnificationGesture`) + drag pan, plus the same
//   1x / 2x / 4x preset buttons the trunk has.
// - `LocalClipboardManager` becomes `NSPasteboard`.
// - `MaterialTheme.colorScheme` becomes the system semantic
//   colours (`.primary` / `.secondary` / `.red`); the alpha
//   checkerboard keeps the trunk's two-tone rule.
// - The trunk's `UnpackProgressState` flow and the banner's
//   Working / Done / Error copy are transcribed verbatim —
//   the state enum lives on the adapter
//   (`MacInventorySessionAdapter.unpackProgress`) so the
//   banner is the engine's UI half when it lands.
//
// What is NOT live yet in this chunk (engines pending base
// surface — the shell never re-implements wire behaviour):
// - C342-B1 — the Quick Unpacker engine: base has no
//   rez-to-ground verb, no task-inventory fetch, and no
//   `MoveTaskInventory` sender (`copyTaskInventoryToFolder`
//   is new in the trunk's own `a60b1d1c` core half and is
//   not in linkpoint-base). The banner + state land here;
//   the "Unpack Box" menu row is DISABLED with this reason
//   (D83-5) until the base surface lands.
// - C342-B2 — the notecard editor's save path: base has no
//   `createNotecardAsync` / `saveNotecardText` (both new in
//   the trunk's `a60b1d1c` core half). The editor dialog +
//   model land here; Save stays disabled with this reason
//   until the base surface lands. The dialog never loses
//   typed text: it only closes via Cancel / Escape.
// - O185-2 (pre-existing) — the texture preview's fetch:
//   macOS has no texture fetcher yet (no GetTexture
//   capability client, no J2K decoder), so the preview
//   sheet opens and reports that reason with Retry, the
//   same open-and-report pattern as the notecard reader
//   (F83-B3). The RGBA8 -> CGImage conversion below is
//   pure and vector-tested, ready for the fetcher.
//
// Apple proof pending — no Xcode compile on this VM.

/// Create-or-edit mode for the notecard editor (trunk
/// `NotecardEditMode`). Folder ids are the shell's String
/// ids; the trunk's `UUID` is the same value.
public enum MacNotecardEditMode: Equatable {
    case create(folderId: String)
    case edit(item: MacInventoryItem, initialText: String)

    public var isCreate: Bool {
        if case .create = self { return true }
        return false
    }

    public var initialBody: String {
        switch self {
        case .create: return ""
        case .edit(_, let text): return text
        }
    }

    public var initialTitle: String {
        switch self {
        case .create: return "New Notecard"
        case .edit(let item, _): return item.name
        }
    }
}

/// Progress state for the Inventory boxed-object Quick
/// Unpacker flow (trunk `UnpackProgressState`, verbatim —
/// `Idle` / `Working(itemName, stepLabel)` /
/// `Done(itemName, summary)` / `Error(itemName, reason)`).
public enum MacUnpackProgressState: Equatable {
    case idle
    case working(itemName: String, stepLabel: String)
    case done(itemName: String, summary: String)
    /// Copy confirmation timed out; the temporary rezzed box
    /// is kept in-world so no-copy items are not lost
    /// (Android 117B `Unconfirmed`, cycle 463). `boxLocalId`
    /// is retained for manual cleanup via Delete Box.
    case unconfirmed(itemName: String, reason: String, boxLocalId: UInt32)
    case error(itemName: String, reason: String)
}

/// Converts a bottom-up RGBA8 `MacTextureData` mip level 0
/// into an upright `CGImage` (trunk
/// `textureDataToImageBitmap`, verbatim loop: `TextureData`
/// stores row 0 at the bottom — SL v = 0 — so rows flip for
/// display; nil when the level is missing or short).
/// Non-premultiplied RGBA (`CGImageAlphaInfo.last`) — the
/// trunk's `Bitmap.Config.ARGB_8888` copy is likewise not
/// premultiplied.
public func macTextureDataToCGImage(_ data: MacTextureData) -> CGImage? {
    let w = data.width
    let h = data.height
    guard w > 0, h > 0,
          let rgba = data.levels.first,
          rgba.count >= w * h * 4 else { return nil }
    var upright = Data(count: w * h * 4)
    for y in 0..<h {
        let srcRow = h - 1 - y
        let src = srcRow * w * 4
        let dst = y * w * 4
        upright[dst..<(dst + w * 4)] = rgba[src..<(src + w * 4)]
    }
    guard let provider = CGDataProvider(data: upright as CFData) else { return nil }
    var bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue)
    bitmapInfo.insert(.byteOrder32Big)
    return CGImage(
        width: w,
        height: h,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: w * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: bitmapInfo,
        provider: provider,
        decode: nil,
        shouldInterpolate: true,
        intent: .defaultIntent)
}

/// Copies text to the macOS clipboard (trunk
/// `LocalClipboardManager.setText`, translated).
public func macCopyToClipboard(_ text: String) {
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    pasteboard.setString(text, forType: .string)
}

// MARK: - Unpack progress banner

/// Compact progress/status banner at the top of the
/// Inventory tab while unpacking a boxed object (trunk
/// `InventoryUnpackStatusBanner`, verbatim copy: Working
/// shows the step label, Done the summary, Error the
/// reason; Idle renders nothing; dismiss only once the
/// flow is no longer Working).
public struct MacInventoryUnpackBanner: View {
    public let state: MacUnpackProgressState
    public let onDismiss: () -> Void
    /// Manual cleanup for an Unconfirmed box (Android 117B
    /// banner Delete Box button, cycle 463).
    public let onDeleteBox: ((UInt32) -> Void)?

    public init(state: MacUnpackProgressState, onDismiss: @escaping () -> Void,
                onDeleteBox: ((UInt32) -> Void)? = nil) {
        self.state = state
        self.onDismiss = onDismiss
        self.onDeleteBox = onDeleteBox
    }

    public var body: some View {
        switch state {
        case .idle:
            EmptyView()
        case .working(let itemName, let stepLabel):
            bannerRow(
                icon: AnyView(ProgressView().controlSize(.small)),
                title: "Unpacking \(itemName)",
                detail: stepLabel,
                tint: .secondary,
                showDismiss: false)
        case .done(let itemName, let summary):
            bannerRow(
                icon: AnyView(Image(systemName: "checkmark.circle.fill")),
                title: "Unpacked \(itemName)",
                detail: summary,
                tint: .primary,
                showDismiss: true)
        case .unconfirmed(_, let reason, let boxLocalId):
            bannerRow(
                icon: AnyView(Image(systemName: "exclamationmark.circle")),
                title: "Copy unconfirmed — box kept in-world",
                detail: reason,
                tint: .orange,
                showDismiss: true,
                deleteBoxLocalId: boxLocalId)
        case .error(let itemName, let reason):
            bannerRow(
                icon: AnyView(Image(systemName: "exclamationmark.triangle.fill")),
                title: "Could not unpack \(itemName)",
                detail: reason,
                tint: .red,
                showDismiss: true)
        }
    }

    private func bannerRow(icon: AnyView, title: String, detail: String, tint: Color, showDismiss: Bool, deleteBoxLocalId: UInt32? = nil) -> some View {
        HStack(alignment: .center, spacing: 10) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if let deleteBoxLocalId, let onDeleteBox {
                    Button("Delete Box") { onDeleteBox(deleteBoxLocalId) }
                        .help("Delete the temporary box kept in-world after the unconfirmed unpack.")
                        .accessibilityIdentifier("inventory_unpack_banner_delete_box")
                }
            }
            Spacer()
            if showDismiss {
                Button("Dismiss") { onDismiss() }
                    .help("Dismiss the unpack status.")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .accessibilityLiveRegion(.polite)
    }
}

// MARK: - Texture preview

/// Inline zoomable texture preview sheet for Inventory
/// texture items (`assetType == 0`, trunk
/// `InventoryTexturePreviewDialog`): 1x / 2x / 4x presets,
/// trackpad pinch + drag pan, transparency checkerboard
/// toggle, dimensions + alpha line, and UUID copy. The
/// image itself arrives via the adapter; while the
/// fetcher is pending (O185-2) the sheet shows the error
/// with Retry.
public struct MacInventoryTexturePreview: View {
    public let item: MacInventoryItem
    public let image: CGImage?
    public let width: Int
    public let height: Int
    public let hasAlpha: Bool
    public let isLoading: Bool
    public let error: String?
    public let onRetry: () -> Void
    public let onDismiss: () -> Void

    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var showCheckerboard: Bool = true
    @State private var copiedNotice: Bool = false

    public init(item: MacInventoryItem, image: CGImage?, width: Int, height: Int, hasAlpha: Bool, isLoading: Bool, error: String?, onRetry: @escaping () -> Void, onDismiss: @escaping () -> Void) {
        self.item = item
        self.image = image
        self.width = width
        self.height = height
        self.hasAlpha = hasAlpha
        self.isLoading = isLoading
        self.error = error
        self.onRetry = onRetry
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(item.name).font(.headline).lineLimit(2)
            ZStack {
                if showCheckerboard && image != nil {
                    Canvas { context, size in
                        let cell: CGFloat = 14
                        let cols = Int(size.width / cell) + 1
                        let rows = Int(size.height / cell) + 1
                        for r in 0..<rows {
                            for c in 0..<cols {
                                let rect = CGRect(x: CGFloat(c) * cell, y: CGFloat(r) * cell, width: cell, height: cell)
                                context.fill(Path(rect), with: .color((r + c) % 2 == 0 ? Color(nsColor: .controlBackgroundColor) : Color(nsColor: .separatorColor)))
                            }
                        }
                    }
                }
                if isLoading {
                    ProgressView("Decoding J2K texture…")
                        .frame(maxWidth: .infinity, minHeight: 260)
                } else if let error = error {
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                        Text(error)
                            .font(.callout)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 260)
                    .accessibilityLiveRegion(.polite)
                } else if let image = image {
                    Image(decorative: image, scale: 1.0)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .scaleEffect(zoom)
                        .offset(pan)
                        .gesture(
                            MagnificationGesture()
                                .onChanged { value in
                                    zoom = max(1, min(4, value))
                                    if zoom <= 1.01 { pan = .zero }
                                }
                                .simultaneously(with: DragGesture()
                                    .onChanged { value in
                                        guard zoom > 1.01 else { return }
                                        pan = CGSize(
                                            width: max(-360, min(360, value.translation.width)),
                                            height: max(-360, min(360, value.translation.height)))
                                    })
                        )
                        .accessibilityLabel("Preview of \(item.name)")
                }
            }
            .frame(maxWidth: .infinity, minHeight: 260)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .clipped()

            if image != nil {
                HStack(spacing: 6) {
                    ForEach([1.0, 2.0, 4.0], id: \.self) { preset in
                        Button("\(Int(preset))x") {
                            zoom = preset
                            if preset == 1 { pan = .zero }
                        }
                        .buttonStyle(.bordered)
                        .tint(abs(zoom - preset) < 0.25 ? .accentColor : nil)
                        .help("Zoom to \(Int(preset))x.")
                    }
                    Spacer()
                    Toggle("Alpha", isOn: $showCheckerboard)
                        .toggleStyle(.checkbox)
                        .help("Show the transparency checkerboard.")
                }
                Text("\(width) × \(height)px · \(hasAlpha ? "RGBA (alpha)" : "RGB opaque")")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if let assetId = item.assetId {
                HStack(spacing: 6) {
                    Text(assetId)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                    Button(copiedNotice ? "Copied" : "Copy UUID") {
                        macCopyToClipboard(assetId)
                        copiedNotice = true
                    }
                    .help("Copy the texture asset UUID.")
                }
            }

            HStack {
                if error != nil && !isLoading && item.assetId != nil {
                    Button("Retry") { onRetry() }
                        .help("Retry loading the texture preview.")
                }
                Spacer()
                Button("Close") { onDismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

// MARK: - Notecard editor

/// Create or edit an Inventory Notecard (trunk
/// `NotecardEditorDialog`): title field on Create, UTF-8
/// body editor, byte count + dirty line, Save / Cancel.
/// Save is disabled while `onSave` is nil — the save path
/// needs the base `createNotecardAsync` /
/// `saveNotecardText` surface (C342-B2); the reason is
/// shown in the dialog itself so the state is visible
/// before any typing. The trunk's `canSave` rule is kept:
/// Create needs a non-blank title, Edit saves any dirty
/// body; `isDirty` is Create, or body != initial body.
public struct MacInventoryNotecardEditor: View {
    public let mode: MacNotecardEditMode
    public let saveUnavailableReason: String?
    public let onSave: ((String, String) -> Void)?
    public let onDismiss: () -> Void

    @State private var title: String
    @State private var bodyText: String

    public init(mode: MacNotecardEditMode, saveUnavailableReason: String? = nil, onSave: ((String, String) -> Void)? = nil, onDismiss: @escaping () -> Void) {
        self.mode = mode
        self.saveUnavailableReason = saveUnavailableReason
        self.onSave = onSave
        self.onDismiss = onDismiss
        _title = State(initialValue: mode.initialTitle)
        _bodyText = State(initialValue: mode.initialBody)
    }

    private var isCreate: Bool { mode.isCreate }
    private var byteCount: Int { bodyText.utf8.count }
    private var isDirty: Bool { isCreate || bodyText != mode.initialBody }
    private var canSave: Bool {
        onSave != nil && (!isCreate || !title.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isCreate ? "New Notecard" : "Edit: \(mode.initialTitle)")
                .font(.headline)
                .lineLimit(2)
            if isCreate {
                TextField("Notecard title", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .help("The notecard's inventory name.")
            }
            TextEditor(text: $bodyText)
                .font(.body)
                .frame(minHeight: 140, maxHeight: 300)
                .border(Color(nsColor: .separatorColor), width: 1)
                .help("Notecard body (UTF-8).")
            HStack {
                Text("\(byteCount) bytes UTF-8")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if isDirty {
                    Text(isCreate ? "Ready to create" : "Unsaved changes")
                        .font(.caption)
                        .foregroundStyle(.accentColor)
                }
            }
            if let reason = saveUnavailableReason {
                Text(reason)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .accessibilityLiveRegion(.polite)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { onDismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isCreate ? "Create" : "Save") {
                    onSave?(title.trimmingCharacters(in: .whitespaces), bodyText)
                }
                .disabled(!canSave)
                .keyboardShortcut(.defaultAction)
                .help(saveUnavailableReason ?? (isCreate ? "Create the notecard." : "Save the notecard."))
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}
