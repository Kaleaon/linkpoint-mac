import Foundation
import simd

// MARK: - Live material editor state model (design §6, Phase 4 shell;
// mirror cycle 60; Android trunk session 263/264, remote main
// `80e6d7ed`, local `4fe3e38`)
//
// A framework-free Swift mirror of the trunk's live material
// editor state model (`core/.../scene/MaterialEditor.kt`, 263
// lines, landed remote main `80e6d7ed`; `ViewerSession.
// commitFaceMaterialEdit`, `ViewerSession.kt:974`), translated
// into macOS parameters. Authority is design §6 and the pinned
// official viewer (cf58687 — `indra/newview/llmaterialeditor.cpp`,
// `llpanelface.cpp`, `indra/llprimitive/llgltfmaterial.{h,cpp}`,
// `indra/llcommon/indra_constants.cpp`); the trunk is the
// reference shape, the viewer pins govern.
//
// The viewer's shape (spec-capture session 263, pinned cf58687):
// - The editor is the separate single-instance
//   `live_material_editor` floater (`LLMaterialEditor`), NOT a
//   Build-floater tab (LLFloaterTools has five tabs
//   General/Object/Features/Texture/Content; Material/Media are
//   modes inside the Texture tab).
// - It displays the face's MERGED render material (override ?:
//   base asset, `LLTextureEntry::getGLTFRenderMaterial`) and
//   edits it live: every control commit applies immediately
//   (`applyToSelection` → `queueModify` → `flushUpdates`,
//   llmaterialeditor.cpp:3354-3406/:3330/:3380) — no Apply/OK in
//   live mode.
// - A face with no material (null id) or the blank-material
//   sentinel shows blank defaults with every control DISABLED
//   (`setFromSelection` :3477, `setEnableEditing(false)`
//   :3496-3504). A face with a base material but no override IS
//   editable; the first edit seeds a fresh default override.
// - The outbound payload is a FULL merged override document per
//   face (asJSON), but the merge is dirty-flag driven: only
//   dirty-flagged fields change, the rest keep their previous
//   override values.
// - Transforms are never edited by the editor
//   (`getGLTFMaterial` :3411 excludes them); they are carried
//   through the merged document untouched.
//
// This file is the editor's *state model* only: it resolves what
// the editor shows for one face, tracks which fields the user
// changed, and builds the merged override document the session
// adapter commits. It has no UI and no selection of its own —
// the floater window (`MaterialEditorView.swift`) and the
// selection model are separate pieces; object selection /
// picking is a prerequisite chunk that does not exist yet, so
// the editor takes objectId+side as input (see the view model).
// The live commit verb lives in
// `MaterialEditorSessionAdapter.swift`.
//
// Recorded deviation (design §6, carried from the trunk):
// the trunk emits the full merged display document, so an edit
// freezes the displayed base values for untouched fields into
// the override; whether the viewer's asJSON omits
// non-overridden fields was NOT pinned by the spec-capture, so
// a presence-aware serializer is a queued follow-up, not
// guessed here.
//
// FIRST XCODE BUILD pins (world-view / session-cycle chunk,
// not this one):
// - `MacGltfMaterial` has no `toBase()` conversion yet: base
//   has NO material-editor half (no `commitFaceMaterialEdit`,
//   no `GltfMaterial` export in linkpoint-base remote
//   `f251ca87` — verified by grep this cycle). The adapter
//   therefore commits through `MacMaterialEditTransport`,
//   whose base-backed implementation is the session cycle's
//   work once base lands the verb (base follow-up 1 in
//   `docs/MATERIAL-EDITOR-MACOS.md`). Never fake the base
//   half in Swift.
// - The `MacAlphaMode` reuse: the trunk's `AlphaMode`
//   (`GltfMaterial.kt:38`) is already mirrored as
//   `MacAlphaMode` in `LitMaterial.swift` — this file uses
//   it, it does not redeclare it.

// MARK: - Texture slots

/// Texture slots, in `LLGLTFMaterial::TextureInfo` order
/// (occlusion shares the metallic-roughness slot) — a Swift
/// mirror of the core's `TextureSlot` (`GltfMaterial.kt:41`).
/// The order matters: the trunk's `MaterialOverride.textures`
/// list is indexed by this order (`GltfMaterial.kt:237-263`,
/// `MaterialOverride.parse` + `ResolvedPbr.resolve`).
enum MacTextureSlot: Int, CaseIterable {
    case baseColor = 0
    case normal = 1
    case metallicRoughness = 2
    case emissive = 3
}

