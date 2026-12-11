import Foundation

// MARK: - Radar wire codecs (mirror cycle 184, Android c1c850b5)
//
// The macOS translation of the Android Radar parity chunk's wire
// codecs (`Messages.kt`, `Wire.kt`, `Models.kt`) — byte-exact
// field order and sizes, verified against the Lumiya heritage
// in the s474 audit (`s474-c1c850b5-audit.md` §2). Never
// re-invented, never an iOS copy.
//
// Encoding rules — Android `WireWriter` / `WireReader`
// (`core/net/Wire.kt`), verbatim:
// - Integers and floats are LITTLE-ENDIAN (u16/u32/s32/f32/u64
//   low byte first; f32 is the IEEE-754 bit pattern as s32).
// - UUIDs travel as 16 raw bytes, most significant first
//   (Swift `UUID.uuid` is already in that order).
// - `str1` is a 1-byte length (UTF-8 bytes INCLUDING the
//   trailing NUL, max 255) followed by the NUL-terminated
//   UTF-8 text; `str2` the same with a 2-byte length.
// - `agentData` is agent UUID followed by session UUID.
// - `vec3` is three little-endian f32s.
//
// Message IDs are the `0xFFFFxxxx` low-message numbers from
// `Wire.kt` (`low(n)` = `0xFFFF0000 | n`):
// - TerminateFriendship Low 300 → 0xFFFF012C
// - CreateInventoryItem Low 305 → 0xFFFF0131
// - UpdateCreateInventoryItem Low 267 → 0xFFFF010B (constant
//   only — NO decoder exists anywhere; F184-1)
// - GrantUserRights Low 320 → 0xFFFF0140
// - ChangeUserRights Low 321 → 0xFFFF0141
// - SetStartLocationRequest Low 324 → 0xFFFF0144
// - ImprovedInstantMessage dialog TELEPORT_REQUEST = 26 (0x1a)
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): none — this file is
// Foundation-only and vector-verified (cycle 184, R63).

/// Standard Second Life / OpenSimulator friend permission
/// bitmask — Android `FriendRights` (`Models.kt`).
enum MacFriendRights {
    static let online = 1
    static let map = 2
    static let modify = 4

    /// Clamp a rights mask to the three known bits — Android
    /// `grantFriendRights`: `mask and (ONLINE or MAP or MODIFY)`.
    static func clamped(_ mask: Int) -> Int {
        mask & (online | map | modify)
    }
}

/// Radar message IDs — Android `Msg` (`Wire.kt`).
enum MacRadarMessageId {
    static let terminateFriendship = 0xFFFF012C
    static let createInventoryItem = 0xFFFF0131
    static let updateCreateInventoryItem = 0xFFFF010B
    static let grantUserRights = 0xFFFF0140
    static let changeUserRights = 0xFFFF0141
    static let setStartLocationRequest = 0xFFFF0144
    /// `ImDialog.TELEPORT_REQUEST` — Android `Messages.kt`;
    /// Lumiya `SLChatEvent.IM_TELEPORT_REQUEST = 0x1a`.
    static let imDialogTeleportRequest = 26
}

/// Little-endian field writer — Android `WireWriter`
/// (`core/net/Wire.kt`), same method set, same order.
struct MacWireWriter {
    private(set) var bytes: [UInt8] = []

    mutating func u8(_ value: Int) {
        bytes.append(UInt8(value & 0xFF))
    }

    mutating func bool(_ value: Bool) {
        u8(value ? 1 : 0)
    }

    mutating func u16(_ value: Int) {
        bytes.append(UInt8(value & 0xFF))
        bytes.append(UInt8((value >> 8) & 0xFF))
    }

    mutating func u32(_ value: UInt32) {
        for shift in stride(from: 0, through: 24, by: 8) {
            bytes.append(UInt8((value >> shift) & 0xFF))
        }
    }

    mutating func s32(_ value: Int32) {
        u32(UInt32(bitPattern: value))
    }

    mutating func u64(_ value: UInt64) {
        for shift in stride(from: 0, through: 56, by: 8) {
            bytes.append(UInt8((value >> shift) & 0xFF))
        }
    }

    mutating func f32(_ value: Float) {
        u32(value.bitPattern)
    }

    /// UUIDs travel as 16 raw bytes, most significant first.
    mutating func uuid(_ value: UUID) {
        let t = value.uuid
        bytes.append(contentsOf: [t.0, t.1, t.2, t.3, t.4, t.5, t.6, t.7,
                                  t.8, t.9, t.10, t.11, t.12, t.13, t.14, t.15])
    }

    mutating func vec3(_ x: Float, _ y: Float, _ z: Float) {
        f32(x)
        f32(y)
        f32(z)
    }

