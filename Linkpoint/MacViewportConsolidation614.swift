import Foundation

// MARK: - Staged Filament opt-in, combined view effects,
// avatar-excluded LOD histogram (mirror cycle 614)
//
// Origin: Linkpoint-Apple PR #216, merge 845786a4 (head
// 4750e13c), follow-up to PR #208 (merge 887d1fcf) already
// mirrored on macOS in cycle 604
// (MacViewportConsolidation604: one engine per window,
// in-place clamped graphics settings, version-gated ingest
// with kill reconciliation and reset, LOD histogram). Most
// of the #216 body restates #208; the genuine delta in its
// 14-file patch is:
//   * Phase 1 default is the stable Metal engine; Filament
//     is selectable only behind an explicit persisted
//     opt-in ("linkpoint.experimentalFilamentEngine") and
//     only on the full Metal tier, with automatic fallback
//     to reduced Metal plus an honest banner on Filament
//     init failure. The stable path passes the selected
//     backend through instead of forcing reduced.
//   * A combined bridge call configuring SSAO tier, AA
//     mode and SSR together (exact tier table below).
//   * SceneStore.computeLodHistogram extracted; it now
//     excludes avatars as well as HUD (cycle 604 excluded
//     HUD only -- fixed in that file this cycle).
//   * clearSceneStore also resets the ingest tracker
//     (cycle 604 reset already covers this), and
//     single-object updates take a single-object ingest
//     path while empty updates ingest nothing (kills are
//     still reconciled).
//   * CI stops re-downloading the checked-in Filament
//     XCFramework (iOS Appetize only; no macOS analogue).
//
// Defects in the origin NOT copied:
//   * The opt-in setter has no UI caller and the combined
//     view-effects bridge method has no caller at all
//     (header + implementation only) -- dead in the
//     origin. Here they are typed policy entry points the
//     macOS menu/settings adapter binds to (G-614-mac-1).
//   * Toggling the opt-in alone does not remount the iOS
//     host (keyed by backend only). The macOS remount key
//     includes the opt-in, per window.
//   * The non-iOS branch still forces reduced Metal and
//     the new non-UIKit fallback is a placeholder saying
//     the viewport is iOS-only (48 pt touch target, safe
//     areas, hardcoded English) inside the iOS repo.
//     None of that travels; macOS keeps its own shell.
//   * The combined bridge call takes raw integers
//     (invalid AA silently becomes none, SSAO above high
//     clamps) and resets every other AO field. Here the
//     plan is typed and carries only fields it owns; the
//     adapter merges over live options.
//   * latestCameraPosition duplicates the existing eye
//     with a different invented default (z 22 vs 25). No
//     implicit eye here; cycle 604 requires an explicit
//     per-window eye.
//   * Histogram transforms are read after unlocking and
//     non-finite distances slip the draw-distance test;
//     cycle 604 already excludes/counts non-finite.
//   * The HUD-attachment change is a pure refactor
//     (isHud already meant non-avatar HUD point).
//
// macOS parameters, distinct from iOS: the opt-in is a
// checkmarked View-menu / Settings toggle (mouse +
// keyboard) persisted in the macOS defaults domain under
// the same key string; each resizable window decides its
// engine independently and keeps it until its remount key
// changes, so toggling never tears down another window.
// No new entitlement or file access. Filament on Metal
// over base macosArm64/macosX64 frameworks.
// UNVERIFIED-ON-APPLE.

enum MacViewportConsolidation614 {
    static let experimentalFilamentDefaultsKey =
        "linkpoint.experimentalFilamentEngine"

    enum BackendTier: String, Equatable {
        case fullMetal
        case reducedMetal
    }

    enum EngineKind: Equatable {
        case stableMetal
        case experimentalFilament
    }

