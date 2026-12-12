import Foundation
import SwiftUI

// MARK: - Snapshot preview / J2K Photo Album (cycle 492)
//
// Android PR #301 (merge f1e2af0f): the Phototools
// "upload snapshot" action no longer uploads immediately.
// It freezes the viewport frame into a SnapshotPreviewSheet
// (Crop/Fit framing, resolution presets, JPEG/PNG local
// format, name <= 63 / description <= 127, Hide HUD before
// capture), saves locally at full preset resolution, or
// encodes ISO 15444-1 JPEG2000 (.j2c, power-of-two
// <= 1024x1024) off the main thread and runs a TWO-STEP
// upload: step 1 requests a server fee quote
// (NewFileAgentInventory, asset_type "texture",
// inventory_type "snapshot", assetTypeCode 0,
// invTypeCode 15, typeDefault folder 15 = Photo Album)
// with zero L$ deducted; only an explicit second
// "Confirm Upload (L$...)" transmits the codestream to
// the one-time uploader URL. Edits/retake invalidate a
// stale quote; dismissal is blocked while uploading.
//
// macOS translation (mouse + keyboard, multi-window,
// menu bar, sandbox file conventions — never an
// Android bottom-sheet copy):
//   * The preview is a window-attached sheet on the
//     session window (Escape closes, blocked while
//     uploading), reached from Camera > Snapshot
//     Preview… in the menu bar; the docked PHOTO TOOLS
//     panel hosts the same gate state.
//   * Local save goes through NSSavePanel (sandboxed
//     user-selected file, defaulting to ~/Pictures)
//     instead of Android MediaStore Pictures/Linkpoint.
//   * Menu item and panel actions are present-but-
//     disabled until the Filament readback/capture seam
//     and the base quote/confirm verbs exist — the
//     macOS menu convention, never hidden, never faked.
//
// Android defects recorded, not copied:
//   * sanitize take(63/127) counts UTF-16 units and can
//     split a surrogate pair; Swift prefix counts
//     grapheme clusters (safer, same ASCII result).
//   * Step 1 encodes the .j2c BEFORE requesting the
//     quote, so a quote failure wastes the encode.
//     Order kept for parity; it is observable only as
//     latency, never as a charge.
//   * invalidateQuote leaves Uploaded standing and a
//     retake resets the edited name to the timestamp
//     default. Kept verbatim (pinned below).
//
// Wiring honesty: this shell has no viewport readback
// seam (PhotoToolsSettings U-61/U-66 note) and base
// (U-67) exposes no requestSnapshotUploadQuote /
// confirmAssetUpload verbs, so the live panel renders
// the no-frame gate state with Save/Upload/Retake
// disabled. Geometry, limits, state machine, and copy
// are complete for the day those land; nothing here
// invents protocol behaviour.

/// Local save formats (Android `SnapshotFormat`).
enum MacSnapshotFormat492: String, CaseIterable {
    case jpeg = "JPEG"
    case png = "PNG"

    var label: String { rawValue }
    var mime: String {
        self == .jpeg ? "image/jpeg" : "image/png"
    }
    var ext: String { self == .jpeg ? "jpg" : "png" }
    /// Android compress quality for local saves.
    static let localSaveQuality = 95
}

/// Resolution presets (Android `SnapshotResolution`).
enum MacSnapshotResolution492: String, CaseIterable {
    case native = "Screen"
    case hd1080p = "1080p"
    case square1080 = "1:1 Square"
    case hiRes2k = "Hi-Res 2K"

    var label: String { rawValue }
    var width: Int {
        switch self {
        case .native: return 0
        case .hd1080p: return 1920
        case .square1080: return 1080
        case .hiRes2k: return 2048
        }
    }
    var height: Int {
        switch self {
        case .native: return 0
        case .hd1080p: return 1080
        case .square1080: return 1080
        case .hiRes2k: return 2048
        }
    }
}

/// Aspect-preserving framing (Android
/// `SnapshotFramingMode`; Fit letterboxes on black).
enum MacSnapshotFraming492: String, CaseIterable {
    case crop = "Crop"
    case fit = "Fit"
    var label: String { rawValue }
}

struct MacSnapshotRect492: Equatable {
    var left: Int
    var top: Int
    var width: Int
    var height: Int
}

/// Two-step upload state (Android `SnapshotUploadState`).
/// `quoted` carries the server-quoted price; nothing is
/// charged until confirm moves quoted -> uploading.
enum MacSnapshotUploadState492: Equatable {
    case idle
    case encodingAndQuoting
    case quoted(uploadPrice: Int)
    case uploading
    case uploaded(uploadPrice: Int)
    case failed(message: String)

