import Foundation
import SwiftUI
import AppKit
import CoreGraphics
import Observation

// MARK: - Render settings (mirror cycle 116, Android 6bb511b5) — macOS shell side
//
// The render-settings half of Android trunk commit `6bb511b5`
// ("feat: add asset upload workflow and render settings",
// parent `d7fb4747`, tree `c10fd43f`, committed
// 2026-12-03T22:08:01Z = 16:08:01 CST by Kaleaon; 51 files
// +11,292/−1,058), read in full from the GitHub API by the
// macOS leg itself — never briefed from a summary alone; refs
// in `~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c116-macos/`
// (commit JSON `commit-6bb511b5-body.json`, `Prefs.kt` blob
// `0f5942f8` (22,138 B), `GraphicsSettingsSection.kt` blob
// `6c2c1acc` (30,203 B), `WorldRenderOptimization.kt` blob
// `6806e6f1` (21,222 B), `AdaptiveVSyncController.kt` blob
// `54076733` (14,893 B), `DevicePowerDisplayMonitor.kt` blob
// `dcf4f7cd` (8,226 B), `WorldRenderer.kt` blob `390573c0`
// (142,507 B), `WorldRenderOptimizationTest.kt` blob `9b489e0e`
// (14,703 B), `AdaptiveVSyncControllerTest.kt` blob `4265ef6a`
// (8,159 B) — all eight blob SHAs recomputed and matching the
// API-reported file list).
//
// SCOPE (cycle 116, coordinator's split): ONLY the render
// settings half. The asset-upload half (`AssetUploadLogic.kt`,
// `AssetUploadPreviewCards.kt`, `MeshUploadDialog.kt`,
// `PredictiveTexturePreloader.kt`, `BackgroundAssetCache.kt`,
// `ColladaToGltfConverter.kt` and their tests), the haptics
// half (`LinkpointHaptics.kt`), the world chat bar
// (`WorldChatBar.kt`) and the misc UI touches are queued for
// later cycles — none of them is mirrored here.
// `SettingsThemeStyle.kt` (+354) is NOT re-mirrored — covered
// by the cycle-115 equivalents.
// RESTRICTION (s287): PR #6's merge `9d206282` was NOT
// fetched, checked out, read, or mirrored in any form.
// This cycle does NOT touch base-seed (U-67 in flight there;
// Session 2 flag stands) and makes NO WORK-QUEUE claim.
//
// What the trunk's render-settings half is: a Second
// Life–style Preferences → Graphics panel — a 7-step Quality
// & Speed ladder (`Low` → `Ultra`), user-saved named graphics
// presets (Save / Load / Delete / Reset to Mid), categorized
// custom tuning (General / Mesh & Avatars / Lighting &
// Shadows / Hardware & XR), a Battery Saver mode (50–72%
// render scale + 30 FPS cap), an adaptive V-Sync controller
// (adaptive / strict / low-latency), and a device power /
// display monitor feeding it live refresh rate + power +
// thermal state. The renderer hooks (`WorldRenderer.kt`
// +629/−72) wire those values into Filament: draw distance,
// max objects, dynamic resolution, the battery-saver frame
// gate, V-Sync pacing, shadow-caster filtering, streaming
// priority tiers, sync intervals, and GPU-skinning
// eligibility.
//
// macOS translation (never a copy, never the iOS leg's
// work): Swift + SwiftUI, Filament on Metal, over
// linkpoint-base macosArm64/macosX64 frameworks. The pure
// logic below is a transliteration of the trunk's pure
// Kotlin, value for value, so the vectors pin the same
// goldens the trunk's tests pin. The platform-owned halves
// are translated, not copied — see the divergences D116-1…D116-6
// in `docs/RENDER-SETTINGS-MACOS.md`.
//
// What this file does NOT do (pinned, so a later session
// does not mistake the model for a renderer): there is no
// Filament world view in this shell yet, so none of these
// values reaches a renderer today — the settings persist
// and the pane edits them (the LOD draw-distance precedent),
// and the live-consumer wiring (a session adapter + the
// C-ABI surface) lands with the renderer cycle. The
// `MacDisplayPowerMonitor` observes the real display +
// power state, but its telemetry feeds the pane's live
// V-Sync summary only — no renderer consumes it yet.

// MARK: - Constants + clamps (WorldRenderOptimization.kt:307-351)

/// Pure, testable render-optimization heuristics, transliterated
/// from the trunk's `WorldRenderOptimization` object
/// (`WorldRenderOptimization.kt:307`). The trunk's values are
/// the authority — including where the trunk's own `Prefs.kt`
/// KDoc comments disagree with them (F116.1: the KDoc says
/// "64..256 m, default 160 m", "300..2000, default 1200" and
/// "0.5x..2.0x, default 1.0x"; the constants the getters
/// actually use are 32..512 / 128, 300..2500 / 1000 and
/// 0.5..4.0 / 1.25 — this port follows the constants).
enum MacWorldRenderOptimization {
    static let minDrawDistanceMeters: Float = 32
    static let maxDrawDistanceMeters: Float = 512
    static let defaultDrawDistanceMeters: Float = 128

    static let minDrawnObjects = 300
    static let maxDrawnObjects = 2500
    static let defaultDrawnObjects = 1000

    static let minLodFactor: Float = 0.5
    static let maxLodFactor: Float = 4.0
    static let defaultLodFactor: Float = 1.25

    /// Max avatar render complexity (ARC) before the
    /// JellyDoll fallback — mirror cycle 344 (the
    /// QuickPrefsDrawer slider): the trunk's
    /// `AvatarComplexity` limits are 15,000..350,000
    /// but `Prefs.kt:224-227` coerces the stored
    /// value to 20,000..350,000, default 120,000 —
    /// this port follows the `Prefs` coerce, as the
    /// drawer does.
    static let minMaxAvatarComplexity = 20_000
    static let maxMaxAvatarComplexity = 350_000
    static let defaultMaxAvatarComplexity = 120_000

    static let defaultDynamicResMinScale: Float = 0.70
    static let batterySaverTargetFps = 30
    static let batterySaverFrameIntervalNs: Int64 = 1_000_000_000 / 30
    static let batterySaverFrameToleranceNs: Int64 = 2_000_000
    static let batterySaverMinResScale: Float = 0.50
    static let batterySaverMaxResScale: Float = 0.72
    static let shadowMaxCasterDistance: Float = 96
    static let shadowTinyObjectRadius: Float = 0.28
    static let shadowTinyObjectMaxDistance: Float = 28
    static let shadowMinOpaqueAlpha: Float = 0.35
    static let streamingSyncIntervalNs: Int64 = 120_000_000
    static let idleSyncIntervalNs: Int64 = 500_000_000
    static let priorityAvatarRangeMeters: Float = 32

    static func clampDrawDistance(_ meters: Float) -> Float {
        min(max(meters, minDrawDistanceMeters), maxDrawDistanceMeters)
    }

    static func clampMaxObjects(_ count: Int) -> Int {
        min(max(count, minDrawnObjects), maxDrawnObjects)
    }

    static func clampLodFactor(_ factor: Float) -> Float {
        min(max(factor, minLodFactor), maxLodFactor)
    }

    static func clampMaxAvatarComplexity(_ arc: Int) -> Int {
        min(max(arc, minMaxAvatarComplexity), maxMaxAvatarComplexity)
    }

    /// Decide whether an object should cast shadows into the
    /// sun/projector shadow maps (`WorldRenderOptimization.kt:361`).
    /// The trunk takes a `SimObject`; this shell has no shared
    /// scene-object type in this file, so the object half is
    /// abstracted to the four values the decision actually
    /// reads — the decision tree itself is verbatim:
    /// HUD never casts; avatars cast within 96 m; otherwise the
    /// shadow horizon is min(draw × 0.65, 96 m); tiny props
    /// (radius < 0.28 m) beyond 28 m are sub-texel noise; prims
    /// whose faces are all below 0.35 alpha cast nothing.
    static func shouldCastShadows(
        isAvatar: Bool,
        isPrim: Bool,
        defaultAlpha: Float,
        explicitFaceAlphas: [Float],
        hud: Bool,
        distanceMeters: Float,
        boundingRadiusMeters: Float,
        drawDistanceMeters: Float
    ) -> Bool {
        if hud { return false }
        if isAvatar { return distanceMeters <= shadowMaxCasterDistance }
        let maxShadowDist = min(drawDistanceMeters * 0.65, shadowMaxCasterDistance)
        if distanceMeters > maxShadowDist { return false }
        if boundingRadiusMeters < shadowTinyObjectRadius
            && distanceMeters > shadowTinyObjectMaxDistance { return false }
        if isPrim {
            let hasShadowingFace: Bool
            if explicitFaceAlphas.isEmpty {
                hasShadowingFace = defaultAlpha >= shadowMinOpaqueAlpha
            } else {
                hasShadowingFace = defaultAlpha >= shadowMinOpaqueAlpha
                    || explicitFaceAlphas.contains { $0 >= shadowMinOpaqueAlpha }
            }
            if !hasShadowingFace { return false }
        }
        return true
    }

    /// The minimum dynamic-resolution scale for Filament's
    /// `DynamicResolutionOptions` (`WorldRenderOptimization.kt:395`):
    /// lower draw/object budgets scale slightly more
    /// aggressively under GPU load.
    static func dynamicResolutionMinScale(drawDistanceMeters: Float, maxDrawnObjects: Int) -> Float {
        if drawDistanceMeters <= 104 || maxDrawnObjects <= 750 { return 0.60 }
        if drawDistanceMeters >= 220 && maxDrawnObjects >= 1600 { return 0.80 }
        return defaultDynamicResMinScale
    }