// MARK: - The parsed PBR material (asset shape)

/// A parsed PBR material asset (LLGLTFMaterial) — a Swift
/// mirror of the core's `GltfMaterial` (`GltfMaterial.kt:56`).
/// Factors default to the pinned sDefault values (session
/// 182): metallic/roughness 1.0, base colour (1,1,1,1),
/// emissive (0,0,0), alpha cutoff 0.5, OPAQUE, single-sided.
/// A nil texture id means the slot has no texture (the
/// official viewer leaves it the null UUID).
///
/// Swift shape note: the trunk carries colours as
/// `FloatArray`; this mirror carries them as `[Float]` of
/// fixed length (4 for base colour, 3 for emissive) — the
/// same values, the same order, value semantics either way.
/// `transforms` is keyed by slot; a slot absent from the map
/// is the identity transform (`MacUVTransform.identity`,
/// `LitMaterial.swift`).
struct MacGltfMaterial: Equatable {
    var baseColor: [Float] = [1, 1, 1, 1]
    var metallicFactor: Float = 1
    var roughnessFactor: Float = 1
    var emissive: [Float] = [0, 0, 0]
    var alphaMode: MacAlphaMode = .opaque
    var alphaCutoff: Float = 0.5
    var doubleSided: Bool = false
    var textures: [MacTextureSlot: UUID] = [:]
    var transforms: [MacTextureSlot: MacUVTransform] = [:]

    /// The sDefault material — what a face with no material
    /// shows (all defaults, no textures).
    static let `default` = MacGltfMaterial()
}

// MARK: - One per-face override

/// One per-face override, as carried in the `od` array of a
/// 0x4175 payload (`LLGLTFMaterial::applyOverrideLLSD`,
/// pinned cf58687) — a Swift mirror of the core's
/// `MaterialOverride` (`GltfMaterial.kt:237`). Every field is
/// optional: absent means "this override does not touch the
/// field" — the trunk tracks presence, so it does not need
/// the official viewer's epsilon-nudge hack for
/// default-valued overrides. `textures` is indexed by
/// `MacTextureSlot` order (see above); nil entries are
/// untouched.
struct MacMaterialOverride: Equatable {
    var baseColor: [Float]? = nil
    var emissive: [Float]? = nil
    var metallicFactor: Float? = nil
    var roughnessFactor: Float? = nil
    var alphaMode: MacAlphaMode? = nil
    var alphaCutoff: Float? = nil
    var doubleSided: Bool? = nil
    var textures: [UUID?] = []
    var transforms: [MacTextureSlot: MacUVTransform] = [:]
}

// MARK: - The resolved PBR values for one face

/// The effective PBR values for one face after asset +
/// override resolution: per field, override → base asset →
/// sDefault. Factors clamp to [0,1] (setFromModel clamps;
/// applyOverrideLLSD does not, so resolve clamps) — a Swift
/// mirror of the core's `ResolvedPbr` (`GltfMaterial.kt:400`).
struct MacResolvedPbr: Equatable {
    var baseColor: [Float]
    var metallic: Float
    var roughness: Float
    var emissive: [Float]
    var alphaMode: MacAlphaMode
    var alphaCutoff: Float
    var doubleSided: Bool
    var textures: [MacTextureSlot: UUID]
    var transforms: [MacTextureSlot: MacUVTransform]
}

