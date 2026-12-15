import Foundation
import Observation
import SwiftUI

// MARK: - Cache settings (mirror cycle 75)
//
// The macOS Settings window's CACHE pane — a SwiftUI mirror of
// the trunk's `app/.../viewer/ui/CacheSettingsSection.kt`
// (blob `0c2370d55a29970a13cc76b34faa2b68a9b58918` at remote
// `5de41303`): the total-budget slider (2.2 curve) + presets
// (512 MB / 2 GB / 10 GB / 25 GB / 50 GB / 100 GB), the
// per-bucket toggles + Clear buttons, Clear All Caches, and
// the saved-passwords panel.
//
// macOS PARAMETERS (translation, never an iOS copy):
// - The pane is a tab of the menu-bar Settings window
//   (⌘,) — keyboard-first: Tab moves through the controls in
//   order, Return commits a typed value, Escape closes the
//   Settings window (standard macOS behaviour). No touch
//   targets, no safe areas, no sheets.
// - Persistence follows the LOD precedent: UserDefaults, per
//   machine, behind the single `MacCacheSettingsStore` seam
//   (the O-LOD-UI-4 class — per-machine vs per-account is
//   undecided for these prefs too; the CACHE DATA is
//   per-account by root directory, the SETTINGS are
//   per-machine; the store is the one seam that moves if Joe
//   decides per-account).
// - The trunk's "Store Caches in App-Private External
//   Storage" switch has NO macOS equivalent (D75.4): the pane
//   shows the fixed Caches root path instead of a location
//   switch. The trunk's saved-passwords panel ("AES-GCM
//   Keystore") translates to the macOS Keychain
//   (`MacKeychainStore` — the password HASH only, never the
//   raw password); the count comes from the login view model
//   via an injected provider, and Clear removes the Keychain
//   hashes (the saved-account profiles stay — the login
//   screen still lists the account, with an empty password
//   field — the trunk's `clearAllSavedPasswords` semantics).
// - Live stats come from the app-level `MacAssetCacheManager`
//   + `MacStreamingCacheController` (constructed in
//   `LinkpointApp.init` from the stored settings); the pane
//   refreshes them on appear, after every action, and from a
//   Refresh button. Before the session cycle wires the
//   per-account root, the manager runs on the default root
//   (`~/Library/Caches/Linkpoint/default/` — see
//   `MacCachePaths`); the per-account reconfigure is the
//   session cycle's wiring, recorded in `docs/CACHE-MACOS.md`.
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending): none beyond the
// files this pane reads (`MacDiskCache.swift`,
// `MacStreamingCacheController.swift`,
// `LinkpointBaseLoginService.swift` for `MacKeychainStore`).

/// The cache settings as the macOS shell holds them.
struct MacCacheSettings: Equatable {
    /// The total disk cache cap in MiB (trunk
    /// `cache_total_limit_mb`, default 2048 = 2 GiB).
    var totalLimitMb: Int = MacAssetCacheManager.defaultTotalCacheMb
    /// Per-bucket enabled flags, keyed by `dirName`; a
    /// missing entry means enabled (trunk
    /// `cache_bucket_<dirName>`, default true).
    var bucketEnabled: [String: Bool] = [:]

    /// Whether `bucket` is enabled.
    func isBucketEnabled(_ bucket: MacCacheBucket) -> Bool {
        bucketEnabled[bucket.dirName] ?? true
    }

    /// A copy with `bucket` set to `enabled`.
    func settingBucketEnabled(_ bucket: MacCacheBucket, enabled: Bool) -> MacCacheSettings {
        var copy = self
        copy.bucketEnabled[bucket.dirName] = enabled
        return copy
    }

    static let viewerDefaults = MacCacheSettings()

    /// The budget presets (trunk `CACHE_PRESETS_MB`).
    static let presetsMb: [(mb: Int, label: String)] = [
        (512, "512 MB"),
        (2048, "2 GB"),
        (10240, "10 GB"),
        (25600, "25 GB"),
        (51200, "50 GB"),
        (102400, "100 GB"),
    ]

