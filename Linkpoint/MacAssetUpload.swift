import Foundation

// MARK: - Asset upload logic (mirror cycle 120)
//
// Swift mirror of the trunk's `AssetUploadLogic`
// (app/.../ui/AssetUploadLogic.kt at Android trunk
// `6bb511b5`): the pure, testable rules for local asset
// type detection, Collada -> glTF 2.0 preparation,
// pre-flight header inspection, SL permission bitmasks,
// and upload readiness gating. No UI, no session — the
// view (`MacAssetUploadView`) and the session adapter
// (`MacAssetUploadSessionAdapter`) call into this file.
//
// DIVERGENCES (recorded, not resolved — D-UPL-* in
// `docs/ASSET-UPLOAD-MACOS.md`):
// - D-UPL-11 the IMAGE hint names the macOS file picker
//   (`NSOpenPanel`), not the Android Photo Picker — the
//   trunk's hint text is Android-specific and is NOT
//   copied verbatim.
// - `inspectImage` takes decoded width/height as
//   parameters, exactly as the trunk does (its caller
//   decodes the image): on macOS the view supplies them
//   from `NSImage`.
// - `inspectMaterial` parses through
//   `MacParsedGltfMaterial.parseGltf` (the trunk's
//   `GltfMaterial.parseGltf` — the first material of the
//   document; `LitMaterial.swift` mirrors the material
//   fields but carries no parser, so the parser lives
//   here, next to its only caller).
// - `formatByteSize` / `formatDuration` use the
//   `en_US_POSIX` locale explicitly: the trunk's
//   `String.format` uses the device default locale, and a
//   macOS user in a comma-decimal locale must still see
//   `1.5 KB`, not `1,5 KB`.

/// Categories supported by the Local Asset Upload Studio
/// (trunk `UploadAssetKind`, labels unchanged except the
/// IMAGE hint — see D-UPL-11).
public enum MacUploadAssetKind: String, CaseIterable, Equatable {
    case mesh
    case image
    case animation
    case sound
    case material
    case text

    public var shortLabel: String {
        switch self {
        case .mesh: return "3D Mesh"
        case .image: return "Image"
        case .animation: return "Animation"
        case .sound: return "Sound"
        case .material: return "Material"
        case .text: return "Notecard / LSL"
        }
    }

    public var title: String {
        switch self {
        case .mesh: return "3D Mesh (.dae → glTF 2.0 / .glb)"
        case .image: return "Texture / Image"
        case .animation: return "Avatar Animation"
        case .sound: return "Audio Clip"
        case .material: return "PBR Material (glTF)"
        case .text: return "Notecard or LSL Script"
        }
    }

    public var extensionsLabel: String {
        switch self {
        case .mesh: return ".dae, .glb, .gltf"
        case .image: return ".png, .jpg, .webp, .tga, .j2k"
        case .animation: return ".anim, .bvh"
        case .sound: return ".wav, .ogg"
        case .material: return ".gltf, .json"
        case .text: return ".txt, .lsl"
        }
    }

    public var hint: String {
        switch self {
        case .mesh:
            return "Collada (.dae) models are automatically converted to spec-compliant glTF 2.0 (.glb) and validated before uploading to the grid."
        case .image:
            return "Select via the macOS file picker. Power-of-two dimensions (e.g. 512×512, 1024×1024) work best in-world."
        case .animation:
            return "Second Life binary .anim or Biovision Hierarchy (.bvh) motion capture files for avatar playback."
        case .sound:
            return "Uncompressed 16-bit PCM .wav or .ogg clips (44.1 kHz, up to 30 seconds on Second Life / OpenSim)."
        case .material:
            return "glTF 2.0 PBR Metallic-Roughness material JSON asset (AT_MATERIAL = 57) for prims and meshes."
        case .text:
            return "Plain UTF-8 text uploaded as a Notecard (.txt) or Linden Scripting Language source (.lsl)."
        }
    }

    public var expectedUploadCostLinden: Int {
        switch self {
        case .mesh, .image, .animation, .sound: return 10
        case .material, .text: return 0
        }
    }

