import Foundation

// MARK: - Collada -> glTF 2.0 converter (mirror cycle 120)
//
// Pure-Swift Collada 1.4/1.5 (`.dae`) to glTF 2.0 Binary
// (`.glb`) converter — a transliteration of the trunk's
// `ColladaToGltfConverter` (core/scene/
// ColladaToGltfConverter.kt at Android trunk `6bb511b5`).
// Parses `<asset>`, `<library_materials>` /
// `<library_effects>`, and `<library_geometries>`
// (`<triangles>` and `<polylist>`), applies optional
// axis/unit normalization, packs 4-byte-aligned POSITION,
// NORMAL, TEXCOORD_0, and index accessors into a valid
// `.glb` container, and runs `MacMeshAssetDiagnostics` so
// callers can surface reversed normals or inverted UVs
// before grid upload.
//
// DIVERGENCES (recorded, not resolved — D-UPL-* in
// `docs/ASSET-UPLOAD-MACOS.md`):
// - D-UPL-12 XML parsing uses Foundation `XMLParser`
//   (SAX) building a small DOM, not a DOM parser: the
//   walk helpers (`firstChild`, `children`, `allNamed`)
//   reproduce the trunk's direct-child / recursive
//   lookups exactly. XXE hardening: the raw bytes are
//   pre-scanned for `<!DOCTYPE` (the trunk rejects
//   doctypes outright) and `shouldResolveExternalEntities`
//   is false, so no external entity is ever fetched.
// - D-UPL-13 glTF JSON is built with the ordered builder
//   below (insertion order, like kotlinx
//   `buildJsonObject`). Floats print shortest-round-trip
//   (`String(describing:)`: 0.2, 1.0, 0.575); the vectors
//   compare parsed JSON values, not serializer bytes.
//   The readable JSON is 4-space pretty-printed (the
//   kotlinx `prettyPrint` default indent); the container
//   JSON is compact.
// - The converter's `parsedModel` is the pre-round-trip
//   model; the upload logic round-trips the `.glb` through
//   `MacMeshUploadEncoder.parseGlb` (see
//   `MacAssetUploadLogic`), exactly as the trunk does.

/// Options controlling how Collada geometry is normalized
/// (trunk `ColladaToGltfOptions`, unchanged).
public struct MacColladaToGltfOptions: Equatable {
    /// Convert `Z_UP` / `X_UP` geometry into glTF 2.0's
    /// canonical right-handed `Y_UP` system.
    public var convertToYUp: Bool = true
    /// Apply the Collada `<asset><unit meter="..."/>`
    /// scale factor so coordinates are in meters.
    public var applyUnitScale: Bool = true

    public init(convertToYUp: Bool = true, applyUnitScale: Bool = true) {
        self.convertToYUp = convertToYUp
        self.applyUnitScale = applyUnitScale
    }

    /// The cache-key salt (trunk
    /// `AssetUploadLogic.convertColladaToGltfAndPrepareMesh`
    /// passes `options.toString()`): the Kotlin data-class
    /// spelling, so `gltf_conv_<hash>` keys match across
    /// platforms.
    public var cacheSalt: String {
        "ColladaToGltfOptions(convertToYUp=\(convertToYUp), applyUnitScale=\(applyUnitScale))"
    }
}

/// Simple PBR material extracted from Collada
/// `<library_effects>` / `<library_materials>` (trunk
/// `ColladaMaterialInfo`, unchanged).
public struct MacColladaMaterialInfo: Equatable {
    public var id: String
    public var name: String
    public var baseColorFactor: [Float]
    public var metallicFactor: Float
    public var roughnessFactor: Float
    public var emissiveFactor: [Float]

    public init(
        id: String,
        name: String,
        baseColorFactor: [Float] = [1, 1, 1, 1],
        metallicFactor: Float = 0,
        roughnessFactor: Float = 0.85,
        emissiveFactor: [Float] = [0, 0, 0]
    ) {
        self.id = id
        self.name = name
        self.baseColorFactor = baseColorFactor
        self.metallicFactor = metallicFactor
        self.roughnessFactor = roughnessFactor
        self.emissiveFactor = emissiveFactor
    }
}

/// Full result of converting a Collada document into a
/// spec-compliant glTF 2.0 binary plus inspectable JSON
/// manifest, pre-flight diagnostics, and the decoded model
/// (trunk `ColladaConversionResult`, unchanged).
public struct MacColladaConversionResult: Equatable {
    public var modelName: String
    public var sourceUpAxis: String
    public var unitMeterScale: Float
    public var authoringTool: String
    public var convertedToYUp: Bool
    public var appliedUnitScale: Bool
    public var materials: [MacColladaMaterialInfo]
    public var gltfJson: String
    public var glbBytes: Data
    public var parsedModel: MacParsedModel
    public var diagnostics: MacMeshAssetDiagnosticReport
    public var conversionMs: Int64

