import XCTest
import CoreVideo
import simd
import UIKit
@testable import BubblesMemoji

/// The mask over a drawn person: the simulator's camera gives the picture and the face's place, as ARKit does.
final class BubblesMemojiMaskTests: XCTestCase {
    private func placement(x: Float, y: Float, z: Float = -0.45, tilt: Float = 0.0) throws -> (head: simd_quatf, placement: BubblesMemojiMaskPlacement) {
        let face = BubblesMemojiSimulatorCamera.frame(position: SIMD3<Float>(x, y, z), tilt: tilt).face
        return try XCTUnwrap(bubblesMemojiMaskPlacement(face: face, model: .standard))
    }

    func testTheMaskFollowsTheFaceAsInAMirror() throws {
        let middle = try self.placement(x: 0.0, y: 0.0).placement
        XCTAssertEqual(middle.center.x, 0.5, accuracy: 0.001)
        XCTAssertEqual(middle.anchor.x, 0.5, accuracy: 0.001)
        XCTAssertEqual(middle.angle, 0.0, accuracy: 0.001)
        // To the right of who looks at the person is the left of the mirror.
        XCTAssertLessThan(try self.placement(x: 0.05, y: 0.0).placement.center.x, 0.45)
        XCTAssertLessThan(try self.placement(x: 0.0, y: 0.05).placement.center.y, middle.center.y - 0.05)
        XCTAssertEqual(try self.placement(x: 0.0, y: 0.0, tilt: 0.3).placement.angle, -0.3, accuracy: 0.01)
    }

    func testACloserFaceGetsALargerMask() throws {
        let far = try self.placement(x: 0.0, y: 0.0, z: -0.57).placement.scale
        let near = try self.placement(x: 0.0, y: 0.0, z: -0.27).placement.scale
        XCTAssertEqual(near / far, 2.0, accuracy: 0.05)
    }

    func testTheTiltIsLeftToThePicture() throws {
        let head = try self.placement(x: 0.0, y: 0.0, tilt: 0.3).head
        XCTAssertEqual(head.act(SIMD3<Float>(0.0, 1.0, 0.0)).x, 0.0, accuracy: 0.001)
        XCTAssertEqual(head.act(SIMD3<Float>(1.0, 0.0, 0.0)).x, 1.0, accuracy: 0.001)
    }

    func testNoMaskBehindTheCamera() {
        let face = BubblesMemojiSimulatorCamera.frame(position: SIMD3<Float>(0.0, 0.0, 0.3), tilt: 0.0).face
        XCTAssertNil(bubblesMemojiMaskPlacement(face: face, model: .standard))
    }

    /// The recorder's frame is upright and not mirrored, and the mask covers the head wherever that is.
    func testTheMaskCoversTheFaceInTheFrame() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        // A blue head where the renderer draws one: 11.2 pixels a unit, its middle 2.6 units above the picture's.
        let mask = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 480.0, height: 480.0), format: format).image { context in
            UIColor.blue.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 240.0 - 146.0, y: 211.0 - 146.0, width: 292.0, height: 292.0))
        }.cgImage)
        let converter = try XCTUnwrap(BubblesMemojiFrameConverter(side: 480, background: (1.0, 1.0, 1.0)))
        for (x, y, tilt) in [(Float(0.0), Float(0.0), Float(0.0)), (0.06, 0.03, 0.3), (-0.06, -0.03, -0.3)] {
            let (picture, face) = BubblesMemojiSimulatorCamera.frame(position: SIMD3<Float>(x, y, -0.45), tilt: tilt, hasNeck: false)
            let camera = try XCTUnwrap(picture)
            let bare = try self.pixels(try XCTUnwrap(converter.convert(camera: camera, mask: nil)).preview)
            // The picture on the wall is to the upper right.
            XCTAssertTrue(bare.isGreen(400, 80), "\(bare.at(400, 80))")
            XCTAssertGreaterThan(bare.skin(), 10000)

            let placement = try XCTUnwrap(bubblesMemojiMaskPlacement(face: face, model: .standard)).placement
            let masked = try self.pixels(try XCTUnwrap(converter.convert(camera: camera, mask: (mask, placement))).preview)
            XCTAssertTrue(masked.isGreen(400, 80), "\(masked.at(400, 80))")
            XCTAssertLessThan(Double(masked.skin()), Double(bare.skin()) * 0.01, "at \(x), \(y)")
        }
    }

    private struct Pixels {
        let data: [UInt8]

        func at(_ x: Int, _ y: Int) -> (Int, Int, Int) {
            let index = (y * 480 + x) * 4
            return (Int(self.data[index]), Int(self.data[index + 1]), Int(self.data[index + 2]))
        }

        func isGreen(_ x: Int, _ y: Int) -> Bool {
            let (red, green, blue) = self.at(x, y)
            return green > 150 && red < 90 && blue < 110
        }

        func skin() -> Int {
            var result = 0
            for y in 0 ..< 480 {
                for x in 0 ..< 480 {
                    let (red, green, blue) = self.at(x, y)
                    if red > 210 && green > 150 && blue > 120 && blue < 175 {
                        result += 1
                    }
                }
            }
            return result
        }
    }

    private func pixels(_ image: CGImage) throws -> Pixels {
        XCTAssertEqual(image.width, 480)
        var data = [UInt8](repeating: 0, count: 480 * 480 * 4)
        data.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress, width: 480, height: 480, bitsPerComponent: 8, bytesPerRow: 480 * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0.0, y: 0.0, width: 480.0, height: 480.0))
        }
        return Pixels(data: data)
    }
}
