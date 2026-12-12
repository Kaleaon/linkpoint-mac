import Foundation

// Mirror cycle 466 (macOS): Android PR #120 pre-compiled
// Filament materials + CI freshness (feature 38016ee5,
// merge 000442d8; HEAD form 22052949 credited, never the
// stale branch). Canonical `.mat` sources live once in
// Android `materials/` (+ `materials/include/`); duplicate
// asset `.mat` copies were deleted (12) and every material
// is pre-compiled offline with Filament 1.81.0 `matc`.
// Cycle-369 depth-culling / sky-clipping material params
// and cycle-438 weather_precip are credited, not redone.
//
// macOS TRANSLATION (never a copy): Android bundles
// `--platform=mobile --api=opengl --api=vulkan` .filamat
// binaries; those GLES/Vulkan bundles must NEVER ship in
// the Mac app. macOS compiles its own Metal variants from
// the same canonical `.mat` sources with
// `--platform=desktop --api=metal --optimize-size` (matc
// cross-compiles to Metal from Linux; verified this cycle:
// all 20 canonical sources compile, sky recompile is
// byte-identical). The Mac bundle carries pre-compiled
// Metal `.filamat` only — no `.mat` source, no runtime
// source preference (`preferSourceOverAsset` is gone on
// Android and has no macOS analogue), runtime compilation
// only as an absent-asset fallback for the seven
// load-or-compile materials. Multi-window desktop surfaces
// share one compiled set; nothing here is per-window.
// UNVERIFIED-ON-APPLE: no Xcode / Filament-Metal runtime
// run in this sandbox; contract + vectors only.

/// How Android `Materials.kt` loads a material at HEAD,
/// and therefore what the Mac loader must mirror.
public enum MacMaterialLoadMode466: String, Equatable {
    /// `load(name)` — pre-compiled asset only (13).
    case precompiledOnly
    /// `MobileMaterialCompiler.loadOrCompile(...)` —
    /// pre-compiled asset preferred, runtime compile only
    /// when the asset is absent (7).
    case precompiledWithRuntimeFallback
}

public struct MacCanonicalMaterial466: Equatable {
    public var name: String
    public var loadMode: MacMaterialLoadMode466
    /// `//!include` files expanded before matc, if any.
    public var includes: [String]
    /// Byte size of the desktop/Metal .filamat produced by
    /// matc 81 (`--platform=desktop --api=metal
    /// --optimize-size`) from the HEAD canonical source,
    /// verified in-sandbox this cycle. A size change means
    /// the source or toolchain moved: re-verify, don't edit
    /// blindly.
    public var metalFilamatBytes: Int

    public init(name: String,
                loadMode: MacMaterialLoadMode466,
                includes: [String] = [],
                metalFilamatBytes: Int) {
        self.name = name
        self.loadMode = loadMode
        self.includes = includes
        self.metalFilamatBytes = metalFilamatBytes
    }
}

public enum MacMaterialPrecompilePolicy466 {
    // Pinned toolchain (Android PR #120).
    public static let filamentVersion = "1.81.0"
    /// `matc --version` prints the material format version:
    /// the middle component of the Filament version.
    public static let expectedMatcVersion = "81"
    /// SHA-256 of filament-v1.81.0-linux.tgz as pinned in
    /// Android ci.yml / publish.yml before extraction.
    public static let linuxToolchainSha256 =
        "ce4ee046c9ed7254448bca2a08fd25afce5481ec48d8c457391d19bfddda3a1f"
    public static let ciCacheKey =
        "filament-matc-linux-1.81.0-ce4ee046"

    // Android compile parameters (pinned for reference;
    // these binaries never ship on macOS).
    public static let androidPlatform = "mobile"
    public static let androidApis = ["opengl", "vulkan"]

    // macOS compile parameters (the translation).
    public static let macPlatform = "desktop"
    public static let macApis = ["metal"]
    public static let optimizeSize = true

