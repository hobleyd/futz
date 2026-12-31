import XCTest
@testable import FutzKit

final class AmbientTests: XCTestCase {
    func testEverythingAtOneRateIsDrawnAtTheSameMoments() {
        let schedule = AmbientSchedule(rate: 10)
        func times(from start: Double) -> [Double] {
            schedule.entries(from: Date(timeIntervalSinceReferenceDate: start), mode: .normal).prefix(4).map(\.timeIntervalSinceReferenceDate)
        }
        for (time, expected) in zip(times(from: 800.03), [800.0, 800.1, 800.2, 800.3]) { XCTAssertEqual(time, expected, accuracy: 0.001) }
        for (time, expected) in zip(times(from: 800.18), [800.1, 800.2, 800.3, 800.4]) { XCTAssertEqual(time, expected, accuracy: 0.001) }
    }
}
