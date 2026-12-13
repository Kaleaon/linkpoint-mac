import Foundation

// MARK: - Texture upload budget nanoClock (cycle 524)
//
// Android PR #359 (merge 0f22728e, head ed503376, base
// fea8865c, 13 files +272/-32) carried a stray slice
// unrelated to its ThemedTextField subject, queued
// separately in cycle 523 and mirrored here:
// - NativeBufferPool.kt TextureUploadBudget gained an
//   injectable `nanoClock: () -> Long = System::nanoTime`;
//   beginFrame / canUpload / canPreload /
//   elapsedFrameNanos default their nowNanos to it instead
//   of calling System.nanoTime() directly (+5/-4).
// - SharedTextureCacheCoordinator forwards its existing
//   clockNs into the budget (+1), so one fake clock drives
//   coordinator and budget together in tests.
// - SharedTextureCacheCoordinatorTest: slow backend
//   advances the fake clock by
//   DEFAULT_MAX_TIME_BUDGET_NS + 1 (was a hard-coded
//   5_000_000), defers the second texture, and now also
//   asserts canAcceptForegroundUpload() is true again
//   after beginFrameBudget() on the next frame.
// Budget semantics carried exactly: defaults 8 uploads /
// 4 preloads / 4 MiB / 4 ms per frame; configure and
// beginFrame clamp maxUploads >= 1, maxPreload >= 0,
// maxBytes >= 64 KiB, timeBudget >= 0; canUpload always
// admits the first upload of a frame (anti-starvation),
// then enforces count, elapsed >= timeBudget, and byte
// caps; recordUpload / markDeferred as on Android.
//
// Prior mac credit, untouched: MacNativeBufferPool in
// MacSharedRenderResourcePool (the slab-pool half of
// NativeBufferPool.kt), MacPredictiveTexturePreloader,
// MacSharedTextureStreamer, MacFilamentTextureUploads.
// No TextureUploadBudget equivalent existed on macOS —
// that is the gap; this is the pure policy the Filament
// Metal upload queue wires to.
//
// macOS translation (never an iOS/Android copy):
// - Default clock is DispatchTime uptime nanoseconds
//   (monotonic, arbitrary origin — only differences are
//   meaningful, same contract as System.nanoTime; never
//   wall-clock Date, which NTP/user changes can move).
// - One budget per renderer/session window: a second
//   window's uploads never consume the foreground
//   window's frame budget (multi-window parameter).
//   Instances are confined to their window's render
//   queue; not thread-safe, matching Android.
// - Consumer is the Filament Metal texture upload path;
//   foreground drain runs before preload drain each
//   frame. Menu bar unclaimed; no entitlement change;
//   base macosArm64/macosX64 frameworks untouched.
//
// Defects in the Android slice, recorded, not copied:
// (1) A regressing injected clock (or a stale explicit
//     nowNanos) makes nowNanos - frameStartNs negative,
//     which the gates read as "within budget" forever;
//     elapsedFrameNanos clamps but the gates do not.
//     Here every gate uses the clamped elapsed value.
// (2) canPreload has no anti-starvation admission, so a
//     preview mip whose estimate alone exceeds the byte
//     cap is deferred every frame forever. Here the
//     first upload of a frame is admitted via preload
//     too (still subject to maxPreload > 0); foreground-
//     first drain order keeps it from pre-empting.
// (3) bytesUploaded + estimatedBytes can overflow Long
//     for a hostile estimate; Swift would trap. Here the
//     byte check compares against remaining headroom
//     with clamped arithmetic.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

final class MacTextureUploadBudget524 {

    static let defaultMaxUploadsPerFrame = 8
    static let defaultMaxPreloadUploadsPerFrame = 4
    static let defaultMaxBytesPerFrame: Int64 = 4 * 1024 * 1024
    static let defaultMaxTimeBudgetNs: Int64 = 4_000_000
    static let minMaxBytesPerFrame: Int64 = 64 * 1024

    /// Monotonic nanosecond clock; origin arbitrary.
    typealias NanoClock = () -> Int64

    static func systemNanoClock() -> Int64 {
        Int64(clamping: DispatchTime.now().uptimeNanoseconds)
    }

    private let configuredMaxUploads: Int
    private let configuredMaxPreloadUploads: Int
    private let configuredMaxBytes: Int64
    private let configuredTimeBudgetNs: Int64
    private let nanoClock: NanoClock

    private var activeMaxUploads: Int
    private var activeMaxPreloadUploads: Int
    private var activeMaxBytes: Int64
    private var activeTimeBudgetNs: Int64
    private var frameStartNs: Int64 = 0

    private(set) var uploadsThisFrame = 0
    private(set) var bytesUploadedThisFrame: Int64 = 0
    private(set) var deferredThisFrame = false

