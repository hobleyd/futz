import XCTest
@testable import FutzKit

final class HistoryTests: XCTestCase {
    func testTheRealEngineHasEveryGamesPastResults() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("futz-history-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let engine = Engine(dataDir: dir)
        let history = EngineHistoryService(engine: engine)
        for game in PastGame.allCases {
            let none = try await history.results(game)
            XCTAssertEqual(none, History(latest: nil, levels: []), game.rawValue)
        }

        let lab = EngineLabService(engine: engine)
        let catalog = try await lab.catalog()
        let level = try XCTUnwrap(catalog.levels.first?.level)
        for _ in 0..<2 {
            var game = try await lab.newGame(level: level.id)
            while !game.solved {
                let hint = try await lab.hint().hint
                game = try await lab.pour(from: XCTUnwrap(hint.from), to: XCTUnwrap(hint.to)).game
            }
        }
        let past = try await history.results(.lab)
        XCTAssertEqual(past.latest, level.id)
        XCTAssertEqual(past.levels.map(\.name), [level.name])
        let moves = try XCTUnwrap(past.levels.first?.graphs.first)
        XCTAssertEqual(moves.name, "Moves")
        XCTAssertTrue(moves.lowerIsBetter)
        XCTAssertEqual(moves.results.map(\.number), [1, 2])
        XCTAssertEqual(moves.best.value, moves.results.map(\.value).min())
    }

    func testATouchFindsTheNearestGame() {
        let mark = History.Mark(value: 0, text: "0")
        let results = (11...14).map { History.Attempt(number: $0, value: 1, text: "1", at: 0) }
        let graph = History.Graph(name: "Score", lowerIsBetter: false, count: 14, best: mark, marks: [mark], results: results)
        XCTAssertEqual([10.5, 11.4, 12.6, 99].map { graph.nearest($0)?.number }, [11, 11, 13, 14])
    }
}
