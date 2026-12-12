import Foundation

// Mirror cycle 466 (macOS) pinned vectors: Android PR #120
// feature 38016ee5 at HEAD form 22052949 — 20 canonical
// materials, 13 precompiled-only + 7 load-or-compile
// fallback, sky/clouds/water include atmosphere.glsl,
// matc 81 for Filament 1.81.0, freshness gate semantics
// (version mismatch / no sources / missing include /
// missing or extra bundle / stale-after-recompile all
// fail; clean recompile passes). Metal bundle sizes were
// measured in-sandbox with matc 81 desktop/metal.
// First Xcode run must execute pinnedVectors466();
// UNVERIFIED-ON-APPLE.

public enum MacMaterialPrecompileTestVectors466 {
    public static func pinnedVectors466() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacMaterialPrecompilePolicy466
        typealias G = MacMaterialFreshnessGate466

        // Toolchain pins.
        check("filamentVersion", P.filamentVersion == "1.81.0")
        check("matcVersion", P.expectedMatcVersion == "81"
            && P.expectedMatcVersion(
                filamentVersion: "1.81.0") == "81"
            && P.expectedMatcVersion(
                filamentVersion: "1.53.4") == "53"
            && P.expectedMatcVersion(
                filamentVersion: "bogus") == nil
            && P.expectedMatcVersion(
                filamentVersion: "1.81") == nil)
        check("toolchainSha", P.linuxToolchainSha256.count == 64
            && P.linuxToolchainSha256.hasPrefix("ce4ee046")
            && P.ciCacheKey
                == "filament-matc-linux-1.81.0-ce4ee046")

        // Canonical set: exactly the 20 HEAD materials.
        check("count20", P.canonical.count == 20)
        check("names", P.canonicalNames == [
            "aurora_sky", "beacon", "clouds", "flat",
            "god_rays", "particle", "particle_add", "prim",
            "prim_blend", "prim_lit", "prim_lit_mask",
            "prim_lit_skinned", "prim_lit_skinned_mask",
            "prim_unlit_skinned", "sky", "stars", "terrain",
            "underwater", "water", "weather_precip"])
        check("uniqueNames",
            Set(P.canonicalNames).count == 20)
        let only = P.canonical.filter {
            $0.loadMode == .precompiledOnly }
        let fallback = P.canonical.filter {
            $0.loadMode == .precompiledWithRuntimeFallback }
        check("loadSplit", only.count == 13
            && fallback.count == 7)
        check("fallbackSet", fallback.map(\.name) == [
            "aurora_sky", "beacon", "god_rays",
            "prim_lit_skinned", "prim_lit_skinned_mask",
            "prim_unlit_skinned", "weather_precip"])
        // The eight materials PR #120 moved off
        // preferSourceOverAsset are precompiled-only now.
        check("formerlySourcePreferred", [
            "prim_blend", "particle", "particle_add", "sky",
            "water", "underwater", "clouds", "stars",
        ].allSatisfy { name in
            only.contains { $0.name == name } })

        // Includes: sky/clouds/water pull atmosphere.glsl.
        check("includes", P.canonical.filter {
            !$0.includes.isEmpty
        }.map(\.name) == ["clouds", "sky", "water"]
            && P.canonical.allSatisfy {
                $0.includes.isEmpty
                    || $0.includes == ["atmosphere.glsl"] })

        // Measured Metal bundle sizes (matc 81, desktop).
        func bytes(_ name: String) -> Int {
            P.canonical.first { $0.name == name }?
                .metalFilamatBytes ?? -1
        }
        check("metalSizes", bytes("sky") == 46973
            && bytes("water") == 64597
            && bytes("prim_lit") == 137968
            && bytes("prim_lit_mask") == 146463
            && bytes("weather_precip") == 44141
            && bytes("flat") == 33186
            && P.canonical.allSatisfy {
                $0.metalFilamatBytes > 0 })

