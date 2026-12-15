import Foundation
import Observation
import SwiftUI

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides the upload studio
// view) that touches the generated framework for the
// `NewFileAgentInventory` asset upload verbs. It is written
// against the trunk's `ViewerSession` upload surface
// (Android trunk `6bb511b5`, core/ViewerSession.kt) — it has
// NOT been compiled against a built framework (no Xcode on
// this VM; base Apple targets UNVERIFIED), and no live
// `ViewerSession` exists in the shell yet, so no live
// session exists to construct this adapter with. The
// adapter takes the session as an attach parameter on
// purpose: it cannot be used before a session exists, and
// it never opens a UDP circuit or a login on its own.
//
// Line pins below are against the LOCAL base-seed read
// (HEAD `9ab9dd4`) and the trunk commit `6bb511b5` —
// re-pin against the framework header on the first Xcode
// build. On that build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h)
// and correct, in this file only:
//   * the `import` below and every `LinkpointBase.`
//     qualification (the module name itself is the first
//     thing to confirm — see `MacInventorySessionAdapter`);
//   * `ViewerSession.hasUploadCapability()` — the trunk
//     reads `_capabilities.value["NewFileAgentInventory"]`
//     (trunk ViewerSession.kt:3458); confirm the shell's
//     capabilities snapshot exposes the same key and the
//     same CONNECTED-state gate, or keep the
//     `noteCapabilities` injection below;
//   * `ViewerSession.uploadTexture(name:imageBytes:
//     description:targetFolderId:nextOwnerMask:)` (trunk
//     :3515, `suspend fun` — Kotlin suspend exports as
//     Swift `async`), `uploadMeshModel` (:3538),
//     `uploadSoundAsset` (:3561), `uploadAnimationAsset`
//     (:3584), `uploadMaterialAsset` (:3607),
//     `uploadNotecardAsset` (:3630), `uploadScriptAsset`
//     (:3653) — all `suspend fun`, all returning the new
//     asset UUID, all taking `targetFolderId: UUID? = nil`
//     and `nextOwnerMask: Int = 581632` (the trunk's
//     default `nextOwnerMask` = MOVE | MODIFY | COPY |
//     TRANSFER).
// Do NOT work around a mismatch by re-implementing the
// upload wire behaviour in Swift: shared behaviour travels
// via linkpoint-base, always.
//
// BASE GAPS (recorded in docs/ASSET-UPLOAD-MACOS.md, NOT
// worked around here):
//   * F120-B1 — base `commonMain` has NO upload surface
//     at all (checked this cycle: zero
//     `uploadNewFileAgentInventory` / `uploadTexture` /
//     `NewFileAgentInventory` hits in base-seed
//     `core/src/main/kotlin/` at local `9ab9dd4`, remote
//     `f251ca87`). Every upload verb in this file returns
//     `.unavailable("base upload verb owed")` until base
//     lands `uploadNewFileAgentInventory` + the seven
//     per-kind verbs. The in-shell conversion + preview
//     (`MacColladaToGltfConverter`, `MacAssetUploadLogic`)
//     is pure Swift and works offline; only the grid send
//     waits on base.
//   * F120-B2 — the trunk's two-step upload posts LLSD XML
//     (`Llsd.toXml`) to the capability URL; the request
//     builder here (`uploadRequestXml`) produces the same
//     9-field document. Confirm its shape against
//     `Llsd.toXml` on the first Xcode build — the shell
//     has an LLSD XML serializer in the Omnifilter
//     settings, but its map shape must be checked before
//     the adapter swaps to it.

/// The outcome of an asset upload verb: sent to the base
/// (with the new asset id), refused with the reason, no
/// session attached, or unavailable because the base verb
/// does not exist yet (the inventory adapter's
/// `MacInventoryActionResult` pattern, with the asset id
/// on success so the receipts card can record it).
public enum MacAssetUploadResult: Equatable {
    case sent(UUID)
    case refused(String)
    case noSession
    case unavailable(String)
}

/// The capability pill state (trunk `MeshUploadDialog`
/// `:576-591`, unchanged): Grid Ready when connected with
/// the capability, the region-lacks-cap state when
/// connected without it, and the not-connected state
/// otherwise. Offline conversion + local `.glb` save stay
/// available in all three states.
public enum MacUploadCapabilityState: Equatable {
    case gridReady(targetFolderName: String)
    case regionLacksCapability
    case notConnected
}

