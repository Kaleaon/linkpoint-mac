// Mirror cycle 530 — canonical LLWearable v22 codec + slider bounds, macOS leg.
// Origin: Android PR #332 "Unify wearable codecs and avatar_lad.xml
// slider bounds" (merge 629029d6, 9 files +682/-654): one canonical
// LLWearable codec (parse versions 16..22, BOM/trailing-NUL strip,
// optional description without consuming section headers, typed
// permissions/sale_info, insertion-order parameters/textures incl.
// NULL_UUID, serialize v22 with no extra blank line before the
// permissions block, true avatar_lad.xml range floats), deprecated
// wrappers delegating to it, ShapeSliderSpec single canonical
// valueMin/valueMax pair, non-shape sliders hydrated from wireParams
// bounds, editable-first precedence on shared IDs 656/675/676/678,
// type-aware slider lookup.
// Existing macOS coverage credited: cycle 479 MacShapeSaveBakePolicy
// (old duplicate codec: drops NULL_UUID, blank line before
// permissions, sorted %.4f output, opaque permission blocks, any
// version accepted, no description) and cycle 487
// MacShapeEditorPolicy487 (slider bounds conversion). This policy is
// the #332 canonical replacement contract; live call sites still on
// the 479 codec are catch-up, not silently rewired here.
// macOS parameters: Appearance inspector in a resizable window,
// slider + numeric stepper pairs, Cmd-S / Cmd-Shift-S, menu-bar
// items sharing one state. Value types only; no iOS/Android shell
// copied. Policy only. UNVERIFIED-ON-APPLE.

import Foundation

struct MacWearablePermissions530: Equatable {
    static let permTransfer: UInt32 = 0x0000_2000
    static let permModify: UInt32 = 0x0000_4000
    static let permCopy: UInt32 = 0x0000_8000
    static let permMove: UInt32 = 0x0008_0000
    static let permAll: UInt32 = 0x7fff_ffff
    static let permDefaultNextOwner: UInt32 = 0x0008_2000
    static let nullId = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    var version: Int = 0
    var baseMask: UInt32 = MacWearablePermissions530.permAll
    var ownerMask: UInt32 = MacWearablePermissions530.permAll
    var groupMask: UInt32 = 0
    var everyoneMask: UInt32 = 0
    var nextOwnerMask: UInt32 = MacWearablePermissions530.permDefaultNextOwner
    var creatorId: UUID = MacWearablePermissions530.nullId
    var ownerId: UUID = MacWearablePermissions530.nullId
    var lastOwnerId: UUID = MacWearablePermissions530.nullId
    var groupId: UUID = MacWearablePermissions530.nullId

    /// Modify requires PERM_MODIFY in both owner and base masks.
    var isModifiable: Bool {
        ownerMask & Self.permModify != 0 && baseMask & Self.permModify != 0
    }
}

struct MacWearableSaleInfo530: Equatable {
    var version: Int = 0
    var saleType: String = "not"
    var salePrice: Int = 10

    init(version: Int = 0, saleType: String = "not", salePrice: Int = 10) {
        self.version = version
        let trimmed = saleType.trimmingCharacters(in: .whitespacesAndNewlines)
        self.saleType = trimmed.isEmpty ? "not" : trimmed
        // Origin accepts a negative price verbatim; clamped here.
        self.salePrice = max(0, salePrice)
    }
}

struct MacWearableParameter530: Equatable {
    let id: Int
    var value: Float
}

struct MacWearableTexture530: Equatable {
    let teIndex: Int
    var textureId: UUID
}

/// One slider spec with a SINGLE canonical bounds pair. Origin
/// removed the duplicate unpopulated minValue/maxValue fields;
/// valueMin/valueMax are the only avatar_lad.xml bounds carried.
struct MacWearableSliderSpec530: Equatable {
    let id: Int
    let paramIndex: Int
    let label: String
    let category: String
    let defaultNormalized: Double
    let wearableTypeCode: Int
    let wearableParamId: Int
    let valueMin: Double
    let valueMax: Double