    /// The slider curve (trunk `SLIDER_CURVE`).
    static let sliderCurve = 2.2

    /// The slider position (0...1) for a budget in MiB.
    static func mbToSliderPosition(_ mb: Int) -> Double {
        let min = Double(MacAssetCacheManager.minTotalCacheMb)
        let max = Double(MacAssetCacheManager.maxTotalCacheMb)
        let norm = (Double(mb) - min) / (max - min)
        return pow(max(0, min(1, norm)), 1.0 / sliderCurve)
    }

    /// The budget in MiB for a slider position (0...1),
    /// snapped to 64 MiB steps below 4 GiB and 512 MiB steps
    /// above (102400 exact at the top) — trunk
    /// `sliderPositionToMb`.
    static func sliderPositionToMb(_ pos: Double) -> Int {
        let min = Double(MacAssetCacheManager.minTotalCacheMb)
        let max = Double(MacAssetCacheManager.maxTotalCacheMb)
        let curved = pow(max(0, min(1, pos)), sliderCurve)
        let raw = min + curved * (max - min)
        let step: Double = raw < 4096 ? 64 : 512
        let snapped = (raw / step).rounded() * step
        return min(max(Int(snapped), MacAssetCacheManager.minTotalCacheMb),
                   MacAssetCacheManager.maxTotalCacheMb)
    }

    /// Apply these settings to the live manager + streaming
    /// controller: total limit, per-bucket toggles, and the
    /// controller's streaming/downloads limits (the manager's
    /// weight-share limits for those buckets, so a disabled
    /// bucket reallocates to the others — the trunk's rule).
    /// The single funnel — the pane and the app init both
    /// call it, so the live objects can never disagree with
    /// the store.
    func apply(to manager: MacAssetCacheManager, controller: MacStreamingCacheController) {
        manager.setTotalLimitMb(totalLimitMb)
        for bucket in MacCacheBucket.allCases {
            manager.setBucketEnabled(bucket, enabled: isBucketEnabled(bucket))
        }
        controller.reconfigure(
            newRootDir: manager.rootDirectory(),
            newStreamingLimitBytes: manager.bucketLimitBytes(.streaming),
            newDownloadsLimitBytes: manager.bucketLimitBytes(.downloads),
            newStreamingEnabled: isBucketEnabled(.streaming),
            newDownloadsEnabled: isBucketEnabled(.downloads))
    }
}

/// Owns the cache settings: loads the stored settings (or the
/// defaults when nothing is stored), persists every change.
@Observable
final class MacCacheSettingsStore {
    private(set) var settings: MacCacheSettings

    private let defaults: UserDefaults
    private static let totalLimitMbKey = "linkpoint.cache.totalLimitMb"
    private static func bucketKey(_ bucket: MacCacheBucket) -> String {
        "linkpoint.cache.bucket.\(bucket.dirName)"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.settings = Self.load(from: defaults)
    }

    /// Load the stored settings (or the defaults) — the same
    /// loader the app init uses to construct the live manager
    /// + controller before the store exists.
    static func load(from defaults: UserDefaults) -> MacCacheSettings {
        var settings = MacCacheSettings.viewerDefaults
        if defaults.object(forKey: totalLimitMbKey) != nil {
            settings.totalLimitMb = min(max(defaults.integer(forKey: totalLimitMbKey),
                                            MacAssetCacheManager.minTotalCacheMb),
                                        MacAssetCacheManager.maxTotalCacheMb)
        }
        for bucket in MacCacheBucket.allCases {
            if defaults.object(forKey: bucketKey(bucket)) != nil {
                settings.bucketEnabled[bucket.dirName] = defaults.bool(forKey: bucketKey(bucket))
            }
        }
        return settings
    }

    /// Replace the settings and persist them immediately.
    /// Called from the Settings pane; the pane applies the
    /// new values to the live manager + controller itself.
    func update(_ newValue: MacCacheSettings) {
        guard newValue != settings else { return }
        settings = newValue
        save()
    }

