import Foundation

// MARK: - Mesh asset diagnostics (mirror cycle 120)
//
// Swift mirror of the trunk's `MeshAssetDiagnostics`
// (core/diagnostics/MeshAssetDiagnostics.kt at Android
// trunk `6bb511b5`) — the `analyzeFace` + `analyzeAsset`
// half only. The scene scanner (`scanSceneAndLoadedAssets`)
// and the markdown report builder are NOT mirrored: they
// need a live `SceneStore` / `MeshFetcher` / `SculptFetcher`,
// which the macOS shell does not have yet (O-UPL-3) — the
// upload pipeline calls `analyzeAsset` directly on the
// converted model's faces, exactly as the trunk's
// `ColladaToGltfConverter` and `AssetUploadLogic` do.
//
// Thresholds (unchanged from the trunk — a vector checks
// each one):
//   * winding mismatch: stored-normal sum vs geometric
//     face normal, dot < -0.15
//   * inward centroid: triangle normal vs radial outward
//     direction from the mesh centroid, dot < -0.15
//   * reversed normals flagged when the effective ratio
//     (max(winding, inward) if inward > 0.75, else winding)
//     exceeds 0.25
//   * inverted UVs flagged when the negative-signed-area
//     fraction exceeds 0.50
//   * degenerate triangle: geometric normal length <= 1e-10
//     or non-finite; zero-area UV: |signed area| <= 1e-8 or
//     non-finite; zero/NaN normal: squared length < 1e-6;
//     extreme UV: |u| or |v| > 100
//   * negative bind-shape / inverse-bind determinant:
//     < -1e-6

/// The asset kind under diagnosis (trunk
/// `MeshAssetSourceKind`, labels unchanged).
public enum MacMeshAssetSourceKind: String, Equatable {
    case llmesh = "LLMesh Asset"
    case sculpt = "Sculpt Map"
    case primVolume = "Procedural Prim"
    case avatarBody = "Avatar Body Rig"
}

/// One anomaly class (trunk `MeshAnomalyType`, labels
/// unchanged).
public enum MacMeshAnomalyType: String, Equatable, CaseIterable {
    case reversedNormals = "Reversed Normals / Winding"
    case degenerateNormals = "Zero or Non-Finite Normals"
    case invertedUvCoords = "Inverted UV Winding (Mirrored UVs)"
    case outOfRangeUvs = "Non-Finite or Extreme UV Coordinates"
    case negativeObjectScale = "Negative Object Scale"
    case negativeBindShapeDeterminant = "Negative Bind-Shape Matrix Scale"
    case negativeInverseBindDeterminant = "Negative Joint Inverse-Bind Scale"
    case negativeTextureEntryRepeats = "Inverted TextureEntry UV Repeats"
}

/// One face of a mesh under diagnosis (trunk `MeshFace`:
/// the face index plus the model's position / normal / UV /
/// index arrays).
public struct MacMeshFace: Equatable {
    public var faceIndex: Int
    public var positions: [Float]
    public var normals: [Float]
    public var uvs: [Float]
    public var indices: [Int]

    public init(faceIndex: Int, positions: [Float], normals: [Float], uvs: [Float], indices: [Int]) {
        self.faceIndex = faceIndex
        self.positions = positions
        self.normals = normals
        self.uvs = uvs
        self.indices = indices
    }

    public var vertexCount: Int { positions.count / 3 }
}

/// Per-face metadata (trunk `MeshFaceMetadataReport`,
/// unchanged).
public struct MacMeshFaceMetadataReport: Equatable {
    public var faceIndex: Int
    public var vertexCount: Int
    public var triangleCount: Int
    public var degenerateTriangleCount: Int
    public var boundsMin: [Float]
    public var boundsMax: [Float]
    public var uvMin: [Float]
    public var uvMax: [Float]
    public var windingMismatchTriangleCount: Int
    public var inwardCentroidTriangleCount: Int
    public var reversedNormalRatio: Float
    public var zeroOrNaNNormalCount: Int
    public var invertedUvTriangleCount: Int
    public var zeroAreaUvTriangleCount: Int
    public var invertedUvRatio: Float
    public var nonFiniteOrExtremeUvCount: Int

    /// Flagged when the effective reversed-normal ratio
    /// exceeds 0.25 (trunk `hasReversedNormals`).
    public var hasReversedNormals: Bool { reversedNormalRatio > 0.25 }

