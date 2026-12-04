import Foundation

// MARK: - LLSD binary encode (mirror cycle 120)
//
// Swift mirror of the trunk's `LlsdBinary.encode` (core/llsd/
// LlsdBinary.kt, blob `cb5b896043111ac82df657755f9b3c7445767588`
// at Android trunk `6bb511b5`) — the encode half only. The
// mesh-upload pipeline needs the binary writer: the LLMesh
// payload is a zlib-deflated binary-LLSD map (see
// `MacMeshUploadEncoder.encodeToLlMesh`), and the macOS shell
// had no LLSD binary writer at all (only LLSD XML, in the
// Omnifilter settings serializer). The parse half is NOT
// mirrored here — the shell never parses binary LLSD yet;
// the upload response is LLSD XML, parsed by the adapter's
// own reader (see `MacAssetUploadSessionAdapter`).
//
// Byte layout (trunk `writeBinary`, unchanged):
//   null    -> '!' | bool -> '1' / '0'
//   Int     -> 'i' + 4-byte big-endian
//   Double  -> 'r' + 8-byte big-endian IEEE 754 bits
//   UUID    -> 'u' + 16 bytes (most-significant first)
//   Data    -> 'b' + 4-byte big-endian length + bytes
//   String  -> 's' + 4-byte big-endian length + UTF-8 bytes
//   Array   -> '[' + 4-byte big-endian count + items + ']'
//   Map     -> '{' + 4-byte big-endian count
//              + ('k' + 4-byte big-endian key length + UTF-8
//                key + value)* + '}'
// Maps keep insertion order (the trunk's `LinkedHashMap`):
// the LLMesh submesh maps MUST list PositionDomain,
// Position, Normal, TexCoord0Domain, TexCoord0,
// TriangleList in that order, and the header MUST list
// version, creator, high_lod in that order — so the map
// case carries an ordered `[(String, MacLlsdValue)]`, not a
// `Dictionary`. No sentinel is written (the trunk's
// `encode` defaults `includeSentinel = false`, and the mesh
// encoder relies on that).
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending): none beyond the
// standard Foundation import; the encoder is pure Swift
// with no framework dependency.

/// One LLSD binary value. Maps are ordered key/value
/// lists — key order is part of the encoding.
public enum MacLlsdValue {
    case nullValue
    case bool(Bool)
    case int(Int)
    case double(Double)
    case uuid(UUID)
    case bytes(Data)
    case string(String)
    case array([MacLlsdValue])
    case map([(String, MacLlsdValue)])
}

public enum MacLlsdBinary {
    /// Serialize one value to binary LLSD (no sentinel).
    public static func encode(_ value: MacLlsdValue) -> Data {
        var out = Data()
        write(value, into: &out)
        return out
    }

    private static func write(_ value: MacLlsdValue, into out: inout Data) {
        switch value {
        case .nullValue:
            out.append(UInt8(ascii: "!"))
        case .bool(let b):
            out.append(UInt8(ascii: b ? "1" : "0"))
        case .int(let v):
            out.append(UInt8(ascii: "i"))
            appendInt32BE(Int32(v), into: &out)
        case .double(let v):
            out.append(UInt8(ascii: "r"))
            appendInt64BE(Int64(bitPattern: v.bitPattern), into: &out)
        case .uuid(let id):
            out.append(UInt8(ascii: "u"))
            // `uuid_t` is already 16 bytes, most-significant
            // first — exactly the trunk's `writeLongBe(msb)` +
            // `writeLongBe(lsb)`.
            var raw = id.uuid
            withUnsafeBytes(of: &raw) { out.append(contentsOf: $0) }
        case .bytes(let data):
            out.append(UInt8(ascii: "b"))
            appendInt32BE(Int32(data.count), into: &out)
            out.append(data)
        case .string(let s):
            let bytes = Data(s.utf8)
            out.append(UInt8(ascii: "s"))
            appendInt32BE(Int32(bytes.count), into: &out)
            out.append(bytes)
        case .array(let items):
            out.append(UInt8(ascii: "["))
            appendInt32BE(Int32(items.count), into: &out)
            for item in items {
                write(item, into: &out)
            }
            out.append(UInt8(ascii: "]"))
        case .map(let pairs):
            out.append(UInt8(ascii: "{"))
            appendInt32BE(Int32(pairs.count), into: &out)
            for (key, element) in pairs {
                let keyBytes = Data(key.utf8)
                out.append(UInt8(ascii: "k"))
                appendInt32BE(Int32(keyBytes.count), into: &out)
                out.append(keyBytes)
                write(element, into: &out)
            }
            out.append(UInt8(ascii: "}"))
        }
    }

    private static func appendInt32BE(_ value: Int32, into out: inout Data) {
        let v = UInt32(bitPattern: value).bigEndian
        withUnsafeBytes(of: v) { out.append(contentsOf: $0) }
    }

    private static func appendInt64BE(_ value: Int64, into out: inout Data) {
        let v = UInt64(bitPattern: value).bigEndian
        withUnsafeBytes(of: v) { out.append(contentsOf: $0) }
    }
}
