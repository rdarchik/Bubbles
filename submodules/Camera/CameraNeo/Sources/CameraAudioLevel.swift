import Accelerate
import CoreMedia

/// Bubbles: the peak of the buffer's samples, 0 to 1 on the scale of `ManagedAudioRecorder.micLevel` (1 is a peak of
/// 4000 of 16-bit samples). Nil for a format other than 16-bit integer or 32-bit float PCM.
func cameraAudioLevel(_ sampleBuffer: CMSampleBuffer) -> Float? {
    guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
          let format = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)?.pointee,
          format.mFormatID == kAudioFormatLinearPCM,
          let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
        return nil
    }
    let isFloat = format.mFormatFlags & kAudioFormatFlagIsFloat != 0
    let bytesPerSample = isFloat ? 4 : 2
    guard format.mBitsPerChannel == UInt32(bytesPerSample * 8) else {
        return nil
    }
    let count = CMBlockBufferGetDataLength(blockBuffer) / bytesPerSample
    guard count > 0 else {
        return nil
    }
    var samples = [Float](repeating: 0.0, count: count)
    if isFloat {
        guard CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: count * 4, destination: &samples) == noErr else {
            return nil
        }
    } else {
        var integers = [Int16](repeating: 0, count: count)
        guard CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: count * 2, destination: &integers) == noErr else {
            return nil
        }
        vDSP_vflt16(integers, 1, &samples, 1, vDSP_Length(count))
    }
    var peak: Float = 0.0
    vDSP_maxmgv(samples, 1, &peak, vDSP_Length(count))
    return min(1.0, peak * (isFloat ? 32768.0 : 1.0) / 4000.0)
}
