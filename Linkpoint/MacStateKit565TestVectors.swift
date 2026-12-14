// Test vectors for MacStateKit565 (mirror cycle 565).
// Pure Foundation; runAll() returns failure labels, empty = pass.
// UNVERIFIED-ON-APPLE (G-565-mac-2): no Xcode in this sandbox;
// balance-checked and replica-verified on Linux instead.

import Foundation

public enum MacStateKit565TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ label: String, _ condition: Bool) {
            if !condition { failures.append(label) }
        }
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

        // Kind mapping: symbol, accent, container, announcement.
        check("kind-symbols",
              MacStateKind565.allCases.map(\.symbolName)
                == ["tray", "hourglass", "exclamationmark.circle",
                    "cloud.slash"])
        check("kind-accents",
              MacStateKind565.allCases.map(\.accentRole)
                == [.primary, .primary, .error, .warning])
        check("kind-containers",
              MacStateKind565.error.containerRole == .errorTinted
                && MacStateKind565.empty.containerRole == .surfaceLow
                && MacStateKind565.offline.containerRole == .surfaceLow)
        check("kind-announcements",
              MacStateKind565.error.announcementPriority == .assertive
                && MacStateKind565.empty.announcementPriority == .polite
                && MacStateKind565.loading.announcementPriority == .polite
                && MacStateKind565.offline.announcementPriority == .polite)
        check("kind-identifiers",
              MacStateKind565.error.accessibilityIdentifier
                == "linkpoint_state_block_error"
                && MacStateKind565.offline.accessibilityIdentifier
                == "linkpoint_state_block_offline")
        check("kind-border-alpha",
              near(MacStateKind565.error.borderAlpha, 0.45)
                && near(MacStateKind565.empty.borderAlpha, 1))

        // Progress clamp, including origin NaN defect.
        check("progress-nil", MacStateKit565.clampProgress(nil) == nil)
        check("progress-nan", MacStateKit565.clampProgress(.nan) == nil)
        check("progress-low", MacStateKit565.clampProgress(-0.5) == 0)
        check("progress-mid", MacStateKit565.clampProgress(0.42) == 0.42)
        check("progress-high", MacStateKit565.clampProgress(1.75) == 1)
        check("progress-inf",
              MacStateKit565.clampProgress(.infinity) == 1
                && MacStateKit565.clampProgress(-.infinity) == 0)

        // Block width across resizable windows.
        check("width-cap", MacStateKit565.blockWidth(windowWidth: 1200) == 520)
        check("width-mid", MacStateKit565.blockWidth(windowWidth: 432) == 400)
        check("width-floor", MacStateKit565.blockWidth(windowWidth: 200) == 280)
        check("width-nan", MacStateKit565.blockWidth(windowWidth: .nan) == 520)

        // Loading: loader vs determinate track.
        let indeterminate = MacStateBlock565(kind: .loading,
                                             message: "Loading inventory")
        check("loading-loader",
              indeterminate.showsLoader && indeterminate.progress == nil)
        let determinate = MacStateBlock565(kind: .loading,
                                           message: "Downloading",
                                           progress: 1.75)
        check("loading-track",
              !determinate.showsLoader && determinate.progress == 1)
        let nanProgress = MacStateBlock565(kind: .loading,
                                           message: "Downloading",
                                           progress: .nan)
        check("loading-nan-is-indeterminate",
              nanProgress.showsLoader && nanProgress.progress == nil)

        // Progress never renders on non-loading kinds (defect 2).
        let errorBlock = MacStateBlock565(kind: .error, title: "  Failed  ",
                                          message: "Could not connect",
                                          progress: 0.5)
        check("error-no-progress",
              errorBlock.progress == nil && !errorBlock.showsLoader)
        check("title-trimmed", errorBlock.title == "Failed")

        // Blank message falls back to the localisation key.
        let blank = MacStateBlock565(kind: .empty, message: "   ")
        check("blank-message-fallback",
              blank.message == nil
                && blank.messageKey == "state_block_empty_default")
        let offlineBlank = MacStateBlock565(kind: .offline, message: "")
        check("blank-offline-fallback",
              offlineBlank.messageKey == "state_block_offline_default")

        // Text caps.
        let long = MacStateBlock565(
            kind: .empty, title: String(repeating: "t", count: 200),
            message: String(repeating: "m", count: 900))
        check("text-caps",
              long.title?.count == 120 && long.message?.count == 600)

        // Diagnostic: blank nil, short verbatim, long truncated
        // with marker.
        check("diagnostic-blank",
              MacStateKit565.resolvedDiagnostic("  ") == nil
                && MacStateKit565.resolvedDiagnostic(nil) == nil)
        check("diagnostic-short",
              MacStateKit565.resolvedDiagnostic("  boom  ") == "boom")
        let longLog = MacStateKit565.resolvedDiagnostic(
            String(repeating: "x", count: 5000))
        check("diagnostic-truncated",
              longLog?.hasSuffix("[truncated]") == true
                && (longLog?.count ?? 0)
                    == 4000 + MacStateKit565.diagnosticTruncationMarker.count)

        // Actions: label + handler both required, keyboard
        // equivalents assigned.
        let withActions = MacStateBlock565(
            kind: .offline, message: "Offline", primaryLabel: "Retry",
            hasPrimaryHandler: true, secondaryLabel: "Dismiss",
            hasSecondaryHandler: true)
        check("actions-both",
              withActions.actions.map(\.label) == ["Retry", "Dismiss"]
                && withActions.actions.map(\.keyEquivalent)
                    == ["return", "escape"])
        let noHandler = MacStateBlock565(
            kind: .error, message: "Boom", primaryLabel: "Retry",
            hasPrimaryHandler: false, secondaryLabel: "  ",
            hasSecondaryHandler: true)
        check("actions-gated", noHandler.actions.isEmpty)

        // Skeleton card list: default, clamps, fractions.
        let cards = MacSkeletonPlan565.cardList()
        check("cards-default",
              cards.kind == .cardList && cards.bars.count == 6
                && near(cards.bars[0].widthFraction, 0.62)
                && near(cards.bars[2].widthFraction, 0.74)
                && near(cards.bars[1].alphaScale, 0.85))
        check("cards-clamp-low",
              MacSkeletonPlan565.cardList(count: 0).bars.count == 2)
        check("cards-clamp-high",
              MacSkeletonPlan565.cardList(count: 999).bars.count == 24)
        check("cards-label-fallback",
              cards.label == nil && cards.labelKey == "loading_state_default")
        check("cards-label-explicit",
              MacSkeletonPlan565.cardList(label: "Loading search").label
                == "Loading search")

        // Skeleton tree: indent/fraction cycles and clamps.
        let tree = MacSkeletonPlan565.tree()
        check("tree-default",
              tree.bars.count == 5
                && tree.bars.map(\.indent) == [0, 18, 36, 0, 18]
                && near(tree.bars[2].widthFraction, 0.64))
        check("tree-clamp-high",
              MacSkeletonPlan565.tree(rows: 999).bars.count == 24)
        check("tree-clamp-low",
              MacSkeletonPlan565.tree(rows: -3).bars.count == 1)

        // Skeleton detail bars.
        let detail = MacSkeletonPlan565.detail()
        check("detail-bars",
              detail.bars.count == 5
                && near(detail.bars[0].widthFraction, 0.52)
                && near(detail.bars[1].widthFraction, 0.92)
                && near(detail.bars[4].alphaScale, 0.85))
        check("skeleton-identifiers",
              MacSkeletonKind565.cardList.accessibilityIdentifier
                == "skeleton_card_list"
                && MacSkeletonKind565.tree.accessibilityIdentifier
                == "skeleton_tree"
                && MacSkeletonKind565.detail.accessibilityIdentifier
                == "skeleton_detail")

        // Bar validation: NaN fraction/height fall back.
        let badBar = MacSkeletonBar565(widthFraction: .nan, height: .nan,
                                       indent: -5, alphaScale: .nan)
        check("bar-validation",
              near(badBar.widthFraction, 0.5) && near(badBar.height, 12)
                && near(badBar.indent, 0) && near(badBar.alphaScale, 1))

        // Shimmer: endpoints, midpoint, reverse, reduced motion,
        // occluded window, negative phase.
        check("shimmer-start", near(MacShimmer565.alpha(
            phaseMs: 0, reducedMotion: false), 0.32))
        check("shimmer-peak", near(MacShimmer565.alpha(
            phaseMs: 1050, reducedMotion: false), 0.78))
        check("shimmer-mid-rise", near(MacShimmer565.alpha(
            phaseMs: 525, reducedMotion: false), 0.55))
        check("shimmer-mid-fall", near(MacShimmer565.alpha(
            phaseMs: 1575, reducedMotion: false), 0.55))
        check("shimmer-reduced-motion", near(MacShimmer565.alpha(
            phaseMs: 0, reducedMotion: true), 0.55))
        check("shimmer-occluded", near(MacShimmer565.alpha(
            phaseMs: 0, reducedMotion: false, windowVisible: false), 0.55))
        check("shimmer-negative-phase", near(MacShimmer565.alpha(
            phaseMs: -1050, reducedMotion: false), 0.78))
        check("shimmer-nan-phase", near(MacShimmer565.alpha(
            phaseMs: .nan, reducedMotion: false), 0.55))

        return failures
    }
}