    init(id: Int, paramIndex: Int, label: String, category: String,
         defaultNormalized: Double = 0.5, wearableTypeCode: Int = 0,
         wearableParamId: Int? = nil,
         valueMin: Double = 0, valueMax: Double = 1) {
        self.id = id
        self.paramIndex = paramIndex
        self.label = label
        self.category = category
        self.defaultNormalized = defaultNormalized
        self.wearableTypeCode = wearableTypeCode
        self.wearableParamId = wearableParamId ?? id
        self.valueMin = valueMin
        self.valueMax = valueMax
    }

    var isUnitRange: Bool { valueMin == 0 && valueMax == 1 }
}

struct MacWearable530: Equatable {
    var version: Int = MacWearableCodec530.formatVersion
    var name: String = ""
    var description: String = ""
    var permissions = MacWearablePermissions530()
    var saleInfo = MacWearableSaleInfo530()
    var typeCode: Int = 0
    /// Insertion order preserved, unknown IDs retained (origin
    /// LinkedHashMap semantics; the 479 codec sorted instead).
    var parameters: [MacWearableParameter530] = []
    /// NULL_UUID entries retained; filtering them is the baking
    /// call site's job, not the parser's (origin #332).
    var textures: [MacWearableTexture530] = []

    func parameter(id: Int) -> Float? {
        parameters.first { $0.id == id }?.value
    }

    func withParameter(id: Int, value: Float) -> MacWearable530 {
        var copy = self
        if let i = copy.parameters.firstIndex(where: { $0.id == id }) {
            copy.parameters[i].value = value
        } else {
            copy.parameters.append(MacWearableParameter530(id: id, value: value))
        }
        return copy
    }

    func withTexture(teIndex: Int, textureId: UUID) -> MacWearable530 {
        var copy = self
        if let i = copy.textures.firstIndex(where: { $0.teIndex == teIndex }) {
            copy.textures[i].textureId = textureId
        } else {
            copy.textures.append(MacWearableTexture530(teIndex: teIndex,
                                                       textureId: textureId))
        }
        return copy
    }

    func readSliderNormalized(_ spec: MacWearableSliderSpec530) -> Double {
        guard let raw = parameter(id: spec.wearableParamId) else {
            return spec.defaultNormalized
        }
        return MacWearableCodec530.wearableFloatToNormalized(spec, value: Double(raw))
    }

    func withSliderNormalized(_ spec: MacWearableSliderSpec530,
                              normalized: Double) -> MacWearable530 {
        withParameter(id: spec.wearableParamId,
                      value: Float(MacWearableCodec530
                        .normalizedToWearableFloat(spec, normalized: normalized)))
    }

    /// Apply 249-byte visual params onto this wearable with true
    /// bounds; unedited parameters/permissions/textures preserved,
    /// version raised to 22 (origin withVisualParams).
    func withVisualParams(_ visualParams: [UInt8],
                          specs: [MacWearableSliderSpec530]) -> MacWearable530 {
        var copy = self
        copy.version = MacWearableCodec530.formatVersion
        for spec in specs where visualParams.indices.contains(spec.paramIndex) {
            let normalized = MacWearableCodec530.readSlider(visualParams, spec: spec)
            copy = copy.withSliderNormalized(spec, normalized: normalized)
        }
        return copy
    }

    /// Project known sliders onto a 249-byte array. Byte conversion
    /// ROUNDS (origin writeSlider); origin applyToVisualParams
    /// truncated instead — that inconsistency is not copied.
    func applyToVisualParams(base: [UInt8],
                             specs: [MacWearableSliderSpec530]) -> [UInt8] {
        var out = MacWearableCodec530.ensureStandardParamArray(base)
        for spec in specs {
            guard let raw = parameter(id: spec.wearableParamId),
                  out.indices.contains(spec.paramIndex) else { continue }
            let normalized = MacWearableCodec530
                .wearableFloatToNormalized(spec, value: Double(raw))
            out[spec.paramIndex] = MacWearableCodec530.normalizedByte(normalized)
        }
        return out
    }