    /// The resolved Filament dynamic-resolution scaling profile
    /// for the active graphics + power mode
    /// (`WorldRenderOptimization.kt:408`): Battery Saver forces
    /// 50–72% scale with lightweight upscaling; otherwise the
    /// profile follows the dynamic-resolution toggle and the
    /// budget tier.
    static func resolveRenderResolutionProfile(
        dynamicResolutionEnabled: Bool,
        drawDistanceMeters: Float,
        maxDrawnObjects: Int,
        batterySaverEnabled: Bool
    ) -> MacRenderResolutionProfile {
        if batterySaverEnabled {
            return MacRenderResolutionProfile(
                enabled: true,
                minScale: batterySaverMinResScale,
                maxScale: batterySaverMaxResScale,
                highQualityUpscaling: false)
        }
        return MacRenderResolutionProfile(
            enabled: dynamicResolutionEnabled,
            minScale: dynamicResolutionMinScale(
                drawDistanceMeters: drawDistanceMeters, maxDrawnObjects: maxDrawnObjects),
            maxScale: 1.0,
            highQualityUpscaling: true)
    }

    /// The pure frame-pacing gate (`WorldRenderOptimization.kt:437`):
    /// with Battery Saver on, skips intermediate display vsyncs
    /// so rendering stays capped at 30 FPS across 60/90/120 Hz
    /// displays. The 2 ms tolerance keeps normal vsync jitter
    /// from dropping steady 60 Hz pacing to 20 FPS. Cubemap
    /// capture bypasses the cap.
    static func shouldRenderFrame(
        frameTimeNanos: Int64,
        lastRenderedFrameNanos: Int64,
        batterySaverEnabled: Bool,
        capturingCubemap: Bool = false
    ) -> Bool {
        if !batterySaverEnabled || capturingCubemap || lastRenderedFrameNanos == 0 { return true }
        let elapsedNs = frameTimeNanos - lastRenderedFrameNanos
        if elapsedNs < 0 { return true }
        return elapsedNs >= (batterySaverFrameIntervalNs - batterySaverFrameToleranceNs)
    }

    /// Detect which SL `MacGraphicsPreset` matches the current
    /// settings, or `nil` if customized
    /// (`WorldRenderOptimization.kt:452`).
    static func matchingPreset(_ snapshot: MacGraphicsQualitySnapshot) -> MacGraphicsPreset? {
        MacGraphicsPreset.allCases.first { preset in
            abs(preset.drawDistanceMeters - snapshot.drawDistanceMeters) < 1
                && preset.maxDrawnObjects == snapshot.maxDrawnObjects
                && abs(preset.lodFactor - snapshot.lodFactor) < 0.05
                && preset.dynamicResolutionEnabled == snapshot.dynamicResolutionEnabled
                && preset.shadowDetail == snapshot.shadowDetail
                && preset.glowOn == snapshot.glowOn
                && preset.dynamicSkyIbl == snapshot.dynamicSkyIbl
        }
    }

    /// Estimate the nearest SL quality slider step (0..6) for
    /// display when settings are customized
    /// (`WorldRenderOptimization.kt:466`).
    static func nearestPresetLevel(_ snapshot: MacGraphicsQualitySnapshot) -> Int {
        if let match = matchingPreset(snapshot) { return match.level }
        var best = MacGraphicsPreset.mid
        var bestScore = Float.greatestFiniteMagnitude
        for preset in MacGraphicsPreset.allCases {
            let score =
                abs(preset.drawDistanceMeters - snapshot.drawDistanceMeters) / 64
                + Float(abs(preset.maxDrawnObjects - snapshot.maxDrawnObjects)) / 400
                + abs(preset.lodFactor - snapshot.lodFactor) * 1.2
                + Float(abs(preset.shadowDetail - snapshot.shadowDetail)) * 1.6
                + (preset.dynamicSkyIbl == snapshot.dynamicSkyIbl ? 0 : 1.2)
                + (preset.glowOn == snapshot.glowOn ? 0 : 0.8)
                + (preset.dynamicResolutionEnabled == snapshot.dynamicResolutionEnabled ? 0 : 0.6)
            if score < bestScore {
                bestScore = score
                best = preset
            }
        }
        return best.level
    }

    /// Streaming priority tier for 3D scene candidate ordering
    /// (`WorldRenderOptimization.kt:480`): 0 = own avatar and
    /// own body attachments (always first); 1 = nearby other
    /// avatars and their body attachments (within 32 m);
    /// 2 = world prims/meshes and distant avatars.
    static func avatarStreamingPriorityTier(
        isAvatar: Bool,
        isSelfAvatar: Bool,
        isBodyAttachment: Bool,
        isSelfAttachment: Bool,
        distSq: Float
    ) -> Int {
        if isSelfAvatar || isSelfAttachment { return 0 }
        if (isAvatar || isBodyAttachment)
            && distSq <= priorityAvatarRangeMeters * priorityAvatarRangeMeters { return 1 }
        return 2
    }

    /// Scene-sync polling interval: faster while meshes or
    /// textures are still streaming in
    /// (`WorldRenderOptimization.kt:499`).
    static func syncIntervalNanos(hasPendingStreams: Bool) -> Int64 {
        hasPendingStreams ? streamingSyncIntervalNs : idleSyncIntervalNs
    }

    /// Whether a non-HUD face is completely hidden (discarded
    /// via masked invisible appearance): `IMG_INVISIBLE` /
    /// transparent texture always hides; alpha <= 0.01 hides
    /// unless PBR forces opaque; a fully-transparent decoded
    /// texture hides on non-BoM faces unless PBR forces opaque
    /// (BoM classic alpha wearables clear alpha while RGB
    /// carries baked skin). Mirror cycle 429, Android PR73
    /// bc125f74 `shouldHideTransparentFace`.
    static func shouldHideTransparentFace(
        hud: Bool,
        isInvisibleTexture: Bool,
        alpha: Float,
        isBom: Bool,
        pbrAlphaMode: MacAlphaMode?,
        textureFullyTransparent: Bool = false
    ) -> Bool {
        if hud { return false }
        if isInvisibleTexture { return true }
        if pbrAlphaMode == .opaque { return false }
        if alpha <= 0.01 { return true }
        return !isBom && textureFullyTransparent
    }

    /// Whether a rigged face requires CPU skinning (cycle 429,
    /// PR73). With `prim_lit_skinned`, `prim_lit_skinned_mask`
    /// and `prim_unlit_skinned`, opaque, hidden, BoM,
    /// alpha-cutout, alpha-blended, PBR MASK/BLEND and
    /// fullbright faces all stay GPU-skinned; CPU fallback only
    /// when the needed skinned variant failed to compile / is
    /// unavailable on the Metal backend. Replaces the pre-PR73
    /// opaque-only rule (fullbright/alpha/invisible -> CPU).
    static func faceRequiresCpuSkinning(
        fullbright: Bool,
        alpha: Float,
        isInvisible: Bool,
        isBom: Bool,
        textureHasAlpha: Bool,
        textureFullyTransparent: Bool,
        alphaMode: MacAlphaMode? = nil,
        glow: Float = 0,
        hasMaskedSkinnedShader: Bool = true,
        hasUnlitSkinnedShader: Bool = true
    ) -> Bool {
        let hidden = shouldHideTransparentFace(
            hud: false, isInvisibleTexture: isInvisible,
            alpha: alpha, isBom: isBom, pbrAlphaMode: alphaMode,
            textureFullyTransparent: textureFullyTransparent)
        if hidden { return !hasMaskedSkinnedShader }
        if isBom {
            let pbrOpaque = alphaMode == .opaque
            if !pbrOpaque && alpha < 0.99 { return !hasUnlitSkinnedShader }
            if textureHasAlpha && !textureFullyTransparent {
                return !hasMaskedSkinnedShader
            }
            return false
        }
        if fullbright { return !hasUnlitSkinnedShader }
        switch alphaMode ?? .opaque {
        case .mask:
            return glow > 0 ? !hasUnlitSkinnedShader : !hasMaskedSkinnedShader
        case .blend:
            return !hasUnlitSkinnedShader
        case .opaque:
            return (alpha < 0.99 || textureHasAlpha)
                ? !hasUnlitSkinnedShader : false
        }
    }

    /// Whether a rigged mesh is safe to draw with the opaque
    /// GPU-skinned shader (`WorldRenderOptimization.kt:524`).
    static func canUseOpaqueGpuSkinning(
        gpuSkinningEnabled: Bool,
        materialReady: Bool,
        cpuSkinRequired: Bool,
        boneCount: Int,
        allFacesRigged: Bool,
        anyFaceRequiresCpu: Bool
    ) -> Bool {
        gpuSkinningEnabled
            && materialReady
            && !cpuSkinRequired
            && (1...255).contains(boneCount)
            && allFacesRigged
            && !anyFaceRequiresCpu
    }
}

/// Resolved Filament dynamic-resolution scaling profile for the
/// active graphics + power mode (`WorldRenderOptimization.kt:336`).
struct MacRenderResolutionProfile: Equatable {
    var enabled: Bool
    var minScale: Float
    var maxScale: Float
    var highQualityUpscaling: Bool
}

