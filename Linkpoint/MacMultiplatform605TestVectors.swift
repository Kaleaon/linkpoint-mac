// Golden checks for mirror cycle 605 (Linkpoint-Apple PR #211
// merge d341522e unified multiplatform macOS, translated to
// macOS parameters). Pure data + self-check; mirrored by the
// python replica run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacMultiplatform605TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias P = MacMultiplatform605

        // Slices: macOS archs only, combined slice acceptable.
        check(P.Arch.arm64.sliceDirectory == "macos-arm64",
              "arm64-slice")
        check(P.Arch.x86_64.sliceDirectory == "macos-x86_64",
              "x64-slice")
        check(P.isAcceptableSlice("macos-arm64_x86_64"),
              "combined-macos-slice-ok")
        check(!P.isAcceptableSlice("ios-arm64"), "ios-slice-rejected")
        check(!P.isAcceptableSlice("xros-arm64"), "xros-slice-rejected")
        check(!P.isAcceptableSlice("macos-arm64-simulator-ios"),
              "mixed-slice-rejected")
        check(P.webRtcMacSearchPath
              == "WebRTC.xcframework/macos-x86_64_arm64",
              "webrtc-mac-search-path")

        // Info.plist contract.
        let good: Set<String> = [
            "LSApplicationCategoryType", "LSMinimumSystemVersion",
            "NSHighResolutionCapable", "CFBundleShortVersionString",
            "CFBundleVersion", "NSMicrophoneUsageDescription",
            "CFBundleURLTypes",
        ]
        check(P.validateInfoKeys(good).isValid, "info-keys-valid")
        let bad = P.validateInfoKeys(
            ["LSRequiresIPhoneOS", "NSPhotoLibraryAddUsageDescription"])
        check(!bad.isValid && bad.missing.count == 6
              && bad.forbiddenPresent
                  == ["LSRequiresIPhoneOS",
                      "NSPhotoLibraryAddUsageDescription"],
              "info-keys-missing-and-forbidden")

        // Mount: live carries HUD + lifecycle; fallback only
        // without a host, always with a reason, never black.
        check(P.resolveMount(hostAvailable: true,
                             fallbackReason: "ignored")
              == .liveMetal(hudOverlays: true, lifecycleHooks: true),
              "live-mount-keeps-hud-and-lifecycle")
        check(P.resolveMount(hostAvailable: false,
                             fallbackReason: "  ")
              == .fallback(
                  reason: "Metal viewport host unavailable on this Mac."),
              "fallback-reason-defaulted")
        check(P.resolveMount(hostAvailable: false,
                             fallbackReason: "No Metal device")
              == .fallback(reason: "No Metal device"),
              "fallback-reason-kept")

        // Scene-prim feed: multi-subscriber, change-gated,
        // token unsubscribe, per-window independence.
        var feed = P.ScenePrimsFeed()
        var seenA: [[Int64]] = []
        var seenB: [[Int64]] = []
        let tokenA = feed.subscribe { seenA.append($0) }
        _ = feed.subscribe { seenB.append($0) }
        check(feed.publish([1, 2]), "publish-fires")
        check(!feed.publish([1, 2]), "unchanged-publish-gated")
        check(seenA == [[1, 2]] && seenB == [[1, 2]],
              "both-subscribers-fire")
        feed.unsubscribe(tokenA)
        check(feed.publish([3]), "publish-after-unsubscribe")
        check(seenA == [[1, 2]] && seenB == [[1, 2], [3]],
              "unsubscribed-stops")
        var otherWindow = P.ScenePrimsFeed()
        check(otherWindow.publish([3]),
              "other-window-feed-independent")
        feed.reset()
        check(feed.publish([3]), "reset-republishes")

        // Copy: empty never clears the pasteboard.
        check(P.copyPlan("") == .refuseEmpty, "empty-copy-refused")
        check(P.copyPlan("secondlife://Region/1/2/3")
              == .copy("secondlife://Region/1/2/3"), "copy-kept")

        // Movement: WASD/arrows, opposing keys cancel.
        check(P.movementAxes(keys: ["w", "d"])
              == P.MovementAxes(forward: 1, strafe: 1), "wasd-axes")
        check(P.movementAxes(keys: ["w", "s", "left", "right"])
              == P.MovementAxes(forward: 0, strafe: 0),
              "opposing-keys-cancel")
        check(P.movementAxes(keys: ["UP"])
              == P.MovementAxes(forward: 1, strafe: 0),
              "arrow-keys-case-insensitive")
        check(P.movementAxes(keys: [])
              == P.MovementAxes(forward: 0, strafe: 0), "no-keys-idle")

        // CI gate: only success passes.
        check(P.ciGatePasses(macos: .success), "ci-success-passes")
        check(!P.ciGatePasses(macos: .skipped), "ci-skipped-fails")
        check(!P.ciGatePasses(macos: .missingSlice),
              "ci-missing-slice-fails")
        check(!P.ciGatePasses(macos: .failure), "ci-failure-fails")
        return failed
    }
}