    /// Canonical v22 text: name line, description line (even when
    /// empty), then tab-indented permissions with NO extra blank
    /// separator line (the 479 codec emitted one).
    func serialize() -> String {
        var out = "LLWearable version \(MacWearableCodec530.formatVersion)\n"
        out += MacWearableCodec530.sanitizeSingleLine(name) + "\n"
        out += MacWearableCodec530.sanitizeSingleLine(description) + "\n"
        out += "\tpermissions \(permissions.version)\n\t{\n"
        out += "\t\tbase_mask\t\(MacWearableCodec530.formatMask(permissions.baseMask))\n"
        out += "\t\towner_mask\t\(MacWearableCodec530.formatMask(permissions.ownerMask))\n"
        out += "\t\tgroup_mask\t\(MacWearableCodec530.formatMask(permissions.groupMask))\n"
        out += "\t\teveryone_mask\t\(MacWearableCodec530.formatMask(permissions.everyoneMask))\n"
        out += "\t\tnext_owner_mask\t\(MacWearableCodec530.formatMask(permissions.nextOwnerMask))\n"
        out += "\t\tcreator_id\t\(permissions.creatorId.uuidString.lowercased())\n"
        out += "\t\towner_id\t\(permissions.ownerId.uuidString.lowercased())\n"
        out += "\t\tlast_owner_id\t\(permissions.lastOwnerId.uuidString.lowercased())\n"
        out += "\t\tgroup_id\t\(permissions.groupId.uuidString.lowercased())\n"
        out += "\t}\n"
        out += "\tsale_info\t\(saleInfo.version)\n\t{\n"
        out += "\t\tsale_type\t\(saleInfo.saleType)\n"
        out += "\t\tsale_price\t\(saleInfo.salePrice)\n"
        out += "\t}\n"
        out += "type \(typeCode)\n"
        out += "parameters \(parameters.count)\n"
        for p in parameters {
            out += "\(p.id) \(MacWearableCodec530.formatParamFloat(p.value))\n"
        }
        out += "textures \(textures.count)\n"
        for t in textures {
            out += "\(t.teIndex) \(t.textureId.uuidString.lowercased())\n"
        }
        return out
    }
}

struct MacWearableParse530: Equatable {
    /// Nil only on a fatal header/version/type failure.
    let wearable: MacWearable530?
    /// Non-fatal data problems. Origin dropped malformed lines,
    /// bad masks and duplicates silently; here the host can warn
    /// before a re-save makes the loss permanent.
    let issues: [String]
}

enum MacWearableCodec530 {
    static let formatVersion = 22
    static let minSupportedVersion = 16
    static let standardParamCount = 249
    /// IDs shared between editable shape sliders and curated
    /// non-shape sliders; editable wins in the flat lookup.
    static let sharedSliderIds = [656, 675, 676, 678]

    // MARK: Slider bounds (single canonical pair)

    static func normalizedToWearableFloat(_ spec: MacWearableSliderSpec530,
                                          normalized: Double) -> Double {
        let span = spec.valueMax - spec.valueMin
        guard span > 0 else { return spec.valueMin }
        // Origin coerceIn lets NaN through into the asset; a
        // non-finite slider falls back to its default here.
        let clamped = normalized.isFinite
            ? min(1, max(0, normalized)) : spec.defaultNormalized
        return spec.valueMin + clamped * span
    }

    static func wearableFloatToNormalized(_ spec: MacWearableSliderSpec530,
                                          value: Double) -> Double {
        let span = spec.valueMax - spec.valueMin
        guard span > 0, value.isFinite else { return spec.defaultNormalized }
        return min(1, max(0, (value - spec.valueMin) / span))
    }

    /// Flat lookup: editable (shape) specs take precedence on
    /// shared IDs (origin SLIDER_BY_ID putIfAbsent, editable first).
    static func sliderById(_ id: Int,
                           editable: [MacWearableSliderSpec530],
                           others: [MacWearableSliderSpec530])
        -> MacWearableSliderSpec530? {
        editable.first { $0.id == id } ?? others.first { $0.id == id }
    }

    /// Type-aware lookup (origin sliderFor): the same ID under a
    /// different wearable type is a different slider.
    static func sliderFor(typeCode: Int, paramId: Int,
                          in specs: [MacWearableSliderSpec530])
        -> MacWearableSliderSpec530? {
        specs.first { $0.wearableTypeCode == typeCode && $0.id == paramId }
    }