/// Resolve the effective PBR values for one face — a Swift
/// mirror of `ResolvedPbr.resolve` (`GltfMaterial.kt:406`).
/// Textures start from the base asset, then the override's
/// texture list replaces slots by index; transforms start
/// from the base, then the override's replace by slot.
func macResolvePbr(base: MacGltfMaterial?, override: MacMaterialOverride?) -> MacResolvedPbr {
    var textures = base?.textures ?? [:]
    if let overrideTextures = override?.textures {
        for (index, id) in overrideTextures.enumerated() {
            guard let slot = MacTextureSlot(rawValue: index), let id else { continue }
            textures[slot] = id
        }
    }
    var transforms = base?.transforms ?? [:]
    if let overrideTransforms = override?.transforms {
        for (slot, transform) in overrideTransforms {
            transforms[slot] = transform
        }
    }
    return MacResolvedPbr(
        baseColor: override?.baseColor ?? base?.baseColor ?? [1, 1, 1, 1],
        metallic: macClamp01(override?.metallicFactor ?? base?.metallicFactor ?? 1),
        roughness: macClamp01(override?.roughnessFactor ?? base?.roughnessFactor ?? 1),
        emissive: override?.emissive ?? base?.emissive ?? [0, 0, 0],
        alphaMode: override?.alphaMode ?? base?.alphaMode ?? .opaque,
        alphaCutoff: macClamp01(override?.alphaCutoff ?? base?.alphaCutoff ?? 0.5),
        doubleSided: override?.doubleSided ?? base?.doubleSided ?? false,
        textures: textures,
        transforms: transforms)
}

private func macClamp01(_ value: Float) -> Float {
    min(max(value, 0), 1)
}

// MARK: - The blank-material sentinel

/// The blank-material sentinel asset id (viewer
/// `BLANK_MATERIAL_ASSET_ID`, indra_constants.cpp:92) — a
/// Swift mirror of the core's `BLANK_MATERIAL_ASSET_ID`
/// (`MaterialEditor.kt:35`).
let macBlankMaterialAssetId = UUID(uuidString: "968cbad0-4dad-d64e-71b5-72bf13ad051a")!

/// The null UUID — the face's render-material id when the
/// face has no material at all (the 0x80 block's null id).
let macNilMaterialAssetId = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

// MARK: - Face state + dirty fields + edits

/// Which material state a face is in, from the editor's point
/// of view (viewer Q4) — a Swift mirror of the core's
/// `MaterialFaceState` (`MaterialEditor.kt:38`).
enum MacMaterialFaceState {
    /// No material at all — the face's render-material id is
    /// null.
    case noMaterial
    /// The blank-material sentinel id — defaults shown,
    /// editing disabled.
    case blank
    /// A base material asset, no override yet — editable.
    case baseOnly
    /// A base material asset plus a per-face override —
    /// editable.
    case override
}

/// One editable field of the live material editor — mirrors
/// the viewer's D_* dirty bits (llmaterialeditor.cpp,
/// `LLRenderMaterialOverrideFunctor::apply`). Transparency
/// shares the BASE_COLOR bit: it is baseColorFactor[3], not
/// a separate field (the viewer has no D_TRANSPARENCY bit) —
/// a Swift mirror of the core's `EditorField`
/// (`MaterialEditor.kt:48`).
enum MacEditorField: CaseIterable {
    case baseColor
    case baseColorTexture
    case metallicFactor
    case roughnessFactor
    case metallicRoughnessTexture
    case emissiveColor
    case emissiveTexture
    case normalTexture
    case doubleSided
    case alphaMode
    case alphaCutoff
}

/// One user edit to the live material editor — a single field
/// plus its new value. A Swift mirror of the core's
/// `MaterialEdit` sealed interface (`MaterialEditor.kt:55`);
/// Swift enums with associated values are the same shape.
/// `field` is the dirty bit the edit sets.
enum MacMaterialEdit {
    /// Base colour RGB; the alpha channel is untouched (see
    /// the Transparency case).
    case baseColor(rgb: [Float])
    /// Transparency spinner, 0..100 (viewer: alpha =
    /// 1 − transparency/100). Shares the BASE_COLOR bit.
    case transparency(percent: Float)
    /// Base-colour texture; nil clears the slot.
    case baseColorTexture(id: UUID?)
    case metallicFactor(value: Float)
    case roughnessFactor(value: Float)
    /// Metallic/roughness texture; nil clears the slot
    /// (occlusion shares it).
    case metallicRoughnessTexture(id: UUID?)
    /// Emissive colour RGB.
    case emissiveColor(rgb: [Float])
    /// Emissive texture; nil clears the slot.
    case emissiveTexture(id: UUID?)
    /// Normal texture; nil clears the slot.
    case normalTexture(id: UUID?)
    case doubleSided(value: Bool)
    case alphaMode(mode: MacAlphaMode)
    case alphaCutoff(value: Float)

