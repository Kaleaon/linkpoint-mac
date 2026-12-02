import Foundation

// MARK: - Per-face media (MoaP) — the ObjectMedia capability (design §6,
// Phase 5 shell; mirror cycle 63; Android trunk sessions 265/266, remote
// main `c36b5ac6`, local `a7c818b`)
//
// A pure-Swift mirror of the trunk's `core/scene/ObjectMedia.kt` — the
// same types, the same parse rules, the same id-stability rule, in
// Swift. There is NO ObjectMedia UDP message at the pinned viewer
// commit (`cf58687`): ObjectMedia is an HTTP capability
// (`LLObjectMediaDataClient`, `indra/newview/llmediadataclient.cpp:
// 64–66`). The simulator announces a new media version in the
// ObjectUpdate `MediaURL` field — the string
// `x-mv:<10-digit version>/<update uuid>` — and the viewer pulls the
// cap, sending `{object_id, media_version}` and receiving
// `{object_media_data: [LLMediaEntry, ...], media_version}`. One
// entry per face, in texture-index order; a null entry means that
// face has no media.
//
// A `MacMediaEntry` mirrors `LLMediaEntry`
// (`llmediaentry.cpp:36-54` keys). There is NO MediaType field on it
// (that exists only in parcel media), and the media texture id is
// NOT server-supplied: `LLMediaEntry::getMediaID` lazily generates a
// viewer-local random UUID, used as the key for the media texture
// the plugin writes frames into. The shell generates that id once
// per (object, face) and keeps it stable across re-fetches
// (`mediaTextureIdsFor`).
//
// This file is pure: it neither draws nor talks to the network. The
// session half — the version table, the pending cache, the batch
// selection, the cap fetch — lives in
// `ObjectMediaSessionAdapter.swift`. Playback (video frame updates
// into the texture, the impl state machine, the controls) is
// mirrored in `MediaPlayback.swift` +
// `MediaPlaybackSessionAdapter.swift` (mirror cycle 67) — the
// producer adapter feeds it entries through `onEntriesApplied`.
//
// FIRST XCODE BUILD / BASE FOLLOW-UP — what this file does NOT do:
// the decode half is base-side. Base `SimObject` (linkpoint-base
// remote `f251ca87`) HAS `mediaTextureIds: List<Uuid>` (the s195
// seam) but NO `mediaVersion` field, and base `ObjectDecoder.kt:149`
// SKIPS the compressed MediaURL cstring (`if (flags and 0x200 !=
// 0L) c.cstring()`) instead of capturing it — so the shell cannot
// observe a version string from the base scene yet. The adapter
// therefore takes the version string from `noteFullUpdate` (called
// by the session cycle once base decodes + exports it — base
// follow-up 1, recorded in `docs/OBJECT-MEDIA-MACOS.md`). Never
// re-implement the ObjectDecoder in Swift: shared behaviour travels
// via linkpoint-base, always.
//
// macOS parameters (translation, never an iOS copy): none of this
// file is UI. The ids are `UUID` values (the trunk's
// `java.util.UUID`); the parse functions take the LLSD map as
// `[String: Any?]` because the base LLSD parser surfaces numbers
// as `NSNumber` and strings as `NSString` through the framework
// header — the coercions below match the trunk's `bool` / `int` /
// `str` exactly, including `NSNumber` (Kotlin `Number`) and the
// `"1"` / `"true"` string forms.

/// One face's media entry — the trunk's `MediaEntry`
/// (`ObjectMedia.kt:25-45`), the same 15 fields in the same order,
/// with the same defaults. `homeUrl` is the URL the script/UI set
/// (the media's home page); `currentUrl` is the URL the media has
/// navigated to. There is deliberately no media-type field.
struct MacMediaEntry: Equatable {
    /// The URL the script/UI set (the media's home page).
    var homeUrl: String = ""
    /// The URL the media has navigated to.
    var currentUrl: String = ""
    var autoLoop: Bool = false
    var autoPlay: Bool = false
    var autoScale: Bool = false
    var autoZoom: Bool = false
    /// LLMediaEntry controls: 0 STANDARD, 1 MINI.
    var controls: Int = 0
    var widthPx: Int = 0
    var heightPx: Int = 0
    var altImageEnable: Bool = false
    var firstClickInteract: Bool = false
    var whitelistEnable: Bool = false
    var whitelist: [String] = []
    /// Interact/control permissions as a PERM_* bitmask
    /// (`llmediaentry.h:326–336`). Default PERM_ALL (0x07): the
    /// viewer's `LLMediaEntry` ctor sets mPermsInteract /
    /// mPermsControl to PERM_ALL — a fresh entry allows everyone
    /// until the sim says otherwise (the trunk's s267 change,
    /// `ObjectMedia.kt` — the cycle-63 mirror defaulted these to
    /// 0, which the trunk corrected when playback landed).
    var permsInteract: Int = MacMediaPlayback.permAll
    var permsControl: Int = MacMediaPlayback.permAll
}

