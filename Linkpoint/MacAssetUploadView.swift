import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Local Asset Upload Studio (mirror cycle 120)
//
// SwiftUI mirror of the trunk's `MeshUploadDialog`
// (app/.../ui/MeshUploadDialog.kt) + the preview cards
// (app/.../ui/AssetUploadPreviewCards.kt) at Android
// trunk `6bb511b5` — the "Local Asset Upload Studio"
// window: kind chips, file pick, Collada -> glTF pipeline
// card, per-kind inspection cards, inventory details +
// permissions, the capability pill, the upload button,
// and the receipts card.
//
// macOS PARAMETERS (translation, never an Android copy):
// - Mouse + keyboard input, multi-window resizable
//   desktop UI: the wide layout (≥820 pt) is two panes
//   (1.15 / 0.85), max width 1160 pt vs 720 pt narrow —
//   the trunk's 820 dp / 1160 dp / 720 dp breakpoints,
//   in points.
// - File access is `NSOpenPanel` (the trunk's SAF
//   `CreateDocument` / photo picker have no macOS
//   equivalent): the file picker filters by the kind's
//   extensions; the image kind also offers a photo-style
//   picker (same panel, image types only). Save `.glb`
//   uses `NSSavePanel`.
// - Accessibility identifiers carry the trunk's testTags
//   (`upload_kind_<lowercase>`, `upload_pick_file_btn`,
//   …) so the vectors can pin the wiring by identifier.
// - The upload button is gated on readiness + the
//   capability + base availability (the adapter returns
//   `.unavailable` until base lands the verbs — F120-B1);
//   offline conversion + local `.glb` save stay available
//   with no session, exactly as the trunk's capability
//   pill promises.
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending): `UTType`
// filename-extension lookups (`.tga`, `.j2k`, `.anim`,
// `.bvh`, `.lsl` have no system UTType — they resolve
// via `UTType(filenameExtension:)` returning nil on some
// systems, so the picker falls back to an unfiltered
// panel for those kinds; confirm on the first build).

/// The studio's view model: file + kind + pipeline
/// stage + inspection + inventory details + receipts.
@MainActor
@Observable
public final class MacAssetUploadViewModel {
    // Mirror cycle 644 (@Observable batch 24, final): every
    // formerly published property is tracked, and
    // `initialFolderId` too (the metadata pane reads it —
    // as a plain var on the old conformance it never
    // invalidated that pane). The studio view owns the model
    // with @State and binds via explicit Binding(get:set:),
    // the shape its Copy/Transfer interlock already used.
    public var kind: MacUploadAssetKind = .mesh
    public var fileName: String?
    public var rawBytes: Data?
    public var stage: MacMeshConversionStage = .noFile
    public var inspection: MacAssetInspection?
    public var parseError: String?
    public var assetName: String = ""
    public var assetDescription: String = "Uploaded from Linkpoint"
    public var allowModify: Bool = true
    public var allowCopy: Bool = true
    public var allowTransfer: Bool = true
    public var useCurrentFolder: Bool = true
    public var convertToYUp: Bool = true
    public var applyUnitScale: Bool = true
    public var showGltfJson: Bool = false
    public var imagePreview: NSImage?
    public var receipts: [MacUploadedAssetReceipt] = []
    public var uploading: Bool = false
    public var statusMessage: String?
    public var errorMessage: String?

    /// The folder the studio opened with (the trunk's
    /// `initialFolderId` — nil when opened from the menu).
    public var initialFolderId: UUID?
    private let gltfCache: MacDiskCache?

    public init(initialFolderId: UUID? = nil, gltfCache: MacDiskCache? = nil) {
        self.initialFolderId = initialFolderId
        self.gltfCache = gltfCache
    }

    /// True when the current mesh inspection came from a
    /// Collada source (for the receipt's
    /// `convertedFromCollada` flag).
    private var inspectionIsCollada: Bool {
        if case let .mesh(isCollada, _, _, _, _, _) = inspection {
            return isCollada
        }
        return false
    }

