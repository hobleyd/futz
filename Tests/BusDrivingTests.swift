import XCTest
@testable import FutzKit

final class BusDrivingTests: XCTestCase {
    private let road = BusRoad(bayY: 34, laneY: 90, width: 393)

    private func drive(_ kind: BusDrive.Kind, _ route: BusRoute, from: BusPose) -> BusDrive {
        BusDrive(kind: kind, route: route, from: from, toScale: 1, start: Date(timeIntervalSince1970: 0), duration: 1)
    }

    /// Every lane to every bay: a bus gets there level, facing the way it
    /// went, and is always going forwards and turning smoothly on the way.
    func testEveryWayIntoABay() {
        for lanes in 3...5 {
            for lane in 0..<lanes {
                for stop in 0..<3 {
                    let from = BusPose(center: CGPoint(x: 393 / CGFloat(lanes) * (CGFloat(lane) + 0.5), y: 210), heading: -.pi / 2, scale: 0.6)
                    let x = 131 * (CGFloat(stop) + 0.5)
                    let trip = drive(.toStop, road.toBay(from: from, x: x), from: from)
                    let poses = (0...120).map { trip.pose(at: Date(timeIntervalSince1970: Double($0) / 120)) }
                    let name = "lane \(lane) of \(lanes) to stop \(stop)"
                    XCTAssertEqual(poses[0].center.x, from.center.x, accuracy: 0.01, name)
                    XCTAssertEqual(poses[0].heading, from.heading, accuracy: 0.01, name)
                    let end = poses[120]
                    XCTAssertEqual(end.center.x, x, accuracy: 0.5, name)
                    XCTAssertEqual(end.center.y, 34, accuracy: 0.5, name)
                    XCTAssertEqual(abs(sin(end.heading)), 0, accuracy: 0.02, name)
                    for (a, b) in zip(poses, poses.dropFirst()) {
                        let ahead = (b.center.x - a.center.x) * cos(a.heading) + (b.center.y - a.center.y) * sin(a.heading)
                        XCTAssertGreaterThan(ahead, -0.05, "\(name): backwards")
                        let turn = atan2(sin(b.heading - a.heading), cos(b.heading - a.heading))
                        XCTAssertLessThan(abs(turn), 0.25, "\(name): jerked round")
                    }
                }
            }
        }
    }

    func testABusLeavesTheWayItsFacing() {
        for heading in [0.0, Double.pi] {
            let from = BusPose(center: CGPoint(x: 196, y: 34), heading: heading, scale: 1)
            let end = drive(.leaving, road.away(from: from), from: from).pose(at: .distantFuture)
            XCTAssertTrue(heading == 0 ? end.center.x > 393 + 58 : end.center.x < -58, "out of sight")
        }
    }

    func testItSpeedsUpThenBrakes() {
        var route = BusRoute(from: .zero, heading: 0)
        route.line(to: CGPoint(x: 100, y: 0))
        let trip = drive(.toStop, route, from: BusPose(center: .zero, heading: 0, scale: 1))
        XCTAssertEqual(trip.travelled(0), 0)
        XCTAssertEqual(trip.travelled(1), 1, accuracy: 0.0001)
        XCTAssertLessThan(trip.travelled(0.1), 0.05)
        XCTAssertGreaterThan(trip.travelled(0.9), 0.95)
        XCTAssertFalse(trip.braking(at: Date(timeIntervalSince1970: 0.3)))
        XCTAssertTrue(trip.braking(at: Date(timeIntervalSince1970: 0.8)))
    }
}