    /// Hydrate a curated non-shape slider's true bounds from the
    /// wire-param table. Missing entry keeps the unit range and
    /// reports hydrated=false instead of silently corrupting
    /// non-unit params on save (the #332 bug class).
    static func hydrated(_ spec: MacWearableSliderSpec530,
                         wireBounds: [Int: (min: Double, max: Double)])
        -> (spec: MacWearableSliderSpec530, hydrated: Bool) {
        guard let bounds = wireBounds[spec.id] else { return (spec, false) }
        let copy = MacWearableSliderSpec530(
            id: spec.id, paramIndex: spec.paramIndex, label: spec.label,
            category: spec.category,
            defaultNormalized: spec.defaultNormalized,
            wearableTypeCode: spec.wearableTypeCode,
            wearableParamId: spec.wearableParamId,
            valueMin: bounds.min, valueMax: bounds.max)
        return (copy, true)
    }

    // MARK: Visual-param bytes

    static func readSlider(_ visualParams: [UInt8],
                           spec: MacWearableSliderSpec530) -> Double {
        guard visualParams.indices.contains(spec.paramIndex) else {
            return spec.defaultNormalized
        }
        return Double(visualParams[spec.paramIndex]) / 255.0
    }

    static func normalizedByte(_ normalized: Double) -> UInt8 {
        let clamped = normalized.isFinite ? min(1, max(0, normalized)) : 0.5
        return UInt8((clamped * 255.0).rounded())
    }

    /// Short arrays pad to 249 with neutral 128 (the base
    /// avatar_lad default table is base-owned, U-67); longer
    /// arrays pass through whole (origin behaviour).
    static func ensureStandardParamArray(_ base: [UInt8]) -> [UInt8] {
        if base.count >= standardParamCount { return base }
        return base + [UInt8](repeating: 128,
                              count: standardParamCount - base.count)
    }

    static func createDefault(typeCode: Int, name: String,
                              description: String = "",
                              creatorId: UUID = MacWearablePermissions530.nullId,
                              ownerId: UUID = MacWearablePermissions530.nullId,
                              specs: [MacWearableSliderSpec530],
                              seedVisualParams: [UInt8]? = nil) -> MacWearable530 {
        var wearable = MacWearable530(
            name: name, description: description,
            permissions: MacWearablePermissions530(
                creatorId: creatorId, ownerId: ownerId, lastOwnerId: ownerId),
            typeCode: typeCode)
        for spec in specs {
            let normalized: Double
            if let seed = seedVisualParams, !seed.isEmpty {
                normalized = readSlider(seed, spec: spec)
            } else {
                normalized = spec.defaultNormalized
            }
            wearable = wearable.withSliderNormalized(spec, normalized: normalized)
        }
        return wearable
    }

    // MARK: Formatting

    static func formatMask(_ mask: UInt32) -> String {
        String(format: "%08x", mask)
    }

    /// %.6f with trailing zeros trimmed (origin); non-finite and
    /// zero collapse to "0", tiny magnitudes keep %g form so they
    /// do not round to a false zero.
    static func formatParamFloat(_ value: Float) -> String {
        if !value.isFinite || value == 0 { return "0" }
        let locale = Locale(identifier: "en_US_POSIX")
        if abs(value) < 1e-6 {
            return String(format: "%.6g", locale: locale, Double(value))
        }
        var text = String(format: "%.6f", locale: locale, Double(value))
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return (text == "-0" || text.isEmpty) ? "0" : text
    }

    static func sanitizeSingleLine(_ raw: String) -> String {
        raw.replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\0", with: " ")
    }

    // MARK: Parsing

    static func parse(data: Data) -> MacWearableParse530 {
        var bytes = [UInt8](data)
        if bytes.count >= 3, bytes[0] == 0xef, bytes[1] == 0xbb, bytes[2] == 0xbf {
            bytes.removeFirst(3)
        }
        while bytes.last == 0 { bytes.removeLast() }
        guard !bytes.isEmpty else {
            return MacWearableParse530(wearable: nil, issues: ["emptyPayload"])
        }
        return parse(text: String(decoding: bytes, as: UTF8.self))
    }

