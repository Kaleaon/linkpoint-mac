// Linkpoint for macOS — Opus SDP munging (U-10, mirror cycle 69).
//
// The pure-Swift transliteration of the Android trunk's
// `core/voice/SdpMunger.kt` (Linkpoint-Android remote main af0f1b4a,
// sessions 270/271, Dec 2, 2026; ported from linkpoint-base U-10 at
// base main f251ca87). Opus 48 kHz stereo SDP munging for Second
// Life WebRTC voice.
//
// The region voice server mixes 3D-spatialised audio server-side
// into a stereo 48 kHz Opus stream per listener. A stock WebRTC
// offer advertises mono capture/playback hints, so the offer's Opus
// rtpmap/fmtp lines must be rewritten BEFORE setLocalDescription
// and before the SDP is POSTed to ProvisionVoiceAccountRequest; the
// official viewer's `llvoicewebrtc.cpp` does the equivalent rewrite.
// Adapted from the Lumiya tree's Kotlin port (itself a port of
// react-linkpoint's voice-protocol.ts).
//
// Runs once per session establishment on the signaling path — never
// on an audio path. Pure Swift (Foundation only), no engine, no
// network. The live munging happens in the core
// (`VoiceChannelSession.join` calls `SdpMunger` before
// `setLocalDescription`); this file is the parity mirror (and the
// test-vector target), not a second munging path.
//
// KOTLIN/NATIVE INTEROP — CONFIRM AT FIRST XCODE BUILD
// (UNVERIFIED-ON-MACOS): see `MacVoiceTypes.swift`.

import Foundation

/// Opus 48 kHz stereo SDP munging for Second Life WebRTC voice.
/// (`SdpMunger.kt`.)
enum MacSdpMunger {

    /// Canonical Opus fmtp for SL voice (llvoicewebrtc.cpp).
    /// (`SdpMunger.kt:20-23`.)
    static let slOpusFmtp: String =
        "minptime=10;useinbandfec=1;stereo=1;sprop-stereo=1;" +
        "maxplaybackrate=48000;sprop-maxplaybackrate=48000;sprop-maxcapturerate=48000"

    /// Rewrite the offer's Opus rtpmap/fmtp lines to stereo 48 kHz
    /// (`SdpMunger.kt:26-70`): the `a=rtpmap:<pt> opus/48000…` line
    /// becomes `opus/48000/2`, and the `a=fmtp:<pt> …` line becomes
    /// the canonical `SL_OPUS_FMTP`; when the offer omits the fmtp
    /// line entirely, one is appended at the end of the audio
    /// section (or at the end of the SDP when the audio section
    /// runs to the end). Non-audio sections (the `m=application`
    /// SCTP line for SLData) pass through untouched, and a second
    /// `m=` line closes the audio section. Lines are rejoined with
    /// CRLF, as the trunk does.
    static func mungeSecondLifeOpusSdp(_ sdp: String) -> String {
        // Split on CRLF or LF; the trunk splits on \r?\n and
        // rejoins with \r\n.
        let rawLines = splitSdpLines(sdp)
        var out: [String] = []
        out.reserveCapacity(rawLines.count + 1)
        var inAudio = false
        var opusPt: String? = nil
        var wroteFmtp = false

        for line in rawLines {
            if line.hasPrefix("m=audio ") {
                inAudio = true
                opusPt = nil
                wroteFmtp = false
                out.append(line)
                continue
            }
            if inAudio && line.hasPrefix("m=") {
                if let pt = opusPt, !wroteFmtp {
                    out.append("a=fmtp:\(pt) \(slOpusFmtp)")
                }
                inAudio = false
                out.append(line)
                continue
            }
            if inAudio {
                if let pt = opusPayloadType(line) {
                    opusPt = pt
                    out.append("a=rtpmap:\(pt) opus/48000/2")
                    continue
                }
                if let pt = opusPt, line.hasPrefix("a=fmtp:\(pt) ") {
                    out.append("a=fmtp:\(pt) \(slOpusFmtp)")
                    wroteFmtp = true
                    continue
                }
            }
            out.append(line)
        }
        if inAudio, let pt = opusPt, !wroteFmtp {
            out.append("a=fmtp:\(pt) \(slOpusFmtp)")
        }
        return out.joined(separator: "\r\n")
    }

    /// Split an SDP on CRLF or LF, dropping the trailing empty
    /// piece a trailing newline leaves (the trunk's `split` drops
    /// it the same way for the rejoin).
    private static func splitSdpLines(_ sdp: String) -> [String] {
        var lines = sdp.components(separatedBy: "\r\n")
            .flatMap { $0.components(separatedBy: "\n") }
        if lines.last == "" { lines.removeLast() }
        return lines
    }

    /// The Opus payload type of an `a=rtpmap:<pt> opus/48000…` line,
    /// or nil. Case-insensitive, like the trunk's regex
    /// (`^a=rtpmap:(\d+)\s+opus/48000(?:/\d+)?`, IGNORE_CASE).
    private static func opusPayloadType(_ line: String) -> String? {
        guard line.lowercased().hasPrefix("a=rtpmap:") else { return nil }
        let rest = line.dropFirst("a=rtpmap:".count)
        let parts = rest.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2 else { return nil }
        let pt = String(parts[0])
        guard pt.allSatisfy({ $0.isNumber }) else { return nil }
        let codec = parts[1].lowercased()
        guard codec.hasPrefix("opus/48000") else { return nil }
        // `opus/48000`, `opus/48000/1`, `opus/48000/2` — anything
        // after the rate must be a channel count, not another codec.
        let afterRate = codec.dropFirst("opus/48000".count)
        guard afterRate.isEmpty || (afterRate.hasPrefix("/") && afterRate.dropFirst().allSatisfy({ $0.isNumber })) else { return nil }
        return pt
    }
}
