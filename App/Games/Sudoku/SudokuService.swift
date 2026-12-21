import Foundation

/// Everything Sudoku asks of the engine, typed. Screens and the store use
/// this protocol, so tests can hand them a fake.
protocol SudokuService: Sendable {
    func catalog() async throws -> SudokuCatalog
    func current() async throws -> SudokuGame?
    func example(rule: String) async throws -> RuleExample
    /// With a `seed` (a match), the same seed deals the same puzzle on any phone.
    func newGame(rule: String, seed: UInt64?) async throws -> SudokuGame
    func grade(puzzle: String) async throws -> SudokuGrade
    func enter(puzzle: String) async throws -> SudokuGame
    func move(_ move: SudokuMove, elapsed: Double) async throws -> SudokuGame
    func hint(elapsed: Double) async throws -> SudokuHintResult
    func abandon() async throws
}

/// `SudokuService` over the Rust engine (`sudoku.*` in core/src/api/sudoku.rs).
struct EngineSudokuService: SudokuService {
    static let shared = EngineSudokuService(engine: Engine.shared)
    let engine: EngineCalling

    func catalog() async throws -> SudokuCatalog {
        try await engine.call("sudoku.catalog", [:], as: SudokuCatalog.self)
    }

    func current() async throws -> SudokuGame? {
        try await engine.call("sudoku.current", [:], as: SudokuGame?.self)
    }

    func example(rule: String) async throws -> RuleExample {
        try await engine.call("sudoku.example", ["technique": rule], as: RuleExample.self)
    }

    func newGame(rule: String, seed: UInt64?) async throws -> SudokuGame {
        try await engine.call("sudoku.new", seeded(["technique": rule], seed), as: SudokuGame.self)
    }

    func grade(puzzle: String) async throws -> SudokuGrade {
        try await engine.call("sudoku.grade", ["puzzle": puzzle], as: SudokuGrade.self)
    }

    func enter(puzzle: String) async throws -> SudokuGame {
        try await engine.call("sudoku.enter", ["puzzle": puzzle], as: SudokuGame.self)
    }

    func move(_ move: SudokuMove, elapsed: Double) async throws -> SudokuGame {
        let (method, args): (String, [String: Any]) = switch move {
        case let .place(cell, digit): ("sudoku.place", ["cell": cell, "digit": digit])
        case let .note(cell, digit): ("sudoku.note", ["cell": cell, "digit": digit])
        case let .erase(cell): ("sudoku.erase", ["cell": cell])
        case .undo: ("sudoku.undo", [:])
        case .restart: ("sudoku.restart", [:])
        case .autoNotes: ("sudoku.auto_notes", [:])
        case .saveTime: ("sudoku.save_time", [:])
        }
        return try await engine.call(method, args.merging(["elapsed": elapsed]) { a, _ in a }, as: SudokuGame.self)
    }

    func hint(elapsed: Double) async throws -> SudokuHintResult {
        try await engine.call("sudoku.hint", ["elapsed": elapsed], as: SudokuHintResult.self)
    }

    func abandon() async throws {
        _ = try await engine.call("sudoku.abandon", [:], as: Nothing.self)
    }
}

extension SudokuService {
    func newGame(rule: String) async throws -> SudokuGame {
        try await newGame(rule: rule, seed: nil)
    }
}