    /// The computed next-owner mask from the three
    /// permission toggles (copy/transfer interlock: at
    /// least one is always on — the logic enforces it).
    public var nextOwnerMask: Int {
        MacAssetUploadLogic.nextOwnerPermissionsMask(
            modify: allowModify, copy: allowCopy, transfer: allowTransfer)
    }

    /// The upload cost label (trunk: `L$10` or `Free`).
    public var costLabel: String {
        kind.expectedUploadCostLinden > 0 ? "L$\(kind.expectedUploadCostLinden)" : "Free"
    }

    /// The submit button label, varying by mesh stage
    /// (trunk `MeshUploadDialog` `:705-722`, unchanged).
    public var submitLabel: String {
        switch kind {
        case .mesh:
            switch stage {
            case .colladaLoadedPendingConversion, .conversionFailed:
                return "Convert .dae to glTF Before Upload"
            case .convertingColladaToGltf:
                return "Converting…"
            default:
                return "Upload Converted Mesh to Grid (\(costLabel))"
            }
        default:
            return "Upload to Grid (\(costLabel))"
        }
    }

    /// True when the upload button is enabled (trunk
    /// `:722`: payload ready + not uploading + the grid
    /// capability is present).
    public func isUploadEnabled(hasUploadCap: Bool) -> Bool {
        MacAssetUploadLogic.isReadyForGridUpload(
            kind: kind, meshStage: stage, inspection: inspection,
            rawBytes: rawBytes, parseError: parseError)
            && !uploading && hasUploadCap
    }

    /// Switch kind: resets file / inspection / stage
    /// (trunk behaviour — switching kind resets).
    public func selectKind(_ newKind: MacUploadAssetKind) {
        guard newKind != kind else { return }
        kind = newKind
        resetFile()
    }

    public func resetFile() {
        // Equal-value suppression (cycle 644): resetting an
        // already-reset studio invalidates nothing.
        if fileName != nil { fileName = nil }
        if rawBytes != nil { rawBytes = nil }
        if stage != .noFile { stage = .noFile }
        if inspection != nil { inspection = nil }
        if parseError != nil { parseError = nil }
        if imagePreview != nil { imagePreview = nil }
        if statusMessage != nil { statusMessage = nil }
        if errorMessage != nil { errorMessage = nil }
    }

    /// Load a picked file: auto-detect the kind, derive
    /// the asset name (filename before the last `.`,
    /// capped at 63), and run the kind inspection.
    public func loadFile(url: URL) {
        guard let bytes = try? Data(contentsOf: url) else {
            parseError = "Could not read \(url.lastPathComponent)."
            return
        }
        loadBytes(bytes, fileName: url.lastPathComponent)
    }

    public func loadBytes(_ bytes: Data, fileName: String) {
        resetFile()
        self.fileName = fileName
        self.rawBytes = bytes
        kind = MacAssetUploadLogic.detectKind(fileName: fileName, bytes: bytes, fallback: kind)
        assetName = String(fileName.components(separatedBy: ".").dropLast().joined(separator: ".").prefix(63))
        assetDescription = "Uploaded from Linkpoint"
        switch kind {
        case .mesh:
            if MacAssetUploadLogic.isColladaSource(fileName: fileName, bytes: bytes) {
                stage = .colladaLoadedPendingConversion
            } else {
                do {
                    inspection = try MacAssetUploadLogic.prepareDirectGltfMesh(bytes: bytes, fileName: fileName)
                    stage = .directGltfReady
                } catch {
                    parseError = error.localizedDescription
                    stage = .conversionFailed
                }
            }
        case .image:
            if let image = NSImage(data: bytes) {
                imagePreview = downsampled(image, maxDimension: 512)
                let size = image.size
                inspection = MacAssetUploadLogic.inspectImage(
                    bytes: bytes, fileName: fileName,
                    widthPx: Int(size.width), heightPx: Int(size.height))
            } else {
                parseError = "Could not decode image \(fileName)."
            }
        case .animation:
            inspection = MacAssetUploadLogic.inspectAnimation(bytes: bytes, fileName: fileName)
        case .sound:
            inspection = MacAssetUploadLogic.inspectSound(bytes: bytes, fileName: fileName)
        case .material:
            do {
                inspection = try MacAssetUploadLogic.inspectMaterial(bytes: bytes)
            } catch {
                parseError = error.localizedDescription
            }
        case .text:
            inspection = MacAssetUploadLogic.inspectText(bytes: bytes, fileName: fileName)
        }
    }

