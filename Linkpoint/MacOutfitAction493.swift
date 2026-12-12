import Foundation
import SwiftUI

// MARK: - Link-aware outfit actions, typed results (cycle 493)
//
// Android PR #149 (merge bc68a81b): link-aware (AT_LINK 24)
// and mesh (ASSET_MESH 49) outfit / wearable / attachment /
// rez actions unified across Inventory and Outfits &
// Appearance, backed by a typed OutfitActionResult session
// contract. Typed *Result methods return NotConnected
// instead of throwing from requireConnected(), and
// distinguish RLVa blocks from mandatory body parts,
// non-worn layers, unsupported items and general failures;
// the old Boolean methods stay as thin isSuccess delegates.
// InventoryActionLogic gains isWearable / isAttachableObject
// (mesh included), findWornWearable (link-target match),
// encodeAttachmentPoint (Add = ptId | 0x80, Replace = ptId)
// and formatOutfitActionResult. A shared attachment picker
// offers Add vs Replace (Add default); the BoM card renders
// removable layers as take-off controls and mandatory base
// body parts (SHAPE/SKIN/HAIR/EYES) as non-clickable badges;
// outfit folders offer Wear (Replace) and Add.
//
// macOS credit (already present, not duplicated):
// MacWearableType slots/labels/mandatory set, MacInventory
// resolveItem/linkTargetId/effectiveAssetType (incl. the
// invType 6/17 -> 6 and 22 -> 49 link fallbacks),
// MacInventoryAction447 link labels, MacOutfitBom447
// entries, wearOutfit plans (449), RLVa attach bit.
// Gap landed here: the typed result + formatter, the
// wearable/attachable split with mesh (447 helper fixed),
// findWornWearable, encodeAttachmentPoint with the 0x7F
// mask, picker/BoM/folder action models, gate precedence,
// and the docked OUTFITS panel gate state.
//
// macOS translation (mouse + keyboard, multi-window, menu
// bar — never an Android bottom-sheet copy): the picker is
// a window-attached sheet with a segmented Add/Replace
// control and a keyboard-navigable point list; BoM chips
// are buttons only when removable; folder actions are
// context-menu items. Base (U-67) exposes no typed
// wear/attach/rez verbs yet, so live actions render
// present-but-disabled with the NotConnected copy —
// never hidden, never faked.

/// Typed outfit-action outcome (Android `OutfitActionResult`).
enum MacOutfitActionResult493: Equatable {
    case success(itemCount: Int, detail: String?)
    case notConnected
    case blockedByRlva(reason: String?)
    case mandatoryBodyPart(wearableType: MacWearableType?)
    case unsupportedItem(assetType: Int?, detail: String?)
    case notWorn(detail: String?)
    case failed(reason: String)

    var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }

    /// Android defaults: Success(itemCount = 1, detail = nil).
    static func success(detail: String? = nil) -> MacOutfitActionResult493 {
        .success(itemCount: 1, detail: detail)
    }
}

enum MacOutfitAction493 {
    static let assetClothing = 5
    static let assetObject = 6
    static let assetBodyPart = 13
    static let assetLink = 24
    static let assetMesh = 49
    static let attachmentAddFlag = 0x80

    /// Clothing/body-part wearable via effective (link-aware) type.
    static func isWearable(state: MacInventoryState,
                           item: MacInventoryItem) -> Bool {
        let eff = state.effectiveAssetType(item)
        return eff == assetClothing || eff == assetBodyPart
    }

    /// Attachable object OR mesh via effective type (PR #149
    /// adds mesh 49; the 447 helper missed it).
    static func isAttachableObject(state: MacInventoryState,
                                   item: MacInventoryItem) -> Bool {
        let eff = state.effectiveAssetType(item)
        return eff == assetObject || eff == assetMesh
    }

    static func isWearableOrAttachable(state: MacInventoryState,
                                       item: MacInventoryItem) -> Bool {
        isWearable(state: state, item: item)
            || isAttachableObject(state: state, item: item)
    }

    /// Worn record matching the item or its AT_LINK target id.
    static func findWornWearable(state: MacInventoryState,
                                 item: MacInventoryItem,
                                 worn: [MacWornWearable]) -> MacWornWearable? {
        let targetId = state.linkTargetId(item)
        return worn.first { $0.itemId == targetId || $0.itemId == item.id }
    }

    /// Add sets 0x80, Replace clears it; the base point is
    /// masked to 0x7F first (Android verbatim), so an
    /// already-encoded point re-encodes idempotently.
    static func encodeAttachmentPoint(_ pointId: Int, add: Bool) -> Int {
        let base = pointId & 0x7F
        return add ? base | attachmentAddFlag : base
    }

    /// User-facing status copy (Android
    /// `formatOutfitActionResult`, verbatim). Blank detail /
    /// reason strings fall back; note Android uses
    /// isNotBlank, so whitespace-only also falls back.
    static func format(_ result: MacOutfitActionResult493,
                       successMessage: (Int, String?) -> String) -> String {
        func nonBlank(_ s: String?) -> String? {
            guard let s, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { return nil }
            return s
        }
        switch result {
        case .success(let count, let detail):
            return successMessage(count, detail)
        case .notConnected:
            return "Not connected to Second Life. Connect first to make outfit changes."
        case .blockedByRlva(let reason):
            return nonBlank(reason) ?? "Action is restricted by RLVa."
        case .mandatoryBodyPart(let type):
            return "Cannot remove required \(type?.label ?? "body part") without a replacement."
        case .unsupportedItem(_, let detail):
            return nonBlank(detail)
                ?? "This item type cannot be worn, attached, or rezzed."
        case .notWorn(let detail):
            return nonBlank(detail) ?? "Item is not currently worn."
        case .failed(let reason):
            return nonBlank(reason) ?? "Outfit action failed."
        }
    }

