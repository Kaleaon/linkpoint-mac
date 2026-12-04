import Compression
import Foundation

// MARK: - Mesh upload encoding (mirror cycle 120)
//
// Swift mirror of the trunk's `MeshUploadEncoder`
// (core/scene/MeshUploadEncoder.kt at Android trunk
// `6bb511b5`) — the upload pipeline's parse + encode half:
//   * `parseModel` dispatch (glb / .gltf-JSON / Collada)
//   * `parseGlb` / `parseGltfJson` / `parseGltfDocument`
//   * `encodeToLlMesh` — the Second Life / OpenSim LLMesh
//     binary payload the grid upload sends
//   * `computeNormals` / `normalizeVec3Array` (shared with
//     the Collada converter)
//
// DIVERGENCES (recorded, not resolved — D-UPL-8 in
// `docs/ASSET-UPLOAD-MACOS.md`):
// - `parseCollada` (the trunk's direct Collada-XML->
//   ParsedModel path) is NOT mirrored: the upload studio
//   always feeds `.dae` through `MacColladaToGltfConverter`
//   first, and the converter supersedes the direct path for
//   uploads. `parseModel` therefore throws
//   `unsupportedDirectCollada` for XML payloads instead of
//   silently parsing them — the error names the converter.
// - DEFLATE goes through the Compression framework
//   (`COMPRESSION_ZLIB`, zlib format, default level — the
//   trunk's `java.util.zip.Deflater` default). The deflated
//   bytes are not promised byte-identical to a JVM run
//   (zlib implementations may frame differently); what is
//   promised is that the block inflates to the exact LLSD
//   binary map below, which the vectors check by decoding.
// - The trunk's `parseGltfDocument` reads floats with a
//   `ByteBuffer` over the whole BIN chunk; this file reads
//   them with explicit little-endian loads from `Data`.
//   Same values, same bounds behaviour (a read past the end
//   of the buffer stops the accessor early).
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending):
//   * `import Compression` — the framework ships with the
//     SDK since macOS 10.11; confirm no extra link step is
//     needed on the target's deployment target.

/// One submesh of a parsed model (trunk
/// `MeshUploadEncoder.SubmeshInput`).
public struct MacSubmeshInput: Equatable {
    public var name: String
    public var positions: [Float]
    public var normals: [Float]
    public var uvs: [Float]
    public var indices: [Int]

    public init(name: String, positions: [Float], normals: [Float], uvs: [Float], indices: [Int]) {
        self.name = name
        self.positions = positions
        self.normals = normals
        self.uvs = uvs
        self.indices = indices
    }
}

/// A parsed model: named submeshes (trunk
/// `MeshUploadEncoder.ParsedModel`).
public struct MacParsedModel: Equatable {
    public var name: String
    public var submeshes: [MacSubmeshInput]

    public init(name: String, submeshes: [MacSubmeshInput]) {
        self.name = name
        self.submeshes = submeshes
    }

    public var totalTriangles: Int { submeshes.reduce(0) { $0 + $1.indices.count / 3 } }
    public var totalVertices: Int { submeshes.reduce(0) { $0 + $1.positions.count / 3 } }
}

/// Upload-encoding failures. Messages quote the trunk's
/// `require` / `IllegalArgumentException` text so a failure
/// in the studio reads the same on both platforms.
public enum MacMeshUploadError: Error, Equatable {
    case message(String)
}

public enum MacMeshUploadEncoder {
    static let glbMagic: UInt32 = 0x46546C67 // "glTF"
    static let glbChunkJson: UInt32 = 0x4E4F534A // "JSON"
    static let glbChunkBin: UInt32 = 0x004E4942 // "BIN\0"

