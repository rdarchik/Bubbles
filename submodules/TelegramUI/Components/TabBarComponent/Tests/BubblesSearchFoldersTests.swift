import XCTest
@testable import TabBarComponent

final class BubblesSearchFoldersTests: XCTestCase {
    private let size = CGSize(width: 300.0, height: 48.0)

    func testFewFoldersFillTheField() {
        let frames = bubblesSearchFolderFrames(titleWidths: [30.0, 50.0], size: self.size, inset: 4.0, titlePadding: 14.0)
        XCTAssertEqual(frames.first?.minX, 4.0)
        XCTAssertEqual(frames.last?.maxX ?? 0.0, 296.0, accuracy: 0.01)
        XCTAssertEqual(frames[0].maxX, frames[1].minX)
    }

    func testManyFoldersKeepTheirWidthAndScroll() {
        let frames = bubblesSearchFolderFrames(titleWidths: Array(repeating: 60.0, count: 6), size: self.size, inset: 4.0, titlePadding: 14.0)
        XCTAssertTrue(frames.allSatisfy { $0.width == 88.0 })
        XCTAssertGreaterThan(frames.last?.maxX ?? 0.0, self.size.width)
    }

    func testAutoscrollOnlyAtTheSides() {
        XCTAssertEqual(bubblesSearchFolderAutoscroll(x: 150.0, width: 300.0), 0.0)
        XCTAssertLessThan(bubblesSearchFolderAutoscroll(x: 5.0, width: 300.0), 0.0)
        XCTAssertGreaterThan(bubblesSearchFolderAutoscroll(x: 295.0, width: 300.0), 0.0)
    }
}
