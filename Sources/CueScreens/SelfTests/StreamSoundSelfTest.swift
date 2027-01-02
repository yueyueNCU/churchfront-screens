#if DEBUG
import AVFoundation
import Foundation

/// The two channels picked from a console's many, checked with made-up 32-channel sound: no device is opened and nothing is sent.
@MainActor
enum StreamSoundSelfTest {
    static func run(_ check: (String, Bool) -> Void) async {
        choosing(check)
        asking(check)
        for kind in Kind.allCases { picking(kind, check) }
        await recording(check)
        await installedFFmpeg(check)
    }

    private static func choosing(_ check: (String, Bool) -> Void) {
        check("streamSound.stereoAsItIs", StereoPick.pick(saved: [1, 2], channels: 2) == nil && StereoPick.pick(saved: nil, channels: 1) == nil)
        check("streamSound.firstTwo", StereoPick.pick(saved: nil, channels: 32) == StereoPick(left: 1, right: 2))
        check("streamSound.saved", StereoPick.pick(saved: [3, 4], channels: 32) == StereoPick(left: 3, right: 4))
        check("streamSound.channelGone", StereoPick.pick(saved: [31, 32], channels: 8) == StereoPick() && StereoPick.pick(saved: [0, 1], channels: 8) == StereoPick()
              && StereoPick.pick(saved: [3], channels: 8) == StereoPick())
    }

    private static func asking(_ check: (String, Bool) -> Void) {
        func args(_ device: String?, _ pick: StereoPick?) -> [String] {
            Streamer.arguments(targets: ["rtmp://127.0.0.1:9/none"], options: .init(), audioDevice: device, audioPick: pick)
        }
        let picked = args("Console", StereoPick(left: 3, right: 4))
        check("streamSound.ffmpeg.picks", picked.firstIndex(of: "-af").map { picked[$0 + 1] } == "pan=stereo|c0=c2|c1=c3")
        check("streamSound.ffmpeg.stereoUntouched", !args("Camera", nil).contains("-af"))
        check("streamSound.ffmpeg.silence", !args(nil, StereoPick()).contains("-af"))
    }

    private enum Kind: String, CaseIterable { case float, int16, int24, int32, planar }

    /// Channel 3 is at 0.5, channel 4 at 0.1, and every other at 0.9, so a wrong channel shows at once.
    private static func level(_ channel: Int) -> Float { channel == 3 ? 0.5 : channel == 4 ? 0.1 : 0.9 }