    public var submeshCount: Int { parsedModel.submeshes.count }
    public var totalVertices: Int { parsedModel.totalVertices }
    public var totalTriangles: Int { parsedModel.totalTriangles }
}

public enum MacColladaError: Error, Equatable {
    case message(String)
}

public enum MacColladaToGltfConverter {
    static let glbMagic: UInt32 = 0x46546C67 // "glTF"
    static let glbVersion: UInt32 = 2
    static let chunkJson: UInt32 = 0x4E4F534A // "JSON"
    static let chunkBin: UInt32 = 0x004E4942 // "BIN\0"
    static let componentUnsignedShort: Int = 5123
    static let componentUnsignedInt: Int = 5125
    static let componentFloat: Int = 5126
    static let targetArrayBuffer: Int = 34962
    static let targetElementArrayBuffer: Int = 34963

    /// Convert Collada `.dae` XML bytes into a glTF 2.0
    /// `.glb` container and inspectable metadata. Throws
    /// when the XML is malformed or contains no triangle
    /// geometry (trunk `convert`, unchanged).
    public static func convert(
        daeBytes: Data,
        fileName: String = "mesh.dae",
        options: MacColladaToGltfOptions = MacColladaToGltfOptions()
    ) throws -> MacColladaConversionResult {
        let started = DispatchTime.now()
        guard !daeBytes.isEmpty else {
            throw MacColladaError.message("Collada (.dae) payload is empty")
        }
        let doc: MacXmlElement
        do {
            doc = try MacColladaXmlParser.parse(daeBytes)
        } catch let error as MacColladaError {
            throw error
        } catch {
            throw MacColladaError.message("Invalid Collada (.dae) XML: \(error.localizedDescription)")
        }

        // 1. Parse <asset> metadata.
        let assetEl = doc.allNamed("asset").first
        let upAxis = (assetEl.flatMap { firstChild($0, "up_axis")?.text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() } ?? "").isEmpty
            ? "Y_UP"
            : (assetEl.flatMap { firstChild($0, "up_axis")?.text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() } ?? "Y_UP")
        let unitMeter: Float = {
            guard let raw = assetEl.flatMap({ firstChild($0, "unit") })?.attributes["meter"],
                  let v = Float(raw), v.isFinite, v > 0 else { return 1 }
            return v
        }()
        let contributorEl = assetEl.flatMap { firstChild($0, "contributor") }
        let authoringTool = (contributorEl.flatMap { firstChild($0, "authoring_tool") }?.text.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "Unknown"

        let scale: Float = options.applyUnitScale ? unitMeter : 1
        let rotateZUp = options.convertToYUp && upAxis == "Z_UP"
        let rotateXUp = options.convertToYUp && upAxis == "X_UP"

        // 2. Parse <library_effects> and <library_materials>.
        let effectsById = parseEffects(doc.allNamed("effect"))
        var materials: [MacColladaMaterialInfo] = []
        var materialIndexById: [String: Int] = [:]
        for matEl in doc.allNamed("material") {
            let matId = matEl.attributes["id"] ?? ""
            guard !matId.isEmpty else { continue }
            let matName = (matEl.attributes["name"] ?? "").isEmpty ? matId : (matEl.attributes["name"] ?? matId)
            let effectId = (firstChild(matEl, "instance_effect")?.attributes["url"] ?? "").removingPrefix("#")
            let effectInfo = effectsById[effectId]
            let info = MacColladaMaterialInfo(
                id: matId,
                name: matName,
                baseColorFactor: effectInfo?.baseColorFactor ?? [1, 1, 1, 1],
                metallicFactor: effectInfo?.metallicFactor ?? 0,
                roughnessFactor: effectInfo?.roughnessFactor ?? 0.85,
                emissiveFactor: effectInfo?.emissiveFactor ?? [0, 0, 0])
            materialIndexById[matId] = materials.count
            if !matName.isEmpty && materialIndexById[matName] == nil {
                materialIndexById[matName] = materials.count
            }
            materials.append(info)
        }

        // Map material symbol -> target id from
        // <bind_material><instance_material>.
        var symbolToMaterialIdx: [String: Int] = [:]
        for im in doc.allNamed("instance_material") {
            let symbol = im.attributes["symbol"] ?? ""
            let target = (im.attributes["target"] ?? "").removingPrefix("#")
            if let idx = materialIndexById[target], !symbol.isEmpty {
                symbolToMaterialIdx[symbol] = idx
            }
        }

        // 3. Parse <library_geometries>.
        struct PrimitiveWithMaterial {
            var submesh: MacSubmeshInput
            var materialIndex: Int?
        }
        var primitives: [PrimitiveWithMaterial] = []
        for (gIdx, geomEl) in doc.allNamed("geometry").enumerated() {
            let geomName = (geomEl.attributes["name"] ?? "").isEmpty
                ? ((geomEl.attributes["id"] ?? "").isEmpty ? "Geometry #\(gIdx)" : (geomEl.attributes["id"] ?? ""))
                : (geomEl.attributes["name"] ?? "")
            guard let meshEl = firstChild(geomEl, "mesh") else { continue }

            var floatArrays: [String: ([Float], Int)] = [:]
            for src in children(meshEl, "source") {
                let srcId = src.attributes["id"] ?? ""
                let floats = parseFloatList(firstChild(src, "float_array")?.text ?? "")
                let accessor = firstChild(firstChild(src, "technique_common"), "accessor")
                let stride = Int(accessor?.attributes["stride"] ?? "") ?? 3
                if !srcId.isEmpty && !floats.isEmpty {
                    floatArrays[srcId] = (floats, stride)
                }
            }

            var vertexPosMap: [String: String] = [:]
            var vertexNormMap: [String: String] = [:]
            var vertexUvMap: [String: String] = [:]
            for vertsEl in children(meshEl, "vertices") {
                let vid = vertsEl.attributes["id"] ?? ""
                guard !vid.isEmpty else { continue }
                for inp in children(vertsEl, "input") {
                    let ref = (inp.attributes["source"] ?? "").removingPrefix("#")
                    guard !ref.isEmpty else { continue }
                    switch inp.attributes["semantic"] ?? "" {
                    case "POSITION": vertexPosMap[vid] = ref
                    case "NORMAL": vertexNormMap[vid] = ref
                    case "TEXCOORD":
                        if vertexUvMap[vid] == nil { vertexUvMap[vid] = ref }
                    default: break
                    }
                }
            }

            let primGroups = children(meshEl, "triangles") + children(meshEl, "polylist")
            for (pIdx, pg) in primGroups.enumerated() {
                let inputs = children(pg, "input")
                guard !inputs.isEmpty else { continue }
                var maxOffset = 0
                var posSrcId: String?, posOffset = -1
                var normSrcId: String?, normOffset = -1
                var uvSrcId: String?, uvOffset = -1
                for inp in inputs {
                    let sem = inp.attributes["semantic"] ?? ""
                    let off = Int(inp.attributes["offset"] ?? "") ?? 0
                    maxOffset = max(maxOffset, off)
                    let rawSrc = (inp.attributes["source"] ?? "").removingPrefix("#")
                    switch sem {
                    case "VERTEX":
                        posSrcId = vertexPosMap[rawSrc] ?? rawSrc
                        posOffset = off
                        if normSrcId == nil, let mapped = vertexNormMap[rawSrc] {
                            normSrcId = mapped
                            normOffset = off
                        }
                        if uvSrcId == nil, let mapped = vertexUvMap[rawSrc] {
                            uvSrcId = mapped
                            uvOffset = off
                        }
                    case "POSITION": posSrcId = rawSrc; posOffset = off
                    case "NORMAL": normSrcId = rawSrc; normOffset = off
                    case "TEXCOORD":
                        if uvSrcId == nil { uvSrcId = rawSrc; uvOffset = off }
                    default: break
                    }
                }
                guard let posData = posSrcId.flatMap({ floatArrays[$0] }) else { continue }
                let normData = normSrcId.flatMap { floatArrays[$0] }
                let uvData = uvSrcId.flatMap { floatArrays[$0] }
                let stride = maxOffset + 1

                let rawIndices = parseIntList(firstChild(pg, "p")?.text ?? "")
                guard rawIndices.count >= stride * 3 else { continue }

                let vcountList: [Int]
                if pg.name == "polylist" {
                    vcountList = parseIntList(firstChild(pg, "vcount")?.text ?? "")
                } else {
                    vcountList = []
                }

                let cornerCount = rawIndices.count / stride
                var triCorners: [Int] = []
                if vcountList.isEmpty {
                    for c in 0..<(cornerCount - (cornerCount % 3)) { triCorners.append(c) }
                } else {
                    var cursor = 0
                    for vc in vcountList {
                        guard cursor + vc <= cornerCount else { break }
                        if vc >= 3 {
                            for k in 1..<(vc - 1) {
                                triCorners.append(cursor)
                                triCorners.append(cursor + k)
                                triCorners.append(cursor + k + 1)
                            }
                        }
                        cursor += vc
                    }
                }
                guard triCorners.count >= 3 else { continue }

                var vertKeyMap: [String: Int] = [:]
                var outPos: [Float] = []
                var outNorm: [Float] = []
                var outUv: [Float] = []
                var outIdx = [Int](repeating: 0, count: triCorners.count)

                for (i, corner) in triCorners.enumerated() {
                    let base = corner * stride
                    let pi = rawIndices[base + posOffset]
                    let ni = normOffset >= 0 ? rawIndices[base + normOffset] : -1
                    let ui = uvOffset >= 0 ? rawIndices[base + uvOffset] : -1
                    let key = "\(pi)/\(ni)/\(ui)"
                    if let mapped = vertKeyMap[key] {
                        outIdx[i] = mapped
                        continue
                    }
                    let idx = vertKeyMap.count
                    vertKeyMap[key] = idx
                    let pStride = posData.1
                    let rx = floatAt(posData.0, pi * pStride, default: 0) * scale
                    let ry = floatAt(posData.0, pi * pStride + 1, default: 0) * scale
                    let rz = floatAt(posData.0, pi * pStride + 2, default: 0) * scale
                    transformVec3(rx, ry, rz, rotateZUp: rotateZUp, rotateXUp: rotateXUp, dst: &outPos)

                    if let normData, ni >= 0 {
                        let nStride = normData.1
                        let nx = floatAt(normData.0, ni * nStride, default: 0)
                        let ny = floatAt(normData.0, ni * nStride + 1, default: 0)
                        let nz = floatAt(normData.0, ni * nStride + 2, default: 1)
                        transformVec3(nx, ny, nz, rotateZUp: rotateZUp, rotateXUp: rotateXUp, dst: &outNorm)
                    }
                    if let uvData, ui >= 0 {
                        let uStride = uvData.1
                        outUv.append(floatAt(uvData.0, ui * uStride, default: 0))
                        outUv.append(floatAt(uvData.0, ui * uStride + 1, default: 0))
                    }
                    outIdx[i] = idx
                }

                let posArr = outPos
                let normArr: [Float]
                if outNorm.count == posArr.count {
                    normArr = MacMeshUploadEncoder.normalizeVec3Array(outNorm)
                } else {
                    normArr = MacMeshUploadEncoder.computeNormals(posArr, outIdx)
                }
                let uvArr: [Float]
                if outUv.count == (posArr.count / 3) * 2 {
                    uvArr = outUv
                } else {
                    uvArr = [Float](repeating: 0, count: (posArr.count / 3) * 2)
                }

                let matSym = pg.attributes["material"] ?? ""
                let matIdx = symbolToMaterialIdx[matSym] ?? materialIndexById[matSym]
                primitives.append(PrimitiveWithMaterial(
                    submesh: MacSubmeshInput(name: "\(geomName) #\(pIdx)", positions: posArr, normals: normArr, uvs: uvArr, indices: outIdx),
                    materialIndex: matIdx))
            }
        }

        guard !primitives.isEmpty else {
            throw MacColladaError.message("Collada file contains no triangulated mesh geometry")
        }

        let lastComponent = fileName.components(separatedBy: "/").last ?? fileName
        let modelName = lastComponent.components(separatedBy: ".").dropLast().joined(separator: ".")
        let resolvedModelName = modelName.isEmpty ? "ColladaMesh" : modelName
        let (gltfJson, glbBytes) = packGlb(modelName: resolvedModelName, primitives: primitives, materials: materials)
        let parsedModel = MacParsedModel(
            name: resolvedModelName,
            submeshes: primitives.map { $0.submesh })

        let diagFaces = primitives.enumerated().map { idx, prim in
            MacMeshFace(
                faceIndex: idx,
                positions: prim.submesh.positions,
                normals: prim.submesh.normals,
                uvs: prim.submesh.uvs,
                indices: prim.submesh.indices)
        }
        let diagnostics = MacMeshAssetDiagnostics.analyzeAsset(
            assetId: "local:\(fileName)",
            name: resolvedModelName,
            sourceKind: .llmesh,
            lod: "HIGH",
            faces: diagFaces)

        let elapsedNs = DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds
        let elapsedMs = Int64(max(0, elapsedNs / 1_000_000))
        return MacColladaConversionResult(
            modelName: resolvedModelName,
            sourceUpAxis: upAxis,
            unitMeterScale: unitMeter,
            authoringTool: authoringTool,
            convertedToYUp: rotateZUp || rotateXUp,
            appliedUnitScale: options.applyUnitScale && unitMeter != 1,
            materials: materials,
            gltfJson: gltfJson,
            glbBytes: glbBytes,
            parsedModel: parsedModel,
            diagnostics: diagnostics,
            conversionMs: elapsedMs)
    }

    // MARK: - GLB packing

    private struct BufferViewDef {
        var byteOffset: Int
        var byteLength: Int
        var target: Int
    }

    private struct AccessorDef {
        var bufferView: Int
        var componentType: Int
        var count: Int
        var type: String
        var min: [Float]?
        var max: [Float]?
    }

    private struct GltfPrimRef {
        var posAccessor: Int
        var normAccessor: Int
        var uvAccessor: Int
        var idxAccessor: Int
        var materialIdx: Int?
    }

    private static func packGlb(
        modelName: String,
        primitives: [PrimitiveWithMaterial],
        materials: [MacColladaMaterialInfo]
    ) -> (String, Data) {
        var binOut = Data()
        var bufferViews: [BufferViewDef] = []
        var accessors: [AccessorDef] = []

        func padBinTo4() {
            let rem = binOut.count % 4
            if rem != 0 {
                binOut.append(Data(count: 4 - rem))
            }
        }

        func appendFloats(_ arr: [Float], target: Int) -> Int {
            padBinTo4()
            let offset = binOut.count
            var bytes = Data(count: arr.count * 4)
            for (i, v) in arr.enumerated() {
                var bits = v.bitPattern.littleEndian
                withUnsafeBytes(of: &bits) { bytes.replaceSubrange((i * 4)..<(i * 4 + 4), with: $0) }
            }
            binOut.append(bytes)
            let bvIdx = bufferViews.count
            bufferViews.append(BufferViewDef(byteOffset: offset, byteLength: arr.count * 4, target: target))
            return bvIdx
        }

        func appendIndices(_ indices: [Int], maxVert: Int) -> (Int, Int) {
            padBinTo4()
            let offset = binOut.count
            if maxVert <= 65535 {
                var bytes = Data(count: indices.count * 2)
                for (i, v) in indices.enumerated() {
                    let clamped = UInt16(clamping: min(max(v, 0), 65535))
                    bytes[i * 2] = UInt8(clamped & 0xFF)
                    bytes[i * 2 + 1] = UInt8((clamped >> 8) & 0xFF)
                }
                binOut.append(bytes)
                let bvIdx = bufferViews.count
                bufferViews.append(BufferViewDef(byteOffset: offset, byteLength: indices.count * 2, target: targetElementArrayBuffer))
                return (bvIdx, componentUnsignedShort)
            }
            var bytes = Data(count: indices.count * 4)
            for (i, v) in indices.enumerated() {
                var bits = UInt32(clamping: max(v, 0)).littleEndian
                withUnsafeBytes(of: &bits) { bytes.replaceSubrange((i * 4)..<(i * 4 + 4), with: $0) }
            }
            binOut.append(bytes)
            let bvIdx = bufferViews.count
            bufferViews.append(BufferViewDef(byteOffset: offset, byteLength: indices.count * 4, target: targetElementArrayBuffer))
            return (bvIdx, componentUnsignedInt)
        }

        var primRefs: [GltfPrimRef] = []
        for prim in primitives {
            let sm = prim.submesh
            let vCount = sm.positions.count / 3
            var minX = Float.infinity, minY = Float.infinity, minZ = Float.infinity
            var maxX = -Float.infinity, maxY = -Float.infinity, maxZ = -Float.infinity
            for i in 0..<vCount {
                let x = sm.positions[i * 3], y = sm.positions[i * 3 + 1], z = sm.positions[i * 3 + 2]
                if x < minX { minX = x }
                if y < minY { minY = y }
                if z < minZ { minZ = z }
                if x > maxX { maxX = x }
                if y > maxY { maxY = y }
                if z > maxZ { maxZ = z }
            }
            if !minX.isFinite { minX = 0; minY = 0; minZ = 0; maxX = 0; maxY = 0; maxZ = 0 }

            let posBv = appendFloats(sm.positions, target: targetArrayBuffer)
            let posAcc = accessors.count
            accessors.append(AccessorDef(bufferView: posBv, componentType: componentFloat, count: vCount, type: "VEC3", min: [minX, minY, minZ], max: [maxX, maxY, maxZ]))

            let normBv = appendFloats(sm.normals, target: targetArrayBuffer)
            let normAcc = accessors.count
            accessors.append(AccessorDef(bufferView: normBv, componentType: componentFloat, count: vCount, type: "VEC3"))

            let uvBv = appendFloats(sm.uvs, target: targetArrayBuffer)
            let uvAcc = accessors.count
            accessors.append(AccessorDef(bufferView: uvBv, componentType: componentFloat, count: vCount, type: "VEC2"))

            let (idxBv, idxCompType) = appendIndices(sm.indices, maxVert: max(vCount - 1, 0))
            let idxAcc = accessors.count
            accessors.append(AccessorDef(bufferView: idxBv, componentType: idxCompType, count: sm.indices.count, type: "SCALAR"))

            primRefs.append(GltfPrimRef(posAccessor: posAcc, normAccessor: normAcc, uvAccessor: uvAcc, idxAccessor: idxAcc, materialIdx: prim.materialIndex))
        }

        padBinTo4()
        let binBytes = binOut

        var gltfRoot: [(String, MacJsonValue)] = []
        gltfRoot.append(("asset", .object([
            ("version", .string("2.0")),
            ("generator", .string("Linkpoint Collada-to-glTF Converter")),
        ])))
        gltfRoot.append(("scene", .int(0)))
        gltfRoot.append(("scenes", .array([.object([
            ("name", .string(modelName)),
            ("nodes", .array([.int(0)])),
        ])])))
        gltfRoot.append(("nodes", .array([.object([
            ("name", .string(modelName)),
            ("mesh", .int(0)),
        ])])))
        gltfRoot.append(("meshes", .array([.object([
            ("name", .string(modelName)),
            ("primitives", .array(primRefs.map { pr in
                var primObj: [(String, MacJsonValue)] = [
                    ("attributes", .object([
                        ("POSITION", .int(pr.posAccessor)),
                        ("NORMAL", .int(pr.normAccessor)),
                        ("TEXCOORD_0", .int(pr.uvAccessor)),
                    ])),
                    ("indices", .int(pr.idxAccessor)),
                    ("mode", .int(4)),
                ]
                if let mat = pr.materialIdx {
                    primObj.append(("material", .int(mat)))
                }
                return .object(primObj)
            })),
        ])])))
        if !materials.isEmpty {
            gltfRoot.append(("materials", .array(materials.map { m in
                var matObj: [(String, MacJsonValue)] = [
                    ("name", .string(m.name)),
                    ("pbrMetallicRoughness", .object([
                        ("baseColorFactor", .array(m.baseColorFactor.map { .float($0) })),
                        ("metallicFactor", .float(m.metallicFactor)),
                        ("roughnessFactor", .float(m.roughnessFactor)),
                    ])),
                ]
                if m.emissiveFactor.contains(where: { $0 > 0.001 }) {
                    matObj.append(("emissiveFactor", .array(m.emissiveFactor.map { .float($0) })))
                }
                return .object(matObj)
            })))
        }
        gltfRoot.append(("buffers", .array([.object([("byteLength", .int(binBytes.count))])])))
        gltfRoot.append(("bufferViews", .array(bufferViews.map { bv in
            .object([
                ("buffer", .int(0)),
                ("byteOffset", .int(bv.byteOffset)),
                ("byteLength", .int(bv.byteLength)),
                ("target", .int(bv.target)),
            ])
        })))
        gltfRoot.append(("accessors", .array(accessors.map { acc in
            var accObj: [(String, MacJsonValue)] = [
                ("bufferView", .int(acc.bufferView)),
                ("componentType", .int(acc.componentType)),
                ("count", .int(acc.count)),
                ("type", .string(acc.type)),
            ]
            if let mins = acc.min {
                accObj.append(("min", .array(mins.map { .float($0) })))
            }
            if let maxs = acc.max {
                accObj.append(("max", .array(maxs.map { .float($0) })))
            }
            return .object(accObj)
        })))

        let rootValue = MacJsonValue.object(gltfRoot)
        let compactJson = rootValue.compactString().data(using: .utf8) ?? Data()
        let jsonPadding = (4 - (compactJson.count % 4)) % 4
        let paddedJsonLen = compactJson.count + jsonPadding
        let totalLen = 12 + 8 + paddedJsonLen + 8 + binBytes.count

        var glb = Data(count: totalLen)
        func putUInt32LE(_ value: UInt32, at offset: Int) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { glb.replaceSubrange(offset..<(offset + 4), with: $0) }
        }
        putUInt32LE(glbMagic, at: 0)
        putUInt32LE(glbVersion, at: 4)
        putUInt32LE(UInt32(totalLen), at: 8)
        putUInt32LE(UInt32(paddedJsonLen), at: 12)
        putUInt32LE(chunkJson, at: 16)
        glb.replaceSubrange(20..<(20 + compactJson.count), with: compactJson)
        for i in 0..<jsonPadding {
            glb[20 + compactJson.count + i] = 0x20 // ASCII space, glTF §4.4.2.2
        }
        let binHeaderAt = 20 + paddedJsonLen
        putUInt32LE(UInt32(binBytes.count), at: binHeaderAt)
        putUInt32LE(chunkBin, at: binHeaderAt + 4)
        glb.replaceSubrange((binHeaderAt + 8)..<(binHeaderAt + 8 + binBytes.count), with: binBytes)

        return (rootValue.prettyString(), glb)
    }