// MARK: - Presets + snapshot + saved-preset codec (WorldRenderOptimization.kt:14-305)

/// Second Life–standard 7-step Quality & Speed graphics presets
/// (`Low` through `Ultra`), matching the official SL Viewer and
/// Firestorm Preferences → Graphics ladder while staying within
/// safe mobile Filament GPU budgets
/// (`WorldRenderOptimization.kt:14`). Values verbatim — the
/// ladder is the trunk's, including the `RECOMMENDED` = Mid
/// choice and the `byKey("balanced")` → Mid alias.
enum MacGraphicsPreset: Int, CaseIterable, Equatable {
    case low = 0
    case lowMid = 1
    case mid = 2
    case midHigh = 3
    case high = 4
    case highUltra = 5
    case ultra = 6

    var level: Int { rawValue }

    var key: String {
        switch self {
        case .low: return "low"
        case .lowMid: return "low_mid"
        case .mid: return "mid"
        case .midHigh: return "mid_high"
        case .high: return "high"
        case .highUltra: return "high_ultra"
        case .ultra: return "ultra"
        }
    }

    var label: String {
        switch self {
        case .low: return "Low"
        case .lowMid: return "Low-Mid"
        case .mid: return "Mid"
        case .midHigh: return "Mid-High"
        case .high: return "High"
        case .highUltra: return "High+"
        case .ultra: return "Ultra"
        }
    }

    /// The short label the trunk's preset chips show
    /// (`shortLabel`): identical to `label` on every rung —
    /// the trunk keeps both fields, and the one rung where
    /// they differ is High-Ultra ("High+" short, "High-Ultra"
    /// long). Kept as its own property so the chip text
    /// matches the trunk exactly.
    var shortLabel: String {
        switch self {
        case .highUltra: return "High+"
        default: return label
        }
    }

    var summary: String {
        switch self {
        case .low: return "64m draw · 500 objects · 0.75x LOD · no shadows · max battery"
        case .lowMid: return "96m draw · 750 objects · 1.0x LOD · dynamic sky · no shadows"
        case .mid: return "128m draw · 1000 objects · 1.25x LOD · sun shadows · glow on"
        case .midHigh: return "160m draw · 1300 objects · 1.5x LOD · crisp sun shadows · dynamic res"
        case .high: return "224m draw · 1600 objects · 2.0x LOD · sun + projector shadows · native res"
        case .highUltra: return "320m draw · 2000 objects · 2.5x LOD · high-res shadows & projectors"
        case .ultra: return "512m draw · 2500 objects · 4.0x LOD · max shadows, VRAM & avatars"
        }
    }

    var drawDistanceMeters: Float {
        switch self {
        case .low: return 64
        case .lowMid: return 96
        case .mid: return 128
        case .midHigh: return 160
        case .high: return 224
        case .highUltra: return 320
        case .ultra: return 512
        }
    }

    var maxDrawnObjects: Int {
        switch self {
        case .low: return 500
        case .lowMid: return 750
        case .mid: return 1000
        case .midHigh: return 1300
        case .high: return 1600
        case .highUltra: return 2000
        case .ultra: return 2500
        }
    }

    var lodFactor: Float {
        switch self {
        case .low: return 0.75
        case .lowMid: return 1.0
        case .mid: return 1.25
        case .midHigh: return 1.5
        case .high: return 2.0
        case .highUltra: return 2.5
        case .ultra: return 4.0
        }
    }

    var dynamicResolutionEnabled: Bool {
        switch self {
        case .low, .lowMid, .mid, .midHigh: return true
        case .high, .highUltra, .ultra: return false
        }
    }

    var dynamicResolutionMinScale: Float {
        switch self {
        case .low: return 0.60
        case .lowMid: return 0.65
        case .mid: return 0.70
        case .midHigh: return 0.75
        case .high: return 0.85
        case .highUltra: return 0.90
        case .ultra: return 1.0
        }
    }

    /// 0 = no shadow maps, 1 = Sun/Moon, 2 = Sun/Moon + projectors.
    var shadowDetail: Int {
        switch self {
        case .low, .lowMid: return 0
        case .mid, .midHigh: return 1
        case .high, .highUltra, .ultra: return 2
        }
    }

    var shadowResolutionScale: Float {
        switch self {
        case .low: return 0.5
        case .lowMid, .mid: return 0.75
        case .midHigh, .high: return 1.0
        case .highUltra: return 1.25
        case .ultra: return 1.5
        }
    }

    var glowOn: Bool {
        switch self {
        case .low, .lowMid: return false
        case .mid, .midHigh, .high, .highUltra, .ultra: return true
        }
    }

    var dynamicSkyIbl: Bool {
        switch self {
        case .low: return false
        case .lowMid, .mid, .midHigh, .high, .highUltra, .ultra: return true
        }
    }

    var gpuSkinningEnabled: Bool { true }

    var vramBudgetMb: Int {
        switch self {
        case .low: return 128
        case .lowMid: return 192
        case .mid: return 256
        case .midHigh: return 320
        case .high: return 512
        case .highUltra: return 768
        case .ultra: return 1024
        }
    }

    var maxAvatarComplexity: Int {
        switch self {
        case .low: return 50_000
        case .lowMid: return 80_000
        case .mid: return 120_000
        case .midHigh: return 160_000
        case .high: return 200_000
        case .highUltra: return 260_000
        case .ultra: return 350_000
        }
    }

    func toSnapshot() -> MacGraphicsQualitySnapshot {
        MacGraphicsQualitySnapshot(
            drawDistanceMeters: drawDistanceMeters,
            maxDrawnObjects: maxDrawnObjects,
            lodFactor: lodFactor,
            dynamicResolutionEnabled: dynamicResolutionEnabled,
            shadowDetail: shadowDetail,
            shadowResolutionScale: shadowResolutionScale,
            glowOn: glowOn,
            dynamicSkyIbl: dynamicSkyIbl,
            gpuSkinningEnabled: gpuSkinningEnabled,
            vramBudgetMb: vramBudgetMb,
            maxAvatarComplexity: maxAvatarComplexity)
    }

    static let recommended = MacGraphicsPreset.mid

    static func byLevel(_ level: Int) -> MacGraphicsPreset {
        MacGraphicsPreset(rawValue: min(max(level, 0), 6)) ?? .mid
    }

    static func byKey(_ key: String?) -> MacGraphicsPreset {
        if key?.lowercased() == "balanced" { return .mid }
        return allCases.first { $0.key.lowercased() == key?.lowercased() } ?? .recommended
    }
}

/// Complete snapshot of all Second Life–style 3D graphics
/// settings for preset matching, user-saved custom presets
/// (Firestorm / SL Viewer parity), and live diagnostics
/// (`WorldRenderOptimization.kt:198`).
struct MacGraphicsQualitySnapshot: Equatable {
    var drawDistanceMeters: Float
    var maxDrawnObjects: Int
    var lodFactor: Float
    var dynamicResolutionEnabled: Bool
    var shadowDetail: Int
    var shadowResolutionScale: Float
    var glowOn: Bool
    var dynamicSkyIbl: Bool
    var gpuSkinningEnabled: Bool
    var vramBudgetMb: Int
    var maxAvatarComplexity: Int

    /// The codec defaults — the values `SavedGraphicsPresetCodec.decode`
    /// fills in for missing keys (`WorldRenderOptimization.kt:285-295`).
    /// They are the Mid preset's values, so a snapshot built from
    /// the graphics-owned fields plus these companions matches
    /// Mid exactly (D116-3).
    static let codecDefaults = MacGraphicsQualitySnapshot(
        drawDistanceMeters: MacWorldRenderOptimization.defaultDrawDistanceMeters,
        maxDrawnObjects: MacWorldRenderOptimization.defaultDrawnObjects,
        lodFactor: MacWorldRenderOptimization.defaultLodFactor,
        dynamicResolutionEnabled: true,
        shadowDetail: 1,
        shadowResolutionScale: 1.0,
        glowOn: true,
        dynamicSkyIbl: true,
        gpuSkinningEnabled: true,
        vramBudgetMb: 256,
        maxAvatarComplexity: 120_000)

    func clamped() -> MacGraphicsQualitySnapshot {
        MacGraphicsQualitySnapshot(
            drawDistanceMeters: MacWorldRenderOptimization.clampDrawDistance(drawDistanceMeters),
            maxDrawnObjects: MacWorldRenderOptimization.clampMaxObjects(maxDrawnObjects),
            lodFactor: MacWorldRenderOptimization.clampLodFactor(lodFactor),
            dynamicResolutionEnabled: dynamicResolutionEnabled,
            shadowDetail: min(max(shadowDetail, 0), 2),
            shadowResolutionScale: min(max(shadowResolutionScale, 0.5), 1.5),
            glowOn: glowOn,
            dynamicSkyIbl: dynamicSkyIbl,
            gpuSkinningEnabled: gpuSkinningEnabled,
            vramBudgetMb: min(max(vramBudgetMb, 64), 1024),
            maxAvatarComplexity: min(max(maxAvatarComplexity, 20_000), 350_000))
    }

