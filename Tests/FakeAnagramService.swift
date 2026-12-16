import Foundation
@testable import Futz

/// An `AnagramService` that records the guesses it's asked about and answers
/// from a script.
final class FakeAnagramService: AnagramService, @unchecked Sendable {
    private let lock = NSLock()
    private var _guesses: [String] = []
    var game: AnagramGame
    /// What a guess comes to; by default, found if it's one of the game's words.
    var answer: ((String) -> AnagramGuess)?
    /// The grid limits each new puzzle was asked for.
    private(set) var limits: [GridLimits] = []
    /// The cells asked to show a letter of.
    private(set) var shownCells: [[Int]] = []

    init(game: AnagramGame = .sample()) {
        self.game = game
    }

    var guesses: [String] { lock.withLock { _guesses } }

    func catalog() async throws -> AnagramCatalog {
        AnagramCatalog(lengths: [.init(length: 5, played: 0, completed: 0, bestScore: nil)], inProgress: true,
                       dictionarySize: 10, minWord: 3, maxLetters: 15)
    }

    func current() async throws -> AnagramGame? { game }
    func newGame(length: Int, grid: GridLimits) async throws -> AnagramGame {
        lock.withLock { limits.append(grid) }
        return game
    }

    func enter(letters: String, grid: GridLimits) async throws -> AnagramGame {
        lock.withLock { limits.append(grid) }
        if letters.count < 3 { throw EngineError(code: nil, message: "Type at least 3 letters.") }
        return game
    }

    func guess(_ word: String) async throws -> AnagramGuessResult {
        lock.withLock { _guesses.append(word) }
        let result = answer?(word) ?? (AnagramGame.sampleWords.contains(word) ? .found : .notAWord)
        if result == .found { game = game.finding(word) }
        return AnagramGuessResult(result: result, game: game)
    }

    func showLetter(row: Int, col: Int) async throws -> AnagramGame {
        lock.withLock { shownCells.append([row, col]) }
        return game
    }

    func reveal() async throws -> AnagramGame {
        game = AnagramGame.sample(found: game.words.compactMap(\.word), revealed: true)
        return game
    }

    func abandon() async throws {}

    func define(_ word: String) async throws -> WordDefinition {
        WordDefinition(word: word, senses: [.init(text: "a meaning", examples: [])], links: [])
    }
}

extension AnagramGame {
    static let sampleWords = ["ate", "eat", "tea"]
    /// The crossword: EAT across, ATE down through its A, TEA left over.
    static let sampleGrid = ["eat", "ate"]

    static func sample(found: [String] = [], revealed: Bool = false) -> AnagramGame {
        let finished = revealed || sampleGrid.allSatisfy(found.contains)
        let shown = { (w: String) in found.contains(w) || finished ? w : nil }
        let words = sampleWords.map {
            Word(length: 3, word: shown($0), found: found.contains($0), inGrid: sampleGrid.contains($0),
                 points: sampleGrid.contains($0) ? 3 : 6)
        }
        let grid = Grid(rows: 3, cols: 3, entries: [
            Entry(row: 0, col: 0, across: true, length: 3, word: shown("eat"), found: found.contains("eat")),
            Entry(row: 0, col: 1, across: false, length: 3, word: shown("ate"), found: found.contains("ate")),
        ], shown: [])
        let score = words.filter(\.found).map(\.points).reduce(0, +)
        return AnagramGame(id: "a1", letters: "tae", source: "dealt", sourceWord: finished ? "eat" : nil, words: words,
                           found: found.count, total: sampleWords.count, grid: grid,
                           gridFound: sampleGrid.filter(found.contains).count, gridTotal: sampleGrid.count, score: score,
                           finished: finished, revealed: revealed)
    }

    func finding(_ word: String) -> AnagramGame {
        .sample(found: words.compactMap { $0.found ? $0.word : nil } + [word], revealed: revealed)
    }
}
