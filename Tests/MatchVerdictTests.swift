import XCTest
@testable import Futz

/// Who wins a match, from how each player's game ended.
final class MatchVerdictTests: XCTestCase {
    private func finish(_ seconds: Double, solved: Bool = true, score: Int? = nil) -> MatchFinish {
        MatchFinish(seconds: seconds, solved: solved, score: score)
    }

    private func race(_ mine: MatchFinish?, _ theirs: MatchFinish?) -> MatchVerdict? {
        MatchVerdict.decide(.race, mine: mine, theirs: theirs, opponent: "Ada")
    }

    func testARaceIsOpenTillSomeoneFinishes() {
        XCTAssertNil(race(nil, nil))
        XCTAssertNil(race(finish(30, solved: false), nil), "gave up: it's theirs if they finish")
        XCTAssertNil(race(nil, finish(30, solved: false)), "they gave up: it's yours if you finish")
    }

    func testTheFirstToFinishWins() {
        guard case .won = race(finish(90), nil) else { return XCTFail("finished first") }
        guard case .lost = race(nil, finish(90)) else { return XCTFail("they finished first") }
        guard case .won = race(finish(80), finish(90)) else { return XCTFail("faster") }
        guard case .lost = race(finish(95), finish(90)) else { return XCTFail("slower") }
        guard case .draw = race(finish(90), finish(90)) else { return XCTFail("as fast") }
    }

    func testGivingUpLoses() {
        guard case .won = race(finish(200), finish(30, solved: false)) else { return XCTFail("they gave up") }
        guard case .lost = race(finish(30, solved: false), finish(200)) else { return XCTFail("you gave up") }
        guard case .draw = race(finish(30, solved: false), finish(40, solved: false)) else { return XCTFail("both gave up") }
    }

    func testPointsWaitForBothThenTheHigherScoreWins() {
        let points = { (m: MatchFinish?, t: MatchFinish?) in MatchVerdict.decide(.points, mine: m, theirs: t, opponent: "Ada") }
        XCTAssertNil(points(finish(10, score: 300), nil), "they're still going")
        XCTAssertEqual(points(finish(10, score: 300), finish(50, score: 200)), .won("300 points to 200"))
        guard case .lost = points(finish(10, score: 100), finish(5, score: 200)) else { return XCTFail("lower") }
        guard case .draw = points(finish(10, score: 200), finish(5, score: 200)) else { return XCTFail("level") }
    }

    func testGridsFitTheSmallerScreen() {
        XCTAssertEqual(GridLimits(cols: 14, rows: 9).shared(with: GridLimits(cols: 12, rows: 11)), GridLimits(cols: 12, rows: 9))
    }

    func testMessagesSurviveTheTrip() throws {
        let setup = MatchSetup(id: UUID(), game: .sudoku(rule: "x_wing", name: "X-Wing"), seed: 1 << 52,
                               grid: GridLimits(cols: 10, rows: 7))
        let messages: [MatchMessage] = [
            .hello(name: "Ada", protocolVersion: 1, appVersion: "0.2.1", grid: .phone, invited: true, token: .max),
            .start(setup), .found(match: setup.id, word: "tea"), .finished(match: setup.id, result: finish(12, score: 4)),
        ]
        for message in messages {
            let back = try JSONDecoder().decode(MatchMessage.self, from: JSONEncoder().encode(message))
            XCTAssertEqual(String(describing: back), String(describing: message))
        }
    }
}
