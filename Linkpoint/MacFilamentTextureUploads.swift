import Foundation

// MARK: - Filament texture-upload isolation + glow tone mapping
// (mirror cycle 439, Android PR58)
//
// Android authority: merge e66ea60000914d798d0eaf7a6cbc04d10acc0f68
// (parents fad5c26a + a5d63988, 7 files +176/-21, read exactly via
// the PAT route). Filament 1.81.0 marks
// `Texture.PixelBufferDescriptor` deprecated (Texture.java
// L870-L1154) yet all three `Texture.setImage` overloads still
// require one, so Android routes every world-renderer upload
// through three `Texture.uploadImage` extensions in the sole file
// `FilamentTextureUploads.kt`, which holds the single deprecation
// suppression. The same PR moves glow colour grading to the
// non-deprecated `ToneMapper` API and clears `view.colorGrading`
// before destroying the grading in `WorldRenderer.destroy()`, and
// adds `FilamentDeprecationGuardTest`, a static source guard.
//
// macOS translation (never a copy of the Android/iOS shell): the
// mac shell has no live Filament Metal view yet, so this file is
// the contract the world view must implement when it lands — the
// seam shape, the call-site inventory, the tone-mapper mapping
// (live-wired to the existing `MacToneMapperCurve`), the
// colour-grading lifecycle ordering, and the deprecation guard as
// a pure validator. Honestly labelled: no Filament call is made
// here; Apple proof pending (no Xcode on the build VM).
//
// macOS parameters:
// - Multi-window: a Filament Engine and its Textures are
//   session-level, shared by every world-view window; uploads
//   happen once per texture, never once per window. A
//   ColorGrading, by contrast, is assigned per View, and macOS
//   has one View per window — so the lifecycle plans below take a
//   view count and clear/assign EVERY window's view before the
//   old grading is destroyed. Android's single view is the
//   viewCount == 1 case.
// - Filament on Metal (macosArm64 / macosX64): format/type names
//   below are Filament API-level (`Texture.Format` /
//   `Texture.Type`); the Metal backend translates them, including
//   the packed HDR cubemap type. No backend-specific spelling is
//   guessed here.
// - Mouse + keyboard, menu bar: no input surface and no new
//   menu/Settings toggle — the tone mapper follows the existing
//   cinematic-look setting (`MacToneMapperCurve`), exactly as
//   Android adds no UI in PR58.
// - Entitlements/sandbox: uploads read in-memory buffers only; no
//   file, network, or entitlement change.

/// Filament `Texture.Format` values the PR58 call sites use,
/// spelled as Android spells them.
enum MacFilamentTextureFormat: String, Equatable {
    case rgba = "RGBA"
    case rgb = "RGB"
    case r = "R"
}

/// Filament `Texture.Type` values the PR58 call sites use.
enum MacFilamentTextureType: String, Equatable {
    case ubyte = "UBYTE"
    case uint10f11f11fRev = "UINT_10F_11F_11F_REV"
}

/// The three `uploadImage` overloads — the ONLY upload entry
/// points. Parameter order is Android's exactly; the descriptor
/// is constructed inside the seam from (buffer, format, type) and
/// never appears at a call site.
enum MacTextureUploadOverload: String, CaseIterable, Equatable {
    /// Full 2D mip level.
    case full2D
    /// 2D sub-rectangle at (xOffset, yOffset) in a mip level.
    case subRectangle
    /// 3D slice or cubemap face (zOffset = face index, depth = 1).
    case sliceOrCubemapFace

    var parameterNames: [String] {
        switch self {
        case .full2D:
            return ["engine", "level", "buffer", "format", "type"]
        case .subRectangle:
            return ["engine", "level", "xOffset", "yOffset",
                    "width", "height", "buffer", "format", "type"]
        case .sliceOrCubemapFace:
            return ["engine", "level", "xOffset", "yOffset",
                    "zOffset", "width", "height", "depth",
                    "buffer", "format", "type"]
        }
    }
}

/// One rerouted PR58 call site, pinned so the mac world view
/// wires the same seven uploads through the seam — no more, no
/// fewer — when its GpuTextures/Materials/Reflections/Terrain
/// analogues land.
struct MacTextureUploadCallSite: Equatable {
    var androidFile: String
    var purpose: String
    var overload: MacTextureUploadOverload
    var format: MacFilamentTextureFormat
    var type: MacFilamentTextureType
}

enum MacFilamentTextureUploads {
    /// The sole file allowed to reference the deprecated
    /// descriptor type (Android: `FilamentTextureUploads.kt`).
    static let seamFileName = "MacFilamentTextureUploads.swift"