    // MARK: - Effects

    private static func parseEffects(_ effectNodes: [MacXmlElement]) -> [String: MacColladaMaterialInfo] {
        var out: [String: MacColladaMaterialInfo] = [:]
        for eff in effectNodes {
            let id = eff.attributes["id"] ?? ""
            guard !id.isEmpty else { continue }
            guard let profile = firstChild(eff, "profile_COMMON"),
                  let tech = firstChild(profile, "technique") else { continue }
            guard let shader = firstChild(tech, "phong")
                ?? firstChild(tech, "blinn")
                ?? firstChild(tech, "lambert")
                ?? firstChild(tech, "constant") else { continue }
            let diffuseColor = firstChild(firstChild(shader, "diffuse"), "color")
                .map { parseFloatList($0.text) }
            let emissionColor = firstChild(firstChild(shader, "emission"), "color")
                .map { parseFloatList($0.text) }
            let shininess = firstChild(firstChild(shader, "shininess"), "float")
                .flatMap { Float($0.text.trimmingCharacters(in: .whitespacesAndNewlines)) }
            let baseColor: [Float]
            if let diffuseColor, diffuseColor.count >= 3 {
                baseColor = [
                    clamp(diffuseColor[0], 0, 1),
                    clamp(diffuseColor[1], 0, 1),
                    clamp(diffuseColor[2], 0, 1),
                    clamp(diffuseColor.count > 3 ? diffuseColor[3] : 1, 0, 1),
                ]
            } else {
                baseColor = [1, 1, 1, 1]
            }
            let emissive: [Float]
            if let emissionColor, emissionColor.count >= 3 {
                emissive = [
                    clamp(emissionColor[0], 0, 1),
                    clamp(emissionColor[1], 0, 1),
                    clamp(emissionColor[2], 0, 1),
                ]
            } else {
                emissive = [0, 0, 0]
            }
            // Convert Collada Phong/Blinn shininess (0..128)
            // to approximate PBR roughness (1..0.15).
            let roughness: Float
            if let shininess, shininess >= 0 {
                roughness = clamp(1 - (clamp(shininess, 0, 128) / 128) * 0.85, 0.15, 1)
            } else {
                roughness = 0.85
            }
            out[id] = MacColladaMaterialInfo(
                id: id, name: id,
                baseColorFactor: baseColor,
                metallicFactor: 0,
                roughnessFactor: roughness,
                emissiveFactor: emissive)
        }
        return out
    }