    /// Convenience: success shows its detail when present.
    static func format(_ result: MacOutfitActionResult493) -> String {
        format(result) { _, detail in detail ?? "Done." }
    }

    // MARK: Gate precedence (typed *Result methods)

    /// Wear/attach/rez gate: NotConnected first (never
    /// throws), then unsupported type, then RLVa.
    static func wearGate(connected: Bool, rlvaReason: String?,
                         state: MacInventoryState,
                         item: MacInventoryItem) -> MacOutfitActionResult493? {
        if !connected { return .notConnected }
        if !isWearableOrAttachable(state: state, item: item) {
            return .unsupportedItem(assetType: state.effectiveAssetType(item),
                                    detail: nil)
        }
        if let rlvaReason { return .blockedByRlva(reason: rlvaReason) }
        return nil
    }

    /// Take-off gate: NotConnected, then mandatory body part
    /// (before RLVa — Android takeOffWearableResult order),
    /// then RLVa, then NotWorn.
    static func takeOffGate(connected: Bool, rlvaReason: String?,
                            slot: MacWearableType?,
                            isWorn: Bool) -> MacOutfitActionResult493? {
        if !connected { return .notConnected }
        if let slot, slot.isMandatoryBodyPart {
            return .mandatoryBodyPart(wearableType: slot)
        }
        if let rlvaReason { return .blockedByRlva(reason: rlvaReason) }
        if !isWorn {
            return .notWorn(detail: slot.map { "\($0.label) is not currently worn." })
        }
        return nil
    }

    /// Folder wear: Wear (Replace) vs Add (Android
    /// wearOutfitFolderResult(folderId, replace:)).
    enum FolderWearMode: String, CaseIterable {
        case replace = "Wear (Replace)"
        case add = "Add"
        var replaceFlag: Bool { self == .replace }
    }

    static let folderEmptyFailure = "Outfit folder is empty"
    static let folderSyncFailure =
        "Syncing current wearables from server; try again in a moment"

    static func appliedOutfitDetail(folderName: String) -> String {
        "Applied outfit \"\(folderName)\""
    }
    static func wearingDetail(name: String, slot: MacWearableType) -> String {
        "Wearing \(name) (\(slot.label))"
    }
    static func loadingLinkedDetail(name: String) -> String {
        "Loading linked item \"\(name)\"..."
    }
    static func rezzedDetail(name: String) -> String {
        "Rezzed \(name) in front of avatar"
    }
    static func rezUnloadedLinkFailure(name: String) -> String {
        "Open the original item's folder first before rezzing \"\(name)\"."
    }

    // MARK: Attachment picker model

    /// Shared picker: Add is the default mode; the helper
    /// line swaps with the mode (Android verbatim).
    struct AttachmentPicker: Equatable {
        var itemName: String
        var addMode: Bool = true
        var title: String { "Attach \(itemName)" }
        var helperText: String {
            addMode
                ? "Adds alongside existing attachments on the chosen point."
                : "Replaces existing attachments on the chosen point."
        }
        func encoded(pointId: Int) -> Int {
            MacOutfitAction493.encodeAttachmentPoint(pointId, add: addMode)
        }
    }

    // MARK: BoM card chip classification

    /// Removable layers are take-off controls; mandatory
    /// base body parts are non-clickable status badges.
    enum BomChipKind: Equatable {
        case removable(slot: MacWearableType)
        case mandatoryBadge(slot: MacWearableType)
        case statusOnly
    }

    static func bomChipKind(slot: MacWearableType?) -> BomChipKind {
        guard let slot else { return .statusOnly }
        return slot.isMandatoryBodyPart
            ? .mandatoryBadge(slot: slot)
            : .removable(slot: slot)
    }
}

/// Docked OUTFITS panel gate state: picker mode + folder
/// actions + BoM rule render live; execution is disabled
/// until base typed verbs land (U-67), with the exact
/// NotConnected copy Android surfaces.
struct MacOutfitActionView493: View {
    @State private var addMode = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Outfits & Appearance")
                .font(.headline)
            Picker("Attachment mode", selection: $addMode) {
                Text("Add").tag(true)
                Text("Replace").tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text(MacOutfitAction493.AttachmentPicker(
                itemName: "", addMode: addMode).helperText)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Button(MacOutfitAction493.FolderWearMode.replace.rawValue) {}
                    .disabled(true)
                Button(MacOutfitAction493.FolderWearMode.add.rawValue) {}
                    .disabled(true)
            }
            Text("Mandatory body parts (Shape, Skin, Hair, Eyes) "
                 + "show as badges and cannot be removed without "
                 + "a replacement; other layers can be taken off.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(MacOutfitAction493.format(.notConnected))
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