    /// The inventory `typeDefault` of the kind's default
    /// folder (trunk `defaultFolderType`, unchanged).
    public var defaultFolderType: Int {
        switch self {
        case .mesh: return 49
        case .image: return 0
        case .animation: return 20
        case .sound: return 1
        case .material: return 57
        case .text: return 7
        }
    }

    public var defaultFolderLabel: String {
        switch self {
        case .mesh: return "Objects / Meshes"
        case .image: return "Textures"
        case .animation: return "Animations"
        case .sound: return "Sounds"
        case .material: return "Materials"
        case .text: return "Notecards / Scripts"
        }
    }
}

/// Explicit stages of the Collada (.dae) -> glTF 2.0 ->
/// Grid Upload pipeline (trunk `MeshConversionStage`,
/// unchanged).
public enum MacMeshConversionStage: Equatable {
    case noFile
    case colladaLoadedPendingConversion
    case convertingColladaToGltf
    case gltfReady
    case directGltfReady
    case conversionFailed
}

/// One parsed glTF 2.0 PBR material (trunk
/// `GltfMaterial`, reduced to the fields
/// `inspectMaterial` needs; the full material model
/// lives in `LitMaterial.swift`).
public struct MacParsedGltfMaterial: Equatable {
    public var baseColor: [Float]
    public var metallicFactor: Float
    public var roughnessFactor: Float
    public var emissive: [Float]
    public var alphaMode: MacAlphaMode
    public var alphaCutoff: Float
    public var doubleSided: Bool
    public var textures: [MacGltfTextureSlot: UUID]
    public var transforms: [MacGltfTextureSlot: MacUVTransform]

    /// Parse the first material of a glTF 2.0 JSON
    /// document (trunk `GltfMaterial.parseGltf`,
    /// unchanged): the `materials` array is required and
    /// non-empty; texture slots resolve `images[].uri` as
    /// UUIDs; `KHR_texture_transform` is honoured;
    /// metallic / roughness default to 1.0, alphaCutoff to
    /// 0.5, base color to opaque white.
    public static func parseGltf(_ json: String) throws -> MacParsedGltfMaterial {
        guard let data = json.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw MacAssetUploadError.message("Not a valid glTF 2.0 PBR material JSON document.")
        }
        guard let materials = root["materials"] as? [[String: Any]], !materials.isEmpty else {
            throw MacAssetUploadError.message("glTF JSON has no materials array")
        }
        let mat = materials[0]
        let textures = root["textures"] as? [[String: Any]]
        let images = root["images"] as? [[String: Any]]

        func textureSlot(_ slot: MacGltfTextureSlot, _ info: [String: Any]?) -> (UUID?, MacUVTransform) {
            guard let info, let index = info["index"] as? Int else {
                return (nil, MacUVTransform())
            }
            var id: UUID?
            if let source = textures?[safe: index]?["source"] as? Int,
               let uri = images?[safe: source]?["uri"] as? String {
                id = UUID(uuidString: uri)
            }
            var transform = MacUVTransform()
            if let ext = (info["extensions"] as? [String: Any])?["KHR_texture_transform"] as? [String: Any] {
                let offset = ext["offset"] as? [Double]
                let scale = ext["scale"] as? [Double]
                transform = MacUVTransform(
                    offsetU: Float(offset?[safe: 0] ?? 0),
                    offsetV: Float(offset?[safe: 1] ?? 0),
                    scaleU: Float(scale?[safe: 0] ?? 1),
                    scaleV: Float(scale?[safe: 1] ?? 1),
                    rotation: Float((ext["rotation"] as? Double) ?? 0))
            }
            return (id, transform)
        }