    /// The deprecated type only the seam may name.
    static let isolatedTypeName = "Texture.PixelBufferDescriptor"

    /// The single suppression the seam carries (Android's one
    /// annotation on its private descriptor factory). This
    /// literal appears exactly once in this file — the guard
    /// below counts it.
    static let deprecationSuppress = #"@Suppress("DEPRECATION")"#

    /// The seven PR58 call sites, in patch order.
    static let callSites: [MacTextureUploadCallSite] = [
        MacTextureUploadCallSite(
            androidFile: "GpuTextures.kt",
            purpose: "media frame dirty-rect upload, level 0",
            overload: .subRectangle, format: .rgba, type: .ubyte),
        MacTextureUploadCallSite(
            androidFile: "GpuTextures.kt",
            purpose: "placeholder texture, level 0",
            overload: .full2D, format: .rgba, type: .ubyte),
        MacTextureUploadCallSite(
            androidFile: "GpuTextures.kt",
            purpose: "decoded texture level 0, mipmaps after",
            overload: .full2D, format: .rgba, type: .ubyte),
        MacTextureUploadCallSite(
            androidFile: "Materials.kt",
            purpose: "1x1 white texture, level 0",
            overload: .full2D, format: .rgba, type: .ubyte),
        MacTextureUploadCallSite(
            androidFile: "Materials.kt",
            purpose: "1x1 white cubemap, faces 0..<6, depth 1",
            overload: .sliceOrCubemapFace, format: .rgba,
            type: .ubyte),
        MacTextureUploadCallSite(
            androidFile: "ReflectionsManager.kt",
            purpose: "dynamic cubemap level/face, size x size x 1",
            overload: .sliceOrCubemapFace, format: .rgb,
            type: .uint10f11f11fRev),
        MacTextureUploadCallSite(
            androidFile: "Terrain.kt",
            purpose: "terrain composition texture, level 0",
            overload: .full2D, format: .r, type: .ubyte),
    ]
}

/// Non-deprecated Filament `ToneMapper` choices (PR58 replaces
/// the deprecated `ColorGrading.ToneMapping` enum).
enum MacFilamentToneMapper: String, Equatable {
    case linear = "ToneMapper.Linear"
    case aces = "ToneMapper.ACES"
    case filmic = "ToneMapper.Filmic"

    /// Android `syncGlow` mapping, exact: LINEAR->Linear,
    /// ACES->ACES, FILMIC->Filmic, NEUTRAL->Linear (Filament has
    /// no neutral tone mapper; the materials already output
    /// display-ready colour, so neutral must not tone-map twice).
    init(curve: MacToneMapperCurve) {
        switch curve {
        case .linear, .neutral: self = .linear
        case .aces: self = .aces
        case .filmic: self = .filmic
        }
    }
}

/// One ordered colour-grading lifecycle step. The ordering is
/// the PR58 contract: a view never points at a destroyed
/// grading, and the old grading is destroyed only after every
/// view has been moved off it.
enum MacColorGradingStep: Equatable {
    case buildGrading(MacFilamentToneMapper)
    case assignGradingToView(Int)
    case clearGradingFromView(Int)
    case destroyOldGrading
    case destroyAppliedGrading
    case enablePostProcessing
    case destroyView(Int)
}

enum MacColorGradingLifecycle {
    /// `syncGlow`, post-processing needed: build the new grading
    /// (`ColorGrading.Builder.toneMapper(...)` + exposure /
    /// contrast / saturation / whiteBalance(temperature, 0)),
    /// assign it to every window's view
    /// (`view.colorGrading = newGrading`), destroy the old one,
    /// then enable post-processing.
    static func replacePlan(
        curve: MacToneMapperCurve,
        viewCount: Int,
        hasOldGrading: Bool
    ) -> [MacColorGradingStep] {
        var steps: [MacColorGradingStep] = [
            .buildGrading(MacFilamentToneMapper(curve: curve)),
        ]
        for view in 0..<max(viewCount, 0) {
            steps.append(.assignGradingToView(view))
        }
        if hasOldGrading { steps.append(.destroyOldGrading) }
        steps.append(.enablePostProcessing)
        return steps
    }

    /// `syncGlow`, no post-processing: clear every view first
    /// (`view.colorGrading = null`), then destroy the old
    /// grading.
    static func disablePlan(
        viewCount: Int,
        hasOldGrading: Bool
    ) -> [MacColorGradingStep] {
        var steps: [MacColorGradingStep] = []
        for view in 0..<max(viewCount, 0) {
            steps.append(.clearGradingFromView(view))
        }
        if hasOldGrading { steps.append(.destroyOldGrading) }
        return steps
    }

