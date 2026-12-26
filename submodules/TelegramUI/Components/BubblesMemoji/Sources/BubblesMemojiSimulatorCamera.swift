#if targetEnvironment(simulator)
import Foundation
import UIKit
import Accelerate
import CoreVideo
import simd

/// The simulator has no camera: a drawn room with a head that moves, comes closer and tilts, as ARKit would give it: on
/// its side and mirrored.
enum BubblesMemojiSimulatorCamera {
    private static let width = 640
    private static let height = 480

    static func frame(time: Double) -> (picture: CVPixelBuffer?, face: BubblesMemojiFace) {
        // Upright and unmirrored, as a second person would see it: x to the right, y up.
        let position = SIMD3<Float>(Float(0.05 * sin(time)), Float(0.03 * sin(time * 0.7)), Float(-0.45 - 0.08 * sin(time * 0.5)))
        let tilt = Float(0.35 * sin(time * 0.9))
        return self.frame(position: position, tilt: tilt)
    }

    static func frame(position: SIMD3<Float>, tilt: Float, hasNeck: Bool = true) -> (picture: CVPixelBuffer?, face: BubblesMemojiFace) {
        let upright = simd_mul(simd_float4x4(columns: (
            SIMD4<Float>(1.0, 0.0, 0.0, 0.0), SIMD4<Float>(0.0, 1.0, 0.0, 0.0), SIMD4<Float>(0.0, 0.0, 1.0, 0.0),
            SIMD4<Float>(position.x, position.y, position.z, 1.0)
        )), simd_float4x4(simd_quatf(angle: tilt, axis: SIMD3<Float>(0.0, 0.0, 1.0))))
        let onItsSide = simd_float4x4(simd_quatf(angle: .pi / 2.0, axis: SIMD3<Float>(0.0, 0.0, 1.0)))
        // Mirrored, the picture's y and the face's x turn round.
        let flippedPicture = simd_float4x4(diagonal: SIMD4<Float>(1.0, -1.0, 1.0, 1.0))
        let flippedFace = simd_float4x4(diagonal: SIMD4<Float>(-1.0, 1.0, 1.0, 1.0))
        let face = BubblesMemojiFace(
            faceToCamera: simd_mul(flippedPicture, simd_mul(simd_mul(onItsSide, upright), flippedFace)),
            focalLength: SIMD2<Float>(460.0, 460.0),
            principalPoint: SIMD2<Float>(Float(self.width) / 2.0, Float(self.height) / 2.0),
            pictureSize: SIMD2<Float>(Float(self.width), Float(self.height))
        )

        var bgra: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, self.width, self.height, kCVPixelFormatType_32BGRA, nil, &bgra)
        var picture: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, self.width, self.height, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, nil, &picture)
        guard let bgra, let picture else {
            return (nil, face)
        }
        CVPixelBufferLockBaseAddress(bgra, [])
        CVPixelBufferLockBaseAddress(picture, [])
        defer {
            CVPixelBufferUnlockBaseAddress(picture, [])
            CVPixelBufferUnlockBaseAddress(bgra, [])
        }
        let context = CGContext(data: CVPixelBufferGetBaseAddress(bgra), width: self.width, height: self.height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(bgra), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let context else {
            return (nil, face)
        }
        // From the camera's own axes, y up, with the origin in the middle, to upright ones.
        context.translateBy(x: CGFloat(self.width) / 2.0, y: CGFloat(self.height) / 2.0)
        context.scaleBy(x: 1.0, y: -1.0)
        context.rotate(by: .pi / 2.0)
        context.setFillColor(UIColor(red: 0.35, green: 0.45, blue: 0.55, alpha: 1.0).cgColor)
        context.fill(CGRect(x: -400.0, y: -400.0, width: 800.0, height: 800.0))
        // A green picture on the wall, to the upper right of who looks at the person.
        context.setFillColor(UIColor(red: 0.2, green: 0.7, blue: 0.3, alpha: 1.0).cgColor)
        context.fill(CGRect(x: 120.0, y: 120.0, width: 80.0, height: 80.0))
        let metre = CGFloat(460.0 / -position.z)
        context.translateBy(x: CGFloat(position.x) * metre, y: CGFloat(position.y) * metre)
        context.setFillColor(UIColor(red: 0.6, green: 0.15, blue: 0.2, alpha: 1.0).cgColor)
        context.fillEllipse(in: CGRect(x: -0.22 * metre, y: -0.60 * metre, width: 0.44 * metre, height: 0.5 * metre))
        context.rotate(by: CGFloat(tilt))
        context.setFillColor(UIColor(red: 0.9, green: 0.7, blue: 0.58, alpha: 1.0).cgColor)
        if hasNeck {
            context.fill(CGRect(x: -0.05 * metre, y: -0.17 * metre, width: 0.1 * metre, height: 0.12 * metre))
        }
        context.fillEllipse(in: CGRect(x: -0.08 * metre, y: -0.1 * metre, width: 0.16 * metre, height: 0.24 * metre))

        var range = vImage_YpCbCrPixelRange(Yp_bias: 0, CbCr_bias: 128, YpRangeMax: 255, CbCrRangeMax: 255, YpMax: 255, YpMin: 0, CbCrMax: 255, CbCrMin: 0)
        var conversion = vImage_ARGBToYpCbCr()
        vImageConvert_ARGBToYpCbCr_GenerateConversion(kvImage_ARGBToYpCbCrMatrix_ITU_R_601_4, &range, &conversion, kvImageARGB8888, kvImage420Yp8_CbCr8, vImage_Flags(kvImageNoFlags))
        func plane(_ index: Int) -> vImage_Buffer {
            return vImage_Buffer(data: CVPixelBufferGetBaseAddressOfPlane(picture, index), height: vImagePixelCount(CVPixelBufferGetHeightOfPlane(picture, index)), width: vImagePixelCount(CVPixelBufferGetWidthOfPlane(picture, index)), rowBytes: CVPixelBufferGetBytesPerRowOfPlane(picture, index))
        }
        var source = vImage_Buffer(data: CVPixelBufferGetBaseAddress(bgra), height: vImagePixelCount(self.height), width: vImagePixelCount(self.width), rowBytes: CVPixelBufferGetBytesPerRow(bgra))
        var luma = plane(0)
        var chroma = plane(1)
        vImageConvert_ARGB8888To420Yp8_CbCr8(&source, &luma, &chroma, &conversion, [3, 2, 1, 0], vImage_Flags(kvImageNoFlags))
        return (picture, face)
    }
}
#endif