    private static func console(_ kind: Kind, frames: Int, at time: CMTime, tone: Bool = false) -> CMSampleBuffer? {
        let channels = 32, width = kind == .int16 ? 2 : kind == .int24 ? 3 : 4
        var bytes = [UInt8]()
        func put(_ frame: Int, _ channel: Int) {
            let v = level(channel) * (tone ? Float(sin(2 * Double.pi * 440 * Double(frame) / 48_000)) : 1)
            switch kind {
            case .float, .planar: withUnsafeBytes(of: v) { bytes += $0 }
            case .int16: withUnsafeBytes(of: Int16(v * 32_767)) { bytes += $0 }
            case .int24: withUnsafeBytes(of: Int32(v * 8_388_607)) { bytes += $0.prefix(3) }
            case .int32: withUnsafeBytes(of: Int32(Double(v) * 2_147_483_647)) { bytes += $0 }
            }
        }
        if kind == .planar { for c in 1...channels { for f in 0..<frames { put(f, c) } } }
        else { for f in 0..<frames { for c in 1...channels { put(f, c) } } }
        let isFloat = kind == .float || kind == .planar, perFrame = kind == .planar ? width : width * channels
        var asbd = AudioStreamBasicDescription(
            mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsPacked | (isFloat ? kAudioFormatFlagIsFloat : kAudioFormatFlagIsSignedInteger) | (kind == .planar ? kAudioFormatFlagIsNonInterleaved : 0),
            mBytesPerPacket: UInt32(perFrame), mFramesPerPacket: 1, mBytesPerFrame: UInt32(perFrame), mChannelsPerFrame: 32, mBitsPerChannel: UInt32(width * 8), mReserved: 0)
        var fmt: CMAudioFormatDescription?, block: CMBlockBuffer?, made: CMSampleBuffer?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &fmt)
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes.count, blockAllocator: nil, customBlockSource: nil,
                                           offsetToData: 0, dataLength: bytes.count, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        guard let fmt, let block else { return nil }
        CMBlockBufferReplaceDataBytes(with: bytes, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes.count)
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: fmt, sampleCount: frames,
                                                             presentationTimeStamp: time, packetDescriptions: nil, sampleBufferOut: &made)
        return made
    }

    private static func picking(_ kind: Kind, _ check: (String, Bool) -> Void) {
        let time = CMTime(value: 4_800, timescale: 48_000)
        guard let from = console(kind, frames: 256, at: time), let out = StereoPick(left: 3, right: 4).stereo(from) else {
            check("streamSound.pick.\(kind.rawValue)", false); return
        }
        let meter = LevelSink()
        meter.deliver(audio: out)
        let peak = meter.take()
        check("streamSound.pick.\(kind.rawValue)", abs(peak.0 - 0.5) < 0.001 && abs(peak.1 - 0.1) < 0.001
              && CMSampleBufferGetNumSamples(out) == 256 && CMSampleBufferGetPresentationTimeStamp(out) == time)
        check("streamSound.tooFar.\(kind.rawValue)", StereoPick(left: 33, right: 1).stereo(from) == nil)
    }

    /// The ffmpeg on this Mac, when there is one, takes what the app asks and writes a stream: here to a file, with silence.
    private static func installedFFmpeg(_ check: (String, Bool) -> Void) async {
        guard let ff = Broadcast.ffmpeg else { return }
        final class Said: @unchecked Sendable { var error: String? }
        let said = Said(), url = FileManager.default.temporaryDirectory.appendingPathComponent("cuescreens-stream-\(UUID().uuidString).ts")
        defer { try? FileManager.default.removeItem(at: url) }
        var picture: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1920, 1080, kCVPixelFormatType_32BGRA, nil, &picture)
        guard let picture, let s = try? Streamer(ffmpeg: ff, targets: [url.path], audioDevice: nil, onFail: { said.error = $0 }) else {
            check("streamSound.ffmpeg.runs", false); return
        }
        func size() -> Int { (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0 }
        for _ in 0..<30 where said.error == nil { s.deliver(picture); try? await Task.sleep(nanoseconds: 33_000_000) }
        let refused = said.error
        // It holds a little in memory, so the file fills when it's told to stop.
        s.stop()
        let end = Date().addingTimeInterval(8)
        while size() == 0, refused == nil, Date() < end { try? await Task.sleep(nanoseconds: 100_000_000) }
        check("streamSound.ffmpeg.runs", refused == nil && size() > 0)
    }

    /// One second through the recorder, then the file's own left and right are read back.
    private static func recording(_ check: (String, Bool) -> Void) async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("cuescreens-sound-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: url) }
        var picture: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1920, 1080, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &picture)
        guard let picture, let r = try? Recorder(url: url, withAudio: true) else { check("streamSound.recording", false); return }
        r.deliver(picture)
        let start = CMClockGetTime(CMClockGetHostTimeClock()), pick = StereoPick(left: 3, right: 4)
        for i in 0..<10 {
            if let s = console(.float, frames: 4_800, at: start + CMTime(value: Int64(i * 4_800), timescale: 48_000), tone: true).flatMap({ pick.stereo($0) }) { r.deliver(audio: s) }
            try? await Task.sleep(nanoseconds: 100_000_000)
            r.deliver(picture)
        }
        await withCheckedContinuation { c in r.finish { _ in c.resume() } }
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .audio).first, let reader = try? AVAssetReader(asset: asset) else {
            check("streamSound.recording", false); return
        }
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMIsFloatKey: true, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsNonInterleaved: false])
        reader.add(out); reader.startReading()
        let meter = LevelSink()
        while let s = out.copyNextSampleBuffer() { meter.deliver(audio: s) }
        let peak = meter.take()
        check("streamSound.recording", abs(peak.0 - 0.5) < 0.05 && abs(peak.1 - 0.1) < 0.05)
    }
}
#endif