    /// The 20 canonical materials at Android HEAD
    /// 22052949: `materials/<name>.mat` for each, exactly
    /// one compiled bundle per source, no duplicate asset
    /// `.mat`. Sorted by name.
    public static let canonical: [MacCanonicalMaterial466] = [
        .init(name: "aurora_sky",
              loadMode: .precompiledWithRuntimeFallback,
              metalFilamatBytes: 39406),
        .init(name: "beacon",
              loadMode: .precompiledWithRuntimeFallback,
              metalFilamatBytes: 34162),
        .init(name: "clouds", loadMode: .precompiledOnly,
              includes: ["atmosphere.glsl"],
              metalFilamatBytes: 47106),
        .init(name: "flat", loadMode: .precompiledOnly,
              metalFilamatBytes: 33186),
        .init(name: "god_rays",
              loadMode: .precompiledWithRuntimeFallback,
              metalFilamatBytes: 40032),
        .init(name: "particle", loadMode: .precompiledOnly,
              metalFilamatBytes: 34834),
        .init(name: "particle_add",
              loadMode: .precompiledOnly,
              metalFilamatBytes: 34781),
        .init(name: "prim", loadMode: .precompiledOnly,
              metalFilamatBytes: 42170),
        .init(name: "prim_blend", loadMode: .precompiledOnly,
              metalFilamatBytes: 44511),
        .init(name: "prim_lit", loadMode: .precompiledOnly,
              metalFilamatBytes: 137968),
        .init(name: "prim_lit_mask",
              loadMode: .precompiledOnly,
              metalFilamatBytes: 146463),
        .init(name: "prim_lit_skinned",
              loadMode: .precompiledWithRuntimeFallback,
              metalFilamatBytes: 129476),
        .init(name: "prim_lit_skinned_mask",
              loadMode: .precompiledWithRuntimeFallback,
              metalFilamatBytes: 136511),
        .init(name: "prim_unlit_skinned",
              loadMode: .precompiledWithRuntimeFallback,
              metalFilamatBytes: 42896),
        .init(name: "sky", loadMode: .precompiledOnly,
              includes: ["atmosphere.glsl"],
              metalFilamatBytes: 46973),
        .init(name: "stars", loadMode: .precompiledOnly,
              metalFilamatBytes: 42571),
        .init(name: "terrain", loadMode: .precompiledOnly,
              metalFilamatBytes: 44749),
        .init(name: "underwater", loadMode: .precompiledOnly,
              metalFilamatBytes: 39961),
        .init(name: "water", loadMode: .precompiledOnly,
              includes: ["atmosphere.glsl"],
              metalFilamatBytes: 64597),
        .init(name: "weather_precip",
              loadMode: .precompiledWithRuntimeFallback,
              metalFilamatBytes: 44141),
    ]

    public static var canonicalNames: [String] {
        canonical.map(\.name)
    }

    /// matc argument vector for one macOS material, given
    /// the include-expanded source path. Mirrors Android's
    /// `tools/compile_materials.sh` invocation with the
    /// platform/API translated for Metal.
    public static func macMatcArguments(
        expandedSource: String, output: String
    ) -> [String] {
        ["--platform=\(macPlatform)",
         "--api=metal",
         "--optimize-size",
         "--output=\(output)",
         expandedSource]
    }

    /// A compiled bundle may ship in the Mac app only if it
    /// was built for desktop/Metal. Android mobile
    /// GLES/Vulkan bundles are rejected outright — copying
    /// them is the exact failure this contract exists to
    /// prevent.
    public static func bundleMayShipOnMac(
        platform: String, apis: [String]
    ) -> Bool {
        platform == macPlatform && apis == macApis
    }

    /// Expected `matc --version` for a Filament version
    /// string: middle component (`1.81.0` -> `81`), exactly
    /// as `compile_materials.sh` derives it from
    /// `gradle/libs.versions.toml`. Nil when unparseable —
    /// the script exits 1 in that case.
    public static func expectedMatcVersion(
        filamentVersion version: String
    ) -> String? {
        let parts = version.split(separator: ".")
        guard parts.count == 3,
              parts.allSatisfy({ !$0.isEmpty
                  && $0.allSatisfy(\.isNumber) })
        else { return nil }
        return String(parts[1])
    }