    /// Flagged when the inverted-UV fraction exceeds 0.50
    /// (trunk `hasInvertedUvs`).
    public var hasInvertedUvs: Bool { invertedUvRatio > 0.50 }
}

/// Rig skin data for the determinant checks (trunk
/// `LlMesh.MeshSkin` reduced to the fields `analyzeAsset`
/// reads: the 4x4 bind-shape matrix, one 4x4 inverse-bind
/// matrix per joint, joint names, unknown joints).
public struct MacMeshSkin: Equatable {
    public var bindShape: [Float]
    public var inverseBind: [[Float]]
    public var jointNames: [String]
    public var unknownJoints: [String]

    public init(bindShape: [Float], inverseBind: [[Float]], jointNames: [String], unknownJoints: [String] = []) {
        self.bindShape = bindShape
        self.inverseBind = inverseBind
        self.jointNames = jointNames
        self.unknownJoints = unknownJoints
    }
}

/// The per-asset report (trunk
/// `MeshAssetDiagnosticReport`, unchanged).
public struct MacMeshAssetDiagnosticReport: Equatable {
    public var assetId: String
    public var name: String
    public var sourceKind: MacMeshAssetSourceKind
    public var lod: String
    public var localId: Int64?
    public var objectScale: (Float, Float, Float)
    public var hasNegativeObjectScale: Bool
    public var bindShapeDeterminant: Float?
    public var negativeInverseBindJoints: [String]
    public var unknownRigJoints: [String]
    public var sculptMirrored: Bool
    public var sculptInverted: Bool
    public var negativeTextureRepeatFaces: [Int]
    public var totalVertices: Int
    public var totalTriangles: Int
    public var faceReports: [MacMeshFaceMetadataReport]
    public var anomalies: [MacMeshAnomalyType]
    public var summaryMessage: String

    public var isHealthy: Bool { anomalies.isEmpty }

    public var hasReversedNormals: Bool {
        anomalies.contains(.reversedNormals) || anomalies.contains(.degenerateNormals)
    }

    public var hasInvertedUvs: Bool {
        anomalies.contains(.invertedUvCoords) || anomalies.contains(.outOfRangeUvs)
            || anomalies.contains(.negativeTextureEntryRepeats)
    }

    // Equatable by hand: the tuple field has no synthesized
    // conformance.
    public static func == (lhs: MacMeshAssetDiagnosticReport, rhs: MacMeshAssetDiagnosticReport) -> Bool {
        lhs.assetId == rhs.assetId && lhs.name == rhs.name && lhs.sourceKind == rhs.sourceKind
            && lhs.lod == rhs.lod && lhs.localId == rhs.localId
            && lhs.objectScale == rhs.objectScale
            && lhs.hasNegativeObjectScale == rhs.hasNegativeObjectScale
            && lhs.bindShapeDeterminant == rhs.bindShapeDeterminant
            && lhs.negativeInverseBindJoints == rhs.negativeInverseBindJoints
            && lhs.unknownRigJoints == rhs.unknownRigJoints
            && lhs.sculptMirrored == rhs.sculptMirrored
            && lhs.sculptInverted == rhs.sculptInverted
            && lhs.negativeTextureRepeatFaces == rhs.negativeTextureRepeatFaces
            && lhs.totalVertices == rhs.totalVertices
            && lhs.totalTriangles == rhs.totalTriangles
            && lhs.faceReports == rhs.faceReports
            && lhs.anomalies == rhs.anomalies
            && lhs.summaryMessage == rhs.summaryMessage
    }
}

public enum MacMeshAssetDiagnostics {
    /// Upper-left 3x3 determinant of a 16-float
    /// column-major 4x4 matrix (trunk
    /// `determinant3x3FromMat4`, unchanged). A negative
    /// value means the transform contains an odd number of
    /// negative scale axes (reflection / inside-out flip).
    public static func determinant3x3FromMat4(_ m: [Float]) -> Float {
        guard m.count >= 11 else { return 1 }
        let m00 = m[0], m01 = m[4], m02 = m[8]
        let m10 = m[1], m11 = m[5], m12 = m[9]
        let m20 = m[2], m21 = m[6], m22 = m[10]
        return m00 * (m11 * m22 - m12 * m21)
            - m01 * (m10 * m22 - m12 * m20)
            + m02 * (m10 * m21 - m11 * m20)
    }