/// The upload half of the base session, behind a class the
/// Upload Studio window reads: the capability state, the
/// target folder, and the seven per-kind upload verbs. The
/// session cycle attaches the live session once login
/// completes; until then every verb returns `.noSession`.
@Observable
public final class MacAssetUploadSessionAdapter {
    /// The capability pill state for the studio window.
    public private(set) var capabilityState: MacUploadCapabilityState = .notConnected
    /// Whether a live session is attached.
    public private(set) var isSessionAttached: Bool = false
    /// One-line status for the session screen's Upload Asset
    /// button (the inventory adapter's `statusLine` pattern —
    /// added in the cycle-121 follow-up, when the app wiring
    /// landed).
    public private(set) var statusLine: String = "No session — asset upload is unavailable until login."
    /// True while an upload is in flight.
    public private(set) var uploadBusy: Bool = false
    /// The last upload error, shown as the window's error
    /// line.
    public private(set) var lastError: String?

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?
    /// The region's capability map, injected by the
    /// session cycle (the trunk reads
    /// `_capabilities.value["NewFileAgentInventory"]`).
    @ObservationIgnored private var capabilities: [String: String] = [:]
    /// The inventory snapshot, injected by the session
    /// cycle (the trunk reads `_inventory.value` for
    /// folder resolution).
    @ObservationIgnored private var inventoryState: MacInventoryState = MacInventoryState()

    // MARK: Session cycle