    func approxEquals(_ other: MacGraphicsQualitySnapshot) -> Bool {
        abs(drawDistanceMeters - other.drawDistanceMeters) < 1
            && maxDrawnObjects == other.maxDrawnObjects
            && abs(lodFactor - other.lodFactor) < 0.05
            && dynamicResolutionEnabled == other.dynamicResolutionEnabled
            && shadowDetail == other.shadowDetail
            && abs(shadowResolutionScale - other.shadowResolutionScale) < 0.05
            && glowOn == other.glowOn
            && dynamicSkyIbl == other.dynamicSkyIbl
            && gpuSkinningEnabled == other.gpuSkinningEnabled
            && vramBudgetMb == other.vramBudgetMb
            && maxAvatarComplexity == other.maxAvatarComplexity
    }
}

/// A user-saved named graphics preset (e.g. "Clubbing",
/// "Photography", "Sailing"), mirroring Second Life /
/// Firestorm's Save/Load Graphics Preset workflow
/// (`WorldRenderOptimization.kt:239`).
struct MacSavedGraphicsPreset: Equatable {
    var name: String
    var snapshot: MacGraphicsQualitySnapshot
}

/// Pure JSON codec for persisting user-saved graphics presets
/// (`WorldRenderOptimization.kt:245`). The JSON shape is the
/// trunk's, key for key — a preset JSON written by Android
/// decodes identically here, and one written here decodes
/// identically on Android: a JSON array of objects with keys
/// `name`, `draw`, `objs`, `lod`, `dynRes`, `shadows`,
/// `shadowScale`, `glow`, `skyIbl`, `gpuSkin`, `vram`, `arc`.
/// Decode is fail-open: bad JSON, a nameless entry, or a
/// missing field falls back to the codec defaults or drops
/// the entry — never fatal.
enum MacSavedGraphicsPresetCodec {
    static let maxSavedPresets = 12
    static let maxPresetNameLength = 32

    static func sanitizeName(_ raw: String) -> String {
        let collapsed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return String(collapsed.prefix(maxPresetNameLength))
    }

    static func encode(_ presets: [MacSavedGraphicsPreset]) -> String {
        var arr: [[String: Any]] = []
        for preset in presets.prefix(maxSavedPresets) {
            let s = preset.snapshot.clamped()
            arr.append([
                "name": sanitizeName(preset.name),
                "draw": Double(s.drawDistanceMeters),
                "objs": s.maxDrawnObjects,
                "lod": Double(s.lodFactor),
                "dynRes": s.dynamicResolutionEnabled,
                "shadows": s.shadowDetail,
                "shadowScale": Double(s.shadowResolutionScale),
                "glow": s.glowOn,
                "skyIbl": s.dynamicSkyIbl,
                "gpuSkin": s.gpuSkinningEnabled,
                "vram": s.vramBudgetMb,
                "arc": s.maxAvatarComplexity,
            ])
        }
        guard let data = try? JSONSerialization.data(withJSONObject: arr, options: []),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    static func decode(_ raw: String?) -> [MacSavedGraphicsPreset] {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let data = raw.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        var out: [MacSavedGraphicsPreset] = []
        for obj in arr {
            let name = sanitizeName(obj["name"] as? String ?? "")
            guard !name.isEmpty else { continue }
            let snap = MacGraphicsQualitySnapshot(
                drawDistanceMeters: Float((obj["draw"] as? NSNumber)?.doubleValue
                    ?? Double(MacWorldRenderOptimization.defaultDrawDistanceMeters)),
                maxDrawnObjects: (obj["objs"] as? NSNumber)?.intValue
                    ?? MacWorldRenderOptimization.defaultDrawnObjects,
                lodFactor: Float((obj["lod"] as? NSNumber)?.doubleValue
                    ?? Double(MacWorldRenderOptimization.defaultLodFactor)),
                dynamicResolutionEnabled: (obj["dynRes"] as? NSNumber)?.boolValue ?? true,
                shadowDetail: (obj["shadows"] as? NSNumber)?.intValue ?? 1,
                shadowResolutionScale: Float((obj["shadowScale"] as? NSNumber)?.doubleValue ?? 1.0),
                glowOn: (obj["glow"] as? NSNumber)?.boolValue ?? true,
                dynamicSkyIbl: (obj["skyIbl"] as? NSNumber)?.boolValue ?? true,
                gpuSkinningEnabled: (obj["gpuSkin"] as? NSNumber)?.boolValue ?? true,
                vramBudgetMb: (obj["vram"] as? NSNumber)?.intValue ?? 256,
                maxAvatarComplexity: (obj["arc"] as? NSNumber)?.intValue ?? 120_000
            ).clamped()
            out.append(MacSavedGraphicsPreset(name: name, snapshot: snap))
        }
        return Array(out.prefix(maxSavedPresets))
    }
}

// MARK: - V-Sync + power state (AdaptiveVSyncController.kt)

/// User-selectable V-Sync and frame-pacing policy for the
/// Filament 3D viewport (`AdaptiveVSyncController.kt:8`).
/// Keys, labels and summaries verbatim — the persisted key is
/// the trunk's `vsync_mode` string (`adaptive` / `strict` /
/// `low_latency`), so a value carried over from Android
/// resolves to the same mode here.
enum MacVSyncMode: String, CaseIterable, Equatable {
    case adaptive
    case strict
    case lowLatency = "low_latency"

    var key: String { rawValue }

    var label: String {
        switch self {
        case .adaptive: return "Adaptive V-Sync"
        case .strict: return "Strict V-Sync"
        case .lowLatency: return "Low Latency"
        }
    }

    var shortLabel: String {
        switch self {
        case .adaptive: return "Adaptive"
        case .strict: return "Strict"
        case .lowLatency: return "Low Latency"
        }
    }

    var summary: String {
        switch self {
        case .adaptive:
            return "Dynamically balances frame latency and tearing prevention from live display refresh rate, battery/thermal state, and GPU load"
        case .strict:
            return "Locks every frame to display V-Sync with extra GPU headroom to prevent tearing and micro-stutter"
        case .lowLatency:
            return "Minimizes frame queuing and presentation headroom for fastest camera and touch response"
        }
    }

    static let `default` = MacVSyncMode.adaptive

    static func byKey(_ key: String?) -> MacVSyncMode {
        allCases.first { $0.key.lowercased() == key?.lowercased() } ?? .default
    }
}

/// Snapshot of current device power and thermal conditions
/// used by `MacAdaptiveVSyncController`
/// (`AdaptiveVSyncController.kt:44`).
struct MacDevicePowerState: Equatable {
    var isCharging: Bool = false
    var batteryPercent: Int = 100
    var osPowerSaveMode: Bool = false
    var thermalThrottling: Bool = false
    var appBatterySaver: Bool = false

    /// True when OS/app power saving, thermal pressure, or low
    /// unplugged battery warrants 30 FPS eco pacing.
    var isPowerConstrained: Bool {
        appBatterySaver
            || osPowerSaveMode
            || thermalThrottling
            || (!isCharging && (1...Self.lowBatteryThresholdPercent).contains(batteryPercent))
    }

    /// True when running unplugged on normal battery without
    /// thermal or power-save pressure.
    var isUnpluggedNormal: Bool {
        !isCharging && !isPowerConstrained
    }

    static let lowBatteryThresholdPercent = 20
    static let moderateBatteryThresholdPercent = 40
}

/// Resolved Filament + display presentation pacing parameters
/// (`AdaptiveVSyncController.kt:71`).
///
/// D116-5 — the two Android-surface fields are carried
/// verbatim so the trunk's decision goldens pin exactly, but
/// they are NOT applied on macOS: `surfaceFrameRateHint` is
/// Android's `Surface.setFrameRate` hint (macOS has no such
/// call — the display link drives presentation), and
/// `fixedSourceCompatibility` is Android's
/// `Surface.FRAME_RATE_COMPATIBILITY_FIXED_SOURCE` (on macOS
/// the display-link cadence is the enforcement). The renderer
/// cycle reads `vsyncInterval`, `targetFps`, `headRoomRatio`,
/// `scaleRate` and `historySize` from this decision.
struct MacVSyncDecision: Equatable {
    var mode: MacVSyncMode
    var displayRefreshHz: Float
    /// Integer V-Sync divisor (1 = full refresh, 2 = half refresh, 4 = 30 FPS on 120 Hz).
    var vsyncInterval: Int
    /// Effective presentation target in frames per second.
    var targetFps: Float
    /// Android `Surface.setFrameRate` hint (0 = leave display refresh unchanged). Carried, not applied on macOS (D116-5).
    var surfaceFrameRateHint: Float
    /// Filament `Renderer.FrameRateOptions.headRoomRatio`.
    var headRoomRatio: Float
    /// Filament `Renderer.FrameRateOptions.scaleRate`.
    var scaleRate: Float
    /// Filament `Renderer.FrameRateOptions.history`.
    var historySize: Int
    /// Android fixed-source compatibility. Carried, not applied on macOS (D116-5).
    var fixedSourceCompatibility: Bool
    /// True when adaptive load backpressure stepped the interval down to prevent tearing/judder.
    var steppedDownForLoad: Bool
    /// Compact telemetry tag for Settings and the 3D HUD strip.
    var statusBadge: String
}

/// Pure Adaptive V-Sync controller balancing input latency and
/// tearing prevention using live display refresh rate, device
/// power & thermal state, and hysteresis-filtered GPU
/// backpressure (`AdaptiveVSyncController.kt:101`). A value
/// type with the same hysteresis (step down after 6 behind
/// frames, step back up after 90 healthy ones) — the trunk's
/// `recordFrameHealth` returns whether the step-down state
/// transitioned (requiring a renderer update).
struct MacAdaptiveVSyncController {
    private var consecutiveBehindFrames = 0
    private var consecutiveHealthyFrames = 0
    private(set) var isSteppedDownForLoad = false