    // MARK: - Vector helpers

    private static func transformVec3(
        _ x: Float, _ y: Float, _ z: Float,
        rotateZUp: Bool, rotateXUp: Bool,
        dst: inout [Float]
    ) {
        if rotateZUp {
            // Right-handed Z-up -> Y-up (-90° around X):
            // (x, y, z) -> (x, z, -y)
            dst.append(x); dst.append(z); dst.append(-y)
        } else if rotateXUp {
            // Right-handed X-up -> Y-up (+90° around Z):
            // (x, y, z) -> (-y, x, z)
            dst.append(-y); dst.append(x); dst.append(z)
        } else {
            dst.append(x); dst.append(y); dst.append(z)
        }
    }

    private static func clamp(_ value: Float, _ lo: Float, _ hi: Float) -> Float {
        min(max(value, lo), hi)
    }

    private static func floatAt(_ array: [Float], _ index: Int, default dflt: Float) -> Float {
        guard index >= 0, index < array.count else { return dflt }
        return array[index]
    }

    private static func parseFloatList(_ raw: String) -> [Float] {
        raw.split(whereSeparator: { $0.isWhitespace }).compactMap { Float($0) }
    }

    private static func parseIntList(_ raw: String) -> [Int] {
        raw.split(whereSeparator: { $0.isWhitespace }).compactMap { Int($0) }
    }