    static func parse(text: String) -> MacWearableParse530 {
        var issues: [String] = []
        var cleaned = text
        if cleaned.hasPrefix("\u{feff}") { cleaned.removeFirst() }
        while cleaned.hasSuffix("\0") { cleaned.removeLast() }
        let lines = cleaned
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var idx = 0
        while idx < lines.count,
              lines[idx].trimmingCharacters(in: .whitespaces).isEmpty { idx += 1 }
        guard idx < lines.count else {
            return MacWearableParse530(wearable: nil, issues: ["blankAsset"])
        }
        let header = lines[idx].trimmingCharacters(in: .whitespaces)
        let prefix = "LLWearable version "
        guard header.hasPrefix(prefix),
              let version = Int(header.dropFirst(prefix.count)
                .trimmingCharacters(in: .whitespaces)) else {
            return MacWearableParse530(wearable: nil,
                                       issues: ["invalidHeader:\(header)"])
        }
        guard (minSupportedVersion...formatVersion).contains(version) else {
            return MacWearableParse530(wearable: nil,
                                       issues: ["unsupportedVersion:\(version)"])
        }
        idx += 1

        func isSectionHeader(_ raw: String) -> Bool {
            let t = raw.trimmingCharacters(in: .whitespaces)
            return t.hasPrefix("permissions") || t.hasPrefix("sale_info")
                || t.hasPrefix("type ") || t.hasPrefix("type\t")
                || t.hasPrefix("parameters") || t.hasPrefix("textures")
        }
        // Name and description are optional lines that must not
        // consume a section header (origin #332).
        var name = ""
        var description = ""
        if idx < lines.count, !isSectionHeader(lines[idx]) {
            name = String(lines[idx].reversed().drop(while: { $0 == " " || $0 == "\t" }).reversed())
            idx += 1
        }
        if idx < lines.count, !isSectionHeader(lines[idx]) {
            description = String(lines[idx].reversed().drop(while: { $0 == " " || $0 == "\t" }).reversed())
            idx += 1
        }

        var wearable = MacWearable530(version: version, name: name,
                                      description: description)
        func readBracedBlock() -> [String] {
            while idx < lines.count,
                  lines[idx].trimmingCharacters(in: .whitespaces).isEmpty { idx += 1 }
            if idx < lines.count,
               lines[idx].trimmingCharacters(in: .whitespaces) == "{" { idx += 1 }
            var content: [String] = []
            while idx < lines.count {
                let t = lines[idx].trimmingCharacters(in: .whitespaces)
                idx += 1
                if t == "}" { break }
                if !t.isEmpty { content.append(t) }
            }
            return content
        }
        func tokens(_ line: String) -> [String] {
            line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                .map(String.init)
        }

        while idx < lines.count {
            let trimmed = lines[idx].trimmingCharacters(in: .whitespaces)
            idx += 1
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("permissions") {
                let permVersion = Int(trimmed.dropFirst("permissions".count)
                    .trimmingCharacters(in: .whitespaces)) ?? 0
                wearable.permissions = parsePermissions(
                    version: permVersion, block: readBracedBlock(),
                    issues: &issues)
            } else if trimmed.hasPrefix("sale_info") {
                let saleVersion = Int(trimmed.dropFirst("sale_info".count)
                    .trimmingCharacters(in: .whitespaces)) ?? 0
                wearable.saleInfo = parseSaleInfo(
                    version: saleVersion, block: readBracedBlock(),
                    issues: &issues)
            } else if trimmed.hasPrefix("type ") || trimmed.hasPrefix("type\t") {
                guard let code = Int(trimmed.dropFirst(4)
                    .trimmingCharacters(in: .whitespaces)) else {
                    return MacWearableParse530(
                        wearable: nil, issues: issues + ["invalidType:\(trimmed)"])
                }
                wearable.typeCode = code
            } else if trimmed.hasPrefix("parameters") {
                let declared = Int(trimmed.dropFirst("parameters".count)
                    .trimmingCharacters(in: .whitespaces)) ?? 0
                var read = 0
                while idx < lines.count, read < declared {
                    let line = lines[idx].trimmingCharacters(in: .whitespaces)
                    if line.isEmpty { idx += 1; continue }
                    if line.hasPrefix("textures") { break }
                    let parts = tokens(line)
                    if parts.count >= 2, let id = Int(parts[0]),
                       let value = Float(parts[1]), value.isFinite {
                        if wearable.parameter(id: id) != nil {
                            issues.append("duplicateParameterId:\(id)")
                        }
                        wearable = wearable.withParameter(id: id, value: value)
                    } else {
                        issues.append("malformedParameterLine:\(line)")
                    }
                    idx += 1
                    read += 1
                }
                if read != declared {
                    issues.append("parameterCountMismatch:\(read)/\(declared)")
                }
            } else if trimmed.hasPrefix("textures") {
                let declared = Int(trimmed.dropFirst("textures".count)
                    .trimmingCharacters(in: .whitespaces)) ?? 0
                var read = 0
                while idx < lines.count, read < declared {
                    let line = lines[idx].trimmingCharacters(in: .whitespaces)
                    if line.isEmpty { idx += 1; continue }
                    let parts = tokens(line)
                    if parts.count >= 2, let te = Int(parts[0]),
                       let uuid = UUID(uuidString: parts[1]) {
                        if wearable.textures.contains(where: { $0.teIndex == te }) {
                            issues.append("duplicateTextureIndex:\(te)")
                        }
                        wearable = wearable.withTexture(teIndex: te,
                                                        textureId: uuid)
                    } else {
                        issues.append("malformedTextureLine:\(line)")
                    }
                    idx += 1
                    read += 1
                }
                if read != declared {
                    issues.append("textureCountMismatch:\(read)/\(declared)")
                }
            } else {
                issues.append("unknownSection:\(trimmed)")
            }
        }
        return MacWearableParse530(wearable: wearable, issues: issues)
    }