    var isBusy: Bool {
        self == .encodingAndQuoting || self == .uploading
    }
    /// Android canDismiss: blocked only while uploading.
    var canDismiss: Bool { self != .uploading }
    /// Confirm is reachable only from a live quote.
    var canConfirm: Bool {
        if case .quoted = self { return true }
        return false
    }
    /// Edits/retake invalidate quoted/quoting/failed;
    /// idle, uploading, and uploaded stand (defect note
    /// in header — Uploaded is not cleared).
    var invalidatedByEdit: MacSnapshotUploadState492 {
        switch self {
        case .quoted, .encodingAndQuoting, .failed:
            return .idle
        case .idle, .uploading, .uploaded:
            return self
        }
    }
}

enum MacSnapshotPreview492 {
    static let maxNameLength = 63
    static let maxDescriptionLength = 127
    /// Photo Album folder typeDefault (Android
    /// PHOTO_ALBUM_TYPE_DEFAULT).
    static let photoAlbumTypeDefault = 15
    /// J2kEncoder.SL_MAX_TEXTURE_DIMENSION.
    static let slMaxTextureDimension = 1024
    static let minPotDimension = 4
    static let aspectEpsilon = 1e-3

    // MARK: Quote request spec (ViewerSession
    // requestSnapshotUploadQuote, verbatim codes)
    static let quoteAssetType = "texture"
    static let quoteInventoryType = "snapshot"
    static let quoteAssetTypeCode = 0
    static let quoteInvTypeCode = 15
    static let quoteTypeDefaultFolder = 15
    static let uploadCapability = "NewFileAgentInventory"

    // MARK: Copy (strings.xml verbatim)
    static let title = "Snapshot Preview"
    static let retakeLabel = "Retake"
    static let closeLabel = "Close Snapshot Preview"
    static let imageLabel =
        "Frozen 3D viewport snapshot preview"
    static let capturingLabel = "Capturing viewport…"
    static let nameLabel = "Snapshot Name"
    static let descriptionLabel = "Description"
    static let hideHudLabel = "Hide HUD before capture"
    static let hideHudSummary =
        "Temporarily hides overlays when retaking a shot"
    static let defaultFolderLabel = "Photo Album"
    static let saveToDeviceLabel = "Save to Device"
    static let uploadToSlLabel = "Upload to SL"
    static let quotingLabel = "Quoting…"
    static let encodingQuoteLabel =
        "Encoding JPEG2000 & requesting fee quote…"
    static let uploadingLabel =
        "Uploading snapshot to Photo Album…"
    static let unavailableDisconnected =
        "Sign in to a region to upload snapshots."
    static let unavailableRegion =
        "Grid asset upload unavailable in this region."
    static let unknownError = "Unknown error"

    static func destinationLabel(folderName: String?)
        -> String {
        let name = folderName.flatMap {
            $0.trimmingCharacters(in: .whitespaces).isEmpty
                ? nil : $0
        } ?? defaultFolderLabel
        return "Destination: \(name)"
    }

    /// Fee row: pending before a quote, quoted/free from
    /// the server price, paid after upload.
    static func feeLabel(
        state: MacSnapshotUploadState492
    ) -> String {
        switch state {
        case .quoted(let price):
            return price > 0 ? "Fee: L$\(price)"
                             : "Fee: Free"
        case .uploaded(let price):
            return "Paid: L$\(price)"
        default:
            return "Fee: Quote on upload"
        }
    }

    /// Primary action label by state (Android dual
    /// action bar): Upload -> Quoting -> Confirm (fee).
    static func uploadActionLabel(
        state: MacSnapshotUploadState492
    ) -> String {
        switch state {
        case .encodingAndQuoting:
            return quotingLabel
        case .quoted(let price):
            return price > 0
                ? "Confirm Upload (L$\(price))"
                : "Confirm Upload (Free)"
        default:
            return uploadToSlLabel
        }
    }

    static func uploadedBanner(folderName: String?,
                               assetId: UUID) -> String {
        let name = folderName.flatMap {
            $0.trimmingCharacters(in: .whitespaces).isEmpty
                ? nil : $0
        } ?? defaultFolderLabel
        let short = String(
            assetId.uuidString.lowercased().prefix(8))
        return "Uploaded to \(name) (Asset \(short))"
    }

    /// Upload availability: connected AND the
    /// NewFileAgentInventory capability present.
    static func hasUploadCapability(
        isConnected: Bool, capability: String?
    ) -> Bool {
        isConnected
            && !(capability ?? "")
                .trimmingCharacters(in: .whitespaces)
                .isEmpty
    }

