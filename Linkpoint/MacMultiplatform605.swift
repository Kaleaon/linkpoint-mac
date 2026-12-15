import Foundation

// MARK: - Unified multiplatform macOS enablement, translated
// (mirror cycle 605)
//
// Origin: Linkpoint-Apple PR #211, merged d341522e (head
// 3c089f14), "Enable unified multiplatform macOS Metal and
// visionOS RealityKit builds". Semantics credited to #211:
// macOS 14+ gets the live Metal viewport host instead of a
// black/fallback placeholder, accessibility controls and the
// movement pad compile off UIKit, copy buttons route through a
// platform clipboard bridge, WebRTC/Filament XCFrameworks carry
// macOS slices with macos search paths, a per-SDK macOS
// Info.plist carries LSApplicationCategoryType /
// LSMinimumSystemVersion / NSHighResolutionCapable (and no
// LSRequiresIPhoneOS), the render engine publishes scene-prim
// updates, and CI must fail — not skip — when the macOS slice
// or job is missing.
//
// macOS state before this cycle: this repo is already the
// dedicated macOS shell (mouse + keyboard, multi-window,
// menu bar, sandbox; MacAccessibleControls cycle 90,
// MacViewportConsolidation604), but Linkpoint/Info.plist
// lacked the three macOS metadata keys, and no contract pinned
// slice selection, viewport-mount, scene-prim publication,
// copy, movement-pad input, or CI-gate semantics for macOS.
// This file is that pure contract; the Info.plist keys land
// with it. Live host wiring is G-605-mac-1.
// UNVERIFIED-ON-APPLE: no Xcode on this VM.
//
// Defects in the origin NOT copied:
//   * #211 builds macOS inside the iOS repo's unified target.
//     Repo rule: macOS code lives only in Kaleaon/linkpoint-mac;
//     nothing here imports the iOS/visionOS shells.
//   * The non-iOS WorldViewportView branch drops hudOverlays
//     and every lifecycle hook (backend-retry reset, AO/zen
//     onAppear/onDisappear/onChange). Here a live mount always
//     carries HUD overlays + lifecycle hooks.
//   * onScenePrimsUpdated is a single optional closure: a
//     second subscriber silently clobbers the first, and it
//     fires even when prims are unchanged. Here publication is
//     multi-subscriber, token-unsubscribed, change-gated, and
//     per-window (windows never clear each other).
//   * Info-macOS.plist carries NSPhotoLibraryAddUsageDescription,
//     an iOS-only key, on macOS. It is forbidden here; macOS
//     snapshot saving goes through the sandbox file panel.
//   * The movement pad is un-gated as-is, i.e. touch geometry
//     on a mouse/keyboard desktop. Here pad input resolves
//     from keys/mouse only; opposing keys cancel, axes clamp.

enum MacMultiplatform605 {

    // MARK: Framework slices (macosArm64 / macosX64 only)

    enum Arch: String {
        case arm64
        case x86_64

        var sliceDirectory: String {
            switch self {
            case .arm64: return "macos-arm64"
            case .x86_64: return "macos-x86_64"
            }
        }
    }

    /// #211's corrected macOS WebRTC search path; the combined
    /// slice serves both macOS archs. iOS/xros paths are never
    /// valid in this repo.
    static let webRtcMacSearchPath =
        "WebRTC.xcframework/macos-x86_64_arm64"

    static func isAcceptableSlice(_ name: String) -> Bool {
        let n = name.lowercased()
        guard n.hasPrefix("macos-") else { return false }
        return !n.contains("ios") && !n.contains("xros")
            && !n.contains("tvos") && !n.contains("watchos")
    }

    // MARK: Info.plist metadata contract

    static let requiredInfoKeys: [String: String] = [
        "LSApplicationCategoryType":
            "public.app-category.social-networking",
        "LSMinimumSystemVersion": "$(MACOSX_DEPLOYMENT_TARGET)",
        "NSHighResolutionCapable": "true",
        "CFBundleShortVersionString": "$(MARKETING_VERSION)",
        "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
        "NSMicrophoneUsageDescription": "present",
    ]