    let stepDownBehindFrames: Int
    let stepUpHealthyFrames: Int

    init(
        stepDownBehindFrames: Int = Self.defaultStepDownBehindFrames,
        stepUpHealthyFrames: Int = Self.defaultStepUpHealthyFrames
    ) {
        self.stepDownBehindFrames = stepDownBehindFrames
        self.stepUpHealthyFrames = stepUpHealthyFrames
    }

    /// Records whether the GPU fell behind the target V-Sync
    /// deadline on the latest frame. Returns `true` if the load
    /// step-down state transitioned (requiring a renderer update).
    mutating func recordFrameHealth(gpuFallenBehind: Bool) -> Bool {
        if gpuFallenBehind {
            consecutiveBehindFrames += 1
            consecutiveHealthyFrames = 0
            if !isSteppedDownForLoad && consecutiveBehindFrames >= stepDownBehindFrames {
                isSteppedDownForLoad = true
                return true
            }
        } else {
            consecutiveBehindFrames = 0
            if isSteppedDownForLoad {
                consecutiveHealthyFrames += 1
                if consecutiveHealthyFrames >= stepUpHealthyFrames {
                    isSteppedDownForLoad = false
                    consecutiveHealthyFrames = 0
                    return true
                }
            }
        }
        return false
    }

    /// Clears adaptive GPU-load hysteresis (e.g. when switching
    /// modes or resuming).
    mutating func resetLoadState() {
        consecutiveBehindFrames = 0
        consecutiveHealthyFrames = 0
        isSteppedDownForLoad = false
    }

    /// Resolves concrete Filament + display frame-pacing
    /// parameters for the active mode, display refresh rate,
    /// and power snapshot (`AdaptiveVSyncController.kt:147`).
    func resolve(mode: MacVSyncMode, displayRefreshHz: Float, power: MacDevicePowerState) -> MacVSyncDecision {
        let refreshHz = Self.sanitizeRefreshHz(displayRefreshHz)

        // Explicit in-app Battery Saver always caps cleanly to
        // 30 FPS regardless of V-Sync mode.
        if power.appBatterySaver {
            let ecoDivisor = Self.divisorForTarget(
                refreshHz, Float(MacWorldRenderOptimization.batterySaverTargetFps))
            let ecoFps = min(refreshHz / Float(ecoDivisor),
                             Float(MacWorldRenderOptimization.batterySaverTargetFps))
            return MacVSyncDecision(
                mode: mode,
                displayRefreshHz: refreshHz,
                vsyncInterval: ecoDivisor,
                targetFps: ecoFps,
                surfaceFrameRateHint: Float(MacWorldRenderOptimization.batterySaverTargetFps),
                headRoomRatio: 0.12,
                scaleRate: 0.15,
                historySize: 12,
                fixedSourceCompatibility: true,
                steppedDownForLoad: false,
                statusBadge: "Eco \(Int(ecoFps.rounded()))Hz")
        }

        switch mode {
        case .strict:
            return MacVSyncDecision(
                mode: mode,
                displayRefreshHz: refreshHz,
                vsyncInterval: 1,
                targetFps: refreshHz,
                surfaceFrameRateHint: refreshHz,
                headRoomRatio: 0.15,
                scaleRate: 0.125,
                historySize: 15,
                fixedSourceCompatibility: true,
                steppedDownForLoad: false,
                statusBadge: "Strict \(Int(refreshHz.rounded()))Hz")
        case .lowLatency:
            return MacVSyncDecision(
                mode: mode,
                displayRefreshHz: refreshHz,
                vsyncInterval: 1,
                targetFps: refreshHz,
                surfaceFrameRateHint: 0,
                headRoomRatio: 0.0,
                scaleRate: 0.20,
                historySize: 5,
                fixedSourceCompatibility: false,
                steppedDownForLoad: false,
                statusBadge: "Low-Lat \(Int(refreshHz.rounded()))Hz")
        case .adaptive:
            return resolveAdaptive(refreshHz: refreshHz, power: power)
        }
    }

    private func resolveAdaptive(refreshHz: Float, power: MacDevicePowerState) -> MacVSyncDecision {
        // 1. OS Battery Saver, thermal throttling, or low
        // unplugged battery -> clean 30 FPS divisor.
        if power.isPowerConstrained {
            let divisor = Self.divisorForTarget(
                refreshHz, Float(MacWorldRenderOptimization.batterySaverTargetFps))
            let fps = min(refreshHz / Float(divisor),
                          Float(MacWorldRenderOptimization.batterySaverTargetFps))
            let reason: String
            if power.thermalThrottling { reason = "thermal" }
            else if power.osPowerSaveMode { reason = "saver" }
            else { reason = "low-bat" }
            return MacVSyncDecision(
                mode: .adaptive,
                displayRefreshHz: refreshHz,
                vsyncInterval: divisor,
                targetFps: fps,
                surfaceFrameRateHint: Float(MacWorldRenderOptimization.batterySaverTargetFps),
                headRoomRatio: 0.12,
                scaleRate: 0.15,
                historySize: 12,
                fixedSourceCompatibility: true,
                steppedDownForLoad: false,
                statusBadge: "Adapt \(Int(fps.rounded()))Hz (\(reason))")
        }

        // 2. Unplugged normal battery: balance smoothness &
        // power on high-refresh displays.
        if power.isUnpluggedNormal {
            if refreshHz >= Self.highRefresh120ThresholdHz {
                // 120 Hz / 144 Hz on battery -> clean half-rate
                // (60 / 72 FPS), or quarter-rate if GPU overloaded.
                let baseDivisor = 2
                let effectiveDivisor: Int
                if isSteppedDownForLoad {
                    effectiveDivisor = max(Self.divisorForTarget(
                        refreshHz, Float(MacWorldRenderOptimization.batterySaverTargetFps)), 3)
                } else {
                    effectiveDivisor = baseDivisor
                }
                let fps = refreshHz / Float(effectiveDivisor)
                return MacVSyncDecision(
                    mode: .adaptive,
                    displayRefreshHz: refreshHz,
                    vsyncInterval: effectiveDivisor,
                    targetFps: fps,
                    surfaceFrameRateHint: fps,
                    headRoomRatio: isSteppedDownForLoad ? 0.12 : 0.10,
                    scaleRate: 0.16,
                    historySize: 10,
                    fixedSourceCompatibility: true,
                    steppedDownForLoad: isSteppedDownForLoad,
                    statusBadge: "Adapt \(Int(fps.rounded()))Hz")
            }

            if refreshHz >= Self.highRefresh90ThresholdHz {
                // 90 Hz on battery: step to tear-free 45 Hz when
                // battery <= 40% or GPU behind; otherwise hint
                // 60 Hz for seamless LTPO/VRR panels while
                // keeping clean native pacing.
                let stepHalf = isSteppedDownForLoad
                    || (1...MacDevicePowerState.moderateBatteryThresholdPercent)
                        .contains(power.batteryPercent)
                let divisor = stepHalf ? 2 : 1
                let fps = refreshHz / Float(divisor)
                let surfaceHint: Float = stepHalf ? fps : 60
                return MacVSyncDecision(
                    mode: .adaptive,
                    displayRefreshHz: refreshHz,
                    vsyncInterval: divisor,
                    targetFps: fps,
                    surfaceFrameRateHint: surfaceHint,
                    headRoomRatio: stepHalf ? 0.12 : 0.09,
                    scaleRate: 0.16,
                    historySize: 10,
                    fixedSourceCompatibility: stepHalf,
                    steppedDownForLoad: isSteppedDownForLoad,
                    statusBadge: "Adapt \(Int(fps.rounded()))Hz")
            }

            // 60 Hz on battery: lock 60 FPS with balanced
            // headroom, step to tear-free 30 FPS under GPU load.
            let divisor = isSteppedDownForLoad ? 2 : 1
            let fps = refreshHz / Float(divisor)
            return MacVSyncDecision(
                mode: .adaptive,
                displayRefreshHz: refreshHz,
                vsyncInterval: divisor,
                targetFps: fps,
                surfaceFrameRateHint: fps,
                headRoomRatio: isSteppedDownForLoad ? 0.12 : 0.08,
                scaleRate: 0.16,
                historySize: 9,
                fixedSourceCompatibility: isSteppedDownForLoad,
                steppedDownForLoad: isSteppedDownForLoad,
                statusBadge: "Adapt \(Int(fps.rounded()))Hz")
        }

        // 3. Plugged in & cool: favor low latency at native
        // refresh rate, stepping cleanly to half-rate only if
        // the GPU falls behind.
        let divisor = isSteppedDownForLoad ? 2 : 1
        let fps = refreshHz / Float(divisor)
        return MacVSyncDecision(
            mode: .adaptive,
            displayRefreshHz: refreshHz,
            vsyncInterval: divisor,
            targetFps: fps,
            surfaceFrameRateHint: fps,
            headRoomRatio: isSteppedDownForLoad ? 0.12 : 0.06,
            scaleRate: 0.18,
            historySize: isSteppedDownForLoad ? 11 : 7,
            fixedSourceCompatibility: isSteppedDownForLoad,
            steppedDownForLoad: isSteppedDownForLoad,
            statusBadge: isSteppedDownForLoad
                ? "Adapt \(Int(fps.rounded()))Hz (load)"
                : "Adapt \(Int(fps.rounded()))Hz")
    }