    /// `destroy()`: clear every view, destroy the applied
    /// grading, and only then destroy the views — PR58 adds the
    /// clear; the guard test pins clear < destroyGrading <
    /// destroyView.
    static func destroyPlan(
        viewCount: Int,
        hasAppliedGrading: Bool
    ) -> [MacColorGradingStep] {
        var steps: [MacColorGradingStep] = []
        for view in 0..<max(viewCount, 0) {
            steps.append(.clearGradingFromView(view))
        }
        if hasAppliedGrading { steps.append(.destroyAppliedGrading) }
        for view in 0..<max(viewCount, 0) {
            steps.append(.destroyView(view))
        }
        return steps
    }
}

/// Static deprecation guard — the mac analogue of Android's
/// `FilamentDeprecationGuardTest`. Pure over source text so it
/// runs in the vectors before the world view exists; the world
/// view's landing wires it over the real renderer sources.
/// Test-vector sources are excluded by the caller, as Android's
/// guard scans only the main world package.
enum MacFilamentDeprecationGuard {
    /// Violations in `sources` (name -> text), empty = clean:
    /// 1. the isolated descriptor type is referenced by exactly
    ///    the seam file;
    /// 2. the seam carries exactly one deprecation suppression;
    /// 3. the renderer source uses the non-deprecated tone
    ///    mapper (`ToneMapper.Linear`, `.toneMapper(`) and never
    ///    the deprecated spellings;
    /// 4. in the renderer's destroy body, clearing the view's
    ///    grading precedes destroying it, which precedes
    ///    destroying the view.
    static func validate(
        sources: [(name: String, text: String)],
        rendererName: String
    ) -> [String] {
        var violations: [String] = []
        let seam = MacFilamentTextureUploads.seamFileName
        let referencing = sources
            .filter { $0.text.contains(
                MacFilamentTextureUploads.isolatedTypeName) }
            .map { $0.name }
            .sorted()
        if referencing != [seam] {
            violations.append(
                "descriptor referenced by \(referencing), "
                + "expected only \(seam)")
        }
        if let seamText = sources.first(where: { $0.name == seam })?.text {
            let count = occurrences(
                of: MacFilamentTextureUploads.deprecationSuppress,
                in: seamText)
            if count != 1 {
                violations.append(
                    "seam suppression count \(count), expected 1")
            }
        } else {
            violations.append("seam file \(seam) missing")
        }
        guard let renderer = sources.first(
            where: { $0.name == rendererName })?.text else {
            violations.append("renderer \(rendererName) missing")
            return violations
        }
        if !renderer.contains("ToneMapper.Linear") {
            violations.append("renderer must use ToneMapper.Linear")
        }
        if !renderer.contains(".toneMapper(") {
            violations.append(
                "renderer must use ColorGrading.Builder.toneMapper")
        }
        if renderer.contains("setToneMapping(") {
            violations.append(
                "renderer must not call deprecated setToneMapping")
        }
        if renderer.contains(".toneMapping(") {
            violations.append(
                "renderer must not call deprecated toneMapping")
        }
        if let destroyStart = renderer.range(of: "func destroy()") {
            let body = String(renderer[destroyStart.lowerBound...])
            let clear = index(of: "view.colorGrading = null", in: body)
            let destroyGrading = index(
                of: "engine.destroyColorGrading(", in: body)
            let destroyView = index(
                of: "engine.destroyView(view)", in: body)
            if !(clear != nil && destroyGrading != nil
                 && clear! < destroyGrading!) {
                violations.append(
                    "destroy must clear view.colorGrading before "
                    + "destroyColorGrading")
            }
            if !(destroyGrading != nil && destroyView != nil
                 && destroyGrading! < destroyView!) {
                violations.append(
                    "destroy must destroyColorGrading before "
                    + "destroyView")
            }
        } else {
            violations.append("renderer destroy() not found")
        }
        return violations
    }

    private static func occurrences(of needle: String, in text: String) -> Int {
        var count = 0
        var rest = Substring(text)
        while let range = rest.range(of: needle) {
            count += 1
            rest = rest[range.upperBound...]
        }
        return count
    }

    private static func index(of needle: String, in text: String) -> Int? {
        guard let range = text.range(of: needle) else { return nil }
        return text.distance(from: text.startIndex, to: range.lowerBound)
    }
}