    struct EngineDecision: Equatable {
        var engine: EngineKind
        var requestedTier: BackendTier
        var activeTier: BackendTier
        /// True only on Filament init failure falling back
        /// to reduced Metal (banner owed).
        var fellBackToReduced: Bool
        /// Tier AND opt-in, so toggling remounts.
        var remountKey: String
    }

    /// Filament only on full Metal with explicit opt-in;
    /// otherwise stable Metal at the selected tier (never
    /// forced reduced). Init failure falls back reduced.
    static func decideEngine(
        tier: BackendTier,
        experimentalOptIn: Bool,
        filamentInitFailed: Bool = false
    ) -> EngineDecision {
        let key = tier.rawValue + "-"
            + (experimentalOptIn ? "filament" : "stable")
        if tier == .fullMetal && experimentalOptIn {
            if filamentInitFailed {
                return EngineDecision(
                    engine: .stableMetal,
                    requestedTier: tier,
                    activeTier: .reducedMetal,
                    fellBackToReduced: true,
                    remountKey: key)
            }
            return EngineDecision(
                engine: .experimentalFilament,
                requestedTier: tier,
                activeTier: .fullMetal,
                fellBackToReduced: false,
                remountKey: key)
        }
        return EngineDecision(
            engine: .stableMetal,
            requestedTier: tier,
            activeTier: tier,
            fellBackToReduced: false,
            remountKey: key)
    }

    enum QualityLevel: Equatable {
        case low, medium, high
    }

    /// Typed form of the origin combined bridge call;
    /// carries only fields it owns, adapter merges.
    struct ViewEffectsPlan: Equatable {
        var ssaoEnabled: Bool
        var ssaoQuality: QualityLevel?
        var ssaoLowPassFilter: QualityLevel?
        var ssaoUpsampling: QualityLevel?
        var ssaoResolution: Double
        var fxaaEnabled: Bool
        var taaEnabled: Bool
        var msaaEnabled: Bool
        var msaaSampleCount: Int
        var ssrEnabled: Bool
    }

    /// Exact origin table: low LOW/LOW/LOW 0.5, medium
    /// MEDIUM/MEDIUM/LOW 0.5, high HIGH/HIGH/HIGH 1.0.
    /// AA mutually exclusive; MSAA 4x or 1.
    static func viewEffects(
        ssao: MacViewportConsolidation604.SsaoQuality,
        antiAliasing: MacViewportConsolidation604.AntiAliasingMode,
        ssrEnabled: Bool
    ) -> ViewEffectsPlan {
        var plan = ViewEffectsPlan(
            ssaoEnabled: ssao != .off,
            ssaoQuality: nil,
            ssaoLowPassFilter: nil,
            ssaoUpsampling: nil,
            ssaoResolution: 0,
            fxaaEnabled: antiAliasing == .fxaa,
            taaEnabled: antiAliasing == .taa,
            msaaEnabled: antiAliasing == .msaa4x,
            msaaSampleCount: antiAliasing == .msaa4x ? 4 : 1,
            ssrEnabled: ssrEnabled)
        switch ssao {
        case .off:
            break
        case .low:
            plan.ssaoQuality = .low
            plan.ssaoLowPassFilter = .low
            plan.ssaoUpsampling = .low
            plan.ssaoResolution = 0.5
        case .medium:
            plan.ssaoQuality = .medium
            plan.ssaoLowPassFilter = .medium
            plan.ssaoUpsampling = .low
            plan.ssaoResolution = 0.5
        case .high:
            plan.ssaoQuality = .high
            plan.ssaoLowPassFilter = .high
            plan.ssaoUpsampling = .high
            plan.ssaoResolution = 1.0
        }
        return plan
    }

    enum IngestMode: Equatable {
        case none
        case single
        case batch
    }

    /// One object: single path. Empty: ingest nothing
    /// (kills still reconciled). Larger: batch.
    static func ingestMode(incomingCount: Int) -> IngestMode {
        if incomingCount <= 0 { return .none }
        if incomingCount == 1 { return .single }
        return .batch
    }
}
