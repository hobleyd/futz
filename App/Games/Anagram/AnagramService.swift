import Foundation

/// Everything Anagrams asks of the engine, typed, so the store can be tested
/// against a fake.
protocol AnagramService: Sendable {
    func catalog() async throws -> AnagramCatalog
    func current() async throws -> AnagramGame?
    /// `grid` is the most cells the crossword can be across and down.
    func newGame(length: Int, grid: GridLimits) async throws -> AnagramGame
    func enter(letters: String, grid: GridLimits) async throws -> AnagramGame
    func guess(_ word: String) async throws -> AnagramGuessResult
    /// Shows the crossword's letter at (row, col), for a point a letter of
    /// the words through it.
    func showLetter(row: Int, col: Int) async throws -> AnagramGame
    /// Once the crossword's complete, another puzzle of as many letters,
    /// with the score carried over.
    func next(grid: GridLimits) async throws -> AnagramGame
    /// Shows every word and ends the game, for a point a blank square.
    func giveUp() async throws -> AnagramGame
    func abandon() async throws
    func define(_ word: String) async throws -> WordDefinition
}

/// The most cells a puzzle's crossword can be across and down: what fits on
/// the screen.
struct GridLimits: Equatable, Sendable {
    var cols: Int
    var rows: Int
    static let phone = GridLimits(cols: 14, rows: 10)
}

/// `AnagramService` over the Rust engine (`anagram.*` in core/src/api/anagram.rs).
struct EngineAnagramService: AnagramService {
    static let shared = EngineAnagramService(engine: Engine.shared)
    let engine: EngineCalling

    /// The SharpBlue dictionary (core/words/dict.db), shipped in the app: the
    /// word list and the definitions.
    static let dictionary = Bundle.main.url(forResource: "dict", withExtension: "db")

    /// `args` plus the dictionary's path, for the calls that need it.
    private func withDictionary(_ args: [String: Any]) throws -> [String: Any] {
        guard let path = Self.dictionary?.path else {
            throw EngineError(code: nil, message: "This build of Futz has no dictionary.")
        }
        return args.merging(["dictionary": path]) { a, _ in a }
    }

    func catalog() async throws -> AnagramCatalog {
        try await engine.call("anagram.catalog", withDictionary([:]), as: AnagramCatalog.self)
    }

    func current() async throws -> AnagramGame? {
        try await engine.call("anagram.current", [:], as: AnagramGame?.self)
    }

    func newGame(length: Int, grid: GridLimits) async throws -> AnagramGame {
        try await engine.call("anagram.new", withDictionary(["length": length, "cols": grid.cols, "rows": grid.rows]),
                              as: AnagramGame.self)
    }

    func enter(letters: String, grid: GridLimits) async throws -> AnagramGame {
        try await engine.call("anagram.enter", withDictionary(["letters": letters, "cols": grid.cols, "rows": grid.rows]),
                              as: AnagramGame.self)
    }

    func guess(_ word: String) async throws -> AnagramGuessResult {
        try await engine.call("anagram.guess", ["word": word], as: AnagramGuessResult.self)
    }

    func showLetter(row: Int, col: Int) async throws -> AnagramGame {
        try await engine.call("anagram.show_letter", ["row": row, "col": col], as: AnagramGame.self)
    }

    func next(grid: GridLimits) async throws -> AnagramGame {
        try await engine.call("anagram.next", withDictionary(["cols": grid.cols, "rows": grid.rows]), as: AnagramGame.self)
    }

    func giveUp() async throws -> AnagramGame {
        try await engine.call("anagram.give_up", [:], as: AnagramGame.self)
    }

    func abandon() async throws {
        _ = try await engine.call("anagram.abandon", [:], as: Nothing.self)
    }

    func define(_ word: String) async throws -> WordDefinition {
        try await engine.call("anagram.define", withDictionary(["word": word]), as: WordDefinition.self)
    }
}