    /// Variable field with a 1-byte length. Text is
    /// NUL-terminated, as the simulator expects. The length
    /// byte counts the UTF-8 bytes INCLUDING the NUL (max 255).
    /// The caller truncates names to 254 bytes first (Android
    /// takes 254 characters; for ASCII the two coincide).
    mutating func str1(_ value: String) {
        var text = Array(value.utf8)
        if text.count > 254 { text = Array(text.prefix(254)) }
        text.append(0)
        u8(text.count)
        bytes.append(contentsOf: text)
    }

    mutating func str2(_ value: String) {
        var text = Array(value.utf8)
        if text.count > 65534 { text = Array(text.prefix(65534)) }
        text.append(0)
        u16(text.count)
        bytes.append(contentsOf: text)
    }
}

/// Little-endian field reader — Android `WireReader`
/// (`core/net/Wire.kt`). Returns `nil` on truncated input
/// instead of throwing (the macOS translation of the
/// "Truncated message" guard).
struct MacWireReader {
    private let bytes: [UInt8]
    private var offset = 0

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    var remaining: Int { bytes.count - offset }

    private mutating func take(_ count: Int) -> [UInt8]? {
        guard remaining >= count else { return nil }
        let slice = Array(bytes[offset..<(offset + count)])
        offset += count
        return slice
    }

    mutating func u8() -> Int? {
        take(1).map { Int($0[0]) }
    }

    /// Signed byte — Android `WireReader.s8()` (PR #117A,
    /// cycle 461): asset/inv/folder types travel signed.
    mutating func s8() -> Int? {
        take(1).map { Int(Int8(bitPattern: $0[0])) }
    }

    mutating func bool() -> Bool? {
        u8().map { $0 != 0 }
    }

    mutating func u16() -> Int? {
        guard let b = take(2) else { return nil }
        return Int(b[0]) | (Int(b[1]) << 8)
    }

    mutating func u32() -> UInt32? {
        guard let b = take(4) else { return nil }
        var value: UInt32 = 0
        for (i, byte) in b.enumerated() {
            value |= UInt32(byte) << (i * 8)
        }
        return value
    }

    mutating func s32() -> Int32? {
        u32().map { Int32(bitPattern: $0) }
    }

    mutating func u64() -> UInt64? {
        guard let b = take(8) else { return nil }
        var value: UInt64 = 0
        for (i, byte) in b.enumerated() {
            value |= UInt64(byte) << (i * 8)
        }
        return value
    }

    mutating func f32() -> Float? {
        u32().map { Float(bitPattern: $0) }
    }

    mutating func uuid() -> UUID? {
        guard let b = take(16) else { return nil }
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                           b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    mutating func vec3() -> (x: Float, y: Float, z: Float)? {
        guard let x = f32(), let y = f32(), let z = f32() else { return nil }
        return (x, y, z)
    }

    mutating func str1() -> String? {
        guard let length = u8(), let b = take(length) else { return nil }
        // The text is NUL-terminated; drop the trailing NUL.
        let textBytes = b.last == 0 ? Array(b.dropLast()) : b
        return String(bytes: textBytes, encoding: .utf8)
    }

    mutating func str2() -> String? {
        guard let length = u16(), let b = take(length) else { return nil }
        let textBytes = b.last == 0 ? Array(b.dropLast()) : b
        return String(bytes: textBytes, encoding: .utf8)
    }
}

/// Radar message builders + decoders — Android `Messages`
/// (`core/net/Messages.kt`). Every builder returns the exact
/// body bytes (no packet header); every decoder consumes the
/// body and leaves `remaining == 0` on success.
enum MacRadarWire {

    /// Terminate a friendship (`TerminateFriendship`, Low 300):
    /// agentData + ExFriendID. The decoder reads AgentID,
    /// conditionally skips SessionID (present when 32+ bytes
    /// remain), then reads ExFriendID — Lumiya `AgentData` has
    /// AgentID + SessionID, `ExBlock` has OtherID.
    static func terminateFriendship(agentId: UUID, sessionId: UUID, exFriendId: UUID) -> [UInt8] {
        var w = MacWireWriter()
        w.uuid(agentId)
        w.uuid(sessionId)
        w.uuid(exFriendId)
        return w.bytes
    }

    static func parseTerminateFriendship(_ body: [UInt8]) -> (agentId: UUID, exFriendId: UUID)? {
        var r = MacWireReader(body)
        guard let agentId = r.uuid() else { return nil }
        if r.remaining >= 32 { _ = r.uuid() } // SessionID
        guard let exFriendId = r.uuid() else { return nil }
        return (agentId, exFriendId)
    }

