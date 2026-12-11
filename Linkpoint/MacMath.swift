import Foundation

// Mirror cycle 459 (macOS): canonical 3D math, mirroring Android
// PR #116 feature 4ea36fc33a9aefff9769a6c751c0cd491179becc
// "Centralize 3D math helpers in core/scene/Math.kt"
// (core/src/main/kotlin/app/linkpoint/core/scene/Math.kt +
// core/src/test/kotlin/app/linkpoint/core/MathTest.kt).
//
// macOS translation, not an iOS copy: pure value math shared by
// every resizable session window / Filament-Metal surface; no
// touch, safe-area, or lifecycle parameters apply. Types are
// nested under MacMath because mac-seed already carries several
// top-level MacVec3 definitions (CameraPresets, Poser,
// MacPredictiveTexturePreloader) — adding another would collide.
// Existing call sites keep their types; the duplicated helpers
// that match Math.kt semantics exactly now delegate here
// (AuroraAtmosphere.smoothstep, MacMeshUploadEncoder
// .normalizeVec3Array with its +Y fallback preserved).
// Apple proof pending: no Xcode/swiftc in this sandbox,
// UNVERIFIED-ON-APPLE.

enum MacMath {
    struct Vec3: Equatable {
        var x: Float
        var y: Float
        var z: Float
        init(_ x: Float, _ y: Float, _ z: Float) {
            self.x = x; self.y = y; self.z = z
        }
        static let zero = Vec3(0, 0, 0)
        func dot(_ o: Vec3) -> Float { x * o.x + y * o.y + z * o.z }
        func cross(_ o: Vec3) -> Vec3 {
            Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x)
        }
        func length() -> Float { sqrt(dot(self)) }
        // Math.kt: normalized(eps = 1e-12f, fallback = +Z).
        func normalized(eps: Float = 1e-12,
                        fallback: Vec3 = Vec3(0, 0, 1)) -> Vec3 {
            let l = length()
            return l > eps ? Vec3(x / l, y / l, z / l) : fallback
        }
    }

    struct Quat: Equatable {
        var x: Float
        var y: Float
        var z: Float
        var w: Float
        init(_ x: Float, _ y: Float, _ z: Float, _ w: Float) {
            self.x = x; self.y = y; self.z = z; self.w = w
        }
        static let identity = Quat(0, 0, 0, 1)
        // Unit quaternions: conjugate is the inverse (Math.kt).
        func inverse() -> Quat { Quat(-x, -y, -z, w) }
        // Math.kt: normalized(eps = 1e-6f, fallback = IDENTITY).
        func normalized(eps: Float = 1e-6,
                        fallback: Quat = .identity) -> Quat {
            let l = sqrt(x * x + y * y + z * z + w * w)
            return l > eps ? Quat(x / l, y / l, z / l, w / l) : fallback
        }
        static func aroundZ(_ angle: Float) -> Quat {
            Quat(0, 0, sin(angle / 2), cos(angle / 2))
        }
    }

    /// Smooth Hermite interpolation 0...1 across [edge0, edge1],
    /// guarding equal edges (Math.kt smoothstep).
    static func smoothstep(_ edge0: Float, _ edge1: Float,
                           _ x: Float) -> Float {
        if edge0 == edge1 { return x < edge0 ? 0 : 1 }
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// Column-major 4x4 T * R * diag(sx, sy, sz) written into
    /// `out` (must hold >= 16; Kotlin FloatArray(16) default is
    /// the allocating overload below). Returns nothing: Swift
    /// inout replaces Kotlin's return-same-array identity, which
    /// MathTest assertSame pinned — see vectors note.
    static func composeTrsMatrix(
        px: Float, py: Float, pz: Float,
        qx: Float, qy: Float, qz: Float, qw: Float,
        sx: Float, sy: Float, sz: Float,
        into out: inout [Float]
    ) {
        let xx = qx * qx, yy = qy * qy, zz = qz * qz
        let xy = qx * qy, xz = qx * qz, yz = qy * qz
        let wx = qw * qx, wy = qw * qy, wz = qw * qz
        out[0] = (1 - 2 * (yy + zz)) * sx
        out[1] = 2 * (xy + wz) * sx
        out[2] = 2 * (xz - wy) * sx
        out[3] = 0
        out[4] = 2 * (xy - wz) * sy
        out[5] = (1 - 2 * (xx + zz)) * sy
        out[6] = 2 * (yz + wx) * sy
        out[7] = 0
        out[8] = 2 * (xz + wy) * sz
        out[9] = 2 * (yz - wx) * sz
        out[10] = (1 - 2 * (xx + yy)) * sz
        out[11] = 0
        out[12] = px
        out[13] = py
        out[14] = pz
        out[15] = 1
    }

    static func composeTrsMatrix(
        position: Vec3, rotation: Quat,
        sx: Float, sy: Float, sz: Float,
        into out: inout [Float]
    ) {
        composeTrsMatrix(px: position.x, py: position.y, pz: position.z,
                         qx: rotation.x, qy: rotation.y,
                         qz: rotation.z, qw: rotation.w,
                         sx: sx, sy: sy, sz: sz, into: &out)
    }

    static func composeTrsMatrix(
        position: Vec3, rotation: Quat, scale: Float = 1
    ) -> [Float] {
        var out = [Float](repeating: 0, count: 16)
        composeTrsMatrix(position: position, rotation: rotation,
                         sx: scale, sy: scale, sz: scale, into: &out)
        return out
    }

    /// Normalize packed (x, y, z) vectors in place, replacing
    /// near-zero vectors with `fallback` (Math.kt
    /// normalizeVec3Array; trailing partial triple untouched).
    static func normalizeVec3Array(
        _ vectors: inout [Float],
        eps: Float = 1e-12,
        fallback: Vec3 = Vec3(0, 0, 1)
    ) {
        var i = 0
        while i + 2 < vectors.count {
            let x = vectors[i], y = vectors[i + 1], z = vectors[i + 2]
            let len = sqrt(x * x + y * y + z * z)
            if len > eps {
                vectors[i] = x / len
                vectors[i + 1] = y / len
                vectors[i + 2] = z / len
            } else {
                vectors[i] = fallback.x
                vectors[i + 1] = fallback.y
                vectors[i + 2] = fallback.z
            }
            i += 3
        }
    }

    /// Area-weighted smooth vertex normals for triangle indices
    /// over packed positions (Math.kt computeSmoothNormals).
    /// Out-of-range indices are skipped; degenerate vertices take
    /// `fallback`, or the normalized `fallbackNormals` entry
    /// (component-wise defaulting to `fallback`, length floored
    /// at eps) when supplied.
    static func computeSmoothNormals(
        positions: [Float],
        indices: [Int],
        eps: Float = 1e-12,
        fallback: Vec3 = Vec3(0, 0, 1),
        fallbackNormals: [Float]? = nil
    ) -> [Float] {
        let vertexCount = positions.count / 3
        var normals = [Float](repeating: 0, count: positions.count)
        var i = 0
        while i + 2 < indices.count {
            let ia = indices[i], ib = indices[i + 1], ic = indices[i + 2]
            if ia >= 0 && ia < vertexCount
                && ib >= 0 && ib < vertexCount
                && ic >= 0 && ic < vertexCount {
                let a = ia * 3, b = ib * 3, c = ic * 3
                let ux = positions[b] - positions[a]
                let uy = positions[b + 1] - positions[a + 1]
                let uz = positions[b + 2] - positions[a + 2]
                let vx = positions[c] - positions[a]
                let vy = positions[c + 1] - positions[a + 1]
                let vz = positions[c + 2] - positions[a + 2]
                let nx = uy * vz - uz * vy
                let ny = uz * vx - ux * vz
                let nz = ux * vy - uy * vx
                for q in [a, b, c] {
                    normals[q] += nx
                    normals[q + 1] += ny
                    normals[q + 2] += nz
                }
            }
            i += 3
        }
        guard let fallbackNormals else {
            normalizeVec3Array(&normals, eps: eps, fallback: fallback)
            return normals
        }
        func fb(_ k: Int, _ d: Float) -> Float {
            k < fallbackNormals.count ? fallbackNormals[k] : d
        }
        var k = 0
        while k + 2 < normals.count {
            let x = normals[k], y = normals[k + 1], z = normals[k + 2]
            let len = sqrt(x * x + y * y + z * z)
            if len > eps {
                normals[k] = x / len
                normals[k + 1] = y / len
                normals[k + 2] = z / len
            } else {
                let fx = fb(k, fallback.x)
                let fy = fb(k + 1, fallback.y)
                let fz = fb(k + 2, fallback.z)
                let fLen = max(sqrt(fx * fx + fy * fy + fz * fz), eps)
                normals[k] = fx / fLen
                normals[k + 1] = fy / fLen
                normals[k + 2] = fz / fLen
            }
            k += 3
        }
        return normals
    }
}
