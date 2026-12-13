import Foundation

// Mirror cycle 524 (macOS): Android PR #359 stray
// NativeBufferPool nanoClock slice, translated to a
// per-window MacTextureUploadBudget524 with injectable
// monotonic clock. Vectors pin defaults, clamps,
// anti-starvation, count/byte/time gates, the Android
// slow-backend defer-then-next-frame scenario, and the
// three defects not copied (regressing clock, oversize
// preload starvation, overflowing estimate).
// UNVERIFIED-ON-APPLE (no Xcode).

enum MacTextureUploadBudget524TestVectors {

    private final class FakeClock {
        var nowNs: Int64
        init(_ start: Int64) { nowNs = start }
    }

    static func pinnedVectors524() -> [String: Bool] {
        typealias B = MacTextureUploadBudget524
        var out: [String: Bool] = [:]

        out["defaults"] =
            B.defaultMaxUploadsPerFrame == 8
            && B.defaultMaxPreloadUploadsPerFrame == 4
            && B.defaultMaxBytesPerFrame == 4 * 1024 * 1024
            && B.defaultMaxTimeBudgetNs == 4_000_000

        // Android coordinator scenario: one slow upload
        // advances the shared fake clock past the 4 ms
        // budget; the second texture defers this frame
        // and is admitted after the next beginFrame.
        let clock = FakeClock(1_000_000)
        let budget = B(nanoClock: { clock.nowNs })
        budget.beginFrame()
        out["firstUploadAdmitted"] = budget.canUpload(estimatedBytes: 65_536)
        budget.recordUpload(estimatedBytes: 65_536)
        clock.nowNs += B.defaultMaxTimeBudgetNs + 1
        out["slowUploadDefersSecond"] =
            !budget.canUpload(estimatedBytes: 65_536)
        budget.markDeferred()
        out["deferredFlag"] = budget.deferredThisFrame
        clock.nowNs += 16_000_000
        budget.beginFrame()
        out["nextFrameAdmitsAgain"] =
            budget.canUpload(estimatedBytes: 65_536)
            && !budget.deferredThisFrame
            && budget.uploadsThisFrame == 0
            && budget.bytesUploadedThisFrame == 0

        // Anti-starvation: first upload admitted even when
        // it alone exceeds byte and time caps.
        let starve = B(
            maxBytesPerFrame: 65_536, maxTimeBudgetNs: 1,
            nanoClock: { clock.nowNs })
        starve.beginFrame()
        clock.nowNs += 1_000_000
        out["firstUploadNeverStarves"] =
            starve.canUpload(estimatedBytes: 64 * 1024 * 1024)
        starve.recordUpload(estimatedBytes: 64 * 1024 * 1024)
        out["secondUploadGated"] =
            !starve.canUpload(estimatedBytes: 1)

        // Count cap.
        let counted = B(
            maxUploadsPerFrame: 2, maxTimeBudgetNs: 0,
            nanoClock: { clock.nowNs })
        counted.beginFrame()
        counted.recordUpload(estimatedBytes: 1)
        counted.recordUpload(estimatedBytes: 1)
        out["countCap"] = !counted.canUpload(estimatedBytes: 1)

        // Byte cap via headroom; negative estimate = 0.
        let bytes = B(
            maxBytesPerFrame: 100_000, maxTimeBudgetNs: 0,
            nanoClock: { clock.nowNs })
        bytes.beginFrame()
        bytes.recordUpload(estimatedBytes: 90_000)
        out["byteCap"] =
            bytes.canUpload(estimatedBytes: 10_000)
            && !bytes.canUpload(estimatedBytes: 10_001)
            && bytes.canUpload(estimatedBytes: -5)

        // Preload: count cap 0 blocks even the first;
        // oversize first preload admitted (defect 2 fix);
        // later preloads obey time/byte gates.
        let noPreload = B(
            maxPreloadUploadsPerFrame: 0,
            nanoClock: { clock.nowNs })
        noPreload.beginFrame()
        out["preloadZeroCapBlocks"] =
            !noPreload.canPreload(estimatedBytes: 1)
        let preload = B(
            maxBytesPerFrame: 65_536,
            nanoClock: { clock.nowNs })
        preload.beginFrame()
        out["oversizeFirstPreloadAdmitted"] =
            preload.canPreload(estimatedBytes: 8 * 1024 * 1024)
        preload.recordUpload(estimatedBytes: 8 * 1024 * 1024)
        out["laterPreloadByteGated"] =
            !preload.canPreload(estimatedBytes: 1)

        // Clamps: maxUploads >= 1, maxBytes >= 64 KiB,
        // timeBudget >= 0 (0 disables the time gate).
        let clamped = B(nanoClock: { clock.nowNs })
        clamped.beginFrame(
            timeBudgetNs: -1, maxUploads: 2,
            maxPreloadUploads: -2, maxBytes: 1,
            nowNanos: clock.nowNs)
        clamped.recordUpload(estimatedBytes: 60_000)
        clock.nowNs += 1_000_000_000
        out["clamps"] =
            clamped.canUpload(estimatedBytes: 5_536)
            && !clamped.canUpload(estimatedBytes: 5_537)
            && !clamped.canPreload(estimatedBytes: 1)

        // configure() resets active caps to init values.
        clamped.configure()
        clamped.beginFrame()
        clamped.recordUpload(estimatedBytes: 1)
        out["configureResets"] =
            clamped.canUpload(estimatedBytes: 1)

        // Defect 1: regressing clock clamps elapsed to 0
        // and does not wedge the gate open past a real
        // later reading.
        let regress = B(nanoClock: { clock.nowNs })
        regress.beginFrame()
        regress.recordUpload(estimatedBytes: 1)
        let frameStart = clock.nowNs
        out["regressingClockClamped"] =
            regress.elapsedFrameNanos(nowNanos: frameStart - 5_000_000) == 0
            && regress.canUpload(
                estimatedBytes: 1, nowNanos: frameStart - 5_000_000)
            && !regress.canUpload(
                estimatedBytes: 1,
                nowNanos: frameStart + B.defaultMaxTimeBudgetNs)

        // Defect 3: hostile estimate neither traps nor
        // wraps past the byte cap; recordUpload saturates.
        let hostile = B(
            maxTimeBudgetNs: 0, nanoClock: { clock.nowNs })
        hostile.beginFrame()
        hostile.recordUpload(estimatedBytes: 1)
        out["hostileEstimateGated"] =
            !hostile.canUpload(estimatedBytes: Int64.max)
        hostile.recordUpload(estimatedBytes: Int64.max)
        out["recordSaturates"] =
            hostile.bytesUploadedThisFrame == Int64.max
            && !hostile.canUpload(estimatedBytes: 1)

        // Explicit nowNanos overrides the injected clock.
        let explicit = B(nanoClock: { 0 })
        explicit.beginFrame(
            timeBudgetNs: B.defaultMaxTimeBudgetNs,
            maxUploads: 8, maxPreloadUploads: 4,
            maxBytes: B.defaultMaxBytesPerFrame,
            nowNanos: 10_000_000)
        explicit.recordUpload(estimatedBytes: 1)
        out["explicitNowOverridesClock"] =
            explicit.elapsedFrameNanos(nowNanos: 12_500_000) == 2_500_000
            && explicit.canUpload(
                estimatedBytes: 1, nowNanos: 12_500_000)
            && !explicit.canUpload(
                estimatedBytes: 1,
                nowNanos: 10_000_000 + B.defaultMaxTimeBudgetNs)

        return out
    }
}
