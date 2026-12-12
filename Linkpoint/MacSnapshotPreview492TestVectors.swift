import Foundation

// Mirror cycle 492 pinned vectors: snapshot preview /
// J2K Photo Album (Android PR #301). Cases mirror
// Android SnapshotPreviewFlowTest verbatim where they
// exist, plus the macOS sheet/menu/save-panel
// translation. Pure Foundation; verified on this VM by
// the python mirror in docs/MIRROR-CYCLE-492.md (no
// Xcode — UNVERIFIED-ON-APPLE).

enum MacSnapshotPreview492TestVectors {
    static func pinnedVectors492() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias P = MacSnapshotPreview492

        // Android centerCropPreservesAspectRatio...
        out["centerCrop"] =
            P.centerCropRect(srcWidth: 1920, srcHeight: 1080,
                             targetWidth: 1080,
                             targetHeight: 1080)
                == MacSnapshotRect492(left: 420, top: 0,
                                      width: 1080,
                                      height: 1080)
            && P.centerCropRect(srcWidth: 1080,
                                srcHeight: 2400,
                                targetWidth: 1920,
                                targetHeight: 1080)
                == MacSnapshotRect492(left: 0, top: 896,
                                      width: 1080,
                                      height: 608)
            && P.centerCropRect(srcWidth: 2400,
                                srcHeight: 1080,
                                targetWidth: 2048,
                                targetHeight: 2048)
                == MacSnapshotRect492(left: 660, top: 0,
                                      width: 1080,
                                      height: 1080)
            && P.centerCropRect(srcWidth: 0, srcHeight: 1080,
                                targetWidth: 1080,
                                targetHeight: 1080) == nil

        // Android fitPlacementPreservesAspectRatio...
        out["fitPlacement"] =
            P.fitPlacement(srcWidth: 1080, srcHeight: 2400,
                           targetWidth: 1920,
                           targetHeight: 1080)
                == MacSnapshotRect492(left: 717, top: 0,
                                      width: 486,
                                      height: 1080)

        // Android j2kUploadDimensionsClampToPowerOfTwo...
        func j2k(_ w: Int, _ h: Int,
                 _ r: MacSnapshotResolution492)
            -> Bool {
            let d = P.j2kUploadDimensions(
                srcWidth: w, srcHeight: h, resolution: r)
            return P.isValidJ2kPayloadDimensions(
                width: d.width, height: d.height)
        }
        let hd = P.j2kUploadDimensions(
            srcWidth: 1920, srcHeight: 1080,
            resolution: .hd1080p)
        let sq = P.j2kUploadDimensions(
            srcWidth: 1920, srcHeight: 1080,
            resolution: .square1080)
        let hi = P.j2kUploadDimensions(
            srcWidth: 1920, srcHeight: 1080,
            resolution: .hiRes2k)
        let nat = P.j2kUploadDimensions(
            srcWidth: 1080, srcHeight: 2400,
            resolution: .native)
        out["j2kDimensions"] =
            hd.width == 1024 && hd.height == 512
            && sq.width == 1024 && sq.height == 1024
            && hi.width == 1024 && hi.height == 1024
            && nat.width == 512 && nat.height == 1024
            && j2k(30, 20, .native)
            && P.nearestPowerOfTwoClamped(
                768, maxDimension: 1024) == 512
            && P.nearestPowerOfTwoClamped(
                769, maxDimension: 1024) == 1024
            && P.nearestPowerOfTwoClamped(
                1, maxDimension: 1024) == 4

        // Android encode...ValidJpeg2000CodestreamHeader
        out["j2cHeader"] =
            P.isJ2cCodestream([0xFF, 0x4F, 0xFF, 0x51, 0])
            && !P.isJ2cCodestream([0xFF, 0xD8, 0xFF, 0xE0])
            && !P.isJ2cCodestream([0x89, 0x50, 0x4E, 0x47])
            && !P.isJ2cCodestream([0xFF, 0x4F])
            && !P.isValidJ2kPayloadDimensions(
                width: 1000, height: 512)
            && !P.isValidJ2kPayloadDimensions(
                width: 2048, height: 512)

        // Presets / formats verbatim.
        out["presets"] =
            MacSnapshotResolution492.allCases
                .map(\.label)
                == ["Screen", "1080p", "1:1 Square",
                    "Hi-Res 2K"]
            && P.targetDimensions(srcWidth: 800,
                                  srcHeight: 600,
                                  resolution: .native)
                .width == 800
            && P.targetDimensions(srcWidth: 800,
                                  srcHeight: 600,
                                  resolution: .hd1080p)
                .height == 1080
            && MacSnapshotFormat492.jpeg.mime
                == "image/jpeg"
            && MacSnapshotFormat492.png.ext == "png"
            && MacSnapshotFormat492.localSaveQuality == 95
            && MacSnapshotFraming492.crop.label == "Crop"
            && MacSnapshotFraming492.fit.label == "Fit"