    private static func parsePermissions(version: Int, block: [String],
                                         issues: inout [String])
        -> MacWearablePermissions530 {
        var perms = MacWearablePermissions530(version: version)
        for line in block {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                .map(String.init)
            guard parts.count >= 2 else { continue }
            let key = parts[0]
            let raw = parts[1]
            func mask(_ assign: (UInt32) -> Void) {
                if let value = UInt32(raw, radix: 16) {
                    assign(value)
                } else {
                    // Origin silently kept PERM_ALL here, widening
                    // rights on a corrupt mask; fail closed to 0.
                    issues.append("invalidMask:\(key)")
                    assign(0)
                }
            }
            func uuid(_ assign: (UUID) -> Void) {
                if let value = UUID(uuidString: raw) {
                    assign(value)
                } else {
                    issues.append("invalidUuid:\(key)")
                }
            }
            switch key {
            case "base_mask": mask { perms.baseMask = $0 }
            case "owner_mask": mask { perms.ownerMask = $0 }
            case "group_mask": mask { perms.groupMask = $0 }
            case "everyone_mask": mask { perms.everyoneMask = $0 }
            case "next_owner_mask": mask { perms.nextOwnerMask = $0 }
            case "creator_id": uuid { perms.creatorId = $0 }
            case "owner_id": uuid { perms.ownerId = $0 }
            case "last_owner_id": uuid { perms.lastOwnerId = $0 }
            case "group_id": uuid { perms.groupId = $0 }
            default: issues.append("unknownPermissionKey:\(key)")
            }
        }
        return perms
    }

    private static func parseSaleInfo(version: Int, block: [String],
                                      issues: inout [String])
        -> MacWearableSaleInfo530 {
        var saleType = "not"
        var salePrice = 10
        for line in block {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                .map(String.init)
            guard parts.count >= 2 else { continue }
            switch parts[0] {
            case "sale_type":
                saleType = parts[1]
                if !["not", "orig", "copy"].contains(saleType) {
                    issues.append("unknownSaleType:\(saleType)")
                }
            case "sale_price":
                if let price = Int(parts[1]) {
                    if price < 0 { issues.append("negativeSalePrice:\(price)") }
                    salePrice = price
                } else {
                    issues.append("invalidSalePrice:\(parts[1])")
                }
            default:
                issues.append("unknownSaleKey:\(parts[0])")
            }
        }
        return MacWearableSaleInfo530(version: version, saleType: saleType,
                                      salePrice: salePrice)
    }
}
