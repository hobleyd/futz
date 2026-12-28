import XCTest
@testable import FutzKit

@MainActor
final class CelebrationTests: XCTestCase {
    private let record = Record(title: "New high score", detail: "2 points, up from 1 point.", size: 0.5)

    func testFireworksWaitForTheEndToBeShown() throws {
        let celebration = Celebration()
        celebration.beat(record)
        XCTAssertNil(celebration.showing, "the last move's still playing out")
        celebration.endShown()
        let first = try XCTUnwrap(celebration.showing)
        XCTAssertEqual(first.record, record)
        celebration.done(first.id)
        XCTAssertNil(celebration.showing)

        // The end's up already: at once.
        celebration.beat(record)
        let second = try XCTUnwrap(celebration.showing)
        celebration.done(first.id)
        XCTAssertNotNil(celebration.showing, "an old one ending doesn't stop a new one")
        celebration.done(second.id)
        celebration.endGone()

        // Left before the end: wherever you've gone.
        celebration.beat(record)
        XCTAssertNil(celebration.showing)
        celebration.leftGame()
        XCTAssertNotNil(celebration.showing)
    }

    func testABiggerWinGetsABiggerDisplay() {
        let displays = [0.01, 0.3, 0.7, 1.0].map { FireworkDisplay(size: $0) }
        for (a, b) in zip(displays, displays.dropFirst()) {
            XCTAssertGreaterThan(b.shells.count, a.shells.count)
            XCTAssertGreaterThan(b.duration, a.duration)
        }
        XCTAssertGreaterThanOrEqual(displays[0].shells.count, 3)
        XCTAssertLessThan(displays[3].duration, 12)
    }

    /// The real engine, playing the same rack twice by its hints, the first
    /// time with some it didn't need.
    func testTheEngineSaysWhenABestIsBeaten() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("futz-record-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let told = Told()
        let lab = EngineLabService(engine: Engine(dataDir: dir) { told.records.append($0) })
        for wasted in [6, 0] {
            XCTAssertTrue(told.records.isEmpty)
            _ = try await lab.newGame(level: "apprentice", seed: 5)
            for _ in 0..<wasted { _ = try await lab.hint() }
            var solved = false
            while !solved {
                let hint = try await lab.hint().hint
                solved = try await lab.pour(from: XCTUnwrap(hint.from), to: XCTUnwrap(hint.to)).game.solved
            }
        }
        XCTAssertEqual(told.records.map(\.title), ["Your fewest moves yet"])
        XCTAssertGreaterThan(told.records.first?.size ?? 0, 0)
    }

    @MainActor
    private final class Told {
        var records: [Record] = []
    }
}