        // Android snapshotNameAndDescriptionEnforce...
        out["nameLimits"] =
            P.sanitizeName(
                String(repeating: "A", count: 100)).count
                == 63
            && P.sanitizeDescription(
                String(repeating: "B", count: 200)).count
                == 127
            && P.defaultSnapshotName(
                date: Date(timeIntervalSince1970: 0),
                timeZone: TimeZone(secondsFromGMT: 0)!)
                == "Linkpoint Snapshot 19700101_000000"
            && P.quoteInputs(name: "  ",
                             description: "  hi  ",
                             defaultName: "D").name == "D"
            && P.quoteInputs(name: " Sunset ",
                             description: "x",
                             defaultName: "D").name == "Sunset"
            && P.sanitizeFileNamePrefix(
                "My Shot!.png", timestamp: "T")
                == "My_Shot_.png"
            && P.sanitizeFileNamePrefix(
                nil, timestamp: "20261212_092200")
                == "Linkpoint_20261212_092200"

        // Quote spec: Photo Album, snapshot inventory.
        out["quoteSpec"] =
            P.quoteAssetType == "texture"
            && P.quoteInventoryType == "snapshot"
            && P.quoteAssetTypeCode == 0
            && P.quoteInvTypeCode == 15
            && P.quoteTypeDefaultFolder == 15
            && P.photoAlbumTypeDefault == 15
            && P.destinationLabel(folderName: nil)
                == "Destination: Photo Album"
            && P.destinationLabel(folderName: "Snaps")
                == "Destination: Snaps"
            && P.destinationLabel(folderName: "  ")
                == "Destination: Photo Album"

        // Two-step state machine: no confirm before a
        // quote, dismissal blocked only while uploading,
        // edits invalidate quoted/quoting/failed only.
        out["stateMachine"] =
            !MacSnapshotUploadState492.idle.canConfirm
            && MacSnapshotUploadState492
                .quoted(uploadPrice: 10).canConfirm
            && MacSnapshotUploadState492.idle.canDismiss
            && !MacSnapshotUploadState492.uploading
                .canDismiss
            && MacSnapshotUploadState492
                .quoted(uploadPrice: 10)
                .invalidatedByEdit == .idle
            && MacSnapshotUploadState492
                .encodingAndQuoting
                .invalidatedByEdit == .idle
            && MacSnapshotUploadState492
                .failed(message: "x")
                .invalidatedByEdit == .idle
            && MacSnapshotUploadState492.uploading
                .invalidatedByEdit == .uploading
            && MacSnapshotUploadState492
                .uploaded(uploadPrice: 10)
                .invalidatedByEdit
                == .uploaded(uploadPrice: 10)
            && P.feeLabel(state: .idle)
                == "Fee: Quote on upload"
            && P.feeLabel(state: .quoted(uploadPrice: 10))
                == "Fee: L$10"
            && P.feeLabel(state: .quoted(uploadPrice: 0))
                == "Fee: Free"
            && P.feeLabel(state: .uploaded(uploadPrice: 10))
                == "Paid: L$10"
            && P.uploadActionLabel(state: .idle)
                == "Upload to SL"
            && P.uploadActionLabel(
                state: .encodingAndQuoting) == "Quoting…"
            && P.uploadActionLabel(
                state: .quoted(uploadPrice: 10))
                == "Confirm Upload (L$10)"
            && P.uploadActionLabel(
                state: .quoted(uploadPrice: 0))
                == "Confirm Upload (Free)"
            && P.failureMessage("Insufficient funds")
                == "Insufficient funds"
            && P.failureMessage("  ") == "Unknown error"
            && P.failureMessage(nil) == "Unknown error"

        // Availability notices + live gate (no frame /
        // no capability yet: everything disabled).
        out["availabilityGate"] =
            P.unavailableNotice(isConnected: false,
                                capability: nil)
                == "Sign in to a region to upload "
                + "snapshots."
            && P.unavailableNotice(isConnected: true,
                                   capability: nil)
                == "Grid asset upload unavailable in "
                + "this region."
            && P.unavailableNotice(
                isConnected: true,
                capability: "https://sim.example/up")
                == nil
            && !P.menuItemEnabled(hasFrozenFrame: false)
            && P.menuItemEnabled(hasFrozenFrame: true)
            && !P.saveEnabled(hasFrozenFrame: false)
            && !P.uploadEnabled(
                hasFrozenFrame: true, isConnected: true,
                capability: nil, state: .idle)
            && P.uploadEnabled(
                hasFrozenFrame: true, isConnected: true,
                capability: "https://sim.example/up",
                state: .quoted(uploadPrice: 10))
            && !P.uploadEnabled(
                hasFrozenFrame: true, isConnected: true,
                capability: "https://sim.example/up",
                state: .uploading)

        return out
    }
}