        let pbr = (mat["pbrMetallicRoughness"] as? [String: Any]) ?? [:]
        let (baseTex, baseXform) = textureSlot(.baseColor, pbr["baseColorTexture"] as? [String: Any])
        let (mrTex, mrXform) = textureSlot(.metallicRoughness, pbr["metallicRoughnessTexture"] as? [String: Any])
        let (normalTex, normalXform) = textureSlot(.normal, mat["normalTexture"] as? [String: Any])
        let (emissiveTex, emissiveXform) = textureSlot(.emissive, mat["emissiveTexture"] as? [String: Any])

        func floatArray(_ value: Any?, count: Int, fallback: [Float]) -> [Float] {
            guard let arr = value as? [Double], arr.count >= count else { return fallback }
            return Array(arr.prefix(count)).map { Float($0) }
        }
        func clampedFloat(_ value: Any?, fallback: Float) -> Float {
            guard let v = value as? Double else { return fallback }
            return min(max(Float(v), 0), 1)
        }

        var textureMap: [MacGltfTextureSlot: UUID] = [:]
        if let baseTex { textureMap[.baseColor] = baseTex }
        if let normalTex { textureMap[.normal] = normalTex }
        if let mrTex { textureMap[.metallicRoughness] = mrTex }
        if let emissiveTex { textureMap[.emissive] = emissiveTex }

        let alphaMode: MacAlphaMode
        switch mat["alphaMode"] as? String {
        case "MASK": alphaMode = .mask
        case "BLEND": alphaMode = .blend
        default: alphaMode = .opaque
        }

        return MacParsedGltfMaterial(
            baseColor: floatArray(pbr["baseColorFactor"], count: 4, fallback: [1, 1, 1, 1]),
            metallicFactor: clampedFloat(pbr["metallicFactor"], fallback: 1),
            roughnessFactor: clampedFloat(pbr["roughnessFactor"], fallback: 1),
            emissive: floatArray(mat["emissiveFactor"], count: 3, fallback: [0, 0, 0]),
            alphaMode: alphaMode,
            alphaCutoff: clampedFloat(mat["alphaCutoff"], fallback: 0.5),
            doubleSided: (mat["doubleSided"] as? Bool) ?? false,
            textures: textureMap,
            transforms: [
                .baseColor: baseXform,
                .normal: normalXform,
                .metallicRoughness: mrXform,
                .emissive: emissiveXform,
            ])
    }
}

/// PBR texture slots (trunk `TextureSlot`, reduced to
/// the four slots `parseGltf` resolves).
public enum MacGltfTextureSlot: Equatable, Hashable {
    case baseColor
    case normal
    case metallicRoughness
    case emissive
}

/// Format-specific pre-flight inspection metadata
/// displayed before triggering the grid upload (trunk
/// `AssetInspection`, unchanged).
public enum MacAssetInspection {
    case mesh(
        isColladaSource: Bool,
        conversionResult: MacColladaConversionResult?,
        parsedModel: MacParsedModel,
        glbBytes: Data?,
        llMeshBytes: Data,
        diagnostics: MacMeshAssetDiagnosticReport)
    case image(
        formatLabel: String,
        widthPx: Int,
        heightPx: Int,
        byteSize: Int,
        isPowerOfTwo: Bool)
    case animation(
        formatLabel: String,
        jointCount: Int?,
        frameCount: Int?,
        durationSec: Float?,
        priority: Int?,
        warning: String?,
        byteSize: Int)
    case sound(
        formatLabel: String,
        channels: Int?,
        sampleRateHz: Int?,
        bitsPerSample: Int?,
        durationSec: Float?,
        warning: String?,
        byteSize: Int)
    case material(
        parsed: MacParsedGltfMaterial,
        byteSize: Int)
    case text(
        isLslScript: Bool,
        lineCount: Int,
        charCount: Int,
        previewSnippet: String,
        byteSize: Int)
}

/// One completed grid upload, for the receipts card
/// (trunk `UploadedAssetReceipt` in
/// `AssetUploadPreviewCards.kt`, unchanged).
public struct MacUploadedAssetReceipt: Equatable, Identifiable {
    public var id: UUID { assetId }
    public var kind: MacUploadAssetKind
    public var name: String
    public var assetId: UUID
    public var convertedFromCollada: Bool