    /// Analyze a single face for normal orientation,
    /// winding consistency, and UV coordinate integrity
    /// (trunk `analyzeFace`, unchanged).
    public static func analyzeFace(
        _ face: MacMeshFace,
        meshCentroid: (Float, Float, Float)? = nil
    ) -> MacMeshFaceMetadataReport {
        let vCount = face.vertexCount
        let pos = face.positions
        let nrm = face.normals
        let uvs = face.uvs
        let idx = face.indices

        var bMin: [Float] = [.infinity, .infinity, .infinity]
        var bMax: [Float] = [-.infinity, -.infinity, -.infinity]
        var uMin: [Float] = [.infinity, .infinity]
        var uMax: [Float] = [-.infinity, -.infinity]

        var zeroOrNaNNormals = 0
        var nonFiniteOrExtremeUvs = 0
        var cx: Float = 0, cy: Float = 0, cz: Float = 0

        for v in 0..<vCount {
            let px = pos[v * 3], py = pos[v * 3 + 1], pz = pos[v * 3 + 2]
            if px.isFinite && py.isFinite && pz.isFinite {
                if px < bMin[0] { bMin[0] = px }
                if py < bMin[1] { bMin[1] = py }
                if pz < bMin[2] { bMin[2] = pz }
                if px > bMax[0] { bMax[0] = px }
                if py > bMax[1] { bMax[1] = py }
                if pz > bMax[2] { bMax[2] = pz }
                cx += px; cy += py; cz += pz
            }

            if v * 3 + 2 < nrm.count {
                let nx = nrm[v * 3], ny = nrm[v * 3 + 1], nz = nrm[v * 3 + 2]
                if !nx.isFinite || !ny.isFinite || !nz.isFinite {
                    zeroOrNaNNormals += 1
                } else {
                    let lenSq = nx * nx + ny * ny + nz * nz
                    if lenSq < 1e-6 { zeroOrNaNNormals += 1 }
                }
            } else {
                zeroOrNaNNormals += 1
            }

            if v * 2 + 1 < uvs.count {
                let u = uvs[v * 2], w = uvs[v * 2 + 1]
                if !u.isFinite || !w.isFinite || abs(u) > 100 || abs(w) > 100 {
                    nonFiniteOrExtremeUvs += 1
                } else {
                    if u < uMin[0] { uMin[0] = u }
                    if w < uMin[1] { uMin[1] = w }
                    if u > uMax[0] { uMax[0] = u }
                    if w > uMax[1] { uMax[1] = w }
                }
            }
        }

        if vCount == 0 {
            bMin = [0, 0, 0]; bMax = [0, 0, 0]
            uMin = [0, 0]; uMax = [0, 0]
        } else {
            cx /= Float(vCount); cy /= Float(vCount); cz /= Float(vCount)
        }
        let refCx = meshCentroid?.0 ?? cx
        let refCy = meshCentroid?.1 ?? cy
        let refCz = meshCentroid?.2 ?? cz

        let triCount = idx.count / 3
        var degenerateTris = 0
        var windingMismatchTris = 0
        var inwardCentroidTris = 0
        var radialCheckedTris = 0
        var invertedUvTris = 0
        var zeroAreaUvTris = 0

        var t = 0
        while t + 2 < idx.count {
            let i0 = idx[t], i1 = idx[t + 1], i2 = idx[t + 2]
            t += 3
            guard (0..<vCount).contains(i0), (0..<vCount).contains(i1), (0..<vCount).contains(i2) else {
                degenerateTris += 1
                continue
            }
            let ax = pos[i0 * 3], ay = pos[i0 * 3 + 1], az = pos[i0 * 3 + 2]
            let bx = pos[i1 * 3], by = pos[i1 * 3 + 1], bz = pos[i1 * 3 + 2]
            let dx = pos[i2 * 3], dy = pos[i2 * 3 + 1], dz = pos[i2 * 3 + 2]

            let abx = bx - ax, aby = by - ay, abz = bz - az
            let acx = dx - ax, acy = dy - ay, acz = dz - az
            let gnx = aby * acz - abz * acy
            let gny = abz * acx - abx * acz
            let gnz = abx * acy - aby * acx
            let gLen = sqrt(gnx * gnx + gny * gny + gnz * gnz)
            if gLen <= 1e-10 || !gLen.isFinite {
                degenerateTris += 1
            } else {
                let ngX = gnx / gLen, ngY = gny / gLen, ngZ = gnz / gLen
                if i0 * 3 + 2 < nrm.count && i1 * 3 + 2 < nrm.count && i2 * 3 + 2 < nrm.count {
                    let snx = nrm[i0 * 3] + nrm[i1 * 3] + nrm[i2 * 3]
                    let sny = nrm[i0 * 3 + 1] + nrm[i1 * 3 + 1] + nrm[i2 * 3 + 1]
                    let snz = nrm[i0 * 3 + 2] + nrm[i1 * 3 + 2] + nrm[i2 * 3 + 2]
                    let sLen = sqrt(snx * snx + sny * sny + snz * snz)
                    if sLen > 1e-6 {
                        let nsX = snx / sLen, nsY = sny / sLen, nsZ = snz / sLen
                        let windingDot = nsX * ngX + nsY * ngY + nsZ * ngZ
                        if windingDot < -0.15 {
                            windingMismatchTris += 1
                        }
                        let tcx = (ax + bx + dx) / 3 - refCx
                        let tcy = (ay + by + dy) / 3 - refCy
                        let tcz = (az + bz + dz) / 3 - refCz
                        let rLen = sqrt(tcx * tcx + tcy * tcy + tcz * tcz)
                        if rLen > 1e-4 {
                            radialCheckedTris += 1
                            let radialDot = (tcx * nsX + tcy * nsY + tcz * nsZ) / rLen
                            if radialDot < -0.15 {
                                inwardCentroidTris += 1
                            }
                        }
                    }
                }
            }

            if i0 * 2 + 1 < uvs.count && i1 * 2 + 1 < uvs.count && i2 * 2 + 1 < uvs.count {
                let u0 = uvs[i0 * 2], v0 = uvs[i0 * 2 + 1]
                let u1 = uvs[i1 * 2], v1 = uvs[i1 * 2 + 1]
                let u2 = uvs[i2 * 2], v2 = uvs[i2 * 2 + 1]
                let uvCross = (u1 - u0) * (v2 - v0) - (v1 - v0) * (u2 - u0)
                if abs(uvCross) <= 1e-8 || !uvCross.isFinite {
                    zeroAreaUvTris += 1
                } else if uvCross < 0 {
                    invertedUvTris += 1
                }
            }
        }

        let validTris = max(triCount - degenerateTris, 1)
        let windingMismatchRatio = Float(windingMismatchTris) / Float(validTris)
        let inwardRatio = radialCheckedTris > 0
            ? Float(inwardCentroidTris) / Float(radialCheckedTris) : 0
        // Flag reversed normals if stored normals oppose
        // triangle winding OR if the majority (>75%) of
        // triangles point inward toward the centroid (when
        // both winding and normals were flipped together).
        let effectiveReversedNormalRatio = inwardRatio > 0.75
            ? max(windingMismatchRatio, inwardRatio) : windingMismatchRatio

        let validUvTris = max(triCount - zeroAreaUvTris, 1)
        let invertedUvRatio = triCount > zeroAreaUvTris
            ? Float(invertedUvTris) / Float(validUvTris) : 0

        if !uMin[0].isFinite { uMin = [0, 0]; uMax = [0, 0] }

        return MacMeshFaceMetadataReport(
            faceIndex: face.faceIndex,
            vertexCount: vCount,
            triangleCount: triCount,
            degenerateTriangleCount: degenerateTris,
            boundsMin: bMin,
            boundsMax: bMax,
            uvMin: uMin,
            uvMax: uMax,
            windingMismatchTriangleCount: windingMismatchTris,
            inwardCentroidTriangleCount: inwardCentroidTris,
            reversedNormalRatio: effectiveReversedNormalRatio,
            zeroOrNaNNormalCount: zeroOrNaNNormals,
            invertedUvTriangleCount: invertedUvTris,
            zeroAreaUvTriangleCount: zeroAreaUvTris,
            invertedUvRatio: invertedUvRatio,
            nonFiniteOrExtremeUvCount: nonFiniteOrExtremeUvs)
    }

