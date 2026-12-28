import XCTest
@testable import FutzKit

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

/// The race lanes: how far each player's got, and who's ahead.
final class MatchProgressTests: XCTestCase {
    func testARaceFillsByHowFarThrough() {
        let lanes = MatchLanes.make(mine: MatchProgress(fraction: 0.5, text: "half"), theirs: MatchProgress(fraction: 0.25, text: "quarter"))
        XCTAssertEqual(lanes.mine.fill, 0.5)
        XCTAssertEqual(lanes.theirs.fill, 0.25)
        XCTAssertEqual(lanes.leader, .me)
    }

    func testPointsFillAgainstTheHigherScore() {
        let lanes = MatchLanes.make(mine: MatchProgress(score: 100, text: ""), theirs: MatchProgress(score: 400, text: ""))
        XCTAssertEqual(lanes.mine.fill, 0.25)
        XCTAssertEqual(lanes.theirs.fill, 1)
        XCTAssertEqual(lanes.leader, .them)
        let none = MatchLanes.make(mine: nil, theirs: nil)
        XCTAssertEqual(none.leader, .level)
        XCTAssertEqual(none.mine.text, "Starting")
    }

    func testSudokuCountsTheSquaresFilledWithoutAClash() {
        var game = SudokuGame.sample()
        XCTAssertEqual(MatchProgress.sudoku(game).fraction, 0)
        var cells = game.cells
        cells[1] = SudokuCell(value: 3, given: false, notes: [], conflict: false)
        cells[2] = SudokuCell(value: 5, given: false, notes: [], conflict: true)
        game = SudokuGame(id: game.id, puzzle: game.puzzle, technique: nil, uses: [], source: "bank", cells: cells,
                          elapsed: 0, hints: 0, solved: false, canUndo: true, canRedo: false, remaining: game.remaining)
        XCTAssertEqual(MatchProgress.sudoku(game).text, "1 of 80 filled")
        XCTAssertEqual(MatchProgress.sudoku(game).fraction ?? 0, 1.0 / 80, accuracy: 1e-9)
    }

    func testLabCountsEachReagentsRunFromTheBottom() {
        let level = LabLevel(id: "t", name: "T", blurb: "", colours: 2, flasks: 3)
        let game = LabGame(id: "l", level: level, flasks: [[0, 0, 1, 1], [1, 0, 0, 1], []], capacity: 4,
                           complete: [false, false, false], moves: 0, hints: 0, canUndo: false, solved: false, stuck: false)
        // 0s: two at the bottom of the first; 1s: one at the bottom of the
        // second. One of each is where a rack starts: 1 of the 6 others.
        XCTAssertEqual(MatchProgress.lab(game).fraction, 1.0 / 6)
    }
}

final class MatchBoardTests: XCTestCase {
    func testSudokuSendsWhereTheDigitsAreNotWhatTheyAre() throws {
        var cells = SudokuGame.sample().cells
        cells[1] = SudokuCell(value: 3, given: false, notes: [], conflict: false)
        cells[2] = SudokuCell(value: 5, given: false, notes: [], conflict: true)
        let base = SudokuGame.sample()
        let game = SudokuGame(id: base.id, puzzle: base.puzzle, technique: nil, uses: [], source: "bank", cells: cells,
                              elapsed: 0, hints: 0, solved: false, canUndo: true, canRedo: false, remaining: base.remaining)
        guard case let .sudoku(marks) = MatchBoard.sudoku(game) else { return XCTFail() }
        XCTAssertEqual(Array(marks.prefix(4)), [1, 2, 3, 0])
        let sent = try JSONDecoder().decode(MatchMessage.self, from: JSONEncoder().encode(MatchMessage.board(match: UUID(), board: .sudoku(game))))
        XCTAssertFalse(String(describing: sent).contains("value"), "no digits")
    }
}