    func resetToDefaults() {
        update(.viewerDefaults)
    }

    private func save() {
        defaults.set(settings.totalLimitMb, forKey: Self.totalLimitMbKey)
        for bucket in MacCacheBucket.allCases {
            defaults.set(settings.isBucketEnabled(bucket), forKey: Self.bucketKey(bucket))
        }
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)

/// The CACHE pane of the Settings window.
struct CacheSettingsView: View {
    var store: MacCacheSettingsStore
    var manager: MacAssetCacheManager
    var controller: MacStreamingCacheController
    /// How many saved accounts have a Keychain password hash
    /// (the App supplies this from the login view model).
    var savedPasswordCount: () -> Int
    /// Remove every saved Keychain password hash (the App
    /// supplies this; profiles stay).
    var onClearSavedPasswords: () -> Void

    @State private var overview: MacCacheOverview?
    @State private var sliderPosition: Double = MacCacheSettings.mbToSliderPosition(MacAssetCacheManager.defaultTotalCacheMb)
    @State private var confirmClearAll = false
    @State private var confirmClearPasswords = false
    // Mirror cycle 490: per-bucket Clear confirms too
    // (clear-all and passwords already did).
    @State private var pendingBucketClear: MacCacheBucket?
    @State private var savedCount: Int = 0

    private var sliderMb: Int {
        MacCacheSettings.sliderPositionToMb(sliderPosition)
    }

