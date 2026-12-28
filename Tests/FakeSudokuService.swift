import Foundation
@testable import FutzKit

/// A `SudokuService` that records what it's asked and answers from a script.
final class FakeSudokuService: SudokuService, @unchecked Sendable {
    private let lock = NSLock()
    private var _moves: [(SudokuMove, Double)] = []
    private var _hintCalls = 0
    var game: SudokuGame
    var hintToGive: SudokuHint
    /// The game a move answers with; by default the game unchanged.
    var afterMove: ((SudokuMove) -> SudokuGame)?
    var failNext: String?

    init(game: SudokuGame = .sample(), hint: SudokuHint = .sample()) {
        self.game = game
        self.hintToGive = hint
    }

    var moves: [(SudokuMove, Double)] { lock.withLock { _moves } }
    var hintCalls: Int { lock.withLock { _hintCalls } }

    private func maybeFail() throws {
        if let message = failNext {
            failNext = nil
            throw EngineError(code: nil, message: message)
        }
    }

    func catalog() async throws -> SudokuCatalog {
        SudokuCatalog(tiers: [], inProgress: true)
    }

    func current() async throws -> SudokuGame? { game }

    func example(rule: String) async throws -> RuleExample {
        throw EngineError(code: nil, message: "no examples in the fake")
    }

    func newGame(rule: String, seed: UInt64?) async throws -> SudokuGame {
        try maybeFail()
        return game
    }

    func grade(puzzle: String) async throws -> SudokuGrade {
        SudokuGrade(technique: nil, solvedByRules: false, uses: [], clues: 0)
    }

    func enter(puzzle: String) async throws -> SudokuGame { game }

    func move(_ move: SudokuMove, elapsed: Double) async throws -> SudokuGame {
        try maybeFail()
        lock.withLock { _moves.append((move, elapsed)) }
        return afterMove?(move) ?? game
    }

    func hint(elapsed: Double) async throws -> SudokuHintResult {
        lock.withLock { _hintCalls += 1 }
        return SudokuHintResult(hint: hintToGive, game: game)
    }

    func abandon() async throws {}
}

extension SudokuGame {
    /// A game whose first cell is given and the rest empty.
    static func sample(solved: Bool = false, elapsed: Double = 0, note: Int? = nil) -> SudokuGame {
        var cells = Array(repeating: SudokuCell.empty, count: 81)
        cells[0] = SudokuCell(value: 5, given: true, notes: [], conflict: false)
        if let note { cells[10] = SudokuCell(value: 0, given: false, notes: [note], conflict: false) }
        return SudokuGame(id: "g1", puzzle: String(repeating: ".", count: 81), technique: nil, uses: [], source: "bank",
                          cells: cells, elapsed: elapsed, hints: 0, solved: solved, canUndo: false, canRedo: false,
                          remaining: Array(repeating: 9, count: 9))
    }
}

extension SudokuHint {
    static func sample(digits: String? = "It's about the 7s.") -> SudokuHint {
        SudokuHint(kind: "technique", technique: nil, title: "Next rule: X-Wing", message: "…", location: "Look at row 1 and row 4.",
                   cells: [9, 36], digits: digits == nil ? [] : [7], digitsText: digits)
    }
}