    static let defaultRefreshHz: Float = 60
    static let minRefreshHz: Float = 24
    static let maxRefreshHz: Float = 240
    static let highRefresh90ThresholdHz: Float = 85
    static let highRefresh120ThresholdHz: Float = 110
    static let defaultStepDownBehindFrames = 6
    static let defaultStepUpHealthyFrames = 90
    static let framePacingToleranceNs: Int64 = 2_000_000

    static func sanitizeRefreshHz(_ rawHz: Float) -> Float {
        if rawHz.isNaN || rawHz.isInfinite || rawHz <= 0 { return defaultRefreshHz }
        return min(max(rawHz, minRefreshHz), maxRefreshHz)
    }

    static func divisorForTarget(_ refreshHz: Float, _ targetFps: Float) -> Int {
        if targetFps <= 0 { return 1 }
        return min(max(Int((refreshHz / targetFps).rounded()), 1), 8)
    }

    /// Pure display-link frame gate honoring
    /// `decision.vsyncInterval` and `decision.targetFps`
    /// across 60/90/120/144 Hz panels without causing
    /// double-skip judder
    /// (`AdaptiveVSyncController.kt:342`).
    static func shouldRenderFrame(
        frameTimeNanos: Int64,
        lastRenderedFrameNanos: Int64,
        decision: MacVSyncDecision,
        capturingCubemap: Bool = false
    ) -> Bool {
        if capturingCubemap || lastRenderedFrameNanos == 0 || decision.vsyncInterval <= 1 {
            return true
        }
        let elapsedNs = frameTimeNanos - lastRenderedFrameNanos
        if elapsedNs < 0 { return true }
        let targetIntervalNs = Int64(1_000_000_000.0 / Double(max(decision.targetFps, 1)))
        return elapsedNs >= max(targetIntervalNs - framePacingToleranceNs, 0)
    }
}

// MARK: - Display + power monitor (DevicePowerDisplayMonitor.kt, macOS translation)

/// Live hardware snapshot of display refresh timing and
/// power/thermal state (`DevicePowerDisplayMonitor.kt:22`).
struct MacDisplayPowerTelemetry: Equatable {
    var refreshRateHz: Float = MacAdaptiveVSyncController.defaultRefreshHz
    var appVsyncOffsetNanos: Int64 = 0
    var presentationDeadlineNanos: Int64 = 16_666_666
    var powerState: MacDevicePowerState = MacDevicePowerState()
}

/// Observes the real macOS display refresh rate, Low Power
/// Mode, and thermal state — the trunk's
/// `DevicePowerDisplayMonitor` translated to macOS parameters
/// (D116-4):
///
/// * Refresh rate: the main display's `CGDisplayMode` refresh
///   rate (`CGDisplayModeGetRefreshRate`). Variable-refresh
///   (ProMotion) displays report 0 — the controller sanitizes
///   that to the 60 Hz default, the same fallback the trunk
///   uses for an unknown rate. Re-read on
///   `didChangeScreenParametersNotification` (display added,
///   removed, or reconfigured) and on `refresh()`.
/// * OS power save: `ProcessInfo.isLowPowerModeEnabled` — the
///   macOS Low Power Mode, the trunk's `PowerManager.isPowerSaveMode`
///   equivalent.
/// * Thermal: `ProcessInfo.thermalState` — `.serious` or
///   `.critical` counts as throttling, the trunk's
///   `>= THERMAL_STATUS_MODERATE` equivalent.
/// * Battery: NOT read on this path. A desktop Mac has no
///   battery API without IOKit, and this cycle invents no
///   IOKit read — the monitor reports the plugged-in desktop
///   assumption (`isCharging = true`, `batteryPercent = 100`),
///   so the adaptive controller takes the plugged-in branch
///   (D116-4). A laptop battery read via IOKit is O116.4.
/// * V-Sync offset / presentation deadline: macOS exposes no
///   per-display `appVsyncOffsetNanos` /
///   `presentationDeadlineNanos` — the fields carry the
///   trunk's defaults (0 / one 60 Hz frame) and the display
///   link owns the real deadline (D116-4).
///
/// The monitor feeds the Settings pane's live V-Sync summary
/// only — no renderer consumes its telemetry yet (no Filament
/// world view in this shell).
@MainActor
@Observable
final class MacDisplayPowerMonitor {
    private(set) var telemetry: MacDisplayPowerTelemetry

    @ObservationIgnored private var appBatterySaverFlag = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private var observer: NSObjectProtocol?

    init() {
        self.telemetry = MacDisplayPowerTelemetry()
        refresh()
    }

    func start() {
        if started {
            refresh()
            return
        }
        started = true
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    func stop() {
        if !started { return }
        started = false
        if let observer {
            NotificationCenter.default.removeObserver(observer)
            self.observer = nil
        }
    }

    func updateAppBatterySaver(_ enabled: Bool) {
        appBatterySaverFlag = enabled
        if telemetry.powerState.appBatterySaver != enabled {
            telemetry.powerState.appBatterySaver = enabled
        }
    }

    func refresh() {
        let snapshot = readCurrentSnapshot(appBatterySaver: appBatterySaverFlag)
        if telemetry != snapshot { telemetry = snapshot }
    }

    private func readCurrentSnapshot(appBatterySaver: Bool) -> MacDisplayPowerTelemetry {
        let displayID = CGMainDisplayID()
        var refreshHz = MacAdaptiveVSyncController.defaultRefreshHz
        if let mode = CGDisplayCopyDisplayMode(displayID) {
            let rate = CGDisplayModeGetRefreshRate(mode)
            if rate > 0 {
                refreshHz = MacAdaptiveVSyncController.sanitizeRefreshHz(Float(rate))
            }
        }
        let processInfo = ProcessInfo.processInfo
        let osPowerSave = processInfo.isLowPowerModeEnabled
        let thermalState = processInfo.thermalState
        let thermalThrottling = thermalState == .serious || thermalState == .critical
        let deadlineNs = Int64(1_000_000_000.0 / Double(refreshHz))
        return MacDisplayPowerTelemetry(
            refreshRateHz: refreshHz,
            appVsyncOffsetNanos: 0,
            presentationDeadlineNanos: deadlineNs,
            powerState: MacDevicePowerState(
                isCharging: true,
                batteryPercent: 100,
                osPowerSaveMode: osPowerSave,
                thermalThrottling: thermalThrottling,
                appBatterySaver: appBatterySaver))
    }
}

// MARK: - Settings (Prefs.kt render keys, macOS shape)

/// The graphics-quality settings the macOS shell holds — the
/// trunk's `Prefs.kt` render keys (`Prefs.kt:217-294`) in the
/// macOS shape. Defaults are the trunk constants' defaults
/// (F116.1), not the stale KDoc numbers: draw 128 m, objects
/// 1000, LOD 1.25x, dynamic resolution on, Battery Saver off,
/// V-Sync adaptive, predictive preloading on, haptics on.
///
/// The snapshot companions (shadow detail, shadow scale, glow,
/// dynamic sky, GPU skinning, VRAM budget, max avatar
/// complexity) are carried for preset matching and codec
/// round-trip at their codec defaults — the live values for
/// those live in their own panes/stores (Shadows, Glow, LOD,
/// RenderMode) and are NOT overwritten when a graphics preset
/// is applied this cycle (D116-3, O116.2). A preset's saved
/// JSON still round-trips all eleven fields verbatim.
struct MacGraphicsQualitySettings: Equatable {
    /// 3D viewport draw distance in metres (32..512, default 128).
    var drawDistanceMeters: Float = MacWorldRenderOptimization.defaultDrawDistanceMeters
    /// Maximum rendered objects in the 3D scene (300..2500, default 1000).
    var maxDrawnObjects: Int = MacWorldRenderOptimization.defaultDrawnObjects
    /// Mesh Level-of-Detail bias factor (`RenderVolumeLODFactor`, 0.5x..4.0x, default 1.25x).
    var lodFactor: Float = MacWorldRenderOptimization.defaultLodFactor
    /// Filament GPU-timed dynamic resolution scaling (on by default).
    var dynamicResolutionEnabled: Bool = true
    /// Battery Saver mode: 50–72% render scale + 30 FPS cap (off by default).
    var batterySaverEnabled: Bool = false
    /// V-Sync & frame pacing policy key (`adaptive` / `strict` / `low_latency`; default `adaptive`).
    var vsyncModeKey: String = MacVSyncMode.default.key
    /// Predictive frustum mipmap preloading (on by default).
    var predictiveTexturePreloading: Bool = true
    /// Tactile haptic feedback — PREF KEY ONLY (D116-2): macOS
    /// has no haptics infra, so this cycle persists the key and
    /// the pane shows it as stored-but-inert. No haptics are
    /// implemented, triggered, or faked.
    var hapticFeedbackEnabled: Bool = true
    /// Adaptive quality (DeltaFPS, pc be19cf5b slice 5, cycle
    /// 142): when on, the frame-rate controller steps the
    /// applied preset down on sustained low FPS and back up on
    /// sustained headroom, never above the preset the user
    /// picked. On by default; the 3D view does not exist yet,
    /// so no FPS sample arrives and the level stays put (O142-1).
    var adaptiveQualityEnabled: Bool = true