    /// Analyze any multi-face 3D asset (trunk
    /// `analyzeAsset`, unchanged). `negativeTextureRepeatFaces`
    /// is the caller-supplied list of face indices whose
    /// TextureEntry repeats are negative (the trunk reads
    /// them from the `TextureEntry` itself; the shell has no
    /// TextureEntry type yet, so the caller passes the list).
    public static func analyzeAsset(
        assetId: String,
        name: String,
        sourceKind: MacMeshAssetSourceKind,
        lod: String,
        faces: [MacMeshFace],
        skin: MacMeshSkin? = nil,
        localId: Int64? = nil,
        objectScale: (Float, Float, Float) = (1, 1, 1),
        negativeTextureRepeatFaces: [Int] = [],
        sculptType: Int = 0
    ) -> MacMeshAssetDiagnosticReport {
        var sumX: Float = 0, sumY: Float = 0, sumZ: Float = 0
        var totalVerts = 0
        for face in faces {
            for v in 0..<face.vertexCount {
                let px = face.positions[v * 3], py = face.positions[v * 3 + 1], pz = face.positions[v * 3 + 2]
                if px.isFinite && py.isFinite && pz.isFinite {
                    sumX += px; sumY += py; sumZ += pz
                    totalVerts += 1
                }
            }
        }
        let centroid: (Float, Float, Float)? = totalVerts > 0
            ? (sumX / Float(totalVerts), sumY / Float(totalVerts), sumZ / Float(totalVerts))
            : nil

        let faceReports = faces.map { analyzeFace($0, meshCentroid: centroid) }
        let totalTriangles = faceReports.reduce(0) { $0 + $1.triangleCount }

        let hasNegativeScale = objectScale.0 <= 0 || objectScale.1 <= 0 || objectScale.2 <= 0
        let bindDet = skin.map { determinant3x3FromMat4($0.bindShape) }
        var negInvBindJoints: [String] = []
        if let skin {
            for i in skin.jointNames.indices {
                guard let m = skin.inverseBind[safe: i] else { continue }
                if determinant3x3FromMat4(m) < -1e-6 {
                    negInvBindJoints.append(skin.jointNames[i])
                }
            }
        }

        var anomalies: [MacMeshAnomalyType] = []
        if faceReports.contains(where: { $0.hasReversedNormals }) {
            anomalies.append(.reversedNormals)
        }
        if faceReports.contains(where: { $0.zeroOrNaNNormalCount > 0 }) {
            anomalies.append(.degenerateNormals)
        }
        if faceReports.contains(where: { $0.hasInvertedUvs }) {
            anomalies.append(.invertedUvCoords)
        }
        if faceReports.contains(where: { $0.nonFiniteOrExtremeUvCount > 0 }) {
            anomalies.append(.outOfRangeUvs)
        }
        if hasNegativeScale {
            anomalies.append(.negativeObjectScale)
        }
        if let bindDet, bindDet < -1e-6 {
            anomalies.append(.negativeBindShapeDeterminant)
        }
        if !negInvBindJoints.isEmpty {
            anomalies.append(.negativeInverseBindDeterminant)
        }
        if !negativeTextureRepeatFaces.isEmpty {
            anomalies.append(.negativeTextureEntryRepeats)
        }

        let summary = anomalies.isEmpty
            ? "OK · \(faces.count) face(s), \(totalVerts) verts, \(totalTriangles) tris — normals outward, UVs consistent, positive scale"
            : anomalies.map { $0.rawValue }.joined(separator: " · ")

        return MacMeshAssetDiagnosticReport(
            assetId: assetId,
            name: name,
            sourceKind: sourceKind,
            lod: lod,
            localId: localId,
            objectScale: objectScale,
            hasNegativeObjectScale: hasNegativeScale,
            bindShapeDeterminant: bindDet,
            negativeInverseBindJoints: negInvBindJoints,
            unknownRigJoints: skin?.unknownJoints ?? [],
            sculptMirrored: (sculptType & 0x80) != 0,
            sculptInverted: (sculptType & 0x40) != 0,
            negativeTextureRepeatFaces: negativeTextureRepeatFaces,
            totalVertices: totalVerts,
            totalTriangles: totalTriangles,
            faceReports: faceReports,
            anomalies: anomalies,
            summaryMessage: summary)
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