/// A parsed media-version string: the `x-mv:` version plus the
/// update id (the trunk's `MediaVersion`, `ObjectMedia.kt:47`).
struct MacMediaVersion: Equatable {
    var version: Int64
    var updateId: UUID
}

/// The pure ObjectMedia surface (the trunk's `object ObjectMedia`,
/// `ObjectMedia.kt:49-134`): version parsing, the strictly-newer
/// rule, entry/response parsing, the per-face media texture ids,
/// and the cap request payload. Every function is a transliteration
/// of the trunk function of the same name — the vectors script
/// (`cycle63-macos-objectmedia-vectors.py`, T2) runs the trunk's
/// `ObjectMediaTest` 13/13 against these semantics in Python.
enum MacObjectMedia {
    /// The `x-mv:` prefix of every media-version string.
    static let versionPrefix = "x-mv:"

    /// The null media texture id — a face with no media
    /// (`UUID(0, 0)` in the trunk).
    static let nullId = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    /// Parse `x-mv:<10-digit version>/<update uuid>`; garbage or
    /// empty is nil (the trunk's `parseMediaVersion`,
    /// `ObjectMedia.kt:54-67`). The digit count is NOT enforced —
    /// the trunk takes whatever precedes the slash and lets the
    /// integer parse decide, and so does this.
    static func parseMediaVersion(_ raw: String?) -> MacMediaVersion? {
        guard let raw, !raw.isEmpty, raw.hasPrefix(versionPrefix) else { return nil }
        let rest = String(raw.dropFirst(versionPrefix.count))
        guard let slash = rest.firstIndex(of: "/"), slash != rest.startIndex else { return nil }
        guard let version = Int64(rest[..<slash]) else { return nil }
        guard let updateId = UUID(uuidString: String(rest[rest.index(after: slash)...])) else { return nil }
        return MacMediaVersion(version: version, updateId: updateId)
    }

    /// The viewer's application rule (`LLVOVolume::
    /// updateObjectMediaData`): apply a fetched version only when
    /// it is strictly newer than the last one fetched. An equal
    /// version is a re-delivery, not an update (the trunk's
    /// `isNewerVersion`, `ObjectMedia.kt:69-71`). Only the version
    /// number is compared — never the update id.
    static func isNewerVersion(fetched: MacMediaVersion?, lastFetched: MacMediaVersion?) -> Bool {
        guard let fetched else { return false }
        guard let lastFetched else { return true }
        return fetched.version > lastFetched.version
    }

    /// The trunk's `bool` coercion (`ObjectMedia.kt:72-77`):
    /// a real Bool as-is, a number as non-zero, the strings
    /// `"1"` / `"true"` (any case) as true, anything else false.
    /// `NSNumber` is the `Number` case — LLSD integers arrive as
    /// `NSNumber` through the framework header.
    static func boolValue(_ value: Any?) -> Bool {
        switch value {
        case let b as Bool: return b
        case let n as NSNumber: return n.intValue != 0
        case let s as String: return s == "1" || s.lowercased() == "true"
        default: return false
        }
    }

    /// The trunk's `int` coercion (`ObjectMedia.kt:79-83`): a
    /// number as-is, a string parsed as an integer (0 when it is
    /// not one), anything else 0. One documented edge: a Swift
    /// `Bool` bridges to `NSNumber` here (1 / 0), where the
    /// trunk's `int` returns 0 for a Boolean — no real LLSD map
    /// ever sends a boolean for an integer field, and no trunk
    /// vector covers it.
    static func intValue(_ value: Any?) -> Int {
        switch value {
        case let n as NSNumber: return n.intValue
        case let s as String: return Int(s) ?? 0
        default: return 0
        }
    }

