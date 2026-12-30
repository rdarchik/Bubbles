import XCTest
import UIKit
import TextFormat
@testable import ChatTextInputPanelNode

/// The formatting bar's styles with nothing selected: they go to what is typed next.
final class BubblesTypingStyleTests: XCTestCase {
    private func style(_ text: String) -> BubblesTypingStyle {
        return BubblesTypingStyle(attributes: [ChatTextInputAttributes.bold: true], caret: (text as NSString).length, text: text)
    }

    func testTypedTextIsStyledFromAnEmptyField() {
        var style = self.style("")
        XCTAssertEqual(style.textChanged(to: "h", caret: 1), NSRange(location: 0, length: 1))
        XCTAssertEqual(style.textChanged(to: "hi", caret: 2), NSRange(location: 0, length: 2))
    }

    func testTextBeforeTheCaretStaysAsItWas() {
        var style = self.style("one ")
        XCTAssertEqual(style.textChanged(to: "one two", caret: 7), NSRange(location: 4, length: 3))
    }

    func testAutocorrectionBeforeTheStartMovesIt() {
        var style = self.style("helo")
        XCTAssertEqual(style.textChanged(to: "hello", caret: 5), NSRange(location: 5, length: 0))
        XCTAssertEqual(style.textChanged(to: "hello x", caret: 7), NSRange(location: 5, length: 2))
    }

    func testDeletingPastTheStartMovesItBack() {
        var style = self.style("one two")
        XCTAssertEqual(style.textChanged(to: "one", caret: 3), NSRange(location: 3, length: 0))
        XCTAssertEqual(style.textChanged(to: "one!", caret: 4), NSRange(location: 3, length: 1))
    }

    func testAttributesAreSetAndCleared() {
        let bold = ChatTextInputAttributes.bold
        let storage = NSTextStorage(string: "abcd")
        BubblesTypingStyle(attributes: [bold: true], caret: 0, text: "").apply(to: storage, range: NSRange(location: 1, length: 3))
        XCTAssertNil(storage.attribute(bold, at: 0, effectiveRange: nil))
        XCTAssertNotNil(storage.attribute(bold, at: 1, effectiveRange: nil))
        BubblesTypingStyle(attributes: [bold: false], caret: 0, text: "").apply(to: storage, range: NSRange(location: 3, length: 1))
        XCTAssertNotNil(storage.attribute(bold, at: 2, effectiveRange: nil))
        XCTAssertNil(storage.attribute(bold, at: 3, effectiveRange: nil))
    }
}
