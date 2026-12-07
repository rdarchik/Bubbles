import Foundation
import UIKit
import XCTest
@testable import BubblesNickBadge

final class BubblesNickBadgeTests: XCTestCase {
    private func parse(_ json: String) -> BubblesNickBadgeTable? {
        return BubblesNickBadgeParser.parse(Data(json.utf8))
    }

    func testTheKindsOfBadges() {
        let table = self.parse("""
        {"s":"tg","v":3,"ts":100,"b":{
            "1":{"k":"s","c":"00FF00"},
            "2":{"k":"d"},
            "3":{"k":"c","i":"0123456789abcdef","t":1,"c":"112233","x":"a\\nb"},
            "4":{"k":"c","i":"fedcba9876543210"},
            "x":{"k":"s"}
        },"img":{"0123456789abcdef":[64,64]}}
        """)
        XCTAssertEqual(table?.timestamp, 100)
        XCTAssertEqual(table?.badges.count, 4)
        XCTAssertEqual(table?.badges[1]?.kind, .supporter)
        XCTAssertEqual(table?.badges[1]?.colorRGB, 0x00ff00)
        XCTAssertEqual(table?.badges[2]?.kind, .team)
        XCTAssertEqual(table?.badges[2]?.colorRGB, BubblesNickBadge.defaultColorRGB)
        XCTAssertEqual(table?.badges[3], BubblesNickBadge(kind: .custom, imageId: "0123456789abcdef", tinted: true, colorRGB: 0x112233, text: "a b"))
        // A picture the table does not describe is drawn as the supporter's badge.
        XCTAssertEqual(table?.badges[4]?.kind, .supporter)
    }

    func testAnotherTableIsRefused() {
        XCTAssertNil(self.parse("{\"s\":\"other\",\"b\":{}}"))
        XCTAssertNil(self.parse("not json"))
    }

    func testAnUnsignedTableIsRefused() {
        let body = Data("{\"s\":\"tg\",\"b\":{}}".utf8)
        XCTAssertFalse(BubblesNickBadgeService.isValidSignature("", body: body))
        // A real signature of another table.
        XCTAssertFalse(BubblesNickBadgeService.isValidSignature("MEYCIQD1/avZRc0FqVdR00rkmliDh07HsxNgWSLhu2OpS1NANAIhAKqPT0x7qalCO3cTUki1HtgkWO9PCe6tWo7pIKlDf2kX", body: body))
    }

    func testTheBadgeIsAsTallAsAsked() {
        let badge = BubblesNickBadge(kind: .team, imageId: nil, tinted: false, colorRGB: BubblesNickBadge.defaultColorRGB, text: nil)
        XCTAssertEqual(BubblesNickBadgeArt.image(for: badge, height: 16.0).size, CGSize(width: 16.0, height: 16.0))
    }
}