    // MARK: - DOM walk (trunk firstChildByTag / childElementsByTag)

    private static func firstChild(_ parent: MacXmlElement?, _ tag: String) -> MacXmlElement? {
        parent?.children.first { $0.name == tag }
    }

    private static func children(_ parent: MacXmlElement, _ tag: String) -> [MacXmlElement] {
        parent.children.filter { $0.name == tag }
    }
}

// MARK: - Ordered JSON (insertion order, like kotlinx buildJsonObject)

private enum MacJsonValue {
    case nullValue
    case bool(Bool)
    case int(Int)
    case float(Float)
    case double(Double)
    case string(String)
    case array([MacJsonValue])
    case object([(String, MacJsonValue)])

    func compactString() -> String {
        switch self {
        case .nullValue: return "null"
        case .bool(let b): return b ? "true" : "false"
        case .int(let v): return String(v)
        case .float(let v): return String(describing: v)
        case .double(let v): return String(describing: v)
        case .string(let s): return "\"\(Self.escape(s))\""
        case .array(let items):
            return "[" + items.map { $0.compactString() }.joined(separator: ",") + "]"
        case .object(let pairs):
            return "{" + pairs.map { "\"\(Self.escape($0.0))\":" + $0.1.compactString() }.joined(separator: ",") + "}"
        }
    }