    /// Glow / Bloom post-processing — mirror cycle 344 (the
    /// QuickPrefsDrawer toggle): the trunk's `RenderGlow`
    /// default, on (`Glow.kt: GLOW_DEFAULT = true`). A
    /// stored field now (was snapshot-only via the codec
    /// defaults) so the Quick Prefs drawer and the
    /// Graphics pane share one value — the preset
    /// matching in `snapshot()` used to compare the
    /// codec default, never the user's setting.
    var glowOn: Bool = true
    /// Max avatar render complexity (ARC) before the
    /// JellyDoll fallback — mirror cycle 344 (the
    /// QuickPrefsDrawer slider): default 120,000,
    /// clamp 20,000..350,000, 5,000 step
    /// (`Prefs.kt:224-227`). A stored field now, for
    /// the same reason as `glowOn` above.
    var maxAvatarComplexity: Int = MacWorldRenderOptimization.defaultMaxAvatarComplexity

    var vsyncMode: MacVSyncMode { MacVSyncMode.byKey(vsyncModeKey) }

    /// The snapshot for preset matching: the graphics-owned
    /// fields plus the codec defaults for the companions
    /// (D116-3). Matches a built-in preset exactly when the
    /// companion panes sit at those defaults (the Mid values).
    func snapshot() -> MacGraphicsQualitySnapshot {
        var snap = MacGraphicsQualitySnapshot.codecDefaults
        snap.drawDistanceMeters = drawDistanceMeters
        snap.maxDrawnObjects = maxDrawnObjects
        snap.lodFactor = lodFactor
        snap.dynamicResolutionEnabled = dynamicResolutionEnabled
        snap.glowOn = glowOn
        snap.maxAvatarComplexity = maxAvatarComplexity
        return snap
    }

    /// Apply a preset's graphics-owned fields (D116-3: the
    /// companions are NOT applied to the Shadows/Glow/LOD/
    /// RenderMode stores this cycle).
    func applyingPreset(_ preset: MacGraphicsPreset) -> MacGraphicsQualitySettings {
        var next = self
        let snap = preset.toSnapshot()
        next.drawDistanceMeters = snap.drawDistanceMeters
        next.maxDrawnObjects = snap.maxDrawnObjects
        next.lodFactor = snap.lodFactor
        next.dynamicResolutionEnabled = snap.dynamicResolutionEnabled
        next.glowOn = snap.glowOn
        next.maxAvatarComplexity = snap.maxAvatarComplexity
        return next
    }

    /// Apply a saved preset's graphics-owned fields (same
    /// D116-3 scope as `applyingPreset`).
    func applyingSavedPreset(_ preset: MacSavedGraphicsPreset) -> MacGraphicsQualitySettings {
        var next = self
        let snap = preset.snapshot.clamped()
        next.drawDistanceMeters = snap.drawDistanceMeters
        next.maxDrawnObjects = snap.maxDrawnObjects
        next.lodFactor = snap.lodFactor
        next.dynamicResolutionEnabled = snap.dynamicResolutionEnabled
        next.glowOn = snap.glowOn
        next.maxAvatarComplexity = snap.maxAvatarComplexity
        return next
    }

    static let trunkDefaults = MacGraphicsQualitySettings()

    static func clampedDrawDistance(_ value: Double) -> Float {
        MacWorldRenderOptimization.clampDrawDistance(Float(value))
    }

    static func clampedMaxObjects(_ value: Double) -> Int {
        MacWorldRenderOptimization.clampMaxObjects(Int(value.rounded()))
    }

    static func clampedLodFactor(_ value: Double) -> Float {
        MacWorldRenderOptimization.clampLodFactor(Float(value))
    }
}

// MARK: - Persistence (per account, UserDefaults — cycle-116 brief)

/// Owns the graphics-quality settings for one account: loads
/// the stored values (or the trunk defaults when nothing is
/// stored), persists every change.
///
/// Per-account UserDefaults (the cycle-116 brief): keys are
/// `linkpoint.graphics.<sanitizedAccount>.<trunk-key>`, so two
/// accounts on one Mac keep separate graphics settings and
/// the trunk key names stay verbatim after the prefix for
/// auditability. A nil account shows the trunk defaults and
/// persists nothing — another account's settings must never
/// leak into the pane (the RenderMode `setAccount` precedent).
/// The saved-presets JSON lives under the same prefix at
/// `saved_graphics_presets_v1` — the trunk's key, so a presets
/// JSON carried over from Android decodes identically.
///
/// Divergence note (D116-7): the RenderMode store is
/// file-based (D57.9) because its exceptions file is a
/// core-format file the user can hand-edit; these settings
/// have no core-format file, so UserDefaults is the home —
/// the LOD precedent (`LodSettingsStore`). A later
/// consolidation cycle may move all of them to one home; until
/// then the store is the one seam that moves./// This store is the persistence owner only — no renderer
/// reads it yet (no Filament world view, no C-ABI surface
/// for these settings). The session adapter wiring lands
/// with the renderer cycle.
@MainActor
@Observable
final class MacGraphicsQualitySettingsStore {
    private(set) var settings: MacGraphicsQualitySettings
    private(set) var savedPresets: [MacSavedGraphicsPreset]

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — the key-prefix name, so two
    /// accounts on one Mac keep separate graphics settings.
    private(set) var account: String?

    @ObservationIgnored private let defaults: UserDefaults

    init(account: String? = nil, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.account = account
        self.settings = Self.loadSettings(account: account, from: defaults)
        self.savedPresets = Self.loadSavedPresets(account: account, from: defaults)
    }

    /// Point the store at another account (called when the login
    /// changes): reloads that account's values, or the trunk
    /// defaults when it has none. A nil account clears back to
    /// the defaults.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        settings = Self.loadSettings(account: account, from: defaults)
        savedPresets = Self.loadSavedPresets(account: account, from: defaults)
    }

    /// Replace the settings and persist them immediately.
    /// Called from the Settings pane; the session adapter picks
    /// the new value up on the next apply once it exists.
    func update(_ newValue: MacGraphicsQualitySettings) {
        guard newValue != settings else { return }
        settings = newValue
        save()
    }

    /// Apply a built-in preset's graphics-owned fields,
    /// persisted (D116-3 scope).
    func applyPreset(_ preset: MacGraphicsPreset) {
        update(settings.applyingPreset(preset))
    }

    /// Apply a saved preset's graphics-owned fields, persisted
    /// (D116-3 scope).
    func applySavedPreset(_ preset: MacSavedGraphicsPreset) {
        update(settings.applyingSavedPreset(preset))
    }

    /// Save the current settings as a named preset. Returns
    /// false when the name is empty after sanitizing or the
    /// preset already exists under that name (case-insensitive)
    /// — the trunk overwrites on save; this shell refuses the
    /// duplicate and the pane tells the user to delete the old
    /// one first (D116-6: no silent overwrite of a named preset).
    /// A saved preset with the same name but different values is
    /// therefore never silently replaced.
    @discardableResult
    func savePreset(named rawName: String) -> Bool {
        let name = MacSavedGraphicsPresetCodec.sanitizeName(rawName)
        guard !name.isEmpty else { return false }
        guard !savedPresets.contains(where: { $0.name.lowercased() == name.lowercased() }) else {
            return false
        }
        var next = savedPresets
        next.append(MacSavedGraphicsPreset(name: name, snapshot: settings.snapshot()))
        savedPresets = Array(next.prefix(MacSavedGraphicsPresetCodec.maxSavedPresets))
        savePresets()
        return true
    }

    /// Delete a saved preset by name (case-insensitive).
    func deleteSavedPreset(named name: String) {
        guard savedPresets.contains(where: { $0.name.lowercased() == name.lowercased() }) else { return }
        savedPresets.removeAll { $0.name.lowercased() == name.lowercased() }
        savePresets()
    }

    /// Back to the trunk-recommended Mid preset, persisted.
    func resetToRecommended() {
        update(settings.applyingPreset(.recommended))
    }

    /// Back to every trunk default, persisted.
    func resetToTrunkDefaults() {
        update(.trunkDefaults)
    }

    private static func keyPrefix(account: String?) -> String? {
        guard let account else { return nil }
        return "linkpoint.graphics.\(MacViewerModeStore.sanitizedAccount(account))"
    }