    static func unavailableNotice(
        isConnected: Bool, capability: String?
    ) -> String? {
        if hasUploadCapability(isConnected: isConnected,
                               capability: capability) {
            return nil
        }
        return isConnected ? unavailableRegion
                           : unavailableDisconnected
    }

    // MARK: Name / description limits

    static func sanitizeName(_ raw: String) -> String {
        String(raw.prefix(maxNameLength))
    }

    static func sanitizeDescription(_ raw: String)
        -> String {
        String(raw.prefix(maxDescriptionLength))
    }

    /// `Linkpoint Snapshot yyyyMMdd_HHmmss` (Android
    /// defaultSnapshotName; locale pinned POSIX).
    static func defaultSnapshotName(
        date: Date = Date(),
        timeZone: TimeZone = .current
    ) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyyMMdd_HHmmss"
        return "Linkpoint Snapshot \(f.string(from: date))"
    }

    /// Step-1 inputs: trim, clamp, blank name falls
    /// back to the timestamp default.
    static func quoteInputs(
        name: String, description: String,
        defaultName: String
    ) -> (name: String, description: String) {
        let cleanName = sanitizeName(
            name.trimmingCharacters(in: .whitespaces))
        return (
            cleanName.isEmpty ? defaultName : cleanName,
            sanitizeDescription(description.trimmingCharacters(
                in: .whitespaces)))
    }

    /// Local file-name prefix (Android
    /// sanitizeFileNamePrefix): unsafe runs and
    /// whitespace collapse to "_", edges trimmed,
    /// <= 63, blank falls back to Linkpoint_<stamp>.
    static func sanitizeFileNamePrefix(
        _ raw: String?, timestamp: String
    ) -> String {
        var cleaned = (raw ?? "")
            .trimmingCharacters(in: .whitespaces)
        cleaned = cleaned.replacingOccurrences(
            of: "[^A-Za-z0-9._ -]+", with: "_",
            options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(
            of: "\\s+", with: "_",
            options: .regularExpression)
        while let first = cleaned.first,
              first == "_" || first == "." {
            cleaned.removeFirst()
        }
        while let last = cleaned.last,
              last == "_" || last == "." {
            cleaned.removeLast()
        }
        cleaned = String(cleaned.prefix(maxNameLength))
        return cleaned.isEmpty
            ? "Linkpoint_\(timestamp)" : cleaned
    }

    /// Failure copy: the error's message when non-blank,
    /// else "Unknown error". Cancellation is never a
    /// failure state (rethrown on Android).
    static func failureMessage(_ message: String?)
        -> String {
        guard let message,
              !message.trimmingCharacters(
                in: .whitespaces).isEmpty
        else { return unknownError }
        return message
    }

    // MARK: Geometry (SnapshotCapture verbatim)

    static func targetDimensions(
        srcWidth: Int, srcHeight: Int,
        resolution: MacSnapshotResolution492
    ) -> (width: Int, height: Int) {
        let safeW = max(srcWidth, 1)
        let safeH = max(srcHeight, 1)
        if resolution == .native
            || resolution.width <= 0
            || resolution.height <= 0 {
            return (safeW, safeH)
        }
        return (resolution.width, resolution.height)
    }

    /// Largest centered crop matching the target aspect
    /// without stretching. Nil on non-positive input
    /// (Android require() throws).
    static func centerCropRect(
        srcWidth: Int, srcHeight: Int,
        targetWidth: Int, targetHeight: Int
    ) -> MacSnapshotRect492? {
        guard srcWidth > 0, srcHeight > 0,
              targetWidth > 0, targetHeight > 0
        else { return nil }
        let srcRatio = Double(srcWidth) / Double(srcHeight)
        let targetRatio =
            Double(targetWidth) / Double(targetHeight)
        if abs(srcRatio - targetRatio) <= aspectEpsilon {
            return MacSnapshotRect492(
                left: 0, top: 0,
                width: srcWidth, height: srcHeight)
        }
        if srcRatio > targetRatio {
            let cropW = min(max(
                Int((Double(srcHeight) * targetRatio)
                    .rounded()), 1), srcWidth)
            return MacSnapshotRect492(
                left: max((srcWidth - cropW) / 2, 0),
                top: 0, width: cropW, height: srcHeight)
        }
        let cropH = min(max(
            Int((Double(srcWidth) / targetRatio)
                .rounded()), 1), srcHeight)
        return MacSnapshotRect492(
            left: 0,
            top: max((srcHeight - cropH) / 2, 0),
            width: srcWidth, height: cropH)
    }

    /// Centered aspect-preserving fit placement
    /// (letterbox/pillarbox on black).
    static func fitPlacement(
        srcWidth: Int, srcHeight: Int,
        targetWidth: Int, targetHeight: Int
    ) -> MacSnapshotRect492? {
        guard srcWidth > 0, srcHeight > 0,
              targetWidth > 0, targetHeight > 0
        else { return nil }
        let srcRatio = Double(srcWidth) / Double(srcHeight)
        let fitW: Int
        let fitH: Int
        if srcRatio
            > Double(targetWidth) / Double(targetHeight) {
            fitW = targetWidth
            fitH = min(max(
                Int((Double(targetWidth) / srcRatio)
                    .rounded()), 1), targetHeight)
        } else {
            fitW = min(max(
                Int((Double(targetHeight) * srcRatio)
                    .rounded()), 1), targetWidth)
            fitH = targetHeight
        }
        return MacSnapshotRect492(
            left: max((targetWidth - fitW) / 2, 0),
            top: max((targetHeight - fitH) / 2, 0),
            width: fitW, height: fitH)
    }

    /// J2kEncoder nearest power-of-two, clamped
    /// 4...maxDimension (ties keep the lower value).
    static func nearestPowerOfTwoClamped(
        _ value: Int, maxDimension: Int
    ) -> Int {
        let clamped = min(max(value, minPotDimension),
                          maxDimension)
        var lo = minPotDimension
        while (lo << 1) <= clamped
            && (lo << 1) <= maxDimension {
            lo <<= 1
        }
        let hi = min(lo << 1, maxDimension)
        return (hi == lo || clamped - lo <= hi - clamped)
            ? lo : hi
    }

    /// .j2c upload dimensions: preset target, clamped
    /// proportionally to maxDimension (4...1024) before
    /// snapping each axis to power-of-two.
    static func j2kUploadDimensions(
        srcWidth: Int, srcHeight: Int,
        resolution: MacSnapshotResolution492,
        maxDimension: Int = slMaxTextureDimension
    ) -> (width: Int, height: Int) {
        let target = targetDimensions(
            srcWidth: srcWidth, srcHeight: srcHeight,
            resolution: resolution)
        let clampedMax = min(
            max(maxDimension, minPotDimension),
            slMaxTextureDimension)
        var scaledW = target.width
        var scaledH = target.height
        let longest = max(target.width, target.height)
        if longest > clampedMax {
            let scale =
                Double(clampedMax) / Double(longest)
            scaledW = min(max(
                Int((Double(target.width) * scale)
                    .rounded()), 1), clampedMax)
            scaledH = min(max(
                Int((Double(target.height) * scale)
                    .rounded()), 1), clampedMax)
        }
        return (
            nearestPowerOfTwoClamped(
                scaledW, maxDimension: clampedMax),
            nearestPowerOfTwoClamped(
                scaledH, maxDimension: clampedMax))
    }

    /// Codestream gate: ISO 15444-1 SOC (FF 4F) + SIZ
    /// (FF 51); never JPEG (FF D8) or PNG (89 50 4E 47).
    static func isJ2cCodestream(_ bytes: [UInt8]) -> Bool {
        bytes.count >= 4
            && bytes[0] == 0xFF && bytes[1] == 0x4F
            && bytes[2] == 0xFF && bytes[3] == 0x51
    }

    static func isValidJ2kPayloadDimensions(
        width: Int, height: Int
    ) -> Bool {
        func pot(_ v: Int) -> Bool {
            v >= minPotDimension
                && v <= slMaxTextureDimension
                && (v & (v - 1)) == 0
        }
        return pot(width) && pot(height)
    }

    // MARK: Live gate (no capture seam / base verbs yet)

    /// Menu/panel actions enable only with a frozen
    /// frame; upload additionally needs the capability.
    static func menuItemEnabled(hasFrozenFrame: Bool)
        -> Bool {
        hasFrozenFrame
    }

    static func saveEnabled(hasFrozenFrame: Bool)
        -> Bool {
        hasFrozenFrame
    }

    static func uploadEnabled(
        hasFrozenFrame: Bool, isConnected: Bool,
        capability: String?,
        state: MacSnapshotUploadState492
    ) -> Bool {
        hasFrozenFrame
            && hasUploadCapability(
                isConnected: isConnected,
                capability: capability)
            && !state.isBusy
            && !isUploaded(state)
    }

    static func isUploaded(
        _ state: MacSnapshotUploadState492
    ) -> Bool {
        if case .uploaded = state { return true }
        return false
    }

    static let waitingForFrame =
        "No snapshot captured yet — the viewport "
        + "readback seam is not wired in this shell."
}

