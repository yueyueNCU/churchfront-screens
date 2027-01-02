import AVFoundation
import CoreMedia
import Foundation

/// The two channels of a sound input that go out as left and right. A console's USB carries every channel
/// it has (32 on many), and a stream or recording has room for two: sending all of them makes the encoder
/// refuse to start. Inputs of one or two channels are sent as they are.
struct StereoPick: Equatable {
    var left = 1        // counted from 1, as on the console
    var right = 2

    /// The saved choice, or the first two channels. nil when there is nothing to pick from.
    /// A channel the device no longer has falls back to the first two.
    static func pick(saved: [Int]?, channels: Int) -> StereoPick? {
        guard channels > 2 else { return nil }
        guard let s = saved, s.count == 2, s.allSatisfy({ (1...channels).contains($0) }) else { return StereoPick() }
        return StereoPick(left: s[0], right: s[1])
    }

    /// ffmpeg's filter for it, which counts channels from 0.
    var panFilter: String { "pan=stereo|c0=c\(left - 1)|c1=c\(right - 1)" }

    /// How many channels a sound input has.
    static func channels(of device: AVCaptureDevice) -> Int {
        ([device.activeFormat] + device.formats).compactMap {
            CMAudioFormatDescriptionGetStreamBasicDescription($0.formatDescription).map { Int($0.pointee.mChannelsPerFrame) }
        }.first ?? 2
    }

    // MARK: For recordings and the meter

    /// The same moment of sound with only the two channels, as 32-bit float stereo.
    /// nil for a kind of sound it can't read.
    func stereo(_ sample: CMSampleBuffer) -> CMSampleBuffer? {
        guard let fmt = CMSampleBufferGetFormatDescription(sample),
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fmt)?.pointee,
              asbd.mFormatID == kAudioFormatLinearPCM, asbd.mFormatFlags & kAudioFormatFlagIsBigEndian == 0 else { return nil }
        let frames = CMSampleBufferGetNumSamples(sample), channels = Int(asbd.mChannelsPerFrame)
        guard frames > 0, max(left, right) <= channels else { return nil }
        let isFloat = asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0
        let planar = asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        let frameBytes = Int(asbd.mBytesPerFrame), width = planar ? frameBytes : frameBytes / channels

        var size = 0
        guard CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(sample, bufferListSizeNeededOut: &size, bufferListOut: nil, bufferListSize: 0,
                blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, blockBufferOut: nil) == noErr, size > 0 else { return nil }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        let list = raw.assumingMemoryBound(to: AudioBufferList.self)
        var held: CMBlockBuffer?
        guard CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(sample, bufferListSizeNeededOut: nil, bufferListOut: list, bufferListSize: size,
                blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, blockBufferOut: &held) == noErr else { return nil }

        let read: (UnsafeRawPointer) -> Float
        switch (isFloat, asbd.mBitsPerChannel, width) {
        case (true, 32, 4): read = { $0.loadUnaligned(as: Float.self) }
        case (false, 16, 2): read = { Float($0.loadUnaligned(as: Int16.self)) / 32_768 }
        case (false, 24, 3): read = { p in
            let v = UInt32(p.load(as: UInt8.self)) << 8 | UInt32(p.load(fromByteOffset: 1, as: UInt8.self)) << 16 | UInt32(p.load(fromByteOffset: 2, as: UInt8.self)) << 24
            return Float(Int32(bitPattern: v)) / 2_147_483_648 }
        case (false, 32, 4): read = { Float($0.loadUnaligned(as: Int32.self)) / 2_147_483_648 }
        default: return nil
        }

        let buffers = UnsafeMutableAudioBufferListPointer(list)
        var out = [Float](repeating: 0, count: frames * 2)
        for (side, channel) in [left - 1, right - 1].enumerated() {
            let index = planar ? channel : 0
            guard index < buffers.count, let data = buffers[index].mData, Int(buffers[index].mDataByteSize) >= frames * frameBytes else { return nil }
            let start = UnsafeRawPointer(data) + (planar ? 0 : channel * width)
            for i in 0..<frames { out[i * 2 + side] = read(start + i * frameBytes) }
        }
        return Self.sample(out, rate: asbd.mSampleRate, at: CMSampleBufferGetPresentationTimeStamp(sample))
    }

    /// Left and right in turn, as a sound sample at a moment.
    private static func sample(_ values: [Float], rate: Double, at time: CMTime) -> CMSampleBuffer? {
        var asbd = AudioStreamBasicDescription(mSampleRate: rate, mFormatID: kAudioFormatLinearPCM,
                                               mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
                                               mBytesPerPacket: 8, mFramesPerPacket: 1, mBytesPerFrame: 8, mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
        var fmt: CMAudioFormatDescription?, block: CMBlockBuffer?, made: CMSampleBuffer?
        let bytes = values.count * 4
        guard CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil,
                                             extensions: nil, formatDescriptionOut: &fmt) == noErr, let fmt,
              CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil, customBlockSource: nil,
                                                 offsetToData: 0, dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block) == noErr, let block,
              values.withUnsafeBytes({ CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes) }) == noErr,
              CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block, formatDescription: fmt, sampleCount: values.count / 2,
                                                                   presentationTimeStamp: time, packetDescriptions: nil, sampleBufferOut: &made) == noErr else { return nil }
        return made
    }
}

extension Broadcast {
    /// The sound input picked, while it's connected.
    var soundDevice: AVCaptureDevice? { audioDeviceID.flatMap { AVCaptureDevice(uniqueID: $0) } }

    /// The two channels to send from a device, or nil to send it as it is.
    func soundPick(for device: AVCaptureDevice) -> StereoPick? {
        StereoPick.pick(saved: soundChannels[device.uniqueID], channels: StereoPick.channels(of: device))
    }
}