    var field: MacEditorField {
        switch self {
        case .baseColor: return .baseColor
        case .transparency: return .baseColor
        case .baseColorTexture: return .baseColorTexture
        case .metallicFactor: return .metallicFactor
        case .roughnessFactor: return .roughnessFactor
        case .metallicRoughnessTexture: return .metallicRoughnessTexture
        case .emissiveColor: return .emissiveColor
        case .emissiveTexture: return .emissiveTexture
        case .normalTexture: return .normalTexture
        case .doubleSided: return .doubleSided
        case .alphaMode: return .alphaMode
        case .alphaCutoff: return .alphaCutoff
        }
    }
}

// MARK: - The editor's state for one face

/// The editor's state for one face: the merged display
/// material, whether the controls are enabled, which fields
/// the user has changed since the state was resolved, and the
/// face's material identity. `material` is the merged render
/// material (override ?: base, sDefault values when the face
/// has no material); `dirty` is empty until the user edits a
/// field — a Swift mirror of the core's `MaterialEditorState`
/// (`MaterialEditor.kt:102`).
struct MacMaterialEditorState: Equatable {
    var faceState: MacMaterialFaceState
    var material: MacGltfMaterial
    var baseMaterialId: UUID?
    var hasOverride: Bool
    var dirty: Set<MacEditorField> = []

    /// The viewer's setEnableEditing rule: only a face with a
    /// real base material is editable.
    var editable: Bool {
        faceState == .baseOnly || faceState == .override
    }

    /// The viewer's mUnsavedChanges gate: nothing to send
    /// until a field changed.
    var hasUnsavedChanges: Bool { !dirty.isEmpty }

    /// Transparency spinner value 0..100, derived from
    /// baseColorFactor[3].
    var transparency: Float {
        macTransparencyFromAlpha(material.baseColor.count > 3 ? material.baseColor[3] : 1)
    }
}

/// Viewer transparency rule (llmaterialeditor.cpp): alpha =
/// 1 − transparency/100 — a Swift mirror of
/// `alphaFromTransparency` (`MaterialEditor.kt:129`).
func macAlphaFromTransparency(_ percent: Float) -> Float {
    let clamped = min(max(percent, 0), 100)
    return min(max(1 - clamped / 100, 0), 1)
}

/// Inverse of `macAlphaFromTransparency`: the spinner value
/// for an alpha channel — a Swift mirror of
/// `transparencyFromAlpha` (`MaterialEditor.kt:133`).
func macTransparencyFromAlpha(_ alpha: Float) -> Float {
    (1 - min(max(alpha, 0), 1)) * 100
}

// MARK: - Resolve / apply / build

/// The resolved PBR values for one face as a
/// `MacGltfMaterial` (the editor's display document) — a
/// Swift mirror of `ResolvedPbr.toGltfMaterial`
/// (`MaterialEditor.kt:137`).
func macResolvedPbrToGltfMaterial(_ pbr: MacResolvedPbr) -> MacGltfMaterial {
    MacGltfMaterial(
        baseColor: pbr.baseColor,
        metallicFactor: pbr.metallic,
        roughnessFactor: pbr.roughness,
        emissive: pbr.emissive,
        alphaMode: pbr.alphaMode,
        alphaCutoff: pbr.alphaCutoff,
        doubleSided: pbr.doubleSided,
        textures: pbr.textures,
        transforms: pbr.transforms)
}

/// Resolve what the live editor shows for one face (viewer
/// `setFromSelection`, llmaterialeditor.cpp:3477): the merged
/// render material, or the blank defaults with editing
/// disabled when the face has no material or the blank
/// sentinel. `materialId` is the face's render-material id
/// from the 0x80 block (null UUID = no material); `base` is
/// the fetched base asset (nil when it has not arrived yet —
/// the editor shows defaults until the fetch lands, then the
/// shell re-resolves); `override` is the face's per-face
/// override from the 0x4175 path (nil = none) — a Swift
/// mirror of `resolveEditorState` (`MaterialEditor.kt:153`).
func macResolveEditorState(
    base: MacGltfMaterial?,
    override: MacMaterialOverride?,
    materialId: UUID?
) -> MacMaterialEditorState {
    if materialId == nil || materialId == macNilMaterialAssetId {
        return MacMaterialEditorState(
            faceState: .noMaterial, material: .default, baseMaterialId: nil, hasOverride: false)
    }
    if materialId == macBlankMaterialAssetId {
        return MacMaterialEditorState(
            faceState: .blank, material: .default, baseMaterialId: materialId, hasOverride: false)
    }
    let merged = macResolvedPbrToGltfMaterial(macResolvePbr(base: base, override: override))
    return MacMaterialEditorState(
        faceState: override != nil ? .override : .baseOnly,
        material: merged,
        baseMaterialId: materialId,
        hasOverride: override != nil)
}

