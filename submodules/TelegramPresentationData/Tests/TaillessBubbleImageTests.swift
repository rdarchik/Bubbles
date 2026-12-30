import Foundation
import UIKit
import XCTest
import TelegramCore
import TelegramPresentationData

// Without bubble mode outgoing bubbles keep their shape and corners but lose the tail (spec 5.2).
final class TaillessBubbleImageTests: XCTestCase {
    private func bubble(neighbors: MessageBubbleImageNeighbors, tail: Bool) -> Data {
        let chat = makeDefaultPresentationTheme(reference: .dayClassic, serviceBackgroundColor: nil).chat
        let image = messageBubbleImage(maxCornerRadius: 16.0, minCornerRadius: 8.0, incoming: false, fillColor: .red, strokeColor: .clear, neighbors: neighbors, theme: chat, wallpaper: .color(0xffffff), knockout: false, tail: tail)
        return image.pngData()!
    }

    func testTaillessOutgoingBubbleKeepsItsShapeAndLosesTheTail() {
        let tailless = self.bubble(neighbors: .none, tail: false)
        // A lone bubble without its tail is the bubble a context menu lifts: every corner round, no tail.
        XCTAssertEqual(tailless, self.bubble(neighbors: .extracted, tail: true))
        XCTAssertNotEqual(tailless, self.bubble(neighbors: .none, tail: true))
        // Merged corners stay as they are.
        XCTAssertNotEqual(self.bubble(neighbors: .bottom, tail: false), self.bubble(neighbors: .extracted, tail: true))
    }

    // Over a plain colour the bubble is a hole in that colour. A bubble without a tail leaves only the tail's room, at the
    // bottom, uncovered: at the top the gradient behind would show as a strip across the bubble (1.12).
    func testKnockedOutBubbleCoversItsTopAndLeavesTheTailRoom() throws {
        let chat = makeDefaultPresentationTheme(reference: .dayClassic, serviceBackgroundColor: nil).chat
        for (neighbors, hasTail) in [(MessageBubbleImageNeighbors.top(side: false), false), (.both, false), (.bottom, true), (.none, true)] {
            for incoming in [false, true] {
                let image = messageBubbleImage(maxCornerRadius: 17.0, minCornerRadius: 17.0, incoming: incoming, fillColor: .red, strokeColor: .clear, neighbors: neighbors, theme: chat, wallpaper: .color(0xffffff), knockout: true, hangingTail: true)
                let cgImage = try XCTUnwrap(image.cgImage)
                let width = cgImage.width
                let height = cgImage.height
                var pixels = [UInt8](repeating: 0, count: width * height * 4)
                let context = try XCTUnwrap(CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
                func alpha(row: Int) -> UInt8 {
                    return pixels[(row * width + width / 2) * 4 + 3]
                }
                XCTAssertEqual(alpha(row: 0), 255, "\(neighbors), incoming: \(incoming)")
                XCTAssertEqual(alpha(row: height - 1), hasTail ? 255 : 0, "\(neighbors), incoming: \(incoming)")
            }
        }
    }
}