    /// Parse a `.glb` (magic `glTF`), `.gltf` (glTF 2.0
    /// JSON), or `.dae` (Collada XML) payload into normalized
    /// submeshes (trunk `parseModel`, unchanged).
    public static func parseModel(bytes: Data, fileName: String = "mesh.dae") throws -> MacParsedModel {
        let isGlb = bytes.count >= 12
            && bytes[0] == 0x67 && bytes[1] == 0x6C && bytes[2] == 0x54 && bytes[3] == 0x46
        let lower = fileName.lowercased()
        let startsWithJson = bytes.first { !$0.isWhitespaceByte } == UInt8(ascii: "{")
        if isGlb || lower.hasSuffix(".glb") {
            return try parseGlb(bytes: bytes, fileName: fileName)
        }
        if lower.hasSuffix(".gltf") || startsWithJson {
            return try parseGltfJson(bytes: bytes, fileName: fileName)
        }
        // D-UPL-8: the trunk falls back to `parseCollada`
        // here; the macOS studio routes `.dae` through the
        // converter instead — never parse Collada directly.
        throw MacMeshUploadError.message(
            "Collada (.dae) must be converted with MacColladaToGltfConverter first — direct Collada parsing is not part of the upload path.")
    }

    /// Parse a `.glb` container (trunk `parseGlb`,
    /// unchanged): magic + version + total length, then
    /// chunks; the JSON chunk is required, the BIN chunk
    /// defaults to empty.
    public static func parseGlb(bytes: Data, fileName: String = "model.glb") throws -> MacParsedModel {
        guard bytes.count >= 20 else {
            throw MacMeshUploadError.message("GLB file too small")
        }
        let magic = bytes.loadUInt32LE(at: 0)
        guard magic == glbMagic else {
            throw MacMeshUploadError.message("Not a valid binary glTF (.glb) file")
        }
        var offset = 12
        var jsonText: String?
        var binChunk = Data()
        while offset + 8 <= bytes.count {
            let chunkLen = Int(bytes.loadUInt32LE(at: offset))
            let chunkType = bytes.loadUInt32LE(at: offset + 4)
            guard chunkLen >= 0 && chunkLen <= bytes.count - (offset + 8) else {
                throw MacMeshUploadError.message("Truncated GLB chunk")
            }
            let chunk = bytes.subdata(in: (offset + 8)..<(offset + 8 + chunkLen))
            if chunkType == glbChunkJson {
                jsonText = String(data: chunk, encoding: .utf8)
            } else if chunkType == glbChunkBin {
                binChunk = chunk
            }
            offset += 8 + chunkLen
        }
        guard let jsonStr = jsonText else {
            throw MacMeshUploadError.message("GLB missing JSON chunk")
        }
        return try parseGltfDocument(jsonStr: jsonStr, buffers: [binChunk], fileName: fileName)
    }

