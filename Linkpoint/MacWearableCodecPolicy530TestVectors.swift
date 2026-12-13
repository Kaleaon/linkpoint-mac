// Mirror cycle 530 pinned vectors — MacWearableCodecPolicy530.
// Origin PR #332 canonical codec/slider semantics for macOS.
// UNVERIFIED-ON-APPLE (no Xcode here; first run is catch-up G-530-2).

import Foundation

enum MacWearableCodecPolicy530Vectors {
    static func pinnedVectors530() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias C = MacWearableCodec530
        let nullId = MacWearablePermissions530.nullId
        let texId = UUID(uuidString: "11111111-2222-3333-4444-555555555501")!

        // Slider bounds: non-unit + negative ranges, clamping,
        // non-finite fallback (origin NaN passthrough not copied).
        let tall = MacWearableSliderSpec530(
            id: 33, paramIndex: 0, label: "Height", category: "Body",
            defaultNormalized: 0.5, valueMin: -0.5, valueMax: 2.5)
        check("boundsMid", C.normalizedToWearableFloat(tall, normalized: 0.5) == 1.0)
        check("boundsLow", C.normalizedToWearableFloat(tall, normalized: -1) == -0.5)
        check("boundsHigh", C.normalizedToWearableFloat(tall, normalized: 2) == 2.5)
        check("boundsNaN", C.normalizedToWearableFloat(tall, normalized: .nan) == 1.0)
        check("boundsInverse", C.wearableFloatToNormalized(tall, value: 1.0) == 0.5)
        check("boundsInverseClamp", C.wearableFloatToNormalized(tall, value: 99) == 1)
        check("boundsInverseNaN",
              C.wearableFloatToNormalized(tall, value: .nan) == 0.5)
        let flat = MacWearableSliderSpec530(
            id: 1, paramIndex: 1, label: "Flat", category: "Body",
            valueMin: 1, valueMax: 1)
        check("boundsFlatForward",
              C.normalizedToWearableFloat(flat, normalized: 0.5) == 1)
        check("boundsFlatInverse",
              C.wearableFloatToNormalized(flat, value: 1) == 0.5)

        // Shared-ID precedence + type-aware lookup + hydration.
        let editable = MacWearableSliderSpec530(
            id: 656, paramIndex: 10, label: "Shape656", category: "Body")
        let other = MacWearableSliderSpec530(
            id: 656, paramIndex: 20, label: "Cloth656", category: "Shirt Fit",
            wearableTypeCode: 4, valueMin: 0, valueMax: 3)
        check("sharedIds", C.sharedSliderIds == [656, 675, 676, 678])
        check("editablePrecedence",
              C.sliderById(656, editable: [editable], others: [other])?.label
                == "Shape656")
        check("typeAwareLookup",
              C.sliderFor(typeCode: 4, paramId: 656, in: [editable, other])?.label
                == "Cloth656")
        check("typeAwareMiss",
              C.sliderFor(typeCode: 9, paramId: 656, in: [editable, other]) == nil)
        let rawSkin = MacWearableSliderSpec530(
            id: 110, paramIndex: 30, label: "Skin Color",
            category: "Skin Pigment", wearableTypeCode: 1)
        let hydrated = C.hydrated(rawSkin, wireBounds: [110: (min: -1, max: 1)])
        check("hydratedBounds", hydrated.hydrated
              && hydrated.spec.valueMin == -1 && hydrated.spec.valueMax == 1)
        let unhydrated = C.hydrated(rawSkin, wireBounds: [:])
        check("unhydratedFlagged", !unhydrated.hydrated && unhydrated.spec.isUnitRange)

        // Canonical serialize: no blank line before permissions,
        // description line present, insertion order, NULL_UUID kept.
        var wearable = MacWearable530(name: "My Shape", description: "desc",
                                      typeCode: 0)
        wearable = wearable.withParameter(id: 33, value: 1.25)
        wearable = wearable.withParameter(id: 10, value: 0.5)
        wearable = wearable.withParameter(id: 33, value: 1.5)
        wearable = wearable.withTexture(teIndex: 0, textureId: nullId)
        wearable = wearable.withTexture(teIndex: 1, textureId: texId)
        let text = wearable.serialize()
        check("serializeHeader", text.hasPrefix("LLWearable version 22\nMy Shape\ndesc\n\tpermissions 0\n"))
        check("serializeNoBlank", !text.contains("\n\n"))
        check("serializeOrder", text.contains("parameters 2\n33 1.5\n10 0.5\n"))
        check("serializeNullTexture",
              text.contains("textures 2\n0 00000000-0000-0000-0000-000000000000\n"))
        check("serializeMasks", text.contains("\t\tbase_mask\t7fffffff\n")
              && text.contains("\t\tnext_owner_mask\t00082000\n"))
        check("serializeSale", text.contains("\t\tsale_type\tnot\n\t\tsale_price\t10\n"))
        check("modifiableDefault", wearable.permissions.isModifiable)