    var body: some View {
        Form {
            Section("Cache Budget") {
                if let overview {
                    let ratio = overview.totalLimitBytes > 0
                        ? min(1, Double(overview.totalBytesUsed) / Double(overview.totalLimitBytes))
                        : 0
                    Text("\(MacAssetCacheManager.formatBytes(overview.totalBytesUsed)) used of \(MacAssetCacheManager.formatMbBudget(store.settings.totalLimitMb))")
                    ProgressView(value: ratio)
                        .help("Cached bytes used against the total cap.")
                    Text("Free space: \(MacAssetCacheManager.formatBytes(overview.freeDiskBytes))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    if overview.freeDiskBytes > 0 && overview.freeDiskBytes < overview.totalLimitBytes {
                        Text("Note: Configured cap exceeds current free space — LRU eviction trims caches automatically to keep space safe.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                Text("Max Total: \(MacAssetCacheManager.formatMbBudget(sliderMb)) (up to 100 GB)")
                Slider(value: $sliderPosition, in: 0...1) { editing in
                    if !editing { commitSlider() }
                }
                .help("Total disk cache cap, 256 MB to 100 GB. Commits when you release the slider.")
                HStack {
                    ForEach(MacCacheSettings.presetsMb, id: \.mb) { preset in
                        Button(preset.label) {
                            sliderPosition = MacCacheSettings.mbToSliderPosition(preset.mb)
                            commitSlider()
                        }
                        .buttonStyle(.bordered)
                        .disabled(sliderMb == preset.mb)
                    }
                }
                Text("Caches live in \(overview?.rootPath ?? MacCachePaths.defaultRootDirectory().path) — the macOS Caches directory, one subdirectory per account. No external-storage location: macOS has no equivalent of Android's app-private external storage.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Refresh") { refresh() }
                    .help("Re-read the cache sizes from disk.")
            }

            Section("Cache Buckets") {
                Text("Local sounds, streaming media, textures, meshes & downloads. Disabling a bucket gives its share of the cap to the enabled buckets.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                ForEach(MacCacheBucket.allCases, id: \.self) { bucket in
                    VStack(alignment: .leading) {
                        Toggle(bucket.label, isOn: bucketBinding(bucket))
                            .help(bucket.description)
                        Text(bucket.description)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        if let stat = overview?.buckets.first(where: { $0.bucket == bucket }) {
                            Text(bucketStatsLine(stat))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        HStack {
                            Button("Clear\u2026") {
                                pendingBucketClear = bucket
                            }
                            .help("Delete this bucket's cached entries.")
                        }
                    }
                }
            }

            Section("Clear") {
                Button("Clear All Caches") { confirmClearAll = true }
                    .help("Delete every cached sound, streaming segment, texture, mesh, animation, and download.")
                Text("Clearing deletes cached bytes only — never accounts, never saved passwords, never session data.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Saved Login Passwords (Keychain)") {
                Text(savedCount == 0
                     ? "No passwords saved on this device. You can opt in per account on the login screen."
                     : "\(savedCount) encrypted account password(s) stored in the macOS Keychain (password hash only — the raw password is never stored).")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Clear All Saved Passwords (\(savedCount))") { confirmClearPasswords = true }
                    .disabled(savedCount == 0)
                    .help("Remove every saved Keychain password hash. You will need to re-enter your password next time you sign in. Saved-account profiles stay.")
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, minHeight: 420)
        .onAppear {
            sliderPosition = MacCacheSettings.mbToSliderPosition(store.settings.totalLimitMb)
            refresh()
        }
        .alert("Clear all caches?", isPresented: $confirmClearAll) {
            Button("Clear All", role: .destructive) {
                manager.clearAll()
                controller.clearStreamingCache()
                controller.clearDownloadsExtraCache()
                refresh()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let overview {
                Text("This deletes cached local sounds, streaming segments, textures, meshes, animations, and downloads (\(MacAssetCacheManager.formatBytes(overview.totalBytesUsed))).")
            } else {
                Text("This deletes cached local sounds, streaming segments, textures, meshes, animations, and downloads.")
            }
        }
        .alert(
            pendingBucketClear.map {
                MacConfirmUndoPolicy490.clearCacheBucketTitle(label: $0.label)
            } ?? "Clear cache?",
            isPresented: Binding(
                get: { pendingBucketClear != nil },
                set: { if !$0 { pendingBucketClear = nil } })
        ) {
            Button("Clear", role: .destructive) {
                if let bucket = pendingBucketClear {
                    manager.clearBucket(bucket)
                    if bucket == .streaming {
                        controller.clearStreamingCache()
                    }
                    if bucket == .downloads {
                        controller.clearDownloadsExtraCache()
                    }
                    refresh()
                }
                pendingBucketClear = nil
            }
            Button(MacConfirmUndoPolicy490.cancelLabel, role: .cancel) {
                pendingBucketClear = nil
            }
        } message: {
            if let bucket = pendingBucketClear {
                Text(MacConfirmUndoPolicy490.clearCacheBucketMessage(
                    label: bucket.label))
            }
        }
        .alert("Clear saved passwords?", isPresented: $confirmClearPasswords) {
            Button("Remove Passwords", role: .destructive) {
                onClearSavedPasswords()
                refresh()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Removes all saved encrypted passwords from this device. You will need to re-enter your password next time you sign in.")
        }
    }

    // MARK: - Private

    private func bucketBinding(_ bucket: MacCacheBucket) -> Binding<Bool> {
        Binding(
            get: { store.settings.isBucketEnabled(bucket) },
            set: { enabled in
                let next = store.settings.settingBucketEnabled(bucket, enabled: enabled)
                store.update(next)
                next.apply(to: manager, controller: controller)
                refresh()
            })
    }

    private func bucketStatsLine(_ stat: MacBucketStats) -> String {
        var line = "\(MacAssetCacheManager.formatBytes(stat.bytesUsed)) / "
        line += stat.enabled ? MacAssetCacheManager.formatBytes(stat.limitBytes) : "Disabled"
        if stat.entryCount > 0 {
            line += " · \(stat.entryCount) items"
        }
        if stat.hits + stat.misses > 0 {
            line += " · \(stat.hits) hits / \(stat.misses) misses"
        }
        return line
    }

    private func commitSlider() {
        let mb = sliderMb
        guard mb != store.settings.totalLimitMb else { return }
        var next = store.settings
        next.totalLimitMb = mb
        store.update(next)
        next.apply(to: manager, controller: controller)
        refresh()
    }

    private func refresh() {
        overview = manager.overview()
        savedCount = savedPasswordCount()
    }
}