/// Live PHOTO TOOLS panel / sheet content. No capture
/// seam or base quote verbs exist yet (U-61/U-66/U-67),
/// so this renders the honest gate state: framing,
/// preset, and format pickers selectable, name and
/// description editable within the SL limits, and
/// Retake / Save to Device / Upload to SL disabled.
/// When the seam lands, the same view takes the frozen
/// frame and enablement follows the policy unchanged.
struct MacSnapshotPreviewView492: View {
    var hasFrozenFrame: Bool = false
    var isConnected: Bool = false
    var uploadCapability: String? = nil
    var folderName: String? = nil

    @State private var framing: MacSnapshotFraming492 =
        .crop
    @State private var resolution:
        MacSnapshotResolution492 = .native
    @State private var format: MacSnapshotFormat492 =
        .jpeg
    @State private var name: String =
        MacSnapshotPreview492.defaultSnapshotName()
    @State private var snapshotDescription: String = ""
    @State private var hideHud: Bool = false
    @State private var uploadState:
        MacSnapshotUploadState492 = .idle

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(MacSnapshotPreview492.title)
                .font(.title3)
            if !hasFrozenFrame {
                Text(MacSnapshotPreview492.waitingForFrame)
                    .foregroundStyle(.secondary)
            }
            Picker("Framing", selection: $framing) {
                ForEach(MacSnapshotFraming492.allCases,
                        id: \.self) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            Picker("Resolution", selection: $resolution) {
                ForEach(MacSnapshotResolution492.allCases,
                        id: \.self) { preset in
                    Text(preset.label).tag(preset)
                }
            }
            .pickerStyle(.segmented)
            Picker("Format", selection: $format) {
                ForEach(MacSnapshotFormat492.allCases,
                        id: \.self) { fmt in
                    Text(fmt.label).tag(fmt)
                }
            }
            .pickerStyle(.segmented)
            TextField(MacSnapshotPreview492.nameLabel,
                      text: $name)
                .onChange(of: name) { _, newValue in
                    name = MacSnapshotPreview492
                        .sanitizeName(newValue)
                    uploadState =
                        uploadState.invalidatedByEdit
                }
                .accessibilityIdentifier(
                    "snapshot_preview_name")
            TextField(
                MacSnapshotPreview492.descriptionLabel,
                text: $snapshotDescription)
                .onChange(of: snapshotDescription) {
                    _, newValue in
                    snapshotDescription =
                        MacSnapshotPreview492
                            .sanitizeDescription(newValue)
                    uploadState =
                        uploadState.invalidatedByEdit
                }
                .accessibilityIdentifier(
                    "snapshot_preview_description")
            Toggle(MacSnapshotPreview492.hideHudLabel,
                   isOn: $hideHud)
                .help(MacSnapshotPreview492.hideHudSummary)
            HStack(spacing: 8) {
                Text(MacSnapshotPreview492
                    .destinationLabel(
                        folderName: folderName))
                Text(MacSnapshotPreview492
                    .feeLabel(state: uploadState))
                    .accessibilityIdentifier(
                        "snapshot_preview_fee")
            }
            .font(.callout)
            if let notice = MacSnapshotPreview492
                .unavailableNotice(
                    isConnected: isConnected,
                    capability: uploadCapability) {
                Text(notice)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Button(MacSnapshotPreview492.retakeLabel) {}
                    .disabled(!hasFrozenFrame)
                    .accessibilityIdentifier(
                        "snapshot_preview_retake")
                Button(MacSnapshotPreview492
                    .saveToDeviceLabel) {}
                    .disabled(!MacSnapshotPreview492
                        .saveEnabled(
                            hasFrozenFrame: hasFrozenFrame))
                    .accessibilityIdentifier(
                        "snapshot_preview_save")
                Button(MacSnapshotPreview492
                    .uploadActionLabel(state: uploadState)) {}
                    .disabled(!MacSnapshotPreview492
                        .uploadEnabled(
                            hasFrozenFrame: hasFrozenFrame,
                            isConnected: isConnected,
                            capability: uploadCapability,
                            state: uploadState))
                    .accessibilityIdentifier(
                        "snapshot_preview_upload")
            }
            Spacer()
        }
        .padding(16)
        .frame(minWidth: 380, minHeight: 320,
               alignment: .topLeading)
        .accessibilityIdentifier("snapshot_preview_sheet")
    }
}