    private static func loadSettings(account: String?, from defaults: UserDefaults) -> MacGraphicsQualitySettings {
        var settings = MacGraphicsQualitySettings.trunkDefaults
        guard let prefix = keyPrefix(account: account) else { return settings }
        if defaults.object(forKey: "\(prefix).draw_distance_meters") != nil {
            settings.drawDistanceMeters = MacWorldRenderOptimization.clampDrawDistance(
                defaults.float(forKey: "\(prefix).draw_distance_meters"))
        }
        if defaults.object(forKey: "\(prefix).max_drawn_objects") != nil {
            settings.maxDrawnObjects = MacWorldRenderOptimization.clampMaxObjects(
                defaults.integer(forKey: "\(prefix).max_drawn_objects"))
        }
        if defaults.object(forKey: "\(prefix).mesh_lod_factor") != nil {
            settings.lodFactor = MacWorldRenderOptimization.clampLodFactor(
                defaults.float(forKey: "\(prefix).mesh_lod_factor"))
        }
        if defaults.object(forKey: "\(prefix).dynamic_resolution_enabled") != nil {
            settings.dynamicResolutionEnabled = defaults.bool(forKey: "\(prefix).dynamic_resolution_enabled")
        }
        if defaults.object(forKey: "\(prefix).battery_saver_enabled") != nil {
            settings.batterySaverEnabled = defaults.bool(forKey: "\(prefix).battery_saver_enabled")
        }
        if defaults.object(forKey: "\(prefix).vsync_mode") != nil {
            let key = defaults.string(forKey: "\(prefix).vsync_mode") ?? MacVSyncMode.default.key
            settings.vsyncModeKey = MacVSyncMode.byKey(key).key
        }
        if defaults.object(forKey: "\(prefix).predictive_texture_preloading") != nil {
            settings.predictiveTexturePreloading = defaults.bool(forKey: "\(prefix).predictive_texture_preloading")
        }
        if defaults.object(forKey: "\(prefix).haptic_feedback_enabled") != nil {
            settings.hapticFeedbackEnabled = defaults.bool(forKey: "\(prefix).haptic_feedback_enabled")
        }
        if defaults.object(forKey: "\(prefix).adaptive_quality_enabled") != nil {
            settings.adaptiveQualityEnabled = defaults.bool(forKey: "\(prefix).adaptive_quality_enabled")
        }
        // Mirror cycle 344 (QuickPrefsDrawer): glow +
        // max avatar complexity are stored fields now —
        // the trunk's keys verbatim under this prefix,
        // like the rest. Absent keys keep the trunk
        // defaults (glow on, ARC 120,000).
        if defaults.object(forKey: "\(prefix).glow_on") != nil {
            settings.glowOn = defaults.bool(forKey: "\(prefix).glow_on")
        }
        if defaults.object(forKey: "\(prefix).max_avatar_complexity") != nil {
            settings.maxAvatarComplexity = MacWorldRenderOptimization.clampMaxAvatarComplexity(
                defaults.integer(forKey: "\(prefix).max_avatar_complexity"))
        }
        return settings
    }

    private static func loadSavedPresets(account: String?, from defaults: UserDefaults) -> [MacSavedGraphicsPreset] {
        guard let prefix = keyPrefix(account: account) else { return [] }
        return MacSavedGraphicsPresetCodec.decode(defaults.string(forKey: "\(prefix).saved_graphics_presets_v1"))
    }

    private func save() {
        guard let prefix = Self.keyPrefix(account: account) else { return }
        defaults.set(settings.drawDistanceMeters, forKey: "\(prefix).draw_distance_meters")
        defaults.set(settings.maxDrawnObjects, forKey: "\(prefix).max_drawn_objects")
        defaults.set(settings.lodFactor, forKey: "\(prefix).mesh_lod_factor")
        defaults.set(settings.dynamicResolutionEnabled, forKey: "\(prefix).dynamic_resolution_enabled")
        defaults.set(settings.batterySaverEnabled, forKey: "\(prefix).battery_saver_enabled")
        defaults.set(settings.vsyncModeKey, forKey: "\(prefix).vsync_mode")
        defaults.set(settings.predictiveTexturePreloading, forKey: "\(prefix).predictive_texture_preloading")
        defaults.set(settings.hapticFeedbackEnabled, forKey: "\(prefix).haptic_feedback_enabled")
        defaults.set(settings.adaptiveQualityEnabled, forKey: "\(prefix).adaptive_quality_enabled")
        defaults.set(settings.glowOn, forKey: "\(prefix).glow_on")
        defaults.set(settings.maxAvatarComplexity, forKey: "\(prefix).max_avatar_complexity")
    }

    private func savePresets() {
        guard let prefix = Self.keyPrefix(account: account) else { return }
        defaults.set(
            MacSavedGraphicsPresetCodec.encode(savedPresets),
            forKey: "\(prefix).saved_graphics_presets_v1")
    }
}


// MARK: - GPU skinning variants + cache keys (mirror cycle 429, Android PR73 bc125f74)
//
// macOS translation: Filament on Metal, no GLES leg. The two
// new Android materials are the contract for the Metal
// material set (not yet compiled here — no matc/Xcode on this
// VM, Apple proof pending):
// - prim_lit_skinned_mask: lit, blending masked,
//   maskThreshold 0.5, doubleSided false, vertexDomain
//   object, requires uv0/tangents/boneIndices/boneWeights;
//   params baseColorMap/baseColorFactor/useBaseColorMap/
//   metallicFactor/roughnessFactor/emissiveFactor/
//   glowStrength/uvTransform/uvRotation/useNormalMap/
//   normalMap/useMrMap/mrMap/useEmissiveMap/emissiveMap.
//   Alpha-cutout, BoM cutout (cutoff 0.5) and hidden faces
//   (invisible appearance, cutoff 1.0).
// - prim_unlit_skinned: unlit, blending transparent,
//   depthWrite false, doubleSided false, vertexDomain
//   object, worldNrm variable, same requires; params
//   uColor/uLightDir/uLightColor/uAmbientColor/uGlow/
//   uUseTexture/uFullbright/uUvXform/uRotation/uTexture.
//   Alpha-blended and fullbright rigged faces; counts as a
//   blend face for pass ordering (Android hasBlendFace).
// Bone cap: 1...255 (canUseOpaqueGpuSkinning, unchanged);
// per-face compaction (MacSharedRenderResourcePool) lets a
// Bento face under the cap GPU-skin even when the whole
// skeleton exceeds it. No avatar draw surface consumes this
// yet on macOS — contract/policy only, wiring is catch-up.

enum MacSkinnedMaterialVariant: String {
    case lit = "prim_lit_skinned"
    case litMasked = "prim_lit_skinned_mask"
    case unlit = "prim_unlit_skinned"
    static let maskThreshold: Float = 0.5
    static let bomCutoff: Float = 0.5
    static let hiddenCutoff: Float = 1.0
    var countsAsBlendFace: Bool { self == .unlit }
}

/// Android `LitSkinnedMaterialKey` + PR73 `masked`/`cutoff`
/// (ofMasked sets masked=true; plain of() masked=false,
/// cutoff=0). Texture handles are opaque IDs here (Metal
/// texture identity), never pointers.
struct MacLitSkinnedMaterialKey: Hashable {
    var masked: Bool = false
    var cutoff: Float = 0
    var glow: Float
    var colorR: Float; var colorG: Float
    var colorB: Float; var colorA: Float
    var textureId: UInt64
    var repeatU: Float; var repeatV: Float
    var offsetU: Float; var offsetV: Float
    var rotation: Float
    var roughness: Float; var metallic: Float
    var baseColorR: Float; var baseColorG: Float
    var baseColorB: Float; var baseColorA: Float
    var emissiveR: Float; var emissiveG: Float; var emissiveB: Float
    var normalId: UInt64; var mrId: UInt64; var emissiveId: UInt64
    var doubleSided: Bool
}

/// Android PR73 `UnlitSkinnedMaterialKey`, field-for-field.
struct MacUnlitSkinnedMaterialKey: Hashable {
    var colorR: Float; var colorG: Float
    var colorB: Float; var colorA: Float
    var glow: Float
    var fullbright: Bool
    var textureId: UInt64
    var repeatU: Float; var repeatV: Float
    var offsetU: Float; var offsetV: Float
    var rotation: Float
    var doubleSided: Bool
}

enum MacGpuSkinning429TestVectors {
    static func run() -> [String] {
        typealias O = MacWorldRenderOptimization
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func cpu(
            fullbright: Bool = false, alpha: Float = 1,
            invisible: Bool = false, bom: Bool = false,
            texAlpha: Bool = false, texClear: Bool = false,
            mode: MacAlphaMode? = nil, glow: Float = 0,
            masked: Bool = true, unlit: Bool = true
        ) -> Bool {
            O.faceRequiresCpuSkinning(
                fullbright: fullbright, alpha: alpha,
                isInvisible: invisible, isBom: bom,
                textureHasAlpha: texAlpha,
                textureFullyTransparent: texClear,
                alphaMode: mode, glow: glow,
                hasMaskedSkinnedShader: masked,
                hasUnlitSkinnedShader: unlit)
        }
        check("opaque-gpu", !cpu())
        check("fullbright-gpu", !cpu(fullbright: true))
        check("fullbright-no-unlit-cpu", cpu(fullbright: true, unlit: false))
        check("alpha-blend-gpu", !cpu(alpha: 0.5))
        check("hidden-gpu", !cpu(invisible: true))
        check("hidden-no-masked-cpu", cpu(invisible: true, masked: false))
        check("alpha-zero-hidden", !cpu(alpha: 0))
        check("alpha-zero-pbr-opaque-gpu", !cpu(alpha: 0, mode: .opaque, masked: false))
        check("bom-clear-gpu", !cpu(bom: true, texAlpha: true, texClear: true, masked: false))
        check("bom-cutout-masked", cpu(bom: true, texAlpha: true, masked: false))
        check("bom-alpha-unlit", cpu(bom: true, alpha: 0.5, unlit: false))
        check("mask-gpu", !cpu(mode: .mask))
        check("mask-glow-unlit", cpu(mode: .mask, glow: 0.2, unlit: false))
        check("blend-unlit", cpu(mode: .blend, unlit: false))
        check("tex-alpha-unlit", cpu(texAlpha: true, unlit: false))
        check("hide-hud-never", !O.shouldHideTransparentFace(
            hud: true, isInvisibleTexture: true, alpha: 0,
            isBom: false, pbrAlphaMode: nil))
        check("variant-names",
            MacSkinnedMaterialVariant.litMasked.rawValue == "prim_lit_skinned_mask"
            && MacSkinnedMaterialVariant.unlit.countsAsBlendFace
            && MacSkinnedMaterialVariant.hiddenCutoff == 1.0)
        return failures
    }
}
