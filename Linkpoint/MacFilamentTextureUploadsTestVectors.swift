import Foundation

// MARK: - Mirror cycle 439 vectors (Android PR58)
//
// Pinned checks for MacFilamentTextureUploads.swift, mirroring
// Android's FilamentDeprecationGuardTest (2 tests) plus the
// upload-seam and lifecycle contracts. Run from a test target /
// debug menu on Apple hardware — pinned, not executed on the
// build VM (no Swift toolchain / Xcode here).

enum MacFilamentTextureUploadsTestVectors {
    static func checkAll() -> Bool {
        pinnedVectors439().allSatisfy { $0 }
    }

    static func pinnedVectors439() -> [Bool] {
        var checks: [Bool] = []

        // 1. Three overloads, exact Android parameter order.
        checks.append(MacTextureUploadOverload.allCases.count == 3)
        checks.append(MacTextureUploadOverload.full2D.parameterNames
            == ["engine", "level", "buffer", "format", "type"])
        checks.append(MacTextureUploadOverload.subRectangle.parameterNames
            == ["engine", "level", "xOffset", "yOffset",
                "width", "height", "buffer", "format", "type"])
        checks.append(
            MacTextureUploadOverload.sliceOrCubemapFace.parameterNames
            == ["engine", "level", "xOffset", "yOffset", "zOffset",
                "width", "height", "depth", "buffer", "format",
                "type"])

        // 2. Seven call sites: 3 GpuTextures, 2 Materials,
        //    1 ReflectionsManager, 1 Terrain; formats/types exact.
        let sites = MacFilamentTextureUploads.callSites
        checks.append(sites.count == 7)
        checks.append(sites.map { $0.androidFile } == [
            "GpuTextures.kt", "GpuTextures.kt", "GpuTextures.kt",
            "Materials.kt", "Materials.kt",
            "ReflectionsManager.kt", "Terrain.kt",
        ])
        checks.append(sites.map { $0.overload } == [
            .subRectangle, .full2D, .full2D, .full2D,
            .sliceOrCubemapFace, .sliceOrCubemapFace, .full2D,
        ])
        checks.append(sites[5].format == .rgb
            && sites[5].type == .uint10f11f11fRev
            && sites[5].type.rawValue == "UINT_10F_11F_11F_REV")
        checks.append(sites[6].format == .r && sites[6].type == .ubyte)
        checks.append(sites[0].format == .rgba)

        // 3. Tone-mapper mapping, NEUTRAL -> Linear included.
        checks.append(MacFilamentToneMapper(curve: .linear) == .linear)
        checks.append(MacFilamentToneMapper(curve: .neutral) == .linear)
        checks.append(MacFilamentToneMapper(curve: .aces) == .aces)
        checks.append(MacFilamentToneMapper(curve: .filmic) == .filmic)
        checks.append(MacFilamentToneMapper.linear.rawValue
            == "ToneMapper.Linear")

        // 4. Replace plan, single view (Android shape): build,
        //    assign, destroy old, enable post-processing.
        checks.append(MacColorGradingLifecycle.replacePlan(
            curve: .neutral, viewCount: 1, hasOldGrading: true) == [
            .buildGrading(.linear), .assignGradingToView(0),
            .destroyOldGrading, .enablePostProcessing,
        ])
        // 5. Replace plan, three macOS windows: every view moves
        //    to the new grading before the old one is destroyed;
        //    no old grading -> no destroy step.
        checks.append(MacColorGradingLifecycle.replacePlan(
            curve: .aces, viewCount: 3, hasOldGrading: false) == [
            .buildGrading(.aces), .assignGradingToView(0),
            .assignGradingToView(1), .assignGradingToView(2),
            .enablePostProcessing,
        ])
        // 6. Disable plan: clear all views, then destroy.
        checks.append(MacColorGradingLifecycle.disablePlan(
            viewCount: 2, hasOldGrading: true) == [
            .clearGradingFromView(0), .clearGradingFromView(1),
            .destroyOldGrading,
        ])
        // 7. Destroy plan: clear < destroyGrading < destroyView,
        //    per window.
        checks.append(MacColorGradingLifecycle.destroyPlan(
            viewCount: 2, hasAppliedGrading: true) == [
            .clearGradingFromView(0), .clearGradingFromView(1),
            .destroyAppliedGrading,
            .destroyView(0), .destroyView(1),
        ])

        // 8. Guard: conformant sources are clean. Fake sources
        //    are built from the seam constants so this file never
        //    itself references the isolated type.
        let seam = MacFilamentTextureUploads.seamFileName
        let isolated = MacFilamentTextureUploads.isolatedTypeName
        let suppress = MacFilamentTextureUploads.deprecationSuppress
        let goodSeam = "\(suppress)\nlet d: \(isolated)? = nil\n"
        let goodRenderer = """
            let tm = ToneMapper.Linear()
            let g = ColorGrading.Builder().toneMapper(tm).build(engine)
            func destroy() {
                view.colorGrading = null
                engine.destroyColorGrading(g)
                engine.destroyView(view)
            }
            """
        checks.append(MacFilamentDeprecationGuard.validate(
            sources: [(seam, goodSeam), ("WorldRenderer.swift", goodRenderer)],
            rendererName: "WorldRenderer.swift").isEmpty)

        // 9. Guard catches a second file referencing the
        //    isolated type.
        let leaking = MacFilamentDeprecationGuard.validate(
            sources: [(seam, goodSeam),
                      ("WorldRenderer.swift", goodRenderer),
                      ("Terrain.swift", "let d: \(isolated)? = nil")],
            rendererName: "WorldRenderer.swift")
        checks.append(leaking.count == 1)

        // 10. Guard catches a second suppression in the seam.
        let doubleSuppress = MacFilamentDeprecationGuard.validate(
            sources: [(seam, goodSeam + suppress),
                      ("WorldRenderer.swift", goodRenderer)],
            rendererName: "WorldRenderer.swift")
        checks.append(doubleSuppress.count == 1)

        // 11. Guard catches deprecated tone-mapping spellings
        //     and a destroy that destroys before clearing.
        let badRenderer = """
            view.setToneMapping(.linear)
            let g = ColorGrading.Builder().toneMapping(.linear)
            func destroy() {
                engine.destroyColorGrading(g)
                view.colorGrading = null
                engine.destroyView(view)
            }
            """
        let bad = MacFilamentDeprecationGuard.validate(
            sources: [(seam, goodSeam),
                      ("WorldRenderer.swift", badRenderer)],
            rendererName: "WorldRenderer.swift")
        // Missing ToneMapper.Linear, missing .toneMapper(,
        // setToneMapping, .toneMapping(, destroy ordering = 5.
        checks.append(bad.count == 5)

        return checks
    }
}