    /// 4-space pretty print (the kotlinx `prettyPrint`
    /// default indent); arrays and objects are multiline,
    /// one element per line.
    func prettyString(indentLevel: Int = 0) -> String {
        let pad = String(repeating: "    ", count: indentLevel)
        let padInner = String(repeating: "    ", count: indentLevel + 1)
        switch self {
        case .nullValue, .bool, .int, .float, .double, .string:
            return compactString()
        case .array(let items):
            if items.isEmpty { return "[]" }
            let lines = items.map { padInner + $0.prettyString(indentLevel: indentLevel + 1) }
            return "[\n" + lines.joined(separator: ",\n") + "\n" + pad + "]"
        case .object(let pairs):
            if pairs.isEmpty { return "{}" }
            let lines = pairs.map { padInner + "\"\(Self.escape($0.0))\":" + " " + $0.1.prettyString(indentLevel: indentLevel + 1) }
            return "{\n" + lines.joined(separator: ",\n") + "\n" + pad + "}"
        }
    }

    private static func escape(_ s: String) -> String {
        var out = ""
        for ch in s {
            switch ch {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default: out.append(ch)
            }
        }
        return out
    }
}

// MARK: - Minimal XML DOM over Foundation XMLParser

/// One element: tag name, attributes, direct children in
/// document order, and accumulated character text.
public final class MacXmlElement {
    public var name: String
    public var attributes: [String: String]
    public var children: [MacXmlElement] = []
    public var text: String = ""