    public init(kind: MacUploadAssetKind, name: String, assetId: UUID, convertedFromCollada: Bool) {
        self.kind = kind
        self.name = name
        self.assetId = assetId
        self.convertedFromCollada = convertedFromCollada
    }
}

public enum MacAssetUploadError: Error, Equatable {
    case message(String)
}

/// Pure rules for local asset type detection, Collada ->
/// glTF 2.0 preparation, pre-flight header inspection, SL
/// permission bitmasks, and upload readiness gating (trunk
/// `AssetUploadLogic`, unchanged).
public enum MacAssetUploadLogic {
    public static let permTransfer: Int = 0x00002000
    public static let permModify: Int = 0x00004000
    public static let permCopy: Int = 0x00008000
    public static let permMove: Int = 0x00080000

    /// The trunk's default `nextOwnerMask` (full
    /// permissions: MOVE | MODIFY | COPY | TRANSFER).
    public static let defaultNextOwnerMask: Int = 581632

    /// Compute standard Second Life `next_owner_mask`
    /// from Modify / Copy / Transfer toggles (trunk
    /// `nextOwnerPermissionsMask`, unchanged). SL enforces
    /// at least Copy OR Transfer on next-owner
    /// permissions; falls back to Transfer if both are off.
    public static func nextOwnerPermissionsMask(
        modify: Bool,
        copy: Bool,
        transfer: Bool
    ) -> Int {
        let effectiveTransfer = (!copy && !transfer) ? true : transfer
        var mask = permMove
        if modify { mask |= permModify }
        if copy { mask |= permCopy }
        if effectiveTransfer { mask |= permTransfer }
        return mask
    }

    /// True when the file is a Collada `.dae` source (by
    /// extension or XML `<COLLADA` tag).
    public static func isColladaSource(fileName: String, bytes: Data) -> Bool {
        if fileName.lowercased().hasSuffix(".dae") { return true }
        guard bytes.count >= 16 else { return false }
        let head = String(decoding: bytes.prefix(512), as: UTF8.self)
        return head.localizedCaseInsensitiveContains("<COLLADA")
    }