    /// Grant or revoke online/map/modify rights for a friend
    /// (`GrantUserRights`, Low 320): agentData + u8(1) +
    /// friendId + s32(mask). Lumiya has NO AgentRelated block
    /// here — blocks are AgentData + Rights {AgentRelated,
    /// RelatedRights}; the `1` is the Rights block count.
    static func grantUserRights(agentId: UUID, sessionId: UUID, friendId: UUID, rightsMask: Int) -> [UInt8] {
        var w = MacWireWriter()
        w.uuid(agentId)
        w.uuid(sessionId)
        w.u8(1)
        w.uuid(friendId)
        w.s32(Int32(MacFriendRights.clamped(rightsMask)))
        return w.bytes
    }

    /// Change-user-rights echo (`ChangeUserRights`, Low 321):
    /// AgentID + u8 count + (uuid, s32) pairs. Lumiya
    /// `ChangeUserRights$AgentData` has AgentID ONLY (no
    /// SessionID). Decoder only — there is no sender in the
    /// chunk; grants go out as `GrantUserRights`.
    static func parseChangeUserRights(_ body: [UInt8]) -> (agentId: UUID, rights: [(UUID, Int)])? {
        var r = MacWireReader(body)
        guard let agentId = r.uuid(), let count = r.u8() else { return nil }
        var rights: [(UUID, Int)] = []
        for _ in 0..<count {
            guard let id = r.uuid(), let mask = r.s32() else { return nil }
            rights.append((id, Int(mask)))
        }
        return (agentId, rights)
    }

    /// Set the resident's Home start location
    /// (`SetStartLocationRequest`, Low 324): agentData +
    /// SimName (str1, 254 max) + LocationID u32 (default 1 =
    /// Home) + LocationPos vec3 + LocationLookAt vec3.
    static func setStartLocationRequest(
        agentId: UUID,
        sessionId: UUID,
        simName: String,
        position: (x: Float, y: Float, z: Float),
        lookAt: (x: Float, y: Float, z: Float) = (1, 0, 0),
        locationId: UInt32 = 1
    ) -> [UInt8] {
        var w = MacWireWriter()
        w.uuid(agentId)
        w.uuid(sessionId)
        w.str1(String(simName.prefix(254)))
        w.u32(locationId)
        w.vec3(position.x, position.y, position.z)
        w.vec3(lookAt.x, lookAt.y, lookAt.z)
        return w.bytes
    }

    /// Create an inventory item (`CreateInventoryItem`, Low 305)
    /// — e.g. Landmark (`assetType = 3, invType = 3`): field
    /// order CallbackID / FolderID / TransactionID /
    /// NextOwnerMask / Type / InvType / WearableType / Name /
    /// Description (Lumiya `InventoryBlock` fields confirm the
    /// set). Defaults are Android's: callback 0, next-owner
    /// mask 0x0008E000, wearable 0.
    static func createInventoryItem(
        agentId: UUID,
        sessionId: UUID,
        folderId: UUID,
        transactionId: UUID,
        callbackId: UInt32 = 0,
        nextOwnerMask: UInt32 = 0x0008E000,
        assetType: Int = 3,
        invType: Int = 3,
        wearableType: Int = 0,
        name: String,
        description: String = ""
    ) -> [UInt8] {
        var w = MacWireWriter()
        w.uuid(agentId)
        w.uuid(sessionId)
        w.u32(callbackId)
        w.uuid(folderId)
        w.uuid(transactionId)
        w.u32(nextOwnerMask)
        w.u8(assetType & 0xFF)
        w.u8(invType & 0xFF)
        w.u8(wearableType & 0xFF)
        w.str1(String(name.prefix(254)))
        w.str1(String(description.prefix(254)))
        return w.bytes
    }
}

/// Teleport-request offer rules — Android `ViewerSession.kt`
/// (`requestTeleport`, `acceptOffer`, `declineOffer`) +
/// `Models.kt` `PendingOffer.TeleportRequest`. An incoming
/// `ImprovedInstantMessage` with dialog 26 surfaces a
/// `TeleportRequest` offer (session id reused when non-zero,
/// else a fresh UUID; duplicates by id are ignored).
/// Accepting sends a lure (`offerTeleport`); refusing sends NO
/// packet — a refusal needs none — and just drops the offer.
enum MacTeleportRequestRule {
    /// A fresh session UUID per request — Android
    /// `requestTeleport` passes `UUID.randomUUID()` as the
    /// IM session id.
    static func freshSessionId() -> UUID { UUID() }

    /// Refusing a teleport request sends no wire packet.
    static let refusalSendsPacket = false
}
