import XCTest
@testable import FutzKit

final class RoomTests: XCTestCase {
    func testOnlyAWideScreenPutsThingsSideBySide() {
        XCTAssertFalse(Room(size: CGSize(width: 393, height: 750)).wide, "iPhone")
        XCTAssertFalse(Room(size: CGSize(width: 834, height: 1100)).wide, "iPad upright")
        XCTAssertTrue(Room(size: CGSize(width: 1210, height: 740)).wide, "iPad on its side")
        XCTAssertFalse(Room(size: CGSize(width: 400, height: 740)).wide, "iPad sharing its screen")
        XCTAssertFalse(Room(size: CGSize(width: 393, height: 750)).roomy)
        XCTAssertTrue(Room(size: CGSize(width: 834, height: 1100)).roomy)
    }

    func testACrosswordFitsAnIPadEitherWayUp() {
        let upright = AnagramGameView.gridLimits(for: CGSize(width: 744, height: 1030))
        let onItsSide = AnagramGameView.gridLimits(for: CGSize(width: 1030, height: 744))
        XCTAssertEqual(upright, onItsSide)
        XCTAssertGreaterThanOrEqual(upright.cols, 14)
        XCTAssertGreaterThanOrEqual(upright.rows, 10)
    }

    func testAPhonesCrosswordsAreTheSizeTheyWere() {
        XCTAssertEqual(AnagramGameView.gridLimits(for: CGSize(width: 393, height: 759)), GridLimits(cols: 14, rows: 14))
    }
}