    /// Parse a standalone `.gltf` JSON file whose
    /// `buffers[].uri` uses embedded base64 `data:` URIs
    /// (trunk `parseGltfJson`, unchanged). External `.bin`
    /// buffers are rejected — the file must be self-contained.
    public static func parseGltfJson(bytes: Data, fileName: String = "model.gltf") throws -> MacParsedModel {
        guard let jsonStr = String(data: bytes, encoding: .utf8) else {
            throw MacMeshUploadError.message("glTF JSON is not valid UTF-8")
        }
        let root = try jsonObject(jsonStr)
        let buffersArr = (root["buffers"] as? [[String: Any]]) ?? []
        var decodedBuffers: [Data] = []
        for element in buffersArr {
            let uri = (element["uri"] as? String) ?? ""
            guard uri.hasPrefix("data:"), let range = uri.range(of: ";base64,") else {
                throw MacMeshUploadError.message(
                    "External .bin buffers in .gltf files are not self-contained. Export as binary .glb or embedded .gltf.")
            }
            let b64 = String(uri[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let decoded = Data(base64Encoded: b64) else {
                throw MacMeshUploadError.message("Embedded base64 buffer is not valid base64")
            }
            decodedBuffers.append(decoded)
        }
        return try parseGltfDocument(jsonStr: jsonStr, buffers: decodedBuffers, fileName: fileName)
    }

    /// Shared glTF-document parse (trunk
    /// `parseGltfDocument`, unchanged): POSITION is required
    /// per primitive; missing indices become sequential;
    /// missing normals are computed; missing UVs are zeros.
    /// `buffers[bufferView.buffer]` is the multi-buffer
    /// index — a `.gltf` with several embedded buffers parses
    /// each view against its own buffer.
    public static func parseGltfDocument(
        jsonStr: String,
        buffers: [Data],
        fileName: String
    ) throws -> MacParsedModel {
        let root = try jsonObject(jsonStr)
        let accessors = (root["accessors"] as? [[String: Any]]) ?? []
        let bufferViews = (root["bufferViews"] as? [[String: Any]]) ?? []
        let meshes = (root["meshes"] as? [[String: Any]]) ?? []
        var submeshes: [MacSubmeshInput] = []

        func readFloats(accessorIdx: Int, components: Int) -> [Float]? {
            guard let acc = accessors[safe: accessorIdx],
                  let bvIdx = acc["bufferView"] as? Int,
                  let bv = bufferViews[safe: bvIdx],
                  let bin = buffers[safe: (bv["buffer"] as? Int) ?? 0],
                  let count = acc["count"] as? Int else {
                return nil
            }
            let viewOffset = (bv["byteOffset"] as? Int) ?? 0
            let accOffset = (acc["byteOffset"] as? Int) ?? 0
            let byteStride = (bv["byteStride"] as? Int) ?? (components * 4)
            var out = [Float](repeating: 0, count: count * components)
            for i in 0..<count {
                let base = viewOffset + accOffset + i * byteStride
                guard base + components * 4 <= bin.count else { break }
                for c in 0..<components {
                    out[i * components + c] = bin.loadFloatLE(at: base + c * 4)
                }
            }
            return out
        }

        func readIndices(accessorIdx: Int) -> [Int]? {
            guard let acc = accessors[safe: accessorIdx],
                  let bvIdx = acc["bufferView"] as? Int,
                  let bv = bufferViews[safe: bvIdx],
                  let bin = buffers[safe: (bv["buffer"] as? Int) ?? 0],
                  let count = acc["count"] as? Int,
                  let compType = acc["componentType"] as? Int else {
                return nil
            }
            let viewOffset = (bv["byteOffset"] as? Int) ?? 0
            let accOffset = (acc["byteOffset"] as? Int) ?? 0
            var out = [Int](repeating: 0, count: count)
            for i in 0..<count {
                switch compType {
                case 5121:
                    out[i] = Int(bin[safeByte: viewOffset + accOffset + i] ?? 0)
                case 5123:
                    let pos = viewOffset + accOffset + i * 2
                    if pos + 2 <= bin.count {
                        out[i] = Int(bin.loadUInt16LE(at: pos))
                    }
                case 5125:
                    let pos = viewOffset + accOffset + i * 4
                    if pos + 4 <= bin.count {
                        out[i] = Int(bin.loadUInt32LE(at: pos))
                    }
                default:
                    break
                }
            }
            return out
        }

        for (mIdx, mesh) in meshes.enumerated() {
            let meshName = (mesh["name"] as? String) ?? "Mesh #\(mIdx)"
            let primitives = (mesh["primitives"] as? [[String: Any]]) ?? []
            for (pIdx, prim) in primitives.enumerated() {
                guard let attrs = prim["attributes"] as? [String: Any],
                      let posIdx = attrs["POSITION"] as? Int,
                      let positions = readFloats(accessorIdx: posIdx, components: 3) else {
                    continue
                }
                let vertCount = positions.count / 3
                let indices: [Int]
                if let idxAcc = prim["indices"] as? Int,
                   let read = readIndices(accessorIdx: idxAcc) {
                    indices = read
                } else {
                    indices = Array(0..<vertCount)
                }
                let normals: [Float]
                if let normAcc = attrs["NORMAL"] as? Int,
                   let read = readFloats(accessorIdx: normAcc, components: 3) {
                    normals = read
                } else {
                    normals = computeNormals(positions, indices)
                }
                let uvs: [Float]
                if let uvAcc = attrs["TEXCOORD_0"] as? Int,
                   let read = readFloats(accessorIdx: uvAcc, components: 2) {
                    uvs = read
                } else {
                    uvs = [Float](repeating: 0, count: vertCount * 2)
                }
                submeshes.append(MacSubmeshInput(
                    name: "\(meshName) #\(pIdx)",
                    positions: positions, normals: normals, uvs: uvs, indices: indices))
            }
        }
        let name = fileName
            .components(separatedBy: "/").last ?? fileName
        let stem = name.components(separatedBy: ".").dropLast().joined(separator: ".")
        return MacParsedModel(name: stem.isEmpty ? "GltfMesh" : stem, submeshes: submeshes)
    }

    /// Encode a parsed model into Second Life / OpenSim
    /// `LLMesh` binary bytes (trunk `encodeToLlMesh`,
    /// unchanged): per submesh, positions / normals / UVs
    /// are quantized to U16 inside their domains, the
    /// submesh map is LLSD-binary-encoded and zlib-deflated,
    /// and the header map carries version 1, the creator
    /// string, and the high-LOD block offset/size.
    public static func encodeToLlMesh(model: MacParsedModel) throws -> Data {
        guard !model.submeshes.isEmpty else {
            throw MacMeshUploadError.message("Model contains no triangle geometry")
        }
        var submeshMaps: [MacLlsdValue] = []
        for submesh in model.submeshes {
            let vertCount = submesh.positions.count / 3
            guard vertCount > 0 && vertCount <= 65535 else {
                throw MacMeshUploadError.message(
                    "Submesh vertex count \(vertCount) out of bounds (1..65535)")
            }
            guard submesh.indices.count >= 3 else {
                throw MacMeshUploadError.message("Submesh has no triangles")
            }
            var minX = Float.infinity, minY = Float.infinity, minZ = Float.infinity
            var maxX = -Float.infinity, maxY = -Float.infinity, maxZ = -Float.infinity
            for i in 0..<vertCount {
                let x = submesh.positions[i * 3], y = submesh.positions[i * 3 + 1], z = submesh.positions[i * 3 + 2]
                if x < minX { minX = x }
                if y < minY { minY = y }
                if z < minZ { minZ = z }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
                if z > maxZ { maxZ = z }
            }
            if maxX - minX < 1e-6 { maxX = minX + 1e-4 }
            if maxY - minY < 1e-6 { maxY = minY + 1e-4 }
            if maxZ - minZ < 1e-6 { maxZ = minZ + 1e-4 }

            var minU: Float = 0, minV: Float = 0, maxU: Float = 1, maxV: Float = 1
            if submesh.uvs.count >= vertCount * 2 {
                minU = Float.infinity; minV = Float.infinity
                maxU = -Float.infinity; maxV = -Float.infinity
                for i in 0..<vertCount {
                    let u = submesh.uvs[i * 2], v = submesh.uvs[i * 2 + 1]
                    if u < minU { minU = u }
                    if v < minV { minV = v }
                    if u > maxU { maxU = u }
                    if v > maxV { maxV = v }
                }
            }
            if maxU - minU < 1e-6 { maxU = minU + 1 }
            if maxV - minV < 1e-6 { maxV = minV + 1 }

            var posBytes = Data(count: vertCount * 6)
            var normBytes = Data(count: vertCount * 6)
            var uvBytes = Data(count: vertCount * 4)
            for i in 0..<vertCount {
                posBytes.storeUInt16LE(quantize(submesh.positions[i * 3], min: minX, max: maxX), at: i * 6)
                posBytes.storeUInt16LE(quantize(submesh.positions[i * 3 + 1], min: minY, max: maxY), at: i * 6 + 2)
                posBytes.storeUInt16LE(quantize(submesh.positions[i * 3 + 2], min: minZ, max: maxZ), at: i * 6 + 4)
                let nx = submesh.normals[safe: i * 3] ?? 0
                let ny = submesh.normals[safe: i * 3 + 1] ?? 0
                let nz = submesh.normals[safe: i * 3 + 2] ?? 1
                normBytes.storeUInt16LE(quantize(clamp(nx, -1, 1), min: -1, max: 1), at: i * 6)
                normBytes.storeUInt16LE(quantize(clamp(ny, -1, 1), min: -1, max: 1), at: i * 6 + 2)
                normBytes.storeUInt16LE(quantize(clamp(nz, -1, 1), min: -1, max: 1), at: i * 6 + 4)
                let u = submesh.uvs[safe: i * 2] ?? 0
                let v = submesh.uvs[safe: i * 2 + 1] ?? 0
                uvBytes.storeUInt16LE(quantize(u, min: minU, max: maxU), at: i * 4)
                uvBytes.storeUInt16LE(quantize(v, min: minV, max: maxV), at: i * 4 + 2)
            }

            let triCountAligned = submesh.indices.count - (submesh.indices.count % 3)
            var triBytes = Data(count: triCountAligned * 2)
            for i in 0..<triCountAligned {
                let clamped = min(max(submesh.indices[i], 0), vertCount - 1)
                triBytes.storeUInt16LE(UInt16(clamping: clamped), at: i * 2)
            }

            submeshMaps.append(.map([
                ("PositionDomain", .map([
                    ("Min", .array([.double(Double(minX)), .double(Double(minY)), .double(Double(minZ))])),
                    ("Max", .array([.double(Double(maxX)), .double(Double(maxY)), .double(Double(maxZ))])),
                ])),
                ("Position", .bytes(posBytes)),
                ("Normal", .bytes(normBytes)),
                ("TexCoord0Domain", .map([
                    ("Min", .array([.double(Double(minU)), .double(Double(minV))])),
                    ("Max", .array([.double(Double(maxU)), .double(Double(maxV))])),
                ])),
                ("TexCoord0", .bytes(uvBytes)),
                ("TriangleList", .bytes(triBytes)),
            ]))
        }

        let highBlock = try deflate(MacLlsdBinary.encode(.array(submeshMaps)))
        let header = MacLlsdBinary.encode(.map([
            ("version", .int(1)),
            ("creator", .string("Linkpoint Mesh Uploader")),
            ("high_lod", .map([
                ("offset", .int(0)),
                ("size", .int(highBlock.count)),
            ])),
        ]))
        var out = Data(capacity: header.count + highBlock.count)
        out.append(header)
        out.append(highBlock)
        return out
    }

    /// Quantize one float into a U16 inside `[min, max]`
    /// (trunk `quantize`, unchanged).
    static func quantize(_ value: Float, min minV: Float, max maxV: Float) -> UInt16 {
        let span = maxV - minV
        if span <= 1e-7 { return 0 }
        let scaled = clamp((value - minV) / span, 0, 1) * 65535
        let rounded = Int(scaled.rounded(.toNearestOrAwayFromZero))
        return UInt16(clamping: rounded)
    }

    /// Zlib-deflate (trunk `deflate` — `java.util.zip`
    /// `Deflater` default, zlib format).
    static func deflate(_ raw: Data) throws -> Data {
        guard !raw.isEmpty else { return Data() }
        let dstCapacity = raw.count + 64
        var dst = Data(count: dstCapacity)
        let encodedSize = raw.withUnsafeBytes { srcPtr in
            dst.withUnsafeMutableBytes { dstPtr in
                compression_encode_buffer(
                    dstPtr.baseAddress!.assumingMemoryBound(to: UInt8.self),
                    dstCapacity,
                    srcPtr.baseAddress!.assumingMemoryBound(to: UInt8.self),
                    raw.count,
                    nil,
                    COMPRESSION_ZLIB)
            }
        }
        guard encodedSize > 0 else {
            throw MacMeshUploadError.message("zlib deflate failed")
        }
        dst.count = encodedSize
        return dst
    }

    /// Zlib-inflate, for the vectors' round-trip check (the
    /// trunk never inflates here — the grid does — but the
    /// vectors prove the deflated block decodes).
    static func inflate(_ compressed: Data, expectedSize: Int) -> Data? {
        guard !compressed.isEmpty, expectedSize > 0 else { return nil }
        var dst = Data(count: expectedSize)
        let decodedSize = compressed.withUnsafeBytes { srcPtr in
            dst.withUnsafeMutableBytes { dstPtr in
                compression_decode_buffer(
                    dstPtr.baseAddress!.assumingMemoryBound(to: UInt8.self),
                    expectedSize,
                    srcPtr.baseAddress!.assumingMemoryBound(to: UInt8.self),
                    compressed.count,
                    nil,
                    COMPRESSION_ZLIB)
            }
        }
        guard decodedSize > 0 else { return nil }
        dst.count = decodedSize
        return dst
    }

    /// Cross-product-accumulated per-vertex normals (trunk
    /// `computeNormals`, unchanged), normalized.
    static func computeNormals(_ positions: [Float], _ indices: [Int]) -> [Float] {
        var n = [Float](repeating: 0, count: positions.count)
        var i = 0
        while i + 2 < indices.count {
            let a = indices[i] * 3, b = indices[i + 1] * 3, c = indices[i + 2] * 3
            if a + 2 < positions.count && b + 2 < positions.count && c + 2 < positions.count {
                let ux = positions[b] - positions[a], uy = positions[b + 1] - positions[a + 1], uz = positions[b + 2] - positions[a + 2]
                let vx = positions[c] - positions[a], vy = positions[c + 1] - positions[a + 1], vz = positions[c + 2] - positions[a + 2]
                let nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx
                for q in [a, b, c] {
                    n[q] += nx; n[q + 1] += ny; n[q + 2] += nz
                }
            }
            i += 3
        }
        return normalizeVec3Array(n)
    }

    /// Normalize each vec3 in place (trunk
    /// `normalizeVec3Array`, unchanged): a degenerate normal
    /// becomes up (0, 1, 0).
    static func normalizeVec3Array(_ n: [Float]) -> [Float] {
        var out = n
        var i = 0
        while i + 2 < out.count {
            let l = sqrt(out[i] * out[i] + out[i + 1] * out[i + 1] + out[i + 2] * out[i + 2])
            if l > 1e-12 {
                out[i] /= l; out[i + 1] /= l; out[i + 2] /= l
            } else {
                out[i] = 0; out[i + 1] = 1; out[i + 2] = 0
            }
            i += 3
        }
        return out
    }

    private static func clamp(_ value: Float, _ lo: Float, _ hi: Float) -> Float {
        min(max(value, lo), hi)
    }

    private static func jsonObject(_ text: String) throws -> [String: Any] {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let dict = obj as? [String: Any] else {
            throw MacMeshUploadError.message("Invalid glTF JSON")
        }
        return dict
    }
}

// MARK: - Little-endian Data helpers

private extension UInt8 {
    var isWhitespaceByte: Bool {
        self == UInt8(ascii: " ") || self == UInt8(ascii: "\t")
            || self == UInt8(ascii: "\n") || self == UInt8(ascii: "\r")
    }
}

private extension Data {
    func loadUInt16LE(at offset: Int) -> UInt16 {
        guard offset + 2 <= count else { return 0 }
        return UInt16(self[offset]) | (UInt16(self[offset + 1]) << 8)
    }

    func loadUInt32LE(at offset: Int) -> UInt32 {
        guard offset + 4 <= count else { return 0 }
        return UInt32(self[offset]) | (UInt32(self[offset + 1]) << 8)
            | (UInt32(self[offset + 2]) << 16) | (UInt32(self[offset + 3]) << 24)
    }

    func loadFloatLE(at offset: Int) -> Float {
        Float(bitPattern: loadUInt32LE(at: offset))
    }

    mutating func storeUInt16LE(_ value: UInt16, at offset: Int) {
        guard offset + 2 <= count else { return }
        self[offset] = UInt8(value & 0xFF)
        self[offset + 1] = UInt8((value >> 8) & 0xFF)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

private extension Data {
    subscript(safeByte index: Int) -> UInt8? {
        indices.contains(index) ? self[index] : nil
    }
}