    /// Auto-detect the best `MacUploadAssetKind` from file
    /// name and leading magic bytes (trunk `detectKind`,
    /// unchanged — extension checks first, magic bytes as
    /// fallback, `fallback` when nothing matches).
    public static func detectKind(
        fileName: String,
        bytes: Data,
        fallback: MacUploadAssetKind
    ) -> MacUploadAssetKind {
        let lower = fileName.lowercased()
        if isColladaSource(fileName: fileName, bytes: bytes) { return .mesh }
        if lower.hasSuffix(".glb") { return .mesh }
        if bytes.count >= 4 && bytes[0] == 0x67 && bytes[1] == 0x6C && bytes[2] == 0x54 && bytes[3] == 0x46 {
            return .mesh
        }
        if lower.hasSuffix(".gltf") {
            let head = String(decoding: bytes.prefix(4096), as: UTF8.self)
            return head.contains("\"meshes\"") ? .mesh : .material
        }
        if lower.hasSuffix(".json") {
            let head = String(decoding: bytes.prefix(2048), as: UTF8.self)
            if head.contains("pbrMetallicRoughness") || head.contains("\"materials\"") {
                return .material
            }
        }
        if lower.hasSuffix(".png") || lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg")
            || lower.hasSuffix(".webp") || lower.hasSuffix(".tga") || lower.hasSuffix(".j2k")
            || lower.hasSuffix(".jp2") || lower.hasSuffix(".bmp") {
            return .image
        }
        if lower.hasSuffix(".anim") || lower.hasSuffix(".bvh") { return .animation }
        if lower.hasSuffix(".wav") || lower.hasSuffix(".ogg") { return .sound }
        if lower.hasSuffix(".lsl") || lower.hasSuffix(".txt") { return .text }

        // Magic-byte fallback.
        if bytes.count >= 4 {
            if bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47 {
                return .image // PNG
            }
            if bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF {
                return .image // JPEG
            }
            let fourCc = String(decoding: bytes.prefix(4), as: UTF8.self)
            if fourCc == "RIFF" || fourCc == "OggS" { return .sound }
        }
        if bytes.count >= 9 {
            let head = String(decoding: bytes.prefix(64), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if head.hasPrefix("HIERARCHY") { return .animation }
        }
        return fallback
    }

    /// Execute the full Collada (.dae) -> glTF 2.0 (.glb)
    /// -> `LLMesh` preparation pipeline (trunk
    /// `convertColladaToGltfAndPrepareMesh`, unchanged):
    /// convert, cache the `.glb` under
    /// `gltf_conv_<content-hash>` when a glTF cache is
    /// supplied, round-trip the `.glb` through
    /// `parseGlb` so the generated payload is proven
    /// structurally valid, then encode `LLMesh`.
    public static func convertColladaToGltfAndPrepareMesh(
        daeBytes: Data,
        fileName: String,
        options: MacColladaToGltfOptions = MacColladaToGltfOptions(),
        gltfCache: MacDiskCache? = nil
    ) throws -> MacAssetInspection {
        let converted = try MacColladaToGltfConverter.convert(daeBytes: daeBytes, fileName: fileName, options: options)
        let glbBytes: Data
        if let gltfCache {
            let cacheKey = "gltf_conv_" + MacBackgroundAssetCacheEngine.contentHashKey(
                payload: daeBytes, salt: options.cacheSalt)
            if let cached = gltfCache.get(cacheKey) {
                glbBytes = cached
            } else {
                glbBytes = converted.glbBytes
                gltfCache.put(cacheKey, data: glbBytes)
            }
        } else {
            glbBytes = converted.glbBytes
        }
        // Verify the generated .glb round-trips cleanly
        // through the glTF parser.
        let verifiedModel = try MacMeshUploadEncoder.parseGlb(bytes: glbBytes, fileName: "\(converted.modelName).glb")
        let llMesh = try MacMeshUploadEncoder.encodeToLlMesh(model: verifiedModel)
        return .mesh(
            isColladaSource: true,
            conversionResult: converted,
            parsedModel: verifiedModel,
            glbBytes: glbBytes,
            llMeshBytes: llMesh,
            diagnostics: converted.diagnostics)
    }

    /// Prepare a direct `.glb` or embedded `.gltf` 3D mesh
    /// for grid upload + diagnostics (trunk
    /// `prepareDirectGltfMesh`, unchanged).
    public static func prepareDirectGltfMesh(bytes: Data, fileName: String) throws -> MacAssetInspection {
        let parsed = try MacMeshUploadEncoder.parseModel(bytes: bytes, fileName: fileName)
        let llMesh = try MacMeshUploadEncoder.encodeToLlMesh(model: parsed)
        let diagFaces = parsed.submeshes.enumerated().map { idx, submesh in
            MacMeshFace(
                faceIndex: idx,
                positions: submesh.positions,
                normals: submesh.normals,
                uvs: submesh.uvs,
                indices: submesh.indices)
        }
        let diagnostics = MacMeshAssetDiagnostics.analyzeAsset(
            assetId: "local:\(fileName)",
            name: parsed.name,
            sourceKind: .llmesh,
            lod: "HIGH",
            faces: diagFaces)
        let isGlb = bytes.count >= 4
            && bytes[0] == 0x67 && bytes[1] == 0x6C && bytes[2] == 0x54 && bytes[3] == 0x46
        return .mesh(
            isColladaSource: false,
            conversionResult: nil,
            parsedModel: parsed,
            glbBytes: isGlb ? bytes : nil,
            llMeshBytes: llMesh,
            diagnostics: diagnostics)
    }

    /// Inspect image format and dimensions (trunk
    /// `inspectImage`, unchanged). `widthPx` /
    /// `heightPx` come from the caller's decoder (on
    /// macOS, `NSImage` — see D-UPL-11).
    public static func inspectImage(
        bytes: Data,
        fileName: String,
        widthPx: Int,
        heightPx: Int
    ) -> MacAssetInspection {
        let format: String
        if bytes.count >= 4 && bytes[0] == 0x89 && bytes[1] == 0x50 {
            format = "PNG"
        } else if bytes.count >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 {
            format = "JPEG"
        } else if bytes.count >= 12
            && String(decoding: bytes.prefix(4), as: UTF8.self) == "RIFF"
            && String(decoding: bytes.subdata(in: 8..<12), as: UTF8.self) == "WEBP" {
            format = "WebP"
        } else if bytes.count >= 4 && bytes[0] == 0xFF && bytes[1] == 0x4F {
            format = "JPEG 2000"
        } else if fileName.lowercased().hasSuffix(".tga") {
            format = "TGA"
        } else if fileName.lowercased().hasSuffix(".j2k") || fileName.lowercased().hasSuffix(".jp2") {
            format = "JPEG 2000"
        } else {
            format = fileName.components(separatedBy: ".").last?.uppercased() ?? "IMAGE"
        }
        let isPot = widthPx > 0 && heightPx > 0 && isPowerOfTwo(widthPx) && isPowerOfTwo(heightPx)
        return .image(
            formatLabel: format,
            widthPx: widthPx,
            heightPx: heightPx,
            byteSize: bytes.count,
            isPowerOfTwo: isPot)
    }

    /// Inspect `.wav` PCM or `.ogg` audio headers (trunk
    /// `inspectSound`, unchanged): RIFF chunk walk with
    /// odd-size padding, OggS header-only, 30.05 s and
    /// 44,100 Hz warnings.
    public static func inspectSound(bytes: Data, fileName: String) -> MacAssetInspection {
        if bytes.count >= 4 && String(decoding: bytes.prefix(4), as: UTF8.self) == "OggS" {
            return .sound(
                formatLabel: "Ogg Vorbis (.ogg)",
                channels: nil, sampleRateHz: nil, bitsPerSample: nil,
                durationSec: nil, warning: nil, byteSize: bytes.count)
        }
        if bytes.count >= 44
            && String(decoding: bytes.prefix(4), as: UTF8.self) == "RIFF"
            && String(decoding: bytes.subdata(in: 8..<12), as: UTF8.self) == "WAVE" {
            var pos = 12
            var audioFormat = -1
            var channels: Int?
            var sampleRate: Int?
            var byteRate = 0
            var bitsPerSample: Int?
            var dataBytes = 0
            while pos + 8 <= bytes.count {
                let chunkId = String(decoding: bytes.subdata(in: pos..<(pos + 4)), as: UTF8.self)
                let chunkSize = Int(bytes.loadInt32LE(at: pos + 4))
                let dataStart = pos + 8
                guard chunkSize >= 0, dataStart <= bytes.count else { break }
                if chunkId == "fmt " && chunkSize >= 16 && dataStart + 16 <= bytes.count {
                    audioFormat = Int(bytes.loadUInt16LE(at: dataStart))
                    channels = Int(bytes.loadUInt16LE(at: dataStart + 2))
                    sampleRate = Int(bytes.loadInt32LE(at: dataStart + 4))
                    byteRate = Int(bytes.loadInt32LE(at: dataStart + 8))
                    bitsPerSample = Int(bytes.loadUInt16LE(at: dataStart + 14))
                } else if chunkId == "data" {
                    dataBytes = min(chunkSize, bytes.count - dataStart)
                }
                pos = dataStart + chunkSize + (chunkSize & 1)
            }
            let duration: Float? = (byteRate > 0 && dataBytes > 0)
                ? Float(dataBytes) / Float(byteRate) : nil
            let warning: String?
            if audioFormat != -1 && audioFormat != 1 {
                warning = "WAV audio format \(audioFormat) is not uncompressed PCM (format 1)."
            } else if let duration, duration > 30.05 {
                warning = String(format: "Clip is %.1fs; Second Life limits sound uploads to 30 seconds.", locale: posixLocale, duration)
            } else if let sampleRate, sampleRate != 44100 {
                warning = "Sample rate is \(sampleRate) Hz (44,100 Hz PCM is recommended)."
            } else {
                warning = nil
            }
            return .sound(
                formatLabel: "RIFF WAVE (.wav)",
                channels: channels, sampleRateHz: sampleRate, bitsPerSample: bitsPerSample,
                durationSec: duration, warning: warning, byteSize: bytes.count)
        }
        return .sound(
            formatLabel: fileName.components(separatedBy: ".").last?.uppercased() ?? "AUDIO",
            channels: nil, sampleRateHz: nil, bitsPerSample: nil,
            durationSec: nil,
            warning: "Unrecognized audio header; Second Life requires 16-bit PCM .wav or .ogg.",
            byteSize: bytes.count)
    }

    /// Inspect Second Life `.anim` binary or `.bvh` text
    /// animation headers (trunk `inspectAnimation`,
    /// unchanged).
    public static func inspectAnimation(bytes: Data, fileName: String) -> MacAssetInspection {
        let lower = fileName.lowercased()
        let headText = String(decoding: bytes.prefix(4096), as: UTF8.self)
        let isBvh = lower.hasSuffix(".bvh") || headText.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("HIERARCHY")
        if isBvh {
            let fullText = bytes.count <= 512_000
                ? String(decoding: bytes, as: UTF8.self) : headText
            let joints = countMatches(in: fullText, pattern: #"\b(ROOT|JOINT)\b"#)
            let frames = firstCapture(in: fullText, pattern: #"Frames:\s*(\d+)"#, options: .caseInsensitive).flatMap { Int($0) }
            let frameTime = firstCapture(in: fullText, pattern: #"Frame Time:\s*([0-9.eE+-]+)"#, options: .caseInsensitive).flatMap { Float($0) }
            let duration: Float? = {
                guard let frames, let frameTime, frameTime > 0 else { return nil }
                return Float(frames) * frameTime
            }()
            let warning: String?
            if joints == 0 {
                warning = "No ROOT/JOINT hierarchy found in BVH file."
            } else if let duration, duration > 60.5 {
                warning = String(format: "Duration is %.1fs; Second Life limits animations to 60 seconds.", locale: posixLocale, duration)
            } else {
                warning = nil
            }
            return .animation(
                formatLabel: "Biovision Hierarchy (.bvh)",
                jointCount: joints > 0 ? joints : nil,
                frameCount: frames,
                durationSec: duration,
                priority: nil,
                warning: warning,
                byteSize: bytes.count)
        }

        // SL binary .anim header: version(u16),
        // subVersion(u16), basePriority(i32), duration(f32).
        if bytes.count >= 12 {
            let version = Int(bytes.loadUInt16LE(at: 0))
            let subVersion = Int(bytes.loadUInt16LE(at: 2))
            let priority = Int(bytes.loadInt32LE(at: 4))
            let duration = bytes.loadFloatLE(at: 8)
            let plausible = version == 1 && subVersion == 0 && (-1...6).contains(priority)
                && duration.isFinite && duration >= 0 && duration <= 600
            return .animation(
                formatLabel: plausible ? "Second Life Binary (.anim v\(version).\(subVersion))" : "Animation Binary",
                jointCount: nil,
                frameCount: nil,
                durationSec: plausible ? duration : nil,
                priority: plausible ? priority : nil,
                warning: plausible ? nil : "Binary header does not match standard SL .anim v1.0 format.",
                byteSize: bytes.count)
        }
        return .animation(
            formatLabel: "Animation",
            jointCount: nil, frameCount: nil, durationSec: nil, priority: nil,
            warning: "Animation file is too small to inspect.",
            byteSize: bytes.count)
    }

    /// Inspect glTF 2.0 PBR Material JSON (trunk
    /// `inspectMaterial`, unchanged): the document must
    /// start with `{`.
    public static func inspectMaterial(bytes: Data) throws -> MacAssetInspection {
        let text = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("{") else {
            throw MacAssetUploadError.message("Not a valid glTF 2.0 PBR material JSON document.")
        }
        let parsed = try MacParsedGltfMaterial.parseGltf(text)
        return .material(parsed: parsed, byteSize: bytes.count)
    }

    /// Inspect plain text (.txt) or LSL script (.lsl)
    /// (trunk `inspectText`, unchanged): LSL when the
    /// extension is `.lsl` or the text contains `default`
    /// and `state_entry`; the snippet is the first 8
    /// lines, capped at 420 characters.
    public static func inspectText(bytes: Data, fileName: String) -> MacAssetInspection {
        let text = String(decoding: bytes, as: UTF8.self)
        let lines = text.components(separatedBy: .newlines)
        let isLsl = fileName.lowercased().hasSuffix(".lsl")
            || (text.contains("default") && text.contains("state_entry"))
        return .text(
            isLslScript: isLsl,
            lineCount: lines.count,
            charCount: text.count,
            previewSnippet: String(lines.prefix(8).joined(separator: "\n").prefix(420)),
            byteSize: bytes.count)
    }

    /// Gate grid upload trigger (trunk
    /// `isReadyForGridUpload`, unchanged): Collada meshes
    /// need `GLTF_READY` + non-null glb + non-empty LLMesh;
    /// direct glTF meshes need `DIRECT_GLTF_READY` +
    /// non-empty LLMesh; materials need a material
    /// inspection + non-empty raw bytes; every other kind
    /// needs non-empty raw bytes; any parse error blocks.
    public static func isReadyForGridUpload(
        kind: MacUploadAssetKind,
        meshStage: MacMeshConversionStage,
        inspection: MacAssetInspection?,
        rawBytes: Data?,
        parseError: String?
    ) -> Bool {
        guard parseError == nil else { return false }
        switch kind {
        case .mesh:
            guard case let .mesh(isColladaSource, _, _, glbBytes, llMeshBytes, _) = inspection else {
                return false
            }
            let stageOk = isColladaSource
                ? (meshStage == .gltfReady && glbBytes != nil)
                : (meshStage == .directGltfReady)
            return stageOk && !llMeshBytes.isEmpty
        case .material:
            guard case .material = inspection else { return false }
            return rawBytes?.isEmpty == false
        case .image, .animation, .sound, .text:
            return rawBytes?.isEmpty == false
        }
    }

    public static func formatByteSize(_ bytes: Int) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        if bytes < 1024 * 1024 {
            return String(format: "%.1f KB", locale: posixLocale, Float(bytes) / 1024)
        }
        return String(format: "%.2f MB", locale: posixLocale, Float(bytes) / (1024 * 1024))
    }

    private static func isPowerOfTwo(_ v: Int) -> Bool {
        v > 0 && (v & (v - 1)) == 0
    }

    /// "—" for null / non-finite / over-a-day durations
    /// (trunk `formatDuration`, unchanged).
    public static func formatDuration(_ sec: Float?) -> String {
        guard let sec, sec.isFinite, abs(sec) <= 86400 else { return "—" }
        return String(format: "%.2fs", locale: posixLocale, sec)
    }

    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    private static func countMatches(in text: String, pattern: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return 0 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private static func firstCapture(in text: String, pattern: String, options: NSRegularExpression.Options) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges >= 2,
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[range])
    }
}

private extension Data {
    func loadUInt16LE(at offset: Int) -> UInt16 {
        guard offset + 2 <= count else { return 0 }
        return UInt16(self[offset]) | (UInt16(self[offset + 1]) << 8)
    }

    func loadInt32LE(at offset: Int) -> Int32 {
        guard offset + 4 <= count else { return 0 }
        return Int32(bitPattern: UInt32(self[offset]) | (UInt32(self[offset + 1]) << 8)
            | (UInt32(self[offset + 2]) << 16) | (UInt32(self[offset + 3]) << 24))
    }

    func loadFloatLE(at offset: Int) -> Float {
        Float(bitPattern: UInt32(bitPattern: loadInt32LE(at: offset)))
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