    /// An int field, defaulting to `default` when the key is
    /// absent (the viewer's ctor default, not 0 — the trunk's
    /// `intOr`, `ObjectMedia.kt`, s267). Used for the perms
    /// fields, whose viewer default is PERM_ALL.
    static func intOr(_ value: Any?, default: Int) -> Int {
        // A Swift Bool bridges to NSNumber, so the Bool case must
        // come first: the trunk's `intOr` returns the default for
        // a Boolean (Kotlin `is Number` is false for Boolean),
        // where the trunk's plain `int` returns 0 for one (D63.6).
        if value is Bool { return `default` }
        switch value {
        case nil: return `default`
        case let n as NSNumber: return n.intValue
        case let s as String: return Int(s) ?? `default`
        default: return `default`
        }
    }

    /// The trunk's `str` coercion (`ObjectMedia.kt:85`): a string
    /// as-is, anything else the empty string.
    static func stringValue(_ value: Any?) -> String {
        (value as? String) ?? ""
    }

    /// Parse one LLMediaEntry map from the cap response (keys per
    /// `llmediaentry.cpp`, the trunk's `parseEntry`,
    /// `ObjectMedia.kt:88-109`). Missing keys are the viewer's
    /// defaults; an unknown key (including `media_type`) is
    /// ignored — there is no media-type field on a media entry.
    static func parseEntry(_ map: [String: Any?]) -> MacMediaEntry {
        MacMediaEntry(
            homeUrl: stringValue(map["home_url"] ?? nil),
            currentUrl: stringValue(map["current_url"] ?? nil),
            autoLoop: boolValue(map["auto_loop"] ?? nil),
            autoPlay: boolValue(map["auto_play"] ?? nil),
            autoScale: boolValue(map["auto_scale"] ?? nil),
            autoZoom: boolValue(map["auto_zoom"] ?? nil),
            controls: intValue(map["controls"] ?? nil),
            widthPx: intValue(map["width_pixels"] ?? nil),
            heightPx: intValue(map["height_pixels"] ?? nil),
            altImageEnable: boolValue(map["alt_image_enable"] ?? nil),
            firstClickInteract: boolValue(map["first_click_interact"] ?? nil),
            whitelistEnable: boolValue(map["whitelist_enable"] ?? nil),
            whitelist: ((map["whitelist"] ?? nil) as? [Any?])?.compactMap { $0 as? String } ?? [],
            permsInteract: intOr(map["perms_interact"] ?? nil, default: MacMediaPlayback.permAll),
            permsControl: intOr(map["perms_control"] ?? nil, default: MacMediaPlayback.permAll))
    }

    /// Parse the ObjectMedia cap response: the
    /// `object_media_data` array (one entry per face, null where
    /// the face has no media) plus `media_version`. An entry that
    /// is not a map is treated as no media for that face (the
    /// trunk's `parseResponse`, `ObjectMedia.kt:111-117`).
    static func parseResponse(_ root: [String: Any?]) -> (entries: [MacMediaEntry?], version: MacMediaVersion?) {
        let entries: [MacMediaEntry?] = ((root["object_media_data"] ?? nil) as? [Any?])?.map { item in
            (item as? [String: Any?]).map { parseEntry($0) }
        } ?? []
        return (entries, parseMediaVersion((root["media_version"] ?? nil) as? String))
    }

    /// Build the per-face media texture id list for a
    /// `SimObject`'s `mediaTextureIds`. A face with media keeps
    /// the id it already had (the viewer's lazily generated id,
    /// stable across re-fetches); a face gaining media for the
    /// first time gets a fresh random id; a face with no media
    /// gets the null id (the trunk's `mediaTextureIdsFor`,
    /// `ObjectMedia.kt:125-129`). The ids are viewer-local — no
    /// asset fetch ever runs for them.
    static func mediaTextureIdsFor(entries: [MacMediaEntry?], previous: [UUID]) -> [UUID] {
        entries.enumerated().map { index, entry in
            guard entry != nil else { return nullId }
            if index < previous.count, previous[index] != nullId {
                return previous[index]
            }
            return UUID()
        }
    }

    /// The RequestGet payload for the ObjectMedia cap:
    /// `{object_id, media_version}` (the trunk's
    /// `requestPayload`, `ObjectMedia.kt:132-133`). The values
    /// are the LLSD-native forms — the UUID as a UUID, the
    /// version as the raw `x-mv:` string — and the core's
    /// `Llsd.toXml` is the serialiser (the transport's job, in
    /// the adapter). Never hand-build LLSD XML here.
    static func requestPayload(objectId: UUID, version: String) -> [String: Any] {
        ["object_id": objectId, "media_version": version]
    }
}
