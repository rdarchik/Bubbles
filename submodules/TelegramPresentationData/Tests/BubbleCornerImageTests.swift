import Foundation
import UIKit
import XCTest
import TelegramCore
import TelegramPresentationData

/// Bubbles: the corners of the bubble images, at the radius Bubbles draws them with (18).
final class BubbleCornerImageTests: XCTestCase {
    private let corners = PresentationChatBubbleCorners(mainRadius: 18.0, auxiliaryRadius: 18.0, mergeBubbleCorners: true)

    /// The bubble image depends on a plain wallpaper's colour, so the cached graphics must not be shared between a plain
    /// wallpaper and any other, nor between two plain colours. (The graphics need the app's images, which are not here.)
    func testAPlainWallpaperDoesNotShareGraphicsWithAnother() {
        let gradient = TelegramWallpaper.gradient(TelegramWallpaper.Gradient(id: nil, colors: [0x112233, 0x445566], settings: WallpaperSettings()))
        let key = { (wallpaper: TelegramWallpaper) in
            PresentationResourcesChat.principalGraphicsKey(wallpaper: wallpaper, bubbleCorners: self.corners)
        }
        XCTAssertNotEqual(key(.color(0x000000)), key(gradient))
        XCTAssertNotEqual(key(.color(0x111111)), key(gradient))
        XCTAssertNotEqual(key(.color(0x000000)), key(.color(0x111111)))
        XCTAssertEqual(key(.color(0x111111)), key(.color(0x111111)))
    }

    /// Two 18 pt corners do not fit the 33 pt image: drawn there, the arcs crossed and met the edges with a kink. The
    /// image grows to 35 pt, the height of a one-line bubble, and the corners are half of it.
    func testTheImageGrowsToFitLargeCorners() {
        let chat = makeDefaultPresentationTheme(reference: .night, serviceBackgroundColor: nil).chat
        let image = messageBubbleImage(maxCornerRadius: 18.0, minCornerRadius: 18.0, incoming: false, fillColor: .red, strokeColor: .clear, neighbors: .extracted, theme: chat, wallpaper: .color(0x000000), knockout: false)
        // 35 pt of bubble, 6 pt of tail column, 2 pt of inset on each side.
        XCTAssertEqual(image.size, CGSize(width: 45.0, height: 39.0))
    }

    /// A one-line bubble keeps its half circles; a taller one gets the larger radius, and an image that fits it.
    func testOnlyTallBubblesAreRounder() {
        XCTAssertEqual(self.corners.bubblesCorners(height: 35.0), self.corners)
        let tall = self.corners.bubblesCorners(height: 56.0)
        XCTAssertEqual(tall.mainRadius, PresentationChatBubbleCorners.bubblesTallRadius)
        XCTAssertEqual(tall.auxiliaryRadius, PresentationChatBubbleCorners.bubblesTallRadius)
        let chat = makeDefaultPresentationTheme(reference: .night, serviceBackgroundColor: nil).chat
        let image = messageBubbleImage(maxCornerRadius: tall.mainRadius, minCornerRadius: tall.auxiliaryRadius, incoming: false, fillColor: .red, strokeColor: .clear, neighbors: .extracted, theme: chat, wallpaper: .color(0x000000), knockout: false)
        XCTAssertEqual(image.size, CGSize(width: 54.0, height: 48.0))
    }

    /// Corners picked smaller in Message Corners stay as picked, at any height.
    func testPickedSmallCornersAreKept() {
        let small = PresentationChatBubbleCorners(mainRadius: 10.0, auxiliaryRadius: 8.0, mergeBubbleCorners: true)
        XCTAssertEqual(small.bubblesCorners(height: 200.0), small)
    }
}
