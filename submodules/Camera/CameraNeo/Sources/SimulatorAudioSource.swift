#if targetEnvironment(simulator)
import CoreMedia
import Foundation

/// Bubbles: a quiet tone in place of the microphone. No capture session runs in the simulator, and a round video is not
/// recorded without sound; with this, recording a Memoji can be checked there.
final class SimulatorAudioSource {
    private static let sampleRate = 48000
    private static let samplesPerBuffer = 1024

    private let timer: DispatchSourceTimer
    private let formatDescription: CMAudioFormatDescription?
    private let startTime = CMClockGetTime(CMClockGetHostTimeClock())
    private var sampleIndex = 0

    init(queue: DispatchQueue, output: @escaping (CMSampleBuffer) -> Void) {
        var description = AudioStreamBasicDescription(
            mSampleRate: Double(SimulatorAudioSource.sampleRate),
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 2,
            mFramesPerPacket: 1,
            mBytesPerFrame: 2,
            mChannelsPerFrame: 1,
            mBitsPerChannel: 16,
            mReserved: 0
        )
        var formatDescription: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &formatDescription)
        self.formatDescription = formatDescription

        self.timer = DispatchSource.makeTimerSource(queue: queue)
        self.timer.schedule(deadline: .now(), repeating: 0.02)
        self.timer.setEventHandler { [weak self] in
            self?.produce(output)
        }
        self.timer.resume()
    }

    deinit {
        self.timer.cancel()
    }

    private func produce(_ output: (CMSampleBuffer) -> Void) {
        guard let formatDescription = self.formatDescription else {
            return
        }
        let count = SimulatorAudioSource.samplesPerBuffer
        let elapsed = CMTimeGetSeconds(CMTimeSubtract(CMClockGetTime(CMClockGetHostTimeClock()), self.startTime))
        while self.sampleIndex + count <= Int(elapsed * Double(SimulatorAudioSource.sampleRate)) {
            var samples = [Int16](repeating: 0, count: count)
            for i in 0 ..< count {
                samples[i] = Int16(2000.0 * sin(2.0 * Double.pi * 440.0 * Double(self.sampleIndex + i) / Double(SimulatorAudioSource.sampleRate)))
            }
            let time = CMTimeAdd(self.startTime, CMTime(value: CMTimeValue(self.sampleIndex), timescale: CMTimeScale(SimulatorAudioSource.sampleRate)))
            self.sampleIndex += count

            let length = count * 2
            var blockBuffer: CMBlockBuffer?
            guard CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: length, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: length, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &blockBuffer) == noErr, let blockBuffer else {
                return
            }
            CMBlockBufferReplaceDataBytes(with: samples, blockBuffer: blockBuffer, offsetIntoDestination: 0, dataLength: length)
            var sampleBuffer: CMSampleBuffer?
            CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: kCFAllocatorDefault, dataBuffer: blockBuffer, formatDescription: formatDescription, sampleCount: count, presentationTimeStamp: time, packetDescriptions: nil, sampleBufferOut: &sampleBuffer)
            if let sampleBuffer {
                output(sampleBuffer)
            }
        }
    }
}
#endif
