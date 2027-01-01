import XCTest
@testable import FutzKit

final class HexLayoutTests: XCTestCase {
    private let cells: [[Int]] = (-2...2).flatMap { r in (-2...2).filter { abs($0 + r) <= 2 }.map { [$0, r] } }
    private var layout: HexLayout { HexLayout(cells: cells, radius: 2, size: CGSize(width: 374, height: 500)) }
    private let views: [HexSpin] = (0...24).flatMap { turn in
        [-0.3, 0, 0.3, 9].map { HexSpin(yaw: CGFloat(turn) * 0.27).dragged(by: CGSize(width: 0, height: $0)) }
    }

    func testTheBoardStaysOnTheScreenHoweverItIsTurned() {
        for spin in views {
            let view = layout.seen(spin)
            for i in cells.indices {
                for corner in view.outline.points(at: view.center(i), radius: view.hex) {
                    XCTAssertTrue((-4...378).contains(corner.x) && (0...500).contains(corner.y), "\(spin) \(corner)")
                }
            }
        }
    }

    func testABareCellIsUnderItsMiddle() {
        let none = cells.map { _ in 0 }
        for spin in views {
            let view = layout.seen(spin)
            for i in cells.indices { XCTAssertEqual(view.cell(at: view.center(i), heights: none), i) }
        }
        XCTAssertNil(layout.cell(at: CGPoint(x: 2, y: 2), heights: none))
    }

    func testATapFindsTheStackInFront() throws {
        for spin in views {
            let view = layout.seen(spin)
            let front = try XCTUnwrap(view.order.last)
            for up in 0..<6 { XCTAssertEqual(view.cell(at: view.spot(front, up), heights: cells.map { _ in 6 }), front) }
        }
        // Low down, a tall stack hides the cell behind it; from above, it doesn't.
        let centre = try XCTUnwrap(cells.firstIndex(of: [0, 0])), behind = try XCTUnwrap(cells.firstIndex(of: [1, -2]))
        let heights = cells.indices.map { $0 == centre ? 12 : 0 }
        let low = layout.seen(HexSpin(tilt: HexSpin.lowest)), above = layout.seen(HexSpin(tilt: .pi / 2))
        XCTAssertEqual(low.cell(at: low.center(behind), heights: heights), centre)
        XCTAssertEqual(above.cell(at: above.center(behind), heights: heights), behind)
    }

    func testHalfATurnPutsTheBackAtTheFront() throws {
        XCTAssertEqual(cells[try XCTUnwrap(layout.order.first)][1], -2)
        XCTAssertEqual(cells[try XCTUnwrap(layout.seen(HexSpin(yaw: .pi)).order.first)][1], 2)
    }

    func testItTiltsNoFurtherThanSideOnOrStraightAbove() {
        XCTAssertEqual(HexSpin().dragged(by: CGSize(width: 0, height: 9)).tilt, .pi / 2)
        XCTAssertEqual(HexSpin().dragged(by: CGSize(width: 0, height: -9)).tilt, HexSpin.lowest)
    }

    func testItGoesBackTheShortWay() {
        let spun = HexSpin(yaw: 4 * .pi + 0.5, tilt: 1.4)
        XCTAssertEqual(spun.nearest.yaw, 0.5, accuracy: 1e-6)
        XCTAssertFalse(spun.isHome)
        XCTAssertTrue(HexMotion.home(from: spun, at: .distantPast).spin(at: Date()).isHome)
    }

    func testAFlickCoastsToAStop() {
        let start = Date()
        let flick = HexMotion.coasting(from: HexSpin(), speed: 4, at: start)
        XCTAssertEqual(flick.spin(at: start), HexSpin())
        XCTAssertLessThan(flick.spin(at: start + 1).yaw, flick.spin(at: start + 0.1).yaw, "the front goes right")
        XCTAssertEqual(flick.spin(at: start + 5), flick.spin(at: start + 50))
        XCTAssertEqual(HexMotion.coasting(from: HexSpin(), speed: 0.1, at: start).duration, 0, "too slow to be a flick")
    }

    func testTwoOrThreeSidesOfATileShow() {
        XCTAssertEqual(HexOutline.home.front.count, 2)
        for spin in views { XCTAssertTrue((2...3).contains(HexOutline(spin).front.count)) }
    }
}