private func macClampedRGB(_ rgb: [Float], fallback: Float) -> [Float] {
    (0..<3).map { index in
        let value = index < rgb.count ? rgb[index] : fallback
        return min(max(value, 0), 1)
    }
}

private func macSetTexture(
    _ textures: [MacTextureSlot: UUID],
    slot: MacTextureSlot,
    id: UUID?
) -> [MacTextureSlot: UUID] {
    var next = textures
    if let id {
        next[slot] = id
    } else {
        next.removeValue(forKey: slot)
    }
    return next
}

/// Apply one user edit to the editor state (the viewer's
/// per-control commit, before the live apply): the field
/// changes in the display material and its dirty bit is set.
/// Returns the state unchanged when it is not editable —
/// the controls are disabled, so no edit can land. Factors,
/// alpha and transparency are clamped to their ranges; a nil
/// texture id clears the slot. Transforms are never touched
/// (the editor does not edit them) — a Swift mirror of
/// `applyEdit` (`MaterialEditor.kt:177`).
func macApplyEdit(_ state: MacMaterialEditorState, _ edit: MacMaterialEdit) -> MacMaterialEditorState {
    guard state.editable else { return state }
    var material = state.material
    switch edit {
    case .baseColor(let rgb):
        let clamped = macClampedRGB(rgb, fallback: 1)
        var baseColor = material.baseColor
        while baseColor.count < 4 { baseColor.append(1) }
        baseColor[0] = clamped[0]
        baseColor[1] = clamped[1]
        baseColor[2] = clamped[2]
        material.baseColor = baseColor
    case .transparency(let percent):
        var baseColor = material.baseColor
        while baseColor.count < 4 { baseColor.append(1) }
        baseColor[3] = macAlphaFromTransparency(percent)
        material.baseColor = baseColor
    case .baseColorTexture(let id):
        material.textures = macSetTexture(material.textures, slot: .baseColor, id: id)
    case .metallicFactor(let value):
        material.metallicFactor = macClamp01(value)
    case .roughnessFactor(let value):
        material.roughnessFactor = macClamp01(value)
    case .metallicRoughnessTexture(let id):
        material.textures = macSetTexture(material.textures, slot: .metallicRoughness, id: id)
    case .emissiveColor(let rgb):
        material.emissive = macClampedRGB(rgb, fallback: 0)
    case .emissiveTexture(let id):
        material.textures = macSetTexture(material.textures, slot: .emissive, id: id)
    case .normalTexture(let id):
        material.textures = macSetTexture(material.textures, slot: .normal, id: id)
    case .doubleSided(let value):
        material.doubleSided = value
    case .alphaMode(let mode):
        material.alphaMode = mode
    case .alphaCutoff(let value):
        material.alphaCutoff = macClamp01(value)
    }
    var next = state
    next.material = material
    next.dirty.insert(edit.field)
    return next
}

/// Build the override document to queue (the viewer's merged
/// override, `LLRenderMaterialOverrideFunctor::apply` +
/// asJSON): the full merged display material, with the user's
/// dirty-flagged edits applied and the untouched fields at
/// their previous override/base values, transforms carried
/// through from the resolved material. Returns nil when the
/// state is not editable or nothing changed — the viewer's
/// `mUnsavedChanges != 0` gate (`applyToSelection` returns
/// without queueing) — so a clean state never sends — a Swift
/// mirror of `buildOverrideDocument` (`MaterialEditor.kt:235`).
func macBuildOverrideDocument(_ state: MacMaterialEditorState) -> MacGltfMaterial? {
    guard state.editable, state.hasUnsavedChanges else { return nil }
    return state.material
}