    /// Expand `//!include <file>` lines from the include
    /// directory contents, mirroring `expand_includes` in
    /// `tools/compile_materials.sh`: a whole line (optional
    /// surrounding whitespace) naming one include file is
    /// replaced by that file's contents plus a newline;
    /// every other line passes through. Returns nil when a
    /// referenced include is missing (script exits 1).
    public static func expandIncludes(
        source: String, includes: [String: String]
    ) -> String? {
        var out = ""
        var lines = source.split(
            separator: "\n", omittingEmptySubsequences: false
        ).map(String.init)
        // A trailing newline terminates the last line; it
        // does not start a new empty one (shell `read`).
        if source.hasSuffix("\n"), lines.last == "" {
            lines.removeLast()
        }
        for line in lines {
            let trimmed = line.trimmingCharacters(
                in: .whitespaces)
            if trimmed.hasPrefix("//!include ") {
                let name = trimmed.dropFirst(
                    "//!include ".count)
                    .trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty,
                      !name.contains(where: { $0 == " "
                          || $0 == "\t" }),
                      let body = includes[name]
                else { return nil }
                out += body + "\n"
            } else {
                out += line + "\n"
            }
        }
        return out
    }

    /// Load decision at runtime. Source is never preferred
    /// over the pre-compiled asset (Android removed
    /// `preferSourceOverAsset` in PR #120); runtime
    /// compilation happens only for load-or-compile
    /// materials whose asset is absent.
    public enum LoadDecision: Equatable {
        case usePrecompiled
        case compileAtRuntimeFallback
        case missingAssetFailure
    }

    public static func loadDecision(
        material: MacCanonicalMaterial466,
        precompiledAssetPresent: Bool
    ) -> LoadDecision {
        if precompiledAssetPresent { return .usePrecompiled }
        switch material.loadMode {
        case .precompiledOnly:
            return .missingAssetFailure
        case .precompiledWithRuntimeFallback:
            return .compileAtRuntimeFallback
        }
    }
}

/// Freshness-gate verdict, mirroring Android CI/publish:
/// download SHA-verified matc, run compile_materials.sh,
/// then `git diff --exit-code -- <materials dir>` and a
/// non-empty `git status --porcelain` both fail the build.
/// The macOS analogue gates the Metal bundle directory the
/// same way once it lands in-repo (gap G-466-1).
public enum MacMaterialFreshness466: Equatable {
    case fresh
    /// matc missing/not executable, or version unparseable
    /// or mismatched (script exits 1 before compiling).
    case toolchainFailure(String)
    /// No canonical `.mat` sources found (script exits 1).
    case noSources
    /// A `//!include` target is missing (script exits 1).
    case missingInclude(String)
    /// Compiled bundle absent for a canonical source.
    case missingBundle(String)
    /// Bundle with no canonical source (porcelain noise).
    case extraBundle(String)
    /// Recompilation changed a committed bundle:
    /// `git diff --exit-code` non-zero / porcelain dirty.
    case staleBundle(String)
}

public enum MacMaterialFreshnessGate466 {
    /// Evaluate the gate over name sets. `changedAfterCompile`
    /// is the set of bundle names whose bytes differ after
    /// recompilation (the git-diff/porcelain signal);
    /// `untrackedAfterCompile` covers new files appearing
    /// in the bundle directory.
    public static func evaluate(
        sourceNames: [String],
        bundleNames: [String],
        changedAfterCompile: Set<String> = [],
        untrackedAfterCompile: Set<String> = [],
        matcVersionOutput: String?,
        filamentVersion: String =
            MacMaterialPrecompilePolicy466.filamentVersion,
        missingIncludes: [String] = []
    ) -> MacMaterialFreshness466 {
        typealias P = MacMaterialPrecompilePolicy466
        guard let expected = P.expectedMatcVersion(
            filamentVersion: filamentVersion)
        else {
            return .toolchainFailure(
                "unparseable filament version")
        }
        let actual = (matcVersionOutput ?? "")
            .filter { !$0.isWhitespace }
        guard actual == expected else {
            return .toolchainFailure(
                "matc version \(actual.isEmpty ? "<empty>" : actual)"
                + " != expected \(expected)")
        }
        guard !sourceNames.isEmpty else { return .noSources }
        if let inc = missingIncludes.sorted().first {
            return .missingInclude(inc)
        }
        let sources = Set(sourceNames)
        let bundles = Set(bundleNames)
        if let missing = sources.subtracting(bundles)
            .sorted().first {
            return .missingBundle(missing)
        }
        if let extra = bundles.subtracting(sources)
            .sorted().first {
            return .extraBundle(extra)
        }
        if let stale = changedAfterCompile
            .union(untrackedAfterCompile).sorted().first {
            return .staleBundle(stale)
        }
        return .fresh
    }
}