        // Round trip preserves everything, no issues.
        let roundTrip = C.parse(text: text)
        check("roundTripClean", roundTrip.issues.isEmpty)
        check("roundTripEqual", roundTrip.wearable == wearable)

        // Parse: BOM + trailing NUL + CRLF, v16 accepted, v15/v23
        // rejected, description not consuming section headers.
        var payload = Data([0xef, 0xbb, 0xbf])
        payload.append(Data(text.replacingOccurrences(of: "\n", with: "\r\n").utf8))
        payload.append(Data([0, 0]))
        check("parseBomNulCrlf", C.parse(data: payload).wearable == wearable)
        let v16 = C.parse(text: text.replacingOccurrences(
            of: "version 22", with: "version 16"))
        check("parseV16", v16.wearable?.version == 16)
        check("parseV15Rejected", C.parse(text: text.replacingOccurrences(
            of: "version 22", with: "version 15")).wearable == nil)
        check("parseV23Rejected", C.parse(text: text.replacingOccurrences(
            of: "version 22", with: "version 23")).wearable == nil)
        let noDesc = C.parse(text: "LLWearable version 22\nSolo\n\tpermissions 0\n\t{\n\t}\ntype 0\nparameters 0\ntextures 0\n")
        check("parseNoDescription", noDesc.wearable?.name == "Solo"
              && noDesc.wearable?.description == "")
        let noName = C.parse(text: "LLWearable version 22\ntype 0\nparameters 0\ntextures 0\n")
        check("parseNoName", noName.wearable?.name == ""
              && noName.wearable?.typeCode == 0)
        check("parseBlank", C.parse(text: "  \n").wearable == nil)
        check("parseBadHeader", C.parse(text: "hello\n").wearable == nil)

        // Defects surfaced, not silent: malformed/duplicate lines,
        // count mismatch, bad mask fails closed, bad sale price.
        let messy = C.parse(text: """
            LLWearable version 22
            Messy

            \tpermissions 0
            \t{
            \t\tbase_mask\tzzzz
            \t\towner_mask\t00004000
            \t}
            \tsale_info\t0
            \t{
            \t\tsale_type\tbogus
            \t\tsale_price\t-5
            \t}
            type 0
            parameters 3
            33 1.0
            33 2.0
            junk line
            textures 1
            0 not-a-uuid
            """)
        check("messyIssues", messy.issues.contains("invalidMask:base_mask")
              && messy.issues.contains("duplicateParameterId:33")
              && messy.issues.contains("malformedParameterLine:junk line")
              && messy.issues.contains("malformedTextureLine:0 not-a-uuid")
              && messy.issues.contains("unknownSaleType:bogus")
              && messy.issues.contains("negativeSalePrice:-5"))
        check("messyMaskFailClosed",
              messy.wearable?.permissions.baseMask == 0
              && messy.wearable?.permissions.isModifiable == false)
        check("messyPriceClamped", messy.wearable?.saleInfo.salePrice == 0)
        check("messyDupeKeepsPosition",
              messy.wearable?.parameters.map(\.id) == [33]
              && messy.wearable?.parameter(id: 33) == 2.0)

        // Float/mask formatting.
        check("formatZero", C.formatParamFloat(0) == "0")
        check("formatNegZero", C.formatParamFloat(-0.0) == "0")
        check("formatTrim", C.formatParamFloat(1.25) == "1.25")
        check("formatSix", C.formatParamFloat(0.1234567) == "0.123457")
        check("formatTiny", C.formatParamFloat(1e-7) != "0")
        check("formatNonFinite", C.formatParamFloat(.infinity) == "0")
        check("formatMask", C.formatMask(0x82000) == "00082000")

        // Visual params: read/write rounding, 249 padding,
        // with/apply round trip through true bounds.
        check("byteRound", C.normalizedByte(0.5) == 128)
        check("byteClamp", C.normalizedByte(2) == 255
              && C.normalizedByte(-1) == 0)
        check("ensure249", C.ensureStandardParamArray([1, 2]).count == 249)
        check("ensureLonger", C.ensureStandardParamArray(
            [UInt8](repeating: 7, count: 300)).count == 300)
        var seed = [UInt8](repeating: 128, count: 249)
        seed[0] = 255
        let created = C.createDefault(typeCode: 0, name: "New Shape",
                                      specs: [tall], seedVisualParams: seed)
        check("createDefaultSeed", created.parameter(id: 33) == 2.5)
        check("readSliderDefault",
              created.readSliderNormalized(
                MacWearableSliderSpec530(id: 99, paramIndex: 5, label: "X",
                                         category: "Body")) == 0.5)
        let applied = created.applyToVisualParams(
            base: [UInt8](repeating: 0, count: 249), specs: [tall])
        check("applyVisualParams", applied[0] == 255 && applied[1] == 0)
        let merged = wearable.withVisualParams(seed, specs: [tall])
        check("withVisualParams", merged.version == 22
              && merged.parameter(id: 33) == 2.5
              && merged.parameter(id: 10) == 0.5)

        return failures
    }
}