    public init(name: String, attributes: [String: String]) {
        self.name = name
        self.attributes = attributes
    }

    /// All descendants (including self) with `tag`, in
    /// document order (trunk `getElementsByTagName`).
    public func allNamed(_ tag: String) -> [MacXmlElement] {
        var out: [MacXmlElement] = []
        if name == tag { out.append(self) }
        for child in children {
            out.append(contentsOf: child.allNamed(tag))
        }
        return out
    }
}

private enum MacColladaXmlParser {
    /// Parse Collada XML bytes into a DOM. Rejects
    /// `<!DOCTYPE` outright (the trunk's
    /// `disallow-doctype-decl`) and never resolves
    /// external entities (`shouldResolveExternalEntities =
    /// false`).
    static func parse(_ bytes: Data) throws -> MacXmlElement {
        let head = String(decoding: bytes.prefix(4096), as: UTF8.self).lowercased()
        if head.contains("<!doctype") {
            throw MacColladaError.message("Invalid Collada (.dae) XML: DOCTYPE declarations are not allowed")
        }
        let parser = XMLParser(data: bytes)
        let delegate = Delegate()
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        guard parser.parse() else {
            let detail = parser.parserError?.localizedDescription ?? "parse error"
            throw MacColladaError.message("Invalid Collada (.dae) XML: \(detail)")
        }
        guard let root = delegate.root else {
            throw MacColladaError.message("Invalid Collada (.dae) XML: empty document")
        }
        return root
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        var root: MacXmlElement?
        private var stack: [MacXmlElement] = []

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String: String] = [:]
        ) {
            let element = MacXmlElement(name: elementName, attributes: attributeDict)
            if let parent = stack.last {
                parent.children.append(element)
            } else {
                root = element
            }
            stack.append(element)
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            stack.last?.text.append(string)
        }

        func parser(
            _ parser: XMLParser,
            didEndElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?
        ) {
            _ = stack.popLast()
        }
    }
}

private extension String {
    func removingPrefix(_ prefix: String) -> String {
        hasPrefix(prefix) ? String(dropFirst(prefix.count)) : self
    }
}
