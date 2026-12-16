import AVFoundation
import Foundation

enum PCMVoiceWAV {
    /// Both bundled neural workers emit little-endian PCM16 WAV.
    static func decode(_ data: Data) -> AVAudioPCMBuffer? {
        data.withUnsafeBytes { bytes in
            func u16(_ offset: Int) -> UInt16 {
                UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
            }
            func u32(_ offset: Int) -> UInt32 {
                UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
            }

            guard bytes.count >= 12, u32(0) == 0x46464952, u32(8) == 0x45564157 else { return nil }
            let end = 8 + Int(u32(4))
            guard end >= 12, end <= bytes.count else { return nil }

            var offset = 12
            var pcm: Range<Int>?
            var format: AVAudioFormat?
            var frameBytes = 0
            while end - offset >= 8 {
                let kind = u32(offset)
                let size = Int(u32(offset + 4))
                let start = offset + 8
                guard size <= end - start else { return nil }
                if kind == 0x20746d66 { // fmt
                    guard format == nil, size >= 16, u16(start) == 1, u16(start + 14) == 16 else { return nil }
                    let channels = u16(start + 2)
                    let rate = u32(start + 4)
                    frameBytes = Int(u16(start + 12))
                    guard (1...2).contains(channels), (8_000...192_000).contains(rate),
                          frameBytes == Int(channels) * 2 else { return nil }
                    format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Double(rate),
                                           channels: AVAudioChannelCount(channels), interleaved: true)
                } else if kind == 0x61746164 { // data
                    guard pcm == nil else { return nil }
                    pcm = start ..< start + size
                }
                offset = start + size + (size & 1)
            }
            guard offset == end, let pcm, let format, frameBytes > 0,
                  !pcm.isEmpty, pcm.count.isMultiple(of: frameBytes),
                  pcm.count / frameBytes <= Int(UInt32.max),
                  let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                                frameCapacity: AVAudioFrameCount(pcm.count / frameBytes)),
                  let target = buffer.int16ChannelData?[0], let source = bytes.baseAddress else { return nil }

            buffer.frameLength = buffer.frameCapacity
            UnsafeMutableRawPointer(target).copyMemory(from: source.advanced(by: pcm.lowerBound), byteCount: pcm.count)
            return buffer
        }
    }
}
