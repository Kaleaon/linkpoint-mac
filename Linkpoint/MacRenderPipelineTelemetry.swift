import Foundation

// MARK: - Render pipeline telemetry (mirror cycle 369, Android 853f4c00 materials half)
//
// Swift mirror of the trunk's `RenderPipelineTelemetry`
// (`core/src/main/kotlin/app/linkpoint/core/diagnostics/
// SceneDiagnostics.kt:212-228` at Android `853f4c00`) plus
// the diagnostics formatter section the trunk appends for
// it (`SceneDiagnostics.kt:686-695`) — translated to macOS
// parameters:
//
// - The trunk carries the telemetry on
//   `SceneDiagnosticsSnapshot.pipelineTelemetry`
//   (`SceneDiagnostics.kt:255`) and formats it from
//   `SceneDiagnosticsFormatter`. macOS has NO scene
//   diagnostics snapshot yet (no world view, no 3D
//   diagnostics inspector — O369-2), so the field lands
//   here as a standalone model plus a formatter the
//   existing diagnostics surface can already consume:
//   `MacDiagnosticsSummary.lines` takes an optional
//   `pipelineTelemetry` and appends this section, so the
//   telemetry is visible in the Diagnostics sheet the day
//   a caller holds one. When the macOS scene-diagnostics
//   snapshot lands, it carries this same struct as its
//   `pipelineTelemetry` field and this formatter moves
//   under it — the struct does not change.
// - `backendLabel` is the macOS parameter: the Filament
//   leg reports "Filament (Metal)"; the GLES leg the trunk
//   reports ("OpenGL ES 3.0"/"OpenGL ES 2.0") has no macOS
//   analogue and is never emitted here.
// - Number formatting mirrors the trunk's `f2` / `f3`
//   (`"%.2f"` / `"%.3f"`); the golden strings are pinned
//   in `MacFilamentRenderPolicyTestVectors` (V6).
// - Apple proof pending — no Xcode compile on this VM.

/// Render-pipeline & post-processing telemetry for one
/// diagnostics snapshot (trunk `RenderPipelineTelemetry`,
/// `SceneDiagnostics.kt:212-228`).
struct MacRenderPipelineTelemetry: Equatable {
    /// Renderer backend label, e.g. "Filament (Metal)".
    var backendLabel: String
    var postProcessingEnabled: Bool
    /// Tone-mapping label: "LINEAR" when bloom is active,
    /// "ACES" on the GLES leg, "OFF" / "DIRECT" when the
    /// post-process plan is disabled.
    var toneMapping: String
    var bloomEnabled: Bool
    var bloomStrength: Float
    var bloomLevels: Int
    var bloomHighlightClamp: Float
    var viewFogEnabled: Bool
    var viewFogIblColor: Bool
    var dynamicResolutionEnabled: Bool
    var maxRenderScalePercent: Int
    var auroraSkyActive: Bool
    var godRaysActive: Bool
    var godRaysStrength: Float
    var refractionPassActive: Bool
}

/// Markdown formatter for the telemetry section (trunk
/// `SceneDiagnosticsFormatter` telemetry block,
/// `SceneDiagnostics.kt:686-695`).
enum MacRenderPipelineTelemetryFormatter {
    /// The section lines, in the trunk's order and wording,
    /// so a macOS diagnostics dump reads the same as an
    /// Android one for the same frame state.
    static func markdownLines(_ telemetry: MacRenderPipelineTelemetry) -> [String] {
        [
            "## Render Pipeline & Post-Processing Telemetry",
            "- **Backend:** `\(telemetry.backendLabel)` · **Post-Processing:** `\(telemetry.postProcessingEnabled)` · **Tone Mapping:** `\(telemetry.toneMapping)`",
            "- **Bloom:** enabled=`\(telemetry.bloomEnabled)`, strength=`\(String(format: "%.3f", telemetry.bloomStrength))`, levels=`\(telemetry.bloomLevels)`, highlightClamp=`\(String(format: "%.2f", telemetry.bloomHighlightClamp))`",
            "- **Filament View Fog:** enabled=`\(telemetry.viewFogEnabled)`, iblColor=`\(telemetry.viewFogIblColor)`",
            "- **Dynamic Resolution:** enabled=`\(telemetry.dynamicResolutionEnabled)`, maxScale=`\(telemetry.maxRenderScalePercent)%`",
            "- **Atmosphere & Offscreen Passes:** auroraSky=`\(telemetry.auroraSkyActive)`, godRays=`\(telemetry.godRaysActive)` (strength=`\(String(format: "%.3f", telemetry.godRaysStrength))`), refractionPass=`\(telemetry.refractionPassActive)`",
        ]
    }
}
