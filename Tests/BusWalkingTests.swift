import XCTest
@testable import FutzKit

final class BusWalkingTests: XCTestCase {
    private func at(_ t: Double) -> Date { Date(timeIntervalSince1970: t) }

    func testMovingUpAPlaceStartsAndEndsAtRest() {
        let walk = QueueWalk(from: 3, to: 2, start: at(0))
        XCTAssertEqual(walk.place(at: at(0)), 3, accuracy: 0.0001)
        XCTAssertEqual(walk.speed(at: at(0)), 0, accuracy: 0.0001)
        XCTAssertEqual(walk.place(at: at(walk.duration)), 2, accuracy: 0.01)
        XCTAssertEqual(walk.speed(at: at(walk.duration)), 0, accuracy: 0.05)
    }

    /// The queue moving up every 150 ms, as when people are boarding: they
    /// keep walking forwards, without a jump or a stop, and never go too far.
    func testAQueueOnTheMoveKeepsWalking() {
        var walk = QueueWalk(from: 10, to: 9, start: at(0))
        var last = 10.0
        for move in 0..<8 {
            for frame in 0..<15 {
                let now = at(Double(move) * 0.15 + Double(frame) * 0.01)
                let place = walk.place(at: now)
                XCTAssertLessThanOrEqual(place, last + 0.0001, "backwards")
                XCTAssertLessThan(last - place, 0.12, "jumped")
                XCTAssertGreaterThanOrEqual(place, walk.to - 0.0001, "overshot")
                if move > 0 { XCTAssertLessThan(walk.speed(at: now), -1, "stopped") }
                last = place
            }
            let now = at(Double(move + 1) * 0.15)
            walk = QueueWalk(from: walk.place(at: now), speed: walk.speed(at: now), to: walk.to - 1, start: now)
        }
    }

    func testBoardingGoesFromTheQueueToTheBus() {
        let walk = BoardingWalk(from: 0, start: at(0))
        let (o, end) = (CGPoint(x: 170, y: 150), CGPoint(x: 330, y: 220))
        XCTAssertEqual(BoardingWalk.point(walk.progress(at: at(0)), from: o, to: end), o)
        let there = BoardingWalk.point(walk.progress(at: at(WalkTiming.board)), from: o, to: end)
        XCTAssertEqual(there.x, end.x, accuracy: 0.01)
        XCTAssertEqual(there.y, end.y, accuracy: 0.01)
        let progress = (0...50).map { walk.progress(at: at(WalkTiming.board * Double($0) / 50)) }
        for (a, b) in zip(progress, progress.dropFirst()) { XCTAssertGreaterThan(b, a) }
    }
}