    static let forbiddenInfoKeys: Set<String> = [
        "LSRequiresIPhoneOS",
        "NSPhotoLibraryAddUsageDescription",
        "NSWorldSensingUsageDescription",
        "NSHandsTrackingUsageDescription",
    ]

    struct InfoValidation: Equatable {
        var missing: [String]
        var forbiddenPresent: [String]
        var isValid: Bool { missing.isEmpty && forbiddenPresent.isEmpty }
    }

    static func validateInfoKeys(_ present: Set<String>) -> InfoValidation {
        InfoValidation(
            missing: requiredInfoKeys.keys
                .filter { !present.contains($0) }.sorted(),
            forbiddenPresent: forbiddenInfoKeys
                .intersection(present).sorted())
    }

    // MARK: Viewport mount — live Metal, never black

    enum ViewportMount: Equatable {
        case liveMetal(hudOverlays: Bool, lifecycleHooks: Bool)
        case fallback(reason: String)
    }

    static func resolveMount(
        hostAvailable: Bool, fallbackReason: String?
    ) -> ViewportMount {
        if hostAvailable {
            return .liveMetal(hudOverlays: true, lifecycleHooks: true)
        }
        let reason = (fallbackReason ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return .fallback(
            reason: reason.isEmpty
                ? "Metal viewport host unavailable on this Mac."
                : reason)
    }

    // MARK: Scene-prim publication (per window)

    struct ScenePrimsFeed {
        private var subscribers: [Int: ([Int64]) -> Void] = [:]
        private var nextToken = 1
        private(set) var lastPublished: [Int64]?

        mutating func subscribe(
            _ handler: @escaping ([Int64]) -> Void
        ) -> Int {
            let token = nextToken
            nextToken += 1
            subscribers[token] = handler
            return token
        }

        mutating func unsubscribe(_ token: Int) {
            subscribers[token] = nil
        }

        /// Fires only on an actual change; returns whether it
        /// fired. Subscriber order is token order.
        @discardableResult
        mutating func publish(_ primLocalIds: [Int64]) -> Bool {
            if lastPublished == primLocalIds { return false }
            lastPublished = primLocalIds
            for token in subscribers.keys.sorted() {
                subscribers[token]?(primLocalIds)
            }
            return true
        }

        mutating func reset() {
            lastPublished = nil
        }
    }

    // MARK: Clipboard copy (NSPasteboard general, via bridge)

    enum CopyPlan: Equatable {
        case copy(String)
        case refuseEmpty
    }

    /// The macOS host executes .copy as
    /// NSPasteboard.general.clearContents() + setString, in
    /// that order; empty text never clears the user's board.
    static func copyPlan(_ text: String) -> CopyPlan {
        text.isEmpty ? .refuseEmpty : .copy(text)
    }

    // MARK: Movement pad — keyboard/mouse axes

    struct MovementAxes: Equatable {
        var forward: Int
        var strafe: Int
    }

    static func movementAxes(keys: Set<String>) -> MovementAxes {
        let k = Set(keys.map { $0.lowercased() })
        func axis(_ plus: [String], _ minus: [String]) -> Int {
            let p = plus.contains { k.contains($0) } ? 1 : 0
            let m = minus.contains { k.contains($0) } ? 1 : 0
            return max(-1, min(1, p - m))
        }
        return MovementAxes(
            forward: axis(["w", "up"], ["s", "down"]),
            strafe: axis(["d", "right"], ["a", "left"]))
    }

    // MARK: CI gate — skipped is not passed

    enum JobResult: String {
        case success
        case failure
        case skipped
        case cancelled
        case missingSlice
    }

    static func ciGatePasses(macos: JobResult) -> Bool {
        macos == .success
    }
}
