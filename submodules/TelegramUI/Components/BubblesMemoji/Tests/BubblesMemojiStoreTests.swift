import XCTest
import CoreVideo
@testable import BubblesMemoji

final class BubblesMemojiStoreTests: XCTestCase {
    private var directory: URL!
    private var defaults: UserDefaults!
    private let suite = "BubblesMemojiStoreTests"

    override func setUp() {
        self.directory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString)
        self.defaults = UserDefaults(suiteName: self.suite)
        self.defaults.removePersistentDomain(forName: self.suite)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: self.directory)
        self.defaults.removePersistentDomain(forName: self.suite)
    }

    private func makeStore() -> BubblesMemojiStore {
        return BubblesMemojiStore(directory: self.directory, defaults: self.defaults)
    }

    func testStartsWithTheFoxAndTheCamera() {
        let store = self.makeStore()
        XCTAssertEqual(store.selected, .animoji("fox"))
        XCTAssertFalse(store.isEnabledForRoundVideo)
        XCTAssertEqual(store.own, [])
    }

    func testAMemojiOutlivesTheStoreAndTheNewestIsFirst() throws {
        let first = try XCTUnwrap(self.makeStore().add(Data([1])))
        let second = try XCTUnwrap(self.makeStore().add(Data([2])))
        self.makeStore().selected = second

        let store = self.makeStore()
        XCTAssertEqual(store.own.map(BubblesMemojiCharacter.own), [second, first])
        XCTAssertEqual(store.selected, second)
        XCTAssertEqual(store.own.map { store.data($0) }, [Data([2]), Data([1])])
    }

    func testRemovingTheSelectedMemojiSelectsTheFox() throws {
        let store = self.makeStore()
        let character = try XCTUnwrap(store.add(Data([1])))
        store.selected = character
        guard case let .own(id) = character else {
            return XCTFail()
        }
        store.remove(id)
        XCTAssertEqual(store.selected, .animoji("fox"))
        XCTAssertNil(store.data(id))
        XCTAssertEqual(store.own, [])
    }

    func testCharactersReadBack() {
        for character in [BubblesMemojiCharacter.animoji("owl"), .own("A:B")] {
            XCTAssertEqual(BubblesMemojiCharacter(rawValue: character.rawValue), character)
        }
        XCTAssertNil(BubblesMemojiCharacter(rawValue: "animoji:"))
        XCTAssertNil(BubblesMemojiCharacter(rawValue: "fox"))
    }

    func testTheMirroredFaceSwapsItsSides() {
        let weights = bubblesMirroredBlendShapes(["eyeBlink_L": 1.0, "eyeBlink_R": 0.0, "jawOpen": 0.5, "mouthLeft": 0.3, "mouthRight": 0.0])
        XCTAssertEqual(weights, ["eyeBlink_R": 1.0, "eyeBlink_L": 0.0, "jawOpen": 0.5, "mouthRight": 0.3, "mouthLeft": 0.0])
    }

    func testAFrameIsMirroredUprightAndKeepsItsColours() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let size = CGSize(width: 48.0, height: 48.0)
        // White at the top left; the rest is transparent and shows the blue background.
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0.0, y: 0.0, width: 24.0, height: 24.0))
        }
        let converter = try XCTUnwrap(BubblesMemojiFrameConverter(side: 48, background: (0.0, 0.0, 1.0)))
        let buffer = try XCTUnwrap(converter.convert(try XCTUnwrap(image.cgImage)))
        XCTAssertEqual(CVPixelBufferGetPixelFormatType(buffer), kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let base = try XCTUnwrap(CVPixelBufferGetBaseAddressOfPlane(buffer, 0)).assumingMemoryBound(to: UInt8.self)
        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        func luma(_ x: Int, _ y: Int) -> Int {
            return Int(base[y * bytesPerRow + x])
        }
        // BT.709: blue's luma is 0.0722 of white's.
        XCTAssertEqual(luma(36, 12), 255, accuracy: 3)
        XCTAssertEqual(luma(12, 12), 18, accuracy: 3)
        XCTAssertEqual(luma(12, 36), 18, accuracy: 3)
        XCTAssertEqual(luma(36, 36), 18, accuracy: 3)
        // And blue is all in the first of the two chroma values, Cb.
        let chroma = try XCTUnwrap(CVPixelBufferGetBaseAddressOfPlane(buffer, 1)).assumingMemoryBound(to: UInt8.self)
        XCTAssertEqual(Int(chroma[0]), 255, accuracy: 3)
        XCTAssertEqual(Int(chroma[1]), 116, accuracy: 3)
    }
}
