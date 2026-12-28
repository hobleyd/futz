import Foundation
@testable import FutzKit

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
    /// The grid limits each next puzzle was asked for.
    private(set) var nexts: [GridLimits] = []

    init(game: AnagramGame = .sample()) {
        self.game = game
    }

    var guesses: [String] { lock.withLock { _guesses } }

    func catalog() async throws -> AnagramCatalog {
        AnagramCatalog(lengths: [.init(length: 5, played: 0, completed: 0, bestScore: nil)], inProgress: true,
                       dictionarySize: 10, minWord: 3, maxLetters: 15)
    }

    func current() async throws -> AnagramGame? { game }
    func newGame(length: Int, grid: GridLimits, seed: UInt64?) async throws -> AnagramGame {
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

    func next(grid: GridLimits) async throws -> AnagramGame {
        lock.withLock { nexts.append(grid) }
        game = AnagramGame.sample(id: "a\(game.puzzle + 1)", carried: game.score, puzzle: game.puzzle + 1)
        return game
    }

    func giveUp() async throws -> AnagramGame {
        game = game.with(found: game.words.filter(\.found).compactMap(\.word), revealed: true)
        return game
    }

    /// The words the other player was said to find, and whether this phone won ties.
    private(set) var opponentFinds: [(word: String, winsTies: Bool)] = []

    func opponentFound(_ word: String, winsTies: Bool) async throws -> AnagramGame {
        lock.withLock { opponentFinds.append((word, winsTies)) }
        let mine = game.words.filter(\.found).compactMap(\.word)
        if mine.contains(word) && winsTies { return game }
        game = .sample(id: game.id, found: mine.filter { $0 != word }, taken: game.words.filter(\.taken).compactMap(\.word) + [word],
                       versus: true)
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

    /// `taken`: in a match (`versus`), the words the other player found.
    static func sample(id: String = "a1", found: [String] = [], revealed: Bool = false, carried: Int = 0,
                       puzzle: Int = 1, taken: [String] = [], versus: Bool = false) -> AnagramGame {
        let claimed = found + taken
        let completed = !revealed && sampleGrid.allSatisfy(claimed.contains)
        let finished = revealed || completed
        let shown = { (w: String) in claimed.contains(w) || finished ? w : nil }
        let points = { (w: String) in sampleGrid.contains(w) ? 3 : 6 }
        let words = sampleWords.map {
            Word(length: 3, word: shown($0), found: found.contains($0), inGrid: sampleGrid.contains($0),
                 points: points($0), taken: taken.contains($0))
        }
        let grid = Grid(rows: 3, cols: 3, entries: [
            Entry(row: 0, col: 0, across: true, length: 3, word: shown("eat"), found: found.contains("eat"), taken: taken.contains("eat")),
            Entry(row: 0, col: 1, across: false, length: 3, word: shown("ate"), found: found.contains("ate"), taken: taken.contains("ate")),
        ], shown: [])
        // The squares: EAT's three, and ATE's two below its A.
        let filled = Set((claimed.contains("eat") ? [[0, 0], [0, 1], [0, 2]] : []) + (claimed.contains("ate") ? [[0, 1], [1, 1], [2, 1]] : []))
        let blanks = 5 - filled.count
        let score = carried + words.filter(\.found).map(\.points).reduce(0, +) - (revealed && !versus ? blanks : 0)
        return AnagramGame(id: id, letters: "tae", source: "dealt", sourceWord: finished ? "eat" : nil, words: words,
                           found: found.count, total: sampleWords.count, grid: grid,
                           gridFound: sampleGrid.filter(claimed.contains).count, gridTotal: sampleGrid.count, score: score,
                           carried: carried, puzzle: puzzle, blanks: blanks, finished: finished, completed: completed,
                           revealed: revealed, versus: versus, opponentScore: taken.map(points).reduce(0, +))
    }

    func with(found: [String], revealed: Bool) -> AnagramGame {
        .sample(id: id, found: found, revealed: revealed, carried: carried, puzzle: puzzle,
                taken: words.filter(\.taken).compactMap(\.word), versus: versus)
    }

    func finding(_ word: String) -> AnagramGame {
        with(found: words.compactMap { $0.found ? $0.word : nil } + [word], revealed: revealed)
    }
}