    /// Attach the live session. The session cycle calls
    /// this once a `ViewerSession` exists; until then the
    /// adapter holds no capability and the window shows
    /// the no-session state.
    public func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        if isSessionAttached != true { isSessionAttached = true }
        refreshCapabilityState()
    }

    /// Detach the session (logout path): drop the session
    /// and the capability snapshot. Never called while an
    /// upload is in flight — the caller waits for
    /// `uploadBusy` to clear first.
    public func detach() {
        session = nil
        capabilities = [:]
        inventoryState = MacInventoryState()
        if isSessionAttached != false { isSessionAttached = false }
        if capabilityState != .notConnected { capabilityState = .notConnected }
        if lastError != nil { lastError = nil }
        if statusLine != "No session — asset upload is unavailable until login." { statusLine = "No session — asset upload is unavailable until login." }
    }

    /// Reset on disconnect (the Log Out button's call):
    /// detach and clear the snapshot (the inventory
    /// adapter's `resetOnDisconnected` pattern — added in
    /// the cycle-121 follow-up, when the app wiring landed).
    public func resetOnDisconnected() {
        detach()
    }

    /// Note the region's capability map (called by the
    /// session cycle when the caps arrive or change).
    /// `NewFileAgentInventory` is the upload capability
    /// (trunk ViewerSession.kt:3458).
    public func noteCapabilities(_ caps: [String: String]) {
        capabilities = caps
        refreshCapabilityState()
    }

    /// Note the inventory snapshot (called by the session
    /// cycle when the folder tree arrives or changes).
    /// Folder resolution reads it (trunk
    /// ViewerSession.kt:3475-3479).
    public func noteInventoryState(_ state: MacInventoryState) {
        inventoryState = state
        refreshCapabilityState()
    }

    /// True when the current region advertises the
    /// `NewFileAgentInventory` asset upload capability
    /// (trunk `hasUploadCapability`, :3458-3459).
    public var hasUploadCapability: Bool {
        isSessionAttached && !(capabilities["NewFileAgentInventory"] ?? "").isEmpty
    }

    // MARK: Upload verbs (F120-B1 — all unavailable until base lands them)

    /// Upload a texture asset (trunk `uploadTexture`,
    /// ViewerSession.kt:3515: `asset_type = texture`,
    /// folder typeDefault 0, cost L$10).
    public func uploadTexture(
        name: String,
        imageBytes: Data,
        description: String = "Uploaded from Linkpoint",
        targetFolderId: UUID? = nil,
        nextOwnerMask: Int = MacAssetUploadLogic.defaultNextOwnerMask
    ) async -> MacAssetUploadResult {
        await upload(kind: .image, name: name, payload: imageBytes, description: description,
                     targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
    }

    /// Upload a 3D mesh asset (trunk `uploadMeshModel`,
    /// :3538: `asset_type = mesh`, folder typeDefault 49,
    /// cost L$10). The payload is the `LLMesh` binary from
    /// `MacMeshUploadEncoder.encodeToLlMesh`.
    public func uploadMeshModel(
        name: String,
        llMeshBytes: Data,
        description: String = "Uploaded from Linkpoint",
        targetFolderId: UUID? = nil,
        nextOwnerMask: Int = MacAssetUploadLogic.defaultNextOwnerMask
    ) async -> MacAssetUploadResult {
        await upload(kind: .mesh, name: name, payload: llMeshBytes, description: description,
                     targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
    }

    /// Upload a WAV/OGG sound asset (trunk
    /// `uploadSoundAsset`, :3561: `asset_type = sound`,
    /// folder typeDefault 1, cost L$10).
    public func uploadSoundAsset(
        name: String,
        soundBytes: Data,
        description: String = "Uploaded from Linkpoint",
        targetFolderId: UUID? = nil,
        nextOwnerMask: Int = MacAssetUploadLogic.defaultNextOwnerMask
    ) async -> MacAssetUploadResult {
        await upload(kind: .sound, name: name, payload: soundBytes, description: description,
                     targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
    }

    /// Upload a BVH/anim animation asset (trunk
    /// `uploadAnimationAsset`, :3584: `asset_type =
    /// animation`, folder typeDefault 20, cost L$10).
    public func uploadAnimationAsset(
        name: String,
        animationBytes: Data,
        description: String = "Uploaded from Linkpoint",
        targetFolderId: UUID? = nil,
        nextOwnerMask: Int = MacAssetUploadLogic.defaultNextOwnerMask
    ) async -> MacAssetUploadResult {
        await upload(kind: .animation, name: name, payload: animationBytes, description: description,
                     targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
    }

    /// Upload a glTF 2.0 PBR material asset (trunk
    /// `uploadMaterialAsset`, :3607: `asset_type =
    /// material`, folder typeDefault 57 = AT_MATERIAL,
    /// cost L$0).
    public func uploadMaterialAsset(
        name: String,
        materialBytes: Data,
        description: String = "Uploaded from Linkpoint",
        targetFolderId: UUID? = nil,
        nextOwnerMask: Int = MacAssetUploadLogic.defaultNextOwnerMask
    ) async -> MacAssetUploadResult {
        await upload(kind: .material, name: name, payload: materialBytes, description: description,
                     targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
    }

    /// Upload a plain-text notecard asset (trunk
    /// `uploadNotecardAsset`, :3630: `asset_type =
    /// notecard`, folder typeDefault 7, cost L$0).
    public func uploadNotecardAsset(
        name: String,
        notecardBytes: Data,
        description: String = "Uploaded from Linkpoint",
        targetFolderId: UUID? = nil,
        nextOwnerMask: Int = MacAssetUploadLogic.defaultNextOwnerMask
    ) async -> MacAssetUploadResult {
        await upload(kind: .text, name: name, payload: notecardBytes, description: description,
                     targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask)
    }

    /// Upload an LSL script source asset (trunk
    /// `uploadScriptAsset`, :3653: `asset_type = lsltext`,
    /// folder typeDefault 10, cost L$0).
    public func uploadScriptAsset(
        name: String,
        scriptBytes: Data,
        description: String = "Uploaded from Linkpoint",
        targetFolderId: UUID? = nil,
        nextOwnerMask: Int = MacAssetUploadLogic.defaultNextOwnerMask
    ) async -> MacAssetUploadResult {
        await upload(kind: .text, name: name, payload: scriptBytes, description: description,
                     targetFolderId: targetFolderId, nextOwnerMask: nextOwnerMask,
                     assetTypeOverride: "lsltext", inventoryTypeOverride: "script",
                     typeDefaultFolderOverride: 10)
    }

    // MARK: - Private

    /// The single upload entry: guards the session and the
    /// base verb, then — once base lands the verbs —
    /// delegates to `session.upload<Kind>`. Until then it
    /// returns `.unavailable` with the exact trunk line
    /// pin, and never touches the network: no re-implemented
    /// wire behaviour in the shell (F120-B1).
    private func upload(
        kind: MacUploadAssetKind,
        name: String,
        payload: Data,
        description: String,
        targetFolderId: UUID?,
        nextOwnerMask: Int,
        assetTypeOverride: String? = nil,
        inventoryTypeOverride: String? = nil,
        typeDefaultFolderOverride: Int? = nil
    ) async -> MacAssetUploadResult {
        guard session != nil else { return .noSession }
        // F120-B1: base has no upload verbs yet. The
        // request document below is built (and unit-pinned
        // by the vectors) so the call site is ready; the
        // send itself waits on base.
        _ = Self.uploadRequestXml(
            assetType: assetTypeOverride ?? Self.assetType(for: kind),
            inventoryType: inventoryTypeOverride ?? Self.assetType(for: kind),
            typeDefaultFolder: typeDefaultFolderOverride ?? kind.defaultFolderType,
            name: name,
            description: description,
            expectedCost: kind.expectedUploadCostLinden,
            targetFolderId: targetFolderId,
            nextOwnerMask: nextOwnerMask,
            inventoryState: inventoryState)
        return .unavailable(
            "base upload verb owed — ViewerSession.uploadNewFileAgentInventory (trunk ViewerSession.kt:3465) has no base counterpart at f251ca87")
    }

    /// The trunk's per-kind `asset_type` / `inventory_type`
    /// strings (ViewerSession.kt:3515-3675): texture, mesh,
    /// sound, animation, material, notecard — and `lsltext`
    /// / `script` for scripts (passed as overrides).
    static func assetType(for kind: MacUploadAssetKind) -> String {
        switch kind {
        case .mesh: return "mesh"
        case .image: return "texture"
        case .animation: return "animation"
        case .sound: return "sound"
        case .material: return "material"
        case .text: return "notecard"
        }
    }

    /// Resolve the upload target folder (trunk
    /// `uploadNewFileAgentInventory`, :3475-3479):
    /// explicit folder, else the first folder whose
    /// `typeDefault` matches the kind's default, else the
    /// inventory root, else the zero UUID.
    static func resolveTargetFolderId(
        targetFolderId: UUID?,
        typeDefaultFolder: Int,
        inventoryState: MacInventoryState
    ) -> UUID {
        if let targetFolderId { return targetFolderId }
        if let folder = inventoryState.folders.values.first(where: { $0.typeDefault == typeDefaultFolder }),
           let id = UUID(uuidString: folder.id) {
            return id
        }
        if let rootId = inventoryState.rootId, let id = UUID(uuidString: rootId) {
            return id
        }
        return UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    }

    /// Build the step-1 LLSD XML request document (trunk
    /// `uploadNewFileAgentInventory`, :3482-3499): the
    /// 9-field map `Llsd.toXml` sends — asset_type,
    /// inventory_type, folder_id, name (≤63), description
    /// (≤127), everyone_mask 0, group_mask 0,
    /// next_owner_mask, expected_upload_cost — POSTed to
    /// the `NewFileAgentInventory` capability URL with
    /// `application/llsd+xml`, 30 s timeout. The response
    /// must carry `state == "upload"` with a non-blank
    /// `uploader` URL, or the upload throws with
    /// `error.message` / the state / "Upload denied";
    /// step 2 POSTs the raw payload to the uploader URL
    /// with `application/octet-stream`, 60 s timeout, and
    /// the new asset id comes back as `new_asset` or
    /// `new_inventory_item` (else the zero UUID).
    static func uploadRequestXml(
        assetType: String,
        inventoryType: String,
        typeDefaultFolder: Int,
        name: String,
        description: String = "Uploaded from Linkpoint",
        expectedCost: Int = 10,
        targetFolderId: UUID? = nil,
        nextOwnerMask: Int = MacAssetUploadLogic.defaultNextOwnerMask,
        inventoryState: MacInventoryState
    ) -> String {
        let folderId = resolveTargetFolderId(
            targetFolderId: targetFolderId,
            typeDefaultFolder: typeDefaultFolder,
            inventoryState: inventoryState)
        // Canonical escaping (mirror cycle 453, Android
        // PR #90 XmlSupport): escapeQuotes keeps the prior
        // & < > " output and adds ' -> &apos; (identical
        // decoded value in element text).
        func esc(_ s: String) -> String {
            MacXmlSupport.escapeXml(s, escapeQuotes: true)
        }
        // LLSD XML map shape (`<?xml version="1.0"?>` +
        // `<llsd><map>…</map></llsd>`), one `<key>` +
        // typed value per field.
        return """
            <?xml version="1.0" encoding="UTF-8"?>
            <llsd><map>\
            <key>asset_type</key><string>\(esc(assetType))</string>\
            <key>inventory_type</key><string>\(esc(inventoryType))</string>\
            <key>folder_id</key><uuid>\(folderId.uuidString.lowercased())</uuid>\
            <key>name</key><string>\(esc(String(name.prefix(63))))</string>\
            <key>description</key><string>\(esc(String(description.prefix(127))))</string>\
            <key>everyone_mask</key><integer>0</integer>\
            <key>group_mask</key><integer>0</integer>\
            <key>next_owner_mask</key><integer>\(nextOwnerMask)</integer>\
            <key>expected_upload_cost</key><integer>\(expectedCost)</integer>\
            </map></llsd>
            """
    }

    private func refreshCapabilityState() {
        let nextState: MacUploadCapabilityState
        let nextLine: String
        if !isSessionAttached {
            nextState = .notConnected
            nextLine = "No session — asset upload is unavailable until login."
        } else if hasUploadCapability {
            let folderName = inventoryState.folders.values
                .first(where: { $0.typeDefault == MacUploadAssetKind.mesh.defaultFolderType })?.name
                ?? "Objects / Meshes"
            nextState = .gridReady(targetFolderName: folderName)
            nextLine = "Asset Upload — Grid Ready (\\(folderName))."
        } else {
            nextState = .regionLacksCapability
            nextLine = "Asset Upload — this region has no upload capability."
        }
        if capabilityState != nextState { capabilityState = nextState }
        if statusLine != nextLine { statusLine = nextLine }
    }
}
