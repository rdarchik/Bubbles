import UIKit
import XCTest
import Display

final class ImageCornersTests: XCTestCase {
    /// A radius of 18.5 used to be cut as 18, which left a line half a point wide along the right and bottom edges.
    func testFractionalRadiusCutsTheCornersToTheEdge() {
        for radius in [CGFloat(18.0), 18.5] {
            let size = CGSize(width: 100.0, height: 80.0)
            let arguments = TransformImageArguments(corners: ImageCorners(radius: radius), imageSize: size, boundingSize: size, intrinsicInsets: UIEdgeInsets())
            let context = DrawingContext(size: size, clear: true)!
            context.withContext { c in
                c.setFillColor(UIColor.white.cgColor)
                c.fill(CGRect(origin: CGPoint(), size: size))
            }
            addCorners(context, arguments: arguments)
            
            func alpha(_ x: Int, _ y: Int) -> UInt8 {
                return context.bytes.advanced(by: y * context.bytesPerRow + x * 4 + 3).assumingMemoryBound(to: UInt8.self).pointee
            }
            let maxX = Int(context.scaledSize.width) - 1
            let maxY = Int(context.scaledSize.height) - 1
            for i in 0 ..< Int(8.0 * context.scale) {
                for (x, y) in [(i, 0), (0, i), (maxX - i, 0), (maxX, i), (i, maxY), (0, maxY - i), (maxX - i, maxY), (maxX, maxY - i)] {
                    XCTAssertEqual(alpha(x, y), 0, "radius \(radius), pixel \(x), \(y)")
                }
            }
            XCTAssertEqual(alpha(maxX / 2, 0), 255)
            XCTAssertEqual(alpha(maxX, maxY / 2), 255)
            XCTAssertEqual(alpha(maxX / 2, maxY), 255)
        }
    }
    
    /// Round bottom corners alone, as under a forwarded video's header: at 18.5 they were not cut at all.
    func testMaskCutsBottomCornersAlone() {
        for radius in [CGFloat(18.0), 18.5] {
            let mask = generateCornersMaskLayer(corners: ImageCorners(topLeft: .Corner(0.0), topRight: .Corner(0.0), bottomLeft: .Corner(radius), bottomRight: .Corner(radius)))!
            let image = mask.contents as! CGImage
            let context = DrawingContext(size: CGSize(width: image.width, height: image.height), scale: 1.0, clear: true)!
            context.withContext { c in
                c.draw(image, in: CGRect(x: 0.0, y: 0.0, width: CGFloat(image.width), height: CGFloat(image.height)))
            }
            func alpha(_ x: Int, _ y: Int) -> UInt8 {
                return context.bytes.advanced(by: y * context.bytesPerRow + x * 4 + 3).assumingMemoryBound(to: UInt8.self).pointee
            }
            let maxX = image.width - 1
            let maxY = image.height - 1
            // `withContext` draws upside down against UIKit for images: whichever way, one pair is round and the other square.
            let first = [alpha(0, 0), alpha(maxX, 0)]
            let last = [alpha(0, maxY), alpha(maxX, maxY)]
            XCTAssertEqual([first, last].sorted(by: { $0[0] < $1[0] }), [[0, 0], [255, 255]], "radius \(radius)")
            XCTAssertEqual(alpha(maxX / 2, 0), 255)
            XCTAssertEqual(alpha(maxX / 2, maxY), 255)
        }
    }
}