    init(
        maxUploadsPerFrame: Int =
            MacTextureUploadBudget524.defaultMaxUploadsPerFrame,
        maxPreloadUploadsPerFrame: Int =
            MacTextureUploadBudget524.defaultMaxPreloadUploadsPerFrame,
        maxBytesPerFrame: Int64 =
            MacTextureUploadBudget524.defaultMaxBytesPerFrame,
        maxTimeBudgetNs: Int64 =
            MacTextureUploadBudget524.defaultMaxTimeBudgetNs,
        nanoClock: @escaping NanoClock =
            MacTextureUploadBudget524.systemNanoClock
    ) {
        configuredMaxUploads = maxUploadsPerFrame
        configuredMaxPreloadUploads = maxPreloadUploadsPerFrame
        configuredMaxBytes = maxBytesPerFrame
        configuredTimeBudgetNs = maxTimeBudgetNs
        self.nanoClock = nanoClock
        activeMaxUploads = maxUploadsPerFrame
        activeMaxPreloadUploads = maxPreloadUploadsPerFrame
        activeMaxBytes = maxBytesPerFrame
        activeTimeBudgetNs = maxTimeBudgetNs
    }

    /// Reset active caps to the init-configured values.
    func configure() {
        configure(
            maxUploads: configuredMaxUploads,
            maxPreloadUploads: configuredMaxPreloadUploads,
            maxBytes: configuredMaxBytes,
            timeBudgetNs: configuredTimeBudgetNs)
    }

    func configure(
        maxUploads: Int,
        maxPreloadUploads: Int,
        maxBytes: Int64,
        timeBudgetNs: Int64
    ) {
        activeMaxUploads = max(1, maxUploads)
        activeMaxPreloadUploads = max(0, maxPreloadUploads)
        activeMaxBytes = max(Self.minMaxBytesPerFrame, maxBytes)
        activeTimeBudgetNs = max(0, timeBudgetNs)
    }

    /// Begin a frame at the injected clock's now, keeping
    /// the active caps.
    func beginFrame() {
        beginFrame(
            timeBudgetNs: activeTimeBudgetNs,
            maxUploads: activeMaxUploads,
            maxPreloadUploads: activeMaxPreloadUploads,
            maxBytes: activeMaxBytes,
            nowNanos: nanoClock())
    }

    func beginFrame(
        timeBudgetNs: Int64,
        maxUploads: Int,
        maxPreloadUploads: Int,
        maxBytes: Int64,
        nowNanos: Int64
    ) {
        configure(
            maxUploads: maxUploads,
            maxPreloadUploads: maxPreloadUploads,
            maxBytes: maxBytes,
            timeBudgetNs: timeBudgetNs)
        frameStartNs = nowNanos
        uploadsThisFrame = 0
        bytesUploadedThisFrame = 0
        deferredThisFrame = false
    }

    /// Foreground admission at the injected clock's now.
    func canUpload(estimatedBytes: Int64) -> Bool {
        canUpload(estimatedBytes: estimatedBytes, nowNanos: nanoClock())
    }

    /// Always admits at least one texture per frame, even
    /// one exceeding the byte/time caps, so textures never
    /// starve (Android semantics).
    func canUpload(estimatedBytes: Int64, nowNanos: Int64) -> Bool {
        if uploadsThisFrame == 0 { return true }
        if uploadsThisFrame >= activeMaxUploads { return false }
        if timeBudgetSpent(nowNanos: nowNanos) { return false }
        return fitsBytes(estimatedBytes)
    }

    /// Background preview-mip admission at the clock's now.
    func canPreload(estimatedBytes: Int64) -> Bool {
        canPreload(estimatedBytes: estimatedBytes, nowNanos: nanoClock())
    }

    func canPreload(estimatedBytes: Int64, nowNanos: Int64) -> Bool {
        if uploadsThisFrame >= activeMaxPreloadUploads { return false }
        // Defect (2): first-upload anti-starvation, as in
        // canUpload, so an oversize preview mip is not
        // deferred forever. maxPreload == 0 still blocks
        // via the count check above.
        if uploadsThisFrame == 0 { return true }
        if timeBudgetSpent(nowNanos: nowNanos) { return false }
        return fitsBytes(estimatedBytes)
    }

    func elapsedFrameNanos() -> Int64 {
        elapsedFrameNanos(nowNanos: nanoClock())
    }

    func elapsedFrameNanos(nowNanos: Int64) -> Int64 {
        // Defect (1): clamped, and the gates share this.
        max(0, nowNanos &- frameStartNs)
    }

    func recordUpload(estimatedBytes: Int64) {
        uploadsThisFrame += 1
        let add = max(0, estimatedBytes)
        // Saturating add: a hostile estimate must not trap.
        bytesUploadedThisFrame =
            add > Int64.max - bytesUploadedThisFrame
            ? Int64.max
            : bytesUploadedThisFrame + add
    }

    func markDeferred() {
        deferredThisFrame = true
    }

    private func timeBudgetSpent(nowNanos: Int64) -> Bool {
        activeTimeBudgetNs > 0
            && elapsedFrameNanos(nowNanos: nowNanos) >= activeTimeBudgetNs
    }

    private func fitsBytes(_ estimatedBytes: Int64) -> Bool {
        // Defect (3): headroom comparison, no overflowing sum.
        let headroom = activeMaxBytes - bytesUploadedThisFrame
        return max(0, estimatedBytes) <= headroom
    }
}
