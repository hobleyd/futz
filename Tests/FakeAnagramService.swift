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

    init(game: AnagramGame = .sample()) {
        self.game = game
    }

    var guesses: [String] { lock.withLock { _guesses } }

    func catalog() async throws -> AnagramCatalog {
        AnagramCatalog(lengths: [.init(length: 5, played: 0, completed: 0)], inProgress: true,
                       dictionarySize: 10, minWord: 3, maxLetters: 15)
    }

    func current() async throws -> AnagramGame? { game }
    func newGame(length: Int) async throws -> AnagramGame { game }

    func enter(letters: String) async throws -> AnagramGame {
        if letters.count < 3 { throw EngineError(code: nil, message: "Type at least 3 letters.") }
        return game
    }

    func guess(_ word: String) async throws -> AnagramGuessResult {
        lock.withLock { _guesses.append(word) }
        let result = answer?(word) ?? (AnagramGame.sampleWords.contains(word) ? .found : .notAWord)
        if result == .found { game = game.finding(word) }
        return AnagramGuessResult(result: result, game: game)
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

    static func sample(found: [String] = [], revealed: Bool = false) -> AnagramGame {
        let finished = revealed || found.count == sampleWords.count
        let words = sampleWords.map { Word(length: 3, word: found.contains($0) || finished ? $0 : nil, found: found.contains($0)) }
        return AnagramGame(id: "a1", letters: "tae", source: "dealt", sourceWord: finished ? "eat" : nil, words: words,
                           found: found.count, total: sampleWords.count, finished: finished, revealed: revealed)
    }

    func finding(_ word: String) -> AnagramGame {
        .sample(found: words.compactMap { $0.found ? $0.word : nil } + [word], revealed: revealed)
    }
}