        // macOS translation: desktop/Metal ships; Android
        // mobile GLES/Vulkan never does.
        check("macParams", P.macPlatform == "desktop"
            && P.macApis == ["metal"] && P.optimizeSize)
        check("androidParamsPinned",
            P.androidPlatform == "mobile"
            && P.androidApis == ["opengl", "vulkan"])
        check("shipGate", P.bundleMayShipOnMac(
                platform: "desktop", apis: ["metal"])
            && !P.bundleMayShipOnMac(
                platform: "mobile",
                apis: ["opengl", "vulkan"])
            && !P.bundleMayShipOnMac(
                platform: "desktop", apis: ["opengl"])
            && !P.bundleMayShipOnMac(
                platform: "mobile", apis: ["metal"]))
        check("matcArgs", P.macMatcArguments(
                expandedSource: "/tmp/sky.mat",
                output: "/out/sky.filamat") == [
                "--platform=desktop", "--api=metal",
                "--optimize-size",
                "--output=/out/sky.filamat", "/tmp/sky.mat"])

        // Include expansion mirrors compile_materials.sh.
        check("expand", P.expandIncludes(
                source: "a\n//!include atmosphere.glsl\nb\n",
                includes: ["atmosphere.glsl": "INC"])
            == "a\nINC\nb\n")
        check("expandIndented", P.expandIncludes(
                source: "  //!include atmosphere.glsl  \n",
                includes: ["atmosphere.glsl": "INC"])
            == "INC\n")
        check("expandMissing", P.expandIncludes(
                source: "//!include nope.glsl\n",
                includes: [:]) == nil)
        check("expandPassthrough", P.expandIncludes(
                source: "x //!include atmosphere.glsl\n",
                includes: ["atmosphere.glsl": "INC"])
            == "x //!include atmosphere.glsl\n")

        // Load decisions: asset first, fallback only where
        // Android kept loadOrCompile, failure otherwise.
        let sky = P.canonical.first { $0.name == "sky" }!
        let beacon = P.canonical.first {
            $0.name == "beacon" }!
        check("loadPresent", P.loadDecision(
                material: sky, precompiledAssetPresent: true)
            == .usePrecompiled
            && P.loadDecision(material: beacon,
                precompiledAssetPresent: true)
            == .usePrecompiled)
        check("loadAbsent", P.loadDecision(
                material: sky, precompiledAssetPresent: false)
            == .missingAssetFailure
            && P.loadDecision(material: beacon,
                precompiledAssetPresent: false)
            == .compileAtRuntimeFallback)

        // Freshness gate semantics.
        let names = P.canonicalNames
        check("gateFresh", G.evaluate(
                sourceNames: names, bundleNames: names,
                matcVersionOutput: "81") == .fresh)
        check("gateVersionWhitespace", G.evaluate(
                sourceNames: names, bundleNames: names,
                matcVersionOutput: " 81\n") == .fresh)
        check("gateVersionMismatch", G.evaluate(
                sourceNames: names, bundleNames: names,
                matcVersionOutput: "53")
            == .toolchainFailure(
                "matc version 53 != expected 81"))
        check("gateVersionMissing", G.evaluate(
                sourceNames: names, bundleNames: names,
                matcVersionOutput: nil)
            == .toolchainFailure(
                "matc version <empty> != expected 81"))
        check("gateNoSources", G.evaluate(
                sourceNames: [], bundleNames: [],
                matcVersionOutput: "81") == .noSources)
        check("gateMissingInclude", G.evaluate(
                sourceNames: names, bundleNames: names,
                matcVersionOutput: "81",
                missingIncludes: ["atmosphere.glsl"])
            == .missingInclude("atmosphere.glsl"))
        check("gateMissingBundle", G.evaluate(
                sourceNames: names,
                bundleNames: names.filter { $0 != "water" },
                matcVersionOutput: "81")
            == .missingBundle("water"))
        check("gateExtraBundle", G.evaluate(
                sourceNames: names,
                bundleNames: names + ["stale_dup"],
                matcVersionOutput: "81")
            == .extraBundle("stale_dup"))
        check("gateStale", G.evaluate(
                sourceNames: names, bundleNames: names,
                changedAfterCompile: ["sky"],
                matcVersionOutput: "81")
            == .staleBundle("sky"))
        check("gateUntracked", G.evaluate(
                sourceNames: names, bundleNames: names,
                untrackedAfterCompile: ["new_mat"],
                matcVersionOutput: "81")
            == .staleBundle("new_mat"))
        // Toolchain failure outranks every later check,
        // exactly as the script exits before compiling.
        check("gateOrder", G.evaluate(
                sourceNames: [], bundleNames: [],
                matcVersionOutput: "53")
            == .toolchainFailure(
                "matc version 53 != expected 81"))

        return failures
    }
}