    /// Run the Collada -> glTF conversion (trunk
    /// pipeline card's Convert / Re-convert button).
    public func convertCollada() {
        guard let bytes = rawBytes, let name = fileName else { return }
        stage = .convertingColladaToGltf
        errorMessage = nil
        do {
            let options = MacColladaToGltfOptions(convertToYUp: convertToYUp, applyUnitScale: applyUnitScale)
            inspection = try MacAssetUploadLogic.convertColladaToGltfAndPrepareMesh(
                daeBytes: bytes, fileName: name, options: options, gltfCache: gltfCache)
            stage = .gltfReady
            if case let .mesh(_, _, _, _, _, diagnostics) = inspection, !diagnostics.isHealthy {
                statusMessage = diagnostics.summaryMessage
            }
        } catch {
            parseError = error.localizedDescription
            stage = .conversionFailed
        }
    }

    /// Save the converted `.glb` via `NSSavePanel`
    /// (trunk: SAF `CreateDocument("model/gltf-binary")`).
    public func saveGlb() {
        guard case let .mesh(_, _, _, glbBytes, _, _) = inspection,
              let glb = glbBytes else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(assetName.isEmpty ? "model" : assetName).glb"
        panel.allowedContentTypes = [UTType(filenameExtension: "glb")].compactMap { $0 }
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            try? glb.write(to: url)
        }
    }

    /// Upload the prepared asset through the adapter.
    /// On success a receipt is recorded (capped at 10,
    /// newest first).
    public func upload(adapter: MacAssetUploadSessionAdapter) async {
        guard let bytes = rawBytes else { return }
        uploading = true
        errorMessage = nil
        defer { uploading = false }
        let targetFolderId = useCurrentFolder ? initialFolderId : nil
        let name = assetName.isEmpty ? (fileName ?? "Asset") : assetName
        let result: MacAssetUploadResult
        switch kind {
        case .mesh:
            guard case let .mesh(_, _, _, _, llMeshBytes, _) = inspection else { return }
            result = await adapter.uploadMeshModel(
                name: name, llMeshBytes: llMeshBytes, description: assetDescription,
                targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
        case .image:
            result = await adapter.uploadTexture(
                name: name, imageBytes: bytes, description: assetDescription,
                targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
        case .animation:
            result = await adapter.uploadAnimationAsset(
                name: name, animationBytes: bytes, description: assetDescription,
                targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
        case .sound:
            result = await adapter.uploadSoundAsset(
                name: name, soundBytes: bytes, description: assetDescription,
                targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
        case .material:
            result = await adapter.uploadMaterialAsset(
                name: name, materialBytes: bytes, description: assetDescription,
                targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
        case .text:
            if case let .text(isLsl, _, _, _, _) = inspection, isLsl {
                result = await adapter.uploadScriptAsset(
                    name: name, scriptBytes: bytes, description: assetDescription,
                    targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
            } else {
                result = await adapter.uploadNotecardAsset(
                    name: name, notecardBytes: bytes, description: assetDescription,
                    targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
            }
        }
        switch result {
        case .sent(let assetId):
            let receipt = MacUploadedAssetReceipt(
                kind: kind, name: name, assetId: assetId,
                convertedFromCollada: kind == .mesh && inspectionIsCollada)
            receipts.insert(receipt, at: 0)
            if receipts.count > 10 { receipts.removeLast(receipts.count - 10) }
            statusMessage = "Uploaded \(name) — \(assetId.uuidString)"
        case .refused(let reason):
            errorMessage = reason
        case .noSession:
            errorMessage = "No session — log in to upload to the grid."
        case .unavailable(let reason):
            errorMessage = reason
        }
    }

    /// Downsample an image preview to at most 512 px on
    /// its long edge (trunk: image preview downsampled
    /// to ≤512 px).
    private func downsampled(_ image: NSImage, maxDimension: CGFloat) -> NSImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        let target = NSSize(width: size.width * scale, height: size.height * scale)
        let result = NSImage(size: target)
        result.lockFocus()
        image.draw(in: NSRect(origin: .zero, size: target))
        result.unlockFocus()
        return result
    }
}

/// The Local Asset Upload Studio window (trunk
/// `MeshUploadDialog`, translated to macOS parameters).
public struct MacAssetUploadView: View {
    @State private var model: MacAssetUploadViewModel
    private var adapter: MacAssetUploadSessionAdapter

    public init(model: MacAssetUploadViewModel, adapter: MacAssetUploadSessionAdapter) {
        _model = State(initialValue: model)
        self.adapter = adapter
    }

    public var body: some View {
        GeometryReader { proxy in
            ScrollView {
                if proxy.size.width >= 820 {
                    HStack(alignment: .top, spacing: 16) {
                        selectionPane
                            .frame(maxWidth: .infinity)
                        metadataPane
                            .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: 1160)
                    .padding()
                } else {
                    VStack(alignment: .leading, spacing: 16) {
                        selectionPane
                        metadataPane
                    }
                    .frame(maxWidth: 720)
                    .padding()
                }
            }
        }
        .accessibilityIdentifier("asset_upload_screen")
        .navigationTitle("Local Asset Upload Studio")
    }

    // MARK: - Selection pane (sections 1–2 + pipeline + inspection)

    private var selectionPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Meshes (.dae → glTF 2.0), Images, Animations, Sounds, Materials & Scripts")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("1. Select Asset Category")
                .font(.headline)
            kindChips
            Text("2. Choose Local File")
                .font(.headline)
            filePickers
            if let parseError = model.parseError {
                Text(parseError)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("upload_parse_error")
            }
            if model.kind == .mesh {
                colladaPipelineCard
            }
            if let inspection = model.inspection {
                inspectionCard(inspection)
            }
        }
    }

    private var kindChips: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(MacUploadAssetKind.allCases, id: \.self) { kind in
                Button(kind.shortLabel) {
                    model.selectKind(kind)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(model.kind == kind ? .accentColor : nil)
                .accessibilityIdentifier("upload_kind_\(kind.rawValue)")
                .help("\(kind.title) — \(kind.extensionsLabel). \(kind.hint)")
            }
        }
    }

    private var filePickers: some View {
        HStack(spacing: 8) {
            if model.kind == .image {
                Button("Photo Picker") { pickFile(imageOnly: true) }
                    .accessibilityIdentifier("upload_pick_photo_btn")
            }
            Button(model.kind == .image ? "Files (.tga/.j2k)" : "Choose File") {
                pickFile(imageOnly: false)
            }
            .accessibilityIdentifier("upload_pick_file_btn")
            if let fileName = model.fileName {
                Text(fileName).lineLimit(1).truncationMode(.middle)
            }
        }
    }

    private func pickFile(imageOnly: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = allowedTypes(imageOnly: imageOnly)
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            model.loadFile(url: url)
        }
    }

    private func allowedTypes(imageOnly: Bool) -> [UTType] {
        let extensions: [String]
        switch model.kind {
        case .mesh:
            extensions = imageOnly ? [] : ["dae", "glb", "gltf"]
        case .image:
            extensions = imageOnly ? ["png", "jpg", "jpeg", "webp"] : ["png", "jpg", "jpeg", "webp", "tga", "j2k", "jp2", "bmp"]
        case .animation:
            extensions = ["anim", "bvh"]
        case .sound:
            extensions = ["wav", "ogg"]
        case .material:
            extensions = ["gltf", "json"]
        case .text:
            extensions = ["txt", "lsl"]
        }
        let types = extensions.compactMap { UTType(filenameExtension: $0) }
        // Unknown extensions (`.tga`, `.anim`, `.lsl`…)
        // return nil from the system table — an empty
        // list means "no filter", which is the trunk's
        // `*/*` fallback for those kinds.
        return types
    }

    // MARK: - Pipeline card (trunk ColladaToGltfPipelineCard)

    private var colladaPipelineCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Text("Collada → glTF 2.0 Pipeline")
                    .font(.headline)
                stepPills
                HStack(spacing: 8) {
                    Toggle("Convert to Y-Up", isOn: Binding(
                        get: { model.convertToYUp },
                        set: { model.convertToYUp = $0 }))
                        .accessibilityIdentifier("collada_convert_yup_switch")
                    Toggle("Apply unit scale", isOn: Binding(
                        get: { model.applyUnitScale },
                        set: { model.applyUnitScale = $0 }))
                        .accessibilityIdentifier("collada_unit_scale_switch")
                }
                HStack(spacing: 8) {
                    Button(model.stage == .gltfReady ? "Re-convert" : "Convert") {
                        model.convertCollada()
                    }
                    .disabled(model.stage != .colladaLoadedPendingConversion
                        && model.stage != .gltfReady && model.stage != .conversionFailed)
                    .accessibilityIdentifier(
                        model.stage == .gltfReady ? "collada_reconvert_btn" : "collada_convert_now_btn")
                    Button("Save .glb") { model.saveGlb() }
                        .disabled(model.stage != .gltfReady)
                        .accessibilityIdentifier("collada_save_glb_btn")
                    if model.stage == .convertingColladaToGltf {
                        ProgressView()
                            .accessibilityIdentifier("collada_conversion_progress")
                    }
                }
                if case let .mesh(_, conversion, parsed, _, llMesh, diagnostics) = model.inspection {
                    Text("Source Axis: \(conversion?.sourceUpAxis ?? "—") · Unit: \(conversion.map { String(format: "%.3g", $0.unitMeterScale) } ?? "—")")
                    Text("glTF Binary: \(model.stage == .gltfReady ? "ready" : "pending") · Geometry: \(parsed.totalTriangles) faces / \(parsed.totalVertices) verts · Grid LLMesh payload: \(MacAssetUploadLogic.formatByteSize(llMesh.count))")
                    if !diagnostics.isHealthy {
                        Text(diagnostics.summaryMessage)
                            .foregroundStyle(.orange)
                            .accessibilityIdentifier("upload_mesh_diagnostics_banner")
                    }
                    if let json = conversion?.gltfJson {
                        Button(model.showGltfJson ? "Hide glTF JSON" : "Show glTF JSON") {
                            model.showGltfJson.toggle()
                        }
                        .accessibilityIdentifier("collada_toggle_gltf_json_btn")
                        if model.showGltfJson {
                            Text(json)
                                .font(.system(size: 10, design: .monospaced))
                                .frame(maxHeight: 180)
                                .accessibilityIdentifier("collada_gltf_json_preview")
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("collada_gltf_pipeline_card")
    }

    private var stepPills: some View {
        HStack(spacing: 6) {
            stepPill("1 Collada .dae / glTF Source", active: model.stage != .noFile)
            stepPill("2 glTF 2.0 .glb", active: model.stage == .gltfReady || model.stage == .directGltfReady)
            stepPill("3 Grid LLMesh", active: model.stage == .gltfReady || model.stage == .directGltfReady)
            Spacer()
            Text(stageBadgeLabel)
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(stageBadgeColor.opacity(0.2)))
        }
    }

    private func stepPill(_ label: String, active: Bool) -> some View {
        Text(label)
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(active ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.15)))
    }

    private var stageBadgeLabel: String {
        switch model.stage {
        case .noFile: return "Idle"
        case .colladaLoadedPendingConversion: return "Needs glTF Convert"
        case .convertingColladaToGltf: return "Converting…"
        case .gltfReady: return "glTF 2.0 Ready"
        case .directGltfReady: return "glTF Ready"
        case .conversionFailed: return "Error"
        }
    }

    private var stageBadgeColor: Color {
        switch model.stage {
        case .gltfReady, .directGltfReady: return .green
        case .conversionFailed: return .red
        case .convertingColladaToGltf: return .accentColor
        default: return .secondary
        }
    }

    // MARK: - Inspection card (trunk NonMeshAssetInspectionCard)

    private func inspectionCard(_ inspection: MacAssetInspection) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                switch inspection {
                case let .mesh(_, _, parsed, _, _, diagnostics):
                    Text("Mesh: \(parsed.totalVertices) verts · \(parsed.totalTriangles) tris")
                    if !diagnostics.isHealthy {
                        Text(diagnostics.summaryMessage).foregroundStyle(.orange)
                    }
                case let .image(format, width, height, size, isPot):
                    if let preview = model.imagePreview {
                        Image(nsImage: preview)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxHeight: 160)
                    }
                    Text("\(format) · \(width)×\(height) · \(MacAssetUploadLogic.formatByteSize(size))")
                    if !isPot {
                        Text("Not power-of-two — power-of-two dimensions work best in-world.")
                            .foregroundStyle(.orange)
                    }
                case let .animation(format, joints, frames, duration, priority, warning, size):
                    Text("\(format) · \(MacAssetUploadLogic.formatByteSize(size))")
                    if let joints { Text("Joints: \(joints)") }
                    if let frames { Text("Frames: \(frames)") }
                    if let duration { Text("Duration: \(MacAssetUploadLogic.formatDuration(duration))") }
                    if let priority { Text("Priority: \(priority)") }
                    if let warning { Text(warning).foregroundStyle(.orange) }
                case let .sound(format, channels, sampleRate, bits, duration, warning, size):
                    Text("\(format) · \(MacAssetUploadLogic.formatByteSize(size))")
                    if let channels { Text("Channels: \(channels)") }
                    if let sampleRate { Text("Sample rate: \(sampleRate) Hz") }
                    if let bits { Text("Bits: \(bits)") }
                    if let duration { Text("Duration: \(MacAssetUploadLogic.formatDuration(duration))") }
                    if let warning { Text(warning).foregroundStyle(.orange) }
                case let .material(parsed, size):
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color(
                                red: Double(parsed.baseColor[0]),
                                green: Double(parsed.baseColor[1]),
                                blue: Double(parsed.baseColor[2])))
                            .frame(width: 24, height: 24)
                        Text("Metallic \(String(format: "%.2f", parsed.metallicFactor)) · Roughness \(String(format: "%.2f", parsed.roughnessFactor)) · \(parsed.alphaMode == .opaque ? "Opaque" : parsed.alphaMode == .mask ? "Mask" : "Blend")")
                    }
                    Text("Material · \(MacAssetUploadLogic.formatByteSize(size))")
                case let .text(isLsl, lines, chars, snippet, size):
                    Text("\(isLsl ? "LSL Script" : "Notecard") · \(lines) lines · \(chars) chars · \(MacAssetUploadLogic.formatByteSize(size))")
                    Text(snippet)
                        .font(.system(size: 11, design: .monospaced))
                        .lineLimit(6)
                }
            }
        }
        .accessibilityIdentifier("asset_inspection_card")
    }

    // MARK: - Metadata pane (section 3 + upload + receipts)

    private var metadataPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("3. Inventory Details & Permissions")
                .font(.headline)
            capabilityPill
            if model.initialFolderId != nil {
                HStack(spacing: 8) {
                    Button("Current Folder") { model.useCurrentFolder = true }
                        .buttonStyle(.bordered)
                        .tint(model.useCurrentFolder ? .accentColor : nil)
                        .accessibilityIdentifier("upload_folder_current")
                    Button("Default") { model.useCurrentFolder = false }
                        .buttonStyle(.bordered)
                        .tint(!model.useCurrentFolder ? .accentColor : nil)
                        .accessibilityIdentifier("upload_folder_default")
                }
            }
            TextField("Inventory Item Name", text: Binding(
                get: { model.assetName },
                set: { model.assetName = $0 }))
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("upload_name_input")
            TextField("Description", text: Binding(
                get: { model.assetDescription },
                set: { model.assetDescription = $0 }))
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("upload_desc_input")
            Toggle("Modify", isOn: Binding(
                get: { model.allowModify },
                set: { model.allowModify = $0 }))
                .accessibilityIdentifier("upload_perm_modify")
            Toggle("Copy", isOn: Binding(
                get: { model.allowCopy },
                set: { newValue in
                    model.allowCopy = newValue
                    // Copy/transfer interlock: at least one
                    // stays on (the logic falls back to
                    // Transfer; the toggle mirrors it).
                    if !newValue && !model.allowTransfer { model.allowTransfer = true }
                }))
                .accessibilityIdentifier("upload_perm_copy")
            Toggle("Transfer", isOn: Binding(
                get: { model.allowTransfer },
                set: { newValue in
                    model.allowTransfer = newValue
                    if !newValue && !model.allowCopy { model.allowCopy = true }
                }))
                .accessibilityIdentifier("upload_perm_transfer")
            Text(model.kind.hint)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let status = model.statusMessage {
                Text(status)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("upload_status_notice")
            }
            if let error = model.errorMessage {
                Text(error)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("upload_error_text")
            }
            Button(model.submitLabel) {
                Task { await model.upload(adapter: adapter) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(!model.isUploadEnabled(hasUploadCap: adapter.hasUploadCapability))
            .accessibilityIdentifier("upload_submit_btn")
            if !model.receipts.isEmpty {
                receiptsCard
            }
        }
    }

    private var capabilityPill: some View {
        GroupBox {
            HStack(spacing: 8) {
                Image(systemName: adapter.hasUploadCapability ? "checkmark.circle.fill" : "cloud.slash")
                    .foregroundStyle(adapter.hasUploadCapability ? .green : .secondary)
                Text(capabilityText)
                    .font(.callout)
            }
        }
        .accessibilityIdentifier("upload_grid_capability_pill")
    }

    private var capabilityText: String {
        switch adapter.capabilityState {
        case .gridReady(let targetFolderName):
            return "Grid Ready · NewFileAgentInventory active · Target: \(targetFolderName)"
        case .regionLacksCapability:
            return "Connected region does not advertise NewFileAgentInventory."
        case .notConnected:
            return "Not connected to a grid — you can still convert .dae → glTF 2.0 and save .glb locally."
        }
    }

    private var receiptsCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                Text("Uploaded to Inventory (\(model.receipts.count))")
                    .font(.headline)
                ForEach(model.receipts) { receipt in
                    HStack {
                        Text("\(receipt.kind.shortLabel): \(receipt.name)")
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button("Copy UUID") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(receipt.assetId.uuidString, forType: .string)
                        }
                        .accessibilityIdentifier("upload_copy_uuid_\(receipt.assetId.uuidString.lowercased())")
                    }
                }
            }
        }
        .accessibilityIdentifier("upload_receipts_card")
    }
}
